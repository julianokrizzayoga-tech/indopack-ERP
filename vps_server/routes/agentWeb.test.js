import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import express from 'express';
import { buatRouterAgentWeb } from './agentWeb.js';

function createTestServer({ role = 'owner', aiClient = null } = {}) {
  const dbMem = {
    products: [
      { kodeBarang: 'CUP-16-PP', namaBarang: 'Cup PP 16oz Oval', kategori: 'BODY', stockQty: 42000, reorderPoint: 5000, costPrice: 250 },
      { kodeBarang: 'LID-95-FLT', namaBarang: 'Flat Lid 95mm', kategori: 'TUTUP', stockQty: 4000, reorderPoint: 5000, costPrice: 120 },
    ],
    invoices: [
      { id: 'INV-1', nomorInvoice: 'INV-2026-101', customerName: 'Kopi Kenangan', sisaTagihan: 8500000, jatuhTempo: '2026-11-30' },
    ],
    transactions: [
      { id: 'TRX-1', tipe: 'MASUK', nominal: 12000000 },
      { id: 'TRX-2', tipe: 'KELUAR', nominal: 3500000 },
    ],
    workOrders: [
      { id: 'WO-1101', customer: 'Kopi Kenangan', namaBarang: 'Cup PP 16oz', operator: 'Agus', qtyRencana: 10000, qtyJadi: 9900, qtyReject: 100, tepatWaktu: true },
    ],
    suratJalan: [
      { id: 'SJ-1', nomorSuratJalan: 'SJ/2026/11/01', ekspedisi: 'JNE Trucking (JTR)', noResi: 'JTR8812', platNomor: 'B 9123 KXZ', status: 'DALAM_PENGIRIMAN' },
    ],
    gaji: [],
  };

  const app = express();
  app.use(express.json());
  app.use((req, _res, next) => {
    req.userRole = role;
    req.user = { role };
    next();
  });
  app.use('/api/agent', buatRouterAgentWeb({ dbAll: (col) => dbMem[col] || [], env: {}, aiClient }));

  const server = http.createServer(app);
  return { server };
}

test('Asisten Admin (/api/agent/chat) memblokir role Operator dengan HTTP 403', async (t) => {
  const { server } = createTestServer({ role: 'operator' });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(() => server.close());
  const port = server.address().port;

  const r = await fetch(`http://127.0.0.1:${port}/api/agent/chat`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ message: 'Ringkasan finansial hari ini', role: 'Owner' }),
  });
  assert.equal(r.status, 403);
  const body = await r.json();
  assert.equal(body.success, false);
  assert.match(body.error, /403/);
});

test('Asisten Admin (/api/agent/chat) Admin/Owner mengembalikan data riil ERP, ketimpangan Body vs Tutup, WA note & performa karyawan', async (t) => {
  const { server } = createTestServer({ role: 'admin' });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(() => server.close());
  const port = server.address().port;

  const post = async (message) => {
    const r = await fetch(`http://127.0.0.1:${port}/api/agent/chat`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ message }),
    });
    return { status: r.status, body: await r.json() };
  };

  const s1 = await post('Cek ketimpangan body vs tutup');
  assert.equal(s1.status, 200);
  assert.equal(s1.body.data.tool, 'getStockSummary');
  assert.match(s1.body.data.content, /38\.000 pcs/);
  assert.equal(s1.body.data.actionCards[0].type, 'APPROVAL_GATE');

  const s2 = await post('Format note WA jadwal sablon');
  assert.equal(s2.status, 200);
  assert.equal(s2.body.data.tool, 'formatWhatsAppScheduleNote');
  assert.equal(s2.body.data.actionCards[0].type, 'COPY');
  assert.match(s2.body.data.actionCards[0].copyText, /JADWAL SABLON ROTARY/);

  const s3 = await post('Performa karyawan shift');
  assert.equal(s3.status, 200);
  assert.equal(s3.body.data.tool, 'getEmployeePerformanceSummary');
  assert.equal(s3.body.data.rows[0].operator, 'Agus');
  assert.equal(s3.body.data.rows[0].qcYieldPct, 99);

  const s4 = await post('Ringkasan bisnis hari ini');
  assert.equal(s4.status, 200);
  assert.equal(s4.body.data.tool, 'getBusinessSummary');
  assert.match(s4.body.data.content, /8\.500\.000/);

  const s5 = await post('Buatin penawaran Kafe Senja 5000 cup 14oz @350');
  assert.equal(s5.status, 200);
  assert.equal(s5.body.data.tool, 'createDraftInvoice');
  assert.equal(s5.body.data.draft.subtotal, 1750000);
  assert.equal(s5.body.data.actionCards[0].type, 'APPROVAL_GATE');

  const s6 = await post('Ide strategi sosmed IG untuk cup 16oz bulan depan');
  assert.equal(s6.status, 200);
  assert.equal(s6.body.data.tool, 'tanyaAiBebasFallback');
  assert.equal(s6.body.data.requiresAiKey, true);

  const s7 = await post('Segmentasi RFM pelanggan');
  assert.equal(s7.status, 200);
  assert.equal(s7.body.data.tool, 'analisisRfmCustomer');
  assert.equal(s7.body.data.rfm.totalCustomer, 1);
});

test('Asisten Admin (/api/agent/chat) mendukung diskusi bebas tanyaAiBebas saat AI Key aktif', async (t) => {
  const { server } = createTestServer({
    role: 'owner',
    aiClient: {
      async tanyaAiBebas({ ringkasanErp }) {
        return `Rekomendasi berbasis ${ringkasanErp.skuTerdaftar} SKU: dorong kampanye bundling di IG Reels.`;
      },
    },
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(() => server.close());
  const port = server.address().port;

  const r = await fetch(`http://127.0.0.1:${port}/api/agent/chat`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ message: 'Bikin strategi konten IG bulan ini' }),
  });
  assert.equal(r.status, 200);
  const body = await r.json();
  assert.equal(body.data.tool, 'tanyaAiBebas');
  assert.equal(body.data.freeForm, true);
  assert.match(body.data.content, /2 SKU/);
  assert.equal(/[\*`#]/.test(body.data.content), false, 'Output Agent wajib 0 simbol *, backtick, atau #');
});

test('Asisten Admin: Rekonsiliasi Cashflow, Mutasi Bank Biaya Admin, Receipt OCR & 0 simbol markdown', async (t) => {
  const { server } = createTestServer({ role: 'owner' });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(() => server.close());
  const port = server.address().port;

  // 1. Rekonsiliasi Cashflow vs saldo rekening koran
  const r1 = await fetch(`http://127.0.0.1:${port}/api/agent/chat`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ message: 'Rekonsiliasi saldo rekening koran Rp 20.000.000' }),
  });
  assert.equal(r1.status, 200);
  const b1 = await r1.json();
  assert.equal(b1.data.tool, 'reconcileCashflow');
  assert.equal(/[\*`#]/.test(b1.data.content), false);
  assert.match(b1.data.content, /Rp 20\.000\.000/);

  // 2. Upload Mutasi Bank CSV dengan baris BIAYA ADM tanpa tanggal (Step 1 Preview)
  const csvSample = [
    'Tanggal,Keterangan,Debit,Kredit',
    '2026-11-24,TRSF E-BANKING CR KOPI KENANGAN,0,5000000',
    ',BIAYA ADM BULANAN BCA,27500,0',
  ].join('\n');
  const r2 = await fetch(`http://127.0.0.1:${port}/api/agent/upload`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      fileName: 'mutasi_bca_nov.csv',
      mimeType: 'text/csv',
      base64: Buffer.from(csvSample, 'utf8').toString('base64'),
    }),
  });
  assert.equal(r2.status, 200);
  const b2 = await r2.json();
  assert.equal(b2.data.tool, 'agentBankMutasiPreview');
  assert.equal(b2.data.summary.newCount, 2);
  assert.equal(b2.data.summary.adminFeeCount, 1);
  assert.equal(b2.data.summary.totalKredit, 5000000);
  assert.equal(b2.data.summary.totalDebit, 27500);
  assert.ok(b2.data.confirmToken);
  assert.equal(/[\*`#]/.test(b2.data.content), false);

  // 3. Upload Foto Bukti Transfer OCR (Step 1 Preview)
  const r3 = await fetch(`http://127.0.0.1:${port}/api/agent/upload`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      fileName: 'bukti_tf_bca.jpg',
      mimeType: 'image/jpeg',
      base64: Buffer.from('fake-jpeg-bytes').toString('base64'),
      caption: 'Pelunasan invoice BCA Rp 1.500.000 tanggal 2026-11-25',
    }),
  });
  assert.equal(r3.status, 200);
  const b3 = await r3.json();
  assert.equal(b3.data.tool, 'agentReceiptOcrPreview');
  assert.equal(b3.data.extracted.nominal, 1500000);
  assert.equal(b3.data.extracted.bank, '1102 Bank BCA');
  assert.ok(b3.data.confirmToken);
  assert.equal(/[\*`#]/.test(b3.data.content), false);
});
