import express from 'express';
import { createHash } from 'node:crypto';
import PDFDocument from 'pdfkit';
import { isPostgresActive, pgCatatPembayaran, pgRingkasPembayaran, pgWithAdvisoryLock } from '../db/postgres.js';
import { postJournalEntry, reverseEntriesByRef } from '../utils/doubleEntry.js';
import { dbAll, dbGet, dbUpsert } from '../db/sqlite.js';
import { ringkasHistoriInvoice, sen } from '../db/pembayaranAtomik.js';
import { isDateInLockedPeriod, requireRole } from '../middleware/security.js';
import {
  readJSON,
  writeJSON,
  DATA_PATHS,
  generateInvoiceNumber,
  angkaTerbilang,
  formatTanggalIndonesia,
  addAuditLog,
  addNotification,
  appendJournal
} from '../utils/dataHelpers.js';

const router = express.Router();

function normKey(v) {
  return String(v || '').trim().toLowerCase();
}

function adjustStockReservation(items = [], sign = 1) {
  try {
    const products = readJSON(DATA_PATHS.products);
    if (!Array.isArray(products) || !Array.isArray(items) || items.length === 0) return;
    let changed = false;
    for (const it of items) {
      const qty = Math.max(0, Math.round(Number(it.quantity ?? it.qty ?? 0)));
      if (qty <= 0) continue;
      const key = itemKey(it);
      if (!key) continue;
      const prod = products.find((p) => normKey(p.id) === key || normKey(p.sku) === key || normKey(p.kode) === key || normKey(p.name) === key);
      if (!prod) continue;
      const curRes = Math.max(0, Math.round(Number(prod.stokReservasi || 0)));
      const nextRes = Math.max(0, curRes + sign * qty);
      const stk = Math.max(0, Math.round(Number(prod.stock ?? prod.stockQty ?? 0)));
      prod.stokReservasi = nextRes;
      prod.stokTersedia = Math.max(0, stk - nextRes);
      dbUpsert('products', prod.id, prod);
      changed = true;
    }
    return changed;
  } catch {
    return false;
  }
}

function itemKey(it) {
  return normKey(it?.productId || it?.sku || it?.kode || it?.keterangan || it?.name);
}

function isSablonItem(it) {
  const ps = normKey(it?.printSablon);
  if (!ps) return false;
  return !['tidak', 'no', 'polos', 'none', '0', 'false'].includes(ps);
}

function tanggalValid(tanggal) {
  if (typeof tanggal !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(tanggal)) return false;
  const ms = Date.parse(tanggal);
  return Number.isFinite(ms) && new Date(ms).toISOString().slice(0, 10) === tanggal;
}

function getPrimaryBankAccount() {
  const fallback = {
    bank: 'Belum Diatur',
    nomorRekening: '(Input di Pengaturan -> Rekening Resmi)',
    atasNama: 'PT IndoPack Lestari',
    cabang: '',
  };
  try {
    const kv = dbGet('kv', 'app_settings_bank_accounts');
    const list = Array.isArray(kv?.value) ? kv.value : Array.isArray(kv) ? kv : [];
    if (!list.length) return fallback;
    const primary = list.find((b) => b?.isPrimary) || list[0];
    return {
      bank: String(primary.bank || primary.namaBank || 'BCA').trim(),
      nomorRekening: String(primary.nomorRekening || primary.noRekening || primary.rekening || fallback.nomorRekening).trim(),
      atasNama: String(primary.atasNama || primary.nama || fallback.atasNama).trim(),
      cabang: String(primary.cabang || '').trim(),
    };
  } catch {
    return fallback;
  }
}

function catatPembayaranLokalAtomik(input) {
  const {
    invoiceId, requestId, nominal, tanggal, rekening, oleh,
    cod = false, refund = false, mutasiBankId,
    otorisasiOwner = false, alasanOtorisasi, peran,
    buktiTransferUrl = '', buktiTransferName = '',
  } = input;

  const bayar = sen(nominal);
  const alasanBersih = typeof alasanOtorisasi === 'string' ? alasanOtorisasi.trim() : '';
  const buktiUrlBersih = typeof buktiTransferUrl === 'string' && buktiTransferUrl.length <= 2500000 ? buktiTransferUrl.trim() : '';
  const buktiNameBersih = typeof buktiTransferName === 'string' ? buktiTransferName.trim().slice(0, 200) : '';

  if (typeof otorisasiOwner !== 'boolean') {
    throw Object.assign(new Error('Flag otorisasi Owner tidak valid.'), { status: 400 });
  }
  if (otorisasiOwner) {
    if (String(peran || '').toLowerCase() !== 'owner') {
      throw Object.assign(new Error('Otorisasi pelunasan sisa pasca-3-slot hanya boleh dilakukan oleh Owner.'), { status: 403 });
    }
    if (refund || alasanBersih.length < 5 || alasanBersih.length > 200) {
      throw Object.assign(new Error('Otorisasi Owner wajib menyertakan alasan (5-200 karakter) dan bukan refund.'), { status: 400 });
    }
  }
  const reqId = typeof requestId === 'string' && /^[A-Za-z0-9_.:-]{1,120}$/.test(requestId) ? requestId : '';
  const rekTrim = typeof rekening === 'string' ? rekening.trim() : '';
  if (!invoiceId || !reqId || bayar === null || bayar <= 0 || !tanggalValid(tanggal) || !/^[^\p{Cc}]{2,100}$/u.test(rekTrim) || !oleh ||
      (cod && (refund || rekTrim !== '1101 Kas Tunai'))) {
    throw Object.assign(new Error('Invoice, ID permintaan, tanggal, nominal atau rekening tidak valid.'), { status: 400 });
  }

  let identitas = [invoiceId, reqId];
  if (mutasiBankId) {
    identitas = mutasiBankId.startsWith('BM-REK-') ? ['mutasi-rekening', mutasiBankId] : ['mutasi-bank', rekTrim, mutasiBankId];
  }
  const hash = createHash('sha256').update(JSON.stringify(identitas)).digest('hex');
  const id = `PAY-VPS-${hash}`;
  const tanda = JSON.stringify([
    bayar, tanggal, rekTrim,
    ...(cod ? ['COD'] : refund ? ['REFUND'] : mutasiBankId ? ['MUTASI', invoiceId] : []),
    ...(otorisasiOwner ? ['OWNER_OVERRIDE', alasanBersih] : []),
  ]);

  const invoices = readJSON(DATA_PATHS.invoices);
  const invIdx = invoices.findIndex((i) => i.id === invoiceId || i.nomorInvoice === invoiceId);
  if (invIdx === -1) throw Object.assign(new Error('Invoice tidak ditemukan.'), { status: 404 });
  const invoice = invoices[invIdx];
  const resolvedInvId = invoice.id;

  const lama = dbGet('payments', id);
  if (lama) {
    if (lama.tanda !== tanda) {
      throw Object.assign(new Error('ID permintaan sudah digunakan untuk rincian pembayaran berbeda.'), { status: 409 });
    }
    return { ...lama.hasil, deduplicated: true };
  }

  const tahap = normKey(invoice.statusPesanan ?? invoice.status);
  const acc = normKey(invoice.statusApproval ?? invoice.status);
  if (['batal', 'cancelled', 'canceled', 'draft'].includes(tahap) ||
      ['batal', 'cancelled', 'canceled', 'draft', 'menunggu owner', 'menunggu persetujuan', 'ditolak', 'rejected'].includes(acc)) {
    throw Object.assign(new Error('Invoice belum disetujui atau sudah batal.'), { status: 409 });
  }

  const locked = isDateInLockedPeriod(tanggal);
  if (locked) {
    throw Object.assign(new Error(`Periode ${locked.label || locked.dari} sudah dikunci.`), { status: 409 });
  }

  const rows = dbAll('payments').filter((p) => p.invoiceId === resolvedInvId || p.invoiceId === invoiceId);
  const { tersimpan, dibayar, slot, cocok } = ringkasHistoriInvoice(invoice, rows);
  if (!cocok) {
    throw Object.assign(new Error('Saldo atau riwayat pembayaran lama belum cocok. Rekonsiliasi invoice dulu.'), { status: 409 });
  }
  if (cod && bayar !== tersimpan) throw Object.assign(new Error('Nominal COD harus melunasi sisa tagihan.'), { status: 409 });
  const dibayarTunai = rows.reduce((s, d) => s + (d.metode === 'Kredit Retur' ? 0 : (sen(d.jumlah) ?? 0)), 0)
    + (rows.length === 0 ? dibayar : 0);
  if (refund && bayar > dibayarTunai) {
    throw Object.assign(new Error('Refund melebihi pembayaran tunai atau transfer yang masih tercatat.'), { status: 409 });
  }
  const adaRefundSebelumnya = rows.some((d) => d.metode === 'Refund' || (sen(d.jumlah) ?? 0) < 0);
  if (!refund) {
    if (otorisasiOwner) {
      if (slot < 3 && !adaRefundSebelumnya) {
        throw Object.assign(new Error('Otorisasi Owner hanya berlaku untuk pelunasan sisa setelah 3 slot pembayaran terpakai.'), { status: 409 });
      }
      if (bayar !== tersimpan) {
        throw Object.assign(new Error('Pelunasan dengan otorisasi Owner pasca-3-slot wajib melunasi seluruh sisa tagihan.'), { status: 409 });
      }
    } else if (slot >= 3 || bayar > tersimpan || (slot === 2 && bayar !== tersimpan)) {
      throw Object.assign(new Error('Pembayaran maksimal tiga kali, pembayaran ketiga wajib melunasi, dan nominal tidak boleh melebihi sisa.'), { status: 409 });
    }
  }

  if (mutasiBankId) {
    const dupMutasi = dbAll('payments').find((p) => p.mutasiBankId === mutasiBankId);
    if (dupMutasi) throw Object.assign(new Error('Mutasi bank sudah dicatat pada invoice lain.'), { status: 409 });
  }

  const perubahan = refund ? -bayar : bayar;
  const sisa = Math.max(0, (tersimpan - perubahan) / 100);
  const jumlah = bayar / 100;
  const totalTerbayar = Math.max(0, (dibayar + perubahan) / 100);
  const statusBaru = sisa === 0 ? 'paid' : totalTerbayar > 0 ? 'partial' : 'unpaid';
  const hasil = {
    id,
    invoiceId: resolvedInvId,
    sisa,
    sisaTagihan: sisa,
    jumlahBayar: totalTerbayar,
    status: statusBaru,
    slot: slot + (refund ? 0 : 1),
    ...(buktiUrlBersih ? { buktiTransferUrl: buktiUrlBersih, buktiTransferName: buktiNameBersih } : {}),
  };

  const aksi = refund ? 'Refund' : 'Pembayaran';
  const keterangan = `${aksi} invoice ${invoice.nomorInvoice ?? resolvedInvId}`;
  const kas = {
    id: `TRX-${id}`,
    invoiceId: resolvedInvId,
    tanggal,
    date: tanggal,
    nominal: jumlah,
    amount: jumlah,
    type: refund ? 'out' : 'in',
    tipe: refund ? 'KELUAR' : 'MASUK',
    kategori: refund ? 'Refund Penjualan' : otorisasiOwner ? 'Pelunasan Otorisasi Owner' : 'Pembayaran Invoice',
    category: refund ? 'Refund Penjualan' : otorisasiOwner ? 'Pelunasan Otorisasi Owner' : 'Pembayaran Invoice',
    rekening: rekTrim,
    sumberDana: rekTrim,
    keterangan,
    description: keterangan,
    createdBy: oleh,
    statusApproval: 'Disetujui',
    createdAt: new Date().toISOString(),
    ...(buktiUrlBersih ? { buktiTransferUrl: buktiUrlBersih, buktiTransferName: buktiNameBersih } : {}),
    ...(mutasiBankId ? { referensiTransaksi: `MUTASI-${mutasiBankId}` } : {}),
  };

  dbUpsert('payments', id, {
    id,
    invoiceId: resolvedInvId,
    tanggal,
    jumlah: perubahan / 100,
    metode: refund ? 'Refund' : cod ? 'Cash on Delivery (COD)' : rekTrim,
    ...(buktiUrlBersih ? { buktiTransferUrl: buktiUrlBersih, buktiTransferName: buktiNameBersih } : {}),
    ...(mutasiBankId ? { mutasiBankId } : {}),
    ...(otorisasiOwner ? { otorisasiOwner: true, alasanOtorisasi: alasanBersih } : {}),
    oleh,
    tanda,
    hasil,
  });

  dbUpsert('transactions', kas.id, kas);

  const piutang = '1200 Piutang Usaha';
  appendJournal({
    tanggal,
    keterangan,
    debitAkun: refund ? piutang : rekTrim,
    kreditAkun: refund ? rekTrim : piutang,
    nominal: jumlah,
    refId: kas.id,
    user: oleh,
  });

  const invoiceBaru = {
    ...invoice,
    id: resolvedInvId,
    sisaTagihan: sisa,
    remainingAmount: sisa,
    jumlahBayar: totalTerbayar,
    dpAmount: totalTerbayar,
    downPayment: totalTerbayar,
    status: statusBaru,
    updatedAt: new Date().toISOString(),
  };
  invoices[invIdx] = invoiceBaru;
  writeJSON(DATA_PATHS.invoices, invoices);

  if (otorisasiOwner) {
    addAuditLog('OTORISASI_PELUNASAN_PASCA_3_SLOT', `Owner ${oleh} mengotorisasi pelunasan sisa pasca-3-slot untuk ${invoice.nomorInvoice ?? resolvedInvId}: ${alasanBersih}`);
  } else {
    addAuditLog('ATOMIC_PAYMENT', `${aksi} ${invoice.nomorInvoice ?? resolvedInvId} Rp ${jumlah.toLocaleString('id-ID')} via ${rekTrim}`);
  }

  return hasil;
}

function ringkasPembayaranLokal(invoiceId) {
  const invoices = readJSON(DATA_PATHS.invoices);
  const invoice = invoices.find((i) => i.id === invoiceId || i.nomorInvoice === invoiceId);
  if (!invoice) return null;
  const rows = dbAll('payments').filter((p) => p.invoiceId === invoice.id || p.invoiceId === invoiceId);
  const txs = (dbAll('transactions') || []).filter((t) => t.invoiceId === invoice.id || t.invoiceId === invoiceId);
  return {
    invoice,
    barisBayar: rows,
    barisKas: txs,
    pembayaran: rows.length,
    kas: txs.length,
  };
}

// GET /api/invoices/:id/pembayaran-atomik (Aktif di Produksi & Staging)
router.get('/:id/pembayaran-atomik', requireRole('owner', 'admin'), async (req, res, next) => {
  try {
    const data = isPostgresActive()
      ? await pgRingkasPembayaran(req.params.id)
      : ringkasPembayaranLokal(req.params.id);
    return data ? res.json({ success: true, data }) : res.status(404).json({ success: false, error: 'Invoice tidak ditemukan.' });
  } catch (error) {
    return next(error);
  }
});

// POST /api/invoices/:id/pembayaran-atomik (Aktif di Produksi & Staging: 3 Slot + Opsi B Owner + Idempoten)
router.post('/:id/pembayaran-atomik', requireRole('owner', 'admin'), async (req, res, next) => {
  const {
    requestId, nominal, tanggal, rekening, cod = false, refund = false,
    mutasiBankId, otorisasiOwner = false, alasanOtorisasi,
    buktiTransferUrl = '', buktiTransferName = '',
  } = req.body ?? {};
  const payload = {
    invoiceId: req.params.id,
    requestId: requestId || req.header('x-idempotency-key') || `PAY-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`,
    nominal,
    tanggal: String(tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10),
    rekening: rekening || '1102 Bank BCA',
    cod: Boolean(cod),
    refund: Boolean(refund),
    mutasiBankId,
    otorisasiOwner: Boolean(otorisasiOwner),
    alasanOtorisasi,
    buktiTransferUrl,
    buktiTransferName,
    peran: req.userRole,
    oleh: req.user?.email || 'admin',
  };
  try {
    const data = isPostgresActive()
      ? await pgCatatPembayaran(payload)
      : catatPembayaranLokalAtomik(payload);
    return res.json({ success: true, data });
  } catch (error) {
    if ([400, 403, 404, 409, 503].includes(error.status)) {
      return res.status(error.status).json({ success: false, error: error.message });
    }
    return next(error);
  }
});

// Helper: Calculate invoice totals
export function calculateInvoiceTotals(items = [], discount = { type: 'nominal', value: 0 }, downPayment = 0, tax = {}) {
  const subTotal = items.reduce((sum, item) => sum + ((parseInt(item.price) || 0) * (parseInt(item.qty || item.quantity) || 0)), 0);

  let diskonNominal = 0;
  if (discount?.type === 'percent') {
    diskonNominal = Math.round((subTotal * (parseFloat(discount.value) || 0)) / 100);
  } else {
    diskonNominal = parseInt(discount?.value) || 0;
  }
  diskonNominal = Math.min(subTotal, Math.max(0, diskonNominal));

  const dpp = subTotal - diskonNominal;
  const ppnPct = Math.max(0, parseFloat(tax?.ppnPct) || 0);
  const pphPct = Math.max(0, parseFloat(tax?.pphPct) || 0);
  const ppnTermasuk = tax?.ppnTermasuk === true;
  const ppnNominal = ppnTermasuk
    ? Math.round(dpp * (ppnPct / (100 + ppnPct)))
    : Math.round(dpp * (ppnPct / 100));
  const pphNominal = Math.round(dpp * (pphPct / 100));

  const total = (ppnTermasuk ? dpp : dpp + ppnNominal) - pphNominal;
  const dp = Math.max(0, parseInt(downPayment) || 0);
  const sisaTagihan = Math.max(0, total - dp);

  return {
    subTotal,
    ppnPct,
    ppnNominal,
    pphPct,
    pphNominal,
    discount: { type: discount?.type || 'nominal', value: discount?.value || 0, nominal: diskonNominal },
    total,
    downPayment: dp,
    sisaTagihan,
    terbilang: angkaTerbilang(total)
  };
}

// GET /api/invoices
router.get('/', (req, res) => {
  const { search, status, customerId, includeVoid } = req.query;
  let invoices = readJSON(DATA_PATHS.invoices);
  if (includeVoid !== '1') {
    invoices = invoices.filter((i) => !i?.isVoid && normKey(i?.status) !== 'void');
  }

  if (search) {
    const q = search.toLowerCase();
    invoices = invoices.filter(i =>
      i.nomorInvoice?.toLowerCase().includes(q) ||
      i.customer?.name?.toLowerCase().includes(q) ||
      i.customerName?.toLowerCase().includes(q) ||
      i.customer?.businessName?.toLowerCase().includes(q)
    );
  }

  if (status && status !== 'Semua') {
    invoices = invoices.filter(i => (i.status || '').toLowerCase() === status.toLowerCase());
  }

  if (customerId) {
    invoices = invoices.filter(i => i.customerId === customerId);
  }

  res.json({ success: true, data: invoices });
});

// GET /api/invoices/payments — riwayat pembayaran kanonis untuk sinkronisasi APK.
router.get('/payments', (req, res) => {
  const invoiceId = String(req.query.invoiceId || '').trim();
  const payments = dbAll('payments')
    .filter((payment) => !invoiceId || payment.invoiceId === invoiceId)
    .sort((a, b) => String(a.tanggal || '').localeCompare(String(b.tanggal || '')));
  res.json({ success: true, data: payments });
});

// GET /api/invoices/:id
router.get('/:id', (req, res) => {
  const invoices = readJSON(DATA_PATHS.invoices);
  const invoice = invoices.find(i => i.id === req.params.id || i.nomorInvoice === req.params.id);
  if (!invoice) return res.status(404).json({ success: false, message: 'Invoice tidak ditemukan' });
  res.json({ success: true, data: invoice });
});

async function postInvoiceRecognitionJournal(inv, userEmail, bypassLock = false) {
  if (!inv || inv.journalPosted) return null;
  const st = normKey(inv.status);
  const stPes = normKey(inv.statusPesanan);
  if (['draft', 'batal', 'cancelled', 'canceled', 'void'].includes(st) || ['batal', 'cancelled', 'canceled', 'void'].includes(stPes)) {
    return null;
  }
  const total = Math.round(Number(inv.totalAkhir ?? inv.total ?? inv.totalAmount ?? 0));
  const ppn = Math.round(Number(inv.ppnNominal || 0));
  const pph = Math.round(Number(inv.pphNominal || 0));
  const dpp = Math.max(0, total - ppn + pph);
  if (total <= 0 || dpp <= 0) return null;

  const tgl = String(inv.tanggal || new Date().toISOString()).slice(0, 10);
  const noInv = inv.nomorInvoice || inv.id;
  const lines = [
    { accountCode: '1200', debit: total, kredit: 0, pesanan: noInv, memo: `Piutang Usaha ${noInv}` },
    ...(pph > 0 ? [{ accountCode: '1210', debit: pph, kredit: 0, pesanan: noInv, memo: `Piutang PPh ${noInv}` }] : []),
    { accountCode: '4100', debit: 0, kredit: dpp, pesanan: noInv, memo: `Penjualan ${inv.customerName || 'Customer'}` },
    ...(ppn > 0 ? [{ accountCode: '2300', debit: 0, kredit: ppn, pesanan: noInv, memo: `PPN Keluaran ${noInv}` }] : []),
  ];

  const rec = await postJournalEntry({
    tanggal: tgl,
    keterangan: `Pengakuan Invoice ${noInv} (${inv.customerName || 'Pelanggan'})`,
    refType: 'INVOICE',
    refId: inv.id,
    lines,
    user: userEmail || 'admin',
    bypassLock,
  });
  inv.journalPosted = true;
  inv.journalEntryId = rec.entry.id;

  const dp = Math.round(Number(inv.downPayment ?? inv.dpAmount ?? 0));
  if (dp > 0) {
    await postJournalEntry({
      tanggal: tgl,
      keterangan: `DP Awal Invoice ${noInv}`,
      refType: 'INVOICE_DP',
      refId: inv.id,
      lines: [
        { accountCode: '1100', debit: dp, kredit: 0, pesanan: noInv, memo: inv.rekening || '1102 Bank BCA' },
        { accountCode: '1200', debit: 0, kredit: dp, pesanan: noInv, memo: `Pelunasan DP ${noInv}` },
      ],
      user: userEmail || 'admin',
      bypassLock,
    });
  }
  return rec;
}

function assertCustomerCreditLimit({
  invoices,
  customerId,
  customerName,
  tambahanPiutang,
  excludeInvoiceId = null,
  overrideCreditLimit = false,
  userRole = 'admin',
}) {
  const customersForCredit = readJSON(DATA_PATHS.customers);
  const custNameLower = String(customerName || '').trim().toLowerCase();
  const matchedCreditCust = customersForCredit.find(
    (c) => (customerId && c.id === customerId) || (custNameLower && String(c.name || '').trim().toLowerCase() === custNameLower)
  );
  const limitKredit = Number(matchedCreditCust?.limitKredit ?? matchedCreditCust?.batasKredit ?? 0);
  if (limitKredit <= 0) return null;

  const currentPiutang = invoices
    .filter((i) => {
      if (excludeInvoiceId && i.id === excludeInvoiceId) return false;
      const stLower = normKey(i.status);
      const stPesLower = normKey(i.statusPesanan);
      if (stLower === 'cancelled' || stLower === 'batal' || stPesLower === 'batal' || stLower === 'draft') return false;
      const iCustName = String(i.customerName || i.customer?.name || '').trim().toLowerCase();
      return (matchedCreditCust?.id && i.customerId === matchedCreditCust.id) || (custNameLower && iCustName === custNameLower);
    })
    .reduce((s, i) => s + Math.max(0, Number(i.sisaTagihan ?? i.remainingAmount ?? 0)), 0);

  const projectedPiutang = currentPiutang + Math.max(0, Number(tambahanPiutang || 0));
  const ownerOverride = overrideCreditLimit === true && userRole === 'owner';
  if (projectedPiutang > limitKredit && !ownerOverride) {
    return {
      success: false,
      code: 'CREDIT_LIMIT_EXCEEDED',
      error: `Melebihi limit kredit customer (Rp ${projectedPiutang.toLocaleString('id-ID')} > batas Rp ${limitKredit.toLocaleString('id-ID')}). Butuh otorisasi Owner.`,
      currentPiutang,
      limitKredit,
      projectedPiutang,
    };
  }
  return null;
}

// POST /api/invoices (Create Invoice + Idempotency + Period Lock + Multi-Line PPN Split Journal)
router.post('/', async (req, res, next) => {
  const invoices = readJSON(DATA_PATHS.invoices);
  const reqId = String(req.body?.requestId || req.header('x-idempotency-key') || '').trim();
  const requestedId = String(req.body?.id || '').trim();
  if (requestedId && !/^[A-Za-z0-9_.:-]{1,120}$/.test(requestedId)) {
    return res.status(400).json({ success: false, error: 'ID invoice tidak valid.' });
  }
  if (reqId) {
    const existingDup = invoices.find((i) => i.requestId === reqId);
    if (existingDup) {
      if (requestedId && existingDup.id !== requestedId) {
        return res.status(409).json({ success: false, code: 'IDEMPOTENCY_CONFLICT', error: 'Request ID invoice sudah dipakai oleh invoice lain.' });
      }
      return res.json({ success: true, deduplicated: true, data: existingDup });
    }
  }
  if (requestedId && invoices.some((i) => i.id === requestedId)) {
    return res.status(409).json({ success: false, code: 'INVOICE_ID_EXISTS', error: 'ID invoice sudah terdaftar; muat ulang data sebelum membuat invoice.' });
  }

  const tgl = String(req.body?.tanggal || new Date().toISOString()).slice(0, 10);
  const locked = isDateInLockedPeriod(tgl);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }

  const {
    nomorInvoice,
    tanggal,
    customerId,
    customer,
    shippingMethod = 'SELF_DELIVERY',
    status = 'Draft',
    items = [],
    discount = { type: 'nominal', value: 0 },
    ppnPct = 0,
    pphPct = 0,
    note = '',
    ppnTermasuk = false,
  } = req.body;
  const rawDp = req.body?.downPayment ?? req.body?.dpAmount ?? 0;

  const finalNomorInvoice = (nomorInvoice && nomorInvoice.trim()) ? nomorInvoice.trim() : generateInvoiceNumber();
  const totals = calculateInvoiceTotals(items, discount, rawDp, { ppnPct, pphPct, ppnTermasuk });
  if (totals.downPayment > totals.total) {
    return res.status(409).json({ success: false, error: 'Nominal DP tidak boleh melebihi total tagihan invoice.' });
  }

  // Credit Limit Check (SAP/Odoo B2B Receivable Control)
  const checkKredit = assertCustomerCreditLimit({
    invoices,
    customerId,
    customerName: req.body?.customerName || customer?.name || '',
    tambahanPiutang: Math.max(0, Number(totals.sisaTagihan || 0)),
    overrideCreditLimit: req.body?.overrideCreditLimit === true,
    userRole: req.userRole,
  });
  if (normKey(status) !== 'draft' && checkKredit) {
    return res.status(409).json(checkKredit);
  }

  let finalCustomerId = customerId;
  if (customer && customer.name) {
    const customers = readJSON(DATA_PATHS.customers);
    let existingCust = customers.find(c => c.id === customerId || (c.name.toLowerCase() === customer.name.toLowerCase() && (!customer.phone || c.phone === customer.phone)));
    if (!existingCust) {
      existingCust = {
        id: `CUST-${Date.now()}`,
        name: customer.name.trim(),
        businessName: (customer.businessName || '').trim(),
        address: (customer.address || '').trim(),
        location: (customer.location || '').trim(),
        phone: (customer.phone || '').trim(),
        email: (customer.email || '').trim(),
        createdAt: new Date().toISOString()
      };
      customers.unshift(existingCust);
      writeJSON(DATA_PATHS.customers, customers);
    }
    finalCustomerId = existingCust.id;
  }

  const newInvoice = {
    id: requestedId || `INV-${Date.now()}`,
    ...(reqId ? { requestId: reqId } : {}),
    nomorInvoice: finalNomorInvoice,
    tanggal: tanggal || new Date().toISOString(),
    customerId: finalCustomerId || null,
    customer: customer || { name: req.body.customerName || 'Pelanggan Umum' },
    customerName: req.body.customerName || customer?.name || 'Pelanggan Umum',
    shippingMethod: shippingMethod === 'BITESHIP' ? 'BITESHIP' : 'SELF_DELIVERY',
    status: status || 'Draft',
    statusPesanan: req.body?.statusPesanan || status || 'Draft',
    statusApproval: req.body?.statusApproval || (normKey(status) === 'draft' ? 'Draft' : 'Disetujui'),
    items: items.map((it, idx) => ({
      no: idx + 1,
      productId: it.productId || null,
      itemType: it.itemType || 'body',
      kode: it.kode || it.sku || '',
      keterangan: it.keterangan || it.name || '',
      qty: parseInt(it.qty || it.quantity || 1),
      unit: it.unit || 'Pcs',
      price: parseInt(it.price || 0),
      total: (parseInt(it.price || 0)) * (parseInt(it.qty || it.quantity || 1)),
      printSablon: it.printSablon || 'Tidak',
      warnaSablon: it.warnaSablon || '',
      relatedBodyItemId: it.relatedBodyItemId || null
    })),
    subTotal: totals.subTotal,
    ppnPct: totals.ppnPct,
    ppnTermasuk,
    ppnNominal: totals.ppnNominal,
    pphPct: totals.pphPct,
    pphNominal: totals.pphNominal,
    discount: totals.discount,
    total: totals.total,
    totalAkhir: totals.total,
    downPayment: totals.downPayment,
    dpAmount: totals.downPayment,
    jumlahBayar: totals.downPayment,
    sisaTagihan: totals.sisaTagihan,
    remainingAmount: totals.sisaTagihan,
    terbilang: totals.terbilang,
    note: note || '',
    catatan: req.body?.catatan || note || '',
    paymentTerms: req.body?.paymentTerms || 'CASH',
    remainingAmount: totals.sisaTagihan,
    dueDate: req.body?.dueDate ?? null,
    alamatKirim: req.body?.alamatKirim || '',
    marketing: req.body?.marketing || '',
    tanggalKirim: req.body?.tanggalKirim || null,
    accOwner: req.body?.accOwner === true,
    produksiTanpaDp: req.body?.produksiTanpaDp === true,
    versi: Number.isInteger(req.body?.versi) ? req.body.versi : 1,
    stockDeducted: false,
    woStockDeducted: false,
    deductedItemKeys: [],
    createdAt: new Date().toISOString()
  };

  try {
    await postInvoiceRecognitionJournal(newInvoice, req.user?.email, req.userRole === 'owner');
  } catch (err) {
    if ([400, 409].includes(err.status)) {
      return res.status(err.status).json({ success: false, code: err.code, error: err.message });
    }
    return next(err);
  }

  invoices.unshift(newInvoice);
  writeJSON(DATA_PATHS.invoices, invoices);
  if (normKey(newInvoice.status) !== 'draft' && normKey(newInvoice.status) !== 'cancelled') {
    adjustStockReservation(newInvoice.items, 1);
  }

  addAuditLog('CREATE_INVOICE', `Membuat Invoice baru ${newInvoice.nomorInvoice} senilai Rp ${newInvoice.total.toLocaleString('id-ID')} untuk ${newInvoice.customer.name}`);
  addNotification('📄 Invoice Baru Diterbitkan', `Invoice ${newInvoice.nomorInvoice} (${newInvoice.customer.name}) berhasil dibuat. Status: ${newInvoice.status}.`, 'invoice', '/invoices');

  res.status(201).json({ success: true, data: newInvoice });
});

// PUT /api/invoices/:id (Update Invoice)
router.put('/:id', (req, res) => {
  const invoices = readJSON(DATA_PATHS.invoices);
  const idx = invoices.findIndex(i => i.id === req.params.id || i.nomorInvoice === req.params.id);
  if (idx === -1) return res.status(404).json({ success: false, message: 'Invoice tidak ditemukan' });

  const existing = invoices[idx];
  const tgl = String(req.body?.tanggal || existing.tanggal || new Date().toISOString()).slice(0, 10);
  const locked = isDateInLockedPeriod(tgl);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }

  const items = req.body.items !== undefined ? req.body.items : existing.items;
  const discount = req.body.discount !== undefined ? req.body.discount : existing.discount;
  const downPayment = req.body.downPayment !== undefined
    ? req.body.downPayment
    : req.body.dpAmount !== undefined
    ? req.body.dpAmount
    : (existing.downPayment ?? existing.dpAmount ?? 0);

  const totals = calculateInvoiceTotals(items, discount, downPayment, {
    ppnPct: req.body.ppnPct ?? existing.ppnPct ?? 0,
    pphPct: req.body.pphPct ?? existing.pphPct ?? 0,
    ppnTermasuk: req.body.ppnTermasuk ?? existing.ppnTermasuk ?? false,
  });

  if (totals.downPayment > totals.total || Number(req.body?.sisaTagihan ?? totals.sisaTagihan) < 0) {
    return res.status(409).json({ success: false, error: 'Nominal pembayaran tidak boleh melebihi total tagihan invoice (overpay ditolak).' });
  }

  const finalSisa = req.body.sisaTagihan !== undefined ? Math.max(0, Number(req.body.sisaTagihan)) : totals.sisaTagihan;
  const wasCancelled = normKey(existing.status) === 'cancelled' || normKey(existing.statusPesanan) === 'batal';
  const nowCancelled = normKey(req.body?.status ?? existing.status) === 'cancelled' || normKey(req.body?.statusPesanan ?? existing.statusPesanan) === 'batal';
  if (!wasCancelled && nowCancelled) {
    adjustStockReservation(existing.items, -1);
  }
  invoices[idx] = {
    ...existing,
    ...req.body,
    items: (items || []).map((it, i) => ({
      no: i + 1,
      productId: it.productId || null,
      itemType: it.itemType || 'body',
      kode: it.kode || it.sku || '',
      keterangan: it.keterangan || it.name || '',
      qty: parseInt(it.qty || it.quantity || 1),
      unit: it.unit || 'Pcs',
      price: parseInt(it.price || 0),
      total: (parseInt(it.price || 0)) * (parseInt(it.qty || it.quantity || 1)),
      printSablon: it.printSablon || 'Tidak',
      warnaSablon: it.warnaSablon || '',
      relatedBodyItemId: it.relatedBodyItemId || null
    })),
    subTotal: totals.subTotal,
    ppnPct: totals.ppnPct,
    ppnNominal: totals.ppnNominal,
    pphPct: totals.pphPct,
    pphNominal: totals.pphNominal,
    discount: totals.discount,
    total: totals.total,
    totalAkhir: totals.total,
    downPayment: totals.downPayment,
    dpAmount: totals.downPayment,
    jumlahBayar: totals.downPayment,
    sisaTagihan: finalSisa,
    remainingAmount: finalSisa,
    terbilang: totals.terbilang,
    updatedAt: new Date().toISOString()
  };

  writeJSON(DATA_PATHS.invoices, invoices);
  addAuditLog('UPDATE_INVOICE', `Memperbarui data Invoice #${invoices[idx].nomorInvoice || invoices[idx].id}`);

  res.json({ success: true, data: invoices[idx] });
});

// PUT /api/invoices/:id/status (Workflow Status + Anti-Double-Cut 1x Stock Deduction + Advisory Lock)
router.put('/:id/status', async (req, res, next) => {
  try {
    const updated = await pgWithAdvisoryLock('stock_inventory', async () => {
      const invoices = readJSON(DATA_PATHS.invoices);
      const idx = invoices.findIndex(i => i.id === req.params.id || i.nomorInvoice === req.params.id);
      if (idx === -1) return null;

      const invoice = invoices[idx];
      const tgl = String(req.body?.tanggal || invoice.tanggal || new Date().toISOString()).slice(0, 10);
      const locked = isDateInLockedPeriod(tgl);
      if (locked && req.userRole !== 'owner') {
        throw Object.assign(new Error(`Periode ${locked.label || locked.dari} sudah dikunci.`), { status: 409, code: 'PERIOD_LOCKED' });
      }

      const { status } = req.body;
      const oldStatus = invoice.status;
      const normStatus = normKey(status);
      const normOldStatus = normKey(oldStatus);
      if (normOldStatus === 'draft' && !['draft', 'batal', 'cancelled', 'canceled', 'void'].includes(normStatus)) {
        const checkKredit = assertCustomerCreditLimit({
          invoices,
          customerId: invoice.customerId,
          customerName: invoice.customerName || invoice.customer?.name || '',
          tambahanPiutang: Math.max(0, Number(invoice.sisaTagihan ?? invoice.remainingAmount ?? invoice.total ?? 0)),
          excludeInvoiceId: invoice.id,
          overrideCreditLimit: req.body?.overrideCreditLimit === true,
          userRole: req.userRole,
        });
        if (checkKredit) {
          throw Object.assign(new Error(checkKredit.error), { status: 409, code: checkKredit.code, payload: checkKredit });
        }
      }
      invoice.status = status;
      invoice.updatedAt = new Date().toISOString();
      if (['lunas', 'paid'].includes(normStatus)) {
        invoice.paidAt = new Date().toISOString();
        invoice.downPayment = invoice.total;
        invoice.dpAmount = invoice.total;
        invoice.jumlahBayar = invoice.total;
        invoice.sisaTagihan = 0;
        invoice.remainingAmount = 0;
      }

      if (!invoice.journalPosted && !['draft', 'batal', 'cancelled', 'canceled', 'void'].includes(normStatus)) {
        await postInvoiceRecognitionJournal(invoice, req.user?.email, req.userRole === 'owner');
      }

      // Potong stok HANYA 1x untuk item Bypass (Polos / Tutup) yang belum dipotong oleh Work Order atau Surat Jalan.
      if (['dikirim', 'sent', 'lunas', 'paid'].includes(normStatus) && !invoice.stockDeducted) {
        const products = readJSON(DATA_PATHS.products);
        const workOrders = dbAll('workOrders') || [];
        const linkedWos = workOrders.filter((w) => w.invoiceId === invoice.id || w.invoiceId === invoice.nomorInvoice);
        const deductedSet = new Set((invoice.deductedItemKeys || []).map(normKey));
        let anyDeducted = false;
        let deferredSablon = false;

        for (const item of invoice.items || []) {
          const k = itemKey(item);
          if (k && deductedSet.has(k)) continue;

          const matchingWo = linkedWos.some((w) =>
            normKey(w.skuBahan) === normKey(item.kode || item.sku) ||
            normKey(w.skuHasil) === normKey(item.kode || item.sku) ||
            normKey(w.namaHasil) === normKey(item.keterangan || item.name)
          );
          if (isSablonItem(item) || matchingWo) {
            deferredSablon = true;
            continue;
          }

          const pIdx = products.findIndex((p) =>
            p.id === item.productId ||
            (item.kode && normKey(p.sku || p.kodeBarang) === normKey(item.kode)) ||
            normKey(p.name || p.namaBarang) === normKey(item.keterangan)
          );
          if (pIdx !== -1) {
            products[pIdx].stock = Math.max(0, Number(products[pIdx].stock || 0) - Number(item.qty || 1));
            if (k) deductedSet.add(k);
            anyDeducted = true;
          }
        }

        if (anyDeducted) {
          writeJSON(DATA_PATHS.products, products);
          invoice.deductedItemKeys = Array.from(deductedSet);
          addAuditLog('INVOICE_STOCK_DEDUCTED', `Stok item bypass dipotong 1x untuk Invoice ${invoice.nomorInvoice || invoice.id}`);
        }
        if (!deferredSablon || invoice.woStockDeducted) {
          invoice.stockDeducted = true;
        }
      }

      writeJSON(DATA_PATHS.invoices, invoices);
      addAuditLog('UPDATE_INVOICE_STATUS', `Status Invoice ${invoice.nomorInvoice || invoice.id} diubah dari "${oldStatus}" ke "${status}"`);
      addNotification('📋 Status Invoice Diperbarui', `Invoice ${invoice.nomorInvoice || invoice.id} sekarang berstatus: ${status}`, 'invoice', '/invoices');
      return invoice;
    });
    if (!updated) return res.status(404).json({ success: false, message: 'Invoice tidak ditemukan' });
    return res.json({ success: true, data: updated });
  } catch (err) {
    if ([400, 409].includes(err.status)) {
      return res.status(err.status).json({ success: false, code: err.code, error: err.message });
    }
    return next(err);
  }
});

// POST /api/invoices/:id/reorder
router.post('/:id/reorder', (req, res) => {
  const invoices = readJSON(DATA_PATHS.invoices);
  const source = invoices.find(i => i.id === req.params.id || i.nomorInvoice === req.params.id);
  if (!source) return res.status(404).json({ success: false, message: 'Invoice asal tidak ditemukan' });

  const newNomorInvoice = generateInvoiceNumber();
  const totals = calculateInvoiceTotals(source.items, source.discount, 0);

  const reorderDraft = {
    id: `INV-${Date.now()}`,
    nomorInvoice: newNomorInvoice,
    tanggal: new Date().toISOString(),
    customerId: source.customerId,
    customer: source.customer,
    shippingMethod: source.shippingMethod || 'SELF_DELIVERY',
    status: 'Draft',
    statusApproval: 'Draft',
    items: (source.items || []).map(it => ({ ...it })),
    subTotal: totals.subTotal,
    ppnPct: totals.ppnPct,
    ppnNominal: totals.ppnNominal,
    pphPct: totals.pphPct,
    pphNominal: totals.pphNominal,
    discount: totals.discount,
    total: totals.total,
    totalAkhir: totals.total,
    downPayment: 0,
    dpAmount: 0,
    jumlahBayar: 0,
    sisaTagihan: totals.total,
    remainingAmount: totals.total,
    terbilang: totals.terbilang,
    note: `Pesan Ulang dari Invoice #${source.nomorInvoice || source.id}`,
    stockDeducted: false,
    woStockDeducted: false,
    deductedItemKeys: [],
    createdAt: new Date().toISOString()
  };

  invoices.unshift(reorderDraft);
  writeJSON(DATA_PATHS.invoices, invoices);

  addAuditLog('REORDER_INVOICE', `Pesan Ulang dibuat: Draft Invoice ${reorderDraft.nomorInvoice} dari Invoice ${source.nomorInvoice || source.id}`);

  res.status(201).json({ success: true, data: reorderDraft });
});

// GET /api/invoices/:id/pdf (Generate Proforma Invoice PDF dgn Rekening Utama Dinamis)
router.get('/:id/pdf', (req, res) => {
  const invoices = readJSON(DATA_PATHS.invoices);
  const inv = invoices.find(i => i.id === req.params.id || i.nomorInvoice === req.params.id);
  if (!inv) return res.status(404).json({ success: false, message: 'Invoice tidak ditemukan' });

  try {
    const doc = new PDFDocument({ size: 'A4', margin: 40 });
    const primaryBank = getPrimaryBankAccount();

    res.setHeader('Content-Type', 'application/pdf');
    res.setHeader('Content-Disposition', `inline; filename="Invoice-${(inv.nomorInvoice || inv.id).replace(/\//g, '_')}.pdf"`);

    doc.pipe(res);

    const darkGray = '#334155';
    const lightGray = '#64748b';
    const borderGray = '#cbd5e1';

    // 1. Header: PT IndoPack Lestari
    doc.fontSize(18).fillColor('#8E0E24').text('PT IndoPack Lestari', 40, 40, { bold: true });
    doc.fontSize(8.5).fillColor(lightGray).text('Pabrik Sablon & Kemasan Cup Plastik Indonesia', 40, 62);
    doc.text('Email: admin@indopacklestari.com | Web: https://indopacklestari.com', 40, 74);

    doc.fontSize(16).fillColor('#8E0E24').text('PROFORMA INVOICE', 320, 40, { align: 'right', bold: true });
    doc.fontSize(9).fillColor(darkGray).text(`Tanggal  : ${formatTanggalIndonesia(inv.tanggal)}`, 320, 62, { align: 'right' });
    doc.fontSize(9).fillColor(darkGray).text(`No. Inv   : ${inv.nomorInvoice || inv.id}`, 320, 74, { align: 'right' });

    doc.moveTo(40, 92).lineTo(555, 92).strokeColor(borderGray).lineWidth(1).stroke();

    // 2. Customer & Shipping
    doc.fontSize(9).fillColor(lightGray).text('KEPADA :', 40, 102, { bold: true });
    const custName = inv.customer?.name || inv.customerName || 'Pelanggan';
    const businessName = inv.customer?.businessName ? ` (${inv.customer.businessName})` : '';
    doc.fontSize(10).fillColor('#0f172a').text(`${custName}${businessName}`, 40, 115, { bold: true });
    doc.fontSize(8.5).fillColor(darkGray).text(String(inv.customer?.address || inv.shippingAddress || 'Alamat tidak dicantumkan'), 40, 128, { width: 300 });
    const custPhone = inv.customer?.phone || inv.customerPhone;
    if (custPhone) {
      doc.text(`Telp/WA: ${custPhone}`, 40, 142);
    }

    doc.fontSize(9).fillColor(lightGray).text('METODE PENGIRIMAN :', 340, 102, { bold: true });
    const shipLabel = inv.shippingMethod === 'BITESHIP' ? 'Kurir Biteship (Otomatis Resi)' : 'Antar Sendiri (Self-Delivery / Surat Jalan)';
    doc.fontSize(9.5).fillColor('#0f172a').text(shipLabel, 340, 115, { bold: true });
    doc.fontSize(8.5).fillColor(darkGray).text(`Status Invoice: ${inv.status || 'Draft'}`, 340, 128);

    doc.moveTo(40, 160).lineTo(555, 160).strokeColor(borderGray).lineWidth(0.5).stroke();

    // 3. Items Table Header
    let currentY = 172;
    doc.rect(40, currentY, 515, 20).fill('#f1f5f9');
    doc.fontSize(8.5).fillColor('#0f172a');
    doc.text('NO', 46, currentY + 5, { width: 25, bold: true });
    doc.text('KODE / SKU', 75, currentY + 5, { width: 65, bold: true });
    doc.text('DESKRIPSI BARANG', 140, currentY + 5, { width: 175, bold: true });
    doc.text('QTY', 320, currentY + 5, { width: 35, align: 'center', bold: true });
    doc.text('UNIT', 360, currentY + 5, { width: 35, align: 'center', bold: true });
    doc.text('HARGA', 400, currentY + 5, { width: 65, align: 'right', bold: true });
    doc.text('JUMLAH', 470, currentY + 5, { width: 80, align: 'right', bold: true });
    currentY += 24;

    // 4. Items Rows
    (inv.items || []).forEach((item, idx) => {
      if (currentY > 640) {
        doc.addPage();
        currentY = 40;
      }
      const isTutup = item.itemType === 'tutup';
      const hasSablon = item.printSablon && item.printSablon !== 'Tidak';
      const rowHeight = hasSablon ? 26 : 18;
      const itemQty = Number(item.qty || item.quantity || 1);
      const itemPrice = Number(item.price || 0);
      const itemTotal = Number(item.total || itemQty * itemPrice);

      doc.fontSize(8.5).fillColor(darkGray);
      doc.text(String(idx + 1), 46, currentY + 3, { width: 25 });
      doc.text(String(item.kode || item.sku || '-'), 75, currentY + 3, { width: 65 });
      const nameText = isTutup ? `  └ [Tutup] ${item.keterangan || item.name}` : (item.keterangan || item.name);
      doc.text(nameText, 140, currentY + 3, { width: 175, bold: !isTutup });

      if (hasSablon) {
        doc.fontSize(7.5).fillColor('#8E0E24').text(`* Sablon: ${item.printSablon}${item.warnaSablon ? ` (${item.warnaSablon})` : ''}`, 145, currentY + 14);
        doc.fontSize(8.5).fillColor(darkGray);
      }

      doc.text(String(itemQty), 320, currentY + 3, { width: 35, align: 'center' });
      doc.text(String(item.unit || 'Pcs'), 360, currentY + 3, { width: 35, align: 'center' });
      doc.text(`Rp ${itemPrice.toLocaleString('id-ID')}`, 400, currentY + 3, { width: 65, align: 'right' });
      doc.text(`Rp ${itemTotal.toLocaleString('id-ID')}`, 470, currentY + 3, { width: 80, align: 'right', bold: true });

      currentY += rowHeight;
    });

    currentY += 8;

    // 5. Dynamic Primary Bank Info (Left) & Sub Total / Calculations (Right)
    const calcStartY = currentY;
    const finalSubTotal = parseInt(inv.subTotal || inv.subtotal || 0);
    const finalTotal = parseInt(inv.total || inv.totalAmount || finalSubTotal);
    const finalDP = parseInt(inv.downPayment ?? inv.dpAmount ?? (inv.status === 'paid' || inv.status === 'Lunas' ? finalTotal : 0));
    const finalSisa = Math.max(0, inv.sisaTagihan !== undefined ? parseInt(inv.sisaTagihan) : (finalTotal - finalDP));

    doc.rect(40, calcStartY, 260, 75).fillAndStroke('#f8fafc', borderGray);
    doc.fontSize(8.5).fillColor('#0f172a').text('PEMBAYARAN DAPAT DITRANSFER KE :', 48, calcStartY + 8, { bold: true });
    doc.fontSize(8).fillColor(darkGray).text(`Bank ${primaryBank.bank}${primaryBank.cabang ? ` (${primaryBank.cabang})` : ''}`, 48, calcStartY + 24);
    doc.text(`No. Rekening : ${primaryBank.nomorRekening}`, 48, calcStartY + 36, { bold: true });
    doc.text(`Atas Nama    : ${primaryBank.atasNama}`, 48, calcStartY + 48);
    doc.fontSize(7.5).fillColor(lightGray).text('* Mohon konfirmasi bukti transfer setelah pembayaran.', 48, calcStartY + 60);

    doc.fontSize(8.5).fillColor(darkGray).text('SUB TOTAL :', 320, calcStartY + 4);
    doc.text(`Rp ${finalSubTotal.toLocaleString('id-ID')}`, 430, calcStartY + 4, { width: 120, align: 'right', bold: true });

    let rightY = calcStartY + 16;
    const discVal = parseInt(inv.discount?.nominal !== undefined ? inv.discount.nominal : (inv.discount || 0));
    if (discVal > 0) {
      doc.text('DISKON / POTONGAN :', 320, rightY);
      doc.fillColor('#dc2626').text(`- Rp ${discVal.toLocaleString('id-ID')}`, 430, rightY, { width: 120, align: 'right' });
      doc.fillColor(darkGray);
      rightY += 12;
    }

    doc.moveTo(320, rightY + 2).lineTo(555, rightY + 2).strokeColor(borderGray).stroke();
    rightY += 6;

    doc.fontSize(9.5).fillColor('#0f172a').text('TOTAL PROFORMA :', 320, rightY, { bold: true });
    doc.text(`Rp ${finalTotal.toLocaleString('id-ID')}`, 430, rightY, { width: 120, align: 'right', bold: true });
    rightY += 14;

    doc.fontSize(8.5).fillColor(darkGray).text('SUDAH DIBAYAR / DP :', 320, rightY);
    doc.text(`Rp ${finalDP.toLocaleString('id-ID')}`, 430, rightY, { width: 120, align: 'right' });
    rightY += 12;

    doc.fontSize(9.5).fillColor('#8E0E24').text('SISA TAGIHAN :', 320, rightY, { bold: true });
    doc.text(`Rp ${finalSisa.toLocaleString('id-ID')}`, 430, rightY, { width: 120, align: 'right', bold: true });

    currentY = Math.max(calcStartY + 85, rightY + 20);

    // 6. Baris Terbilang
    doc.rect(40, currentY, 515, 20).fill('#f1f5f9');
    doc.fontSize(8).fillColor(darkGray).text('TERBILANG :', 46, currentY + 5, { bold: true });
    doc.fontSize(8).fillColor('#0f172a').text(String(inv.terbilang || angkaTerbilang(finalTotal)), 110, currentY + 5, { bold: true, width: 440 });

    currentY += 28;

    if (inv.note) {
      doc.fontSize(8).fillColor(lightGray).text('CATATAN / NOTE :', 40, currentY, { bold: true });
      doc.fontSize(8).fillColor(darkGray).text(String(inv.note), 40, currentY + 10, { width: 515 });
      currentY += 28;
    }

    currentY = Math.max(currentY + 10, 680);
    doc.fontSize(8.5).fillColor(darkGray);
    doc.text('Yang Menerima,', 80, currentY, { align: 'center', width: 140 });
    doc.text('Bagian Penjualan,', 360, currentY, { align: 'center', width: 140 });

    doc.text('( ......................................... )', 80, currentY + 55, { align: 'center', width: 140 });
    doc.text('( PT IndoPack Lestari )', 360, currentY + 55, { align: 'center', width: 140, bold: true });

    doc.end();
  } catch (err) {
    console.error('PDF Generation Error:', err);
    if (!res.headersSent) {
      res.status(500).json({ success: false, message: 'Gagal membuat PDF Invoice: ' + err.message });
    }
  }
});

// DELETE /api/invoices/:id (Soft-Delete / Void + Jurnal Pembalik Otomatis)
router.delete('/:id', async (req, res, next) => {
  let invoices = readJSON(DATA_PATHS.invoices);
  const idx = invoices.findIndex(i => i.id === req.params.id || i.nomorInvoice === req.params.id);
  if (idx === -1) return res.status(404).json({ success: false, message: 'Invoice tidak ditemukan' });

  const target = invoices[idx];
  const tgl = String(target.tanggal || new Date().toISOString()).slice(0, 10);
  const locked = isDateInLockedPeriod(tgl);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }

  try {
    const rev = await reverseEntriesByRef(target.id, {
      tanggal: new Date().toISOString().slice(0, 10),
      keterangan: `Void Invoice #${target.nomorInvoice || target.id}`,
      user: req.user?.email,
      bypassLock: req.userRole === 'owner',
    });

    if (req.query.hard === '1' && req.userRole === 'owner' && normKey(target.status) === 'draft' && !target.journalPosted && rev.length === 0) {
      invoices = invoices.filter(i => i.id !== target.id);
      writeJSON(DATA_PATHS.invoices, invoices);
      addAuditLog('DELETE_INVOICE', `Menghapus draft Invoice #${target.nomorInvoice || target.id}`);
      return res.json({ success: true, message: `Draft Invoice #${target.nomorInvoice || target.id} berhasil dihapus` });
    }

    invoices[idx] = {
      ...target,
      isVoid: true,
      status: 'Void',
      statusPesanan: 'Batal',
      sisaTagihan: 0,
      remainingAmount: 0,
      voidedAt: new Date().toISOString(),
      voidedBy: req.user?.email || 'admin',
    };
    writeJSON(DATA_PATHS.invoices, invoices);

    addAuditLog('VOID_INVOICE', `Void Invoice #${target.nomorInvoice || target.id} (+${rev.length} jurnal pembalik)`);
    return res.json({
      success: true,
      message: `Invoice #${target.nomorInvoice || target.id} berhasil di-void & jurnal dibalik`,
      reversedCount: rev.length,
      data: invoices[idx],
    });
  } catch (err) {
    return next(err);
  }
});

export default router;
