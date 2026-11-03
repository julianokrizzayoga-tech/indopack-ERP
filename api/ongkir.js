// Cek ongkir Biteship (J&T Cargo dan kurir lain) untuk staf aplikasi Indopack Lestari.
// Kunci API hanya di env server BITESHIP_API_KEY, tidak pernah dikirim ke HP.
// Hanya staf: token login Firebase dari header Authorization dicek dengan membaca staf/daftar (aturan isStaff()).
import { bearer } from "./_storefront.js";

const STAF_URL = "https://firestore.googleapis.com/v1/projects/indopack-lestari/databases/(default)/documents/staf/daftar";
const KURIR = "jntcargo,jnt,jne,sicepat,anteraja,lion,sentralcargo,wahana,pos";

const angka = (v, min, max) => Math.max(min, Math.min(max, Math.round(Number(v) || 0)));
const kodePos = (v) => (/^\d{5}$/.test(String(v ?? "").trim()) ? Number(String(v).trim()) : null);

export default async function handler(req, res) {
  if (req.method !== "POST") {
    return res.status(405).json({ error: "Method Not Allowed" });
  }
  const token = bearer(req);
  if (!token) {
    return res.status(401).json({ error: "Login sebagai staf dulu" });
  }
  // 404 = staf sah tapi dokumen belum ada; 401/403 = bukan staf.
  const cek = await fetch(STAF_URL, { headers: { Authorization: `Bearer ${token}` } });
  if (cek.status !== 200 && cek.status !== 404) {
    return res.status(403).json({ error: "Akses ditolak: login sebagai staf Indopack" });
  }
  const key = process.env.BITESHIP_API_KEY;
  if (!key) {
    return res.status(503).json({ error: "Kunci Biteship belum dipasang di server (BITESHIP_API_KEY)" });
  }

  let body = req.body;
  if (typeof body === "string") {
    try {
      body = JSON.parse(body);
    } catch (e) {
      body = {};
    }
  }
  // Lacak resi (pelacakan publik Biteship, juga untuk resi yang dibuat di loket ekspedisi).
  if (body?.lacak) {
    const resi = String(body.resi ?? "").trim(), kurir = String(body.kurir ?? "").trim().toLowerCase();
    if (!/^[A-Za-z0-9-]{4,40}$/.test(resi) || !/^[a-z_]{2,20}$/.test(kurir)) {
      return res.status(400).json({ error: "No. resi atau kurir tidak valid" });
    }
    const r = await fetch(`https://api.biteship.com/v1/trackings/${encodeURIComponent(resi)}/couriers/${encodeURIComponent(kurir)}`, {
      headers: { authorization: key },
    });
    const data = await r.json().catch(() => ({}));
    if (!r.ok || data?.success === false) {
      return res.status(502).json({ error: `Biteship: ${data?.error || r.status}` });
    }
    const riwayat = (data.history || [])
      .map((h) => ({ t: String(h.updated_at || ""), catatan: h.note || h.status || "" }))
      .sort((a, b) => b.t.localeCompare(a.t))
      .map((h) => ({ waktu: h.t.replace("T", " ").slice(0, 16), catatan: h.catatan }));
    return res.status(200).json({ status: data.status || "", riwayat });
  }

  // Cari wilayah (kecamatan + kode pos) untuk isian alamat; Maps API Biteship.
  if (body?.area) {
    const q = String(body.q ?? "").trim().slice(0, 60);
    if (q.length < 3) {
      return res.status(400).json({ error: "Ketik minimal 3 huruf" });
    }
    const url = `https://api.biteship.com/v1/maps/areas?countries=ID&type=single&input=${encodeURIComponent(q)}`;
    const r = await fetch(url, { headers: { authorization: key } });
    const data = await r.json().catch(() => ({}));
    if (!r.ok || data?.success === false) {
      return res.status(502).json({ error: `Biteship: ${data?.error || r.status}` });
    }
    const wilayah = (data.areas || []).slice(0, 20).map((a) => ({
      id: a.id,
      kecamatan: a.administrative_division_level_3_name || "",
      kota: a.administrative_division_level_2_name || "",
      provinsi: a.administrative_division_level_1_name || "",
      kodePos: String(a.postal_code ?? ""),
    }));
    return res.status(200).json({ wilayah });
  }

  // Batalkan order Biteship (sebelum dijemput).
  if (body?.batal) {
    const id = String(body.id ?? "").trim();
    if (!/^[A-Za-z0-9]{6,40}$/.test(id)) {
      return res.status(400).json({ error: "ID order tidak valid" });
    }
    const r = await fetch(`https://api.biteship.com/v1/orders/${id}/cancel`, {
      method: "POST",
      headers: { authorization: key, "Content-Type": "application/json" },
      body: JSON.stringify({ cancellation_reason_code: "others", cancellation_reason: String(body.alasan ?? "Dibatalkan admin").slice(0, 120) }),
    });
    const data = await r.json().catch(() => ({}));
    if (!r.ok || data?.success === false) {
      return res.status(502).json({ error: `Biteship: ${data?.error || r.status}` });
    }
    return res.status(200).json({ status: data.status || "cancelled" });
  }

  const items = (Array.isArray(body?.items) ? body.items : []).slice(0, 50).map((i) => ({
    name: String(i?.name ?? "Barang").slice(0, 80),
    value: angka(i?.value, 0, 1e9),
    quantity: angka(i?.quantity, 1, 10000),
    weight: angka(i?.weight, 1, 1e6),
    length: angka(i?.length, 1, 500),
    width: angka(i?.width, 1, 500),
    height: angka(i?.height, 1, 500),
  }));

  // Pesan pengiriman + jemput lewat Biteship; ongkir dipotong dari saldo Biteship.
  if (body?.pesan) {
    const teks = (v, max) => String(v ?? "").trim().slice(0, max);
    const pihak = (p) => ({ nama: teks(p?.nama, 80), telp: teks(p?.telp, 20).replace(/[^\d+]/g, ""), alamat: teks(p?.alamat, 300), kodePos: kodePos(p?.kodePos) });
    const a = pihak(body.asal), t = pihak(body.tujuan);
    const kurir = teks(body.kurir, 20).toLowerCase(), layanan = teks(body.layanan, 30).toLowerCase();
    if (!a.nama || !a.telp || !a.alamat || !a.kodePos || !t.nama || !t.telp || !t.alamat || !t.kodePos) {
      return res.status(400).json({ error: "Nama, telepon, alamat, dan kode pos pengirim & penerima wajib lengkap" });
    }
    if (!/^[a-z_]{2,20}$/.test(kurir) || !/^[a-z0-9_]{1,30}$/.test(layanan) || !items.length) {
      return res.status(400).json({ error: "Kurir, layanan, atau barang tidak valid" });
    }
    const r = await fetch("https://api.biteship.com/v1/orders", {
      method: "POST",
      headers: { authorization: key, "Content-Type": "application/json" },
      body: JSON.stringify({
        shipper_contact_name: a.nama,
        shipper_contact_phone: a.telp,
        origin_contact_name: a.nama,
        origin_contact_phone: a.telp,
        origin_address: a.alamat,
        origin_postal_code: a.kodePos,
        destination_contact_name: t.nama,
        destination_contact_phone: t.telp,
        destination_address: t.alamat,
        destination_postal_code: t.kodePos,
        courier_company: kurir,
        courier_type: layanan,
        delivery_type: "now",
        reference_id: teks(body.referensi, 50),
        order_note: teks(body.catatan, 200),
        items,
      }),
    });
    const data = await r.json().catch(() => ({}));
    if (!r.ok || data?.success === false) {
      return res.status(502).json({ error: `Biteship: ${data?.error || r.status}` });
    }
    return res.status(200).json({
      id: data.id,
      resi: data.courier?.waybill_id || "",
      tracking: data.courier?.tracking_id || "",
      harga: data.price ?? 0,
      status: data.status || "",
    });
  }

  const asal = kodePos(body?.asal), tujuan = kodePos(body?.tujuan);
  if (!asal || !tujuan) {
    return res.status(400).json({ error: "Kode pos asal dan tujuan harus 5 angka" });
  }
  if (!items.length) {
    return res.status(400).json({ error: "Tidak ada barang" });
  }

  const r = await fetch("https://api.biteship.com/v1/rates/couriers", {
    method: "POST",
    headers: { authorization: key, "Content-Type": "application/json" },
    body: JSON.stringify({ origin_postal_code: asal, destination_postal_code: tujuan, couriers: KURIR, items }),
  });
  const data = await r.json().catch(() => ({}));
  if (!r.ok || data?.success === false) {
    return res.status(502).json({ error: `Biteship: ${data?.error || r.status}` });
  }
  const tarif = (data.pricing || [])
    .map((p) => ({
      kurir: p.courier_name,
      kode: p.courier_code,
      layanan: p.courier_service_name,
      kodeLayanan: p.courier_service_code,
      harga: p.price,
      estimasi: p.duration || "",
    }))
    .sort((a, b) => a.harga - b.harga);
  return res.status(200).json({ tarif });
}
