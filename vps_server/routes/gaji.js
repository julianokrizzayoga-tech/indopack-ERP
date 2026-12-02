import express from 'express';
import { dbAll, dbGet, dbUpsert, dbDelete } from '../db/sqlite.js';
import { appendAuditLog, appendJournal } from '../utils/dataHelpers.js';
import { reverseEntriesByRef } from '../utils/doubleEntry.js';
import { requireRole, isDateInLockedPeriod } from '../middleware/security.js';

const router = express.Router();

function resolveBebanGajiAkun(jabatan = '') {
  const j = String(jabatan || '').toLowerCase();
  if (j.includes('sablon') || j.includes('operator')) return '5200 Jasa Sablon';
  if (j.includes('admin') || j.includes('finance') || j.includes('kantor')) return '6700 Beban Umum & Administrasi';
  return '6500 Beban Produksi';
}

// GET /api/gaji (Owner & Admin only)
router.get('/', requireRole('owner', 'admin'), (req, res) => {
  const includeVoid = req.query.includeVoid === '1';
  const raw = dbAll('gaji');
  const list = includeVoid ? raw : raw.filter((g) => !g?.isVoid && String(g?.status || '').toLowerCase() !== 'void');
  res.json({ success: true, data: list });
});

// GET /api/gaji/rekap-wo?periode=YYYY-MM (Tarik otomatis output produksi WO selesai ke draf upah borongan)
router.get('/rekap-wo', requireRole('owner', 'admin'), (req, res) => {
  const periode = String(req.query.periode || new Date().toISOString().slice(0, 7)).slice(0, 7);
  const tarifDefault = Math.max(0, Number(req.query.tarifSablon || 35));
  const workOrders = dbAll('workOrders') || [];
  const byOp = new Map();

  for (const wo of workOrders) {
    if (!wo || wo.isVoid) continue;
    const tgl = String(wo.tanggalSelesai || wo.tanggal || wo.createdAt || '').slice(0, 7);
    if (periode && tgl && tgl !== periode) continue;
    const op = String(wo.operator || wo.karyawan || 'Operator Shift').trim();
    const cur = byOp.get(op) || {
      nama: op,
      jabatan: 'Operator Sablon',
      periode,
      batchCount: 0,
      qtyRencana: 0,
      qtyJadi: 0,
      qtyReject: 0,
      tarifSablon: tarifDefault,
    };
    cur.batchCount += 1;
    cur.qtyRencana += Number(wo.qtyRencana ?? wo.qty ?? 0);
    cur.qtyJadi += Number(wo.qtyJadi ?? wo.qtySelesai ?? 0);
    cur.qtyReject += Number(wo.qtyReject ?? wo.scrapQty ?? 0);
    byOp.set(op, cur);
  }

  const rows = [...byOp.values()].map((r) => {
    const totalOut = r.qtyJadi + r.qtyReject;
    const rejectPct = totalOut > 0 ? Math.round((r.qtyReject / totalOut) * 1000) / 10 : 0;
    const estimasiUpahBorongan = Math.round(r.qtyJadi * r.tarifSablon);
    return { ...r, rejectPct, estimasiUpahBorongan };
  });

  res.json({ success: true, periode, data: rows });
});

function hitungPph21Ter(bruto) {
  if (bruto <= 4500000) return 0;
  if (bruto <= 5650000) return Math.round(bruto * 0.005);
  if (bruto <= 6300000) return Math.round(bruto * 0.01);
  if (bruto <= 7500000) return Math.round(bruto * 0.015);
  return Math.round(bruto * 0.02);
}

// POST /api/gaji
router.post('/', requireRole('owner', 'admin'), (req, res) => {
  const {
    nama,
    jabatan = 'Operator Sablon',
    periode,
    gajiPokok = 0,
    qtySablon = 0,
    tarifSablon = 35,
    bonusSablon,
    hariKerja = 0,
    uangMakanHarian = 12000,
    uangMakan,
    kasbon = 0,
    pph21,
    status = 'Belum Dibayar',
    tanggal
  } = req.body || {};
  const tgl = tanggal || new Date().toISOString().slice(0, 10);
  const locked = isDateInLockedPeriod(tgl);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }
  const computedBonus = bonusSablon !== undefined ? Number(bonusSablon) : Number(qtySablon) * Number(tarifSablon);
  const computedMakan = uangMakan !== undefined ? Number(uangMakan) : Number(hariKerja) * Number(uangMakanHarian);
  const bruto = Math.max(0, Number(gajiPokok) + computedBonus + computedMakan);
  const computedPph21 = pph21 !== undefined ? Number(pph21) : hitungPph21Ter(bruto);
  const totalBersih = Math.max(0, bruto - Number(kasbon) - computedPph21);
  const item = {
    id: `GAJI-${Date.now()}`,
    nama: nama || 'Karyawan',
    jabatan,
    periode: periode || tgl.slice(0, 7),
    tanggal: tgl,
    gajiPokok: Number(gajiPokok),
    qtySablon: Number(qtySablon),
    tarifSablon: Number(tarifSablon),
    bonusSablon: computedBonus,
    hariKerja: Number(hariKerja),
    uangMakanHarian: Number(uangMakanHarian),
    uangMakan: computedMakan,
    bpjs: 0,
    pph21: computedPph21,
    bruto,
    kasbon: Number(kasbon),
    totalBersih,
    status,
    createdAt: new Date().toISOString()
  };
  dbUpsert('gaji', item.id, item);
  if (status === 'Dibayar') {
    appendJournal({
      tanggal: tgl,
      keterangan: `Pembayaran Gaji/Sablon ${item.nama} (${item.periode})`,
      debitAkun: resolveBebanGajiAkun(item.jabatan),
      kreditAkun: req.body?.rekening || '1102 Bank BCA',
      nominal: totalBersih,
      refId: item.id,
      user: req.user?.email,
      bypassLock: req.userRole === 'owner'
    });
  }
  appendAuditLog(req.user?.email, 'CREATE_GAJI', `Catat gaji ${item.nama} Rp ${totalBersih.toLocaleString('id-ID')}`);
  res.status(201).json({ success: true, data: item });
});

// PATCH /api/gaji/:id/bayar
router.patch('/:id/bayar', requireRole('owner', 'admin'), (req, res) => {
  const item = dbGet('gaji', req.params.id);
  if (!item || item.isVoid) return res.status(404).json({ success: false, error: 'Data gaji tidak ditemukan' });
  const tgl = req.body?.tanggal || new Date().toISOString().slice(0, 10);
  item.status = 'Dibayar';
  item.tanggalBayar = tgl;
  dbUpsert('gaji', item.id, item);
  appendJournal({
    tanggal: tgl,
    keterangan: `Pelunasan Gaji ${item.nama} (${item.periode})`,
    debitAkun: resolveBebanGajiAkun(item.jabatan),
    kreditAkun: req.body?.rekening || '1102 Bank BCA',
    nominal: item.totalBersih,
    refId: item.id,
    user: req.user?.email,
    bypassLock: req.userRole === 'owner'
  });
  appendAuditLog(req.user?.email, 'BAYAR_GAJI', `Bayar gaji ${item.nama} Rp ${Number(item.totalBersih).toLocaleString('id-ID')}`);
  res.json({ success: true, data: item });
});

// DELETE /api/gaji/:id (Owner only — Soft-Delete / Void + Jurnal Pembalik)
router.delete('/:id', requireRole('owner'), async (req, res, next) => {
  const existing = dbGet('gaji', req.params.id);
  if (!existing) return res.status(404).json({ success: false, error: 'Data gaji tidak ditemukan' });
  try {
    const rev = await reverseEntriesByRef(existing.id, {
      tanggal: new Date().toISOString().slice(0, 10),
      keterangan: `Void Gaji ${existing.nama} (${existing.periode})`,
      user: req.user?.email,
      bypassLock: true,
    });
    if (req.query.hard === '1' && rev.length === 0 && String(existing.status || '').toLowerCase() !== 'dibayar') {
      dbDelete('gaji', existing.id);
      appendAuditLog(req.user?.email, 'DELETE_GAJI', `Hapus draft gaji #${req.params.id}`);
      return res.json({ success: true, message: 'Draft data gaji dihapus' });
    }
    const voided = {
      ...existing,
      isVoid: true,
      status: 'Void',
      voidedAt: new Date().toISOString(),
      voidedBy: req.user?.email || 'owner',
    };
    dbUpsert('gaji', existing.id, voided);
    appendAuditLog(req.user?.email, 'VOID_GAJI', `Void data gaji #${existing.id} (${existing.nama}) + ${rev.length} jurnal pembalik`);
    return res.json({ success: true, message: 'Data gaji di-void & jurnal dibalik', reversedCount: rev.length, data: voided });
  } catch (err) {
    return next(err);
  }
});

export default router;
