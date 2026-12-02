import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { HermesStore } from '../db/hermesStore.js';
import { buatLayananHermes } from './hermesWa.js';

const STAFF_MAP = {
  '628528107178': { staffId: 'STF-OWNER', name: 'Owner Indopack', role: 'owner', aktif: true },
  '628222222222': { staffId: 'STF-ADMIN', name: 'Admin Gudang', role: 'admin', aktif: true },
};

function fixtureOperasional(t) {
  const dir = mkdtempSync(path.join(tmpdir(), 'indopack-op-skenario-'));
  const dbPath = path.join(dir, 'hermes_op.db');
  const store = new HermesStore(dbPath);
  const extraStores = [];
  t.after(() => {
    for (const s of extraStores) s.close();
    store.close();
    rmSync(dir, { recursive: true, force: true });
  });

  const sumberData = {
    products: [
      { sku: 'PP-16OZ', nama: 'Cup PP Inject 16 oz', stokFisik: 3500, stokReservasi: 2500, minStok: 5000, isiPerDus: 1000, batasPesanSupplier: '2026-11-20' },
      { sku: 'PET-12OZ', nama: 'Cup PET 12 oz', stokFisik: 9000, stokReservasi: 1000, minStok: 3000, isiPerDus: 1000 },
    ],
    approvedOrders: [
      { nomorInvoice: 'IN/IPL/11/26/0011', customer: 'Kopi A', sku: 'PP-16OZ', qty: 2500 },
    ],
    purchaseOrders: [
      { nomorPo: 'PO/IPL/2611/004', supplier: 'CV Plastik Jaya', sku: 'PP-16OZ', qty: 5000, estimasiTiba: '2026-11-19', status: 'Dikirim Supplier' },
      { nomorPo: 'PO/IPL/2611/005', supplier: 'PT Kertas Maju', sku: 'LID-90', qty: 3000, estimasiTiba: '2026-11-20', status: 'Dikirim Supplier' },
    ],
    repeatEstimates: [
      { customer: 'Kopi A', produk: 'Cup 16 oz', riwayatJedaHari: [25, 28, 30, 32], estimasiTanggal: '2026-11-22' },
      { customer: 'Kedai Baru B', produk: 'Cup 12 oz', riwayatJedaHari: [18, 42], estimasiTanggal: '2026-11-24' },
    ],
    invoices: [
      { nomorInvoice: 'IN/IPL/11/26/0008', customer: 'Kopi Senja', sisaTagihan: 3250000, jatuhTempo: '2026-11-22' },
      { nomorInvoice: 'IN/IPL/11/26/0009', customer: 'Bakmi Rumahan', sisaTagihan: 1300000, jatuhTempo: '2026-11-30' },
    ],
    suratJalan: [
      {
        id: 'SJ-KOPI-ABC',
        nomorSuratJalan: 'SJ/IPL/11/26/015',
        customer: 'Kopi ABC',
        alamat: 'Jl. Bintaro Utama 3A, Tangerang Selatan',
        koli: 5,
        beratKg: 28,
        dimensiCm: '50x40x35',
        status: 'SIAP_KIRIM',
        orderId: null,
        resi: null,
      },
      {
        id: 'SJ-KOPI-SCHED',
        nomorSuratJalan: 'SJ/IPL/11/26/016',
        customer: 'Kopi Terjadwal',
        alamat: 'Jl. BSD Raya 10',
        koli: 3,
        beratKg: 15,
        dimensiCm: '40x30x30',
        status: 'SIAP_KIRIM',
        orderId: null,
        resi: null,
      },
    ],
  };

  return { dbPath, store, extraStores, sumberData };
}

test('Skenario 1: Ringkasan pagi gudang & pembelian + tanya alasan "Kenapa Cup 16 oz harus dibeli hari ini?"', (t) => {
  const { store, sumberData } = fixtureOperasional(t);
  const layanan = buatLayananHermes({
    env: { NODE_ENV: 'test', HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP) },
    store,
    sumberData,
  });

  const pagi = layanan.jalankanToolBaca('628528107178', 'ringkasan_pagi', { tanggal: '2026-11-20' });
  assert.equal(pagi.kurangStok.length, 1);
  assert.equal(pagi.kurangStok[0].sku, 'PP-16OZ');
  assert.equal(pagi.kurangStok[0].kurangPcs, 4000); // 5000 - (3500 - 2500)
  assert.equal(pagi.kurangStok[0].saranBeliDus, 4);
  assert.equal(pagi.poTerlambat.length, 1);
  assert.equal(pagi.poTerlambat[0].nomorPo, 'PO/IPL/2611/004');
  assert.equal(pagi.poTibaHariIni.length, 1);
  assert.equal(pagi.pickupSiap.length, 2);

  const alasan = layanan.jalankanToolBaca('628222222222', 'jelaskan_restock', { query: '16 oz' });
  assert.equal(alasan.found, true);
  assert.equal(alasan.pesananMendasari[0].nomorInvoice, 'IN/IPL/11/26/0011');
  assert.equal(alasan.poMendasari[0].nomorPo, 'PO/IPL/2611/004');
});

test('Skenario 2 & 3: Follow-up repeat order (median, konsisten vs data tipis, draf pesan) + pengingat piutang jatuh tempo', (t) => {
  const { store, sumberData } = fixtureOperasional(t);
  const layanan = buatLayananHermes({
    env: { NODE_ENV: 'test', HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP) },
    store,
    sumberData,
  });

  const rep = layanan.jalankanToolBaca('628528107178', 'repeat_order');
  assert.equal(rep.konsisten.length, 1);
  assert.equal(rep.konsisten[0].customer, 'Kopi A');
  assert.equal(rep.konsisten[0].rentangJeda, '25–32 hari');
  assert.equal(rep.konsisten[0].jumlahRiwayat, 4);
  assert.match(rep.konsisten[0].drafPesanAdmin, /Kopi A/);

  assert.equal(rep.dataTipis.length, 1);
  assert.equal(rep.dataTipis[0].customer, 'Kedai Baru B');
  assert.equal(rep.dataTipis[0].kategoriPola, 'DATA_TIPIS');

  // Pengingat piutang jatuh tempo dalam 3 hari (2026-11-20 -> Kopi Senja 2026-11-22 muncul; Bakmi 2026-11-30 belum)
  const piutang = layanan.jalankanToolBaca('628528107178', 'piutang_jatuh_tempo', { tanggal: '2026-11-20', dalamHari: 3 });
  assert.equal(piutang.items.length, 1);
  assert.equal(piutang.items[0].nomorInvoice, 'IN/IPL/11/26/0008');
  assert.equal(piutang.items[0].statusTempo, 'SEGERA_JATUH_TEMPO');
  assert.match(piutang.items[0].drafPesanPengingat, /3\.250\.000|3,250,000/);
});

test('Skenario 4: Human-in-the-loop Draft Invoice -> Revisi (PDF belum dibuat) -> Konfirmasi Final -> Baru Terbit PDF', async (t) => {
  const { store, sumberData } = fixtureOperasional(t);
  const layanan = buatLayananHermes({
    env: { NODE_ENV: 'test', HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP) },
    store,
    sumberData,
  });

  // 1. Admin minta buat invoice -> Hermes buat draf (PDF belum terbit)
  const draf1 = layanan.buatDrafAksi('628222222222', 'draft_invoice', {
    customer: 'Kopi ABC',
    sku: 'PP-16OZ',
    qty: 5000,
    hargaPerPcs: 1200,
    total: 6000000,
  });
  assert.equal(draf1.status, 'MENUNGGU_KONFIRMASI');
  assert.equal(draf1.hasil, null);

  // 2. Admin minta revisi harga jadi 1150 -> draf diperbarui, status tetap MENUNGGU_KONFIRMASI, PDF tetap belum terbit
  const revisi = layanan.revisiDrafAksi('628222222222', {
    draftId: draf1.draftId,
    patchPayload: { hargaPerPcs: 1150, total: 5750000 },
  });
  assert.equal(revisi.status, 'MENUNGGU_KONFIRMASI');
  assert.equal(revisi.payload.total, 5750000);
  assert.equal(revisi.hasil, null);

  // 3. Admin menyetujui draf final -> baru terbit nomor invoice & PDF
  const finalInv = await layanan.konfirmasiDrafAksi('628222222222', {
    draftId: draf1.draftId,
    kodeKonfirmasi: revisi.kodeKonfirmasi,
    messageId: 'MSG-INV-OK-1',
  });
  assert.equal(finalInv.pdfGenerated, true);
  assert.equal(finalInv.total, 5750000);
  assert.match(finalInv.pdfFilename, /\.pdf$/);
});

test('Skenario 5: Alur Kopi ABC — Selasa jadwalkan Rabu 14.00 (on-demand vs scheduled), respons putus rekonsiliasi, & stok tidak dipotong ulang', async (t) => {
  const { dbPath, store, extraStores, sumberData } = fixtureOperasional(t);
  const stokAwalCupSablon = sumberData.products[0].stokFisik; // Sudah dipotong saat produksi selesai Selasa

  const providerOrders = new Map();
  let createCalls = 0;
  let dropResponseOnce = true;

  const pemesanKurir = async ({ bookingKey, suratJalanId, kurir, layanan }) => {
    createCalls++;
    const order = { orderId: `ORD-BS-${createCalls}`, waybill: `RESI-BS-${suratJalanId}`, kurir, layanan };
    providerOrders.set(bookingKey, order);
    if (dropResponseOnce && suratJalanId === 'SJ-KOPI-ABC') {
      dropResponseOnce = false;
      throw new Error('Koneksi BiteShip terputus sesudah order dibuat');
    }
    return order;
  };
  const cekStatusProvider = async (bookingKey) => providerOrders.get(bookingKey) ?? null;

  const layanan = buatLayananHermes({
    env: { NODE_ENV: 'test', HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP) },
    store,
    sumberData,
    pemesanKurir,
    cekStatusProvider,
  });

  const selasaMs = Date.parse('2026-11-24T16:00:00+07:00');
  const rabu14Ms = Date.parse('2026-11-25T14:00:00+07:00');

  // A. Layanan mendukung pickup terjadwal (supportsScheduled: true) -> Selasa langsung booking untuk jemput Rabu 14.00
  const drafSched = layanan.buatDrafAksi('628222222222', 'booking_pickup', {
    suratJalanId: 'SJ-KOPI-SCHED',
    kurir: 'jne_cargo',
    layanan: 'trucking_scheduled',
    supportsScheduled: true,
    batasOngkir: 180000,
    ongkirAktual: 160000,
    jadwalIso: '2026-11-25T14:00:00+07:00',
  }, { nowMs: selasaMs });
  const confSched = await layanan.konfirmasiDrafAksi('628222222222', {
    draftId: drafSched.draftId,
    kodeKonfirmasi: drafSched.kodeKonfirmasi,
    messageId: 'MSG-SCHED-1',
    nowMs: selasaMs + 5000,
  });
  assert.equal(confSched.status, 'BOOKED');
  assert.equal(confSched.resi, 'RESI-BS-SJ-KOPI-SCHED');
  assert.equal(createCalls, 1);

  // B. Layanan on-demand (Kopi ABC, supportsScheduled: false) -> Selasa hanya SCHEDULED (0 booking di Selasa!)
  const drafAbc = layanan.buatDrafAksi('628222222222', 'booking_pickup', {
    suratJalanId: 'SJ-KOPI-ABC',
    kurir: 'lalamove',
    layanan: 'van_instant',
    supportsScheduled: false,
    batasOngkir: 150000,
    ongkirAktual: 135000,
    jadwalIso: '2026-11-25T14:00:00+07:00',
    modeJadwal: 'target_penjemputan',
  }, { nowMs: selasaMs });
  const confAbc = await layanan.konfirmasiDrafAksi('628222222222', {
    draftId: drafAbc.draftId,
    kodeKonfirmasi: drafAbc.kodeKonfirmasi,
    messageId: 'MSG-ABC-1',
    nowMs: selasaMs + 10000,
  });
  assert.equal(confAbc.status, 'SCHEDULED');
  assert.equal(createCalls, 1); // Tidak booking Selasa!

  // Rabu 13.50 (10 menit sebelum 14.00) -> worker independen VPS tetap tidak booking lebih awal
  const tickEarly = await layanan.jalankanWorkerPickup(rabu14Ms - 10 * 60 * 1000);
  assert.equal(tickEarly.length, 0);
  assert.equal(createCalls, 1);

  // Rabu 14.00 -> worker VPS pesan ke BiteShip, respons terputus -> status BOOKING_IN_PROGRESS
  const tickDue = await layanan.jalankanWorkerPickup(rabu14Ms);
  assert.equal(tickDue[0].status, 'BOOKING_IN_PROGRESS');
  assert.equal(createCalls, 2);

  // Rabu 14.01 (worker baru setelah chat/Hermes mati/restart) -> cek provider dulu -> rekonsiliasi tanpa order ganda!
  const store2 = new HermesStore(dbPath);
  extraStores.push(store2);
  const layanan2 = buatLayananHermes({
    env: { NODE_ENV: 'test', HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP) },
    store: store2,
    sumberData,
    pemesanKurir,
    cekStatusProvider,
  });
  const tickRecover = await layanan2.jalankanWorkerPickup(rabu14Ms + 60 * 1000);
  assert.equal(tickRecover[0].status, 'BOOKED');
  assert.equal(tickRecover[0].reconciled, true);
  assert.equal(tickRecover[0].resi, 'RESI-BS-SJ-KOPI-ABC');
  assert.equal(createCalls, 2); // Tidak ada booking ganda!

  // Stok cup sablon tidak berubah saat resi terbit (tetap keluar 1x saat produksi selesai)
  assert.equal(sumberData.products[0].stokFisik, stokAwalCupSablon);
});
