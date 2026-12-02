import express from 'express';
import { dbAll, dbGet, dbUpsert, dbDelete } from '../db/sqlite.js';
import { readJSON, writeJSON, DATA_PATHS, appendAuditLog } from '../utils/dataHelpers.js';
import { requireRole } from '../middleware/security.js';
import { pgWithAdvisoryLock } from '../db/postgres.js';

const COLLECTION = 'customer_screens';
const VALID_STATUSES = new Set(['SIAP_PAKAI', 'PERLU_REAFDRUK', 'RUSAK_AFKIR']);

function normalizeCodeSegment(text) {
  return String(text || 'CUST')
    .toUpperCase()
    .replace(/[^A-Z0-9]+/g, '')
    .slice(0, 14) || 'CUST';
}

function generateScreenCode(customerName, ukuranCup, existing = []) {
  const custSeg = normalizeCodeSegment(customerName);
  const sizeSeg = normalizeCodeSegment(ukuranCup || 'CUP').slice(0, 8);
  const seq = String(existing.length + 1).padStart(2, '0');
  return `SCR-${custSeg}-${sizeSeg}-${seq}`;
}

export function buatRouterScreens({
  dbAllFn = dbAll,
  dbGetFn = dbGet,
  dbUpsertFn = dbUpsert,
  dbDeleteFn = dbDelete,
  readJsonFn = readJSON,
  writeJsonFn = writeJSON,
  appendAuditFn = appendAuditLog,
  withLockFn = pgWithAdvisoryLock,
  requireRoleFn = requireRole,
} = {}) {
  const router = express.Router();

  // GET /api/screens (list customer screens; optional ?customerId= or ?customerName=)
  router.get('/', (req, res) => {
    const customerId = String(req.query.customerId || '').trim().toLowerCase();
    const customerName = String(req.query.customerName || '').trim().toLowerCase();
    let rows = (dbAllFn(COLLECTION) || []).slice();

    if (customerId || customerName) {
      rows = rows.filter((r) => {
        const rid = String(r.customerId || '').trim().toLowerCase();
        const rname = String(r.customerName || '').trim().toLowerCase();
        if (customerId && rid === customerId) return true;
        if (customerName && rname && (rname === customerName || rname.includes(customerName) || customerName.includes(rname))) {
          return true;
        }
        return false;
      });
    }

    rows.sort((a, b) => String(b.updatedAt || b.createdAt || '').localeCompare(String(a.updatedAt || a.createdAt || '')));
    res.json({ success: true, count: rows.length, data: rows });
  });

  // POST /api/screens (Create customer screen asset; optionally deduct 1 blank screen stock)
  router.post('/', async (req, res, next) => {
    try {
      const body = req.body || {};
      const customerName = String(body.customerName || '').trim();
      const namaLogo = String(body.namaLogo || '').trim();
      if (!customerName || !namaLogo) {
        return res.status(400).json({ success: false, error: 'Nama customer dan nama logo/desain screen wajib diisi.' });
      }

      const existing = dbAllFn(COLLECTION) || [];
      const ukuranCup = String(body.ukuranCup || '').trim();
      const now = new Date().toISOString();
      const rawStatus = String(body.statusKondisi || 'SIAP_PAKAI').trim().toUpperCase();
      const statusKondisi = VALID_STATUSES.has(rawStatus) ? rawStatus : 'SIAP_PAKAI';

      const id = String(body.id || `SCR-${Date.now()}-${Math.floor(Math.random() * 900 + 100)}`);
      const kodeScreen = String(body.kodeScreen || '').trim() || generateScreenCode(customerName, ukuranCup, existing);
      const item = {
        id,
        kodeScreen,
        customerId: String(body.customerId || '').trim(),
        customerName,
        namaLogo,
        ukuranCup,
        lokasiRak: String(body.lokasiRak || '').trim(),
        statusKondisi,
        jumlahPakai: Math.max(0, Math.round(Number(body.jumlahPakai || 0))),
        terakhirDipakai: body.terakhirDipakai ? String(body.terakhirDipakai).slice(0, 10) : '',
        blankScreenProductId: String(body.blankScreenProductId || '').trim(),
        catatan: String(body.catatan || '').trim(),
        createdAt: now,
        updatedAt: now,
        createdBy: req.user?.email || 'Admin',
      };

      let blankDeducted = null;
      if (item.blankScreenProductId) {
        blankDeducted = await withLockFn('stock_inventory', async () => {
          const products = readJsonFn(DATA_PATHS.products) || [];
          const pIdx = products.findIndex((p) => String(p.id) === item.blankScreenProductId || String(p.sku) === item.blankScreenProductId);
          if (pIdx === -1) return null;
          const prevStock = Number(products[pIdx].stock || 0);
          const nextStock = Math.max(0, prevStock - 1);
          products[pIdx].stock = nextStock;
          products[pIdx].updatedAt = now;
          writeJsonFn(DATA_PATHS.products, products);

          const movementId = `MOV-${Date.now()}-${Math.floor(Math.random() * 900 + 100)}`;
          const movement = {
            id: movementId,
            productId: products[pIdx].id,
            sku: products[pIdx].sku || products[pIdx].id,
            productName: products[pIdx].name || products[pIdx].nama || 'Blank Screen',
            type: 'out',
            quantity: 1,
            prevStock,
            newStock: nextStock,
            reason: `Afdruk Screen Customer ${kodeScreen} (${customerName} - ${namaLogo})`,
            tanggal: now.slice(0, 10),
            createdAt: now,
            user: req.user?.email || 'Admin',
          };
          dbUpsertFn('stock_movements', movementId, movement);
          return {
            productId: products[pIdx].id,
            name: products[pIdx].name || products[pIdx].nama,
            prevStock,
            newStock: nextStock,
          };
        });
      }

      dbUpsertFn(COLLECTION, id, item);
      appendAuditFn(
        req.user?.email || 'Admin',
        'CREATE_CUSTOMER_SCREEN',
        `Tambah Screen ${kodeScreen} untuk ${customerName} (${namaLogo})${blankDeducted ? ` · potong 1 pcs ${blankDeducted.name}` : ''}`
      );
      return res.status(201).json({ success: true, data: item, blankDeducted });
    } catch (err) {
      return next(err);
    }
  });

  // PUT /api/screens/:id (Update rack location, condition status, usage count, notes)
  router.put('/:id', (req, res) => {
    const existing = dbGetFn(COLLECTION, req.params.id);
    if (!existing) {
      return res.status(404).json({ success: false, error: 'Data screen sablon tidak ditemukan.' });
    }
    const body = req.body || {};
    const nextStatusRaw = body.statusKondisi !== undefined
      ? String(body.statusKondisi).trim().toUpperCase()
      : existing.statusKondisi;
    const statusKondisi = VALID_STATUSES.has(nextStatusRaw) ? nextStatusRaw : (existing.statusKondisi || 'SIAP_PAKAI');

    const updated = {
      ...existing,
      lokasiRak: body.lokasiRak !== undefined ? String(body.lokasiRak).trim() : existing.lokasiRak,
      statusKondisi,
      jumlahPakai: body.jumlahPakai !== undefined
        ? Math.max(0, Math.round(Number(body.jumlahPakai) || 0))
        : Number(existing.jumlahPakai || 0),
      terakhirDipakai: body.terakhirDipakai !== undefined
        ? String(body.terakhirDipakai).slice(0, 10)
        : existing.terakhirDipakai,
      namaLogo: body.namaLogo !== undefined ? String(body.namaLogo).trim() : existing.namaLogo,
      ukuranCup: body.ukuranCup !== undefined ? String(body.ukuranCup).trim() : existing.ukuranCup,
      catatan: body.catatan !== undefined ? String(body.catatan).trim() : existing.catatan,
      updatedAt: new Date().toISOString(),
      updatedBy: req.user?.email || 'Admin',
    };

    dbUpsertFn(COLLECTION, updated.id, updated);
    appendAuditFn(
      req.user?.email || 'Admin',
      'UPDATE_CUSTOMER_SCREEN',
      `Perbarui Screen ${updated.kodeScreen} (Rak: ${updated.lokasiRak || '-'}, Kondisi: ${updated.statusKondisi}, Pakai: ${updated.jumlahPakai}x)`
    );
    return res.json({ success: true, data: updated });
  });

  // DELETE /api/screens/:id (Owner / Admin only)
  router.delete('/:id', requireRoleFn('owner', 'admin'), (req, res) => {
    const existing = dbGetFn(COLLECTION, req.params.id);
    if (!existing) {
      return res.status(404).json({ success: false, error: 'Data screen sablon tidak ditemukan.' });
    }
    dbDeleteFn(COLLECTION, req.params.id);
    appendAuditFn(req.user?.email || 'Admin', 'DELETE_CUSTOMER_SCREEN', `Hapus Screen ${existing.kodeScreen} (${existing.customerName})`);
    return res.json({ success: true, message: 'Screen sablon customer dihapus.' });
  });

  return router;
}

export default buatRouterScreens();
