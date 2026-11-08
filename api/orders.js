// Form pesanan website -> Prospek baru di aplikasi Indopack Lestari (seperti website -> CRM lead di Odoo).
// Server menulis prospek dengan kunci service account (env FIREBASE_SERVICE_ACCOUNT di Vercel); Firestore rules
// tidak lagi mengizinkan publik menulis, jadi prospek hanya bisa masuk lewat API ini (di belakang Cloudflare).
// Daftar pesanan dilihat staf di aplikasi, bukan lewat API ini.
import { tokenAkses } from "./_googleAuth.js";

const PROSPEK_URL = "https://firestore.googleapis.com/v1/projects/indopack-lestari/databases/(default)/documents/prospek";

const teks = (v, max) => String(v ?? "").trim().slice(0, max);

export default async function handler(req, res) {
  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Access-Control-Allow-Methods", "POST, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type");

  if (req.method === "OPTIONS") {
    return res.status(200).end();
  }
  if (req.method !== "POST") {
    return res.status(405).json({ success: false, error: "Method Not Allowed" });
  }

  let body = req.body;
  if (typeof body === "string") {
    try {
      body = JSON.parse(body);
    } catch (e) {
      body = {};
    }
  }
  const nama = teks(body?.nama, 100);
  const qty = Math.max(0, Math.min(10000000, Math.round(Number(body?.quantity) || 0)));
  if (!nama || qty <= 0) {
    return res.status(400).json({ success: false, error: "Nama dan jumlah wajib diisi" });
  }
  const catatan = [
    "Pesan dari website",
    `${qty.toLocaleString("id-ID")} pcs`,
    teks(body.cupSize, 30),
    teks(body.cupType, 40),
    teks(body.material, 40),
    `Tutup: ${teks(body.lidType, 60) || "-"}`,
  ].filter(Boolean).join(" · ");
  const sekarang = String(Date.now());

  try {
    const token = await tokenAkses();
    const r = await fetch(PROSPEK_URL, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        fields: {
          nama: { stringValue: nama },
          sumber: { stringValue: "Website" },
          tahap: { stringValue: "Baru" },
          catatan: { stringValue: catatan.slice(0, 1000) },
          createdAt: { integerValue: sekarang },
          updatedAt: { integerValue: sekarang },
        },
      }),
    });
    if (!r.ok) {
      console.error("orders: Firestore menolak prospek", r.status, await r.text().catch(() => ""));
      return res.status(502).json({ success: false, error: "Pesanan belum tersimpan, silakan lanjut via WhatsApp" });
    }
    const doc = await r.json();
    return res.status(201).json({ success: true, message: "Pesanan berhasil diterima", orderId: String(doc.name || "").split("/").pop() });
  } catch (err) {
    console.error("orders: gagal menyimpan prospek", err?.message || err);
    return res.status(500).json({ success: false, error: "Pesanan belum tersimpan, silakan lanjut via WhatsApp" });
  }
}
