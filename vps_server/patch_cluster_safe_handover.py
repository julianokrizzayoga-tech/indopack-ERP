# patch_cluster_safe_handover.py
# Membuat sesi pickup loading dock cluster-safe menggunakan SQLite database

import re

filepath = '/var/www/indopack/admin/server/routes/telegramBot.js'
with open(filepath, 'r') as f:
    content = f.read()

# 1. Pastikan dbGet, dbUpsert, dbDelete diimport dari sqlite.js
if 'import { dbGet, dbUpsert, dbDelete } from' not in content:
    content = "import { dbGet, dbUpsert, dbDelete } from '../db/sqlite.js';\n" + content

# 2. Ganti Map() pickupSessions & pendingHandoverApprovals dengan fungsi pembungkus SQLite
old_maps = """// ===== HANDOVER_LOADING_DOCK_PATCH: Sesi Pickup & Approval Loading Dock =====
const pickupSessions = new Map(); // chatId -> { step, sjId, customer, items, driverName, vehicle }
const pendingHandoverApprovals = new Map(); // handoverId -> { sjId, customer, driverName, vehicle, photoId, operatorChatId, operatorNama, waktu }"""

new_maps = """// ===== HANDOVER_LOADING_DOCK_PATCH: Sesi Pickup & Approval Loading Dock (Cluster Safe via SQLite) =====
const pickupSessions = {
  get: (chatId) => {
    try {
      const row = dbGet('pickup_sessions', String(chatId));
      return row ? (typeof row.data === 'string' ? JSON.parse(row.data) : row.data || row) : null;
    } catch { return null; }
  },
  set: (chatId, data) => {
    try {
      dbUpsert('pickup_sessions', String(chatId), { id: String(chatId), data, updatedAt: new Date().toISOString() });
    } catch (e) { console.error('[pickupSessions.set error]', e.message); }
  },
  delete: (chatId) => {
    try { dbDelete('pickup_sessions', String(chatId)); } catch {}
  }
};

const pendingHandoverApprovals = {
  get: (id) => {
    try {
      const row = dbGet('handover_approvals', String(id));
      return row ? (typeof row.data === 'string' ? JSON.parse(row.data) : row.data || row) : null;
    } catch { return null; }
  },
  set: (id, data) => {
    try {
      dbUpsert('handover_approvals', String(id), { id: String(id), data, updatedAt: new Date().toISOString() });
    } catch (e) { console.error('[pendingHandoverApprovals.set error]', e.message); }
  },
  delete: (id) => {
    try { dbDelete('handover_approvals', String(id)); } catch {}
  }
};"""

if old_maps in content:
    content = content.replace(old_maps, new_maps, 1)
    with open(filepath, 'w') as f:
        f.write(content)
    print('[SUCCESS] Handover sessions upgraded to Cluster-Safe SQLite!')
else:
    print('[SKIP] Old maps pattern not found or already upgraded.')
