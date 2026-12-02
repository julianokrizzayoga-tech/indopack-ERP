const kurirTarif = 'jne,jnt,jntcargo,sicepat,anteraja,pos,tiki,ninja,wahana,lion,sentralcargo,lalamove,deliveree';

function gagal(status, message) {
  throw Object.assign(new Error(message), { status });
}

function wajib(teks, label, pola = /\S/) {
  if (typeof teks !== 'string' || !pola.test(teks.trim())) {
    gagal(400, `${label} tidak valid.`);
  }
  return teks.trim();
}

const kodePos = (teks) => Number(wajib(teks, 'Kode pos', /^\d{5}$/));
const kodeKurir = (teks) => wajib(teks, 'Kode kurir', /^[a-z0-9_-]+$/);

function barang(items) {
  if (!Array.isArray(items) || items.length === 0) gagal(400, 'Rincian koli wajib diisi.');
  return items.map((item) => {
    const { name, value, quantity, weight, length, width, height } = item ?? {};
    if (!Number.isSafeInteger(value) || value < 0 ||
        ![quantity, weight, length, width, height].every((n) => Number.isSafeInteger(n) && n > 0)) {
      gagal(400, 'Nilai, jumlah, berat, atau dimensi koli tidak valid.');
    }
    return { name: wajib(name, 'Nama koli'), value, quantity, weight, length, width, height };
  });
}

function pihak(prefix, data) {
  return {
    [`${prefix}_contact_name`]: wajib(data?.nama, 'Nama kontak'),
    [`${prefix}_contact_phone`]: wajib(data?.telp, 'Nomor kontak'),
    [`${prefix}_address`]: wajib(data?.alamat, 'Alamat'),
    [`${prefix}_postal_code`]: kodePos(data?.kodePos),
  };
}

export async function layaniOngkir(body, { apiKey = process.env.BITESHIP_API_KEY, fetcher = fetch } = {}) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) gagal(400, 'Permintaan ongkir tidak valid.');
  if (!apiKey?.trim()) gagal(503, 'API BiteShip belum dikonfigurasi di VPS.');

  async function kirim(path, payload) {
    const respons = await fetcher(`https://api.biteship.com/v1/${path}`, {
      method: payload ? 'POST' : 'GET',
      headers: { Authorization: apiKey.trim(), 'Content-Type': 'application/json' },
      body: payload ? JSON.stringify(payload) : undefined,
      signal: AbortSignal.timeout(10000),
      redirect: 'error',
    });
    const data = await respons.json();
    if (!respons.ok || data.success !== true) {
      if (Number(data.code) === 40002060) {
        gagal(409, 'Nomor surat jalan sudah pernah dipakai untuk order BiteShip. Periksa order tersebut di dashboard BiteShip.');
      }
      // Pesan upstream bisa berisi data kontak. Kirim kode saja untuk tindak lanjut.
      const kode = Number.isSafeInteger(Number(data.code)) && data.code ? ` Kode BiteShip ${Number(data.code)}.` : '';
      gagal(respons.status === 429 ? 429 : 502, `Permintaan BiteShip gagal.${kode}`);
    }
    return data;
  }

  if (body.pesan === true) {
    const order = await kirim('orders', {
      ...pihak('origin', body.asal),
      ...pihak('destination', body.tujuan),
      courier_company: kodeKurir(body.kurir),
      courier_type: wajib(body.layanan, 'Layanan', /^[a-zA-Z0-9_-]+$/),
      delivery_type: 'now',
      origin_collection_method: 'pickup',
      reference_id: wajib(body.referensi, 'Nomor surat jalan'),
      order_note: typeof body.catatan === 'string' ? body.catatan : '',
      items: barang(body.items),
    });
    if (!order.id) gagal(502, 'ID order belum dikembalikan. Periksa dashboard BiteShip sebelum mencoba lagi.');
    return { id: order.id, resi: order.courier?.waybill_id ?? '', harga: order.price, status: order.status };
  }
  if (body.batal === true) {
    const id = wajib(body.id, 'ID order', /^[a-zA-Z0-9_-]+$/);
    await kirim(`orders/${id}/cancel`, {
      cancellation_reason_code: 'others',
      cancellation_reason: wajib(body.alasan, 'Alasan pembatalan'),
    });
    return { success: true };
  }
  if (body.lacak === true) {
    const resi = encodeURIComponent(wajib(body.resi, 'Resi', /^[a-zA-Z0-9_-]+$/));
    const data = await kirim(`trackings/${resi}/couriers/${kodeKurir(body.kurir)}`);
    return {
      status: data.status,
      riwayat: (data.history ?? []).map((h) => ({ waktu: h.updated_at, catatan: h.note })),
    };
  }
  if (body.area === true) {
    const query = new URLSearchParams({ countries: 'ID', input: wajib(body.q, 'Pencarian wilayah'), type: 'single' });
    const data = await kirim(`maps/areas?${query}`);
    return {
      wilayah: (data.areas ?? []).map((a) => ({
        id: a.id,
        kecamatan: a.administrative_division_level_3_name,
        kota: a.administrative_division_level_2_name,
        provinsi: a.administrative_division_level_1_name,
        kodePos: a.postal_code,
      })),
    };
  }

  const data = await kirim('rates/couriers', {
    origin_postal_code: kodePos(body.asal),
    destination_postal_code: kodePos(body.tujuan),
    couriers: kurirTarif,
    items: barang(body.items),
  });
  return {
    tarif: (data.pricing ?? []).map((t) => ({
      kurir: t.courier_name,
      kode: t.courier_code,
      layanan: t.courier_service_name,
      kodeLayanan: t.courier_service_code,
      harga: t.price,
      estimasi: t.duration,
    })),
  };
}

const PRIORITAS_STATUS_SJ = {
  DIJADWALKAN: 1,
  DIKIRIM: 2,
  DITERIMA: 3,
  BATAL: 3,
};

/// Proses event webhook BiteShip (`order.status`, `order.waybill_id`) secara idempoten.
/// - Mengupdate resi, status Surat Jalan, nama penerima, dan URL foto POD (bila tersedia dari kurir).
/// - Mencegah regresi status (mis. webhook telat tidak menurunkan DITERIMA kembali ke DIKIRIM).
/// - TIDAK otomatis melunasi invoice barang (karena COD ongkir/DFOD hanya membayar ongkir ke kurir).
export function prosesWebhookBiteship(payload, { stateMap = null } = {}) {
  const body = payload ?? {};
  const event = String(body.event || '').trim();
  const orderId = String(body.order_id || body.id || '').trim();
  const waybill = String(body.courier_waybill_id || body.waybill_id || '').trim() || null;
  const rawStatus = String(body.status || '').trim().toLowerCase();
  const podUrl = String(body.proof_of_delivery?.url || body.proof_of_delivery_url || body.courier_link || '').trim() || null;
  const penerima = String(body.proof_of_delivery?.receiver_name || body.receiver_name || '').trim() || null;

  if (!orderId) {
    gagal(400, 'Payload webhook BiteShip wajib menyertakan order_id.');
  }

  let statusSj = 'DIJADWALKAN';
  if (['picked', 'dropping_off', 'in_transit', 'out_for_delivery'].includes(rawStatus)) {
    statusSj = 'DIKIRIM';
  } else if (rawStatus === 'delivered') {
    statusSj = 'DITERIMA';
  } else if (['cancelled', 'rejected', 'disposed', 'returned'].includes(rawStatus)) {
    statusSj = 'BATAL';
  }

  const prev = stateMap?.get(orderId) || null;
  const prevPrio = prev ? (PRIORITAS_STATUS_SJ[prev.statusSj] || 0) : 0;
  const nextPrio = PRIORITAS_STATUS_SJ[statusSj] || 0;
  const statusFinal = prev && nextPrio < prevPrio ? prev.statusSj : statusSj;

  const hasil = {
    event: event || 'order.status',
    orderId,
    waybill: waybill || prev?.waybill || null,
    rawStatus: rawStatus || prev?.rawStatus || 'confirmed',
    statusSj: statusFinal,
    penerima: penerima || prev?.penerima || null,
    podUrl: podUrl || prev?.podUrl || null,
    lunasInvoiceBarangOtomatis: false,
    updatedAt: new Date().toISOString(),
  };

  if (stateMap) stateMap.set(orderId, hasil);
  return hasil;
}
