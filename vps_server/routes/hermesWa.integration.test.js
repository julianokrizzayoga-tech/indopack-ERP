import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { createHmac } from 'node:crypto';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { HermesStore } from '../db/hermesStore.js';
import { buatLayananHermes, buatRouterHermesWa } from './hermesWa.js';

const APP_SECRET = 'meta-app-secret-loopback-staging';
const VERIFY_TOKEN = 'meta-verify-token-loopback-staging';
const INTERNAL_TOKEN = 'hermes-internal-loopback-staging';
const internalHeaders = { 'Content-Type': 'application/json', Authorization: `Bearer ${INTERNAL_TOKEN}` };
const STAFF_MAP = {
  '628111111111': { staffId: 'STF-OWNER', name: 'Owner Staging', role: 'owner', aktif: true },
  '628222222222': { staffId: 'STF-ADMIN', name: 'Admin Staging', role: 'admin', aktif: true },
};

function sign(rawBody) {
  return 'sha256=' + createHmac('sha256', APP_SECRET).update(rawBody).digest('hex');
}

async function startServer({ dbPath, sumberData, pemesanKurir, cekStatusProvider, nineRouterClient }) {
  const store = new HermesStore(dbPath);
  const layanan = buatLayananHermes({
    env: {
      NODE_ENV: 'test',
      META_WA_APP_SECRET: APP_SECRET,
      META_WA_VERIFY_TOKEN: VERIFY_TOKEN,
      HERMES_INTERNAL_TOKEN: INTERNAL_TOKEN,
      NINE_ROUTER_URL: 'https://9router.staging.invalid',
      NINE_ROUTER_MODEL: 'cloud-model-staging',
      HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP),
    },
    store,
    sumberData,
    pemesanKurir,
    cekStatusProvider,
    nineRouterClient,
  });

  const app = express();
  app.use(express.json({
    verify: (req, _res, buf) => {
      req.rawBody = buf;
    },
  }));
  app.use('/api/hermes-wa', buatRouterHermesWa(layanan));

  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const { port } = server.address();
  return {
    baseUrl: `http://127.0.0.1:${port}/api/hermes-wa`,
    store,
    layanan,
    close: async () => {
      server.closeAllConnections?.();
      await new Promise((r) => server.close(r));
      store.close();
    },
  };
}

test('Hermes loopback HTTP: Meta webhook signature, 9Router mock, dedup pesan lintas restart, worker pickup tepat waktu, dan rekonsiliasi respons hilang', async (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), 'indopack-hermes-it-'));
  let activeServer;
  t.after(async () => {
    await activeServer?.close();
    rmSync(dir, { recursive: true, force: true });
  });
  const dbPath = path.join(dir, 'hermes_staging.db');

  const sumberData = {
    products: [
      { sku: 'PP-16OZ', nama: 'Cup PP Inject 16 oz', stokFisik: 11400, stokReservasi: 3000, minStok: 5000 },
    ],
    repeatEstimates: [{ customer: 'Kopi ABC', estimasiTanggal: '2026-11-25', intervalHari: 14 }],
    purchaseOrders: [{ nomorPo: 'PO/IPL/2611/001', supplier: 'CV Plastik Jaya', status: 'Dikirim Supplier' }],
    suratJalan: [
      { id: 'SJ-KOPI-ABC', nomorSuratJalan: 'SJ/IPL/2611/010', customer: 'Kopi ABC', status: 'SIAP_KIRIM', orderId: null, resi: null },
    ],
  };

  // Mock provider BiteShip dengan simulasi respons hilang pada percobaan pertama
  const providerOrders = new Map();
  let createCalls = 0;
  let simulateLostResponse = true;
  let nineRouterCalls = 0;
  let providerStarted;
  let releaseProvider;
  const started = new Promise((resolve) => { providerStarted = resolve; });
  const resume = new Promise((resolve) => { releaseProvider = resolve; });

  const pemesanKurir = async ({ bookingKey, suratJalanId, kurir, layanan }) => {
    createCalls++;
    if (createCalls === 1) {
      providerStarted();
      await resume;
    }
    const order = { orderId: `ORD-BS-${createCalls}`, waybill: `RESI-BS-${suratJalanId}-01`, kurir, layanan };
    providerOrders.set(bookingKey, order);
    if (simulateLostResponse) {
      simulateLostResponse = false;
      throw new Error('Simulasi timeout jaringan sesudah provider membuat order');
    }
    return order;
  };
  const cekStatusProvider = async (bookingKey) => providerOrders.get(bookingKey) ?? null;
  const nineRouterClient = async ({ text }) => {
    nineRouterCalls++;
    if (/16 oz/i.test(text)) return { tool: 'stok', params: { query: '16 oz' } };
    return null;
  };

  // ── 1. Server instance 1 (loopback HTTP nyata) ──
  const srv1 = await startServer({ dbPath, sumberData, pemesanKurir, cekStatusProvider, nineRouterClient });
  activeServer = srv1;
  const unauthorized = await fetch(`${srv1.baseUrl}/tool`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone: '628111111111', tool: 'stok' }),
  });
  assert.equal(unauthorized.status, 401);

  // GET verify challenge valid & invalid
  const chOk = await fetch(`${srv1.baseUrl}/webhook?hub.mode=subscribe&hub.verify_token=${VERIFY_TOKEN}&hub.challenge=CHALLENGE-123`);
  assert.equal(chOk.status, 200);
  assert.equal(await chOk.text(), 'CHALLENGE-123');
  const chBad = await fetch(`${srv1.baseUrl}/webhook?hub.mode=subscribe&hub.verify_token=salah&hub.challenge=X`);
  assert.equal(chBad.status, 403);

  // POST webhook signature salah -> 403
  const waBody = JSON.stringify({
    entry: [{ changes: [{ value: { messages: [{ id: 'WAMID-STOK-1', from: '628222222222', text: { body: 'Cek stok 16 oz' } }] } }] }],
  });
  const badSig = await fetch(`${srv1.baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Hub-Signature-256': 'sha256=deadbeef' },
    body: waBody,
  });
  assert.equal(badSig.status, 403);

  // POST webhook signature valid + staf terdaftar -> 9Router mock dipanggil & mengembalikan stok tersedia 8400
  const okWa = await fetch(`${srv1.baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Hub-Signature-256': sign(waBody) },
    body: waBody,
  });
  assert.equal(okWa.status, 200);
  const okWaJson = await okWa.json();
  assert.equal(okWaJson.data.toolResult.items[0].tersedia, 8400);
  assert.equal(nineRouterCalls, 1);

  // Jadwalkan pickup untuk masa depan: T = 2026-11-25T14:00:00+07:00
  const jadwalIso = '2026-11-25T14:00:00+07:00';
  const jadwalMs = Date.parse(jadwalIso);
  const tSebelum = jadwalMs - 60 * 60 * 1000; // 1 jam sebelumnya

  const draftResp = await fetch(`${srv1.baseUrl}/draft`, {
    method: 'POST',
    headers: internalHeaders,
    body: JSON.stringify({
      phone: '628222222222',
      jenis: 'booking_pickup',
      nowMs: tSebelum,
      payload: {
        suratJalanId: 'SJ-KOPI-ABC',
        kurir: 'lalamove',
        layanan: 'van',
        batasOngkir: 150000,
        ongkirAktual: 130000,
        jadwalIso,
        modeJadwal: 'target_penjemputan',
      },
    }),
  });
  assert.equal(draftResp.status, 201);
  const { data: draf } = await draftResp.json();

  const confResp = await fetch(`${srv1.baseUrl}/confirm`, {
    method: 'POST',
    headers: internalHeaders,
    body: JSON.stringify({
      phone: '628222222222',
      draftId: draf.draftId,
      kodeKonfirmasi: draf.kodeKonfirmasi,
      messageId: 'WAMID-CONF-PICKUP-1',
      nowMs: tSebelum + 1000,
    }),
  });
  assert.equal(confResp.status, 200);
  const { data: confData } = await confResp.json();
  assert.equal(confData.status, 'SCHEDULED');
  assert.equal(createCalls, 0); // Belum jatuh tempo!

  // Worker jalan 10 menit sebelum jadwal -> WAJIB 0 booking (tidak booking sebelum waktunya)
  const tickEarly = await fetch(`${srv1.baseUrl}/pickup-jobs/tick`, {
    method: 'POST',
    headers: internalHeaders,
    body: JSON.stringify({ nowMs: jadwalMs - 10 * 60 * 1000 }),
  });
  assert.equal(tickEarly.status, 200);
  assert.equal((await tickEarly.json()).data.length, 0);
  assert.equal(createCalls, 0);

  // Worker 1 jalan tepat pada jadwal -> provider sukses membuat order, tapi respons jaringan hilang!
  const otherWorker = await startServer({ dbPath, sumberData, pemesanKurir, cekStatusProvider, nineRouterClient });
  const tickPending = fetch(`${srv1.baseUrl}/pickup-jobs/tick`, {
    method: 'POST',
    headers: internalHeaders,
    body: JSON.stringify({ nowMs: jadwalMs }),
  });
  try {
    await Promise.race([started, tickPending]);
    const concurrent = await fetch(`${otherWorker.baseUrl}/pickup-jobs/tick`, {
      method: 'POST',
      headers: internalHeaders,
      body: JSON.stringify({ nowMs: jadwalMs }),
    });
    assert.equal(concurrent.status, 200);
    assert.deepEqual((await concurrent.json()).data, []);
    assert.equal(createCalls, 1);
  } finally {
    releaseProvider();
    await otherWorker.close();
  }
  const tickDue1 = await tickPending;
  assert.equal(tickDue1.status, 200);
  const tickDue1Json = await tickDue1.json();
  assert.equal(tickDue1Json.data[0].status, 'BOOKING_IN_PROGRESS');
  assert.equal(createCalls, 1);

  // Tutup server 1 (simulasi crash / restart VPS)
  await srv1.close();
  activeServer = undefined;

  // ── 2. Server instance 2 / Worker 2 setelah restart pada SQLite yang sama ──
  const srv2 = await startServer({ dbPath, sumberData, pemesanKurir, cekStatusProvider, nineRouterClient });
  activeServer = srv2;

  // Dedup pesan webhook lintas restart: replay WAMID-STOK-1 harus terdeteksi duplikat (9Router tidak dipanggil lagi)
  const replayWa = await fetch(`${srv2.baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Hub-Signature-256': sign(waBody) },
    body: waBody,
  });
  assert.equal(replayWa.status, 200);
  assert.equal((await replayWa.json()).data.duplicate, true);
  assert.equal(nineRouterCalls, 1);

  // Worker 2 jalan 1 menit kemudian -> rekonsiliasi ke provider tanpa membuat order kedua!
  const tickRecover = await fetch(`${srv2.baseUrl}/pickup-jobs/tick`, {
    method: 'POST',
    headers: internalHeaders,
    body: JSON.stringify({ nowMs: jadwalMs + 60 * 1000 }),
  });
  assert.equal(tickRecover.status, 200);
  const tickRecoverJson = await tickRecover.json();
  assert.equal(tickRecoverJson.data[0].status, 'BOOKED');
  assert.equal(tickRecoverJson.data[0].reconciled, true);
  assert.equal(tickRecoverJson.data[0].resi, 'RESI-BS-SJ-KOPI-ABC-01');
  assert.equal(createCalls, 1); // Tetap 1 order di provider!

  // Cek state Surat Jalan persisten terbaca melalui tool baca surat_jalan setelah restart
  const sjTool = await fetch(`${srv2.baseUrl}/tool`, {
    method: 'POST',
    headers: internalHeaders,
    body: JSON.stringify({ phone: '628111111111', tool: 'surat_jalan' }),
  });
  assert.equal(sjTool.status, 200);
  const sjJson = await sjTool.json();
  assert.equal(sjJson.data.items[0].resi, 'RESI-BS-SJ-KOPI-ABC-01');
  assert.equal(sjJson.data.items[0].status, 'DIJADWALKAN');
});
