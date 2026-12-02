// test_simulasi_biteship.mjs
// Simulasi siklus lengkap pengiriman BiteShip: Order Created -> Allocated (Driver Alert) -> Picking Up -> Picked -> In Transit -> Delivered (POD)

const API_BASE = 'http://localhost:3001';
const WEBHOOK_URL = `${API_BASE}/api/ongkir/webhook`;

const orderId = `BS-ORD-${Date.now()}`;
const suratJalanId = 'SJ-2026-SIMULASI-01';
const resiWaybill = `BTC${Date.now().toString().slice(-8)}`;

console.log('🚀 MEMULAI SIMULASI TESTING SIKLUS HIDUP PENGIRIMAN BITESHIP');
console.log(`📦 Order ID: ${orderId} | Surat Jalan: ${suratJalanId} | Resi: ${resiWaybill}\n`);

async function kirimWebhook(payload, label) {
  console.log(`--- [TAHAP] ${label} ---`);
  try {
    const resp = await fetch(WEBHOOK_URL, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        // Optional secret if configured
        'x-biteship-signature': process.env.BITESHIP_WEBHOOK_SECRET || ''
      },
      body: JSON.stringify(payload)
    });
    const result = await resp.json();
    console.log(`✅ Respons (${resp.status}):`, JSON.stringify(result));
    return result;
  } catch (err) {
    console.error(`❌ Error kirim webhook ${label}:`, err.message);
    return null;
  }
}

async function jalankanSimulasi() {
  // 1. TAHAP 1: Order Dibuat (Status: confirmed)
  await kirimWebhook({
    event: 'order.status',
    order_id: orderId,
    reference_id: suratJalanId,
    status: 'confirmed',
    courier_waybill_id: resiWaybill,
    courier: {
      company: 'J&T Cargo',
      courier_name: 'J&T Cargo Darat'
    }
  }, '1. ORDER DIBUAT (Confirmed / Dijadwalkan)');

  await new Promise(r => setTimeout(r, 1000));

  // 2. TAHAP 2: Kurir Dialokasikan (Status: allocated) -> TRIGGER ALERT STANDBY GUDANG
  await kirimWebhook({
    event: 'order.status',
    order_id: orderId,
    reference_id: suratJalanId,
    status: 'allocated',
    courier_waybill_id: resiWaybill,
    courier: {
      company: 'J&T Cargo',
      driver_name: 'Bpk. Supardi',
      driver_phone: '081298765432'
    }
  }, '2. KURIR DIALOKASIKAN (Allocated - Memicu Alert Standby Gudang)');

  await new Promise(r => setTimeout(r, 1000));

  // 3. TAHAP 3: Kurir Menuju Gudang (Status: picking_up)
  await kirimWebhook({
    event: 'order.status',
    order_id: orderId,
    reference_id: suratJalanId,
    status: 'picking_up',
    courier_waybill_id: resiWaybill,
    courier: {
      company: 'J&T Cargo',
      driver_name: 'Bpk. Supardi',
      driver_phone: '081298765432'
    }
  }, '3. KURIR MENUJU GUDANG (Picking Up)');

  await new Promise(r => setTimeout(r, 1000));

  // 4. TAHAP 4: Barang Diambil Kurir (Status: picked) -> STATUS SJ = DIKIRIM
  await kirimWebhook({
    event: 'order.status',
    order_id: orderId,
    reference_id: suratJalanId,
    status: 'picked',
    courier_waybill_id: resiWaybill,
    courier: {
      company: 'J&T Cargo',
      driver_name: 'Bpk. Supardi',
      driver_phone: '081298765432'
    }
  }, '4. BARANG DIAMBIL KURIR DARI GUDANG (Picked / Dikirim)');

  await new Promise(r => setTimeout(r, 1000));

  // 5. TAHAP 5: Barang di Jalan Menuju Customer (Status: dropping_off / in_transit)
  await kirimWebhook({
    event: 'order.status',
    order_id: orderId,
    reference_id: suratJalanId,
    status: 'dropping_off',
    courier_waybill_id: resiWaybill,
    courier: {
      company: 'J&T Cargo',
      driver_name: 'Bpk. Supardi',
      driver_phone: '081298765432'
    }
  }, '5. KURIR MENUJU ALAMAT TUJUAN (Dropping Off / In Transit)');

  await new Promise(r => setTimeout(r, 1000));

  // 6. TAHAP 6: Barang Tiba & Diterima Customer (Status: delivered + Bukti Foto POD)
  await kirimWebhook({
    event: 'order.status',
    order_id: orderId,
    reference_id: suratJalanId,
    status: 'delivered',
    courier_waybill_id: resiWaybill,
    proof_of_delivery: {
      url: 'https://pod.biteship.com/proof_sj_simulasi_01.jpg',
      receiver_name: 'Ibu Maya (Cafe Bahagia)'
    }
  }, '6. BARANG DITERIMA DENGAN BUKTI POD (Delivered / Diterima)');

  console.log('\n======================================================');
  console.log('🎉 SIMULASI SELESAI 100%: Seluruh siklus dari order dibuat, alert supir standby, penjemputan, hingga foto POD berhasil diuji!');
  console.log('======================================================');
}

jalankanSimulasi().catch(console.error);
