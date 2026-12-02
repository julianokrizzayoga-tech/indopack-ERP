import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import http from 'node:http';
import { createAuthRouter, NEUTRAL_FORGOT_PASSWORD_MESSAGE } from './auth.js';

function startTestServer(router) {
  const app = express();
  app.set('trust proxy', true);
  app.use(express.json());
  app.use('/api/auth', router);
  return new Promise((resolve) => {
    const server = http.createServer(app);
    server.listen(0, '127.0.0.1', () => {
      const addr = server.address();
      resolve({ server, baseUrl: `http://127.0.0.1:${addr.port}/api/auth` });
    });
  });
}

function makeHarness({ usersMap = {}, turnstileValid = true } = {}) {
  const generatedLinks = [];
  const sentEmails = [];
  const revokedUids = [];
  const auditLogs = [];
  let clockMs = 1_700_000_000_000;

  const mockAuth = {
    generatePasswordResetLink: async (email) => {
      const link = `https://example.invalid/reset?email=${encodeURIComponent(email)}`;
      generatedLinks.push(email);
      return link;
    },
    getUserByEmail: async (email) => ({ uid: `UID-${email}`, email }),
    revokeRefreshTokens: async (uid) => {
      revokedUids.push(uid);
    },
    verifyIdToken: async (tok) => ({ uid: `UID-${tok}`, email: 'staff@indopack.test' }),
    updateUser: async () => {},
  };

  const mockFirestore = {
    collection: (name) => {
      if (name === 'users') {
        return {
          doc: (id) => ({
            get: async () => {
              const rec = usersMap[id];
              return rec
                ? { exists: true, data: () => rec }
                : { exists: false, data: () => undefined };
            },
          }),
        };
      }
      if (name === 'audit_logs') {
        return {
          add: async (entry) => {
            auditLogs.push(entry);
            return { id: `AUDIT-${auditLogs.length}` };
          },
        };
      }
      throw new Error(`Unexpected collection ${name}`);
    },
  };

  const router = createAuthRouter({
    getAuth: () => mockAuth,
    getFirestore: () => mockFirestore,
    verifyTurnstileToken: async (token) =>
      turnstileValid && token === 'valid-captcha-token'
        ? { success: true }
        : { success: false, error: 'CAPTCHA invalid' },
    sendResetEmail: async (email, link, role) => {
      sentEmails.push({ email, link, role });
    },
    confirmPasswordResetOob: async (oobCode) => ({ email: `reset-${oobCode}@indopack.test` }),
    appendAuditLog: (event, details, user) => {
      auditLogs.push({ event, details, user, local: true });
    },
    now: () => clockMs,
  });

  return {
    router,
    generatedLinks,
    sentEmails,
    revokedUids,
    auditLogs,
    advanceMs: (ms) => {
      clockMs += ms;
    },
  };
}

test('Skenario (c): request tanpa token CAPTCHA atau token tidak valid ditolak HTTP 400 / 403', async () => {
  const h = makeHarness({
    usersMap: { 'dinaardiva@gmail.com': { isActive: true, role: 'Owner' } },
  });
  const { server, baseUrl } = await startTestServer(h.router);
  try {
    const emptyRes = await fetch(`${baseUrl}/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'dinaardiva@gmail.com' }),
    });
    assert.equal(emptyRes.status, 400);

    const invalidRes = await fetch(`${baseUrl}/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'dinaardiva@gmail.com', turnstileToken: 'bad-token' }),
    });
    assert.equal(invalidRes.status, 403);
    assert.equal(h.generatedLinks.length, 0);
    assert.equal(h.sentEmails.length, 0);
  } finally {
    await new Promise((r) => server.close(r));
  }
});

test('Skenario (a): email acak tidak terdaftar -> 0 link/email, log PASSWORD_RESET_BLOCKED_UNREGISTERED, HTTP 200 netral', async () => {
  const h = makeHarness({
    usersMap: { 'dinaardiva@gmail.com': { isActive: true, role: 'Owner' } },
  });
  const { server, baseUrl } = await startTestServer(h.router);
  try {
    const res = await fetch(`${baseUrl}/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'random-attacker@evil.invalid', turnstileToken: 'valid-captcha-token' }),
    });
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.success, true);
    assert.equal(body.message, NEUTRAL_FORGOT_PASSWORD_MESSAGE);
    assert.equal(body.resetLink, undefined);
    assert.equal(h.generatedLinks.length, 0);
    assert.equal(h.sentEmails.length, 0);
    assert.ok(h.auditLogs.some((l) => l.event === 'PASSWORD_RESET_BLOCKED_UNREGISTERED'));
  } finally {
    await new Promise((r) => server.close(r));
  }
});

test('Skenario (b): staf dengan isActive: false atau role non-staf -> 0 link/email terkirim & tercatat di audit_logs', async () => {
  const h = makeHarness({
    usersMap: {
      'ex-staff@indopack.test': { isActive: false, role: 'Admin' },
      'guest@indopack.test': { isActive: true, role: 'Customer' },
    },
  });
  const { server, baseUrl } = await startTestServer(h.router);
  try {
    for (const email of ['ex-staff@indopack.test', 'guest@indopack.test']) {
      const res = await fetch(`${baseUrl}/forgot-password`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email, turnstileToken: 'valid-captcha-token' }),
      });
      assert.equal(res.status, 200);
      const body = await res.json();
      assert.equal(body.message, NEUTRAL_FORGOT_PASSWORD_MESSAGE);
    }
    assert.equal(h.generatedLinks.length, 0);
    assert.equal(h.sentEmails.length, 0);
    assert.ok(
      h.auditLogs.filter((l) => l.event === 'PASSWORD_RESET_BLOCKED_UNREGISTERED').length >= 2
    );
  } finally {
    await new Promise((r) => server.close(r));
  }
});

test('Skenario (d): staf aktif + CAPTCHA valid -> link terkirim, anti-enum identik, & revokeRefreshTokens saat ganti password', async () => {
  const h = makeHarness({
    usersMap: {
      'dinaardiva@gmail.com': { isActive: true, role: 'Owner' },
      'admin1@indopack.test': { isActive: true, role: 'Admin' },
      'op1@indopack.test': { isActive: true, role: 'Operator' },
    },
  });
  const { server, baseUrl } = await startTestServer(h.router);
  try {
    const res = await fetch(`${baseUrl}/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'dinaardiva@gmail.com', turnstileToken: 'valid-captcha-token' }),
    });
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.message, NEUTRAL_FORGOT_PASSWORD_MESSAGE);
    assert.equal(body.resetLink, undefined);
    assert.deepEqual(h.generatedLinks, ['dinaardiva@gmail.com']);
    assert.equal(h.sentEmails.length, 1);

    // Password lemah (<10 char atau tanpa huruf besar/angka) ditolak 400
    const weakRes = await fetch(`${baseUrl}/reset-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ oobCode: 'oob-123', newPassword: 'lemah' }),
    });
    assert.equal(weakRes.status, 400);

    // Password kuat >= 10 char + huruf besar + kecil + angka -> berhasil & memanggil revokeRefreshTokens
    const strongRes = await fetch(`${baseUrl}/reset-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ oobCode: 'oob-123', newPassword: 'IndoPack2026Strong' }),
    });
    assert.equal(strongRes.status, 200);
    const strongJson = await strongRes.json();
    assert.equal(strongJson.sessionsRevoked, true);
    assert.deepEqual(h.revokedUids, ['UID-reset-oob-123@indopack.test']);
  } finally {
    await new Promise((r) => server.close(r));
  }
});

test('Lapis 2 Rate Limiting: tolak HTTP 429 pada req ke-2 per email dalam 10 mnt & req ke-4 per IP dalam 1 jam', async () => {
  const h = makeHarness({
    usersMap: {
      'a@indopack.test': { isActive: true, role: 'Admin' },
      'b@indopack.test': { isActive: true, role: 'Admin' },
      'c@indopack.test': { isActive: true, role: 'Admin' },
      'd@indopack.test': { isActive: true, role: 'Admin' },
    },
  });
  const { server, baseUrl } = await startTestServer(h.router);
  try {
    const r1 = await fetch(`${baseUrl}/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-forwarded-for': '203.0.113.10' },
      body: JSON.stringify({ email: 'a@indopack.test', turnstileToken: 'valid-captcha-token' }),
    });
    assert.equal(r1.status, 200);

    // Email sama dalam <10 menit -> 429
    const r1Dup = await fetch(`${baseUrl}/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-forwarded-for': '203.0.113.10' },
      body: JSON.stringify({ email: 'a@indopack.test', turnstileToken: 'valid-captcha-token' }),
    });
    assert.equal(r1Dup.status, 429);

    // Email berbeda dari IP sama: ke-2 & ke-3 masih boleh (max 3/jam/IP), ke-4 -> 429
    const r2 = await fetch(`${baseUrl}/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-forwarded-for': '203.0.113.10' },
      body: JSON.stringify({ email: 'b@indopack.test', turnstileToken: 'valid-captcha-token' }),
    });
    const r3 = await fetch(`${baseUrl}/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-forwarded-for': '203.0.113.10' },
      body: JSON.stringify({ email: 'c@indopack.test', turnstileToken: 'valid-captcha-token' }),
    });
    const r4 = await fetch(`${baseUrl}/forgot-password`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-forwarded-for': '203.0.113.10' },
      body: JSON.stringify({ email: 'd@indopack.test', turnstileToken: 'valid-captcha-token' }),
    });
    assert.equal(r2.status, 200);
    assert.equal(r3.status, 200);
    assert.equal(r4.status, 429);
  } finally {
    await new Promise((r) => server.close(r));
  }
});
