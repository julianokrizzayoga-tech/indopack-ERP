import assert from 'node:assert/strict';
import test from 'node:test';
import { layaniOngkir, prosesWebhookBiteship } from './ongkirBiteship.js';

const items = [{ name: 'Dus cup', value: 125000, quantity: 1, weight: 4500, length: 50, width: 40, height: 30 }];
const asal = { nama: 'Gudang', telp: '081000000001', alamat: 'Alamat gudang', kodePos: '10220' };
const tujuan = { ...asal, nama: 'Pelanggan', kodePos: '12250' };
const pesanan = { pesan: true, asal, tujuan, items, kurir: 'jntcargo', layanan: 'reg', referensi: 'SJ/014' };

function upstream(path, handler) {
  return {
    apiKey: 'testing',
    fetcher: async (url, options) => {
      assert.equal(url, `https://api.biteship.com/v1/${path}`);
      assert.equal(options.headers.Authorization, 'testing');
      return handler(options.body ? JSON.parse(options.body) : null);
    },
  };
}

test('tarif mengirim kode pos aktual dan dimensi koli', async () => {
  const hasil = await layaniOngkir({ asal: asal.kodePos, tujuan: tujuan.kodePos, items }, upstream('rates/couriers', (p) => {
    assert.equal(p.origin_postal_code, 10220);
    assert.equal(p.destination_postal_code, 12250);
    assert.ok(p.couriers.split(',').includes('jntcargo'));
    assert.deepEqual(p.items, items);
    return Response.json({ success: true, pricing: [{
      courier_name: 'J&T Cargo', courier_code: 'jntcargo', courier_service_name: 'Reguler',
      courier_service_code: 'reg', price: 12000, duration: '2 days',
    }] });
  }));
  assert.deepEqual(hasil.tarif, [{
    kurir: 'J&T Cargo', kode: 'jntcargo', layanan: 'Reguler', kodeLayanan: 'reg', harga: 12000, estimasi: '2 days',
  }]);
});

test('pesan pickup memakai referensi surat jalan dan mengembalikan order serta resi', async () => {
  const hasil = await layaniOngkir(pesanan, upstream('orders', (p) => {
    assert.equal(p.reference_id, 'SJ/014');
    assert.equal(p.origin_contact_phone, asal.telp);
    assert.equal(p.destination_contact_name, tujuan.nama);
    assert.equal(p.origin_collection_method, 'pickup');
    assert.equal(p.delivery_type, 'now');
    assert.deepEqual(p.items, items);
    return Response.json({ success: true, id: 'ORDER1', courier: { waybill_id: 'RESI1' }, price: 12000, status: 'confirmed' });
  }));
  assert.deepEqual(hasil, { id: 'ORDER1', resi: 'RESI1', harga: 12000, status: 'confirmed' });
});

test('referensi yang sudah dipakai ditolak tanpa mencoba memesan ulang', async () => {
  let panggilan = 0;
  await assert.rejects(layaniOngkir(pesanan, upstream('orders', () => {
    panggilan++;
    return Response.json({ success: false, code: 40002060 }, { status: 400 });
  })), { status: 409 });
  assert.equal(panggilan, 1);
});

test('batal, pelacakan resi, dan pencarian wilayah mengikuti kontrak APK', async () => {
  assert.deepEqual(await layaniOngkir({ batal: true, id: 'ORDER1', alasan: 'Dibatalkan admin' }, upstream('orders/ORDER1/cancel', (p) => {
    assert.equal(p.cancellation_reason_code, 'others');
    assert.equal(p.cancellation_reason, 'Dibatalkan admin');
    return Response.json({ success: true });
  })), { success: true });

  assert.deepEqual(await layaniOngkir({ lacak: true, resi: 'RESI1', kurir: 'jne' }, upstream('trackings/RESI1/couriers/jne', () =>
    Response.json({ success: true, status: 'delivered', history: [{ updated_at: '2026-11-19', note: 'Tiba' }] }),
  )), { status: 'delivered', riwayat: [{ waktu: '2026-11-19', catatan: 'Tiba' }] });

  assert.deepEqual(await layaniOngkir({ area: true, q: 'Jakarta Selatan' }, upstream('maps/areas?countries=ID&input=Jakarta+Selatan&type=single', () =>
    Response.json({ success: true, areas: [{
      id: 'ID1', administrative_division_level_3_name: 'Pesanggrahan', administrative_division_level_2_name: 'Jakarta Selatan',
      administrative_division_level_1_name: 'DKI Jakarta', postal_code: 12250,
    }] }),
  )), { wilayah: [{ id: 'ID1', kecamatan: 'Pesanggrahan', kota: 'Jakarta Selatan', provinsi: 'DKI Jakarta', kodePos: 12250 }] });
});

test('gagal upstream tidak menghasilkan tarif simulasi dan konfigurasi kosong ditolak', async () => {
  await assert.rejects(layaniOngkir({ asal: asal.kodePos, tujuan: tujuan.kodePos, items }, upstream('rates/couriers', () =>
    Response.json({ success: false, code: 12345 }, { status: 500 }),
  )), { status: 502 });
  await assert.rejects(layaniOngkir(pesanan, { apiKey: '' }), { status: 503 });
  await assert.rejects(layaniOngkir({ ...pesanan, items: [] }, { apiKey: 'testing' }), { status: 400 });
});

test('webhook BiteShip memperbarui resi + POD, menolak regresi status, dan tidak melunasi invoice barang otomatis', () => {
  const state = new Map();
  const s1 = prosesWebhookBiteship({
    event: 'order.status',
    order_id: 'ORD-BS-1',
    courier_waybill_id: 'WYB-001',
    status: 'delivered',
    proof_of_delivery: { receiver_name: 'Mas Arif', url: 'https://pod.example/1.jpg' },
  }, { stateMap: state });
  assert.equal(s1.statusSj, 'DITERIMA');
  assert.equal(s1.waybill, 'WYB-001');
  assert.equal(s1.penerima, 'Mas Arif');
  assert.equal(s1.podUrl, 'https://pod.example/1.jpg');
  assert.equal(s1.lunasInvoiceBarangOtomatis, false);

  const s2 = prosesWebhookBiteship({
    event: 'order.status',
    order_id: 'ORD-BS-1',
    status: 'dropping_off',
  }, { stateMap: state });
  assert.equal(s2.statusSj, 'DITERIMA');
  assert.equal(s2.waybill, 'WYB-001');
});
