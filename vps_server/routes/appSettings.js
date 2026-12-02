import express from 'express';
import { dbAll, dbGet, dbUpsert } from '../db/sqlite.js';
import { appendAuditLog } from '../utils/dataHelpers.js';
import { requireRole } from '../middleware/security.js';

const router = express.Router();
const ALLOWED_KEYS = new Set([
  'bank_accounts',
  'suppliers',
  'wa_templates',
  'opening_balance',
  'production_rules',
  'mitra_rekening',
  'opname_bersama',
  'import_hashes',
]);
const OPERATOR_READABLE_KEYS = new Set(['production_rules', 'opname_bersama']);

// GET /api/app-settings/:key
router.get('/:key', (req, res) => {
  const key = String(req.params.key || '');
  if (!ALLOWED_KEYS.has(key)) return res.status(400).json({ success: false, error: 'Key tidak valid' });
  const role = String(req.userRole || 'operator').toLowerCase();
  if (!OPERATOR_READABLE_KEYS.has(key) && !['owner', 'admin'].includes(role)) {
    return res.status(403).json({
      success: false,
      error: `Akses ditolak. Pengaturan '${key}' tidak tersedia untuk peran '${role}'.`
    });
  }
  const row = dbGet('kv', `app_settings_${key}`);
  res.json({ success: true, data: row?.value ?? null });
});

// PUT /api/app-settings/:key
router.put('/:key', requireRole('owner', 'admin', 'operator'), (req, res) => {
  const key = String(req.params.key || '');
  if (!ALLOWED_KEYS.has(key)) return res.status(400).json({ success: false, error: 'Key tidak valid' });
  const role = String(req.userRole || 'operator').toLowerCase();
  if (key !== 'opname_bersama' && !['owner', 'admin'].includes(role)) {
    return res.status(403).json({
      success: false,
      error: `Akses ditolak. Pengaturan '${key}' hanya dapat diubah oleh Owner atau Admin.`,
    });
  }
  if (key === 'opening_balance' && role !== 'owner') {
    return res.status(403).json({ success: false, error: 'Wizard Impor Pembukaan hanya boleh dijalankan oleh Owner.' });
  }
  const value = req.body?.value;
  dbUpsert('kv', `app_settings_${key}`, { id: `app_settings_${key}`, value, updatedAt: new Date().toISOString() });
  appendAuditLog(req.user?.email, 'UPDATE_APP_SETTINGS', `Simpan pengaturan ${key} ke PostgreSQL`);
  res.json({ success: true, data: value });
});


// POST /api/app-settings/restore-snapshot (Owner Only — dryRun preview or verified restore)
router.post('/restore-snapshot', requireRole('owner'), (req, res) => {
  const payload = req.body || {};
  const data = payload.data;
  if (!data || typeof data !== 'object' || Array.isArray(data)) {
    return res.status(400).json({ success: false, error: 'Payload snapshot harus menyertakan objek "data".' });
  }
  const collections = ['products', 'customers', 'invoices', 'transactions', 'workOrders', 'suratJalan'];
  const summary = {};
  for (const col of collections) {
    const arr = Array.isArray(data[col]) ? data[col] : [];
    summary[col] = arr.length;
  }
  summary.bankAccounts = Array.isArray(data.bankAccounts) ? data.bankAccounts.length : 0;

  if (payload.dryRun === true) {
    return res.json({ success: true, dryRun: true, counts: summary });
  }

  const restored = {};
  for (const col of collections) {
    const arr = Array.isArray(data[col]) ? data[col] : [];
    let count = 0;
    for (const item of arr) {
      if (!item || typeof item !== 'object') continue;
      const id = String(item.id || item.kodeBarang || item.sku || item.nomorInvoice || `${col}-${count}`).trim();
      if (!id) continue;
      dbUpsert(col, id, item);
      count++;
    }
    restored[col] = count;
  }
  if (Array.isArray(data.bankAccounts)) {
    dbUpsert('kv', 'app_settings_bank_accounts', {
      id: 'app_settings_bank_accounts',
      value: data.bankAccounts,
      updatedAt: new Date().toISOString(),
    });
    restored.bankAccounts = data.bankAccounts.length;
  }
  appendAuditLog(
    req.user?.email || 'owner',
    'RESTORE_SNAPSHOT',
    `Pulihkan snapshot JSON (${Object.entries(restored).map(([k, v]) => `${k}=${v}`).join(', ')})`
  );
  return res.json({ success: true, dryRun: false, restored, currentDbProducts: (dbAll('products') || []).length });
});

export default router;
