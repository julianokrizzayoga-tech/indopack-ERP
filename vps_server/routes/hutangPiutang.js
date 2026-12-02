import express from 'express';
import { dbAll, dbGet, dbUpsert, dbDelete } from '../db/sqlite.js';
import { appendAuditLog, appendJournal } from '../utils/dataHelpers.js';
import { reverseEntriesByRef } from '../utils/doubleEntry.js';
import { requireRole, isDateInLockedPeriod } from '../middleware/security.js';

const router = express.Router();

// GET /api/hutang-piutang (Owner & Admin only; operator may still POST /terima-barang)
router.get('/', requireRole('owner', 'admin'), (req, res) => {
  const includeVoid = req.query.includeVoid === '1';
  const rawHutang = dbAll('hutangPiutang');
  const activeHp = includeVoid ? rawHutang : rawHutang.filter((h) => !h?.isVoid && String(h?.status || '').toLowerCase() !== 'void');
  const hutangList = activeHp.filter((h) => String(h.tipe || 'HUTANG').toUpperCase() !== 'PIUTANG');
  const manualPiutang = activeHp
    .filter((h) => String(h.tipe || '').toUpperCase() === 'PIUTANG')
    .map((p) => {
      const total = Number(p.total || 0);
      const bayar = Number(p.sudahBayar || 0);
      const sisa = Math.max(0, Number(p.sisa ?? (total - bayar)));
      return {
        ...p,
        tipe: 'PIUTANG',
        total,
        sudahBayar: bayar,
        sisa,
        status: sisa <= 0 ? 'LUNAS' : bayar > 0 ? `DP ${Math.round((bayar / (total || 1)) * 100)}%` : 'BELUM LUNAS',
        source: p.source || 'manual_opening',
      };
    });
  const invoices = dbAll('invoices');
  const piutangInvoices = invoices
    .filter((inv) => !inv?.isVoid && inv.statusPesanan !== 'Batal' && String(inv?.status || '').toLowerCase() !== 'void')
    .map((inv) => {
      const total = Number(inv.totalTagihan || inv.totalAmount || 0);
      const bayar = Number(inv.jumlahBayar || inv.dpMasuk || 0);
      const sisa = Math.max(0, total - bayar);
      return {
        id: inv.id,
        tipe: 'PIUTANG',
        tanggal: inv.tanggal || inv.createdAt?.slice(0, 10) || '',
        pihak: inv.customerName || inv.customer?.name || '-',
        nomorRef: inv.nomorInvoice || inv.id,
        total,
        sudahBayar: bayar,
        sisa,
        jatuhTempo: inv.jatuhTempo || '',
        status: sisa <= 0 ? 'LUNAS' : bayar > 0 ? `DP ${Math.round((bayar / (total || 1)) * 100)}%` : 'BELUM LUNAS',
        source: 'invoice'
      };
    });

  const allPiutang = [...piutangInvoices, ...manualPiutang];
  const totalHutang = hutangList.reduce(
    (s, h) => s + Math.max(0, Number(h.sisa ?? (Number(h.total || 0) - Number(h.sudahBayar || 0)))),
    0
  );
  const totalPiutang = allPiutang.reduce((s, p) => s + Number(p.sisa || 0), 0);

  res.json({
    success: true,
    data: { hutang: hutangList, piutang: allPiutang, totalHutang, totalPiutang }
  });
});

// POST /api/hutang-piutang (Create Hutang Supplier atau Piutang Awal Manual — tanpa memotong stok ulang)
router.post('/', requireRole('owner', 'admin'), (req, res) => {
  const {
    tipe = 'HUTANG',
    isSaldoAwal = false,
    tanggal,
    pihak,
    nomorRef,
    total,
    sudahBayar = 0,
    jatuhTempo = '',
    bankAcc = '',
    nameAcc = '',
    keterangan = '',
  } = req.body || {};
  const locked = isDateInLockedPeriod(tanggal);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }
  const normTipe = String(tipe || 'HUTANG').toUpperCase() === 'PIUTANG' ? 'PIUTANG' : 'HUTANG';
  const totalNum = Number(total || 0);
  const bayarNum = Number(sudahBayar || 0);
  const sisa = Math.max(0, totalNum - bayarNum);
  const prefix = normTipe === 'PIUTANG' ? 'PTG' : 'HP';
  const item = {
    id: `${prefix}-${Date.now()}`,
    tipe: normTipe,
    isSaldoAwal: Boolean(isSaldoAwal),
    tanggal: tanggal || new Date().toISOString().slice(0, 10),
    pihak: pihak || (normTipe === 'PIUTANG' ? 'Customer' : 'Supplier'),
    nomorRef: nomorRef || `${prefix}-${Date.now().toString().slice(-6)}`,
    total: totalNum,
    sudahBayar: bayarNum,
    sisa,
    jatuhTempo,
    bankAcc,
    nameAcc,
    keterangan,
    status: sisa <= 0 ? 'Done' : 'Belum Lunas',
    createdAt: new Date().toISOString(),
  };
  dbUpsert('hutangPiutang', item.id, item);
  if (normTipe === 'PIUTANG') {
    appendJournal({
      tanggal: item.tanggal,
      keterangan: `Piutang Awal ${item.pihak} (${item.nomorRef})`,
      debitAkun: '1200 Piutang Usaha',
      kreditAkun: '3300 Ekuitas Saldo Awal',
      nominal: sisa > 0 ? sisa : totalNum,
      refId: item.id,
      user: req.user?.email,
    });
    appendAuditLog(req.user?.email, 'CREATE_PIUTANG_AWAL', `Catat piutang awal ${item.pihak} Rp ${totalNum.toLocaleString('id-ID')}`);
  } else {
    appendJournal({
      tanggal: item.tanggal,
      keterangan: `Hutang Supplier ${item.pihak} (${item.nomorRef})`,
      debitAkun: isSaldoAwal ? '3300 Ekuitas Saldo Awal' : '1300 Persediaan',
      kreditAkun: '2100 Utang Usaha',
      nominal: sisa > 0 ? sisa : totalNum,
      refId: item.id,
      user: req.user?.email,
    });
    appendAuditLog(req.user?.email, 'CREATE_HUTANG', `Catat hutang ${item.pihak} Rp ${totalNum.toLocaleString('id-ID')}`);
  }
  res.status(201).json({ success: true, data: item });
});

// POST /api/hutang-piutang/terima-barang (Barang datang duluan sebelum tagihan supplier -> masuk 2150 GRNI)
router.post('/terima-barang', requireRole('owner', 'admin', 'operator'), (req, res) => {
  const { tanggal, poId = '', pihak, sku = '', qtyTerima = 0, hargaPerPcs = 0, totalNilai } = req.body || {};
  const tgl = tanggal || new Date().toISOString().slice(0, 10);
  const locked = isDateInLockedPeriod(tgl);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }
  const qty = Number(qtyTerima || 0);
  const harga = Number(hargaPerPcs || 0);
  const nilai = Number(totalNilai ?? qty * harga);
  if (sku && qty > 0) {
    const products = dbAll('products');
    const prod = products.find((p) => (p.sku || p.kodeBarang) === sku);
    if (prod) {
      prod.stock = Number(prod.stock || 0) + qty;
      if (harga > 0) prod.costPrice = harga;
      dbUpsert('products', String(prod.id || prod.kodeBarang), prod);
    }
  }
  const item = {
    id: `GRNI-${Date.now()}`,
    tipe: 'HUTANG',
    matchingStage: 'MENUNGGU_TAGIHAN',
    poId,
    sku,
    qtyTerima: qty,
    hargaPerPcs: harga,
    tanggal: tgl,
    pihak: pihak || 'Supplier',
    nomorRef: poId || `TERIMA-${Date.now().toString().slice(-5)}`,
    total: nilai,
    sudahBayar: 0,
    sisa: nilai,
    status: 'Menunggu Tagihan (GRNI)',
    createdAt: new Date().toISOString()
  };
  dbUpsert('hutangPiutang', item.id, item);
  appendJournal({
    tanggal: tgl,
    keterangan: `Terima Barang (Belum Ditagih) ${item.pihak} ${qty} pcs`,
    debitAkun: '1300 Persediaan',
    kreditAkun: '2150 Pembelian Belum Ditagih (kliring)',
    nominal: nilai,
    refId: item.id,
    user: req.user?.email
  });
  appendAuditLog(req.user?.email, 'TERIMA_BARANG_GRNI', `Terima ${qty} pcs dari ${item.pihak}, masuk 2150 GRNI Rp ${nilai.toLocaleString('id-ID')}`);
  res.status(201).json({ success: true, data: item });
});

// POST /api/hutang-piutang/:id/match-tagihan (Tagihan supplier menyusul -> 3-Way Match PO/Terima/Invoice)
router.post('/:id/match-tagihan', requireRole('owner', 'admin'), (req, res) => {
  const existing = dbGet('hutangPiutang', req.params.id);
  if (!existing) return res.status(404).json({ success: false, error: 'Catatan penerimaan barang tidak ditemukan' });
  const { nomorInvoiceSupplier, totalTagihan, qtyTagihan, jatuhTempo = '', tanggal } = req.body || {};
  const tgl = tanggal || new Date().toISOString().slice(0, 10);
  const tagihanNum = Number(totalTagihan ?? existing.total);
  const selisihNominal = tagihanNum - Number(existing.total || 0);
  const selisihQty = qtyTagihan !== undefined ? Number(qtyTagihan) - Number(existing.qtyTerima || 0) : 0;
  const isExact = selisihNominal === 0 && selisihQty === 0;

  existing.nomorRef = nomorInvoiceSupplier || existing.nomorRef;
  existing.jatuhTempo = jatuhTempo || existing.jatuhTempo;
  existing.totalTagihanSupplier = tagihanNum;
  existing.selisihNominal = selisihNominal;
  existing.selisihQty = selisihQty;
  existing.matchingStage = isExact ? 'MATCHED_SIAP_BAYAR' : 'SELISIH_MATCHING';
  existing.status = isExact ? 'Matched (Siap Bayar)' : `Selisih Rp ${selisihNominal.toLocaleString('id-ID')}`;
  if (isExact) {
    existing.total = tagihanNum;
    existing.sisa = Math.max(0, tagihanNum - Number(existing.sudahBayar || 0));
  }
  dbUpsert('hutangPiutang', existing.id, existing);

  appendJournal({
    tanggal: tgl,
    keterangan: `Kliring Tagihan Supplier ${existing.pihak} (${existing.nomorRef})`,
    debitAkun: '2150 Pembelian Belum Ditagih (kliring)',
    kreditAkun: '2100 Utang Usaha',
    nominal: Math.min(tagihanNum, Number(existing.total || tagihanNum)),
    refId: existing.id,
    user: req.user?.email
  });
  appendAuditLog(req.user?.email, 'MATCH_TAGIHAN_SUPPLIER', `3-Way Match ${existing.id}: ${existing.status}`);
  res.json({ success: true, matched: isExact, data: existing });
});

// POST /api/hutang-piutang/:id/bayar
router.post('/:id/bayar', requireRole('owner', 'admin'), (req, res) => {
  const existing = dbGet('hutangPiutang', req.params.id);
  if (!existing) return res.status(404).json({ success: false, error: 'Data hutang tidak ditemukan' });
  const nominal = Number(req.body?.nominal || 0);
  const tgl = req.body?.tanggal || new Date().toISOString().slice(0, 10);
  const locked = isDateInLockedPeriod(tgl);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }
  existing.sudahBayar = Number(existing.sudahBayar || 0) + nominal;
  existing.sisa = Math.max(0, Number(existing.total || 0) - existing.sudahBayar);
  existing.tglDibayar = tgl;
  existing.status = existing.sisa <= 0 ? 'Done' : 'Dicicil';
  dbUpsert('hutangPiutang', existing.id, existing);

  appendJournal({
    tanggal: tgl,
    keterangan: `Pembayaran Hutang ${existing.pihak} (${existing.nomorRef})`,
    debitAkun: '2100 Utang Usaha',
    kreditAkun: req.body?.rekening || '1102 Bank BCA',
    nominal,
    refId: existing.id,
    user: req.user?.email,
    bypassLock: req.userRole === 'owner'
  });
  appendAuditLog(req.user?.email, 'BAYAR_HUTANG', `Bayar hutang ${existing.pihak} Rp ${nominal.toLocaleString('id-ID')}`);
  res.json({ success: true, data: existing });
});

// DELETE /api/hutang-piutang/:id (Soft-Delete / Void + Jurnal Pembalik)
router.delete('/:id', requireRole('owner', 'admin'), async (req, res, next) => {
  const existing = dbGet('hutangPiutang', req.params.id);
  if (!existing) return res.status(404).json({ success: false, error: 'Data hutang tidak ditemukan' });
  const tgl = new Date().toISOString().slice(0, 10);
  const locked = isDateInLockedPeriod(existing.tanggal || tgl);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }
  try {
    const rev = await reverseEntriesByRef(existing.id, {
      tanggal: tgl,
      keterangan: `Void Hutang ${existing.pihak} (${existing.nomorRef || existing.id})`,
      user: req.user?.email,
      bypassLock: req.userRole === 'owner',
    });
    if (req.query.hard === '1' && req.userRole === 'owner' && rev.length === 0) {
      dbDelete('hutangPiutang', existing.id);
      appendAuditLog(req.user?.email, 'DELETE_HUTANG', `Hapus data hutang #${req.params.id}`);
      return res.json({ success: true, message: 'Data hutang dihapus' });
    }
    const voided = {
      ...existing,
      isVoid: true,
      status: 'Void',
      sisa: 0,
      voidedAt: new Date().toISOString(),
      voidedBy: req.user?.email || 'admin',
    };
    dbUpsert('hutangPiutang', existing.id, voided);
    appendAuditLog(req.user?.email, 'VOID_HUTANG', `Void hutang #${existing.id} (${existing.pihak}) + ${rev.length} jurnal pembalik`);
    return res.json({ success: true, message: 'Data hutang di-void & jurnal dibalik', reversedCount: rev.length, data: voided });
  } catch (err) {
    return next(err);
  }
});

export default router;
