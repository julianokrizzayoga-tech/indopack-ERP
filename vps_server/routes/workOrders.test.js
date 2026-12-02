import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { buatRouterWorkOrders } from './workOrders.js';

test('Work Order MRP reservation reserves Body, Lid & Tinta on create and releases stokReservasi on complete', async (t) => {
  const db = {
    products: new Map([
      ['PP-16OZ', { id: 'PP-16OZ', sku: 'PP-16OZ', stock: 10000, stokReservasi: 1000, costPrice: 200 }],
      ['LID-95', { id: 'LID-95', sku: 'LID-95', stock: 8000, stokReservasi: 0, costPrice: 70 }],
      ['SB-16OZ', { id: 'SB-16OZ', sku: 'SB-16OZ', stock: 0, stokReservasi: 0, costPrice: 0 }],
    ]),
    workOrders: new Map(),
  };

  const journals = [];
  const router = buatRouterWorkOrders({
    dbAllFn: (col) => Array.from(db[col]?.values() || []),
    dbGetFn: (col, id) => db[col]?.get(id) || null,
    dbUpsertFn: (col, id, obj) => {
      if (!db[col]) db[col] = new Map();
      db[col].set(id, { ...obj });
    },
    appendAuditLogFn: () => {},
    appendJournalFn: (j) => journals.push(j),
    isDateInLockedPeriodFn: () => null,
    requireRoleFn: () => (req, _res, next) => {
      req.userRole = 'owner';
      req.user = { email: 'owner@indopack.test' };
      next();
    },
  });

  const app = express();
  app.use(express.json());
  app.use('/api/work-orders', router);

  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  t.after(() => { srv.closeAllConnections?.(); return new Promise((r) => srv.close(r)); });
  const baseUrl = `http://127.0.0.1:${srv.address().port}/api/work-orders`;

  const rCreate = await fetch(baseUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      skuBahan: 'PP-16OZ',
      skuTutup: 'LID-95',
      skuHasil: 'SB-16OZ',
      namaHasil: 'Cup 16oz Sablon Kopi ABC',
      qtyRencana: 5000,
      jumlahWarna: 2,
      biayaTinta: 100000,
      jasaSablon: 150000,
      tanggal: '2026-11-22',
    }),
  });
  assert.equal(rCreate.status, 201);
  const wo = (await rCreate.json()).data;
  assert.equal(wo.mrpStatus, 'SIAP_CETAK');
  assert.equal(wo.reservasiBodyPcs, 5000);
  assert.equal(wo.reservasiTutupPcs, 5000);
  assert.equal(wo.estimasiTintaGram, 1200);
  assert.equal(db.products.get('PP-16OZ').stokReservasi, 6000);
  assert.equal(db.products.get('LID-95').stokReservasi, 5000);

  const rDone = await fetch(`${baseUrl}/${wo.id}/selesai`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ qtyJadi: 4900, qtyScrap: 100, tanggal: '2026-11-22' }),
  });
  assert.equal(rDone.status, 200);
  assert.equal(db.products.get('PP-16OZ').stock, 5000);
  assert.equal(db.products.get('PP-16OZ').stokReservasi, 1000);
  assert.equal(db.products.get('LID-95').stock, 3100);
  assert.equal(db.products.get('LID-95').stokReservasi, 0);
  assert.equal(db.products.get('SB-16OZ').stock, 4900);
  assert.equal(journals.length, 2);
});
