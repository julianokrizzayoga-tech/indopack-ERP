import express from 'express';
import { dbAll, dbGet, dbUpsert } from '../db/sqlite.js';
import { isPostgresActive, pgSimpanKunciPeriode } from '../db/postgres.js';
import { appendAuditLog } from '../utils/dataHelpers.js';
import { requireRole } from '../middleware/security.js';
import { closeAccountingPeriod } from '../utils/doubleEntry.js';

const router = express.Router();

// GET /api/kunci-periode
router.get('/', (req, res) => {
  res.json({ success: true, data: dbAll('kunciPeriode') });
});

async function handleSaveKunciPeriode(req, res, next) {
  const { id: bodyId, label, dari, sampai, locked } = req.body || {};
  const key = req.params.id || bodyId || (dari && sampai ? `LOCK-${dari}-${sampai}` : '');
  const existing = (key ? dbGet('kunciPeriode', key) : null) || {};
  const nextDari = String(dari || existing.dari || '').slice(0, 10);
  const nextSampai = String(sampai || existing.sampai || '').slice(0, 10);
  if (!nextDari || !nextSampai) {
    return res.status(400).json({ success: false, error: 'Tanggal dari & sampai wajib diisi.' });
  }
  const finalKey = key || `LOCK-${nextDari}-${nextSampai}`;
  const nextLocked = locked !== undefined ? Boolean(locked) : existing.locked !== undefined ? Boolean(existing.locked) : true;
  const record = {
    ...existing,
    id: finalKey,
    label: label || existing.label || `Periode ${nextDari} s/d ${nextSampai}`,
    dari: nextDari,
    sampai: nextSampai,
    locked: nextLocked,
    updatedBy: req.user?.email || 'owner',
    updatedAt: new Date().toISOString()
  };
  try {
    if (isPostgresActive() || (process.env.NODE_ENV !== 'production' && process.env.INDOPACK_ATOMIC_PAYMENT_STAGING === '1')) {
      await pgSimpanKunciPeriode(record);
    }
    dbUpsert('kunciPeriode', finalKey, record);
  } catch (error) {
    return next(error);
  }
  appendAuditLog(req.user?.email, record.locked ? 'LOCK_PERIODE' : 'UNLOCK_PERIODE', `${record.label} (${record.locked ? 'DIKUNCI' : 'DIBUKA'})`);
  res.json({ success: true, data: record });
}

// POST /api/kunci-periode & PUT /api/kunci-periode/:id (Owner ONLY)
router.post('/', requireRole('owner'), handleSaveKunciPeriode);
router.put('/:id', requireRole('owner'), handleSaveKunciPeriode);

// POST /api/kunci-periode/close (Tutup Buku Otomatis: buat Closing Entry ke 3400 Laba Ditahan + Kunci Periode)
router.post('/close', requireRole('owner'), async (req, res, next) => {
  const { dari, sampai, label } = req.body || {};
  try {
    const result = await closeAccountingPeriod({
      dari,
      sampai,
      label,
      user: req.user?.email || 'owner',
    });
    appendAuditLog(
      req.user?.email,
      'CLOSE_PERIODE_TUTUP_BUKU',
      `Tutup buku ${result.lock.label} -> Laba/Rugi Rp ${Number(result.closedNetIncome || 0).toLocaleString('id-ID')}`
    );
    return res.json({
      success: true,
      data: result.lock,
      closingEntry: result.closingEntry,
      closedNetIncome: result.closedNetIncome,
    });
  } catch (err) {
    if ([400, 409].includes(err.status)) {
      return res.status(err.status).json({ success: false, code: err.code, error: err.message });
    }
    return next(err);
  }
});

export default router;
