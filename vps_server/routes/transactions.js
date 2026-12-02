import express from 'express';
import path from 'path';
import { fileURLToPath } from 'url';
import { readJSON, writeJSON, appendAuditLog, appendJournal } from '../utils/dataHelpers.js';
import { reverseEntriesByRef } from '../utils/doubleEntry.js';
import { dbAll, dbGet, dbUpsert, dbDelete } from '../db/sqlite.js';
import { isDateInLockedPeriod } from '../middleware/security.js';
import {
  pgCatatBatchStrukKas,
  pgCatatPengeluaranSupplier,
  pgCatatTransferAntarRekening,
  pgDaftarRekeningStaging,
  pgSimpanRekeningStaging,
} from '../db/postgres.js';

const router = express.Router();
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const trxPath = path.join(__dirname, '../data/transactions.json');

const REKENING_COA = {
  '1101': '1101 Kas Tunai',
  '1102': '1102 Bank BCA',
  '1103': '1103 Mandiri Saving',
  '1104': '1104 BNI GMEI'
};

function resolveAkunKas(rekening) {
  const r = String(rekening || '1102').toUpperCase();
  if (r.includes('1101') || r.includes('TUNAI') || r.includes('KAS')) return REKENING_COA['1101'];
  if (r.includes('1103') || r.includes('MANDIRI') || r.includes('SAVING')) return REKENING_COA['1103'];
  if (r.includes('1104') || r.includes('BNI') || r.includes('GMEI')) return REKENING_COA['1104'];
  return REKENING_COA['1102'];
}

const readTransactions = () => readJSON(trxPath);
const akunTransaksi = (t) => String(t.referensiTransaksi ?? '').startsWith('MUTASI-BM-REK-') &&
  String(t.rekening ?? '').startsWith('Bank: ') ? t.rekening : resolveAkunKas(t.rekening);

export function findTransactionDuplicate(rows, requestedId, requestId) {
  const duplicateByRequest = requestId
    ? rows.find((tx) => tx.requestId === requestId)
    : null;
  const duplicateById = requestedId
    ? rows.find((tx) => tx.id === requestedId)
    : null;
  const duplicate = duplicateByRequest || duplicateById;
  const conflict = Boolean(
    (duplicateByRequest && requestedId && duplicateByRequest.id !== requestedId) ||
    (duplicateById && requestId && duplicateById.requestId && duplicateById.requestId !== requestId)
  );
  return { duplicate, conflict };
}

// GET /api/transactions
router.get('/', (req, res) => {
  const { search, status, channel, rekening, includeVoid } = req.query;
  let transactions = readTransactions();
  if (includeVoid !== '1') {
    transactions = transactions.filter((t) => !t?.isVoid && String(t?.status || '').toLowerCase() !== 'void');
  }

  if (search) {
    const q = search.toLowerCase();
    transactions = transactions.filter((t) =>
      String(t.orderId || '').toLowerCase().includes(q) ||
      String(t.customerEmail || '').toLowerCase().includes(q) ||
      String(t.customerName || '').toLowerCase().includes(q) ||
      String(t.description || t.keterangan || '').toLowerCase().includes(q) ||
      String(t.id || '').toLowerCase().includes(q)
    );
  }
  if (status) transactions = transactions.filter((t) => t.status === status);
  if (channel) transactions = transactions.filter((t) => String(t.channel || '').toLowerCase().includes(channel.toLowerCase()));
  if (rekening) transactions = transactions.filter((t) => akunTransaksi(t).includes(rekening));

  res.json({ success: true, data: transactions });
});

const SALDO_AWAL_RE = /saldo\s*awal|opening\s*balance|saldo_awal/i;
function isSaldoAwalTx(t) {
  if (!t) return false;
  if (String(t.refType || '').trim().toUpperCase() === 'SALDO_AWAL') return true;
  return SALDO_AWAL_RE.test(`${t.kategori || ''} ${t.category || ''} ${t.keterangan || ''} ${t.description || ''}`);
}

function isInternalTransferTx(t) {
  if (!t) return false;
  const tp = String(t.type || t.tipe || t.jenis || '').trim().toUpperCase();
  const rt = String(t.refType || '').trim().toUpperCase();
  const kat = String(t.kategori || t.category || '').trim().toUpperCase();
  return tp === 'TRANSFER' || rt === 'TRANSFER' || rt === 'TRANSFER_INTERNAL' || kat === 'TRANSFER ANTAR REKENING';
}

function txMatchesBankAcc(t, acc, totalCount) {
  const rk = String(t?.rekening || akunTransaksi(t) || '').trim().toLowerCase();
  const nama = String(acc?.nama || acc?.label || '').trim().toLowerCase();
  const bank = String(acc?.bank || '').trim().toLowerCase();
  const kode = String(acc?.kodeAkun || '').trim().toLowerCase();
  if (!rk) return totalCount === 1 || Boolean(acc?.isPrimary);
  if (nama && (rk === nama || rk.includes(nama) || nama.includes(rk))) return true;
  if (kode && rk.includes(kode)) return true;
  if (bank && bank.length >= 2 && new RegExp(`\\b${bank.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\b`, 'i').test(rk)) return true;
  return false;
}

/**
 * Single Source of Truth perhitungan saldo kas/bank aktual (identik antara Dashboard, Cashflow, & AI Agent).
 * Memisahkan SALDO_AWAL, mengecualikan transaksi void & transfer internal, serta mencegah double-count saldo awal.
 */
export function computeLiveCashflowBalance(rawTransactions = [], bankAccounts = []) {
  const transactions = (Array.isArray(rawTransactions) ? rawTransactions : []).filter(
    (t) => t && !t.isVoid && String(t.status || '').toLowerCase() !== 'void' && !isInternalTransferTx(t)
  );
  const accList = Array.isArray(bankAccounts) ? bankAccounts : [];

  const saldo = {};
  let totalOpMasuk = 0;
  let totalOpKeluar = 0;

  const byAkunOp = {};
  const byAkunSa = {};
  for (const t of transactions) {
    const akun = akunTransaksi(t);
    const nom = Math.abs(Number(t.nominal ?? t.amount ?? 0) || 0);
    const isIn = t.type === 'in' || t.type === 'income' || String(t.tipe || t.jenis || '').toUpperCase() === 'MASUK';
    if (isSaldoAwalTx(t)) {
      byAkunSa[akun] = (byAkunSa[akun] || 0) + nom;
    } else {
      byAkunOp[akun] = (byAkunOp[akun] || 0) + (isIn ? nom : -nom);
      if (isIn) totalOpMasuk += nom;
      else totalOpKeluar += nom;
    }
  }
  const allAkunKeys = new Set([...Object.keys(byAkunOp), ...Object.keys(byAkunSa)]);
  for (const akun of allAkunKeys) {
    saldo[akun] = (byAkunSa[akun] || 0) + (byAkunOp[akun] || 0);
  }

  const accounts = accList.map((acc) => {
    const accTxs = transactions.filter((t) => txMatchesBankAcc(t, acc, accList.length));
    const saTxSum = accTxs.filter(isSaldoAwalTx).reduce((s, t) => s + Math.abs(Number(t.nominal ?? t.amount ?? 0) || 0), 0);
    const settingsOpening = Number(acc.saldoAwal ?? 0) || 0;
    const effectiveOpening = settingsOpening > 0 ? settingsOpening : saTxSum;
    let opMasuk = 0;
    let opKeluar = 0;
    for (const t of accTxs) {
      if (isSaldoAwalTx(t)) continue;
      const nom = Math.abs(Number(t.nominal ?? t.amount ?? 0) || 0);
      const isIn = t.type === 'in' || t.type === 'income' || String(t.tipe || t.jenis || '').toUpperCase() === 'MASUK';
      if (isIn) opMasuk += nom;
      else opKeluar += nom;
    }
    const saldoAktual = effectiveOpening + opMasuk - opKeluar;
    const coaKey = acc.kodeAkun && REKENING_COA[acc.kodeAkun] ? REKENING_COA[acc.kodeAkun] : (acc.nama || acc.label || acc.bank);
    saldo[coaKey] = saldoAktual;
    return {
      id: acc.id,
      bank: acc.bank,
      nama: acc.nama || acc.label || acc.bank,
      kodeAkun: acc.kodeAkun || '',
      effectiveOpening,
      opMasuk,
      opKeluar,
      saldoAktual,
    };
  });

  const totalOpening = accounts.length > 0
    ? accounts.reduce((s, a) => s + a.effectiveOpening, 0)
    : Object.values(byAkunSa).reduce((s, v) => s + v, 0);
  const totalSaldoAktual = accounts.length > 0
    ? accounts.reduce((s, a) => s + a.saldoAktual, 0)
    : totalOpening + totalOpMasuk - totalOpKeluar;

  const totalPemasukan = totalOpening + totalOpMasuk;
  const totalPengeluaran = totalOpKeluar;
  const totalNetKas = totalPemasukan - totalPengeluaran;

  return {
    saldo,
    accounts,
    activeTxCount: transactions.length,
    summary: {
      totalOpening,
      totalOpMasuk,
      totalOpKeluar,
      totalNetOp: totalOpMasuk - totalOpKeluar,
      totalPemasukan,
      totalPengeluaran,
      totalNetKas,
      totalSaldoAktual,
    },
  };
}

// GET /api/transactions/saldo-rekening (Ringkasan saldo aktual real-time per rekening & sub-akun kas/bank)
router.get('/saldo-rekening', (req, res) => {
  const kvRow = dbGet('kv', 'app_settings_bank_accounts');
  const bankAccounts = Array.isArray(kvRow?.value) ? kvRow.value : Array.isArray(kvRow) ? kvRow : [];
  const result = computeLiveCashflowBalance(readTransactions(), bankAccounts);
  res.json({
    success: true,
    data: result.saldo,
    accounts: result.accounts,
    summary: result.summary,
  });
});

function khususStagingRekening(req, res, next) {
  if (process.env.NODE_ENV === 'production' || process.env.INDOPACK_ATOMIC_PAYMENT_STAGING !== '1') {
    return res.sendStatus(404);
  }
  if (!req.user?.uid || !req.user.email) return res.sendStatus(401);
  return next();
}

// GET /api/transactions/rekening-staging (Daftar rekening sintetis bersama untuk APK & Web staging)
router.get('/rekening-staging', khususStagingRekening, async (req, res, next) => {
  try {
    const data = await pgDaftarRekeningStaging();
    return res.json({ success: true, data });
  } catch (error) {
    if ([400, 404, 409, 503].includes(error.status)) {
      return res.status(error.status).json({ success: false, error: error.message });
    }
    return next(error);
  }
});

// POST & PUT /api/transactions/rekening-staging (Tambah rekening / ubah alias tanpa mengganti ID permanen)
async function simpanRekeningStagingHandler(req, res, next) {
  const body = req.body ?? {};
  const daftar = Array.isArray(body.items) ? body.items : Array.isArray(body) ? body : [body];
  try {
    const { hasil, semua } = await pgSimpanRekeningStaging(daftar);
    return res.json({
      success: true,
      data: Array.isArray(body.items) || Array.isArray(body) ? semua : hasil[0],
      items: semua,
    });
  } catch (error) {
    if ([400, 404, 409, 503].includes(error.status)) {
      return res.status(error.status).json({ success: false, error: error.message });
    }
    return next(error);
  }
}

router.post('/rekening-staging', khususStagingRekening, simpanRekeningStagingHandler);
router.put('/rekening-staging', khususStagingRekening, simpanRekeningStagingHandler);

// POST /api/transactions/pengeluaran-supplier-staging (Batch 3: hutang supplier / mutasi keluar)
router.post('/pengeluaran-supplier-staging', khususStagingRekening, async (req, res, next) => {
  const { hutangId, requestId, nominal, tanggal, rekening, mutasiBankId, keterangan } = req.body ?? {};
  try {
    const data = await pgCatatPengeluaranSupplier({
      hutangId,
      requestId,
      nominal,
      tanggal,
      rekening,
      mutasiBankId,
      keterangan,
      oleh: req.user?.email,
    });
    return res.json({ success: true, data });
  } catch (error) {
    if ([400, 404, 409, 503].includes(error.status)) {
      return res.status(error.status).json({ success: false, error: error.message });
    }
    return next(error);
  }
});

// POST /api/transactions/batch-struk-staging (Batch 1: commit batch struk kas + bukti privat + jurnal atomik)
router.post('/batch-struk-staging', khususStagingRekening, async (req, res, next) => {
  const lokasi = process.env.BUKTI_KAS_DIR;
  if (!lokasi || !path.isAbsolute(lokasi)) {
    return res.status(503).json({ success: false, error: 'Penyimpanan bukti kas belum disiapkan.' });
  }
  const { requestId, rekening, items } = req.body ?? {};
  try {
    const data = await pgCatatBatchStrukKas({
      requestId,
      rekening,
      items,
      oleh: req.user?.email,
      folderBuktiKas: lokasi,
    });
    return res.status(201).json({ success: true, data });
  } catch (error) {
    if ([400, 404, 409, 503].includes(error.status)) {
      return res.status(error.status).json({ success: false, error: error.message });
    }
    return next(error);
  }
});

// POST /api/transactions/transfer-rekening-staging (Batch 3: perpindahan antarrekening tanpa dampak laba rugi)
router.post('/transfer-rekening-staging', khususStagingRekening, async (req, res, next) => {
  const { requestId, nominal, tanggal, rekeningAsal, rekeningTujuan, keterangan } = req.body ?? {};
  try {
    const data = await pgCatatTransferAntarRekening({
      requestId,
      nominal,
      tanggal,
      rekeningAsal,
      rekeningTujuan,
      keterangan,
      oleh: req.user?.email,
    });
    return res.json({ success: true, data });
  } catch (error) {
    if ([400, 404, 409, 503].includes(error.status)) {
      return res.status(error.status).json({ success: false, error: error.message });
    }
    return next(error);
  }
});

// POST /api/transactions (Catat cashflow dengan sub-akun rekening + auto jurnal CoA)
router.post('/', (req, res) => {
  const reqId = String(req.body?.requestId || req.header('x-idempotency-key') || '').trim();
  const requestedId = String(req.body?.id || reqId || '').trim();
  if (requestedId && !/^[A-Za-z0-9_.:-]{1,120}$/.test(requestedId)) {
    return res.status(400).json({ success: false, error: 'ID transaksi tidak valid.' });
  }
  const { duplicate, conflict } = findTransactionDuplicate(readTransactions(), requestedId, reqId);
  if (conflict) {
    return res.status(409).json({ success: false, error: 'ID transaksi sudah digunakan untuk permintaan berbeda.' });
  }
  if (duplicate) {
    return res.json({ success: true, deduplicated: true, data: duplicate });
  }
  const {
    type = 'in',
    category = 'Operasional',
    amount = 0,
    description = '',
    rekening = '1102 Bank BCA',
    date,
    buktiKasId = '',
    buktiTransferUrl = '',
    buktiTransferName = ''
  } = req.body || {};
  const tgl = String(date || new Date().toISOString().slice(0, 10)).slice(0, 10);
  const locked = isDateInLockedPeriod(tgl);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }
  const nom = Number(amount || 0);
  if (nom <= 0) return res.status(400).json({ success: false, error: 'Nominal harus > 0' });

  const akunKas = resolveAkunKas(rekening);
  const isIn = type === 'in' || type === 'income' || type === 'MASUK';
  const list = readTransactions();
  const cleanBuktiId = /^[a-f0-9]{64}$/.test(String(buktiKasId || '')) ? String(buktiKasId) : '';
  const item = {
    id: requestedId || `TRX-${Date.now()}`,
    date: tgl,
    tanggal: tgl,
    type: isIn ? 'in' : 'out',
    tipe: isIn ? 'MASUK' : 'KELUAR',
    category,
    kategori: category,
    amount: nom,
    nominal: nom,
    description: description || category,
    keterangan: description || category,
    rekening: akunKas,
    statusApproval: String(req.body?.statusApproval || 'Disetujui'),
    ...(req.body?.invoiceId ? { invoiceId: String(req.body.invoiceId).slice(0, 120) } : {}),
    ...(req.body?.hutangPiutangId ? { hutangPiutangId: String(req.body.hutangPiutangId).slice(0, 120) } : {}),
    ...(req.body?.referensiTransaksi ? { referensiTransaksi: String(req.body.referensiTransaksi).slice(0, 250) } : {}),
    ...(Number(req.body?.ppn) ? { ppn: Number(req.body.ppn) } : {}),
    ...(Number(req.body?.potongKasbon) ? { potongKasbon: Number(req.body.potongKasbon) } : {}),
    ...(cleanBuktiId ? { buktiKasId: cleanBuktiId } : {}),
    ...(buktiTransferUrl ? { buktiTransferUrl: String(buktiTransferUrl).slice(0, 2500000), buktiTransferName: String(buktiTransferName || '').slice(0, 160) } : {}),
    ...(reqId ? { requestId: reqId } : {}),
    createdBy: req.user?.email || 'staff',
    createdAt: new Date().toISOString()
  };
  list.unshift(item);
  writeJSON(trxPath, list);

  const upperCat = String(category || '').toUpperCase();
  const akunLawan = (upperCat.includes('PRIVE') || upperCat.includes('OWNER') || upperCat.includes('DEVIDEN'))
    ? '3200 Pengembalian Modal / Bagi Hasil'
    : upperCat.includes('SABLON')
      ? '5200 Jasa Sablon'
      : upperCat.includes('GAJI')
        ? '6500 Beban Produksi'
        : (upperCat.includes('ONGKIR') || upperCat.includes('ARMADA'))
          ? '6100 Ongkir Pengiriman'
          : (upperCat.includes('MARKETING') || upperCat.includes('PROMO'))
            ? '6200 Fee Marketing'
            : (upperCat.includes('BAHAN') || upperCat.includes('PO'))
              ? '2100 Utang Usaha'
              : isIn
                ? (upperCat.includes('LAIN') ? '4200 Pendapatan Lain-lain' : '4100 Penjualan')
                : '6300 Biaya Operasional';
  appendJournal({
    tanggal: tgl,
    keterangan: item.description,
    debitAkun: isIn ? akunKas : akunLawan,
    kreditAkun: isIn ? akunLawan : akunKas,
    nominal: nom,
    refId: item.id,
    user: req.user?.email,
    bypassLock: req.userRole === 'owner'
  });
  appendAuditLog(req.user?.email, 'CREATE_CASHFLOW', `${item.tipe} ${akunKas} Rp ${nom.toLocaleString('id-ID')} (${item.description})`);
  res.status(201).json({ success: true, data: item });
});

function normalizeDescKey(ket = '') {
  return String(ket || '')
    .toUpperCase()
    .replace(/\s+/g, ' ')
    .trim();
}

function extractHabitSignature(ket = '') {
  const cleaned = normalizeDescKey(ket)
    .replace(/\b\d{1,4}[/-]\d{1,4}(?:[/-]\d{2,4})?\b/g, ' ')
    .replace(/\b\d{3,}\b/g, ' ')
    .replace(/[^A-Z0-9 ]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  const stopWords = new Set(['TRSF', 'EBANKING', 'BANKING', 'CR', 'DB', 'TRX', 'TRANSFER', 'KE', 'DARI', 'PT', 'CV', 'TGL', 'NO', 'PEMBAYARAN']);
  const tokens = cleaned.split(' ').filter((w) => w.length >= 3 && !stopWords.has(w));
  return {
    pattern: cleaned.slice(0, 60),
    tokens: Array.from(new Set(tokens)).slice(0, 6)
  };
}

function guessCategoryWithHabit(keterangan = '', isIn = false, habitRules = []) {
  const upper = normalizeDescKey(keterangan);
  const { pattern, tokens } = extractHabitSignature(keterangan);
  const targetTipe = isIn ? 'MASUK' : 'KELUAR';

  let bestHabit = null;
  let bestScore = 0;
  for (const rule of habitRules) {
    if (rule.tipe && rule.tipe !== targetTipe) continue;
    if (pattern && rule.pattern && pattern === rule.pattern) {
      bestHabit = rule;
      bestScore = 999;
      break;
    }
    const rTokens = Array.isArray(rule.tokens) ? rule.tokens : [];
    if (rTokens.length === 0) continue;
    const matchedCount = rTokens.filter((tk) => tokens.includes(tk) || upper.includes(tk)).length;
    const minNeeded = Math.min(2, rTokens.length);
    if (matchedCount >= minNeeded && matchedCount > bestScore) {
      bestScore = matchedCount;
      bestHabit = rule;
    }
  }
  if (bestHabit?.kategori) {
    return { kategori: bestHabit.kategori, categorySource: 'HABIT' };
  }

  let kategori = isIn ? 'Pemasukan Usaha' : 'Biaya Operasional';
  if (upper.includes('BIAYA ADM') || upper.includes('ADMIN') || upper.includes('BUNGA') || upper.includes('PAJAK BUNGA')) {
    kategori = 'Administrasi Bank';
  } else if (upper.includes('QRIS') || upper.includes('SETTLEMENT')) {
    kategori = 'Settlement QRIS';
  } else if (upper.includes('GAJI') || upper.includes('LEMBUR') || upper.includes('KASBON') || upper.includes('THR')) {
    kategori = 'Gaji Karyawan';
  } else if (upper.includes('JNE') || upper.includes('TRUCKING') || upper.includes('JTR') || upper.includes('CARGO') || upper.includes('ONGKIR') || upper.includes('LALAMOVE') || upper.includes('DELIVEREE') || upper.includes('EXPEDISI')) {
    kategori = 'Ongkir & Armada';
  } else if (upper.includes('PO-') || upper.includes('PLASTIK') || upper.includes('SUPPLIER') || upper.includes('BAHAN') || upper.includes('TINTA') || upper.includes('WINGOH') || upper.includes('TRIGUNA') || upper.includes('ARTHAMAS')) {
    kategori = 'Bahan Baku & PO';
  } else if (upper.includes('PRIVE') || upper.includes('PEMAKAIAN') || upper.includes('TARIK TUNAI') || upper.includes('MATAHARI') || upper.includes('SPBU')) {
    kategori = 'Prive / Pinjaman Owner';
  } else if (upper.includes('DEVIDEN') || upper.includes('DIVIDEN')) {
    kategori = 'Deviden Owner';
  } else if (isIn && (upper.includes('DP ') || upper.includes('PELUNASAN') || upper.includes('INV'))) {
    kategori = 'Pelunasan / DP Invoice';
  }
  return { kategori, categorySource: 'AUTO' };
}

function learnHabitRule(keterangan, isIn, kategori) {
  const { pattern, tokens } = extractHabitSignature(keterangan);
  if (!pattern || tokens.length === 0 || !kategori) return;
  const tipe = isIn ? 'MASUK' : 'KELUAR';
  const slug = `${tipe}_${tokens.slice(0, 3).join('_')}`.slice(0, 64);
  const existing = dbGet('categoryHabitRules', slug);
  dbUpsert('categoryHabitRules', slug, {
    id: slug,
    tipe,
    pattern,
    tokens,
    kategori: String(kategori).trim(),
    hitCount: Number(existing?.hitCount || 0) + 1,
    updatedAt: new Date().toISOString()
  });
}

function computeBalances(txList) {
  const saldo = {
    '1101 Kas Tunai': 0,
    '1102 Bank BCA': 0,
    '1103 Mandiri Saving': 0,
    '1104 BNI GMEI': 0
  };
  for (const t of txList) {
    if (t?.isVoid || String(t?.status || '').toLowerCase() === 'void') continue;
    const akun = akunTransaksi(t);
    const nom = Number(t.nominal ?? t.amount ?? 0);
    const isIn = t.type === 'in' || t.type === 'income' || t.tipe === 'MASUK';
    saldo[akun] = (saldo[akun] || 0) + (isIn ? nom : -nom);
  }
  return saldo;
}

// POST /api/transactions/preview-mutasi (Odoo-style Bank Reconciliation Staging, Habit Auto-Category & Deduplication Guard)
router.post('/preview-mutasi', (req, res) => {
  const { rows = [], rekening = '1102 Bank BCA' } = req.body || {};
  const invoicesPath = path.join(__dirname, '../data/invoices.json');
  const invoices = readJSON(invoicesPath);
  const existingTx = readTransactions();
  const habitRules = dbAll('categoryHabitRules') || [];
  const openInvoices = invoices.filter((i) => i.statusPesanan !== 'Batal' && (Number(i.sisaTagihan ?? i.totalAmount ?? 0) > 0 || i.status !== 'paid'));

  const seenBatchKeys = new Set();

  const staged = (Array.isArray(rows) ? rows : []).map((r, idx) => {
    const explicitTipe = String(r.tipe || r.type || '').toUpperCase();
    const debetMasuk = Number(r.debet || r.kreditMasuk || (explicitTipe === 'MASUK' || explicitTipe === 'IN' ? r.nominal : 0) || 0);
    const kreditKeluar = Number(r.kredit || r.debitKeluar || (explicitTipe === 'KELUAR' || explicitTipe === 'OUT' ? r.nominal : 0) || 0);
    const isIn = explicitTipe === 'MASUK' || explicitTipe === 'IN' ? true : explicitTipe === 'KELUAR' || explicitTipe === 'OUT' ? false : debetMasuk > 0;
    const nominal = Math.round(isIn ? (debetMasuk || Number(r.nominal || 0)) : (kreditKeluar || Number(r.nominal || 0)));
    const tgl = String(r.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10);
    const ket = String(r.keterangan || '-').trim();
    const rowRek = resolveAkunKas(r.rekening || rekening);

    let suggestedInvoice = null;
    if (isIn && nominal > 0) {
      suggestedInvoice = openInvoices.find((inv) => {
        const sisa = Number(inv.sisaTagihan ?? inv.totalAmount ?? 0);
        const total = Number(inv.totalAmount || inv.grandTotal || 0);
        const noInv = String(inv.nomorInvoice || inv.id || '').toLowerCase();
        const cust = String(inv.customerBusiness || inv.customerName || inv.customer?.name || '').toLowerCase();
        const custTokens = cust.split(/\s+/).filter((w) => w.length >= 4 && !['toko', 'kedai', 'kopi'].includes(w));
        const ketLower = ket.toLowerCase();
        return (
          sisa === nominal ||
          total === nominal ||
          (noInv.length >= 5 && ketLower.includes(noInv)) ||
          (cust.length > 3 && ketLower.includes(cust)) ||
          custTokens.some((tok) => ketLower.includes(tok))
        );
      }) || null;
    }

    const normKet = normalizeDescKey(ket);
    const dupKey = `${tgl}|${isIn ? 'MASUK' : 'KELUAR'}|${nominal}|${normKet}`;
    const inDb = existingTx.some((t) => {
      const tTgl = String(t.tanggal || t.date || '').slice(0, 10);
      const tNom = Math.round(Number(t.nominal ?? t.amount ?? 0));
      const tKet = normalizeDescKey(t.description || t.keterangan || '');
      return tTgl === tgl && tNom === nominal && tKet === normKet;
    });
    const inBatch = seenBatchKeys.has(dupKey);
    seenBatchKeys.add(dupKey);
    const isDuplicate = inDb || inBatch;

    const { kategori, categorySource } = r.kategori
      ? { kategori: String(r.kategori), categorySource: 'MANUAL' }
      : guessCategoryWithHabit(ket, isIn, habitRules);

    return {
      idx,
      tanggal: tgl,
      keterangan: ket,
      tipe: isIn ? 'MASUK' : 'KELUAR',
      nominal,
      rekening: rowRek,
      kategori,
      categorySource,
      isDuplicate,
      skip: isDuplicate,
      duplicateReason: inDb ? 'Sudah tercatat di buku kas' : inBatch ? 'Dobel di dalam daftar impor' : '',
      matchedInvoiceId: suggestedInvoice ? suggestedInvoice.id : '',
      matchedInvoiceLabel: suggestedInvoice
        ? `${suggestedInvoice.nomorInvoice || suggestedInvoice.id} (${suggestedInvoice.customerBusiness || suggestedInvoice.customerName || suggestedInvoice.customer?.name || 'Customer'})`
        : ''
    };
  }).filter((x) => x.nominal > 0);

  res.json({ success: true, data: staged, habitRulesCount: habitRules.length });
});

// POST /api/transactions/commit-mutasi (Simpan massal mutasi + server dedup guard + learn habit + lunasi invoice + jurnal CoA)
router.post('/commit-mutasi', (req, res) => {
  const { items = [], rekening = '1102 Bank BCA' } = req.body || {};
  if (!Array.isArray(items) || items.length === 0) {
    return res.status(400).json({ success: false, error: 'Tidak ada baris mutasi untuk disimpan.' });
  }
  if (process.env.NODE_ENV !== 'production' && process.env.INDOPACK_ATOMIC_PAYMENT_STAGING === '1') {
    return res.status(409).json({ success: false, error: 'Mutasi staging wajib melalui alur atomik.' });
  }
  const invoicesPath = path.join(__dirname, '../data/invoices.json');
  const invoices = readJSON(invoicesPath);
  const txList = readTransactions();
  let invoiceUpdated = false;
  let savedCount = 0;
  let skippedDuplicatesCount = 0;

  for (const row of items) {
    if (row.skip) {
      skippedDuplicatesCount += 1;
      continue;
    }
    const tgl = String(row.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10);
    const locked = isDateInLockedPeriod(tgl);
    if (locked && req.userRole !== 'owner') {
      return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
    }
    const nom = Math.round(Number(row.nominal || 0));
    if (nom <= 0) continue;

    const isIn = String(row.tipe || '').toUpperCase() === 'MASUK' || String(row.type || '').toLowerCase() === 'in';
    const akunKas = resolveAkunKas(row.rekening || rekening);
    const ketFinal = String(row.keterangan || row.kategori || '-').trim();
    const normKet = normalizeDescKey(ketFinal);

    const dupExists = txList.some((t) => {
      const tTgl = String(t.tanggal || t.date || '').slice(0, 10);
      const tNom = Math.round(Number(t.nominal ?? t.amount ?? 0));
      const tKet = normalizeDescKey(t.description || t.keterangan || '');
      return tTgl === tgl && tNom === nom && tKet === normKet;
    });
    if (dupExists && !row.forceDuplicate) {
      skippedDuplicatesCount += 1;
      continue;
    }

    const kat = String(row.kategori || (isIn ? 'Pemasukan Usaha' : 'Biaya Operasional')).trim();
    const txItem = {
      id: `TRX-${Date.now()}-${savedCount}`,
      date: tgl,
      tanggal: tgl,
      type: isIn ? 'in' : 'out',
      tipe: isIn ? 'MASUK' : 'KELUAR',
      category: kat,
      kategori: kat,
      amount: nom,
      nominal: nom,
      description: ketFinal,
      keterangan: ketFinal,
      rekening: akunKas,
      matchedInvoiceId: row.matchedInvoiceId || '',
      source: 'Impor Mutasi Bank',
      createdBy: req.user?.email || 'staff',
      createdAt: new Date().toISOString()
    };
    txList.unshift(txItem);
    savedCount += 1;

    learnHabitRule(ketFinal, isIn, kat);

    let akunLawan = isIn ? '4100 Penjualan' : '6300 Biaya Operasional';
    if (String(kat).toUpperCase().includes('PRIVE') || String(kat).toUpperCase().includes('OWNER') || String(kat).toUpperCase().includes('DEVIDEN')) {
      akunLawan = '3200 Pengembalian Modal / Bagi Hasil';
    } else if (String(kat).toUpperCase().includes('GAJI')) {
      akunLawan = '6500 Beban Produksi';
    } else if (String(kat).toUpperCase().includes('ONGKIR')) {
      akunLawan = '6100 Ongkir Pengiriman';
    } else if (String(kat).toUpperCase().includes('BAHAN') || String(kat).toUpperCase().includes('PO')) {
      akunLawan = '2100 Utang Usaha';
    } else if (row.matchedInvoiceId && isIn) {
      const inv = invoices.find((i) => i.id === row.matchedInvoiceId);
      if (inv) {
        const prevBayar = Number(inv.jumlahBayar || inv.dpAmount || 0);
        const totalTag = Number(inv.totalAmount || inv.grandTotal || 0);
        const nextBayar = prevBayar + nom;
        inv.jumlahBayar = nextBayar;
        inv.dpAmount = nextBayar;
        inv.sisaTagihan = Math.max(0, totalTag - nextBayar);
        if (inv.sisaTagihan <= 0) inv.status = 'paid';
        invoiceUpdated = true;
        akunLawan = '1200 Piutang Usaha';
      }
    }

    appendJournal({
      tanggal: tgl,
      keterangan: `[Mutasi] ${txItem.description}`,
      debitAkun: isIn ? akunKas : akunLawan,
      kreditAkun: isIn ? akunLawan : akunKas,
      nominal: nom,
      refId: txItem.id,
      user: req.user?.email,
      bypassLock: req.userRole === 'owner'
    });
  }

  writeJSON(trxPath, txList);
  if (invoiceUpdated) writeJSON(invoicesPath, invoices);
  appendAuditLog(req.user?.email, 'IMPORT_MUTASI_BANK', `Impor ${savedCount} baris mutasi (${skippedDuplicatesCount} duplikat dilewati)`);
  res.status(201).json({
    success: true,
    savedCount,
    skippedDuplicatesCount,
    invoiceUpdated,
    saldoRekening: computeBalances(txList)
  });
});

// === CRUD ATURAN AUTO-KATEGORI MUTASI BANK (SSOT kategori_kas_rules) ===
router.get('/aturan-mutasi', (_req, res) => {
  const rows = (dbAll('kategori_kas_rules') || [])
    .filter((r) => r && r.keyword)
    .sort((a, b) => Number(b.hitCount || 0) - Number(a.hitCount || 0) || String(b.updatedAt || '').localeCompare(String(a.updatedAt || '')));
  res.json({ success: true, data: rows });
});

router.post('/aturan-mutasi', (req, res) => {
  const role = String(req.userRole || req.user?.role || '').toLowerCase();
  if (!['owner', 'admin', 'finance'].includes(role)) {
    return res.status(403).json({ success: false, error: 'Hanya Owner/Admin yang dapat menambah atau mengubah aturan mutasi.' });
  }
  const keyword = String(req.body?.keyword || '').trim().toUpperCase().replace(/\s+/g, ' ');
  const kategori = String(req.body?.kategori || '').trim();
  const rawTipe = String(req.body?.tipe || 'KELUAR').toUpperCase().trim();
  const tipe = ['MASUK', 'IN', 'KREDIT', 'CR'].includes(rawTipe) ? 'MASUK' : 'KELUAR';
  if (!keyword || keyword.length < 2 || !kategori) {
    return res.status(400).json({ success: false, error: 'Kata kunci (min. 2 huruf) dan kategori wajib diisi.' });
  }
  const slug = keyword.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '');
  const id = String(req.body?.id || '').trim() || `RULE-${tipe}-${slug}`;
  const existing = dbGet('kategori_kas_rules', id);
  const rule = {
    id,
    keyword,
    tipe,
    kategori,
    hitCount: Number(existing?.hitCount || req.body?.hitCount || 1),
    updatedAt: new Date().toISOString(),
    updatedBy: req.user?.email || role,
  };
  dbUpsert('kategori_kas_rules', id, rule);
  appendAuditLog(req.user?.email, 'UPSERT_ATURAN_MUTASI', `${tipe} "${keyword}" -> ${kategori}`);
  return res.status(existing ? 200 : 201).json({ success: true, data: rule });
});

router.delete('/aturan-mutasi/:id', (req, res) => {
  const role = String(req.userRole || req.user?.role || '').toLowerCase();
  if (!['owner', 'admin', 'finance'].includes(role)) {
    return res.status(403).json({ success: false, error: 'Hanya Owner/Admin yang dapat menghapus aturan mutasi.' });
  }
  const existing = dbGet('kategori_kas_rules', req.params.id);
  if (!existing) {
    return res.status(404).json({ success: false, error: 'Aturan mutasi tidak ditemukan.' });
  }
  dbDelete('kategori_kas_rules', req.params.id);
  appendAuditLog(req.user?.email, 'DELETE_ATURAN_MUTASI', `Hapus rule ${existing.keyword} -> ${existing.kategori}`);
  return res.json({ success: true, deletedId: req.params.id });
});

// PUT /api/transactions/:id (Edit Transaksi Kas + Jurnal Pembalik & Jurnal Baru Atomik)
router.put('/:id', async (req, res, next) => {
  const role = String(req.userRole || req.user?.role || '').toLowerCase();
  if (!['owner', 'admin', 'finance'].includes(role)) {
    return res.status(403).json({ success: false, error: 'Hanya Owner atau Admin yang dapat mengedit transaksi kas.' });
  }
  const existing = dbGet('transactions', req.params.id);
  if (!existing) {
    return res.status(404).json({ success: false, error: 'Transaksi tidak ditemukan.' });
  }
  if (existing.isVoid || String(existing.status || '').toLowerCase() === 'void') {
    return res.status(409).json({ success: false, error: 'Transaksi yang sudah di-void tidak dapat diedit.' });
  }

  const oldDate = String(existing.tanggal || existing.date || new Date().toISOString().slice(0, 10)).slice(0, 10);
  const newDate = String(req.body?.date || req.body?.tanggal || oldDate).slice(0, 10);
  const lockedOld = isDateInLockedPeriod(oldDate);
  const lockedNew = isDateInLockedPeriod(newDate);
  if ((lockedOld || lockedNew) && role !== 'owner') {
    const lk = lockedOld || lockedNew;
    return res.status(409).json({
      success: false,
      code: 'PERIOD_LOCKED',
      error: `Periode ${lk.label || lk.dari} sudah dikunci. Hanya Owner yang dapat mengedit transaksi periode terkunci.`,
    });
  }

  const rawType = String(req.body?.type || req.body?.tipe || existing.type || existing.tipe || 'out').toLowerCase();
  const isIn = rawType === 'in' || rawType === 'masuk';
  const nextNominal = Math.round(Number(req.body?.amount ?? req.body?.nominal ?? existing.nominal ?? existing.amount ?? 0));
  if (!Number.isFinite(nextNominal) || nextNominal <= 0) {
    return res.status(400).json({ success: false, error: 'Nominal transaksi harus lebih dari 0.' });
  }

  const nextCategory = String(req.body?.category ?? req.body?.kategori ?? existing.category ?? existing.kategori ?? (isIn ? 'Penjualan' : 'Biaya Operasional')).trim();
  const nextDesc = String(req.body?.description ?? req.body?.keterangan ?? existing.description ?? existing.keterangan ?? nextCategory).trim();
  const nextRekening = String(req.body?.rekening ?? existing.rekening ?? '1102 Bank BCA').trim();

  const oldNominal = Math.round(Number(existing.nominal ?? existing.amount ?? 0));
  const oldIsIn = String(existing.type || existing.tipe || '').toLowerCase() === 'in' || String(existing.tipe || '').toUpperCase() === 'MASUK';
  const needsJournalRefresh =
    nextNominal !== oldNominal ||
    isIn !== oldIsIn ||
    nextDate !== oldDate ||
    nextCategory !== String(existing.category ?? existing.kategori ?? '') ||
    nextRekening !== String(existing.rekening ?? '');

  try {
    let reversedCount = 0;
    if (needsJournalRefresh) {
      const rev = await reverseEntriesByRef(existing.id, {
        tanggal: new Date().toISOString().slice(0, 10),
        keterangan: `Koreksi Edit Kas ${existing.description || existing.keterangan || existing.id}`,
        user: req.user?.email || role,
        bypassLock: role === 'owner',
      });
      reversedCount = rev.length;

      let lawan = isIn ? '4100 Penjualan' : '6300 Biaya Operasional';
      if (/saldo awal/i.test(`${nextCategory} ${nextDesc}`)) lawan = '3300 Ekuitas Saldo Awal';
      else if (/deviden|owner|prive/i.test(nextCategory)) lawan = '3200 Pengembalian Modal / Bagi Hasil';
      else if (/gaji|upah/i.test(nextCategory)) lawan = '6500 Beban Produksi';
      else if (/ongkir|armada|ekspedisi/i.test(nextCategory)) lawan = '6100 Ongkir Pengiriman';
      else if (/bahan|supplier|cup polos/i.test(nextCategory)) lawan = '2100 Utang Usaha';

      const akunKas = resolveAkunKas(nextRekening);
      appendJournal({
        tanggal: newDate,
        keterangan: `[Edit Kas] ${nextDesc}`,
        debitAkun: isIn ? akunKas : lawan,
        kreditAkun: isIn ? lawan : akunKas,
        nominal: nextNominal,
        refId: existing.id,
        refType: 'EDIT_KAS',
        user: req.user?.email || role,
        bypassLock: role === 'owner',
      });
    }

    const updated = {
      ...existing,
      date: newDate,
      tanggal: newDate,
      type: isIn ? 'in' : 'out',
      tipe: isIn ? 'MASUK' : 'KELUAR',
      category: nextCategory,
      kategori: nextCategory,
      amount: nextNominal,
      nominal: nextNominal,
      description: nextDesc,
      keterangan: nextDesc,
      rekening: nextRekening,
      buktiKasId: req.body?.buktiKasId ?? existing.buktiKasId ?? '',
      buktiTransferUrl: req.body?.buktiTransferUrl ?? existing.buktiTransferUrl ?? '',
      buktiTransferName: req.body?.buktiTransferName ?? existing.buktiTransferName ?? '',
      updatedAt: new Date().toISOString(),
      updatedBy: req.user?.email || role,
    };

    dbUpsert('transactions', existing.id, updated);
    appendAuditLog(
      req.user?.email,
      'EDIT_CASHFLOW',
      `Edit transaksi ${existing.id}: ${existing.description || existing.keterangan} (Rp ${oldNominal.toLocaleString('id-ID')}) -> ${nextDesc} (Rp ${nextNominal.toLocaleString('id-ID')})`
    );
    return res.json({ success: true, reversedCount, data: updated });
  } catch (err) {
    return next(err);
  }
});

// DELETE /api/transactions/:id (Soft-Delete / Void + Jurnal Pembalik Otomatis)
router.delete('/:id', async (req, res, next) => {
  const existing = dbGet('transactions', req.params.id);
  if (!existing) {
    return res.status(404).json({ success: false, error: 'Transaksi tidak ditemukan.' });
  }
  const tgl = existing.tanggal || existing.date || new Date().toISOString().slice(0, 10);
  const locked = isDateInLockedPeriod(tgl);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }
  try {
    const rev = await reverseEntriesByRef(existing.id, {
      tanggal: new Date().toISOString().slice(0, 10),
      keterangan: `Void Kas ${existing.description || existing.keterangan || existing.id}`,
      user: req.user?.email,
      bypassLock: req.userRole === 'owner',
    });
    const voided = {
      ...existing,
      isVoid: true,
      status: 'Void',
      voidedAt: new Date().toISOString(),
      voidedBy: req.user?.email || 'admin',
    };
    dbUpsert('transactions', existing.id, voided);
    appendAuditLog(req.user?.email, 'VOID_CASHFLOW', `Void transaksi ${req.params.id} (${existing.description || existing.keterangan}) + ${rev.length} jurnal pembalik`);
    return res.json({ success: true, message: 'Transaksi di-void & jurnal dibalik.', reversedCount: rev.length, data: voided });
  } catch (err) {
    return next(err);
  }
});

export default router;
