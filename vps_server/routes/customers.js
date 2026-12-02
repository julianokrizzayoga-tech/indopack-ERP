import express from 'express';
import { randomUUID } from 'node:crypto';
import { dbUpsert } from '../db/sqlite.js';
import { readJSON, writeJSON, DATA_PATHS, addAuditLog } from '../utils/dataHelpers.js';

const router = express.Router();

// GET /api/customers (list with optional search / autocomplete)
router.get('/', (req, res) => {
  const { search } = req.query;
  let customers = readJSON(DATA_PATHS.customers);

  if (search) {
    const q = search.toLowerCase();
    customers = customers.filter(c => 
      c.name?.toLowerCase().includes(q) ||
      c.businessName?.toLowerCase().includes(q) ||
      c.phone?.includes(q) ||
      c.email?.toLowerCase().includes(q) ||
      c.address?.toLowerCase().includes(q)
    );
  }

  res.json({ success: true, data: customers });
});

// GET /api/customers/:id
router.get('/:id', (req, res) => {
  const customers = readJSON(DATA_PATHS.customers);
  const customer = customers.find(c => c.id === req.params.id);
  if (!customer) return res.status(404).json({ success: false, message: 'Customer tidak ditemukan' });
  res.json({ success: true, data: customer });
});

// POST /api/customers (Create or Upsert Customer)
router.post('/', (req, res) => {
  const customers = readJSON(DATA_PATHS.customers);
  const {
    name, businessName, address, location, kodePos, phone, email,
    bolehTanpaDp, batasKredit, terminDefault, npwp, statusPkp,
  } = req.body;

  if (bolehTanpaDp !== undefined && typeof bolehTanpaDp !== 'boolean') {
    return res.status(400).json({ success: false, message: 'Izin tanpa DP harus berupa boolean.' });
  }

  if (!name || !name.trim()) {
    return res.status(400).json({ success: false, message: 'Nama customer wajib diisi' });
  }

  // Check if existing customer with same name/phone exists
  const existingIdx = customers.findIndex(c => 
    c.name.toLowerCase().trim() === name.toLowerCase().trim() &&
    (!phone || !c.phone || c.phone === phone)
  );

  let resultCustomer;
  if (existingIdx !== -1) {
    const prev = customers[existingIdx];
    resultCustomer = {
      ...prev,
      businessName: businessName !== undefined ? businessName : prev.businessName,
      address: address !== undefined ? address : prev.address,
      location: location !== undefined ? location : prev.location,
      kodePos: kodePos !== undefined ? String(kodePos).trim() : (prev.kodePos || ''),
      phone: phone !== undefined ? phone : prev.phone,
      email: email !== undefined ? email : prev.email,
      batasKredit: batasKredit !== undefined ? Math.max(0, Number(batasKredit) || 0) : Number(prev.batasKredit || 0),
      terminDefault: terminDefault !== undefined ? String(terminDefault).trim() : (prev.terminDefault || 'dp'),
      npwp: npwp !== undefined ? String(npwp).trim() : (prev.npwp || ''),
      statusPkp: statusPkp !== undefined ? String(statusPkp).trim() : (prev.statusPkp || 'Non-PKP'),
      ...(bolehTanpaDp === undefined ? {} : { bolehTanpaDp }),
      updatedAt: new Date().toISOString()
    };
  } else {
    resultCustomer = {
      id: req.body.id ? String(req.body.id).trim() : `CUST-${randomUUID().slice(0, 8)}`,
      name: name.trim(),
      businessName: (businessName || '').trim(),
      address: (address || '').trim(),
      location: (location || '').trim(),
      kodePos: String(kodePos || '').trim(),
      phone: (phone || '').trim(),
      email: (email || '').trim(),
      batasKredit: Math.max(0, Number(batasKredit) || 0),
      terminDefault: String(terminDefault || 'dp').trim(),
      npwp: String(npwp || '').trim(),
      statusPkp: String(statusPkp || 'Non-PKP').trim(),
      ...(bolehTanpaDp === undefined ? {} : { bolehTanpaDp }),
      createdAt: new Date().toISOString()
    };
  }
  dbUpsert('customers', resultCustomer.id, resultCustomer);

  if (typeof bolehTanpaDp === 'boolean') {
    addAuditLog('IZIN_TANPA_DP', `${resultCustomer.id}: ${bolehTanpaDp}`, req.user?.email);
  } else {
    const aksi = existingIdx === -1 ? 'CREATE_CUSTOMER' : 'UPDATE_CUSTOMER';
    addAuditLog(aksi, `Simpan data customer: ${resultCustomer.name}`, req.user?.email);
  }
  res.status(201).json({ success: true, data: resultCustomer });
});

// POST /api/customers/bulk-upsert (Impor massal customer dalam 1 request)
router.post('/bulk-upsert', (req, res) => {
  const { items } = req.body || {};
  if (!Array.isArray(items) || items.length === 0) {
    return res.status(400).json({ success: false, error: 'Payload "items" array wajib diisi.' });
  }
  const customers = readJSON(DATA_PATHS.customers);
  const byName = new Map(
    customers
      .filter((c) => c?.name)
      .map((c) => [String(c.name).trim().toLowerCase(), c])
  );
  const saved = [];
  const nowIso = new Date().toISOString();
  for (const raw of items) {
    const cleanName = String(raw?.name || raw?.namaCustomer || '').trim();
    if (!cleanName) continue;
    const key = cleanName.toLowerCase();
    const existing = byName.get(key) || null;
    const cust = {
      ...(existing || {}),
      id: String(raw?.id || existing?.id || `CUST-${randomUUID().slice(0, 8)}`),
      name: cleanName,
      namaCustomer: cleanName,
      businessName: String(raw?.businessName ?? existing?.businessName ?? '').trim(),
      address: String(raw?.address ?? existing?.address ?? '').trim(),
      location: String(raw?.location ?? existing?.location ?? '').trim(),
      phone: String(raw?.phone ?? existing?.phone ?? '').trim(),
      email: String(raw?.email ?? existing?.email ?? '').trim(),
      terminDefault: raw?.terminDefault ?? existing?.terminDefault ?? 'dp',
      batasKredit: Number(raw?.batasKredit ?? existing?.batasKredit ?? 0),
      bolehTanpaDp: typeof raw?.bolehTanpaDp === 'boolean' ? raw.bolehTanpaDp : Boolean(existing?.bolehTanpaDp),
      createdAt: existing?.createdAt || nowIso,
      updatedAt: nowIso,
    };
    byName.set(key, cust);
    dbUpsert('customers', cust.id, cust);
    saved.push(cust);
  }
  addAuditLog('BULK_UPSERT_CUSTOMERS', `Impor massal ${saved.length} data customer`, req.user?.email);
  res.status(201).json({ success: true, count: saved.length, data: saved });
});

// PUT /api/customers/:id
router.put('/:id', (req, res) => {
  const customers = readJSON(DATA_PATHS.customers);
  const idx = customers.findIndex(c => c.id === req.params.id);
  if (idx === -1) return res.status(404).json({ success: false, message: 'Customer tidak ditemukan' });
  const { bolehTanpaDp } = req.body;
  if (bolehTanpaDp !== undefined && typeof bolehTanpaDp !== 'boolean') {
    return res.status(400).json({ success: false, message: 'Izin tanpa DP harus berupa boolean.' });
  }
  const izinBerubah = bolehTanpaDp !== undefined && bolehTanpaDp !== (customers[idx].bolehTanpaDp ?? false);

  customers[idx] = {
    ...customers[idx],
    ...req.body,
    updatedAt: new Date().toISOString()
  };

  writeJSON(DATA_PATHS.customers, customers);
  if (izinBerubah) {
    addAuditLog('IZIN_TANPA_DP', `${req.params.id}: ${bolehTanpaDp}`, req.user?.email);
  } else {
    addAuditLog('UPDATE_CUSTOMER', `Memperbarui profil customer #${customers[idx].id}`, req.user?.email);
  }
  res.json({ success: true, data: customers[idx] });
});

export default router;
