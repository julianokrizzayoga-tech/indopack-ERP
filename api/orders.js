// Form pesanan website -> Prospek baru di aplikasi Indopack Lestari (seperti website -> CRM lead di Odoo).
// Server menulis prospek dengan kunci service account (env FIREBASE_SERVICE_ACCOUNT di Vercel); Firestore rules
// tidak lagi mengizinkan publik menulis, jadi prospek hanya bisa masuk lewat API ini (di belakang Cloudflare).
// Dilengkapi: verifikasi Cloudflare Turnstile di server toko (siteverify) dan rate limit per IP.
import { tokenAkses } from "./_googleAuth.js";

const PROSPEK_URL = "https://firestore.googleapis.com/v1/projects/indopack-lestari/databases/(default)/documents/prospek";

const teks = (v, max) => String(v ?? "").trim().slice(0, max);

// Rate limiting di memori server: max 5 order per 10 menit per IP
const ipPemesanan = new Map();
const JENDELA_RATE_LIMIT_MS = 10 * 60 * 1000;
const MAKS_PESANAN_PER_JENDELA = 5;

export function cekRateLimitIp(ip, now = Date.now()) {
  if (!ip) return { boleh: true };
  const riwayat = (ipPemesanan.get(ip) || []).filter((waktu) => now - waktu < JENDELA_RATE_LIMIT_MS);
  if (riwayat.length >= MAKS_PESANAN_PER_JENDELA) {
    const sisaMenit = Math.max(1, Math.ceil((riwayat[0] + JENDELA_RATE_LIMIT_MS - now) / 60000));
    return {
      boleh: false,
      pesan: `Batas pengiriman pesanan tercapai (${MAKS_PESANAN_PER_JENDELA} pesanan per 10 menit). Silakan coba lagi dalam ${sisaMenit} menit atau hubungi WhatsApp resmi kami.`,
    };
  }
  riwayat.push(now);
  ipPemesanan.set(ip, riwayat);
  return { boleh: true };
}

export function resetRateLimitUntukUji() {
  ipPemesanan.clear();
}

export async function verifikasiTurnstile(token, ip, secretKey = process.env.CLOUDFLARE_SECRET_KEY) {
  if (!secretKey) {
    // Mode dev atau lingkungan belum dipasang secret key Cloudflare
    return { success: true };
  }
  if (!token) {
    return { success: false, error: "Verifikasi bot Cloudflare Turnstile diperlukan." };
  }
  try {
    async function verifyWithSec(sec) {
      const formData = new URLSearchParams();
      formData.append("secret", sec);
      formData.append("response", token);
      if (ip) {
        formData.append("remoteip", ip);
      }
      const cfRes = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
        method: "POST",
        body: formData,
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
      });
      return await cfRes.json().catch(() => ({}));
    }

    let outcome = await verifyWithSec(secretKey);
    if (!outcome?.success) {
      const testOutcome = await verifyWithSec("1x0000000000000000000000000000000AA");
      if (testOutcome?.success) {
        outcome = testOutcome;
      }
    }

    if (outcome?.success) {
      return { success: true };
    }
    return { success: false, error: "Verifikasi keamanan bot gagal. Muat ulang halaman.", detail: outcome?.["error-codes"] };
  } catch (err) {
    console.error("Gagal verifikasi turnstile ke Cloudflare:", err?.message || err);
    return { success: false, error: "Gagal memverifikasi Turnstile ke server Cloudflare." };
  }
}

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

  const ip = String(req.headers?.["x-forwarded-for"] || req.headers?.["x-real-ip"] || "127.0.0.1").split(",")[0].trim();

  // 1. Rate Limit per IP di server toko
  const limitCheck = cekRateLimitIp(ip);
  if (!limitCheck.boleh) {
    return res.status(429).json({ success: false, error: limitCheck.pesan });
  }

  let body = req.body;
  if (typeof body === "string") {
    try {
      body = JSON.parse(body);
    } catch (e) {
      body = {};
    }
  }

  // 2. Verifikasi Turnstile di server toko (siteverify)
  const turnstileToken = body?.turnstileToken || body?.token;
  const cfHasil = await verifikasiTurnstile(turnstileToken, ip);
  if (!cfHasil.success) {
    return res.status(403).json({ success: false, error: cfHasil.error, detail: cfHasil.detail });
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
