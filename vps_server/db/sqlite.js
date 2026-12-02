import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { DatabaseSync } from 'node:sqlite';
import { getApps } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import { isPostgresActive, pgAll, pgGet, pgUpsert, pgDelete, pgReplaceCollection } from './postgres.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const dataDir = path.join(__dirname, '../data');
const dbPath = path.resolve(
  process.env.INDOPACK_SQLITE_PATH || path.join(dataDir, 'indopack.db'),
);
const seedLegacyJson = dbPath === path.resolve(dataDir, 'indopack.db');

let db = null;
const sseClients = new Set();

export function initSqliteDb() {
  if (db) return db;
  const dbDir = path.dirname(dbPath);
  if (!fs.existsSync(dbDir)) fs.mkdirSync(dbDir, { recursive: true });

  db = new DatabaseSync(dbPath);
  db.exec('PRAGMA journal_mode = WAL;');
  db.exec('PRAGMA synchronous = NORMAL;');
  db.exec(`
    CREATE TABLE IF NOT EXISTS records (
      collection TEXT NOT NULL,
      id TEXT NOT NULL,
      data TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      PRIMARY KEY (collection, id)
    );
    CREATE INDEX IF NOT EXISTS idx_records_collection ON records(collection);
  `);

  // One-time auto-seed from existing JSON files if table is empty for that collection
  const jsonCollections = [
    ['products', 'products.json'],
    ['invoices', 'invoices.json'],
    ['transactions', 'transactions.json'],
    ['suratJalan', 'suratJalan.json'],
    ['customers', 'customers.json'],
    ['brands', 'brands.json'],
    ['users', 'users.json'],
    ['logs', 'logs.json'],
    ['notifications', 'notifications.json'],
    ['orders', 'orders.json']
  ];

  const countStmt = db.prepare('SELECT COUNT(*) AS cnt FROM records WHERE collection = ?');
  const insertStmt = db.prepare(
    'INSERT OR IGNORE INTO records (collection, id, data, updated_at) VALUES (?, ?, ?, ?)'
  );

  for (const [col, fileName] of seedLegacyJson ? jsonCollections : []) {
    const row = countStmt.get(col);
    if (row.cnt === 0) {
      const filePath = path.join(dataDir, fileName);
      if (fs.existsSync(filePath)) {
        try {
          const items = JSON.parse(fs.readFileSync(filePath, 'utf8'));
          if (Array.isArray(items)) {
            const now = new Date().toISOString();
            for (let i = 0; i < items.length; i++) {
              const item = items[i];
              const itemId = String(item.id || item.kodeBarang || `${col}-${i + 1}`);
              insertStmt.run(col, itemId, JSON.stringify(item), now);
            }
          }
        } catch (err) {
          console.warn(`[SQLite] Skip seed ${fileName}:`, err.message);
        }
      }
    }
  }

  console.log(`[SQLite] Prepared-statement DB ready at ${dbPath}`);
  return db;
}

export function dbAll(collection) {
  if (isPostgresActive()) return pgAll(collection);
  const conn = initSqliteDb();
  const rows = conn.prepare('SELECT data FROM records WHERE collection = ? ORDER BY updated_at DESC').all(collection);
  return rows.map((r) => JSON.parse(r.data));
}

export function dbGet(collection, id) {
  if (isPostgresActive()) return pgGet(collection, id);
  const conn = initSqliteDb();
  const row = conn.prepare('SELECT data FROM records WHERE collection = ? AND id = ?').get(collection, String(id));
  return row ? JSON.parse(row.data) : null;
}

export function dbUpsert(collection, id, item) {
  if (isPostgresActive()) {
    pgUpsert(collection, id, item);
    broadcastSync(collection, 'upsert', String(id));
    return item;
  }
  const conn = initSqliteDb();
  const now = new Date().toISOString();
  conn
    .prepare(
      'INSERT INTO records (collection, id, data, updated_at) VALUES (?, ?, ?, ?) ON CONFLICT(collection, id) DO UPDATE SET data = excluded.data, updated_at = excluded.updated_at'
    )
    .run(collection, String(id), JSON.stringify(item), now);
  broadcastSync(collection, 'upsert', String(id));
  return item;
}

export function dbDelete(collection, id) {
  if (isPostgresActive()) {
    pgDelete(collection, id);
    broadcastSync(collection, 'delete', String(id));
    return;
  }
  const conn = initSqliteDb();
  conn.prepare('DELETE FROM records WHERE collection = ? AND id = ?').run(collection, String(id));
  broadcastSync(collection, 'delete', String(id));
}

export function dbReplaceCollection(collection, items) {
  if (isPostgresActive()) {
    const res = pgReplaceCollection(collection, items);
    broadcastSync(collection, 'replace', String(res.length));
    return res;
  }
  const conn = initSqliteDb();
  const list = Array.isArray(items) ? items : [];
  const now = new Date().toISOString();
  const delStmt = conn.prepare('DELETE FROM records WHERE collection = ?');
  const insStmt = conn.prepare(
    'INSERT OR REPLACE INTO records (collection, id, data, updated_at) VALUES (?, ?, ?, ?)'
  );
  conn.exec('BEGIN');
  try {
    delStmt.run(collection);
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      const itemId = String(item.id || item.kodeBarang || `${collection}-${i + 1}`);
      insStmt.run(collection, itemId, JSON.stringify(item), now);
    }
    conn.exec('COMMIT');
  } catch (err) {
    conn.exec('ROLLBACK');
    throw err;
  }
  broadcastSync(collection, 'replace', String(list.length));
  return list;
}

export function registerSseClient(res) {
  sseClients.add(res);
  res.on('close', () => sseClients.delete(res));
}

export function broadcastSync(collection, action, id) {
  const payload = `event: sync\ndata: ${JSON.stringify({ collection, action, id, ts: Date.now() })}\n\n`;
  for (const client of sseClients) {
    try {
      client.write(payload);
    } catch {
      sseClients.delete(client);
    }
  }
}

export async function sendPushNotification({ title, body, data = {}, topic = 'indopack_staff' }) {
  if (getApps().length === 0) return { sent: false, reason: 'firebase_not_initialized' };
  try {
    const messageId = await getMessaging().send({
      topic,
      notification: { title, body },
      data: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, String(v)]))
    });
    return { sent: true, messageId };
  } catch (err) {
    console.warn('[FCM] Push failed:', err.message);
    return { sent: false, reason: err.message };
  }
}
