import test from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { buatLayananHermes, verifikasiSignatureMeta } from './hermesWa.js';

const STAFF_MAP = {
  '628111111111': { staffId: 'STF-OWNER', name: 'Owner Uji', role: 'owner', aktif: true },
  '628222222222': { staffId: 'STF-ADMIN', name: 'Admin Uji', role: 'admin', aktif: true },
  '628333333333': { staffId: 'STF-OP', name: 'Operator Uji', role: 'operator', aktif: true },
};

function fixtureLayanan() {
  const sumberData = {
    products: [
      { sku: 'PP-16OZ', nama: 'Cup PP Inject 16 oz', stokFisik: 11400, stokReservasi: 3000, minStok: 5000 },
      { sku: 'PET-12OZ', nama: 'Cup PET 12 oz Datar', stokFisik: 900, stokReservasi: 500, minStok: 2000 },
    ],
    repeatEstimates: [
      { customer: 'Kopi ABC', estimasiTanggal: '2026-11-25', intervalHari: 14 },
    ],
    purchaseOrders: [
      { nomorPo: 'PO/IPL/2611/001', supplier: 'CV Plastik Jaya', status: 'Dikirim Supplier' },
    ],
    suratJalan: [
      { id: 'SJ-KOPI-ABC', nomorSuratJalan: 'SJ/IPL/2611/010', customer: 'Kopi ABC', status: 'SIAP_KIRIM', orderId: null, resi: null },
    ],
  };

  let bookingCalls = 0;
  const layanan = buatLayananHermes({
    env: {
      NODE_ENV: 'test',
      META_WA_APP_SECRET: 'secret-staging-only',
      META_WA_VERIFY_TOKEN: 'verify-staging-only',
      NINE_ROUTER_URL: 'https://9router.staging.invalid',
      NINE_ROUTER_MODEL: 'cloud-model-staging',
      HERMES_STAFF_MAP_JSON: JSON.stringify(STAFF_MAP),
    },
    sumberData,
    pemesanKurir: async ({ bookingKey, suratJalanId, kurir, layanan: srv }) => {
      bookingCalls++;
      return { orderId: `ORD-${bookingKey}`, waybill: `RESI-${suratJalanId}-01`, kurir, layanan: srv };
    },
  });

  return { layanan, sumberData, getBookingCalls: () => bookingCalls };
}

test('Hermes WA staging: verifikasi signature Meta, allowlist 2 staf, dan konfigurasi tanpa Ollama', () => {
  const { layanan } = fixtureLayanan();
  assert.equal(layanan.cfg.nineRouter.useOllama, false);
  assert.equal(layanan.cfg.allowLiveCustomerSend, false);

  const rawBody = Buffer.from('{"entry":[]}');
  const validSig = 'sha256=' + createHmac('sha256', 'secret-staging-only').update(rawBody).digest('hex');
  assert.equal(verifikasiSignatureMeta(rawBody, validSig, 'secret-staging-only'), true);
  assert.equal(verifikasiSignatureMeta(rawBody, 'sha256=invalid', 'secret-staging-only'), false);

  // Nomor luar allowlist ditolak 403
  assert.throws(() => layanan.jalankanToolBaca('628999999999', 'stok'), { status: 403 });
});

test('Hermes WA staging: tool baca stok, restock, repeat order berlabel perkiraan, PO, dan Surat Jalan', () => {
  const { layanan } = fixtureLayanan();
  const stok = layanan.jalankanToolBaca('628222222222', 'stok', { query: '16 oz' });
  assert.equal(stok.items.length, 1);
  assert.equal(stok.items[0].tersedia, 8400);

  const restock = layanan.jalankanToolBaca('628222222222', 'restock');
  assert.equal(restock.items.length, 1);
  assert.equal(restock.items[0].sku, 'PET-12OZ');

  const repeat = layanan.jalankanToolBaca('628111111111', 'repeat_order', { customer: 'Kopi ABC' });
  assert.equal(repeat.items[0].label, 'perkiraan');

  assert.equal(layanan.jalankanToolBaca('628111111111', 'po').items.length, 1);
  assert.equal(layanan.jalankanToolBaca('628222222222', 'surat_jalan').items.length, 1);
});

test('Hermes WA staging: booking pickup terjadwal dengan konfirmasi admin, batas ongkir, idempotensi, dan resi ke Surat Jalan', async () => {
  const { layanan, sumberData, getBookingCalls } = fixtureLayanan();

  // Operator ditolak membuat draf booking / invoice tanpa DP
  assert.throws(
    () => layanan.buatDrafAksi('628333333333', 'draft_invoice', { tanpaDp: true }),
    { status: 403 },
  );

  // Ongkir melebihi batas persetujuan ditolak 409
  const drafMahal = layanan.buatDrafAksi('628222222222', 'booking_pickup', {
    suratJalanId: 'SJ-KOPI-ABC',
    kurir: 'deliveree',
    layanan: 'cargo',
    batasOngkir: 150000,
    ongkirAktual: 210000,
    jadwalIso: '2026-11-25T14:00:00+07:00',
  });
  await assert.rejects(
    layanan.konfirmasiDrafAksi('628222222222', {
      draftId: drafMahal.draftId,
      kodeKonfirmasi: drafMahal.kodeKonfirmasi,
      messageId: 'WAMID-MAHAL',
    }),
    { status: 409 },
  );
  assert.equal(getBookingCalls(), 0);

  // Draf valid -> konfirmasi saat jatuh tempo -> 1 booking + resi masuk ke Surat Jalan + replay idempoten tidak menggandakan order
  const jatuhTempoMs = Date.parse('2026-11-25T14:00:00+07:00');
  const drafOk = layanan.buatDrafAksi('628222222222', 'booking_pickup', {
    suratJalanId: 'SJ-KOPI-ABC',
    kurir: 'lalamove',
    layanan: 'van',
    batasOngkir: 150000,
    ongkirAktual: 135000,
    jadwalIso: '2026-11-25T14:00:00+07:00',
    modeJadwal: 'target_penjemputan',
  }, { nowMs: jatuhTempoMs - 60_000 });
  const res1 = await layanan.konfirmasiDrafAksi('628222222222', {
    draftId: drafOk.draftId,
    kodeKonfirmasi: drafOk.kodeKonfirmasi,
    messageId: 'WAMID-OK-1',
    nowMs: jatuhTempoMs,
  });
  assert.equal(res1.idempotent, false);
  assert.equal(res1.resi, 'RESI-SJ-KOPI-ABC-01');
  assert.equal(sumberData.suratJalan[0].resi, 'RESI-SJ-KOPI-ABC-01');
  assert.equal(getBookingCalls(), 1);

  // Konfirmasi ulang dengan messageId sama ditolak 409; konfirmasi ulang dengan messageId baru tetap idempoten (1 order)
  await assert.rejects(
    layanan.konfirmasiDrafAksi('628222222222', {
      draftId: drafOk.draftId,
      kodeKonfirmasi: drafOk.kodeKonfirmasi,
      messageId: 'WAMID-OK-1',
      nowMs: jatuhTempoMs,
    }),
    { status: 409 },
  );
  const res2 = await layanan.konfirmasiDrafAksi('628222222222', {
    draftId: drafOk.draftId,
    kodeKonfirmasi: drafOk.kodeKonfirmasi,
    messageId: 'WAMID-OK-2',
    nowMs: jatuhTempoMs,
  });
  assert.equal(res2.idempotent, true);
  assert.equal(getBookingCalls(), 1);
});
