import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { buatRouterRekonsiliasi } from './rekonsiliasi.js';

test('POST /unreconcile membatalkan rekonsiliasi mutasi bank dan mencatat jejak audit', async () => {
  const store = {
    transactions: {
      'TX-1': {
        id: 'TX-1',
        tanggal: '2026-12-01',
        nominal: 500000,
        reconciled: true,
        reconciledType: 'INVOICE',
        reconciledTargetId: 'INV-1',
        referensiTransaksi: 'TRF-BCA-001',
      },
    },
    rekonsiliasi: {
      'REK-1': {
        id: 'REK-1',
        transactionId: 'TX-1',
        targetType: 'INVOICE',
        targetId: 'INV-1',
      },
    },
    invoices: {},
    hutangPiutang: {},
  };
  const audits = [];

  const router = buatRouterRekonsiliasi({
    dbAllFn: (col) => Object.values(store[col] || {}),
    dbGetFn: (col, id) => (store[col] || {})[id] || null,
    dbUpsertFn: (col, id, doc) => {
      store[col] = store[col] || {};
      store[col][id] = doc;
    },
    appendAuditLogFn: (email, action, detail) => audits.push({ email, action, detail }),
    requireRoleFn: (...roles) => (req, res, next) => {
      req.user = { email: 'owner@indopack.test' };
      req.userRole = 'owner';
      if (!roles.includes(req.userRole)) return res.status(403).end();
      next();
    },
  });

  const app = express();
  app.use(express.json());
  app.use('/api/rekonsiliasi', router);
  const server = app.listen(0, '127.0.0.1');

  try {
    await new Promise((resolve, reject) => server.once('listening', resolve).once('error', reject));
    const res = await fetch(`http://127.0.0.1:${server.address().port}/api/rekonsiliasi/unreconcile`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ transactionId: 'TX-1', alasan: 'Salah cocok invoice' }),
    });
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.success, true);
    assert.equal(body.data.transaction.reconciled, false);
    assert.equal(body.data.transaction.reconciledTargetId, null);
    assert.equal(body.data.transaction.unreconcileReason, 'Salah cocok invoice');
    assert.equal(store.rekonsiliasi['REK-1'].unreconciledBy, 'owner@indopack.test');
    assert.equal(audits[0].action, 'UNRECONCILE_BANK');
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});
