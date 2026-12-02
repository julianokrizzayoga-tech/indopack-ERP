import express from 'express';
import { dbAll } from '../db/sqlite.js';
import { appendAuditLog } from '../utils/dataHelpers.js';
import { requireRole, isDateInLockedPeriod } from '../middleware/security.js';
import {
  listCoaAccounts,
  listJournalEntries,
  postJournalEntry,
  reverseJournalEntry,
} from '../utils/doubleEntry.js';

const router = express.Router();

// GET /api/jurnal/coa (Daftar Master Chart of Accounts 28 Akun)
router.get('/coa', requireRole('owner', 'admin'), (req, res) => {
  const accounts = listCoaAccounts();
  res.json({ success: true, count: accounts.length, data: accounts });
});

// GET /api/jurnal/entries (Daftar Entri Jurnal Multi-Baris Terpusat)
router.get('/entries', requireRole('owner', 'admin'), (req, res) => {
  const { from, to, accountCode, refType, status } = req.query;
  const entries = listJournalEntries({ from, to, accountCode, refType, status });
  res.json({ success: true, count: entries.length, data: entries });
});

// POST /api/jurnal/entries (Posting Jurnal Multi-Baris dengan validasi SUM(Debit) == SUM(Kredit) & CoA)
router.post('/entries', requireRole('owner', 'admin'), async (req, res, next) => {
  const { tanggal, keterangan, refType, refId, lines } = req.body || {};
  try {
    const result = await postJournalEntry({
      tanggal,
      keterangan,
      refType: refType || 'MANUAL',
      refId: refId || '',
      lines,
      user: req.user?.email || 'admin',
      bypassLock: false,
    });
    appendAuditLog(
      req.user?.email,
      'CREATE_JURNAL_ENTRY',
      `Posting ${result.entry.entryNumber}: ${result.entry.keterangan} (Rp ${Number(result.entry.totalDebit).toLocaleString('id-ID')})`
    );
    return res.status(201).json({
      success: true,
      data: { ...result.entry, lines: result.lines },
    });
  } catch (err) {
    if ([400, 404, 409].includes(err.status)) {
      return res.status(err.status).json({ success: false, code: err.code, error: err.message });
    }
    return next(err);
  }
});

// POST /api/jurnal/entries/:id/reverse (Jurnal Pembalik / Reversing Entry ala Odoo)
router.post('/entries/:id/reverse', requireRole('owner', 'admin'), async (req, res, next) => {
  try {
    const rev = await reverseJournalEntry(req.params.id, {
      tanggal: req.body?.tanggal,
      keterangan: req.body?.keterangan,
      user: req.user?.email || 'admin',
      bypassLock: req.userRole === 'owner' && Boolean(req.body?.bypassLock),
    });
    appendAuditLog(
      req.user?.email,
      'REVERSE_JURNAL_ENTRY',
      `Balik jurnal ${rev.original.entryNumber || rev.original.id} -> ${rev.reversal.entryNumber}`
    );
    return res.status(201).json({ success: true, data: rev });
  } catch (err) {
    if ([400, 404, 409].includes(err.status)) {
      return res.status(err.status).json({ success: false, code: err.code, error: err.message });
    }
    return next(err);
  }
});

// GET /api/jurnal (Backward compatible summary view)
router.get('/', requireRole('owner', 'admin'), (req, res) => {
  const entries = dbAll('jurnal');
  const ledgerEntries = listJournalEntries({});
  const totalNominal = entries.reduce((s, e) => s + Number(e.nominal || 0), 0);
  res.json({ success: true, data: entries, entries: ledgerEntries, totalNominal });
});

// POST /api/jurnal (Backward compatible 2-leg entry routed through centralized postJournalEntry)
router.post('/', requireRole('owner', 'admin'), async (req, res, next) => {
  const { tanggal, keterangan, debitAkun, kreditAkun, nominal, refId } = req.body || {};
  const locked = isDateInLockedPeriod(tanggal);
  if (locked && req.userRole !== 'owner') {
    return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
  }
  const amount = Number(nominal);
  if (!debitAkun || !kreditAkun || !(amount > 0)) {
    return res.status(400).json({ success: false, error: 'Akun debit, kredit, dan nominal > 0 wajib diisi.' });
  }
  try {
    const result = await postJournalEntry({
      tanggal,
      keterangan: keterangan || '-',
      refType: 'MANUAL',
      refId: refId || '',
      user: req.user?.email || 'admin',
      bypassLock: req.userRole === 'owner',
      lines: [
        { accountCode: debitAkun, debit: amount, kredit: 0, pesanan: refId || '', memo: String(debitAkun) },
        { accountCode: kreditAkun, debit: 0, kredit: amount, pesanan: refId || '', memo: String(kreditAkun) },
      ],
    });
    appendAuditLog(req.user?.email, 'CREATE_JURNAL', `Jurnal ${debitAkun} -> ${kreditAkun} Rp ${amount.toLocaleString('id-ID')}`);
    return res.status(201).json({ success: true, data: result.legacySummary, ledgerEntry: result.entry });
  } catch (err) {
    if ([400, 409].includes(err.status)) {
      return res.status(err.status).json({ success: false, code: err.code, error: err.message });
    }
    return next(err);
  }
});

export default router;
