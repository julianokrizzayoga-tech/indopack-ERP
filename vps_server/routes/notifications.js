import express from 'express';
import path from 'path';
import { fileURLToPath } from 'url';
import { readJSON, writeJSON } from '../utils/dataHelpers.js';
import { dbAll, dbUpsert } from '../db/sqlite.js';

const router = express.Router();
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const notifPath = path.join(__dirname, '../data/notifications.json');

const readNotifs = () => readJSON(notifPath);
const writeNotifs = (data) => writeJSON(notifPath, data);

// GET /api/notifications (stored PostgreSQL notifications + live stock/invoice alerts)
router.get('/', (req, res) => {
  const stored = Array.isArray(readNotifs()) ? readNotifs() : [];
  const existingIds = new Set(stored.map((n) => String(n.id || '')));
  const liveAlerts = [];

  const criticalProducts = dbAll('products')
    .filter((p) => Number(p.stock ?? p.stockQty ?? 0) <= Number(p.minStock ?? 1000))
    .slice(0, 5);
  for (const p of criticalProducts) {
    const sku = String(p.sku || p.kodeBarang || p.id || 'SKU');
    const id = `ALERT-STK-${sku}`;
    if (!existingIds.has(id)) {
      liveAlerts.push({
        id,
        title: `Stok Kritis: ${p.name || p.namaBarang || sku}`,
        message: `Sisa stok ${Number(p.stock ?? p.stockQty ?? 0).toLocaleString('id-ID')} pcs (batas min ${Number(p.minStock ?? 1000).toLocaleString('id-ID')})`,
        type: 'stock',
        read: false,
        link: '/stock',
        createdAt: p.updatedAt || new Date().toISOString()
      });
    }
  }

  const unpaidInvoices = dbAll('invoices')
    .filter((inv) => Number(inv.sisaTagihan || 0) > 0 && String(inv.status || '').toLowerCase() !== 'lunas')
    .slice(0, 5);
  for (const inv of unpaidInvoices) {
    const invId = String(inv.id || inv.nomorInvoice || '');
    const id = `ALERT-INV-${invId}`;
    if (invId && !existingIds.has(id)) {
      liveAlerts.push({
        id,
        title: `Tagihan Belum Lunas: ${inv.nomorInvoice || invId}`,
        message: `${inv.customerName || inv.customer?.name || 'Pelanggan'} — Sisa Rp ${Number(inv.sisaTagihan || 0).toLocaleString('id-ID')}`,
        type: 'invoice',
        read: false,
        link: '/orders',
        createdAt: inv.tanggal || inv.createdAt || new Date().toISOString()
      });
    }
  }

  const merged = [...stored, ...liveAlerts];
  const unreadCount = merged.filter((n) => !n.read).length;
  res.json({ success: true, data: merged, unreadCount });
});

// POST /api/notifications
router.post('/', (req, res) => {
  const { title = 'Notifikasi IndoPack', message = '', type = 'info', link = '/' } = req.body || {};
  const item = {
    id: `NOTIF-${Date.now()}`,
    title: String(title),
    message: String(message),
    type: String(type),
    read: false,
    link: String(link),
    createdAt: new Date().toISOString()
  };
  dbUpsert('notifications', item.id, item);
  res.status(201).json({ success: true, data: item });
});

// POST /api/notifications/register-device
router.post('/register-device', (req, res) => {
  const email = String(req.body?.email || req.user?.email || 'staff').trim().toLowerCase();
  const platform = String(req.body?.platform || 'app');
  const record = {
    id: email,
    email,
    platform,
    updatedAt: req.body?.updatedAt || Date.now()
  };
  dbUpsert('devices', email, record);
  res.json({ success: true, data: record });
});

// PUT /api/notifications/:id/read
router.put('/:id/read', (req, res) => {
  const notifs = readNotifs();
  const idx = notifs.findIndex(n => n.id === req.params.id);
  if (idx !== -1) {
    notifs[idx].read = true;
    writeNotifs(notifs);
  }
  res.json({ success: true, message: 'Notification marked read' });
});

// PUT /api/notifications/read-all
router.put('/read-all', (req, res) => {
  const notifs = readNotifs();
  notifs.forEach(n => n.read = true);
  writeNotifs(notifs);
  res.json({ success: true, message: 'All notifications marked read' });
});

// DELETE /api/notifications/:id
router.delete('/:id', (req, res) => {
  let notifs = readNotifs();
  notifs = notifs.filter(n => n.id !== req.params.id);
  writeNotifs(notifs);
  res.json({ success: true, message: 'Notification deleted' });
});

export default router;
