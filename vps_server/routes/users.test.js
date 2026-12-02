import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import http from 'node:http';
import { createUsersRouter, ANTI_DELETE_OWNER_MESSAGE } from './users.js';
import { requireRole } from '../middleware/security.js';

function startServer(router) {
  const app = express();
  app.use(express.json());
  app.use((req, _res, next) => {
    const hdrRole = String(req.headers['x-test-role'] || 'owner').toLowerCase();
    req.userRole = hdrRole;
    req.user = { email: String(req.headers['x-test-email'] || 'dinaardiva@gmail.com') };
    next();
  });
  app.use('/api/users', router);
  return new Promise((resolve) => {
    const server = http.createServer(app);
    server.listen(0, '127.0.0.1', () => {
      const addr = server.address();
      resolve({ server, baseUrl: `http://127.0.0.1:${addr.port}/api/users` });
    });
  });
}

function makeUsersHarness() {
  let store = [
    { id: 'USR-OWNER-1', name: 'Dina Owner', email: 'dinaardiva@gmail.com', role: 'owner', isActive: true, status: 'active' },
    { id: 'USR-OWNER-2', name: 'Andri Owner', email: 'andrisyah484@gmail.com', role: 'owner', isActive: true, status: 'active' },
    { id: 'USR-ADMIN-1', name: 'Sari Admin', email: 'admin.kantor@indopack.test', role: 'admin', isActive: true, status: 'active' },
  ];
  const revokedUids = [];
  const firestoreWrites = [];
  const auditLogs = [];

  const router = createUsersRouter({
    readUsers: () => store.map((u) => ({ ...u })),
    writeUsers: (next) => {
      store = next.map((u) => ({ ...u }));
    },
    requireRoleOwner: requireRole('owner'),
    requireRoleStaff: requireRole('owner', 'admin'),
    appendAuditLog: (action, details, user) => auditLogs.push({ action, details, user }),
    getAuth: () => ({
      getUserByEmail: async (email) => ({ uid: `UID-${email}` }),
      revokeRefreshTokens: async (uid) => revokedUids.push(uid),
    }),
    getFirestore: () => ({
      collection: () => ({
        doc: (id) => ({
          set: async (data) => firestoreWrites.push({ id, ...data }),
        }),
      }),
    }),
  });

  return { router, getStore: () => store, revokedUids, firestoreWrites, auditLogs };
}

test('RBAC Admin & Operator dilarang 403 menambah, mengubah role, atau menghapus user', async () => {
  const h = makeUsersHarness();
  const { server, baseUrl } = await startServer(h.router);
  try {
    for (const role of ['admin', 'operator']) {
      const rPost = await fetch(baseUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'x-test-role': role },
        body: JSON.stringify({ name: 'Baru', email: 'baru@indopack.test', role: 'operator' }),
      });
      assert.equal(rPost.status, 403);

      const rPatch = await fetch(`${baseUrl}/USR-ADMIN-1/role`, {
        method: 'PATCH',
        headers: { 'Content-Type': 'application/json', 'x-test-role': role },
        body: JSON.stringify({ role: 'operator', isActive: false }),
      });
      assert.equal(rPatch.status, 403);

      const rDel = await fetch(`${baseUrl}/USR-ADMIN-1`, {
        method: 'DELETE',
        headers: { 'x-test-role': role },
      });
      assert.equal(rDel.status, 403);
    }
  } finally {
    await new Promise((r) => server.close(r));
  }
});

test('Anti-Hapus Antar-Owner: Owner ditolak 403 saat mencoba hapus, nonaktifkan, atau turunkan role Owner lain maupun tambah Owner', async () => {
  const h = makeUsersHarness();
  const { server, baseUrl } = await startServer(h.router);
  try {
    const rDelOwner = await fetch(`${baseUrl}/USR-OWNER-2`, {
      method: 'DELETE',
      headers: { 'x-test-role': 'owner', 'x-test-email': 'dinaardiva@gmail.com' },
    });
    assert.equal(rDelOwner.status, 403);
    const delBody = await rDelOwner.json();
    assert.equal(delBody.error, ANTI_DELETE_OWNER_MESSAGE);

    const rDeactOwner = await fetch(`${baseUrl}/USR-OWNER-2/role`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json', 'x-test-role': 'owner', 'x-test-email': 'dinaardiva@gmail.com' },
      body: JSON.stringify({ isActive: false }),
    });
    assert.equal(rDeactOwner.status, 403);
    const deactBody = await rDeactOwner.json();
    assert.equal(deactBody.error, ANTI_DELETE_OWNER_MESSAGE);

    const rDemoteOwner = await fetch(`${baseUrl}/USR-OWNER-2/role`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json', 'x-test-role': 'owner', 'x-test-email': 'dinaardiva@gmail.com' },
      body: JSON.stringify({ role: 'admin' }),
    });
    assert.equal(rDemoteOwner.status, 403);

    const rCreateOwner = await fetch(baseUrl, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-test-role': 'owner' },
      body: JSON.stringify({ name: 'Owner Palsu', email: 'new.owner@indopack.test', role: 'owner' }),
    });
    assert.equal(rCreateOwner.status, 403);
  } finally {
    await new Promise((r) => server.close(r));
  }
});

test('Owner berhasil menambah Operator/Admin, menonaktifkan & revokeRefreshTokens instan, lalu menghapus Operator', async () => {
  const h = makeUsersHarness();
  const { server, baseUrl } = await startServer(h.router);
  try {
    const rAdd = await fetch(baseUrl, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-test-role': 'owner' },
      body: JSON.stringify({ name: 'Agus Operator', email: 'agus.op@indopack.test', role: 'operator' }),
    });
    assert.equal(rAdd.status, 201);
    const created = (await rAdd.json()).data;
    assert.equal(created.role, 'operator');

    const rDeact = await fetch(`${baseUrl}/${created.id}/role`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json', 'x-test-role': 'owner' },
      body: JSON.stringify({ isActive: false }),
    });
    assert.equal(rDeact.status, 200);
    assert.equal((await rDeact.json()).data.isActive, false);
    assert.ok(h.revokedUids.includes('UID-agus.op@indopack.test'));

    const rDel = await fetch(`${baseUrl}/${created.id}`, {
      method: 'DELETE',
      headers: { 'x-test-role': 'owner' },
    });
    assert.equal(rDel.status, 200);
    assert.equal(h.getStore().some((u) => u.id === created.id), false);
  } finally {
    await new Promise((r) => server.close(r));
  }
});
