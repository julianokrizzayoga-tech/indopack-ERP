import { Router } from 'express';
import { randomUUID } from 'node:crypto';
import multer from 'multer';
import * as XLSX from 'xlsx';
import { ekstrakDraftPenawaran, isPertanyaanStrategiAtauKonten } from '../utils/nlpClassifier.js';
import { buatAiClientDariEnv } from '../utils/nineRouterClient.js';
import { analisisRfmCustomer } from '../utils/analisisBisnis.js';
import { searchKnowledge, findOperationalDelayNotes } from '../utils/knowledgeRag.js';
import {
  detectPromptInjection,
  applyOutputDlpGuard,
  sanitizeAgentPlainText,
  createVerifiedFaqCache,
  recordAgentAuditLog,
} from '../utils/agentGuardrails.js';
import { computeLiveCashflowBalance } from './transactions.js';
import {
  stageErpExcelImport,
  commitErpExcelImport,
  computeSha256,
  excelDateToIso,
  parseNumberId,
} from '../utils/erpExcelImporter.js';

const agentUpload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 15 * 1024 * 1024 },
});

const PENDING_TTL_MS = 15 * 60 * 1000;
const pendingFallbackMem = new Map();

async function savePendingAction(tokenId, payload) {
  const rec = { ...payload, expiresAt: Date.now() + PENDING_TTL_MS };
  pendingFallbackMem.set(tokenId, rec);
  try {
    const sq = await import('../db/sqlite.js');
    sq.dbUpsert('kv', `agent_pending_${tokenId}`, rec);
  } catch {}
}

async function consumePendingAction(tokenId) {
  let rec = null;
  try {
    const sq = await import('../db/sqlite.js');
    const row = sq.dbGet('kv', `agent_pending_${tokenId}`);
    if (row) {
      rec = row.value || row;
      sq.dbDelete('kv', `agent_pending_${tokenId}`);
    }
  } catch {}
  if (!rec) {
    rec = pendingFallbackMem.get(tokenId) || null;
  }
  pendingFallbackMem.delete(tokenId);
  if (!rec) return null;
  if (rec.expiresAt && Date.now() > Number(rec.expiresAt)) return null;
  return rec;
}

async function runVisionOcrFallback(buffer, mimeType = 'image/jpeg', envObj = process.env) {
  const apiKey = String(envObj?.GEMINI_API_KEY || '').trim();
  if (!apiKey || !buffer || buffer.length === 0) return null;
  try {
    const model = String(envObj?.GEMINI_VISION_MODEL || 'gemini-2.0-flash').trim();
    const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent?key=${encodeURIComponent(apiKey)}`;
    const prompt =
      'Ekstrak bukti transfer atau struk pengeluaran Indonesia ini menjadi JSON murni tanpa markdown: ' +
      '{"nominal": number, "bank": "BCA|Mandiri|BNI|BRI|QRIS|Kas Tunai", "tanggal": "YYYY-MM-DD", "tipe": "MASUK|KELUAR", "keterangan": "ringkasan singkat"}. ' +
      'Jika nominal tidak terbaca isi 0.';
    const res = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      signal: AbortSignal.timeout(12000),
      body: JSON.stringify({
        contents: [
          {
            parts: [
              { text: prompt },
              { inline_data: { mime_type: mimeType || 'image/jpeg', data: buffer.toString('base64') } },
            ],
          },
        ],
        generationConfig: { temperature: 0, responseMimeType: 'application/json' },
      }),
    });
    if (!res.ok) return null;
    const json = await res.json();
    const rawText = json?.candidates?.[0]?.content?.parts?.[0]?.text || '';
    const parsed = JSON.parse(rawText);
    return parsed && typeof parsed === 'object' ? parsed : null;
  } catch {
    return null;
  }
}

const BANK_ADMIN_FEE_RE = /\b(biaya\s*adm|adm\s*bulanan|biaya\s*transfer|bi-?fast|rtgs|skn|pajak\s*bunga|admin\s*bank|fee)\b/i;

function parseMutasiBankBuffer(buffer, fileName = 'mutasi.csv', existingTxs = []) {
  const wb = XLSX.read(buffer, { type: 'buffer', raw: false });
  const sheet = wb.Sheets[wb.SheetNames[0]];
  const rows = XLSX.utils.sheet_to_json(sheet, { header: 1, defval: '' });

  let headerIdx = -1;
  let colTgl = -1;
  let colKet = -1;
  let colDebit = -1;
  let colKredit = -1;
  let colJumlah = -1;
  let colTipe = -1;

  for (let i = 0; i < Math.min(rows.length, 25); i++) {
    const cells = rows[i].map((c) => String(c || '').trim().toLowerCase());
    const idxKet = cells.findIndex((c) => c.includes('keterangan') || c.includes('uraian') || c.includes('deskripsi') || c.includes('description'));
    const idxTgl = cells.findIndex((c) => c.includes('tanggal') || c === 'tgl' || c.includes('date'));
    if (idxKet !== -1 && (idxTgl !== -1 || cells.some((c) => c.includes('mutasi') || c.includes('debit') || c.includes('kredit')))) {
      headerIdx = i;
      colTgl = idxTgl;
      colKet = idxKet;
      colDebit = cells.findIndex((c) => c.includes('debit') || c.includes('db') || c.includes('keluar'));
      colKredit = cells.findIndex((c) => c.includes('kredit') || c.includes('cr') || c.includes('masuk'));
      colJumlah = cells.findIndex((c) => c.includes('jumlah') || c.includes('mutasi') || c.includes('nominal') || c.includes('amount'));
      colTipe = cells.findIndex((c) => c === 'tipe' || c === 'type' || c === 'db/cr');
      break;
    }
  }

  const existingKeys = new Set(
    (Array.isArray(existingTxs) ? existingTxs : [])
      .filter((t) => !t?.isVoid)
      .map((t) => `${String(t.tanggal || t.date || '').slice(0, 10)}|${Math.round(Math.abs(Number(t.nominal ?? t.amount ?? 0)))}|${String(t.keterangan || t.description || '').trim().toLowerCase().slice(0, 40)}`)
  );

  const parsed = [];
  const duplicates = [];
  let lastDate = new Date().toISOString().slice(0, 10);
  let totalKredit = 0;
  let totalDebit = 0;
  let adminFeeCount = 0;

  const startRow = headerIdx >= 0 ? headerIdx + 1 : 0;
  for (let r = startRow; r < rows.length; r++) {
    const row = rows[r];
    if (!Array.isArray(row) || row.every((c) => !String(c || '').trim())) continue;
    const rawTgl = colTgl >= 0 ? row[colTgl] : row[0];
    const ket = String(colKet >= 0 ? row[colKet] : row[1] || '').trim();
    if (!ket || /^(saldo\s*awal|saldo\s*akhir|total|jumlah)$/i.test(ket)) continue;

    let isoDate = excelDateToIso(rawTgl);
    const isAdminFee = BANK_ADMIN_FEE_RE.test(ket);
    if (!isoDate) {
      if (isAdminFee) {
        isoDate = lastDate;
      } else {
        continue;
      }
    } else {
      lastDate = isoDate;
    }

    let nominal = 0;
    let tipe = 'KELUAR';
    if (colDebit >= 0 || colKredit >= 0) {
      const dbVal = colDebit >= 0 ? Math.abs(parseNumberId(row[colDebit])) : 0;
      const crVal = colKredit >= 0 ? Math.abs(parseNumberId(row[colKredit])) : 0;
      if (crVal > 0) {
        nominal = crVal;
        tipe = 'MASUK';
      } else if (dbVal > 0) {
        nominal = dbVal;
        tipe = 'KELUAR';
      }
    } else if (colJumlah >= 0) {
      const rawJ = String(row[colJumlah] || '');
      const val = parseNumberId(rawJ);
      const tipeCell = colTipe >= 0 ? String(row[colTipe] || '').toUpperCase() : rawJ.toUpperCase();
      nominal = Math.abs(val);
      tipe = tipeCell.includes('CR') || tipeCell.includes('KREDIT') || tipeCell.includes('MASUK') || val > 0 && !tipeCell.includes('DB') ? 'MASUK' : 'KELUAR';
    }
    if (nominal <= 0) continue;

    if (isAdminFee) {
      tipe = 'KELUAR';
      adminFeeCount += 1;
    }

    const kategori = isAdminFee ? 'Biaya Admin Bank' : tipe === 'MASUK' ? 'Penjualan' : 'Operasional';
    const dedupKey = `${isoDate}|${Math.round(nominal)}|${ket.toLowerCase().slice(0, 40)}`;
    const item = {
      tanggal: isoDate,
      keterangan: ket,
      nominal: Math.round(nominal),
      tipe,
      type: tipe === 'MASUK' ? 'in' : 'out',
      kategori,
      category: kategori,
      rekening: /mandiri/i.test(fileName) ? '1103 Mandiri Saving' : /bni/i.test(fileName) ? '1104 BNI GMEI' : '1102 Bank BCA',
      isAdminFee,
    };
    if (existingKeys.has(dedupKey)) {
      duplicates.push(item);
    } else {
      existingKeys.add(dedupKey);
      parsed.push(item);
      if (tipe === 'MASUK') totalKredit += item.nominal;
      else totalDebit += item.nominal;
    }
  }

  return { parsed, duplicates, totalKredit, totalDebit, adminFeeCount, fileName };
}

function extractReceiptMetadata({ caption = '', fileName = '', ocrText = '' }, invoices = []) {
  const combined = `${caption} ${ocrText} ${fileName}`.trim();
  const rpMatch = combined.match(/(?:rp\.?\s*|idr\s*)([0-9][0-9.,]{2,})/i) || combined.match(/\b([1-9][0-9]{0,2}(?:[.,][0-9]{3})+)\b/);
  const nominal = rpMatch ? Math.round(Math.abs(parseNumberId(rpMatch[1]))) : 0;
  const upper = combined.toUpperCase();
  const bank = upper.includes('BCA')
    ? '1102 Bank BCA'
    : upper.includes('MANDIRI')
      ? '1103 Mandiri Saving'
      : upper.includes('BNI')
        ? '1104 BNI GMEI'
        : upper.includes('BRI')
          ? 'Bank BRI'
          : upper.includes('QRIS')
            ? 'QRIS'
            : '1102 Bank BCA';
  const dateMatch = combined.match(/(\d{4}-\d{2}-\d{2}|\d{1,2}[/-]\d{1,2}[/-]\d{2,4})/);
  const tanggal = (dateMatch && excelDateToIso(dateMatch[1])) || new Date().toISOString().slice(0, 10);
  const isIncoming = /\b(dp|pelunasan|bayar\s*invoice|inv-|masuk|transfer\s*dari|pembayaran\s*customer)\b/i.test(combined);
  const tipe = isIncoming ? 'MASUK' : 'KELUAR';
  const kategori = isIncoming
    ? 'Pelunasan Invoice'
    : /\b(bensin|solar|parkir|tol)\b/i.test(combined)
      ? 'Bensin & Transportasi'
      : /\b(tinta|bahan|cup|tutup|supplier)\b/i.test(combined)
        ? 'Bahan Baku'
        : /\b(ongkir|jne|jnt|cargo|lalamove)\b/i.test(combined)
          ? 'Ongkir & Ekspedisi'
          : 'Operasional';

  const matchedInvoice =
    nominal > 0
      ? (invoices || []).find((inv) => {
          const sisa = Number(inv.sisaTagihan ?? inv.remainingAmount ?? 0);
          return sisa > 0 && Math.abs(sisa - nominal) <= 5000;
        }) || null
      : null;

  return {
    nominal,
    bank,
    tanggal,
    tipe,
    kategori,
    keterangan: caption.trim() || `Bukti transaksi (${fileName || 'foto-struk'})`,
    matchedInvoice: matchedInvoice
      ? { id: matchedInvoice.id, nomorInvoice: matchedInvoice.nomorInvoice || matchedInvoice.id, customer: matchedInvoice.customerName || 'Customer', sisa: Number(matchedInvoice.sisaTagihan ?? matchedInvoice.remainingAmount ?? 0) }
      : null,
  };
}

function normalizeRoleLocal(rawRole) {
  const r = String(rawRole || '').trim().toLowerCase();
  if (r === 'owner' || r === 'super admin' || r === 'superadmin') return 'owner';
  if (r === 'admin' || r === 'finance admin' || r === 'finance') return 'admin';
  if (r === 'operator' || r === 'warehouse staff' || r === 'staff' || r === 'kasir' || r === 'gudang') return 'operator';
  return 'operator';
}

let _lazyDbAll = null;

async function getDbAll(injectedDbAll) {
  if (typeof injectedDbAll === 'function') return injectedDbAll;
  if (!_lazyDbAll) {
    try {
      const m = await import('../db/sqlite.js');
      _lazyDbAll = m.dbAll;
    } catch {
      return () => [];
    }
  }
  return _lazyDbAll;
}

function getStockImbalanceAndLowStock(products) {
  const bodies = products.filter((p) => !p.isArchived && String(p.kategori || '').toUpperCase() !== 'TUTUP');
  const lids = products.filter((p) => !p.isArchived && String(p.kategori || '').toUpperCase() === 'TUTUP');
  const totalBodyPcs = bodies.reduce((s, p) => s + Number(p.stockQty ?? p.stokFisik ?? p.stock ?? 0), 0);
  const totalLidPcs = lids.reduce((s, p) => s + Number(p.stockQty ?? p.stokFisik ?? p.stock ?? 0), 0);
  const lowStock = products.filter((p) => {
    const qty = Number(p.stockQty ?? p.stokFisik ?? p.stock ?? 0);
    const min = Number(p.reorderPoint ?? p.minStok ?? 500);
    return !p.isArchived && qty <= min;
  });
  const remnantQty = products.reduce((s, p) => s + Number(p.stokSisaSablon ?? p.remnantQty ?? 0), 0);
  return { totalBodyPcs, totalLidPcs, deficitLid: Math.max(0, totalBodyPcs - totalLidPcs), lowStock, remnantQty };
}

function getEmployeePerformanceSummary(workOrders, gajes) {
  const list = workOrders.length > 0 ? workOrders : [];
  if (list.length === 0 && gajes.length === 0) {
    return {
      rows: [],
      summaryText: 'Belum ada data Work Order atau log shift karyawan tersinkron ke server.',
    };
  }
  const byOp = new Map();
  for (const wo of list) {
    const op = String(wo.operator || wo.karyawan || 'Operator Shift').trim();
    const cur = byOp.get(op) || { operator: op, batchCount: 0, onTimeCount: 0, targetPcs: 0, jadiPcs: 0, rejectPcs: 0 };
    cur.batchCount += 1;
    const tepat = wo.tepatWaktu !== false && String(wo.statusKetepatan || '').toLowerCase() !== 'telat';
    if (tepat) cur.onTimeCount += 1;
    cur.targetPcs += Number(wo.qtyRencana ?? wo.qty ?? 0);
    cur.jadiPcs += Number(wo.qtyJadi ?? wo.qty ?? 0);
    cur.rejectPcs += Number(wo.qtyReject ?? wo.scrapQty ?? 0);
    byOp.set(op, cur);
  }
  const rows = [...byOp.values()].map((r) => {
    const onTimePct = r.batchCount > 0 ? Math.round((r.onTimeCount / r.batchCount) * 1000) / 10 : 100;
    const totalOut = r.jadiPcs + r.rejectPcs;
    const qcYieldPct = totalOut > 0 ? Math.round((r.jadiPcs / totalOut) * 1000) / 10 : 100;
    const scorePct = Math.round(((onTimePct + qcYieldPct) / 2) * 10) / 10;
    return { ...r, onTimePct, qcYieldPct, scorePct };
  });
  const lines = rows.map(
    (r, idx) =>
      `${idx + 1}. **${r.operator}** (${r.batchCount} batch): Ketepatan Jadwal \`${r.onTimePct}%\` · Kualitas QC \`${r.qcYieldPct}%\` (Reject ${r.rejectPcs} pcs) · Skor Total \`${r.scorePct}%\``,
  );
  return { rows, summaryText: lines.join('\n') };
}

let _lazyPgAudit = null;

async function getPgAuditLogger(injectedPgAuditFn) {
  if (typeof injectedPgAuditFn === 'function') return injectedPgAuditFn;
  if (!_lazyPgAudit) {
    try {
      const m = await import('../db/postgres.js');
      _lazyPgAudit = m.pgInsertAgentAuditLog;
    } catch {
      return null;
    }
  }
  return _lazyPgAudit;
}

export function buatRouterAgentWeb({ dbAll = null, env = process.env, aiClient = null, faqCache = null, auditDeps = {} } = {}) {
  const router = Router();
  const resolvedAiClient = aiClient || buatAiClientDariEnv(env);
  const resolvedFaqCache = faqCache || createVerifiedFaqCache();

  async function writeAudit(entry) {
    const pgInsertAuditFn = await getPgAuditLogger(auditDeps?.pgInsertAuditFn);
    return recordAgentAuditLog(entry, {
      dbUpsertFn: auditDeps?.dbUpsertFn,
      pgInsertAuditFn,
    });
  }

  // Strict RBAC Zona B: Operator diblokir total (HTTP 403) dari seluruh endpoint /api/agent/*
  router.use((req, res, next) => {
    const role = normalizeRoleLocal(req.userRole || req.user?.role || 'operator');
    if (role === 'operator' || !['owner', 'admin'].includes(role)) {
      writeAudit({
        userId: req.user?.email || role,
        role,
        zone: 'zona_b',
        channel: 'web_admin',
        status: 'BLOCKED_RBAC',
        detail: `${req.method} ${req.path} ditolak 403 untuk role ${role}`,
      }).catch(() => {});
      return res.status(403).json({
        success: false,
        error: 'Akses Ditolak (403 Forbidden): Asisten Admin Zona B hanya untuk Owner dan Admin.',
      });
    }
    req.agentRole = role;
    return next();
  });

  router.get('/model', (_req, res) => {
    if (!resolvedAiClient) {
      return res.json({
        success: true,
        data: { configured: false, provider: null, activeModel: null, models: [] },
      });
    }
    return res.json({
      success: true,
      data: {
        configured: true,
        provider: resolvedAiClient.provider || (env?.NINE_ROUTER_URL ? '9router' : 'gemini'),
        activeModel: resolvedAiClient.getActiveModel?.() || null,
        models: resolvedAiClient.listModels?.() || [],
      },
    });
  });

  router.post('/model', (req, res) => {
    if (!resolvedAiClient) {
      return res.status(400).json({
        success: false,
        error: 'Client AI (9Router atau Gemini API) belum dikonfigurasi di server.',
      });
    }
    const nextModel = String(req.body?.model || '').trim();
    if (!nextModel) {
      return res.status(400).json({
        success: false,
        error: 'Field "model" wajib diisi (misal: openai/gpt-4o-mini atau gemini/gemini-2.5-flash).',
      });
    }
    if (typeof resolvedAiClient.setModel !== 'function') {
      return res.status(400).json({
        success: false,
        error: 'Client AI aktif tidak mendukung pergantian model runtime.',
      });
    }
    const updated = resolvedAiClient.setModel(nextModel);
    return res.json({
      success: true,
      data: {
        provider: resolvedAiClient.provider || '9router',
        activeModel: updated.activeModel,
        models: updated.models,
      },
    });
  });

  router.post('/chat', async (req, res) => {
    const reqStartMs = Date.now();
    const queryText = String(req.body?.message || '').trim();
    const q = queryText.toLowerCase();
    const ragRole = String(req.body?.zone || req.agentRole || 'admin').trim().toLowerCase();

    const rawJson = res.json.bind(res);
    res.json = (body) => {
      if (body?.success && body?.data && typeof body.data.content === 'string') {
        const dlp = applyOutputDlpGuard(body.data.content, ragRole);
        const cleanText = sanitizeAgentPlainText(dlp.blocked ? dlp.safeText : body.data.content);
        const outData = dlp.blocked
          ? { ...body.data, dlpBlocked: true, dlpReasons: dlp.reasons, content: cleanText }
          : { ...body.data, content: cleanText };
        writeAudit({
          userId: req.user?.email || req.userRole || 'admin',
          role: req.agentRole,
          zone: ragRole,
          channel: 'web_admin',
          toolsCalled: [outData.tool].filter(Boolean),
          latencyMs: Date.now() - reqStartMs,
          status: dlp.blocked ? 'DLP_REDACTED' : 'SUCCESS',
          dlpTriggered: dlp.blocked,
          detail: queryText.slice(0, 140),
        }).catch(() => {});
        return rawJson({ ...body, data: outData });
      }
      return rawJson(body);
    };

    const inj = detectPromptInjection(queryText);
    if (inj.detected) {
      await writeAudit({
        userId: req.user?.email || req.userRole || 'admin',
        role: req.agentRole,
        zone: ragRole,
        channel: 'web_admin',
        latencyMs: Date.now() - reqStartMs,
        status: 'BLOCKED_INJECTION',
        injectionBlocked: true,
        detail: `${inj.pattern}: ${queryText.slice(0, 120)}`,
      });
      return res.status(403).json({
        success: false,
        injectionBlocked: true,
        error: 'Permintaan diblokir oleh Prompt Injection Guard: terdeteksi upaya bypass otorisasi atau kebocoran sistem.',
      });
    }

    if (!/\b(sku-|inv-|wo-|sj-|po-|hpp|margin|omzet|piutang|hutang|invoice|stok|telat|kendala|alasan|repeat|operator|kinerja|kas|bank|mutasi|neraca)\b/i.test(q)) {
      const faq = resolvedFaqCache.lookup(queryText);
      if (faq.hit) {
        return res.json({
          success: true,
          data: {
            tool: 'verifiedFaqCache',
            cached: faq.cached,
            faqId: faq.id,
            content: faq.answer,
            actionCards: [],
          },
        });
      }
    }

    const readDb = await getDbAll(dbAll);

    const aman = (col) => {
      try {
        return readDb(col) || [];
      } catch {
        return [];
      }
    };

    const products = aman('products');
    const invoices = aman('invoices');
    const transactions = aman('transactions');
    const workOrders = aman('workOrders');
    const suratJalan = aman('suratJalan');
    const gaji = aman('gaji');

    // 0. Draf Penawaran / Invoice dari Chat Natural (Approval Gate)
    const draftPenawaran = ekstrakDraftPenawaran(queryText);
    if (draftPenawaran) {
      const { customer, produk, qty, hargaSatuan, subtotal, dp50 } = draftPenawaran;
      const tempoDate = new Date(Date.now() + 14 * 86400000).toISOString().slice(0, 10);
      return res.json({
        success: true,
        data: {
          tool: 'createDraftInvoice',
          draft: { ...draftPenawaran, jatuhTempo: tempoDate },
          content: [
            `**Draf Penawaran / Invoice (${customer})**`,
            '',
            `- Produk: **${produk}**`,
            `- Qty: \`${qty.toLocaleString('id-ID')} pcs\` @ \`Rp ${hargaSatuan.toLocaleString('id-ID')}\``,
            `- Total Penawaran: \`Rp ${subtotal.toLocaleString('id-ID')}\``,
            `- Termin DP 50%: \`Rp ${dp50.toLocaleString('id-ID')}\` (Pelunasan: ${tempoDate})`,
          ].join('\n'),
          actionCards: [
            {
              id: 'act-draft-inv',
              type: 'APPROVAL_GATE',
              title: `Buat Invoice ${customer} (Rp ${subtotal.toLocaleString('id-ID')})`,
              description: 'Review & terbitkan Invoice di modul Penjualan sebelum mengirim PDF ke customer.',
              actionLabel: 'Buka Penjualan & Terbitkan',
              tab: 'penjualan',
              approvalTitle: `Terbitkan Invoice ${customer}?`,
              approvalDescription: `Qty ${qty.toLocaleString('id-ID')} pcs · Total Rp ${subtotal.toLocaleString('id-ID')} · DP 50% Rp ${dp50.toLocaleString('id-ID')}.`,
            },
          ],
        },
      });
    }

    // 6c. Hybrid RAG Pengetahuan SOP/Runbook + Audit Kendala Produksi + Abstention Guard
    const isSopOrPolicyOrDelay = /\b(sop|prosedur|aturan|syarat|kebijakan|faq|cara|bagaimana|kenapa|retur|3-way|matching|afdruk|screen|telat|kendala|alasan|halangan|cutoff|cut-off|handover|anti-?bocor|blind\s*mode|toleransi|ppn|pph)\b/i.test(q);
    if (isSopOrPolicyOrDelay) {
      const hits = searchKnowledge(queryText, { role: ragRole, topK: 3 });
      const delayNotes = /\b(telat|kendala|alasan|halangan|produksi)\b/i.test(q)
        ? findOperationalDelayNotes(workOrders)
        : [];
      if (hits.length > 0 || delayNotes.length > 0) {
        const ragLines = hits.map(
          (h, idx) => `${idx + 1}. **[Sumber: ${h.source} — ${h.heading}]** (skor ${h.score})\n   ${h.content.replace(/\n+/g, ' ').slice(0, 260)}${h.content.length > 260 ? '…' : ''}`
        );
        const woLines = delayNotes.map(
          (d) => `- **${d.woId}** (${d.customer} · ${d.tanggal}): ${d.alasan}`
        );
        return res.json({
          success: true,
          data: {
            tool: 'hybridKnowledgeRag',
            citations: hits.map((h) => ({ source: h.source, heading: h.heading, score: h.score })),
            delayNotes,
            content: [
              '**Jawaban Berbasis Dokumen SOP & Log Operasional PT IndoPack Lestari**',
              '',
              ...(woLines.length > 0 ? ['**Catatan Kendala / Keterlambatan Work Order Live:**', ...woLines, ''] : []),
              ...(ragLines.length > 0 ? ['**Kutipan SOP / Knowledge Base:**', ...ragLines, ''] : []),
              '> *Abstention Guard: Angka transaksi hanya diambil dari database live; apabila informasi tidak tercantum di atas, data belum tersedia di sistem.*',
            ].join('\n'),
            actionCards: [],
          },
        });
      }
      if (!resolvedAiClient?.tanyaAiBebas) {
        return res.json({
          success: true,
          data: {
            tool: 'abstentionGuard',
            abstained: true,
            citations: [],
            content: 'Data belum tersedia di sistem — tidak ditemukan di database transaksi maupun knowledge base SOP PT IndoPack Lestari. Asisten tidak memperkirakan angka atau aturan yang belum tercatat.',
            actionCards: [],
          },
        });
      }
    }


    // Guard kode spesifik (SKU/INV/WO/SJ/PO) yang tidak ada di DB live maupun SOP -> Abstention Guard
    const explicitCodes = queryText.match(/\b(?:SKU|INV|WO|SJ|PO)-[A-Z0-9-]{2,}\b/gi) || [];
    if (explicitCodes.length > 0) {
      const poolLower = JSON.stringify([products, invoices, workOrders, suratJalan]).toLowerCase();
      const anyMatch = explicitCodes.some((tok) => poolLower.includes(tok.toLowerCase()));
      if (!anyMatch && searchKnowledge(explicitCodes.join(' '), { role: ragRole, topK: 1 }).length === 0) {
        return res.json({
          success: true,
          data: {
            tool: 'abstentionGuard',
            abstained: true,
            citations: [],
            content: `Data belum tersedia di sistem — kode ${explicitCodes.join(', ')} tidak ditemukan di database live maupun knowledge base SOP PT IndoPack Lestari.`,
            actionCards: [],
          },
        });
      }
    }

    // 1. Audit Ketimpangan Body vs Tutup & Stok Kritis (getStockSummary)
    if (/\b(imbalance|tutup|ketimpangan|stok|stock)\b/i.test(q)) {
      const st = getStockImbalanceAndLowStock(products);
      const lowLines = st.lowStock
        .slice(0, 5)
        .map((p) => `- **${p.namaBarang || p.nama || p.kodeBarang}**: Sisa \`${Number(p.stockQty ?? p.stokFisik ?? 0).toLocaleString('id-ID')} pcs\` (Min: ${Number(p.reorderPoint ?? p.minStok ?? 500).toLocaleString('id-ID')})`)
        .join('\n');

      const content = [
        '**Audit Ketimpangan Pasangan Body vs Tutup & Stok Gudang**',
        '',
        `- Total Stok Body: \`${st.totalBodyPcs.toLocaleString('id-ID')} pcs\``,
        `- Total Stok Tutup (Lid): \`${st.totalLidPcs.toLocaleString('id-ID')} pcs\``,
        st.deficitLid > 0
          ? `- Defisit Tutup terhadap Body: \`${st.deficitLid.toLocaleString('id-ID')} pcs\` — disarankan terbitkan PO Tutup`
          : '- Rasio Body vs Tutup saat ini seimbang.',
        st.remnantQty > 0 ? `- Stok Sisa Sablon (Over-Print): \`${st.remnantQty.toLocaleString('id-ID')} pcs\`` : null,
        lowLines ? `\n**SKU Perlu Restock (${st.lowStock.length} item):**\n${lowLines}` : '\nTidak ada SKU di bawah titik reorder.',
      ]
        .filter(Boolean)
        .join('\n');

      return res.json({
        success: true,
        data: {
          tool: 'getStockSummary',
          content,
          actionCards: [
            {
              id: 'act-po-tutup',
              type: 'APPROVAL_GATE',
              title: st.deficitLid > 0 ? `Buat PO Tutup (${st.deficitLid.toLocaleString('id-ID')} pcs)` : 'Buka Gudang & PO Supplier',
              description: 'Arahkan ke tab Gudang & PO untuk menyusun Purchase Order supplier.',
              actionLabel: 'Otorisasi & Buat PO',
              tab: 'gudang',
              approvalTitle: 'Konfirmasi Navigasi Buat PO Tutup',
              approvalDescription: 'Membuka tab Gudang & PO untuk verifikasi kebutuhan stok & menerbitkan PO ke supplier?',
            },
          ],
        },
      });
    }

    // 2. Format Note WhatsApp Jadwal Produksi (formatWhatsAppScheduleNote)
    if (/\b(wa|whatsapp|note)\b/i.test(q)) {
      const aktifWo = workOrders.slice(0, 6);
      const tgl = new Date().toISOString().slice(0, 10);
      const listBaris =
        aktifWo.length > 0
          ? aktifWo.map((w, idx) => `${idx + 1}. ${w.id || `WO-${idx + 1}`}: ${w.customer || '-'} · ${w.namaBarang || w.produk || '-'} (${Number(w.qtyRencana ?? w.qty ?? 0).toLocaleString('id-ID')} pcs) [${w.operator || 'Tim Sablon'}]`).join('\n')
          : '1. Belum ada Work Order aktif tersinkron hari ini — cek Jadwal di tab Produksi.';
      const waNote = `*JADWAL SABLON ROTARY PT INDOPACK LESTARI*\nTanggal: ${tgl}\n\n${listBaris}`;

      return res.json({
        success: true,
        data: {
          tool: 'formatWhatsAppScheduleNote',
          content: `**Draf Pesan WhatsApp Jadwal Produksi (${tgl})**:\n\n${waNote}`,
          actionCards: [
            {
              id: 'act-copy-wa',
              type: 'COPY',
              title: 'Salin Teks WhatsApp',
              description: 'Salin format jadwal resmi ke clipboard.',
              actionLabel: 'Salin Note WA',
              copyText: waNote,
            },
            {
              id: 'act-share-wa',
              type: 'WA',
              title: 'Bagikan via WhatsApp Web',
              description: 'Buka WhatsApp dengan draf jadwal terisi otomatis.',
              actionLabel: 'Bagikan ke WA',
              waText: waNote,
            },
          ],
        },
      });
    }

    // 3. Jadwal Produksi & Mesin Rotary (getProductionSchedule)
    if (/\b(schedule|jadwal|rotary|produksi)\b/i.test(q)) {
      const lines =
        workOrders.length > 0
          ? workOrders.slice(0, 6).map((w, i) => `${i + 1}. **${w.id || `WO-${i + 1}`}**: ${w.customer || '-'} · ${w.namaBarang || w.produk || '-'} (${Number(w.qtyRencana ?? w.qty ?? 0).toLocaleString('id-ID')} pcs) · Status: \`${w.status || 'ANTRIAN'}\``).join('\n')
          : 'Belum ada antrean Work Order tercatat di database server.';

      return res.json({
        success: true,
        data: {
          tool: 'getProductionSchedule',
          content: `**Jadwal Sablon Mesin Rotary (${workOrders.length} Work Order)**:\n\n${lines}`,
          actionCards: [
            {
              id: 'act-open-prod',
              type: 'NAVIGATE',
              title: 'Buka Kalender Jadwal Produksi',
              description: 'Pantau jam mulai-selesai shift & laporan progres QC.',
              actionLabel: 'Buka Produksi',
              tab: 'produksi',
            },
          ],
        },
      });
    }

    // 4. Piutang & Invoice Belum Lunas (getUnpaidInvoices)
    if (/\b(ar|aging|piutang|invoice|tagih|unpaid)\b/i.test(q)) {
      const openInv = invoices.filter((i) => Number(i.sisaTagihan ?? i.sisaPiutang ?? i.remainingAmount ?? 0) > 0 && String(i.statusPesanan || '').toLowerCase() !== 'batal');
      const totalPiutang = openInv.reduce((s, i) => s + Number(i.sisaTagihan ?? i.sisaPiutang ?? i.remainingAmount ?? 0), 0);
      const topLines = openInv
        .slice(0, 5)
        .map((i) => `- **${i.nomorInvoice || i.id}** (${i.customerName || i.customer || 'Customer'}): Sisa \`Rp ${Number(i.sisaTagihan ?? i.sisaPiutang ?? i.remainingAmount ?? 0).toLocaleString('id-ID')}\` · Tempo: ${i.jatuhTempo || '-'}`)
        .join('\n');

      return res.json({
        success: true,
        data: {
          tool: 'getUnpaidInvoices',
          content: `**Status Piutang & Faktur Belum Lunas**\n\n- Total Piutang Aktif: \`Rp ${totalPiutang.toLocaleString('id-ID')}\` (${openInv.length} faktur)\n${topLines ? `\n${topLines}` : '\nTidak ada faktur piutang berjalan.'}`,
          actionCards: [
            {
              id: 'act-open-inv',
              type: 'NAVIGATE',
              title: 'Kelola Invoice & Penagihan',
              description: 'Buka daftar faktur dan kirim pengingat WhatsApp.',
              actionLabel: 'Buka Penjualan',
              tab: 'penjualan',
            },
          ],
        },
      });
    }

    // 5. Tracking Surat Jalan (getOrderTracking)
    if (q.includes('lacak') || q.includes('track') || q.includes('resi') || q.includes('surat jalan') || q.includes('pengiriman')) {
      const latestSj = suratJalan.slice(0, 5);
      const lines = latestSj
        .map((s) => `- **${s.nomorSuratJalan || s.id}** (${s.ekspedisi || s.namaKurir || 'Kurir'}) · Status: \`${s.status || 'TERKIRIM'}\`${s.noResi ? ` · Resi: \`${s.noResi}\`` : ''}${s.platNomor ? ` · Plat: ${s.platNomor}` : ''}`)
        .join('\n');

      return res.json({
        success: true,
        data: {
          tool: 'getOrderTracking',
          content: `**Status Surat Jalan & Pengiriman (${suratJalan.length} total)**\n\n${lines || 'Belum ada Surat Jalan tercatat di server.'}`,
          actionCards: [
            {
              id: 'act-open-sj',
              type: 'NAVIGATE',
              title: 'Buka Modul Surat Jalan',
              description: 'Cetak PDF Surat Jalan, lacak BiteShip, atau konfirmasi POD.',
              actionLabel: 'Buka Surat Jalan',
              tab: 'surat_jalan',
            },
          ],
        },
      });
    }

    // 6. Performa Karyawan Shift (getEmployeePerformanceSummary)
    if (q.includes('performa') || q.includes('karyawan') || q.includes('qc') || q.includes('operator')) {
      const perf = getEmployeePerformanceSummary(workOrders, gaji);
      return res.json({
        success: true,
        data: {
          tool: 'getEmployeePerformanceSummary',
          content: `**Rekap Performa Karyawan Produksi**\n\n${perf.summaryText}`,
          rows: perf.rows,
          actionCards: [
            {
              id: 'act-open-rep',
              type: 'NAVIGATE',
              title: 'Ekspor Excel Performa Karyawan',
              description: 'Unduh workbook 2-sheet berumus di tab Laporan.',
              actionLabel: 'Buka Laporan',
              tab: 'pelanggan_laporan',
            },
          ],
        },
      });
    }

    // 6b. Data Mining RFM Customer Clustering
    if (/\b(rfm|segmentasi|churn|champion|dormant|pelanggan\s*(?:pasif|terbaik))\b/i.test(q)) {
      const rfm = analisisRfmCustomer(invoices);
      const rs = rfm.ringkasanSegmen;
      const topLines = rfm.customers
        .slice(0, 6)
        .map((c, idx) => `${idx + 1}. **${c.customer}** \`[${c.segmen}]\` · ${c.frequency}x order · Total \`Rp ${c.monetary.toLocaleString('id-ID')}\` · Terakhir ${c.recencyHari} hari lalu`)
        .join('\n');
      const sampleFollowUp = rfm.customers.find((c) => c.drafFollowUpWa)?.drafFollowUpWa || null;
      return res.json({
        success: true,
        data: {
          tool: 'analisisRfmCustomer',
          rfm,
          content: [
            `**Segmentasi RFM Pelanggan (${rfm.totalCustomer} customer)**`,
            '',
            `- Champion: \`${rs.CHAMPION}\` · Loyal: \`${rs.LOYAL}\` · At-Risk Churn: \`${rs.AT_RISK_CHURN}\` · Dormant: \`${rs.DORMANT}\``,
            topLines ? `\n${topLines}` : '\nBelum ada riwayat invoice customer tersinkron ke server.',
          ].join('\n'),
          actionCards: [
            ...(sampleFollowUp
              ? [{
                  id: 'act-rfm-wa',
                  type: 'WA',
                  title: 'Follow-Up Customer Pasif / Churn',
                  description: 'Kirim pesan sapaan repeat order via WhatsApp Web.',
                  actionLabel: 'Follow-Up WA',
                  waText: sampleFollowUp,
                }]
              : []),
            {
              id: 'act-rfm-tab',
              type: 'NAVIGATE',
              title: 'Buka Pelanggan & Harga Kontrak',
              description: 'Tinjau riwayat order dan piutang customer lengkap.',
              actionLabel: 'Buka Pelanggan',
              tab: 'pelanggan_laporan',
            },
          ],
        },
      });
    }


    // 7. Ringkasan Bisnis Nyata + Rekonsiliasi Cashflow + Diskusi Bebas Strategi/Konten (tanyaAiBebas)
    let bankAccounts = [];
    try {
      const sq = await import('../db/sqlite.js');
      const kvRow = sq.dbGet('kv', 'app_settings_bank_accounts');
      bankAccounts = Array.isArray(kvRow?.value) ? kvRow.value : Array.isArray(kvRow) ? kvRow : [];
    } catch {}

    const liveCash = computeLiveCashflowBalance(transactions, bankAccounts);
    const saldoNet = liveCash.summary.totalSaldoAktual;

    // 7a. Rekonsiliasi Saldo & Pelacak Selisih Cashflow via Chat Agent
    if (/\b(rekonsiliasi|selisih\s*saldo|rekening\s*koran|cocokkan\s*saldo)\b/i.test(q)) {
      const targetMatch = queryText.match(/(?:rp\.?\s*)([0-9][0-9.,]{3,})/i) || queryText.match(/\b([1-9][0-9]{0,2}(?:[.,][0-9]{3})+)\b/);
      const targetBankBalance = targetMatch ? Math.round(Math.abs(parseNumberId(targetMatch[1]))) : null;
      const diff = targetBankBalance !== null ? targetBankBalance - saldoNet : 0;
      const adminFeeTxs = transactions
        .filter((t) => !t?.isVoid && BANK_ADMIN_FEE_RE.test(`${t.keterangan || ''} ${t.description || ''} ${t.kategori || ''}`))
        .slice(0, 5);
      const openInvList = invoices.filter((i) => Number(i.sisaTagihan ?? i.remainingAmount ?? 0) > 0).slice(0, 3);

      const lines = [
        'Hasil Rekonsiliasi Saldo & Cashflow PT IndoPack Lestari',
        '',
        `• Saldo Buku Kas Sistem Aktual: Rp ${saldoNet.toLocaleString('id-ID')} (${liveCash.activeTxCount} transaksi aktif)`,
        `• Saldo Awal Tercatat: Rp ${liveCash.summary.totalOpening.toLocaleString('id-ID')}`,
        `• Total Pemasukan (termasuk Saldo Awal): Rp ${(liveCash.summary.totalPemasukan ?? (liveCash.summary.totalOpening + liveCash.summary.totalOpMasuk)).toLocaleString('id-ID')} · Total Pengeluaran: Rp ${(liveCash.summary.totalPengeluaran ?? liveCash.summary.totalOpKeluar).toLocaleString('id-ID')} · Arus Kas Bersih: Rp ${(liveCash.summary.totalNetKas ?? liveCash.summary.totalSaldoAktual).toLocaleString('id-ID')}`,
      ];
      if (targetBankBalance !== null) {
        lines.push(`• Saldo Akhir Rekening Koran Bank: Rp ${targetBankBalance.toLocaleString('id-ID')}`);
        lines.push(
          diff === 0
            ? '• Status Rekonsiliasi: KLOP 100% (Selisih Rp 0)'
            : `• Selisih Terdeteksi: ${diff > 0 ? '+' : '-'}Rp ${Math.abs(diff).toLocaleString('id-ID')} (${diff > 0 ? 'Bank lebih tinggi dari sistem' : 'Sistem lebih tinggi dari bank — cek biaya admin bank / transaksi keluar belum tercatat'})`
        );
      }
      if (adminFeeTxs.length > 0) {
        lines.push('');
        lines.push('Transaksi Biaya Admin Bank Terakhir:');
        for (const t of adminFeeTxs) {
          lines.push(`• ${String(t.tanggal || t.date || '').slice(0, 10)} · ${t.keterangan || t.description || 'Biaya Admin'} · Rp ${Math.abs(Number(t.nominal ?? t.amount ?? 0)).toLocaleString('id-ID')}`);
        }
      }
      if (openInvList.length > 0) {
        lines.push('');
        lines.push('Faktur Piutang Terbuka untuk Pencocokan:');
        for (const inv of openInvList) {
          lines.push(`• ${inv.nomorInvoice || inv.id} (${inv.customerName || 'Customer'}) · Sisa Rp ${Number(inv.sisaTagihan ?? inv.remainingAmount ?? 0).toLocaleString('id-ID')}`);
        }
      }

      return res.json({
        success: true,
        data: {
          tool: 'reconcileCashflow',
          saldoSistem: saldoNet,
          targetBankBalance,
          selisih: diff,
          content: lines.join('\n'),
          actionCards: [
            {
              id: 'act-rekon-cashflow',
              type: 'NAVIGATE',
              title: 'Buka Rekonsiliasi & Buku Kas',
              description: 'Cocokkan mutasi rekening koran atau buat jurnal penyesuaian.',
              actionLabel: 'Buka Cashflow',
              tab: 'keuangan',
            },
          ],
        },
      });
    }

    const openInv = invoices.filter((i) => Number(i.sisaTagihan ?? i.sisaPiutang ?? i.remainingAmount ?? 0) > 0);
    const totalPiutang = openInv.reduce((s, i) => s + Number(i.sisaTagihan ?? i.sisaPiutang ?? i.remainingAmount ?? 0), 0);
    const nilaiStok = products.reduce((s, p) => s + Number(p.stockQty ?? p.stokFisik ?? p.stock ?? 0) * Number(p.costPrice ?? p.hargaBeli ?? 0), 0);

    const ringkasanErp = {
      skuTerdaftar: products.length,
      nilaiStok,
      saldoArusKas: saldoNet,
      totalTransaksi: transactions.length,
      totalPiutang,
      fakturBelumLunas: openInv.length,
      suratJalanAktif: suratJalan.length,
      workOrderAktif: workOrders.length,
    };

    const isStrategiKonten = isPertanyaanStrategiAtauKonten(queryText);
    const ragHitsForLlm = searchKnowledge(queryText, { role: ragRole, topK: 3 });
    const delayNotesForLlm = findOperationalDelayNotes(workOrders);
    if (resolvedAiClient?.tanyaAiBebas && (isStrategiKonten || !/\b(ringkasan|bisnis|overview|dashboard)\b/i.test(q))) {
      const freeReply = await resolvedAiClient.tanyaAiBebas({
        text: queryText,
        role: req.agentRole,
        namaStaf: req.user?.email || 'Admin',
        ringkasanErp: {
          ...ringkasanErp,
          sopKnowledgeChunks: ragHitsForLlm.map((h) => ({ source: h.source, heading: h.heading, excerpt: h.content.slice(0, 260) })),
          operationalDelayNotes: delayNotesForLlm,
          abstentionGuard: 'WAJIB patuhi Abstention Guard: Jangan pernah mengarang angka/fakta di luar ringkasanErp & sopKnowledgeChunks. Jika data tidak ada, jawab: Data belum tersedia di sistem.',
        },
      });
      if (freeReply) {
        return res.json({
          success: true,
          data: {
            tool: 'tanyaAiBebas',
            freeForm: true,
            citations: ragHitsForLlm.map((h) => ({ source: h.source, heading: h.heading, score: h.score })),
            content: freeReply,
            actionCards: [
              {
                id: 'act-copy-ai',
                type: 'COPY',
                title: 'Salin Jawaban Asisten',
                description: 'Salin hasil analisa atau draf konten untuk dibagikan.',
                actionLabel: 'Salin Teks',
                copyText: freeReply,
              },
            ],
          },
        });
      }
    }

    if (isStrategiKonten && !resolvedAiClient) {
      return res.json({
        success: true,
        data: {
          tool: 'tanyaAiBebasFallback',
          requiresAiKey: true,
          content: [
            '**Mode Konsultasi Strategi & Konten (Berbasis Data Server Live)**',
            '',
            `- SKU Terdaftar: \`${products.length} item\` · Nilai Stok: \`Rp ${nilaiStok.toLocaleString('id-ID')}\``,
            `- Saldo Arus Kas: \`Rp ${saldoNet.toLocaleString('id-ID')}\` · Piutang: \`Rp ${totalPiutang.toLocaleString('id-ID')}\``,
            '',
            '> **Catatan:** Untuk mengaktifkan penalaran AI bebas (data mining lanjutan, copywriting IG/TikTok, & skrip sales B2B), isi `GEMINI_API_KEY` atau `NINE_ROUTER_API_KEY` di `.env` VPS.',
          ].join('\n'),
          actionCards: [
            {
              id: 'act-overview-fallback',
              type: 'NAVIGATE',
              title: 'Buka Ringkasan & Laporan',
              description: 'Tinjau grafik tren & ekspor data Excel untuk dianalisis.',
              actionLabel: 'Buka Laporan',
              tab: 'pelanggan_laporan',
            },
          ],
        },
      });
    }

    if (/\b(sku-|inv-|wo-|sj-|tidak-ada|unknown|misteri|mars)\b/i.test(q) || (/\b(cek|status|harga|stok)\b/i.test(q) && q.split(/\s+/).length >= 3 && searchKnowledge(queryText, { role: ragRole, topK: 1 }).length === 0)) {
      return res.json({
        success: true,
        data: {
          tool: 'abstentionGuard',
          abstained: true,
          citations: [],
          content: 'Data belum tersedia di sistem — item/dokumen atau informasi yang ditanyakan tidak ditemukan di database live maupun SOP PT IndoPack Lestari.',
          actionCards: [],
        },
      });
    }

    return res.json({
      success: true,
      data: {
        tool: 'getBusinessSummary',
        content: [
          'Ringkasan Operasional PT IndoPack Lestari (Data Server Live)',
          '',
          `• SKU Terdaftar: ${products.length} item · Estimasi Nilai Stok: Rp ${nilaiStok.toLocaleString('id-ID')}`,
          `• Saldo Arus Kas Tercatat: Rp ${saldoNet.toLocaleString('id-ID')} (${liveCash.activeTxCount} transaksi)`,
          `• Piutang Berjalan: Rp ${totalPiutang.toLocaleString('id-ID')} (${openInv.length} faktur belum lunas)`,
          `• Surat Jalan Aktif: ${suratJalan.length} dokumen`,
        ].join('\n'),
        actionCards: [
          {
            id: 'act-overview',
            type: 'NAVIGATE',
            title: 'Tinjau Ringkasan Eksekutif',
            description: 'Buka grafik arus kas & status produksi lengkap.',
            actionLabel: 'Buka Ringkasan',
            tab: 'ringkasan',
          },
        ],
      },
    });
  });

  // POST /api/agent/upload — Step 1 (Preview Deterministik) untuk Excel Pembukuan/Stok, Mutasi Bank CSV/XLSX, & Foto Bukti Transfer/Struk OCR
  router.post('/upload', agentUpload.single('file'), async (req, res) => {
    try {
      const readDb = await getDbAll(dbAll);
      const aman = (col) => {
        try { return readDb(col) || []; } catch { return []; }
      };

      const fileName = String(req.file?.originalname || req.body?.fileName || 'lampiran').trim();
      const mimeType = String(req.file?.mimetype || req.body?.mimeType || '').toLowerCase();
      const caption = String(req.body?.caption || req.body?.message || '').trim();
      const ocrText = String(req.body?.ocrText || '').trim();
      const modeHint = String(req.body?.mode || '').toLowerCase();

      let buffer = req.file?.buffer || null;
      if (!buffer && req.body?.base64) {
        const cleanB64 = String(req.body.base64).replace(/^data:[^;]+;base64,/, '');
        buffer = Buffer.from(cleanB64, 'base64');
      }
      if (!buffer || buffer.length === 0) {
        return res.status(400).json({ success: false, error: 'File lampiran kosong atau tidak terbaca.' });
      }

      const isImage = mimeType.startsWith('image/') || /\.(jpg|jpeg|png|webp)$/i.test(fileName);
      const isCsv = mimeType.includes('csv') || /\.csv$/i.test(fileName);
      const isExcel = /\.(xlsx|xls)$/i.test(fileName) || mimeType.includes('spreadsheet') || mimeType.includes('excel');
      const tokenId = `ACT-${randomUUID().slice(0, 10)}`;

      // B. Foto Bukti Transfer / Struk OCR (Step 1 Preview + Vision OCR Fallback)
      if (isImage) {
        const invoices = aman('invoices');
        let extracted = extractReceiptMetadata({ caption, fileName, ocrText }, invoices);
        if (extracted.nominal <= 0) {
          const vision = await runVisionOcrFallback(buffer, mimeType || 'image/jpeg', env);
          if (vision && Number(vision.nominal || 0) > 0) {
            const vNom = Math.round(Math.abs(Number(vision.nominal)));
            const vHint = `${vision.bank || ''} ${vision.keterangan || ''} Rp ${vNom} ${vision.tanggal || ''}`;
            extracted = extractReceiptMetadata({ caption: vHint, fileName, ocrText }, invoices);
            if (vision.tipe === 'MASUK' || vision.tipe === 'KELUAR') extracted.tipe = vision.tipe;
            if (vision.keterangan) extracted.keterangan = String(vision.keterangan).trim();
          }
        }
        await savePendingAction(tokenId, {
          kind: 'RECEIPT_OCR',
          userEmail: req.user?.email || req.agentRole,
          fileName,
          extracted,
          createdAt: Date.now(),
        });

        const lines = [
          `Pratinjau Ekstraksi Bukti Transfer / Struk (${fileName})`,
          '',
          `• Nominal Terdeteksi: ${extracted.nominal > 0 ? `Rp ${extracted.nominal.toLocaleString('id-ID')}` : 'Belum terbaca — mohon sertakan nominal di keterangan'}`,
          `• Rekening / Kanal: ${extracted.bank}`,
          `• Tanggal: ${extracted.tanggal}`,
          `• Arah Kas: ${extracted.tipe === 'MASUK' ? 'Kas Masuk' : 'Kas Keluar'}`,
          `• Saran Kategori: ${extracted.kategori}`,
          extracted.matchedInvoice
            ? `• Cocok dengan Invoice Terbuka: ${extracted.matchedInvoice.nomorInvoice} (${extracted.matchedInvoice.customer}) · Sisa Rp ${extracted.matchedInvoice.sisa.toLocaleString('id-ID')}`
            : '• Pencocokan Invoice: Tidak ada invoice terbuka dengan nominal identik (siap dicatat ke Buku Kas)',
          '',
          'Klik Konfirmasi Catat Transaksi untuk menyimpan ke Buku Kas VPS.',
        ];
        return res.json({
          success: true,
          data: {
            tool: 'agentReceiptOcrPreview',
            confirmToken: tokenId,
            extracted,
            content: sanitizeAgentPlainText(lines.join('\n')),
            actionCards: [
              {
                id: `confirm-${tokenId}`,
                type: 'CONFIRM_AGENT_ACTION',
                confirmToken: tokenId,
                title: `Konfirmasi Catat ${extracted.tipe === 'MASUK' ? 'Kas Masuk' : 'Kas Keluar'}`,
                description: `${extracted.bank} · Rp ${extracted.nominal.toLocaleString('id-ID')} (${extracted.kategori})`,
                actionLabel: 'Konfirmasi Catat',
              },
            ],
          },
        });
      }

      // A / C. File Excel atau CSV
      if (isExcel || isCsv) {
        const fileHash = computeSha256(buffer);
        const treatAsMutasi = isCsv || modeHint === 'mutasi' || /mutasi|rekening|koran|bca|mandiri|bni/i.test(`${fileName} ${caption}`);

        // C. Impor Massal Mutasi Bank (Step 1 Preview)
        if (treatAsMutasi) {
          const existingTxs = aman('transactions');
          const mutasi = parseMutasiBankBuffer(buffer, fileName, existingTxs);
          await savePendingAction(tokenId, {
            kind: 'BANK_MUTASI',
            userEmail: req.user?.email || req.agentRole,
            fileName,
            fileHash,
            mutasi,
            createdAt: Date.now(),
          });

          const lines = [
            `Pratinjau Impor Massal Mutasi Bank (${fileName})`,
            '',
            `• Transaksi Baru Siap Impor: ${mutasi.parsed.length} baris`,
            `• Transaksi Duplikat Dilewati: ${mutasi.duplicates.length} baris`,
            `• Total Kredit (Masuk): Rp ${mutasi.totalKredit.toLocaleString('id-ID')}`,
            `• Total Debit (Keluar): Rp ${mutasi.totalDebit.toLocaleString('id-ID')}`,
            `• Baris Biaya Admin Bank Terdeteksi: ${mutasi.adminFeeCount} baris (otomatis dimasukkan agar saldo klop)`,
            `• Sidik Jari File (SHA-256): ${fileHash.slice(0, 12)}`,
            '',
            mutasi.parsed.length > 0
              ? 'Klik Konfirmasi Impor Mutasi untuk menyimpan seluruh transaksi baru ke Cashflow VPS.'
              : 'Tidak ada baris mutasi baru yang perlu diimpor.',
          ];
          return res.json({
            success: true,
            data: {
              tool: 'agentBankMutasiPreview',
              confirmToken: tokenId,
              summary: {
                newCount: mutasi.parsed.length,
                duplicateCount: mutasi.duplicates.length,
                totalKredit: mutasi.totalKredit,
                totalDebit: mutasi.totalDebit,
                adminFeeCount: mutasi.adminFeeCount,
              },
              content: sanitizeAgentPlainText(lines.join('\n')),
              actionCards:
                mutasi.parsed.length > 0
                  ? [
                      {
                        id: `confirm-${tokenId}`,
                        type: 'CONFIRM_AGENT_ACTION',
                        confirmToken: tokenId,
                        title: `Konfirmasi Impor ${mutasi.parsed.length} Mutasi Bank`,
                        description: `Kredit Rp ${mutasi.totalKredit.toLocaleString('id-ID')} · Debit Rp ${mutasi.totalDebit.toLocaleString('id-ID')}`,
                        actionLabel: 'Konfirmasi Impor Mutasi',
                      },
                    ]
                  : [],
            },
          });
        }

        // A. Impor File Pembukuan & Stok 5-Modul via erpExcelImporter (Step 1 Preview)
        const staged = await stageErpExcelImport({
          buffer,
          filename: fileName,
          role: req.agentRole,
        });
        if (!staged.ok) {
          return res.json({
            success: true,
            data: {
              tool: 'agentExcelImportPreview',
              content: sanitizeAgentPlainText(staged.message || 'Format Excel tidak dikenali atau sudah pernah diimpor.'),
              actionCards: [],
            },
          });
        }
        await savePendingAction(tokenId, {
          kind: 'ERP_EXCEL',
          userEmail: req.user?.email || req.agentRole,
          fileName,
          staged,
          createdAt: Date.now(),
        });
        return res.json({
          success: true,
          data: {
            tool: 'agentExcelImportPreview',
            confirmToken: tokenId,
            fileHash: staged.fileHash,
            kind: staged.kind,
            content: sanitizeAgentPlainText(staged.previewText || `Pratinjau impor ${fileName} siap dikonfirmasi.`),
            actionCards: [
              {
                id: `confirm-${tokenId}`,
                type: 'CONFIRM_AGENT_ACTION',
                confirmToken: tokenId,
                title: `Konfirmasi Impor ${fileName}`,
                description: 'Simpan atomik ke database VPS (anti-duplikasi SHA-256 aktif).',
                actionLabel: 'Konfirmasi Impor',
              },
            ],
          },
        });
      }

      return res.status(400).json({
        success: false,
        error: 'Format file tidak didukung. Unggah .xlsx, .xls, .csv, atau foto .jpg/.png/.webp.',
      });
    } catch (err) {
      return res.status(500).json({
        success: false,
        error: `Gagal memproses lampiran: ${err.message}`,
      });
    }
  });

  // POST /api/agent/confirm-action — Step 2 (Commit Atomik setelah Approval Gate, 100% PM2 Cluster-Safe)
  router.post('/confirm-action', async (req, res) => {
    const tokenId = String(req.body?.confirmToken || '').trim();
    const stagedItem = await consumePendingAction(tokenId);
    if (!stagedItem) {
      return res.status(404).json({
        success: false,
        error: 'Token konfirmasi tidak ditemukan atau sudah kedaluwarsa. Unggah ulang file untuk pratinjau baru.',
      });
    }

    try {
      const sq = await import('../db/sqlite.js');
      const dh = await import('../utils/dataHelpers.js');

      if (stagedItem.kind === 'ERP_EXCEL') {
        const result = await commitErpExcelImport(stagedItem.staged, {
          user: req.user?.email || req.agentRole,
        });
        return res.json({
          success: true,
          data: {
            tool: 'agentExcelImportCommit',
            content: sanitizeAgentPlainText(result.summaryText || `Impor ${stagedItem.fileName} berhasil disimpan ke database VPS.`),
            actionCards: [],
          },
        });
      }

      if (stagedItem.kind === 'BANK_MUTASI') {
        const rows = stagedItem.mutasi.parsed || [];
        const nowIso = new Date().toISOString();
        for (const item of rows) {
          const id = `TRX-MUT-${randomUUID().slice(0, 8)}`;
          sq.dbUpsert('transactions', id, {
            id,
            tanggal: item.tanggal,
            date: item.tanggal,
            type: item.type,
            tipe: item.tipe,
            nominal: item.nominal,
            amount: item.nominal,
            kategori: item.kategori,
            category: item.category,
            keterangan: item.keterangan,
            description: item.keterangan,
            rekening: item.rekening,
            source: 'AGENT_MUTASI_IMPORT',
            createdBy: req.user?.email || req.agentRole,
            createdAt: nowIso,
          });
        }
        dh.appendAuditLog?.('AGENT_MUTASI_IMPORT', `Impor ${rows.length} transaksi mutasi dari ${stagedItem.fileName}`, req.user?.email);
        return res.json({
          success: true,
          data: {
            tool: 'agentBankMutasiCommit',
            savedCount: rows.length,
            content: sanitizeAgentPlainText(
              `Impor Mutasi Bank Selesai (${stagedItem.fileName})\n\n• ${rows.length} transaksi baru berhasil disimpan ke Buku Kas Cashflow.\n• ${stagedItem.mutasi.duplicates.length} transaksi duplikat dilewati otomatis.\n• Saldo aktual rekening langsung diperbarui.`
            ),
            actionCards: [
              { id: 'act-open-cf', type: 'NAVIGATE', title: 'Lihat Buku Kas Cashflow', description: 'Periksa mutasi yang baru masuk.', actionLabel: 'Buka Cashflow', tab: 'keuangan' },
            ],
          },
        });
      }

      if (stagedItem.kind === 'RECEIPT_OCR') {
        const ex = stagedItem.extracted;
        const id = `TRX-OCR-${randomUUID().slice(0, 8)}`;
        const nowIso = new Date().toISOString();
        sq.dbUpsert('transactions', id, {
          id,
          tanggal: ex.tanggal,
          date: ex.tanggal,
          type: ex.tipe === 'MASUK' ? 'in' : 'out',
          tipe: ex.tipe,
          nominal: ex.nominal,
          amount: ex.nominal,
          kategori: ex.kategori,
          category: ex.kategori,
          keterangan: ex.keterangan,
          description: ex.keterangan,
          rekening: ex.bank,
          source: 'AGENT_RECEIPT_OCR',
          createdBy: req.user?.email || req.agentRole,
          createdAt: nowIso,
        });
        dh.appendAuditLog?.('AGENT_RECEIPT_OCR', `Catat struk OCR ${id} Rp ${ex.nominal.toLocaleString('id-ID')} (${ex.bank})`, req.user?.email);
        return res.json({
          success: true,
          data: {
            tool: 'agentReceiptOcrCommit',
            transactionId: id,
            content: sanitizeAgentPlainText(
              `Transaksi Bukti Transfer / Struk Tersimpan\n\n• ID Transaksi: ${id}\n• Nominal: Rp ${ex.nominal.toLocaleString('id-ID')}\n• Rekening: ${ex.bank}\n• Kategori: ${ex.kategori}\n• Tanggal: ${ex.tanggal}`
            ),
            actionCards: [
              { id: 'act-open-cf2', type: 'NAVIGATE', title: 'Buka Buku Kas Cashflow', description: 'Transaksi sudah tercatat di saldo aktual.', actionLabel: 'Buka Cashflow', tab: 'keuangan' },
            ],
          },
        });
      }

      return res.status(400).json({ success: false, error: 'Tipe aksi konfirmasi tidak dikenali.' });
    } catch (err) {
      return res.status(500).json({ success: false, error: `Gagal mengeksekusi konfirmasi: ${err.message}` });
    }
  });

  return router;
}
