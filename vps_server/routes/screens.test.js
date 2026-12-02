import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { buatRouterScreens } from './screens.js';
import buktiKas from './buktiKas.js';

test('Customer Screens API: CRUD aset screen customer & potong 1 stok blank screen', async () => {
  const store = new Map();
  const movements = [];
  let products = [{ id: 'SCR-BLANK-T120', sku: 'SCR-T120', name: 'Screen T120 Polos', stock: 10 }];

  const router = buatRouterScreens({
    dbAllFn: (col) => (col === 'customer_screens' ? Array.from(store.values()) : []),
    dbGetFn: (col, id) => (col === 'customer_screens' ? store.get(id) || null : null),
    dbUpsertFn: (col, id, data) => {
      if (col === 'customer_screens') store.set(id, data);
      else if (col === 'stock_movements') movements.push(data);
    },
    dbDeleteFn: (col, id) => {
      if (col === 'customer_screens') store.delete(id);
    },
    readJsonFn: () => products,
    writeJsonFn: (_p, data) => {
      if (Array.isArray(data) && data[0]?.sku) products = data;
    },
    appendAuditFn: () => {},
    withLockFn: async (_k, fn) => fn(),
    requireRoleFn: () => (_req, _res, next) => next(),
  });

  const app = express();
  app.use(express.json());
  app.use((req, _res, next) => {
    req.user = { email: 'owner@indopacklestari.com' };
    next();
  });
  app.use('/screens', router);

  const server = app.listen(0, '127.0.0.1');
  try {
    await new Promise((resolve) => server.once('listening', resolve));
    const base = `http://127.0.0.1:${server.address().port}/screens`;

    const createRes = await fetch(base, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        customerId: 'CUST-1',
        customerName: 'Kopi Kenangan',
        namaLogo: 'Logo Kopi Kenangan 16oz',
        ukuranCup: '16 oz Oval',
        lokasiRak: 'Rak B2',
        blankScreenProductId: 'SCR-BLANK-T120',
      }),
    });
    assert.equal(createRes.status, 201);
    const created = await createRes.json();
    assert.equal(created.success, true);
    assert.equal(created.data.lokasiRak, 'Rak B2');
    assert.equal(created.data.statusKondisi, 'SIAP_PAKAI');
    assert.equal(created.blankDeducted.newStock, 9);
    assert.equal(products[0].stock, 9);

    const listRes = await fetch(`${base}?customerName=Kopi`);
    const listJson = await listRes.json();
    assert.equal(listJson.count, 1);

    const updRes = await fetch(`${base}/${encodeURIComponent(created.data.id)}`, {
      method: 'PUT',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ jumlahPakai: 3, statusKondisi: 'PERLU_REAFDRUK', lokasiRak: 'Rak B4' }),
    });
    const updJson = await updRes.json();
    assert.equal(updJson.data.jumlahPakai, 3);
    assert.equal(updJson.data.statusKondisi, 'PERLU_REAFDRUK');
    assert.equal(updJson.data.lokasiRak, 'Rak B4');

    const delRes = await fetch(`${base}/${encodeURIComponent(created.data.id)}`, { method: 'DELETE' });
    assert.equal(delRes.status, 200);
    assert.equal(store.size, 0);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});

test('Bukti Kas OCR regex fallback mengekstrak biayaAdmin BI-FAST Rp 2.500 secara otomatis', async () => {
  const app = express();
  app.use(express.json());
  app.use('/bukti-kas', buktiKas);
  const server = app.listen(0, '127.0.0.1');
  try {
    await new Promise((resolve) => server.once('listening', resolve));
    const url = `http://127.0.0.1:${server.address().port}/bukti-kas/ocr`;
    const res = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        docType: 'TRANSFER',
        hintText: 'Transfer BCA Rp 500.000 Biaya Admin: Rp 2.500 tanggal 2026-11-25',
      }),
    });
    const json = await res.json();
    assert.equal(json.success, true);
    assert.equal(json.data.nominal, 500000);
    assert.equal(json.data.biayaAdmin, 2500);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});
