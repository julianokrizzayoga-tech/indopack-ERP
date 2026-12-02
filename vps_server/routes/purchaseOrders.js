import { createHash, randomUUID } from 'node:crypto';
import { link, mkdir, readFile, unlink, writeFile } from 'node:fs/promises';
import path from 'node:path';
import express from 'express';
import { dbAll as defaultDbAll, dbGet as defaultDbGet, dbUpsert as defaultDbUpsert } from '../db/sqlite.js';
import { appendAuditLog as defaultAppendAuditLog, appendJournal as defaultAppendJournal } from '../utils/dataHelpers.js';
import { isDateInLockedPeriod as defaultIsDateInLockedPeriod, normalizeRole, requireRole as defaultRequireRole } from '../middleware/security.js';

const MAX_DOC_BYTES = 5 * 1024 * 1024;
const ALLOWED_DOC_CATEGORIES = new Set(['surat_jalan', 'faktur_supplier', 'fisik_qc']);
const rawDocUpload = express.raw({
  type: 'application/octet-stream',
  limit: MAX_DOC_BYTES,
  inflate: false
});

function getPoDocsDir() {
  if (process.env.PO_DOCS_DIR && path.isAbsolute(process.env.PO_DOCS_DIR)) {
    return process.env.PO_DOCS_DIR;
  }
  const buktiDir = process.env.BUKTI_KAS_DIR && path.isAbsolute(process.env.BUKTI_KAS_DIR)
    ? process.env.BUKTI_KAS_DIR
    : '/var/www/indopack/admin/server/data/bukti_kas';
  return path.join(path.dirname(buktiDir), 'po_docs');
}

function detectDocMime(buf) {
  if (!Buffer.isBuffer(buf) || buf.length < 4) return null;
  if (buf.subarray(0, 5).toString() === '%PDF-') return 'application/pdf';
  if (buf.length >= 8 && buf.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) return 'image/png';
  if (buf[0] === 255 && buf[1] === 216 && buf[2] === 255) return 'image/jpeg';
  if (buf.length >= 12 && buf.subarray(0, 4).toString() === 'RIFF' && buf.subarray(8, 12).toString() === 'WEBP') return 'image/webp';
  return null;
}

function sanitizeFileName(rawName, mime) {
  const extMap = {
    'application/pdf': '.pdf',
    'image/png': '.png',
    'image/jpeg': '.jpg',
    'image/webp': '.webp'
  };
  const fallback = `dokumen${extMap[mime] || ''}`;
  const base = path.basename(String(rawName || fallback))
    .replace(/[\r\n"\\/:*?<>|]+/g, '_')
    .trim();
  return base || fallback;
}

function isOperatorRole(req) {
  return normalizeRole(req?.userRole || 'operator') === 'operator';
}

function normKey(v) {
  return String(v || '').trim().toLowerCase();
}

function findProductByRef(products, ref) {
  const idKey = normKey(typeof ref === 'object' ? (ref.productId || ref.id) : ref);
  const skuKey = normKey(typeof ref === 'object' ? (ref.sku || ref.kodeBarang) : ref);
  return products.find((p) => {
    const pId = normKey(p.id);
    const pSku = normKey(p.sku || p.kodeBarang);
    return (idKey && (pId === idKey || pSku === idKey)) || (skuKey && (pId === skuKey || pSku === skuKey));
  }) || null;
}

function normalizeSupplyCategories(extra = {}, existing = null) {
  const parseList = (raw) => {
    if (Array.isArray(raw)) {
      return raw.map((x) => String(x || '').trim()).filter(Boolean);
    }
    if (typeof raw === 'string' && raw.trim()) {
      return raw.split(/[;,]+/).map((x) => x.trim()).filter(Boolean);
    }
    return null;
  };

  let list = parseList(extra.supplyCategories);
  if (list === null && extra.kategoriPemasok !== undefined) {
    list = parseList(extra.kategoriPemasok);
  }
  if (list === null) {
    list = parseList(existing?.supplyCategories) || parseList(existing?.kategoriPemasok) || ['Cup PP'];
  }
  const seen = new Set();
  const unique = [];
  for (const item of list) {
    const k = normKey(item);
    if (!k || seen.has(k)) continue;
    seen.add(k);
    unique.push(item);
  }
  return unique.length > 0 ? unique : ['Cup PP'];
}

function normalizePricelistArray(rawList = [], defaultLeadTime = 3) {
  if (!Array.isArray(rawList)) return [];
  const today = new Date().toISOString().slice(0, 10);
  const byKey = new Map();
  for (const raw of rawList) {
    if (!raw || typeof raw !== 'object') continue;
    const sku = String(raw.sku || raw.kodeBarang || raw.productId || '').trim();
    const namaBarang = String(raw.namaBarang || raw.nama || raw.name || sku || '').trim();
    if (!sku && !namaBarang) continue;
    const k = normKey(sku || raw.productId || namaBarang);
    const hargaBeli = Math.max(0, Number(raw.hargaBeli ?? raw.hargaPo ?? raw.harga ?? 0));
    byKey.set(k, {
      id: String(raw.id || `PL-${Buffer.from(k).toString('hex').slice(0, 8)}`),
      productId: String(raw.productId || ''),
      sku: sku || namaBarang,
      namaBarang: namaBarang || sku,
      hargaBeli,
      moq: Math.max(1, Math.round(Number(raw.moq ?? 1000) || 1000)),
      leadTimeHari: Math.max(1, Math.round(Number(raw.leadTimeHari ?? defaultLeadTime ?? 3) || 3)),
      diskonPersen: Math.max(0, Number(raw.diskonPersen || 0)),
      ongkirPerPcs: Math.max(0, Number(raw.ongkirPerPcs || 0)),
      updatedAt: String(raw.updatedAt || today).slice(0, 10)
    });
  }
  return Array.from(byKey.values());
}

export function buatRouterPurchaseOrders(opts = {}) {
  const dbAll = opts.dbAllFn || opts.dbAll || defaultDbAll;
  const dbGet = opts.dbGetFn || opts.dbGet || defaultDbGet;
  const dbUpsert = opts.dbUpsertFn || opts.dbUpsert || defaultDbUpsert;
  const appendAuditLog = opts.appendAuditLogFn || opts.appendAuditLog || defaultAppendAuditLog;
  const appendJournal = opts.appendJournalFn || opts.appendJournal || defaultAppendJournal;
  const isDateInLockedPeriod = opts.isDateInLockedPeriodFn || opts.isDateInLockedPeriod || defaultIsDateInLockedPeriod;
  const requireRole = opts.requireRoleFn || opts.requireRole || defaultRequireRole;

  const router = express.Router();

function normalizeDocRef(doc) {
  if (!doc) return null;
  if (typeof doc === 'string') {
    const id = doc.trim();
    if (!/^[a-f0-9]{64}$/.test(id)) return null;
    const meta = dbGet('poDocuments', id);
    return meta ? { id: meta.id, category: meta.category, mime: meta.mime, fileName: meta.fileName, uploadedAt: meta.uploadedAt } : { id };
  }
  if (typeof doc === 'object' && /^[a-f0-9]{64}$/.test(String(doc.id || ''))) {
    const meta = dbGet('poDocuments', doc.id);
    return {
      id: doc.id,
      category: meta?.category || doc.category || '',
      mime: meta?.mime || doc.mime || '',
      fileName: meta?.fileName || doc.fileName || '',
      uploadedAt: meta?.uploadedAt || doc.uploadedAt || ''
    };
  }
  return null;
}

function normalizeDocsPayload(docsInput = {}, fallback = {}) {
  const sj = normalizeDocRef(docsInput?.suratJalan ?? docsInput?.surat_jalan ?? fallback?.suratJalan);
  const fk = normalizeDocRef(docsInput?.fakturSupplier ?? docsInput?.faktur_supplier ?? fallback?.fakturSupplier);
  const qc = normalizeDocRef(docsInput?.fisikQc ?? docsInput?.fisik_qc ?? fallback?.fisikQc);
  return {
    suratJalan: sj,
    fakturSupplier: fk,
    fisikQc: qc
  };
}

function sanitizeReceiptForOperator(receipt) {
  if (!receipt || typeof receipt !== 'object') return null;
  const {
    supplierId,
    supplierName,
    noFakturSupplier,
    tanggalFaktur,
    jatuhTempo,
    ongkirTotal,
    subtotalBarang,
    grandTotal,
    matchingStatus,
    selisihNominal,
    hutangId,
    docs,
    items,
    ...rest
  } = receipt;

  return {
    ...rest,
    supplierName: 'Supplier PO',
    docs: {
      suratJalan: docs?.suratJalan || null,
      fisikQc: docs?.fisikQc || null,
      fakturSupplier: null
    },
    items: (Array.isArray(items) ? items : []).map((it) => ({
      productId: it.productId,
      sku: it.sku,
      nama: it.nama,
      qtyPesan: Number(it.qtyPesan || 0),
      qtyBagus: Number(it.qtyBagus || 0),
      qtyReject: Number(it.qtyReject || 0),
      saldoSebelum: Number(it.saldoSebelum || 0),
      saldoSesudah: Number(it.saldoSesudah || 0)
    }))
  };
}

function sanitizePoForOperator(po) {
  if (!po || typeof po !== 'object') return null;
  const {
    supplierId,
    supplier,
    supplierName,
    ongkirTotal,
    totalEstimasi,
    subtotalBarang,
    grandTotal,
    items,
    receipts,
    ...rest
  } = po;
  return {
    ...rest,
    supplier: 'Supplier PO',
    items: (Array.isArray(items) ? items : []).map((it) => ({
      productId: it.productId,
      sku: it.sku,
      nama: it.nama,
      qtyPesan: Number(it.qtyPesan ?? it.qtyPcs ?? 0),
      qtyDiterima: Number(it.qtyDiterima || 0),
      qtyReject: Number(it.qtyReject || 0)
    })),
    ...(Array.isArray(receipts) ? { receipts: receipts.map(sanitizeReceiptForOperator) } : {})
  };
}

function upsertSupplierRecord(rawName, extra = {}) {
  const cleanName = String(rawName || '').trim();
  if (!cleanName) return null;
  const existingList = dbAll('suppliers');
  const existing = existingList.find((s) => normKey(s.name) === normKey(cleanName));
  const id = existing?.id || `SUP-${Buffer.from(normKey(cleanName)).toString('hex').slice(0, 12)}`;
  const supplyCategories = normalizeSupplyCategories(extra, existing);
  const leadTimeDays = extra.leadTimeDays !== undefined
    ? Math.max(1, parseInt(extra.leadTimeDays, 10) || 7)
    : Number(existing?.leadTimeDays ?? 7);
  const pricelist = extra.pricelist !== undefined
    ? normalizePricelistArray(extra.pricelist, leadTimeDays)
    : normalizePricelistArray(existing?.pricelist || [], leadTimeDays);
  const pickStr = (key, fallback = '') =>
    extra[key] !== undefined ? String(extra[key] || '').trim() : String(existing?.[key] ?? fallback);

  const record = {
    id,
    name: existing?.name || cleanName,
    phone: pickStr('phone'),
    email: pickStr('email'),
    address: pickStr('address'),
    city: pickStr('city'),
    npwp: pickStr('npwp'),
    statusPkp: pickStr('statusPkp', 'PKP') || 'PKP',
    picName: pickStr('picName'),
    picRole: pickStr('picRole', 'Sales') || 'Sales',
    terminDefault: pickStr('terminDefault', 'tempo14') || 'tempo14',
    bankName: pickStr('bankName', 'BCA') || 'BCA',
    bankAcc: pickStr('bankAcc'),
    nameAcc: pickStr('nameAcc'),
    notes: pickStr('notes'),
    leadTimeDays,
    supplyCategories,
    kategoriPemasok: supplyCategories.join(', '),
    contacts: Array.isArray(extra.contacts)
      ? extra.contacts
      : (Array.isArray(existing?.contacts) ? existing.contacts : []),
    pricelist,
    createdAt: existing?.createdAt || new Date().toISOString(),
    updatedAt: new Date().toISOString()
  };
  dbUpsert('suppliers', id, record);

  // Sync ke kv app_settings_suppliers agar kompatibel dengan dropdown yang sudah ada
  const settingRow = dbGet('kv', 'app_settings_suppliers');
  const currentNames = Array.isArray(settingRow?.value) ? [...settingRow.value] : [];
  if (!currentNames.some((n) => normKey(n) === normKey(record.name))) {
    currentNames.unshift(record.name);
    dbUpsert('kv', 'app_settings_suppliers', {
      id: 'app_settings_suppliers',
      value: currentNames,
      updatedAt: new Date().toISOString()
    });
  }
  return record;
}

function syncSupplierPricelistFromItems(supplierName, items = [], fallbackLeadTime = null) {
  const cleanName = String(supplierName || '').trim();
  if (!cleanName || !Array.isArray(items) || items.length === 0) return null;
  const sup = upsertSupplierRecord(cleanName);
  if (!sup) return null;

  const today = new Date().toISOString().slice(0, 10);
  const currentList = normalizePricelistArray(sup.pricelist || [], fallbackLeadTime || sup.leadTimeDays || 3);
  const byKey = new Map(currentList.map((pl) => [normKey(pl.sku || pl.productId || pl.namaBarang), pl]));
  let changed = false;

  for (const it of items) {
    if (!it || typeof it !== 'object') continue;
    const harga = Number(it.hargaFakturAktual ?? it.hargaBeli ?? it.hargaPo ?? it.hargaEfektifDasar ?? 0);
    if (harga <= 0) continue;
    const sku = String(it.sku || it.productId || '').trim();
    const namaBarang = String(it.nama || it.namaBarang || it.name || sku || '').trim();
    if (!sku && !namaBarang) continue;

    const kSku = sku ? normKey(sku) : '';
    const kProd = it.productId ? normKey(it.productId) : '';
    const kNama = namaBarang ? normKey(namaBarang) : '';
    const existingEntry =
      (kSku && byKey.get(kSku)) ||
      (kProd && Array.from(byKey.values()).find((x) => normKey(x.productId) === kProd || normKey(x.sku) === kProd)) ||
      (kNama && Array.from(byKey.values()).find((x) => normKey(x.namaBarang) === kNama));

    const mapKey = existingEntry
      ? normKey(existingEntry.sku || existingEntry.productId || existingEntry.namaBarang)
      : normKey(sku || kProd || namaBarang);

    byKey.set(mapKey, {
      id: existingEntry?.id || `PL-${Buffer.from(mapKey).toString('hex').slice(0, 8)}`,
      productId: String(it.productId || existingEntry?.productId || ''),
      sku: existingEntry?.sku || sku || namaBarang,
      namaBarang: namaBarang || existingEntry?.namaBarang || sku,
      hargaBeli: Math.round(harga),
      moq: existingEntry?.moq || Math.max(1, Math.round(Number(it.qtyPesan || it.qtyBagus || 1000) || 1000)),
      leadTimeHari: existingEntry?.leadTimeHari || Math.max(1, Number(fallbackLeadTime || sup.leadTimeDays || 3)),
      diskonPersen: Number(existingEntry?.diskonPersen || 0),
      ongkirPerPcs: Number(existingEntry?.ongkirPerPcs || 0),
      updatedAt: today
    });
    changed = true;
  }

  if (!changed) return sup;
  return upsertSupplierRecord(sup.name, { pricelist: Array.from(byKey.values()) });
}

function computeAllocatedItems(rawItems, ongkirTotal, poItems = [], hasFaktur = false, products = []) {
  const ongkir = Math.max(0, Math.round(Number(ongkirTotal) || 0));
  const normalized = rawItems.map((it) => {
    const prod = findProductByRef(products, it);
    const productId = String(prod?.id || it.productId || it.sku || '');
    const sku = String(prod?.sku || prod?.kodeBarang || it.sku || productId);
    const nama = String(prod?.name || prod?.nama || prod?.namaBarang || it.nama || sku || 'SKU');
    const matchedPo = poItems.find(
      (p) => (productId && normKey(p.productId) === normKey(productId)) || (sku && normKey(p.sku) === normKey(sku))
    );
    const qtyPesan = Math.max(0, Math.round(Number(it.qtyPesan ?? matchedPo?.qtyPesan ?? matchedPo?.qtyPcs ?? 0)));
    const qtyBagus = Math.max(0, Math.round(Number(it.qtyBagus ?? it.qty ?? it.qtyTerima ?? 0)));
    const qtyReject = Math.max(0, Math.round(Number(it.qtyReject ?? 0)));
    const hargaPo = Math.max(0, Number(it.hargaPo ?? matchedPo?.hargaPo ?? matchedPo?.hargaBeli ?? matchedPo?.hargaPerPcs ?? 0));
    const hasActualInput = it.hargaFakturAktual !== undefined && it.hargaFakturAktual !== null && it.hargaFakturAktual !== '';
    const hargaFakturAktual = hasActualInput
      ? Math.max(0, Number(it.hargaFakturAktual))
      : hasFaktur
        ? Math.max(0, Number(it.hargaBeli ?? hargaPo))
        : null;
    const hargaEfektifDasar = hargaFakturAktual !== null ? hargaFakturAktual : hargaPo;
    const nilai = qtyBagus * hargaEfektifDasar;
    return {
      productId,
      sku,
      nama,
      qtyPesan,
      qtyBagus,
      qtyReject,
      hargaPo,
      hargaFakturAktual,
      hargaEfektifDasar,
      nilai
    };
  });

  const subtotalBarang = normalized.reduce((s, r) => s + r.nilai, 0);
  const count = normalized.length || 1;
  const allocated = normalized.map((r) => {
    const proporsi = subtotalBarang > 0 ? r.nilai / subtotalBarang : 1 / count;
    const alokasiOngkir = Math.round(ongkir * proporsi);
    const hppEfektif = r.qtyBagus > 0 ? Math.round((r.nilai + alokasiOngkir) / r.qtyBagus) : Math.round(r.hargaEfektifDasar);
    const hargaBeli = Math.round(r.hargaEfektifDasar);
    return {
      ...r,
      hargaBeli,
      alokasiOngkir,
      hppEfektif
    };
  });

  return {
    items: allocated,
    subtotalBarang,
    ongkirTotal: ongkir,
    grandTotal: subtotalBarang + ongkir
  };
}

function computeThreeWayMatch(items, noFakturSupplier, docs) {
  const hasFaktur =
    Boolean(String(noFakturSupplier || '').trim()) ||
    Boolean(docs?.fakturSupplier?.id) ||
    items.some((it) => it.hargaFakturAktual !== null && it.hargaFakturAktual !== undefined);

  const selisihQty = items.reduce((s, it) => {
    const pesan = Number(it.qtyPesan || 0);
    return pesan > 0 ? s + (Number(it.qtyBagus || 0) - pesan) : s;
  }, 0);
  const totalReject = items.reduce((s, it) => s + Number(it.qtyReject || 0), 0);
  const selisihNominal = items.reduce((s, it) => {
    const aktual = it.hargaFakturAktual !== null && it.hargaFakturAktual !== undefined ? Number(it.hargaFakturAktual) : Number(it.hargaPo || 0);
    return s + Number(it.qtyBagus || 0) * (aktual - Number(it.hargaPo || 0));
  }, 0);

  let matchingStatus = 'MENUNGGU_FAKTUR';
  if (hasFaktur) {
    if (selisihNominal !== 0) {
      matchingStatus = 'SELISIH_HARGA';
    } else if ((items.some((it) => Number(it.qtyPesan || 0) > 0) && selisihQty !== 0) || totalReject > 0) {
      matchingStatus = 'SELISIH_QTY';
    } else {
      matchingStatus = 'MATCHED';
    }
  }

  const totalPoNominal = items.reduce((s, it) => s + Number(it.qtyPesan || it.qtyBagus || 0) * Number(it.hargaPo || 0), 0);
  const totalPoQty = items.reduce((s, it) => s + Number(it.qtyPesan || 0), 0);
  const nominalVariancePct = totalPoNominal > 0 ? Number(((Math.abs(selisihNominal) / totalPoNominal) * 100).toFixed(2)) : 0;
  const qtyVariancePct = totalPoQty > 0 ? Number(((Math.abs(selisihQty) / totalPoQty) * 100).toFixed(2)) : 0;
  const exceedsTolerance2Pct = Boolean(hasFaktur && (nominalVariancePct > 2 || qtyVariancePct > 2));
  const toleranceStatus = !hasFaktur
    ? 'MENUNGGU_FAKTUR'
    : exceedsTolerance2Pct
      ? 'HOLD_SELISIH_DIATAS_2PCT'
      : (selisihNominal !== 0 || selisihQty !== 0)
        ? 'SELISIH_TOLERANSI_2PCT'
        : 'COCOK_3_ARAH';
  return { hasFaktur, matchingStatus, toleranceStatus, nominalVariancePct, qtyVariancePct, exceedsTolerance2Pct, selisihQty, selisihNominal, totalReject };
}

function updateProductFifoStock({ items, isInitialReceive, updateCostPrice, noPo, noFakturSupplier, tanggalTerima, receiptId, supplierName }) {
  const products = dbAll('products');
  const enriched = [];

  for (const row of items) {
    const prod = findProductByRef(products, row);
    let saldoSebelum = Number(row.saldoSebelum || 0);
    let saldoSesudah = Number(row.saldoSesudah || 0);

    if (prod) {
      const currentStock = Number(prod.stock ?? prod.stockQty ?? 0);
      if (isInitialReceive) {
        saldoSebelum = currentStock;
        saldoSesudah = currentStock + Number(row.qtyBagus || 0);
        prod.stock = saldoSesudah;
      } else {
        saldoSebelum = Number(row.saldoSebelum ?? currentStock);
        saldoSesudah = Number(row.saldoSesudah ?? currentStock);
      }

      if (updateCostPrice && Number(row.hppEfektif || 0) > 0) {
        prod.costPrice = Number(row.hppEfektif);
      }

      const batches = Array.isArray(prod.fifoBatches) ? [...prod.fifoBatches] : [];
      const existingBatchIdx = batches.findIndex((b) => b.batchId === receiptId);
      const batchEntry = {
        batchId: receiptId,
        noPo,
        noFakturSupplier: noFakturSupplier || '',
        tanggal: tanggalTerima,
        qtyMasuk: Number(row.qtyBagus || 0),
        sisaQty: existingBatchIdx >= 0 ? Number(batches[existingBatchIdx].sisaQty ?? row.qtyBagus) : Number(row.qtyBagus || 0),
        qtyReject: Number(row.qtyReject || 0),
        hargaBeli: Number(row.hargaBeli || 0),
        hppEfektif: Number(row.hppEfektif || 0),
        ongkirAlokasi: Number(row.alokasiOngkir || 0),
        supplierName: supplierName || ''
      };
      if (existingBatchIdx >= 0) {
        batches[existingBatchIdx] = batchEntry;
      } else {
        batches.unshift(batchEntry);
      }
      prod.fifoBatches = batches.slice(0, 100);
      prod.updatedAt = new Date().toISOString();
      dbUpsert('products', String(prod.id || prod.kodeBarang), prod);
    }

    enriched.push({
      ...row,
      saldoSebelum,
      saldoSesudah
    });
  }

  return enriched;
}

function syncHutangForReceipt({ receipt, hasFaktur, isInitialReceive, buatHutangGrni, userEmail }) {
  const existingHutang = receipt.hutangId ? dbGet('hutangPiutang', receipt.hutangId) : null;
  if (!isInitialReceive && !existingHutang && Number(receipt.grandTotal || 0) <= 0) {
    return null;
  }
  if (isInitialReceive && buatHutangGrni === false) {
    return null;
  }
  const total = Number(receipt.grandTotal || 0);
  if (total <= 0 && !existingHutang) return null;

  const hutangId = existingHutang?.id || `HP-PO-${receipt.id}`;
  const sudahBayar = Number(existingHutang?.sudahBayar || 0);
  const sisa = Math.max(0, total - sudahBayar);
  const matchingStage =
    receipt.matchingStatus === 'MATCHED'
      ? 'MATCHED_SIAP_BAYAR'
      : hasFaktur
        ? 'SELISIH_MATCHING'
        : 'MENUNGGU_TAGIHAN';

  const statusText =
    sisa <= 0 && total > 0
      ? 'Done'
      : receipt.matchingStatus === 'MATCHED'
        ? 'Matched (Siap Bayar)'
        : hasFaktur
          ? `Selisih Rp ${Number(receipt.selisihNominal || 0).toLocaleString('id-ID')}`
          : 'Menunggu Tagihan (GRNI)';

  const hutangRecord = {
    ...(existingHutang || {}),
    id: hutangId,
    tipe: 'HUTANG',
    poId: receipt.poId,
    noPo: receipt.noPo,
    receiptId: receipt.id,
    matchingStage,
    pihak: receipt.supplierName,
    supplierId: receipt.supplierId || '',
    nomorRef: receipt.noFakturSupplier || receipt.noPo,
    tanggal: receipt.tanggalFaktur || receipt.tanggalTerima,
    jatuhTempo: receipt.jatuhTempo || existingHutang?.jatuhTempo || '',
    total,
    sudahBayar,
    sisa,
    ongkirTotal: receipt.ongkirTotal,
    selisihNominal: receipt.selisihNominal,
    selisihQty: receipt.selisihQty,
    status: statusText,
    docs: receipt.docs,
    updatedAt: new Date().toISOString(),
    createdAt: existingHutang?.createdAt || new Date().toISOString()
  };

  dbUpsert('hutangPiutang', hutangId, hutangRecord);

  if (isInitialReceive) {
    appendJournal({
      tanggal: receipt.tanggalTerima,
      keterangan: `${hasFaktur ? 'Pembelian PO' : 'Terima Barang GRNI'} ${receipt.supplierName} (${receipt.noPo})`,
      debitAkun: '1300 Persediaan',
      kreditAkun: hasFaktur ? '2100 Utang Usaha' : '2150 Pembelian Belum Ditagih (kliring)',
      nominal: total,
      refId: hutangId,
      user: userEmail
    });
  } else if (hasFaktur && existingHutang?.matchingStage === 'MENUNGGU_TAGIHAN') {
    appendJournal({
      tanggal: receipt.tanggalFaktur || receipt.tanggalTerima,
      keterangan: `Kliring Faktur Supplier ${receipt.supplierName} (${receipt.noFakturSupplier || receipt.noPo})`,
      debitAkun: '2150 Pembelian Belum Ditagih (kliring)',
      kreditAkun: '2100 Utang Usaha',
      nominal: total,
      refId: hutangId,
      user: userEmail
    });
  } else if (hasFaktur && !existingHutang && total > 0) {
    appendJournal({
      tanggal: receipt.tanggalFaktur || receipt.tanggalTerima,
      keterangan: `Pencatatan Faktur PO ${receipt.supplierName} (${receipt.noFakturSupplier || receipt.noPo})`,
      debitAkun: '1300 Persediaan',
      kreditAkun: '2100 Utang Usaha',
      nominal: total,
      refId: hutangId,
      user: userEmail
    });
  }

  return hutangId;
}

function buildSkuPriceHistory(skuOrId) {
  const key = normKey(skuOrId);
  const products = dbAll('products');
  const prod = findProductByRef(products, skuOrId);
  const targetIds = new Set(
    [key, normKey(prod?.id), normKey(prod?.sku), normKey(prod?.kodeBarang)].filter(Boolean)
  );

  const receipts = dbAll('poReceipts');
  const matchingReceipts = [];
  const rawPriceEvents = [];

  for (const r of receipts) {
    const matchedItems = (Array.isArray(r.items) ? r.items : []).filter((it) => {
      const iId = normKey(it.productId);
      const iSku = normKey(it.sku);
      return (iId && targetIds.has(iId)) || (iSku && targetIds.has(iSku));
    });
    if (matchedItems.length === 0) continue;

    matchingReceipts.push({
      ...r,
      matchedItems
    });

    for (const it of matchedItems) {
      if (Number(it.qtyBagus || 0) <= 0 && Number(it.hargaBeli || 0) <= 0) continue;
      rawPriceEvents.push({
        receiptId: r.id,
        poId: r.poId,
        noPo: r.noPo,
        noFakturSupplier: r.noFakturSupplier || '',
        tanggal: r.tanggalFaktur || r.tanggalTerima,
        tanggalSort: `${r.tanggalFaktur || r.tanggalTerima || ''}T${r.createdAt || ''}`,
        supplierName: r.supplierName,
        productId: it.productId,
        sku: it.sku,
        nama: it.nama,
        qtyBagus: Number(it.qtyBagus || 0),
        qtyReject: Number(it.qtyReject || 0),
        hargaBeli: Number(it.hargaBeli || 0),
        hppEfektif: Number(it.hppEfektif || it.hargaBeli || 0),
        alokasiOngkir: Number(it.alokasiOngkir || 0),
        docs: r.docs
      });
    }
  }

  matchingReceipts.sort((a, b) => String(b.createdAt || b.tanggalTerima || '').localeCompare(String(a.createdAt || a.tanggalTerima || '')));
  rawPriceEvents.sort((a, b) => String(a.tanggalSort).localeCompare(String(b.tanggalSort)));

  let prevHarga = null;
  const priceHistory = rawPriceEvents.map((ev) => {
    const prevHargaBeli = prevHarga;
    const deltaRp = prevHarga !== null ? ev.hargaBeli - prevHarga : 0;
    const deltaPct = prevHarga !== null && prevHarga > 0
      ? Number((((ev.hargaBeli - prevHarga) / prevHarga) * 100).toFixed(2))
      : 0;
    if (ev.hargaBeli > 0) prevHarga = ev.hargaBeli;
    return {
      ...ev,
      prevHargaBeli,
      deltaRp,
      deltaPct
    };
  });

  return { receipts: matchingReceipts, priceHistory };
}

// =========================================================================
// 1. DOKUMEN LAMPIRAN PO (Surat Jalan, Faktur Supplier, Fisik QC)
// =========================================================================

// POST /api/purchase-orders/documents?category=surat_jalan|faktur_supplier|fisik_qc&fileName=...
router.post('/documents', rawDocUpload, async (req, res, next) => {
  const category = String(req.query.category || '').trim();
  if (!ALLOWED_DOC_CATEGORIES.has(category)) {
    return res.status(400).json({ success: false, error: 'Kategori dokumen tidak valid (surat_jalan, faktur_supplier, fisik_qc).' });
  }
  if (isOperatorRole(req) && category === 'faktur_supplier') {
    return res.status(403).json({
      success: false,
      error: 'Akses ditolak. Operator tidak diizinkan mengunggah atau melihat Faktur Supplier.'
    });
  }

  const bytes = req.body;
  const mime = detectDocMime(bytes);
  if (!Buffer.isBuffer(bytes) || !mime) {
    return res.status(415).json({ success: false, error: 'Format dokumen tidak valid. Gunakan JPG, PNG, WebP, atau PDF.' });
  }

  const id = createHash('sha256').update(bytes).digest('hex');
  const fileName = sanitizeFileName(req.query.fileName, mime);
  const docsDir = getPoDocsDir();
  const tempPath = path.join(docsDir, `${randomUUID()}.tmp`);

  try {
    await mkdir(docsDir, { recursive: true, mode: 0o700 });
    await writeFile(tempPath, bytes, { flag: 'wx', mode: 0o600 });
    try {
      await link(tempPath, path.join(docsDir, id));
    } catch (err) {
      if (err.code !== 'EEXIST') throw err;
    }

    const meta = {
      id,
      category,
      mime,
      fileName,
      size: bytes.length,
      uploadedBy: req.user?.email || 'Admin',
      uploadedAt: new Date().toISOString()
    };
    dbUpsert('poDocuments', id, meta);
    appendAuditLog(req.user?.email, 'UPLOAD_PO_DOCUMENT', `Unggah ${category}: ${fileName} (${id.slice(0, 12)})`);
    return res.status(201).json({ success: true, data: meta });
  } catch (err) {
    return next(err);
  } finally {
    await unlink(tempPath).catch(() => {});
  }
});

// GET /api/purchase-orders/documents/:id
router.get('/documents/:id', async (req, res, next) => {
  res.set('Cache-Control', 'private, no-store');
  res.set('X-Content-Type-Options', 'nosniff');

  const id = String(req.params.id || '').trim();
  if (!/^[a-f0-9]{64}$/.test(id)) {
    return res.status(404).json({ success: false, error: 'Dokumen tidak ditemukan.' });
  }

  const meta = dbGet('poDocuments', id);
  if (isOperatorRole(req) && meta?.category === 'faktur_supplier') {
    return res.status(403).json({
      success: false,
      error: 'Akses ditolak. Operator tidak diizinkan melihat Faktur Supplier.'
    });
  }

  try {
    const bytes = await readFile(path.join(getPoDocsDir(), id));
    const mime = detectDocMime(bytes) || meta?.mime;
    if (!mime || bytes.length > MAX_DOC_BYTES) {
      return res.status(404).json({ success: false, error: 'File dokumen tidak valid.' });
    }
    const safeName = sanitizeFileName(meta?.fileName, mime);
    return res.type(mime).set('Content-Disposition', `inline; filename="${safeName}"`).send(bytes);
  } catch (err) {
    if (err.code === 'ENOENT') {
      return res.status(404).json({ success: false, error: 'Berkas dokumen tidak ditemukan di penyimpanan.' });
    }
    return next(err);
  }
});

// =========================================================================
// 2. KARTU STOK SKU (#16) — RIWAYAT BARANG MASUK & HARGA BELI
// =========================================================================

// GET /api/purchase-orders/sku-history/:skuOrId
router.get('/sku-history/:skuOrId', (req, res) => {
  const { receipts, priceHistory } = buildSkuPriceHistory(req.params.skuOrId);
  if (isOperatorRole(req)) {
    return res.json({
      success: true,
      data: {
        receipts: receipts.map(sanitizeReceiptForOperator),
        priceHistory: []
      }
    });
  }
  return res.json({
    success: true,
    data: {
      receipts,
      priceHistory
    }
  });
});

// =========================================================================
// 3. PROFIL & DIREKTORI SUPPLIER (#28) — OWNER & ADMIN ONLY
// =========================================================================

// GET /api/purchase-orders/suppliers
router.get('/suppliers', requireRole('owner', 'admin'), (req, res) => {
  const supplierDocs = dbAll('suppliers');
  const pos = dbAll('purchaseOrders');
  const receipts = dbAll('poReceipts');
  const hutangs = dbAll('hutangPiutang').filter((h) => (h.tipe || 'HUTANG') === 'HUTANG');
  const settingsRow = dbGet('kv', 'app_settings_suppliers');
  const settingNames = Array.isArray(settingsRow?.value) ? settingsRow.value : [];

  const byKey = new Map();
  const ensure = (rawName, base = {}) => {
    const name = String(rawName || '').trim();
    if (!name) return null;
    const key = normKey(name);
    if (!byKey.has(key)) {
      const supplyCategories = normalizeSupplyCategories({}, base);
      const leadTimeDays = Number(base.leadTimeDays ?? 7);
      const pricelist = normalizePricelistArray(base.pricelist || [], leadTimeDays);
      const skuSet = new Set();
      pricelist.forEach((pl) => {
        if (pl.sku || pl.productId) skuSet.add(String(pl.sku || pl.productId));
      });
      byKey.set(key, {
        id: base.id || `SUP-${Buffer.from(key).toString('hex').slice(0, 12)}`,
        name,
        phone: base.phone || '',
        email: base.email || '',
        address: base.address || '',
        city: base.city || '',
        npwp: base.npwp || '',
        statusPkp: base.statusPkp || 'PKP',
        picName: base.picName || '',
        picRole: base.picRole || 'Sales',
        terminDefault: base.terminDefault || 'tempo14',
        bankName: base.bankName || 'BCA',
        bankAcc: base.bankAcc || '',
        nameAcc: base.nameAcc || '',
        notes: base.notes || '',
        leadTimeDays,
        supplyCategories,
        kategoriPemasok: supplyCategories.join(', '),
        contacts: Array.isArray(base.contacts) ? base.contacts : [],
        pricelist,
        poCount: 0,
        receiptCount: 0,
        totalPembelian: 0,
        sisaHutang: 0,
        skuSet
      });
    }
    return byKey.get(key);
  };

  supplierDocs.forEach((s) => ensure(s.name, s));
  settingNames.forEach((name) => ensure(name));
  pos.forEach((po) => {
    const entry = ensure(po.supplier || po.supplierName);
    if (!entry) return;
    entry.poCount += 1;
    (po.items || []).forEach((it) => {
      if (it.sku || it.productId) entry.skuSet.add(String(it.sku || it.productId));
    });
  });
  receipts.forEach((r) => {
    const entry = ensure(r.supplierName);
    if (!entry) return;
    entry.receiptCount += 1;
    entry.totalPembelian += Number(r.grandTotal || 0);
    (r.items || []).forEach((it) => {
      if (it.sku || it.productId) entry.skuSet.add(String(it.sku || it.productId));
    });
  });
  hutangs.forEach((h) => {
    const entry = ensure(h.pihak);
    if (!entry) return;
    entry.sisaHutang += Math.max(0, Number(h.sisa ?? (Number(h.total || 0) - Number(h.sudahBayar || 0))));
  });

  const data = Array.from(byKey.values())
    .map(({ skuSet, ...rest }) => ({
      ...rest,
      skuCount: Math.max(skuSet.size, Array.isArray(rest.pricelist) ? rest.pricelist.length : 0)
    }))
    .sort((a, b) => a.name.localeCompare(b.name, 'id-ID'));

  res.json({ success: true, data });
});

// POST /api/purchase-orders/suppliers
router.post('/suppliers', requireRole('owner', 'admin'), (req, res) => {
  const {
    name,
    phone,
    email,
    address,
    city,
    npwp,
    statusPkp,
    picName,
    picRole,
    terminDefault,
    bankName,
    bankAcc,
    nameAcc,
    notes,
    leadTimeDays,
    supplyCategories,
    kategoriPemasok,
    contacts,
    pricelist
  } = req.body || {};
  if (!name || !String(name).trim()) {
    return res.status(400).json({ success: false, error: 'Nama supplier wajib diisi.' });
  }
  const saved = upsertSupplierRecord(name, {
    phone,
    email,
    address,
    city,
    npwp,
    statusPkp,
    picName,
    picRole,
    terminDefault,
    bankName,
    bankAcc,
    nameAcc,
    notes,
    leadTimeDays,
    supplyCategories,
    kategoriPemasok,
    contacts,
    pricelist
  });
  appendAuditLog(req.user?.email, 'UPSERT_SUPPLIER', `Simpan master supplier: ${saved.name}`);
  return res.status(201).json({ success: true, data: saved });
});

// GET /api/purchase-orders/suppliers/:idOrName
router.get('/suppliers/:idOrName', requireRole('owner', 'admin'), (req, res) => {
  const target = decodeURIComponent(String(req.params.idOrName || '')).trim();
  const targetKey = normKey(target);
  const suppliers = dbAll('suppliers');
  const matchedSup = suppliers.find((s) => normKey(s.id) === targetKey || normKey(s.name) === targetKey);
  const supplierName = matchedSup?.name || target;
  const supNameKey = normKey(supplierName);

  const matchSup = (candidate) => normKey(candidate) === supNameKey || normKey(candidate) === targetKey;

  const pos = dbAll('purchaseOrders').filter((po) => matchSup(po.supplier || po.supplierName) || (matchedSup && po.supplierId === matchedSup.id));
  const receipts = dbAll('poReceipts').filter((r) => matchSup(r.supplierName) || (matchedSup && r.supplierId === matchedSup.id));
  const hutangs = dbAll('hutangPiutang').filter((h) => (h.tipe || 'HUTANG') === 'HUTANG' && matchSup(h.pihak));

  const receiptByPoId = new Map();
  for (const r of receipts) {
    if (!receiptByPoId.has(r.poId)) receiptByPoId.set(r.poId, []);
    receiptByPoId.get(r.poId).push(r);
  }
  const hutangById = new Map(hutangs.map((h) => [h.id, h]));

  const poHistory = [];
  const usedReceiptIds = new Set();

  for (const po of pos) {
    const linkedReceipts = (receiptByPoId.get(po.id) || []).sort((a, b) =>
      String(b.createdAt || b.tanggalTerima || '').localeCompare(String(a.createdAt || a.tanggalTerima || ''))
    );
    linkedReceipts.forEach((r) => usedReceiptIds.add(r.id));
    const latestR = linkedReceipts[0] || null;
    const linkedHutang =
      (latestR?.hutangId && hutangById.get(latestR.hutangId)) ||
      hutangs.find((h) => normKey(h.poId) === normKey(po.id) || normKey(h.nomorRef) === normKey(po.noPo));

    const aggByKey = new Map();
    for (const r of linkedReceipts) {
      for (const it of (r.items || [])) {
        const k = normKey(it.sku || it.productId || it.nama);
        const cur = aggByKey.get(k) || { qtyBagus: 0, qtyReject: 0, hargaBeli: Number(it.hargaBeli || 0), hppEfektif: Number(it.hppEfektif || it.hargaBeli || 0) };
        cur.qtyBagus += Number(it.qtyBagus || 0);
        cur.qtyReject += Number(it.qtyReject || 0);
        if (!cur.hargaBeli && Number(it.hargaBeli || 0) > 0) cur.hargaBeli = Number(it.hargaBeli || 0);
        if (!cur.hppEfektif && Number(it.hppEfektif || 0) > 0) cur.hppEfektif = Number(it.hppEfektif || 0);
        aggByKey.set(k, cur);
      }
    }

    const baseItems = po.items && po.items.length > 0 ? po.items : (latestR?.items || []);
    const itemsSummary = baseItems.map((it) => {
      const k = normKey(it.sku || it.productId || it.nama);
      const agg = aggByKey.get(k);
      return {
        productId: it.productId || '',
        sku: it.sku || '',
        nama: it.nama || '',
        qtyPesan: Number(it.qtyPesan ?? it.qtyPcs ?? 0),
        qtyBagus: agg ? agg.qtyBagus : Number(it.qtyBagus ?? it.qtyDiterima ?? 0),
        qtyReject: agg ? agg.qtyReject : Number(it.qtyReject ?? 0),
        hargaBeli: agg ? agg.hargaBeli : Number(it.hargaBeli ?? it.hargaPerPcs ?? it.hargaPo ?? 0),
        hppEfektif: agg ? agg.hppEfektif : Number(it.hppEfektif ?? it.hargaBeli ?? 0)
      };
    });

    const totalNilai = linkedReceipts.length > 0
      ? linkedReceipts.reduce((s, r) => s + Number(r.grandTotal || 0), 0)
      : Number(po.totalEstimasi || 0);
    const totalOngkir = linkedReceipts.reduce((s, r) => s + Number(r.ongkirTotal || 0), 0);

    poHistory.push({
      id: po.id,
      noPo: po.noPo || po.id,
      tanggal: latestR?.tanggalTerima || po.tanggal || po.createdAt?.slice(0, 10) || '',
      noFakturSupplier: latestR?.noFakturSupplier || '',
      tanggalFaktur: latestR?.tanggalFaktur || '',
      statusPo: po.status || (latestR ? 'DITERIMA' : 'DIKIRIM'),
      matchingStatus: latestR?.matchingStatus || (po.status === 'DIKIRIM' || po.status === 'DRAFT' ? 'BELUM_DITERIMA' : 'MENUNGGU_FAKTUR'),
      receiptId: latestR?.id || null,
      receiptsCount: linkedReceipts.length,
      receipts: linkedReceipts.map((r) => ({
        id: r.id,
        tanggalTerima: r.tanggalTerima,
        noFakturSupplier: r.noFakturSupplier || '',
        matchingStatus: r.matchingStatus || 'MENUNGGU_FAKTUR',
        docs: r.docs || { suratJalan: null, fakturSupplier: null, fisikQc: null }
      })),
      items: itemsSummary,
      totalNilai,
      ongkirTotal: totalOngkir,
      statusBayar: linkedHutang ? linkedHutang.status : 'Belum Tercatat Hutang',
      sisaHutang: linkedHutang ? Math.max(0, Number(linkedHutang.sisa ?? (Number(linkedHutang.total || 0) - Number(linkedHutang.sudahBayar || 0)))) : 0,
      docs: {
        suratJalan: latestR?.docs?.suratJalan || linkedReceipts.find((r) => r.docs?.suratJalan)?.docs?.suratJalan || null,
        fakturSupplier: latestR?.docs?.fakturSupplier || linkedReceipts.find((r) => r.docs?.fakturSupplier)?.docs?.fakturSupplier || null,
        fisikQc: latestR?.docs?.fisikQc || linkedReceipts.find((r) => r.docs?.fisikQc)?.docs?.fisikQc || null
      }
    });
  }

  for (const r of receipts) {
    if (usedReceiptIds.has(r.id)) continue;
    const linkedHutang = r.hutangId ? hutangById.get(r.hutangId) : null;
    poHistory.push({
      id: r.poId || r.id,
      noPo: r.noPo || r.id,
      tanggal: r.tanggalTerima,
      noFakturSupplier: r.noFakturSupplier || '',
      tanggalFaktur: r.tanggalFaktur || '',
      statusPo: 'DITERIMA',
      matchingStatus: r.matchingStatus || 'MENUNGGU_FAKTUR',
      receiptId: r.id,
      receiptsCount: 1,
      items: r.items || [],
      totalNilai: Number(r.grandTotal || 0),
      ongkirTotal: Number(r.ongkirTotal || 0),
      statusBayar: linkedHutang ? linkedHutang.status : 'Lunas / Tunai',
      sisaHutang: linkedHutang ? Math.max(0, Number(linkedHutang.sisa ?? 0)) : 0,
      docs: r.docs || { suratJalan: null, fakturSupplier: null, fisikQc: null }
    });
  }

  poHistory.sort((a, b) => String(b.tanggal).localeCompare(String(a.tanggal)));

  // Tab 2: Riwayat Harga Beli per SKU dari supplier ini (dengan % selisih kronologis per SKU)
  const sortedReceiptsChrono = [...receipts].sort((a, b) =>
    String(`${a.tanggalFaktur || a.tanggalTerima || ''}T${a.createdAt || ''}`)
      .localeCompare(`${b.tanggalFaktur || b.tanggalTerima || ''}T${b.createdAt || ''}`)
  );
  const lastPricePerSku = new Map();
  const priceHistory = [];

  for (const r of sortedReceiptsChrono) {
    for (const it of (r.items || [])) {
      const harga = Number(it.hargaBeli || 0);
      if (Number(it.qtyBagus || 0) <= 0 && harga <= 0) continue;
      const skuKey = normKey(it.sku || it.productId || it.nama);
      const prev = lastPricePerSku.has(skuKey) ? lastPricePerSku.get(skuKey) : null;
      const deltaRp = prev !== null ? harga - prev : 0;
      const deltaPct = prev !== null && prev > 0 ? Number((((harga - prev) / prev) * 100).toFixed(2)) : 0;
      if (harga > 0) lastPricePerSku.set(skuKey, harga);
      priceHistory.push({
        receiptId: r.id,
        poId: r.poId,
        noPo: r.noPo,
        noFakturSupplier: r.noFakturSupplier || '',
        tanggal: r.tanggalFaktur || r.tanggalTerima,
        productId: it.productId,
        sku: it.sku,
        nama: it.nama,
        qtyBeli: Number(it.qtyBagus || 0),
        hargaBeli: harga,
        hppEfektif: Number(it.hppEfektif || harga),
        alokasiOngkir: Number(it.alokasiOngkir || 0),
        prevHargaBeli: prev,
        deltaRp,
        deltaPct
      });
    }
  }
  priceHistory.reverse();

  const totalPembelian = receipts.reduce((s, r) => s + Number(r.grandTotal || 0), 0);
  const totalDibayar = hutangs.reduce((s, h) => s + Number(h.sudahBayar || 0), 0);
  const sisaHutang = hutangs.reduce((s, h) => s + Math.max(0, Number(h.sisa ?? (Number(h.total || 0) - Number(h.sudahBayar || 0)))), 0);
  const totalQtyMasuk = receipts.reduce((s, r) => s + (r.items || []).reduce((x, it) => x + Number(it.qtyBagus || 0), 0), 0);
  const totalQtyReject = receipts.reduce((s, r) => s + (r.items || []).reduce((x, it) => x + Number(it.qtyReject || 0), 0), 0);

  res.json({
    success: true,
    data: {
      supplier: matchedSup || {
        id: `SUP-${Buffer.from(supNameKey).toString('hex').slice(0, 12)}`,
        name: supplierName,
        phone: '',
        address: '',
        terminDefault: 'tempo14'
      },
      summary: {
        poCount: poHistory.length,
        receiptCount: receipts.length,
        totalPembelian,
        totalDibayar,
        sisaHutang,
        totalQtyMasuk,
        totalQtyReject
      },
      poHistory,
      priceHistory
    }
  });
});

// =========================================================================
// 4. LIST PO, CREATE PO, RECEIVE PO, RECEIVE DIRECT, ATTACH FAKTUR
// =========================================================================

// GET /api/purchase-orders
router.get('/', (req, res) => {
  const pos = dbAll('purchaseOrders');
  const receipts = dbAll('poReceipts');
  const receiptsByPo = new Map();
  for (const r of receipts) {
    if (!receiptsByPo.has(r.poId)) receiptsByPo.set(r.poId, []);
    receiptsByPo.get(r.poId).push(r);
  }

  const enriched = pos.map((po) => ({
    ...po,
    noPo: po.noPo || po.id,
    receipts: (receiptsByPo.get(po.id) || []).sort((a, b) => String(b.createdAt || '').localeCompare(String(a.createdAt || '')))
  }));

  if (isOperatorRole(req)) {
    return res.json({ success: true, data: enriched.map(sanitizePoForOperator) });
  }
  return res.json({ success: true, data: enriched });
});

function processPoReceipt({ po, body, req, products }) {
  const operatorMode = isOperatorRole(req);
  const tanggalTerima = String(body.tanggalTerima || new Date().toISOString().slice(0, 10)).slice(0, 10);
  const noFakturSupplier = operatorMode ? '' : String(body.noFakturSupplier || '').trim();
  const tanggalFaktur = operatorMode ? '' : String(body.tanggalFaktur || (noFakturSupplier ? tanggalTerima : '')).slice(0, 10);
  const jatuhTempo = operatorMode ? '' : String(body.jatuhTempo || '').slice(0, 10);

  const locked = isDateInLockedPeriod(tanggalTerima);
  if (locked && req.userRole !== 'owner') {
    const err = new Error(`Periode ${locked.label || locked.dari} sudah dikunci.`);
    err.status = 409;
    err.code = 'PERIOD_LOCKED';
    throw err;
  }

  const rawDocs = normalizeDocsPayload(body.docs || {});
  const docs = operatorMode
    ? { suratJalan: rawDocs.suratJalan, fisikQc: rawDocs.fisikQc, fakturSupplier: null }
    : rawDocs;

  const rawItems = Array.isArray(body.items) ? body.items : [];
  const validRawItems = rawItems.filter((it) => Number(it.qtyBagus ?? it.qty ?? it.qtyTerima ?? 0) > 0 || Number(it.qtyReject ?? 0) > 0);
  if (validRawItems.length === 0) {
    const err = new Error('Minimal 1 SKU harus memiliki Qty Bagus atau Qty Reject > 0.');
    err.status = 400;
    throw err;
  }

  const effectiveItemsInput = operatorMode
    ? validRawItems.map((it) => ({
        productId: it.productId,
        sku: it.sku,
        nama: it.nama,
        qtyPesan: it.qtyPesan,
        qtyBagus: it.qtyBagus ?? it.qty ?? it.qtyTerima,
        qtyReject: it.qtyReject ?? 0
      }))
    : validRawItems;

  const ongkirInput = operatorMode ? 0 : Number(body.ongkirTotal || 0);
  const hasFakturFlag = !operatorMode && (
    Boolean(noFakturSupplier) ||
    Boolean(docs.fakturSupplier?.id) ||
    effectiveItemsInput.some((it) => it.hargaFakturAktual !== undefined && it.hargaFakturAktual !== null && it.hargaFakturAktual !== '')
  );

  const { items: allocatedItems, subtotalBarang, ongkirTotal, grandTotal } = computeAllocatedItems(
    effectiveItemsInput,
    ongkirInput,
    po.items || [],
    hasFakturFlag,
    products
  );

  const { hasFaktur, matchingStatus, toleranceStatus, nominalVariancePct, qtyVariancePct, exceedsTolerance2Pct, selisihQty, selisihNominal } = computeThreeWayMatch(allocatedItems, noFakturSupplier, docs);
  if (exceedsTolerance2Pct && !(body.ownerApproveVariance === true && req.userRole === 'owner')) {
    const message = operatorMode
      ? 'Selisih penerimaan perlu diperiksa Owner.'
      : `Selisih 3-Way Matching melewati batas toleransi ±2% (Harga: ${nominalVariancePct}%, Qty: ${qtyVariancePct}%). Butuh otorisasi Owner (ownerApproveVariance).`;
    throw Object.assign(new Error(message), {
      status: 409,
      details: {
        code: 'THREE_WAY_VARIANCE_EXCEEDED',
        ...(!operatorMode && { nominalVariancePct, qtyVariancePct, toleranceStatus }),
      },
    });
  }
  const receiptId = `RCV-${Date.now()}-${Math.floor(Math.random() * 900) + 100}`;
  const supplierName = po.supplier || po.supplierName || String(body.supplier || body.pihak || 'Supplier').trim();

  const itemsWithStock = updateProductFifoStock({
    items: allocatedItems,
    isInitialReceive: true,
    updateCostPrice: !operatorMode,
    noPo: po.noPo || po.id,
    noFakturSupplier,
    tanggalTerima,
    receiptId,
    supplierName
  });

  const qcTotalBagus = itemsWithStock.reduce((s, it) => s + Number(it.qtyBagus ?? it.qtyDiterima ?? 0), 0);
  const qcTotalReject = itemsWithStock.reduce((s, it) => s + Number(it.qtyReject || 0), 0);
  const qcTotal = qcTotalBagus + qcTotalReject;
  const qcRejectPct = qcTotal > 0 ? Math.round((qcTotalReject / qcTotal) * 1000) / 10 : 0;
  const qcInspection = {
    status: qcTotalReject === 0 ? 'LOLOS' : (qcTotalBagus > 0 ? 'BERSYARAT' : 'DITOLAK'),
    totalBagus: qcTotalBagus,
    totalReject: qcTotalReject,
    rejectPct: qcRejectPct,
    inspector: req.user?.email || 'Staff',
    catatan: String(body.qcCatatan || body.catatan || '').trim(),
    parameter: (body.qcParameter && typeof body.qcParameter === 'object') ? body.qcParameter : {},
    checkedAt: new Date().toISOString(),
  };

  const receipt = {
    id: receiptId,
    poId: po.id,
    noPo: po.noPo || po.id,
    supplierId: po.supplierId || '',
    supplierName,
    tanggalTerima,
    noFakturSupplier,
    tanggalFaktur,
    jatuhTempo,
    catatan: String(body.catatan || '').trim(),
    items: itemsWithStock,
    ongkirTotal,
    subtotalBarang,
    grandTotal,
    matchingStatus: operatorMode ? 'MENUNGGU_FAKTUR' : matchingStatus,
    selisihQty,
    selisihNominal: operatorMode ? 0 : selisihNominal,
    qcInspection,
    docs,
    receivedBy: req.user?.email || 'Staff',
    receivedByRole: req.userRole || 'operator',
    createdAt: new Date().toISOString()
  };

  if (grandTotal > 0 && body.buatHutangGrni !== false) {
    const hutangId = syncHutangForReceipt({
      receipt,
      hasFaktur,
      isInitialReceive: true,
      buatHutangGrni: body.buatHutangGrni !== false,
      userEmail: req.user?.email
    });
    if (hutangId) receipt.hutangId = hutangId;
  }

  dbUpsert('poReceipts', receipt.id, receipt);

  // Update status PO dan akumulasi qty diterima
  const nextPoItems = [...(po.items || [])];
  for (const rItem of itemsWithStock) {
    const idx = nextPoItems.findIndex(
      (pi) => (rItem.productId && normKey(pi.productId) === normKey(rItem.productId)) || (rItem.sku && normKey(pi.sku) === normKey(rItem.sku))
    );
    if (idx >= 0) {
      nextPoItems[idx] = {
        ...nextPoItems[idx],
        qtyDiterima: Number(nextPoItems[idx].qtyDiterima || 0) + Number(rItem.qtyBagus || 0),
        qtyReject: Number(nextPoItems[idx].qtyReject || 0) + Number(rItem.qtyReject || 0)
      };
    } else {
      nextPoItems.push({
        productId: rItem.productId,
        sku: rItem.sku,
        nama: rItem.nama,
        qtyPesan: rItem.qtyPesan || rItem.qtyBagus,
        qtyDiterima: rItem.qtyBagus,
        qtyReject: rItem.qtyReject,
        hargaPo: rItem.hargaPo || rItem.hargaBeli
      });
    }
  }
  const allComplete = nextPoItems.every((pi) => Number(pi.qtyDiterima || 0) >= Number(pi.qtyPesan ?? pi.qtyPcs ?? 0));
  const updatedPo = {
    ...po,
    items: nextPoItems,
    ongkirTotal: Number(po.ongkirTotal || 0) + ongkirTotal,
    status: allComplete ? 'DITERIMA' : 'PARSIAL',
    lastReceiptAt: receipt.createdAt,
    updatedAt: new Date().toISOString()
  };
  dbUpsert('purchaseOrders', updatedPo.id, updatedPo);
  if (!operatorMode) {
    syncSupplierPricelistFromItems(supplierName, itemsWithStock);
  }

  const totalMasuk = itemsWithStock.reduce((s, it) => s + Number(it.qtyBagus || 0), 0);
  appendAuditLog(req.user?.email, 'TERIMA_BARANG_PO', `Terima ${totalMasuk} pcs untuk ${updatedPo.noPo} (${receipt.id})`);
  return { po: updatedPo, receipt };
}

// POST /api/purchase-orders
router.post('/', requireRole('owner', 'admin'), (req, res) => {
  const body = req.body || {};
  const supplierName = String(body.supplier || body.supplierName || '').trim();
  if (!supplierName) {
    return res.status(400).json({ success: false, error: 'Nama supplier wajib diisi.' });
  }
  const rawItems = Array.isArray(body.items) ? body.items : [];
  if (rawItems.length === 0) {
    return res.status(400).json({ success: false, error: 'Minimal 1 item SKU wajib ditambahkan.' });
  }

  const products = dbAll('products');
  const supplierRec = upsertSupplierRecord(supplierName);
  const noPo = String(body.noPo || `PO-${new Date().toISOString().slice(0, 10).replace(/-/g, '')}-${String(Math.floor(Math.random() * 900) + 100)}`).trim();
  const poId = String(body.id || `PO-${Date.now()}-${Math.floor(Math.random() * 100)}`);
  const tanggal = String(body.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10);

  const normalizedItems = rawItems.map((it) => {
    const prod = findProductByRef(products, it);
    const qtyPesan = Math.max(0, Math.round(Number(it.qtyPesan ?? it.qtyPcs ?? it.qty ?? it.qtyBagus ?? 0)));
    const hargaPo = Math.max(0, Number(it.hargaPo ?? it.hargaBeli ?? it.hargaPerPcs ?? 0));
    return {
      productId: String(prod?.id || it.productId || it.sku || ''),
      sku: String(prod?.sku || prod?.kodeBarang || it.sku || ''),
      nama: String(prod?.name || prod?.nama || it.nama || it.sku || 'SKU'),
      qtyPesan,
      qtyDiterima: 0,
      qtyReject: 0,
      hargaPo,
      subtotal: qtyPesan * hargaPo
    };
  });

  const poRecord = {
    id: poId,
    noPo,
    supplierId: supplierRec?.id || '',
    supplier: supplierRec?.name || supplierName,
    tanggal,
    status: 'DIKIRIM',
    ongkirTotal: Math.max(0, Math.round(Number(body.ongkirTotal || 0))),
    catatan: String(body.catatan || '').trim(),
    items: normalizedItems,
    totalEstimasi: normalizedItems.reduce((s, it) => s + it.subtotal, 0) + Math.max(0, Math.round(Number(body.ongkirTotal || 0))),
    createdBy: req.user?.email || 'Admin',
    createdAt: new Date().toISOString(),
    updatedAt: new Date().toISOString()
  };

  dbUpsert('purchaseOrders', poRecord.id, poRecord);
  syncSupplierPricelistFromItems(poRecord.supplier, normalizedItems, supplierRec?.leadTimeDays || 3);
  appendAuditLog(req.user?.email, 'CREATE_PO', `Buat PO ${poRecord.noPo} ke ${poRecord.supplier}`);

  if (body.terimaLangsung) {
    try {
      const result = processPoReceipt({ po: poRecord, body, req, products });
      return res.status(201).json({ success: true, data: result.po, receipt: result.receipt });
    } catch (err) {
      return res.status(err.status || 400).json({ success: false, error: err.message });
    }
  }

  return res.status(201).json({ success: true, data: poRecord });
});

// POST /api/purchase-orders/receive-direct
router.post('/receive-direct', (req, res) => {
  const body = req.body || {};
  const supplierName = String(body.supplier || body.supplierName || body.pihak || '').trim();
  if (!supplierName) {
    return res.status(400).json({ success: false, error: 'Nama supplier wajib diisi.' });
  }
  const products = dbAll('products');
  const supplierRec = upsertSupplierRecord(supplierName);
  const operatorMode = isOperatorRole(req);
  const noPo = String(body.noPo || `PO-DIR-${new Date().toISOString().slice(0, 10).replace(/-/g, '')}-${String(Math.floor(Math.random() * 900) + 100)}`).trim();
  const poId = `PO-${Date.now()}-${Math.floor(Math.random() * 100)}`;
  const rawItems = Array.isArray(body.items) ? body.items : [];
  if (rawItems.length === 0) {
    return res.status(400).json({ success: false, error: 'Minimal 1 SKU wajib diisi.' });
  }

  const poRecord = {
    id: poId,
    noPo,
    supplierId: supplierRec?.id || '',
    supplier: supplierRec?.name || supplierName,
    tanggal: String(body.tanggalTerima || new Date().toISOString().slice(0, 10)).slice(0, 10),
    status: 'DIKIRIM',
    source: 'Penerimaan Langsung',
    ongkirTotal: operatorMode ? 0 : Math.max(0, Math.round(Number(body.ongkirTotal || 0))),
    catatan: String(body.catatan || '').trim(),
    items: rawItems.map((it) => {
      const prod = findProductByRef(products, it);
      const qtyPesan = Math.max(0, Math.round(Number(it.qtyPesan ?? it.qtyBagus ?? it.qty ?? 0)));
      const hargaPo = operatorMode ? 0 : Math.max(0, Number(it.hargaPo ?? it.hargaFakturAktual ?? it.hargaBeli ?? 0));
      return {
        productId: String(prod?.id || it.productId || it.sku || ''),
        sku: String(prod?.sku || prod?.kodeBarang || it.sku || ''),
        nama: String(prod?.name || prod?.nama || it.nama || 'SKU'),
        qtyPesan,
        qtyDiterima: 0,
        qtyReject: 0,
        hargaPo
      };
    }),
    createdBy: req.user?.email || 'Staff',
    createdAt: new Date().toISOString(),
    updatedAt: new Date().toISOString()
  };

  dbUpsert('purchaseOrders', poRecord.id, poRecord);

  try {
    const result = processPoReceipt({ po: poRecord, body, req, products });
    return res.status(201).json({
      success: true,
      data: operatorMode ? sanitizeReceiptForOperator(result.receipt) : result.receipt,
      po: operatorMode ? sanitizePoForOperator(result.po) : result.po
    });
  } catch (err) {
    return res.status(err.status || 400).json({ success: false, error: err.message });
  }
});

// POST /api/purchase-orders/:id/receive
router.post('/:id/receive', (req, res) => {
  const po = dbGet('purchaseOrders', req.params.id);
  if (!po) {
    return res.status(404).json({ success: false, error: 'PO tidak ditemukan.' });
  }
  const status = String(po.status || '').trim().toUpperCase();
  if (!['DIPESAN', 'DIKIRIM', 'DIKIRIM SUPPLIER', 'PARSIAL'].includes(status)) {
    return res.status(409).json({ success: false, error: 'PO ini tidak dalam status yang bisa menerima barang.' });
  }
  const products = dbAll('products');
  const operatorMode = isOperatorRole(req);
  try {
    const result = processPoReceipt({ po, body: req.body || {}, req, products });
    return res.status(201).json({
      success: true,
      data: operatorMode ? sanitizeReceiptForOperator(result.receipt) : result.receipt,
      po: operatorMode ? sanitizePoForOperator(result.po) : result.po
    });
  } catch (err) {
    return res.status(err.status || 400).json({ success: false, error: err.message, ...err.details });
  }
});

// POST /api/purchase-orders/receipts/:receiptId/attach-faktur
router.post('/receipts/:receiptId/attach-faktur', requireRole('owner', 'admin'), (req, res) => {
  const existing = dbGet('poReceipts', req.params.receiptId);
  if (!existing) {
    return res.status(404).json({ success: false, error: 'Catatan penerimaan PO tidak ditemukan.' });
  }

  const body = req.body || {};
  const noFakturSupplier = String(body.noFakturSupplier || existing.noFakturSupplier || '').trim();
  const tanggalFaktur = String(body.tanggalFaktur || existing.tanggalFaktur || new Date().toISOString().slice(0, 10)).slice(0, 10);
  const jatuhTempo = String(body.jatuhTempo || existing.jatuhTempo || '').slice(0, 10);

  const locked = isDateInLockedPeriod(tanggalFaktur);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }

  const docs = normalizeDocsPayload(body.docs || {}, existing.docs || {});
  const incomingItems = Array.isArray(body.items) ? body.items : [];
  const mergedRawItems = (existing.items || []).map((oldIt) => {
    const upd = incomingItems.find(
      (u) => (oldIt.productId && normKey(u.productId) === normKey(oldIt.productId)) || (oldIt.sku && normKey(u.sku) === normKey(oldIt.sku))
    );
    return {
      ...oldIt,
      hargaFakturAktual: upd && upd.hargaFakturAktual !== undefined ? upd.hargaFakturAktual : (upd?.hargaBeli ?? oldIt.hargaFakturAktual ?? oldIt.hargaBeli)
    };
  });

  const po = existing.poId ? dbGet('purchaseOrders', existing.poId) : null;
  const products = dbAll('products');
  const { items: allocatedItems, subtotalBarang, ongkirTotal, grandTotal } = computeAllocatedItems(
    mergedRawItems,
    body.ongkirTotal !== undefined ? body.ongkirTotal : existing.ongkirTotal,
    po?.items || [],
    true,
    products
  );

  const { hasFaktur, matchingStatus, selisihQty, selisihNominal } = computeThreeWayMatch(allocatedItems, noFakturSupplier, docs);

  const preservedItems = allocatedItems.map((it) => {
    const prev = (existing.items || []).find(
      (p) => (it.productId && normKey(p.productId) === normKey(it.productId)) || (it.sku && normKey(p.sku) === normKey(it.sku))
    );
    return {
      ...it,
      saldoSebelum: Number(prev?.saldoSebelum ?? 0),
      saldoSesudah: Number(prev?.saldoSesudah ?? 0)
    };
  });

  updateProductFifoStock({
    items: preservedItems,
    isInitialReceive: false,
    updateCostPrice: true,
    noPo: existing.noPo,
    noFakturSupplier,
    tanggalTerima: existing.tanggalTerima,
    receiptId: existing.id,
    supplierName: existing.supplierName
  });

  const updated = {
    ...existing,
    noFakturSupplier,
    tanggalFaktur,
    jatuhTempo,
    docs,
    items: preservedItems,
    subtotalBarang,
    ongkirTotal,
    grandTotal,
    matchingStatus,
    selisihQty,
    selisihNominal,
    updatedAt: new Date().toISOString()
  };

  const hutangId = syncHutangForReceipt({
    receipt: updated,
    hasFaktur,
    isInitialReceive: false,
    buatHutangGrni: true,
    userEmail: req.user?.email
  });
  if (hutangId) updated.hutangId = hutangId;

  dbUpsert('poReceipts', updated.id, updated);
  syncSupplierPricelistFromItems(updated.supplierName, preservedItems);
  appendAuditLog(req.user?.email, 'ATTACH_FAKTUR_PO', `Lengkapi Faktur ${noFakturSupplier || updated.id} (${updated.matchingStatus})`);
  return res.json({ success: true, data: updated });
});

// GET /api/purchase-orders/compare-suppliers?sku=... (Perbandingan harga lintas supplier ala Odoo Purchase)
router.get('/compare-suppliers', requireRole('owner', 'admin'), (req, res) => {
  const qSku = normKey(req.query.sku || req.query.q || '');
  const suppliers = dbAll('suppliers') || [];
  const pos = (dbAll('purchaseOrders') || []).filter((p) => !p?.isVoid && normKey(p.status) !== 'batal');
  const receipts = dbAll('poReceipts') || [];

  const rejectBySupplier = new Map();
  for (const rc of receipts) {
    const sup = normKey(rc.supplier || rc.supplierName);
    if (!sup) continue;
    const cur = rejectBySupplier.get(sup) || { ok: 0, rej: 0 };
    for (const it of Array.isArray(rc.items) ? rc.items : []) {
      cur.ok += Number(it.qtyBagus ?? it.qtyDiterima ?? it.qtyOk ?? 0);
      cur.rej += Number(it.qtyReject ?? 0);
    }
    rejectBySupplier.set(sup, cur);
  }

  const rows = [];
  for (const sup of suppliers) {
    const supName = String(sup.name || sup.nama || '').trim();
    const rejStat = rejectBySupplier.get(normKey(supName)) || { ok: 0, rej: 0 };
    const totalQc = rejStat.ok + rejStat.rej;
    const rejectPct = totalQc > 0 ? Math.round((rejStat.rej / totalQc) * 1000) / 10 : 0;

    for (const pl of Array.isArray(sup.pricelist) ? sup.pricelist : []) {
      const hay = `${pl.sku || ''} ${pl.namaBarang || ''}`.toLowerCase();
      if (qSku && !hay.includes(qSku)) continue;
      const harga = Number(pl.hargaBeli || 0);
      if (harga <= 0) continue;
      const diskonPct = Number(pl.diskonPersen || 0);
      const ongkirPcs = Number(pl.ongkirPerPcs || 0);
      const faktorBagus = Math.max(0.01, 1 - Math.min(99, rejectPct) / 100);
      const hargaBersihPerPcs = Math.round(((harga * (1 - diskonPct / 100)) + ongkirPcs) / faktorBagus);
      rows.push({
        supplier: supName,
        supplyCategories: normalizeSupplyCategories({}, sup),
        sku: pl.sku || '-',
        namaBarang: pl.namaBarang || '-',
        hargaBeli: harga,
        diskonPct,
        ongkirPerPcs: ongkirPcs,
        rejectPct,
        hargaBersihPerPcs,
        moq: Number(pl.moq || 1000),
        leadTimeHari: Number(pl.leadTimeHari || sup.leadTimeDays || 3),
        terminDefault: sup.terminDefault || 'tempo14',
        sumber: 'PRICELIST',
      });
    }
  }

  for (const po of pos) {
    const supName = String(po.supplier || po.supplierName || '').trim();
    if (!supName) continue;
    for (const it of Array.isArray(po.items) ? po.items : []) {
      const namaBarang = it.nama || it.namaBarang || it.name || '-';
      const hay = `${it.sku || ''} ${namaBarang}`.toLowerCase();
      if (qSku && !hay.includes(qSku)) continue;
      const harga = Number(it.hargaPo ?? it.hargaBeli ?? it.hargaSatuan ?? it.price ?? 0);
      if (harga <= 0) continue;
      const already = rows.some((r) => normKey(r.supplier) === normKey(supName) && normKey(r.sku) === normKey(it.sku || namaBarang));
      if (already) continue;
      rows.push({
        supplier: supName,
        supplyCategories: [],
        sku: it.sku || '-',
        namaBarang,
        hargaBeli: harga,
        diskonPct: 0,
        ongkirPerPcs: 0,
        rejectPct: 0,
        hargaBersihPerPcs: Math.round(harga),
        moq: Number(it.qtyPesan ?? it.qty ?? 1000),
        leadTimeHari: 3,
        terminDefault: po.termin || 'tempo14',
        sumber: `PO ${po.noPo || po.nomorPo || po.id}`,
      });
    }
  }

  rows.sort((a, b) => a.hargaBersihPerPcs - b.hargaBersihPerPcs);
  return res.json({ success: true, count: rows.length, data: rows });
});

// GET /api/purchase-orders/qc-logs — riwayat inspeksi QC penerimaan PO
router.get('/qc-logs', requireRole('owner', 'admin'), (req, res) => {
  const { supplier = '', status = '' } = req.query;
  const supFilter = normKey(supplier);
  const statusFilter = String(status || '').trim().toUpperCase();
  const receipts = readJSON(DATA_PATHS.poReceipts);

  const logs = receipts
    .filter((r) => {
      if (supFilter && !normKey(r.supplierName).includes(supFilter)) return false;
      const qcSt = String(r.qcInspection?.status || ((r.items || []).some((it) => Number(it.qtyReject || 0) > 0) ? 'BERSYARAT' : 'LOLOS')).toUpperCase();
      if (statusFilter && qcSt !== statusFilter) return false;
      return true;
    })
    .map((r) => {
      const totalBagus = r.qcInspection?.totalBagus ?? (r.items || []).reduce((s, it) => s + Number(it.qtyBagus ?? it.qtyDiterima ?? 0), 0);
      const totalReject = r.qcInspection?.totalReject ?? (r.items || []).reduce((s, it) => s + Number(it.qtyReject || 0), 0);
      const total = totalBagus + totalReject;
      return {
        receiptId: r.id,
        poId: r.poId,
        noPo: r.noPo,
        supplierName: r.supplierName,
        tanggalTerima: r.tanggalTerima,
        status: r.qcInspection?.status || (totalReject === 0 ? 'LOLOS' : (totalBagus > 0 ? 'BERSYARAT' : 'DITOLAK')),
        totalBagus,
        totalReject,
        rejectPct: r.qcInspection?.rejectPct ?? (total > 0 ? Math.round((totalReject / total) * 1000) / 10 : 0),
        inspector: r.qcInspection?.inspector || r.receivedBy || 'Staff',
        catatan: r.qcInspection?.catatan || r.catatan || '',
        parameter: r.qcInspection?.parameter || {},
        checkedAt: r.qcInspection?.checkedAt || r.createdAt,
      };
    })
    .sort((a, b) => String(b.checkedAt || '').localeCompare(String(a.checkedAt || '')));

  return res.json({ success: true, count: logs.length, data: logs });
});

  return router;
}

export default buatRouterPurchaseOrders();
