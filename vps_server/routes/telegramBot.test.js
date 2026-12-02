import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { HermesStore } from '../db/hermesStore.js';
import { buatLayananHermes } from './hermesWa.js';
import { buatRouterTelegram, tombolKonfirmasiTelegram, kirimDigestPagi, kirimDigestSore, notifikasiRealtimeCod } from './telegramBot.js';

const STAFF_MAP = {
  '628528107178': { staffId: 'STF-OWNER', name: 'Owner Indopack', role: 'owner', aktif: true },
};
const TG_STAFF_MAP = {
  '9001001': { phone: '628528107178', staffId: 'STF-OWNER', role: 'owner', aktif: true },
};

test('Telegram produksi mengarahkan pencatatan kasbon ke modul Gaji tanpa menulis', async (t) => {
  const app = express();
  app.use(express.json());
  const writes = [];
  const sent = [];
  app.use(buatRouterTelegram({
    env: {
      NODE_ENV: 'production',
      TELEGRAM_WEBHOOK_SECRET: 'secret-uji',
      TELEGRAM_STAFF_MAP_JSON: JSON.stringify(TG_STAFF_MAP),
    },
    layananHermes: { store: { klaimPesan: () => true } },
    dbAll: () => [],
    dbGet: () => null,
    dbUpsert: (...args) => writes.push(args),
    kirimPesanTelegram: (message) => sent.push(message),
  }));
  const server = await new Promise((resolve) => {
    const listener = app.listen(0, '127.0.0.1', () => resolve(listener));
  });
  t.after(() => new Promise((resolve) => server.close(resolve)));
  const response = await fetch(`http://127.0.0.1:${server.address().port}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'secret-uji' },
    body: JSON.stringify({
      message: { chat: { id: 9001001, type: 'private' }, from: { id: 9001001 }, text: 'kasbon budi 500rb' },
    }),
  });
  assert.equal(response.status, 409);
  assert.equal(writes.length, 0);
  assert.match(sent.at(-1).text, /modul Gaji/);
});

test('Telegram Bot staging: allowlist chat_id, piutang + hutang jatuh tempo, tracking BiteShip, triage mutasi bank, dan tombol konfirmasi inline', async (t) => {
  const store = new HermesStore(':memory:');
  t.after(() => store.close());

  const sumberData = {
    products: [{ sku: 'PP-16OZ', nama: 'Cup PP Inject 16 oz', stokFisik: 5000, stokReservasi: 1000, minStok: 6000 }],
    invoices: [
      { nomorInvoice: 'IN/IPL/11/26/23482', customer: 'Kopi ABC', telepon: '628123456789', sisaTagihan: 3250000, jatuhTempo: '2026-11-21' },
    ],
    hutangSupplier: [
      { id: 'HTG-1', supplier: 'CV Plastik Jaya', nomorFaktur: 'FK-PJ-09', sisa: 4500000, jatuhTempo: '2026-11-21', rekeningSupplier: 'BCA 1234567890' },
    ],
    suratJalan: [
      { id: 'SJ-23482', nomorInvoice: 'IN/IPL/11/26/23482', nomorSuratJalan: 'SJ/IPL/11/26/020', customer: 'Kopi ABC', status: 'DIKIRIM', resi: 'BS-RESI-23482' },
    ],
    trackingByResi: {
      'BS-RESI-23482': { status: 'DALAM_PERJALANAN', posisiTerakhir: 'Hub Tangerang Selatan (Kurir menuju lokasi)', eta: '2026-11-20 15:30 WIB' },
    },
    purchaseOrders: [],
    repeatEstimates: [],
  };

  const layanan = buatLayananHermes({
    env: { NODE_ENV: 'test', HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP) },
    store,
    sumberData,
  });

  const sent = [];
  const app = express();
  app.use(express.json());
  app.use('/api/telegram', buatRouterTelegram({
    layananHermes: layanan,
    env: {
      TELEGRAM_WEBHOOK_SECRET: 'tg-secret-staging',
      TELEGRAM_STAFF_MAP_JSON: JSON.stringify(TG_STAFF_MAP),
    },
    kirimPesanTelegram: async (p) => {
      sent.push(p);
      return { ok: true };
    },
  }));

  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  t.after(() => {
    server.closeAllConnections?.();
    return new Promise((r) => server.close(r));
  });
  const baseUrl = `http://127.0.0.1:${server.address().port}/api/telegram`;

  // 1. Secret token salah & chat_id luar allowlist ditolak 403
  const badSec = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'salah' },
    body: JSON.stringify({ update_id: 1, message: { chat: { id: 9001001 }, text: 'cek piutang' } }),
  });
  assert.equal(badSec.status, 403);

  const badChat = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({ update_id: 2, message: { chat: { id: 999999 }, text: 'cek piutang' } }),
  });
  assert.equal(badChat.status, 403);
  const mismatchedSender = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({
      callback_query: { from: { id: 999999 }, message: { chat: { type: 'private', id: 9001001 } } },
    }),
  });
  assert.equal(mismatchedSender.status, 403);
  t.after(() => {
    assert.ok(sent.length > 0);
    for (const response of sent) {
      assert.doesNotMatch(response.text ?? '', /[*`#]/);
      assert.doesNotMatch(response.caption ?? '', /[*`#]/);
    }
  });

  // 2. Pengingat piutang jatuh tempo (termasuk nama PDF + link WA siap kirim) & hutang supplier
  const rPiutang = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({ update_id: 3, message: { chat: { id: 9001001 }, text: 'Cek piutang jatuh tempo' } }),
  });
  assert.equal(rPiutang.status, 200);
  const jPiutang = await rPiutang.json();
  assert.equal(jPiutang.data.items[0].nomorInvoice, 'IN/IPL/11/26/23482');
  assert.match(jPiutang.data.items[0].pdfLampiran, /\.pdf$/);
  assert.match(jPiutang.data.items[0].waLinkSiapKirim, /^https:\/\/wa\.me\/628123456789/);

  const rHutang = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({ update_id: 4, message: { chat: { id: 9001001 }, text: 'Cek hutang supplier' } }),
  });
  assert.equal(rHutang.status, 200);
  assert.equal((await rHutang.json()).data.items[0].supplier, 'CV Plastik Jaya');

  // 3. Tracking order IN/IPL/11/26/23482 & daftar invoice dalam perjalanan
  const rTrack = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({ update_id: 5, message: { chat: { id: 9001001 }, text: 'Order 23482 udah sampai mana?' } }),
  });
  assert.equal(rTrack.status, 200);
  const jTrack = await rTrack.json();
  assert.equal(jTrack.data.found, true);
  assert.equal(jTrack.data.resi, 'BS-RESI-23482');
  assert.match(jTrack.data.posisiTerakhir, /Hub Tangerang Selatan/);

  const rJalan = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({ update_id: 6, message: { chat: { id: 9001001 }, text: 'Invoice mana aja yang sedang dalam perjalanan?' } }),
  });
  assert.equal(rJalan.status, 200);
  assert.equal((await rJalan.json()).data.items.length, 1);

  // 4. Triage mutasi bank (agent bertanya kategori transaksi #1, #2 sebelum commit)
  const triage = layanan.jalankanToolBaca('628528107178', 'triage_mutasi_bank', {
    rows: [
      { tanggal: '2026-11-20', arah: 'KELUAR', nominal: 150000, keterangan: 'LALAMOVE KIRIM CUP' },
      { tanggal: '2026-11-20', arah: 'MASUK', nominal: 3250000, keterangan: 'TRSF CR KOPI ABC' },
    ],
  });
  assert.equal(triage.butuhKonfirmasiAdmin, true);
  assert.equal(triage.items[0].saranKategori, 'Ongkir & Kurir');
  assert.equal(triage.items[1].saranKategori, 'Pelunasan Invoice');
  assert.equal(triage.items[1].cocokInvoice, 'IN/IPL/11/26/23482');

  // 5. Tombol inline konfirmasi draf via callback_query
  const draf = layanan.buatDrafAksi('628528107178', 'draft_invoice', { customer: 'Kopi ABC', total: 5000000 });
  const kb = tombolKonfirmasiTelegram(draf.draftId, draf.kodeKonfirmasi);
  const cbData = kb.inline_keyboard[0][0].callback_data;
  const rCb = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({ update_id: 7, callback_query: { id: 'CB-1', message: { chat: { id: 9001001 } }, data: cbData } }),
  });
  assert.equal(rCb.status, 200);
  const jCb = await rCb.json();
  assert.equal(jCb.data.pdfGenerated, true);
  assert.ok(sent.length >= 5);
});

test('Telegram Bot Multimodal & AI Conversational Intent: parsing foto struk, dokumen Excel/PDF, dan natural language command', async (t) => {
  const store = new HermesStore(':memory:');
  t.after(() => store.close());

  const mockAI = async ({ text, role }) => {
    if (/catat bensin/i.test(text)) {
      return {
        tool: 'catat_pengeluaran',
        params: { nominal: 35000, kategori: 'Bensin & Transportasi', rekening: '1101 Kas Tunai', catatan: 'Bensin kurir' },
      };
    }
    if (/jadwalkan tagih/i.test(text)) {
      return {
        tool: 'jadwalkan_tagih',
        params: { customer: 'Kopi ABC', waktu: 'besok' },
      };
    }
    return { reply: 'Halo! Saya asisten AI resmi IndoPack Lestari. Ada yang bisa saya bantu terkait stok, penagihan, atau pengeluaran kas?' };
  };

  mockAI.analisisGambar = async ({ imageBuffer, role, promptTambahan }) => {
    return {
      jenis: 'PENGELUARAN',
      nominal: 45000,
      kategori: 'Perlengkapan',
      rekening: '1101 Kas Tunai',
      pihakTerkait: 'Toko Bangunan Berkah',
      keterangan: 'Lakban cokelat 3 roll',
      tanggal: '2026-11-22',
      ringkasan: 'Struk pembelian lakban Rp 45.000',
    };
  };

  mockAI.sintesisJawabanInteraktif = async ({ userMessage, toolName, toolResult, role, namaStaf }) => {
    return `Halo Pak ${namaStaf}! Berdasarkan data sistem terbaru, saat ini terdapat ${toolResult.items?.length ?? 0} item pada ${toolName}. Ada yang ingin dicek lebih detail?`;
  };

  const layanan = buatLayananHermes({
    env: { NODE_ENV: 'test', HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP) },
    store,
    sumberData: {
      products: [{ sku: 'CUP-16OZ', nama: 'Cup 16 oz Oval', stokFisik: 10000, stokReservasi: 2000 }],
      invoices: [{ nomorInvoice: 'INV-201', customer: 'Kopi ABC', sisaTagihan: 500000 }],
      suratJalan: [],
      purchaseOrders: [],
    },
  });

  const sent = [];
  const app = express();
  app.use(express.json());
  app.use('/api/telegram', buatRouterTelegram({
    layananHermes: layanan,
    nineRouterClient: mockAI,
    env: {
      TELEGRAM_WEBHOOK_SECRET: 'tg-secret-staging',
      TELEGRAM_STAFF_MAP_JSON: JSON.stringify(TG_STAFF_MAP),
    },
    kirimPesanTelegram: async (p) => {
      sent.push(p);
      return { ok: true };
    },
  }));

  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  t.after(() => {
    server.closeAllConnections?.();
    return new Promise((r) => server.close(r));
  });
  const baseUrl = `http://127.0.0.1:${server.address().port}/api/telegram`;

  // 1. Uji Natural Language Command: "catat bensin 35rb bca"
  const rKas = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({
      update_id: 10,
      message: { chat: { id: 9001001 }, text: 'catat bensin 35rb bca untuk kurir' },
    }),
  });
  assert.equal(rKas.status, 200);
  const jKas = await rKas.json();
  assert.equal(jKas.data.draft.jenis, 'draft_struk');
  assert.equal(jKas.data.draft.payload.nominal, 35000);
  assert.match(sent[sent.length - 1].text, /KONFIRMASI PENGELUARAN KAS/);

  // 2. Uji Multimodal Photo Input: Kirim foto struk pengeluaran
  const rFoto = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({
      update_id: 11,
      message: {
        chat: { id: 9001001 },
        photo: [{ file_id: 'photo_small_1' }, { file_id: 'photo_large_1' }],
        caption: 'nota lakban dari toko',
      },
    }),
  });
  assert.equal(rFoto.status, 200);
  const jFoto = await rFoto.json();
  assert.equal(jFoto.data.imageParsed, true);
  assert.equal(jFoto.data.analisis.nominal, 45000);
  assert.equal(jFoto.data.draf.payload.nominal, 45000);
  assert.match(sent[sent.length - 1].text, /STRUK PENGELUARAN TERDETEKSI/);

  // 3. Uji Dokumen File: Excel & PDF
  const rDocExcel = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({
      update_id: 12,
      message: {
        chat: { id: 9001001 },
        document: { file_name: 'mutasi_bank_bca_november.xlsx', file_size: 45000 },
      },
    }),
  });
  assert.equal(rDocExcel.status, 200);
  const jDocExcel = await rDocExcel.json();
  assert.equal(jDocExcel.data.type, 'EXCEL');

  const rDocPdf = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-secret-staging' },
    body: JSON.stringify({
      update_id: 13,
      message: {
        chat: { id: 9001001 },
        document: { file_name: 'faktur_pembelian_supplier.pdf', file_size: 120000 },
      },
    }),
  });
  assert.equal(rDocPdf.status, 200);
  const jDocPdf = await rDocPdf.json();
  assert.equal(jDocPdf.data.type, 'PDF');

  // 4. Uji Scheduled Morning & Evening Digest dan Real-time COD Notification
  let digestSent = [];
  const mockFetchTg = async (url, opts) => {
    digestSent.push(JSON.parse(opts.body));
    return { json: async () => ({ ok: true }) };
  };

  await kirimDigestPagi({ chatId: '9001001', layananHermes: layanan, botToken: 'mock-token', fetchImpl: mockFetchTg });
  assert.match(digestSent[0].text, /DIGEST PAGI INDOPACK ERP/);

  await kirimDigestSore({ chatId: '9001001', layananHermes: layanan, botToken: 'mock-token', fetchImpl: mockFetchTg });
  assert.match(digestSent[1].text, /DIGEST SORE PENUTUPAN/);

  await notifikasiRealtimeCod({
    chatId: '9001001',
    dataCod: {
      invoiceId: 'INV-201',
      customer: 'Kopi ABC',
      nominalCod: 500000,
      namaKurir: 'Dodi',
      noSuratJalan: 'SJ-001',
    },
    botToken: 'mock-token',
    fetchImpl: mockFetchTg,
  });
  assert.match(digestSent[2].text, /NOTIFIKASI PENGIRIMAN & COD LUNAS/);
  assert.match(digestSent[2].text, /500\.000/);
});

test('Telegram Bot Odoo/SAP Level Skills: cari_invoice, verifikasi_transfer_bank 2 minggu kemudian, kapasitas sablon rotary, kubikasi kargo, dan cek margin', async (t) => {
  const store = new HermesStore(':memory:');
  t.after(() => store.close());

  const sumberData = {
    products: [{ sku: 'PP-16-OVAL', nama: 'Cup PP 16 oz Oval', stokFisik: 8000, stokReservasi: 2000, minStok: 5000 }],
    invoices: [
      { nomorInvoice: 'INV-2026-0089', customer: 'Kopi Ruang Rasa', telepon: '6281299887766', total: 4500000, sisaTagihan: 2250000, jatuhTempo: '2026-11-30', statusProduksi: 'SELESAI_SABLON' },
      { nomorInvoice: 'INV-2026-0090', customer: 'Kedai Barokah', telepon: '6281233445566', total: 6000000, sisaTagihan: 6000000, jatuhTempo: '2026-11-28', statusProduksi: 'ANTREAN' },
    ],
    approvedOrders: [
      { id: 'ORD-1', sku: 'PP-16-OVAL', qty: 12000 },
    ],
  };

  const STAFF_MAP = {
    '628528107178': { staffId: 'STF-OWNER', name: 'Juliano', role: 'owner', aktif: true },
  };
  const layanan = buatLayananHermes({
    store,
    sumberData,
    env: { HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP) },
  });

  // 1. Uji cari_invoice: cari berdasarkan nama & nominal sisa
  const cariNama = layanan.jalankanToolBaca('628528107178', 'cari_invoice', { query: 'Ruang Rasa' });
  assert.equal(cariNama.totalDitemukan, 1);
  assert.equal(cariNama.items[0].nomorInvoice, 'INV-2026-0089');
  assert.equal(cariNama.items[0].sisaTagihan, 2250000);
  assert.equal(cariNama.items[0].status, 'DP_DITERIMA');

  const cariNominal = layanan.jalankanToolBaca('628528107178', 'cari_invoice', { nominal: 6000000 });
  assert.equal(cariNominal.totalDitemukan, 1);
  assert.equal(cariNominal.items[0].customer, 'Kedai Barokah');

  // 2. Uji verifikasi_transfer_bank: Pelunasan 2 minggu kemudian yang chatnya sudah tenggelam
  const matchPelunasan = layanan.jalankanToolBaca('628528107178', 'verifikasi_transfer_bank', {
    nominal: 2250000,
    pengirim: 'Budi Santoso',
    catatan: 'Pelunasan sablon cup Ruang Rasa',
  });
  assert.equal(matchPelunasan.ditemukan, true);
  assert.equal(matchPelunasan.kandidatCocok[0].nomorInvoice, 'INV-2026-0089');
  assert.equal(matchPelunasan.kandidatCocok[0].tipeKecocokan, 'PELUNASAN_PAS');
  assert.equal(matchPelunasan.kandidatCocok[0].saranAksi, 'LUNASI_DAN_BUAT_SURAT_JALAN');
  assert.equal(matchPelunasan.kandidatCocok[0].keyakinan, 'TINGGI');

  // Uji verifikasi DP 50%
  const matchDp = layanan.jalankanToolBaca('628528107178', 'verifikasi_transfer_bank', {
    nominal: 3000000, // 50% dari 6.000.000
    pengirim: 'Kedai Barokah',
  });
  assert.equal(matchDp.ditemukan, true);
  assert.equal(matchDp.kandidatCocok[0].nomorInvoice, 'INV-2026-0090');
  assert.equal(matchDp.kandidatCocok[0].tipeKecocokan, 'DP_50_PERSEN');
  assert.equal(matchDp.kandidatCocok[0].saranAksi, 'CATAT_DP_MULAI_SABLON');

  // 3. Uji jadwal_kapasitas_sablon (MRP Lite)
  const mrp = layanan.jalankanToolBaca('628528107178', 'jadwal_kapasitas_sablon', {
    qtyCup: 12000,
    warna: 1,
  });
  assert.equal(mrp.pesananQty, 12000);
  assert.equal(mrp.kapasitasMesinHarian, 6000);
  assert.equal(mrp.estimasiHariProduksi, 2);
  assert.ok(mrp.totalHariKerja >= 4); // 2 hari antrean (12k pcs) + 2 hari order ini
  assert.match(mrp.rekomendasi, /Kapasitas sablon 6\.000 cup\/hari/);

  // 4. Uji estimasi_kubikasi_kargo (Freight Collect)
  const kargo = layanan.jalankanToolBaca('628528107178', 'estimasi_kubikasi_kargo', {
    qtyDus: 10,
    tujuan: 'Palembang Sumatera Selatan',
  });
  assert.equal(kargo.jumlahDus, 10);
  assert.equal(kargo.beratVolumePerDusKg, 17.7);
  assert.equal(kargo.totalBeratVolumeKg, 177);
  assert.equal(kargo.estimasiTarifPerKg, 4500);
  assert.equal(kargo.estimasiOngkirTotal, 177 * 4500); // Rp 796.500
  assert.match(kargo.sifatOngkir, /FREIGHT_COLLECT/);

  // 5. Uji cek_margin_order (Gross Margin Sentinel)
  const marginAman = layanan.jalankanToolBaca('628528107178', 'cek_margin_order', {
    hargaJualPerPcs: 350,
    jenisCup: '16oz Oval',
    biayaCetakPcs: 60,
  });
  assert.equal(marginAman.totalHppPerPcs, 255); // 195 cup + 60 cetak
  assert.equal(marginAman.labaKotorPerPcsRp, 95);
  assert.ok(marginAman.marginKotorPersen > 25);
  assert.equal(marginAman.statusMargin, 'SEHAT');

  const marginBahaya = layanan.jalankanToolBaca('628528107178', 'cek_margin_order', {
    hargaJualPerPcs: 270,
    jenisCup: '16oz Oval',
    biayaCetakPcs: 60,
  });
  assert.equal(marginBahaya.statusMargin, 'BAHAYA_TERLALU_RENDAH');
  assert.match(marginBahaya.rekomendasi, /Harga jual terlalu dekat dengan HPP/);

  // 6. Uji Penanganan Nama Profil Asli Telegram (Anti-Andre)
  let sentTg = [];
  const router = buatRouterTelegram({
    layananHermes: layanan,
    env: {
      TELEGRAM_BOT_TOKEN: 'mock-token',
      TELEGRAM_WEBHOOK_SECRET: 'tg-sec',
      TELEGRAM_STAFF_MAP_JSON: JSON.stringify({
        '9001001': { phone: '628528107178', staffId: 'STF-OWNER', role: 'owner', nama: 'FallbackNama', aktif: true },
      }),
    },
    kirimPesanTelegram: async (payload) => {
      sentTg.push(payload);
      return { ok: true };
    },
  });

  const app = express();
  app.use(express.json());
  app.use(router);
  const server = app.listen(0);
  t.after(() => server.close());
  const baseUrl = `http://127.0.0.1:${server.address().port}`;

  const rMsg = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec' },
    body: JSON.stringify({
      update_id: 99,
      message: {
        chat: { id: 9001001 },
        from: { id: 9001001, first_name: 'Juliano', last_name: 'Yoga', username: 'julianoyoga' },
        text: '/start',
      },
    }),
  });
  assert.equal(rMsg.status, 200);
  assert.match(sentTg[0].text, /Juliano Yoga \(@julianoyoga\)/);
  assert.doesNotMatch(sentTg[0].text, /Andre/);
});

test('Telegram Bot Zero-Latency NLP v5, 5 Skill SAP/Odoo, PDFKit, QuickChart, Kasbon/Gaji & Anti-Dummy Transfer Foto', async (t) => {
  const store = new HermesStore(':memory:');
  t.after(() => store.close());

  const fakeKasbonDb = [];
  const fakeGajiDb = [
    { id: 'GAJI-1', nama: 'Andi Sablon', jabatan: 'Operator Rotary', periode: '2026-11', totalBersih: 3850000, status: 'Belum Dibayar' },
  ];

  const sumberData = {
    products: [
      { sku: 'PP-16-OVAL', nama: 'Cup PP 16 oz Oval', stokFisik: 8000, stokReservasi: 2000, minStok: 5000, hargaBeli: 195 },
      { sku: 'PET-12-FLT', nama: 'Cup PET 12 oz Flat', stokFisik: -200, stokReservasi: 0, minStok: 1000, hargaBeli: 280 },
    ],
    invoices: [
      { nomorInvoice: 'INV-2026-0089', customer: 'Kopi Ruang Rasa', telepon: '6281299887766', total: 4500000, sisaTagihan: 2250000, jatuhTempo: '2026-10-01', statusProduksi: 'SELESAI_SABLON' },
    ],
    customers: [
      { id: 'CUST-1', namaCustomer: 'Kopi Ruang Rasa', batasKredit: 2000000 },
    ],
    purchaseOrders: [
      { id: 'PO-01', nomorPo: 'PO/2026/001', supplier: 'Pabrik Asaba', qty: 10000, totalHarga: 1900000 },
    ],
    goodsReceipts: [
      { nomorPo: 'PO/2026/001', qtyBaik: 9500 }, // kurang 500 pcs
    ],
    vendorBills: [
      { nomorPo: 'PO/2026/001', totalFaktur: 1950000 }, // overcharge Rp 50.000
    ],
    workOrders: [
      { id: 'WO-1', desain: 'Kopi Ruang Rasa', customer: 'Kopi Ruang Rasa', qtyJadi: 46500 },
    ],
    suratJalan: [
      { id: 'SJ-1', nomorSuratJalan: 'SJ-001', invoiceId: 'INV-UNBILLED', status: 'DITERIMA' },
    ],
    get kasbon() {
      return fakeKasbonDb;
    },
    get gaji() {
      return fakeGajiDb;
    },
  };

  const layanan = buatLayananHermes({
    store,
    sumberData,
    env: { HERMES_STAFF_MAP_JSON: JSON.stringify({ '628528107178': { staffId: 'STF-OWNER', name: 'Juliano', role: 'owner', aktif: true } }) },
  });

  const sentMsgs = [];
  const sentDocs = [];
  let updateIdSeq = 500;
  const router = buatRouterTelegram({
    layananHermes: layanan,
    env: {
      TELEGRAM_BOT_TOKEN: 'mock-token',
      TELEGRAM_WEBHOOK_SECRET: 'tg-sec',
      TELEGRAM_STAFF_MAP_JSON: JSON.stringify({
        '9001001': { phone: '628528107178', staffId: 'STF-OWNER', role: 'owner', nama: 'Juliano', aktif: true },
      }),
    },
    kirimPesanTelegram: async (p) => { sentMsgs.push(p); return { ok: true }; },
    kirimDokumenTelegramHook: async (d) => { sentDocs.push(d); return { ok: true }; },
    dbAll: (col) => (col === 'kasbon' ? fakeKasbonDb : (col === 'gaji' ? fakeGajiDb : [])),
    dbUpsert: (col, id, item) => { if (col === 'kasbon') fakeKasbonDb.push(item); return item; },
  });

  const app = express();
  app.use(express.json());
  app.use(router);
  const server = app.listen(0);
  t.after(() => server.close());
  const baseUrl = `http://127.0.0.1:${server.address().port}`;

  async function postText(text) {
    sentMsgs.length = 0;
    const r = await fetch(`${baseUrl}/webhook`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec' },
      body: JSON.stringify({
        update_id: ++updateIdSeq,
        message: { chat: { id: 9001001, type: 'private' }, from: { id: 9001001, first_name: 'Juliano', username: 'julianoyoga' }, text },
      }),
    });
    return { status: r.status, body: await r.json(), reply: sentMsgs[0] };
  }

  // 1. Bahasa sehari-hari santai tanpa LLM eksternal (pure NLP v5 <5ms)
  const rStok = await postText('cekin sisa cup 16oz di gudang dong');
  assert.equal(rStok.status, 200);
  assert.equal(rStok.body.data.tool, 'stok');
  assert.equal(rStok.body.data.items[0].sku, 'PP-16-OVAL');

  const rCariInv = await postText('cari tagihan kopi ruang rasa');
  assert.equal(rCariInv.body.data.tool, 'cari_invoice');
  assert.equal(rCariInv.body.data.items[0].nomorInvoice, 'INV-2026-0089');

  const rBensin = await postText('catetin bensin 45rb bca');
  assert.equal(rBensin.body.data.tool, 'catat_pengeluaran');
  assert.equal(rBensin.body.data.draft.payload.nominal, 45000);
  assert.equal(rBensin.body.data.draft.payload.rekening, '1102 Bank BCA');

  // 2. Kasbon & Slip Gaji (dipulihkan dari patch VPS)
  const rKasbon = await postText('kasbon budi 500rb');
  assert.equal(rKasbon.body.data.tool, 'kasbon_catat');
  assert.equal(rKasbon.body.data.nominal, 500000);
  assert.equal(fakeKasbonDb.length, 1);

  const rGaji = await postText('cek slip gaji andi');
  assert.equal(rGaji.body.data.tool, 'gaji_view');
  assert.equal(rGaji.body.data.items[0].totalBersih, 3850000);

  // 3. 5 Skill SAP/Odoo Baru
  const r3Way = await postText('cocokkan po dan faktur supplier');
  assert.equal(r3Way.body.data.tool, 'three_way_matching');
  assert.equal(r3Way.body.data.selisihDitemukan, 1);
  assert.equal(r3Way.body.data.items[0].statusMatch, 'SELISIH_KUNCI_PEMBAYARAN');

  sentDocs.length = 0;
  const rStmt = await postText('kartu piutang Kopi Ruang Rasa');
  assert.equal(rStmt.body.data.tool, 'customer_statement');
  assert.equal(rStmt.body.data.sisaPiutang, 2250000);
  assert.equal(sentDocs.length, 1);
  assert.match(sentDocs[0].filename, /^Kartu_Piutang_/);
  assert.equal(sentDocs[0].buffer.subarray(0, 5).toString(), '%PDF-');

  const rScreen = await postText('cek umur screen kopi ruang rasa');
  assert.equal(rScreen.body.data.tool, 'cek_umur_screen');
  assert.equal(rScreen.body.data.items[0].statusScreen, 'PERLU_AFDRUK_ULANG');

  const rCredit = await postText('cek limit kredit Kopi Ruang Rasa');
  assert.equal(rCredit.body.data.tool, 'cek_limit_kredit');
  assert.equal(rCredit.body.data.items[0].statusKredit, 'HOLD_BUTUH_OVERRIDE_OWNER');

  const rPreClose = await postText('audit tutup buku bulan ini');
  assert.equal(rPreClose.body.data.tool, 'audit_prapenutupan');
  assert.equal(rPreClose.body.data.siapTutupBuku, false);
  assert.equal(rPreClose.body.data.checklist[1].jumlah, 1); // stok negatif terdeteksi!

  // 4. Generate PDF Invoice & Diagram Grafik Neraca
  sentDocs.length = 0;
  const rPdfInv = await postText('kirim invoice pdf Kopi Ruang Rasa');
  assert.equal(rPdfInv.body.data.generated, true);
  assert.equal(sentDocs[0].buffer.subarray(0, 5).toString(), '%PDF-');

  const rDiagram = await postText('diagram neraca');
  assert.equal(rDiagram.body.data.tool, 'buat_grafik_diagram');
  assert.match(rDiagram.body.data.photoUrl, /^https:\/\/quickchart\.io\/chart/);

  // 5. Foto Bukti Transfer Caption (tanpa LLM Vision tidak mengeluarkan dummy Rp 0!)
  sentMsgs.length = 0;
  const rFotoCaption = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec' },
    body: JSON.stringify({
      update_id: ++updateIdSeq,
      message: {
        chat: { id: 9001001, type: 'private' },
        from: { id: 9001001, first_name: 'Juliano' },
        photo: [{ file_id: 'TF-CAP-1', width: 800, height: 600 }],
        caption: 'tf 2.25jt pelunasan ruang rasa',
      },
    }),
  });
  const jFotoCap = await rFotoCaption.json();
  assert.equal(jFotoCap.data.imageParsed, true);
  assert.equal(jFotoCap.data.analisis.jenis, 'TRANSFER_CUSTOMER');
  assert.equal(jFotoCap.data.match.kandidatCocok[0].nomorInvoice, 'INV-2026-0089');
  assert.match(sentMsgs[0].text, /PELUNASAN_PAS/);

  // Foto tanpa AI & tanpa nominal tidak membuat draft dummy Rp 0
  sentMsgs.length = 0;
  const rFotoKosong = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec' },
    body: JSON.stringify({
      update_id: ++updateIdSeq,
      message: {
        chat: { id: 9001001, type: 'private' },
        from: { id: 9001001, first_name: 'Juliano' },
        photo: [{ file_id: 'TF-BLANK-1', width: 800, height: 600 }],
      },
    }),
  });
  const jFotoBlank = await rFotoKosong.json();
  assert.equal(jFotoBlank.data.imageParsed, false);
  assert.equal(jFotoBlank.data.needsCaption, true);
  assert.doesNotMatch(sentMsgs[0].text, /Nominal:\* \*Rp 0\*/);
});

test('Telegram Bot Impor Mutasi Bank Massal, Kategori Auto-Learning, CRUD Kategori & Batch Struk Massal', async (t) => {
  const store = new HermesStore(':memory:');
  t.after(() => store.close());

  const staffMap = {
    '9001001': { phone: '628111111111', nama: 'Juliano', role: 'owner', aktif: true },
  };
  const dbMem = {
    transactions: [],
    kategori_kas: [],
    kategori_kas_rules: [],
  };

  const layanan = buatLayananHermes({
    store,
    sumberData: { products: [], invoices: [], kasbon: [], gaji: [] },
    env: {
      HERMES_STAFF_MAP_JSON: JSON.stringify({ '628111111111': { nama: 'Juliano', role: 'owner', aktif: true } }),
    },
  });

  const sentMsgs = [];
  const csvSample = [
    'Tanggal,Keterangan,Debit,Kredit',
    '2026-11-20,"TOKO MITRA JAYAPURA 88",175000,0',
    '2026-11-20,"TRSF E-BANKING CR KOPI RUANG RASA",0,2250000',
  ].join('\n');

  const csvRepeat = [
    'Tanggal,Keterangan,Debit,Kredit',
    '2026-11-22,"TOKO MITRA JAYAPURA 99",210000,0',
  ].join('\n');

  const tgRouter = buatRouterTelegram({
    layananHermes: layanan,
    env: {
      TELEGRAM_BOT_TOKEN: 'tg-mock',
      TELEGRAM_WEBHOOK_SECRET: 'tg-sec',
      TELEGRAM_STAFF_MAP_JSON: JSON.stringify(staffMap),
    },
    kirimPesanTelegram: async (p) => {
      sentMsgs.push(p);
      return { ok: true };
    },
    unduhDokumenTelegramHook: async ({ fileId }) => {
      if (fileId === 'DOC-CSV-2') return Buffer.from(csvRepeat, 'utf8');
      return Buffer.from(csvSample, 'utf8');
    },
    dbAll: (col) => dbMem[col] || [],
    dbUpsert: (col, id, item) => {
      if (!dbMem[col]) dbMem[col] = [];
      const idx = dbMem[col].findIndex((x) => x.id === id);
      if (idx >= 0) dbMem[col][idx] = item;
      else dbMem[col].push(item);
    },
  });

  const app = express();
  app.use(express.json());
  app.use('/', tgRouter);
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  t.after(() => server.close());
  const baseUrl = `http://127.0.0.1:${server.address().port}`;

  let seq = 500;
  const postText = async (text) => {
    sentMsgs.length = 0;
    const r = await fetch(`${baseUrl}/webhook`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec' },
      body: JSON.stringify({
        update_id: ++seq,
        message: { chat: { id: 9001001 }, from: { id: 9001001, first_name: 'Juliano' }, text },
      }),
    });
    return { status: r.status, body: await r.json() };
  };

  // 1. CRUD Tambah, Lihat & Hapus Kategori Kas via Telegram
  const rAddKat = await postText('tambah kategori keluar ATK Gudang Khusus');
  assert.equal(rAddKat.body.data.tool, 'kategori_add');
  assert.ok(rAddKat.body.data.list.keluar.includes('ATK Gudang Khusus'));

  const rListKat = await postText('daftar kategori');
  assert.equal(rListKat.body.data.tool, 'kategori_list');
  assert.ok(rListKat.body.data.categories.keluar.includes('ATK Gudang Khusus'));

  // 2. Upload CSV Mutasi Bank -> Auto-Categorize Debit & Kredit -> Preview Draft
  const rCsv1 = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec' },
    body: JSON.stringify({
      update_id: ++seq,
      message: {
        chat: { id: 9001001 },
        from: { id: 9001001, first_name: 'Juliano' },
        document: { file_id: 'DOC-CSV-1', file_name: 'mutasi_bca_nov.csv', file_size: csvSample.length },
      },
    }),
  });
  const jCsv1 = await rCsv1.json();
  assert.equal(jCsv1.data.type, 'CSV');
  assert.equal(jCsv1.data.rows.length, 2);
  assert.equal(jCsv1.data.rows[0].tipe, 'KELUAR');
  assert.equal(jCsv1.data.rows[1].tipe, 'MASUK');
  const draft1 = jCsv1.data.mutasiDraft;

  // 3. Edit kategori baris 1 -> memperbarui draft + mempelajari aturan otomatis (kategori_kas_rules)
  const rEditBaris = await postText('ubah kategori baris 1 ATK Gudang Khusus');
  assert.equal(rEditBaris.body.data.tool, 'mutasi_edit_baris');
  assert.equal(rEditBaris.body.data.draft.payload.items[0].kategori, 'ATK Gudang Khusus');

  // 4. Klik tombol CONFIRM pada mutasi -> 2 transaksi diposting massal ke dbMem.transactions
  const rConfirm1 = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec' },
    body: JSON.stringify({
      update_id: ++seq,
      callback_query: {
        id: 'CB-MUTASI-1',
        from: { id: 9001001, first_name: 'Juliano' },
        message: { chat: { id: 9001001 } },
        data: `CONFIRM:${draft1.draftId}:${draft1.kodeKonfirmasi}`,
      },
    }),
  });
  const jConfirm1 = await rConfirm1.json();
  assert.equal(jConfirm1.data.committedCount, 2);
  assert.equal(jConfirm1.data.totalMasuk, 2250000);
  assert.equal(jConfirm1.data.totalKeluar, 175000);
  assert.equal(dbMem.transactions.length, 2);

  // 5. Upload CSV ke-2 dengan deskripsi serupa -> otomatis ter-kategorikan KEBIASAAN_OTOMATIS!
  const rCsv2 = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec' },
    body: JSON.stringify({
      update_id: ++seq,
      message: {
        chat: { id: 9001001 },
        from: { id: 9001001, first_name: 'Juliano' },
        document: { file_id: 'DOC-CSV-2', file_name: 'mutasi_bca_22nov.csv', file_size: csvRepeat.length },
      },
    }),
  });
  const jCsv2 = await rCsv2.json();
  assert.equal(jCsv2.data.rows[0].kategori, 'ATK Gudang Khusus');
  assert.equal(jCsv2.data.rows[0].sumberKategori, 'KEBIASAAN_OTOMATIS');

  // 6. Hapus Kategori (soft-delete) -> hilang dari daftar aktif
  const rDelKat = await postText('hapus kategori ATK Gudang Khusus');
  assert.equal(rDelKat.body.data.tool, 'kategori_delete');
  assert.ok(!rDelKat.body.data.list.keluar.includes('ATK Gudang Khusus'));

  // 7. Batch Input Struk Multi-Baris -> Draft + Confirm -> tambah 3 baris transaksi lagi ke cashflow
  const rBatchStruk = await postText('bensin 45rb bca\ntol 28rb tunai\nlakban 60rb bca');
  assert.equal(rBatchStruk.body.data.tool, 'batch_struk');
  assert.equal(rBatchStruk.body.data.rows.length, 3);
  const draftStruk = rBatchStruk.body.data.draft;

  const rConfirmStruk = await fetch(`${baseUrl}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec' },
    body: JSON.stringify({
      update_id: ++seq,
      callback_query: {
        id: 'CB-STRUK-BATCH-1',
        from: { id: 9001001, first_name: 'Juliano' },
        message: { chat: { id: 9001001 } },
        data: `CONFIRM:${draftStruk.draftId}:${draftStruk.kodeKonfirmasi}`,
      },
    }),
  });
  const jConfirmStruk = await rConfirmStruk.json();
  assert.equal(jConfirmStruk.data.committedCount, 3);
  assert.equal(jConfirmStruk.data.totalKeluar, 133000);
  assert.equal(dbMem.transactions.length, 5);
});

test('Telegram Bot Stage 4: DRAFT_PENAWARAN natural + PDF konfirmasi & Diskusi Bebas (Gemini vs Fallback jujur)', async (t) => {
  const store = new HermesStore(':memory:');
  t.after(() => store.close());

  const layanan = buatLayananHermes({
    env: { NODE_ENV: 'test', HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP) },
    store,
    sumberData: {
      products: [{ sku: 'PP-16OZ-FLT', nama: 'Cup PP 16oz Flat', stokFisik: 25000, stokReservasi: 0, hargaBeli: 185 }],
      invoices: [],
      purchaseOrders: [],
      suratJalan: [],
      repeatEstimates: [],
    },
  });

  const sentMsgs = [];
  const sentDocs = [];
  const fakeAiWithGemini = {
    async tanyaAiBebas({ text, ringkasanErp }) {
      return `Analisa AI Bebas untuk ${ringkasanErp.totalSku} SKU: fokus promo bundel "${text.slice(0, 20)}".`;
    },
    async generateGambarProduk({ prompt }) {
      return {
        imageBase64: Buffer.from('PNG_FAKE_MOCKUP_' + prompt.slice(0, 20)).toString('base64'),
        mimeType: 'image/png',
        caption: 'Mockup studio cup IndoPack',
      };
    },
  };

  const appWithAi = express();
  appWithAi.use(express.json());
  appWithAi.use('/api/telegram', buatRouterTelegram({
    layananHermes: layanan,
    env: {
      TELEGRAM_WEBHOOK_SECRET: 'tg-sec-4',
      TELEGRAM_STAFF_MAP_JSON: JSON.stringify({
        '9001001': { phone: '628528107178', staffId: 'STF-OWNER', role: 'owner', aktif: true },
      }),
    },
    nineRouterClient: fakeAiWithGemini,
    kirimPesanTelegram: async (p) => { sentMsgs.push(p); return { ok: true }; },
    kirimDokumenTelegramHook: async (d) => { sentDocs.push(d); return { ok: true }; },
  }));

  const srv1 = await new Promise((r) => { const s = appWithAi.listen(0, '127.0.0.1', () => r(s)); });
  t.after(() => { srv1.closeAllConnections?.(); return new Promise((r) => srv1.close(r)); });
  const base1 = `http://127.0.0.1:${srv1.address().port}/api/telegram`;

  // 1. Natural chat: "buatin penawaran Kopi Ruang Rasa 10rb cup 16oz flat 2 warna @380"
  const rDraft = await fetch(`${base1}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec-4' },
    body: JSON.stringify({
      update_id: 901,
      message: { chat: { id: 9001001 }, from: { id: 9001001, first_name: 'Juliano' }, text: 'buatin penawaran Kopi Ruang Rasa 10rb cup 16oz flat 2 warna @380' },
    }),
  });
  assert.equal(rDraft.status, 200);
  const jDraft = await rDraft.json();
  assert.equal(jDraft.data.tool, 'buat_draft_invoice');
  assert.equal(jDraft.data.customer, 'Kopi Ruang Rasa');
  assert.equal(jDraft.data.qty, 10000);
  assert.equal(jDraft.data.hargaSatuan, 380);
  assert.equal(jDraft.data.subtotal, 3800000);
  assert.equal(jDraft.data.dp50, 1900000);

  // 2. Klik Setujui & Jalankan -> terbit PDF Penawaran resmi
  const drf = jDraft.data.draft;
  const rConfirm = await fetch(`${base1}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec-4' },
    body: JSON.stringify({
      update_id: 902,
      callback_query: {
        id: 'CB-PNW-1',
        from: { id: 9001001, first_name: 'Juliano' },
        message: { chat: { id: 9001001 } },
        data: `CONFIRM:${drf.draftId}:${drf.kodeKonfirmasi}`,
      },
    }),
  });
  const jConfirm = await rConfirm.json();
  assert.equal(jConfirm.data.pdfGenerated, true);
  assert.equal(sentDocs.length, 1);
  assert.match(sentDocs[0].filename, /^Penawaran_.*\.pdf$/);
  assert.equal(sentDocs[0].buffer.slice(0, 4).toString(), '%PDF');

  // 3. Diskusi bebas di luar command ERP -> terjawab lewat tanyaAiBebas
  const rFree = await fetch(`${base1}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec-4' },
    body: JSON.stringify({
      update_id: 903,
      message: { chat: { id: 9001001 }, from: { id: 9001001, first_name: 'Juliano' }, text: 'Buatin 3 ide konten Instagram reels buat cup sablon kafe dong' },
    }),
  });
  const jFree = await rFree.json();
  assert.equal(jFree.data.freeForm, true);
  assert.match(jFree.data.reply, /Analisa AI Bebas untuk 1 SKU/);

  // 4. Tanpa AI Key -> fallback jujur menyebut butuh GEMINI_API_KEY
  const appNoAi = express();
  appNoAi.use(express.json());
  appNoAi.use('/api/telegram', buatRouterTelegram({
    layananHermes: layanan,
    env: {
      TELEGRAM_WEBHOOK_SECRET: 'tg-sec-4',
      TELEGRAM_STAFF_MAP_JSON: JSON.stringify({
        '9001001': { phone: '628528107178', staffId: 'STF-OWNER', role: 'owner', aktif: true },
      }),
    },
    kirimPesanTelegram: async (p) => { sentMsgs.push(p); return { ok: true }; },
  }));
  const srv2 = await new Promise((r) => { const s = appNoAi.listen(0, '127.0.0.1', () => r(s)); });
  t.after(() => { srv2.closeAllConnections?.(); return new Promise((r) => srv2.close(r)); });
  const rFallback = await fetch(`http://127.0.0.1:${srv2.address().port}/api/telegram/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec-4' },
    body: JSON.stringify({
      update_id: 904,
      message: { chat: { id: 9001001 }, from: { id: 9001001, first_name: 'Juliano' }, text: 'Analisa data mining strategi jualan bulan depan dong' },
    }),
  });
  const jFallback = await rFallback.json();
  assert.equal(jFallback.data.freeFormFallback, true);
  assert.equal(jFallback.data.requiresAiKey, true);
  assert.match(sentMsgs[sentMsgs.length - 1].text, /GEMINI_API_KEY/);

  // 5. Data Mining RFM Segmentasi Customer via Telegram
  layanan.sumberData.invoices.push(
    { customer: 'Kopi Ruang Rasa', total: 20000000, tanggal: new Date().toISOString().slice(0, 10) },
    { customer: 'Kopi Ruang Rasa', total: 5000000, tanggal: new Date().toISOString().slice(0, 10) },
    { customer: 'Kopi Ruang Rasa', total: 6000000, tanggal: new Date().toISOString().slice(0, 10) },
    { customer: 'Kedai Lama', total: 2500000, tanggal: '2026-08-01' },
  );
  const rRfm = await fetch(`${base1}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec-4' },
    body: JSON.stringify({
      update_id: 905,
      message: { chat: { id: 9001001 }, from: { id: 9001001, first_name: 'Juliano' }, text: 'analisa rfm pelanggan kita' },
    }),
  });
  const jRfm = await rRfm.json();
  assert.equal(jRfm.data.tool, 'analisis_rfm_customer');
  assert.equal(jRfm.data.ringkasanSegmen.CHAMPION, 1);
  assert.equal(jRfm.data.ringkasanSegmen.DORMANT, 1);

  // 6. GENERATE_GAMBAR_PRODUK via Telegram (dengan Gemini Image vs fallback jujur tanpa AI key)
  const rImg = await fetch(`${base1}/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec-4' },
    body: JSON.stringify({
      update_id: 906,
      message: { chat: { id: 9001001 }, from: { id: 9001001, first_name: 'Juliano' }, text: 'buatkan gambar mockup cup 16oz oval sablon logo kafe' },
    }),
  });
  const jImg = await rImg.json();
  assert.equal(jImg.data.tool, 'generate_gambar_produk');
  assert.equal(jImg.data.generated, true);
  assert.ok(jImg.data.bytes > 0);
  assert.ok(sentMsgs[sentMsgs.length - 1].photoBufferBytes > 0);

  const rImgNoAi = await fetch(`http://127.0.0.1:${srv2.address().port}/api/telegram/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'tg-sec-4' },
    body: JSON.stringify({
      update_id: 907,
      message: { chat: { id: 9001001 }, from: { id: 9001001, first_name: 'Juliano' }, text: 'buatkan foto produk cup 12oz datar latar kafe' },
    }),
  });
  const jImgNoAi = await rImgNoAi.json();
  assert.equal(jImgNoAi.data.tool, 'generate_gambar_produk');
  assert.equal(jImgNoAi.data.generated, false);
  assert.equal(jImgNoAi.data.requiresAiKey, true);
});
