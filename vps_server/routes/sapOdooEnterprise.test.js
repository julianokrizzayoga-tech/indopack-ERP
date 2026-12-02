import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { buatRouterWorkOrders } from './workOrders.js';
import { buatRouterQuotations } from './quotations.js';
import { buatRouterRekonsiliasi } from './rekonsiliasi.js';
import { buatRouterMaintenance } from './maintenance.js';

function createMemDb(seed = {}) {
  const cols = {
    products: new Map(Object.entries(seed.products || {})),
    workOrders: new Map(Object.entries(seed.workOrders || {})),
    quotations: new Map(Object.entries(seed.quotations || {})),
    invoices: new Map(Object.entries(seed.invoices || {})),
    transactions: new Map(Object.entries(seed.transactions || {})),
    hutangPiutang: new Map(Object.entries(seed.hutangPiutang || {})),
    rekonsiliasi: new Map(Object.entries(seed.rekonsiliasi || {})),
    maintenance: new Map(Object.entries(seed.maintenance || {})),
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

test('SAP/Odoo Enterprise Modules: Quotation chain, Multi-Location + QC lot, Bank Reconciliation + PPN, Maintenance OEE', async (t) => {
  const mem = createMemDb({
    products: {
      'PP-16OZ': { id: 'PP-16OZ', sku: 'PP-16OZ', name: 'Cup PP 16oz Polos', stock: 20000, stokReservasi: 0, costPrice: 210 },
      'SBL-16OZ': { id: 'SBL-16OZ', sku: 'SBL-16OZ', name: 'Cup PP 16oz Sablon Jadi', stock: 3000, stokReservasi: 0, costPrice: 310 },
    },
    transactions: {
      'TRX-1': { id: 'TRX-1', tanggal: '2026-11-22', tipe: 'MASUK', nominal: 3750000, rekening: '1102 Bank BCA', description: 'TRF Kopi Seduh', reconciled: false },
    },
    invoices: {
      'INV-100': { id: 'INV-100', nomorInvoice: 'IN/IPL/11/26/0100', customerName: 'Kopi Seduh', tanggal: '2026-11-20', dpp: 7500000, ppnPct: 11, ppnNominal: 825000, pkp: true, totalAmount: 8325000, jumlahBayar: 4575000, sisaTagihan: 3750000 },
    },
    hutangPiutang: {
      'HT-1': { id: 'HT-1', nomorRef: 'PO-PL-01', pihak: 'PT Plastik Jaya', tanggal: '2026-11-18', total: 5550000, sudahBayar: 0, sisa: 5550000, pkp: true, ppnMasukan: 550000, status: 'Belum Lunas' },
    },
  });

  const auditLogs = [];
  let currentRole = 'admin';
  const authStub = () => (req, _res, next) => {
    req.userRole = currentRole;
    req.user = { email: `${currentRole}@indopack.test` };
    next();
  };

  const app = express();
  app.use(express.json());
  app.use('/api/work-orders', buatRouterWorkOrders({ ...mem, appendAuditLogFn: (...a) => auditLogs.push(a), appendJournalFn: () => {}, isDateInLockedPeriodFn: () => null, requireRoleFn: authStub }));
  app.use('/api/quotations', buatRouterQuotations({ ...mem, appendAuditLogFn: (...a) => auditLogs.push(a), requireRoleFn: authStub }));
  app.use('/api/rekonsiliasi', buatRouterRekonsiliasi({ ...mem, appendAuditLogFn: (...a) => auditLogs.push(a), requireRoleFn: authStub }));
  app.use('/api/maintenance', buatRouterMaintenance({ ...mem, appendAuditLogFn: (...a) => auditLogs.push(a), requireRoleFn: authStub }));

  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  t.after(() => { srv.closeAllConnections?.(); return new Promise((r) => srv.close(r)); });
  const base = `http://127.0.0.1:${srv.address().port}/api`;

  // 1. Quotation Revision + Margin Guard + 1-Click Convert
  const rQ = await fetch(`${base}/quotations`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ customerName: 'Kopi Senja', sku: 'PP-16OZ', namaProduk: 'Cup 16oz Sablon 2 Warna', qty: 5000, hargaSatuan: 550, hppPerPcs: 500, minMarginPct: 15 }),
  });
  assert.equal(rQ.status, 201);
  const q1 = (await rQ.json()).data;
  assert.equal(q1.status, 'BUTUH_ACC_OWNER');

  // Admin cannot ACC below minMarginPct
  const rAccAdmin = await fetch(`${base}/quotations/${q1.id}/acc`, { method: 'POST' });
  assert.equal(rAccAdmin.status, 403);

  // Revise price upward -> margin becomes 20% -> DRAFT, owner ACC -> CONVERT to Invoice + WO
  const rRev = await fetch(`${base}/quotations/${q1.id}/revisi`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ hargaSatuan: 650, catatan: 'Revisi harga final' }),
  });
  const q2 = (await rRev.json()).data;
  assert.equal(q2.versi, 2);
  assert.equal(q2.revisions.length, 1);
  assert.equal(q2.status, 'DRAFT');

  currentRole = 'owner';
  const rConv = await fetch(`${base}/quotations/${q1.id}/convert`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ jumlahWarna: 2, mesin: 'Rotary #2' }) });
  assert.equal(rConv.status, 201);
  const convData = (await rConv.json()).data;
  assert.equal(convData.quotation.status, 'CONVERTED');
  assert.ok(convData.invoice.nomorInvoice);
  assert.equal(convData.workOrder.lokasiStok, 'WIP_SABLON');

  // 2. Work Order Multi-Location WIP + QC Root-Cause Analytics
  const rWo = await fetch(`${base}/work-orders`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ skuBahan: 'PP-16OZ', skuHasil: 'SBL-16OZ', namaHasil: 'Cup 16oz Kopi', qtyRencana: 2000, lotBahan: 'LOT-PL-2611', mesin: 'Rotary #1' }),
  });
  const wo = (await rWo.json()).data;
  assert.equal(wo.lokasiStok, 'WIP_SABLON');

  const rLok = await fetch(`${base}/work-orders/lokasi-stok`);
  const lokData = (await rLok.json()).data;
  assert.ok(lokData.summary.totalWipSablonPcs >= 2000);

  await fetch(`${base}/work-orders/${wo.id}/selesai`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ qtyJadi: 1920, qtyScrap: 80, qcRejectReasons: [{ alasan: 'Tinta Meleset', qty: 50 }, { alasan: 'Cup Penyok', qty: 30 }] }),
  });
  const rQc = await fetch(`${base}/work-orders/qc-analytics`);
  const qc = (await rQc.json()).data;
  assert.equal(qc.totalScrap, 80);
  assert.equal(qc.byReason[0].alasan, 'Tinta Meleset');
  assert.equal(qc.byLot[0].lotBahan, 'LOT-PL-2611');

  // 3. 2-Sided Bank Reconciliation + 409 Duplicate Ref + CoreTax PPN Summary
  const rKand = await fetch(`${base}/rekonsiliasi/kandidat`);
  const kand = (await rKand.json()).data;
  assert.equal(kand.mutasiBelumCocok[0].kandidat[0].id, 'INV-100');

  const rCocok = await fetch(`${base}/rekonsiliasi/cocokkan`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ transactionId: 'TRX-1', targetType: 'INVOICE', targetId: 'INV-100', referensiBank: 'BCA-REF-20261122-01' }),
  });
  assert.equal(rCocok.status, 200);
  assert.equal(mem.cols.invoices.get('INV-100').sisaTagihan, 0);

  const rDup = await fetch(`${base}/rekonsiliasi/cocokkan`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ transactionId: 'TRX-1', targetType: 'INVOICE', targetId: 'INV-100', referensiBank: 'BCA-REF-20261122-01' }),
  });
  assert.equal(rDup.status, 409);

  const rPpn = await fetch(`${base}/rekonsiliasi/ppn-summary`);
  const ppn = (await rPpn.json()).data;
  assert.equal(ppn.totalPpnKeluaran, 825000);
  assert.equal(ppn.totalPpnMasukan, 550000);
  assert.equal(ppn.ppnKurangLebihBayar, 275000);
  assert.equal(ppn.statusSpt, 'KURANG_BAYAR');

  // 4. Maintenance & Rotary OEE
  const rDt = await fetch(`${base}/maintenance/downtime`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ mesin: 'Rotary #1', durasiMenit: 120, alasan: 'Ganti karet rakel' }),
  });
  assert.equal(rDt.status, 201);
  const rSv = await fetch(`${base}/maintenance/servis`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ mesin: 'Rotary #1', jenisServis: 'Servis Roller Rutin', biaya: 350000, jadwalBerikutnya: '2026-12-22' }),
  });
  assert.equal(rSv.status, 201);
  const rMnt = await fetch(`${base}/maintenance`);
  const mnt = (await rMnt.json()).data;
  const r1 = mnt.oeeByMesin.find((m) => m.mesin === 'Rotary #1');
  assert.equal(r1.totalDowntimeMenit, 120);
  assert.ok(r1.availabilityPct > 98 && r1.availabilityPct < 100);
  assert.ok(auditLogs.length >= 4);
});
