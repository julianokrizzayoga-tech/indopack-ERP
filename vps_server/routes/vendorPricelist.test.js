import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { buatRouterPurchaseOrders } from './purchaseOrders.js';

function createMemDb(seed = {}) {
  const cols = {
    suppliers: new Map(Object.entries(seed.suppliers || {})),
    products: new Map(Object.entries(seed.products || {})),
    purchaseOrders: new Map(Object.entries(seed.purchaseOrders || {})),
    poReceipts: new Map(Object.entries(seed.poReceipts || {})),
    poDocuments: new Map(Object.entries(seed.poDocuments || {})),
    hutangPiutang: new Map(Object.entries(seed.hutangPiutang || {})),
    kv: new Map(Object.entries(seed.kv || {})),
  };
  return {
    cols,
    dbAllFn: (col) => Array.from((cols[col] || new Map()).values()),
    dbGetFn: (col, id) => cols[col]?.get(id) || null,
    dbUpsertFn: (col, id, obj) => {
      if (!cols[col]) cols[col] = new Map();
      cols[col].set(id, { ...obj });
    },
  };
}

test('Odoo Vendor Pricelist & Multi-Category Supplier -> Multi-SKU PO Auto-Upsert -> Compare Suppliers', async (t) => {
  const mem = createMemDb({
    products: {
      'P-PP-16': { id: 'P-PP-16', sku: 'CUP-PP-16OZ', name: 'Cup PP 16oz Polos', stock: 5000, costPrice: 260 },
      'P-PET-14': { id: 'P-PET-14', sku: 'CUP-PET-14OZ', name: 'Cup PET 14oz Bening', stock: 2000, costPrice: 430 },
      'P-LID-92': { id: 'P-LID-92', sku: 'LID-FLAT-92', name: 'Tutup Datar PET 92mm', stock: 8000, costPrice: 105 },
      'P-DUS-500': { id: 'P-DUS-500', sku: 'DUS-500', name: 'Kardus Packing Isi 500', stock: 100, costPrice: 6500 },
    },
  });

  const app = express();
  app.use(express.json());
  app.use((req, _res, next) => {
    req.userRole = 'admin';
    req.user = { email: 'admin@indopack.test' };
    next();
  });
  app.use(
    '/api/purchase-orders',
    buatRouterPurchaseOrders({
      ...mem,
      appendAuditLogFn: () => {},
      appendJournalFn: () => {},
      isDateInLockedPeriodFn: () => null,
      requireRoleFn: () => (_req, _res, next) => next(),
    })
  );

  const srv = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  t.after(() => {
    srv.closeAllConnections?.();
    return new Promise((resolve) => srv.close(resolve));
  });
  const base = `http://127.0.0.1:${srv.address().port}/api/purchase-orders`;

  // 1. Create 1 Supplier with 3 supply categories + 3 SKUs in Vendor Pricelist
  const supRes = await fetch(`${base}/suppliers`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'PT Sumber Kemasan Multi',
      phone: '081234567890',
      terminDefault: 'tempo14',
      leadTimeDays: 4,
      supplyCategories: ['Cup PP', 'Cup PET', 'Tutup / Lid'],
      pricelist: [
        { productId: 'P-PP-16', sku: 'CUP-PP-16OZ', namaBarang: 'Cup PP 16oz Polos', hargaBeli: 245, moq: 2000, leadTimeHari: 3 },
        { productId: 'P-PET-14', sku: 'CUP-PET-14OZ', namaBarang: 'Cup PET 14oz Bening', hargaBeli: 410, moq: 1000, leadTimeHari: 4 },
        { productId: 'P-LID-92', sku: 'LID-FLAT-92', namaBarang: 'Tutup Datar PET 92mm', hargaBeli: 95, moq: 5000, leadTimeHari: 2 },
      ],
    }),
  });
  assert.equal(supRes.status, 201);
  const supJson = await supRes.json();
  assert.equal(supJson.success, true);
  assert.deepEqual(supJson.data.supplyCategories, ['Cup PP', 'Cup PET', 'Tutup / Lid']);
  assert.equal(supJson.data.pricelist.length, 3);

  // 2. Verify GET /suppliers & GET /suppliers/:name return categories & pricelist
  const listRes = await fetch(`${base}/suppliers`);
  const listJson = await listRes.json();
  assert.equal(listJson.success, true);
  const listedSup = listJson.data.find((s) => s.name === 'PT Sumber Kemasan Multi');
  assert.ok(listedSup);
  assert.deepEqual(listedSup.supplyCategories, ['Cup PP', 'Cup PET', 'Tutup / Lid']);
  assert.equal(listedSup.pricelist.length, 3);
  assert.equal(listedSup.skuCount, 3);

  // 3. Create 1 Multi-SKU PO with the 3 pricelist SKUs + 1 new SKU outside initial pricelist
  const poRes = await fetch(base, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      noPo: 'PO-MULTI-001',
      supplier: 'PT Sumber Kemasan Multi',
      tanggal: '2026-11-26',
      ongkirTotal: 50000,
      items: [
        { productId: 'P-PP-16', sku: 'CUP-PP-16OZ', nama: 'Cup PP 16oz Polos', qtyPesan: 3000, hargaPo: 245 },
        { productId: 'P-PET-14', sku: 'CUP-PET-14OZ', nama: 'Cup PET 14oz Bening', qtyPesan: 2000, hargaPo: 410 },
        { productId: 'P-LID-92', sku: 'LID-FLAT-92', nama: 'Tutup Datar PET 92mm', qtyPesan: 5000, hargaPo: 95 },
        { productId: 'P-DUS-500', sku: 'DUS-500', nama: 'Kardus Packing Isi 500', qtyPesan: 50, hargaPo: 6400 },
      ],
    }),
  });
  assert.equal(poRes.status, 201);
  const poJson = await poRes.json();
  assert.equal(poJson.data.items.length, 4);
  assert.equal(poJson.data.totalEstimasi, 3000 * 245 + 2000 * 410 + 5000 * 95 + 50 * 6400 + 50000);

  // 4. Verify DUS-500 was auto-upserted into supplier Vendor Pricelist while keeping original 3 MOQs intact
  const detailRes = await fetch(`${base}/suppliers/${encodeURIComponent('PT Sumber Kemasan Multi')}`);
  const detailJson = await detailRes.json();
  assert.equal(detailJson.data.supplier.pricelist.length, 4);
  const ppEntry = detailJson.data.supplier.pricelist.find((p) => p.sku === 'CUP-PP-16OZ');
  const dusEntry = detailJson.data.supplier.pricelist.find((p) => p.sku === 'DUS-500');
  assert.equal(ppEntry.moq, 2000);
  assert.equal(ppEntry.hargaBeli, 245);
  assert.equal(dusEntry.hargaBeli, 6400);

  // 5. Add 2nd competitor supplier and verify GET /compare-suppliers sorts ascending
  await fetch(`${base}/suppliers`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      name: 'CV Cup Hemat',
      supplyCategories: ['Cup PP'],
      pricelist: [{ productId: 'P-PP-16', sku: 'CUP-PP-16OZ', namaBarang: 'Cup PP 16oz Polos', hargaBeli: 230, moq: 5000 }],
    }),
  });

  const cmpRes = await fetch(`${base}/compare-suppliers?sku=CUP-PP-16OZ`);
  const cmpJson = await cmpRes.json();
  assert.equal(cmpJson.success, true);
  assert.equal(cmpJson.data.length, 2);
  assert.equal(cmpJson.data[0].supplier, 'CV Cup Hemat');
  assert.equal(cmpJson.data[0].hargaBersihPerPcs, 230);
  assert.equal(cmpJson.data[1].supplier, 'PT Sumber Kemasan Multi');
  assert.equal(cmpJson.data[1].hargaBersihPerPcs, 245);
});
