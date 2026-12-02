import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { dbAll, dbGet, dbUpsert, dbReplaceCollection, sendPushNotification } from '../db/sqlite.js';
import { postJournalEntrySync } from './doubleEntry.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const dataDir = path.join(__dirname, '../data');
const backupDir = path.join(dataDir, 'backup');
const countersPath = path.join(dataDir, 'counters.json');

const SQLITE_COLLECTIONS = new Set([
  'products',
  'invoices',
  'transactions',
  'suratJalan',
  'customers',
  'brands',
  'users',
  'logs',
  'notifications',
  'orders',
  'promos',
  'hutangPiutang',
  'gaji',
  'resepHpp',
  'kunciPeriode',
  'jurnal',
  'workOrders',
  'purchaseOrders'
]);

const SQLITE_KV_KEYS = new Set(['balance']);

function getCollectionName(filePath) {
  const base = path.basename(filePath, '.json');
  return SQLITE_COLLECTIONS.has(base) ? base : null;
}

function getKvKey(filePath) {
  const base = path.basename(filePath, '.json');
  return SQLITE_KV_KEYS.has(base) ? base : null;
}

// ============================================
// Safe Read/Write via SQLite Prepared Statements
// ============================================

export function readJSON(filePath) {
  const col = getCollectionName(filePath);
  if (col) {
    return dbAll(col);
  }
  const kvKey = getKvKey(filePath);
  if (kvKey) {
    const existing = dbGet('kv', kvKey);
    if (existing !== null) return existing;
    if (fs.existsSync(filePath)) {
      const seeded = JSON.parse(fs.readFileSync(filePath, 'utf8'));
      dbUpsert('kv', kvKey, seeded);
      return seeded;
    }
    return {};
  }
  return JSON.parse(fs.readFileSync(filePath, 'utf8'));
}

export function writeJSON(filePath, data) {
  const col = getCollectionName(filePath);
  if (col && Array.isArray(data)) {
    const prevCount = dbAll(col).length;
    dbReplaceCollection(col, data);
    if ((col === 'invoices' || col === 'orders') && data.length > prevCount) {
      const latest = data[0] || {};
      const title = col === 'invoices' ? 'Faktur Invoice Baru' : 'Pesanan Baru Masuk';
      const body = `${latest.customerName || latest.customer?.name || 'Pelanggan'} — ${latest.nomorInvoice || latest.id || ''}`;
      const nid = `NOTIF-${col}-${latest.id || Date.now()}`;
      dbUpsert('notifications', nid, {
        id: nid,
        title,
        message: body,
        type: col,
        read: false,
        link: '/orders',
        createdAt: new Date().toISOString()
      });
      sendPushNotification({
        title,
        body,
        data: { collection: col, id: String(latest.id || '') }
      });
    }
    return;
  }
  const kvKey = getKvKey(filePath);
  if (kvKey) {
    dbUpsert('kv', kvKey, data);
    return;
  }
  fs.writeFileSync(filePath, JSON.stringify(data, null, 2));
}

export function appendAuditLog(user, action, details, ipAddress = '127.0.0.1') {
  const logs = dbAll('logs');
  logs.unshift({
    id: `LOG-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
    user: user || 'System',
    action,
    details,
    ipAddress,
    timestamp: new Date().toISOString()
  });
  dbReplaceCollection('logs', logs.slice(0, 500));
}

export function appendJournal({ tanggal, keterangan, debitAkun, kreditAkun, nominal, refId, refType = 'AUTO', user, bypassLock = true }) {
  const amount = Number(nominal) || 0;
  if (amount <= 0) return null;
  const built = postJournalEntrySync({
    tanggal: tanggal || new Date().toISOString().slice(0, 10),
    keterangan: keterangan || '-',
    refType,
    refId: refId || '',
    user: user || 'System',
    bypassLock,
    lines: [
      { accountCode: debitAkun, debit: amount, kredit: 0, pesanan: refId || '', memo: String(debitAkun || '') },
      { accountCode: kreditAkun, debit: 0, kredit: amount, pesanan: refId || '', memo: String(kreditAkun || '') },
    ],
  });
  return built.legacySummary;
}

// ============================================
// Atomic Counter for Unique Numbering
// ============================================

export function getNextCounter(type) {
  const counters = readJSON(countersPath);
  counters[type] = (counters[type] || 1000) + 1;
  // Write directly without backup for counters (high-frequency, small file)
  fs.writeFileSync(countersPath, JSON.stringify(counters, null, 2));
  return counters[type];
}

// ============================================
// Invoice & Surat Jalan Number Generators
// ============================================

const KODE_BISNIS = 'IPL';

export function generateInvoiceNumber() {
  const now = new Date();
  const bulan = String(now.getMonth() + 1).padStart(2, '0');
  const tahun = String(now.getFullYear()).slice(-2);
  const counter = getNextCounter('invoice');
  return `IN/${KODE_BISNIS}/${bulan}/${tahun}/${counter}`;
}

export function generateSuratJalanNumber() {
  const now = new Date();
  const bulan = String(now.getMonth() + 1).padStart(2, '0');
  const tahun = String(now.getFullYear()).slice(-2);
  const counter = getNextCounter('suratJalan');
  return `OUT/${KODE_BISNIS}/${bulan}/${tahun}/${counter}`;
}

// ============================================
// Angka Terbilang (Number to Indonesian Text)
// ============================================

const satuan = ['', 'Satu', 'Dua', 'Tiga', 'Empat', 'Lima', 'Enam', 'Tujuh', 'Delapan', 'Sembilan', 'Sepuluh', 'Sebelas'];

function terbilangHelper(n) {
  if (n < 0) return 'Minus ' + terbilangHelper(-n);
  if (n < 12) return satuan[n];
  if (n < 20) return satuan[n - 10] + ' Belas';
  if (n < 100) return satuan[Math.floor(n / 10)] + ' Puluh' + (n % 10 > 0 ? ' ' + satuan[n % 10] : '');
  if (n < 200) return 'Seratus' + (n - 100 > 0 ? ' ' + terbilangHelper(n - 100) : '');
  if (n < 1000) return satuan[Math.floor(n / 100)] + ' Ratus' + (n % 100 > 0 ? ' ' + terbilangHelper(n % 100) : '');
  if (n < 2000) return 'Seribu' + (n - 1000 > 0 ? ' ' + terbilangHelper(n - 1000) : '');
  if (n < 1000000) return terbilangHelper(Math.floor(n / 1000)) + ' Ribu' + (n % 1000 > 0 ? ' ' + terbilangHelper(n % 1000) : '');
  if (n < 1000000000) return terbilangHelper(Math.floor(n / 1000000)) + ' Juta' + (n % 1000000 > 0 ? ' ' + terbilangHelper(n % 1000000) : '');
  if (n < 1000000000000) return terbilangHelper(Math.floor(n / 1000000000)) + ' Miliar' + (n % 1000000000 > 0 ? ' ' + terbilangHelper(n % 1000000000) : '');
  return terbilangHelper(Math.floor(n / 1000000000000)) + ' Triliun' + (n % 1000000000000 > 0 ? ' ' + terbilangHelper(n % 1000000000000) : '');
}

export function angkaTerbilang(angka) {
  if (angka === 0) return 'Nol Rupiah';
  const num = Math.abs(Math.round(angka));
  return terbilangHelper(num) + ' Rupiah';
}

// ============================================
// Indonesian Date Formatter
// ============================================

const BULAN_INDONESIA = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
];

export function formatTanggalIndonesia(dateString) {
  const d = new Date(dateString || Date.now());
  return `${d.getDate()} ${BULAN_INDONESIA[d.getMonth()]} ${d.getFullYear()}`;
}

export function formatTanggalPendek(dateString) {
  const d = new Date(dateString || Date.now());
  const bulanPendek = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Ags', 'Sep', 'Okt', 'Nov', 'Des'];
  return `${d.getDate()} ${bulanPendek[d.getMonth()]} ${d.getFullYear()}`;
}

// ============================================
// Audit Log Helper
// ============================================

export function addAuditLog(action, details, user = 'Admin Gudang') {
  const logsPath = path.join(dataDir, 'logs.json');
  const logs = readJSON(logsPath);
  logs.unshift({
    id: `LOG-${Date.now()}`,
    user,
    action,
    details,
    ipAddress: '127.0.0.1',
    timestamp: new Date().toISOString()
  });
  writeJSON(logsPath, logs.slice(0, 500));
}

// ============================================
// Notification Helper
// ============================================

export function addNotification(title, message, type = 'stock', link = '/stock') {
  const notifPath = path.join(dataDir, 'notifications.json');
  const notifs = readJSON(notifPath);
  notifs.unshift({
    id: `NOTIF-${Date.now()}`,
    title,
    message,
    type,
    read: false,
    link,
    createdAt: new Date().toISOString()
  });
  writeJSON(notifPath, notifs.slice(0, 200));
}

// ============================================
// Data File Paths (shared across routes)
// ============================================

export const DATA_PATHS = {
  products: path.join(dataDir, 'products.json'),
  orders: path.join(dataDir, 'orders.json'),
  invoices: path.join(dataDir, 'invoices.json'),
  customers: path.join(dataDir, 'customers.json'),
  suratJalan: path.join(dataDir, 'suratJalan.json'),
  notifications: path.join(dataDir, 'notifications.json'),
  logs: path.join(dataDir, 'logs.json'),
  counters: path.join(dataDir, 'counters.json'),
  brands: path.join(dataDir, 'brands.json'),
  restockHistory: path.join(dataDir, 'restock_history.json'),
};

export function addRestockLog(entry) {
  const historyPath = DATA_PATHS.restockHistory;
  let history = [];
  if (fs.existsSync(historyPath)) {
    try { history = JSON.parse(fs.readFileSync(historyPath, 'utf8')); } catch(e) { history = []; }
  }
  history.unshift(entry);
  fs.writeFileSync(historyPath, JSON.stringify(history, null, 2));
}

