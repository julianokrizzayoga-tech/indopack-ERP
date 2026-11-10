// Vercel Serverless Function to manage partner brands across all clients (Web, Mobile Browser, & Flutter App)
// Persists permanently to Google Cloud Firestore (indopack-lestari -> storefront/brands) + local /tmp cache
import fs from "fs";
import path from "path";
import { bearer, bacaDokumen, simpanDokumen } from "./_storefront.js";

const TMP_BRANDS_FILE = path.join("/tmp", "indopack_brands.json");
const FIRESTORE_DOC_URL =
  "https://firestore.googleapis.com/v1/projects/indopack-lestari/databases/(default)/documents/storefront/brands";

const INITIAL_DEFAULT_BRANDS = [
  {
    id: "brand-ipl-partner-1",
    name: "IndoPack Partner",
    type: "Coffee Shop & Beverage",
    city: "Jakarta",
    logo: "/assets/logo_mitra_ipl.png",
    active: true,
  },
  {
    id: "brand-ipl-partner-2",
    name: "IndoPack Lestari",
    type: "Trusted Packaging Partner",
    city: "Indonesia",
    logo: "/assets/logo_ipl.png",
    active: true,
  },
];

const DUMMY_BRAND_NAMES = [
  "Kopi Kenangan Senja",
  "Boba Time Official",
  "Roastery Nusantara",
  "Warung Kopi Ojo Lali",
  "Es Teh Nirmala",
  "Kedai Susu Murni",
  "Teman Nongkrong",
  "Daily Matcha Bar",
];

const isDummyBrand = (b) => {
  if (!b) return true;
  if (DUMMY_BRAND_NAMES.includes(b.name)) return true;
  if (String(b.id).match(/^b[1-8]$/)) return true;
  return false;
};


let globalBrands = [...INITIAL_DEFAULT_BRANDS];

async function loadBrands() {
  // Simpan semua (termasuk yang disembunyikan); yang tampil di web disaring saat GET.
  try {
    const list = await bacaDokumen("brands");
    if (list) {
      globalBrands = list.filter((x) => x && !isDummyBrand(x));
      try {
        fs.writeFileSync(TMP_BRANDS_FILE, JSON.stringify(globalBrands), "utf-8");
      } catch (_) {}
      return globalBrands;
    }
  } catch (e) {
    console.warn("Could not load brands from Firestore:", e.message);
  }
  try {
    if (fs.existsSync(TMP_BRANDS_FILE)) {
      const parsed = JSON.parse(fs.readFileSync(TMP_BRANDS_FILE, "utf-8"));
      if (Array.isArray(parsed) && parsed.length > 0) globalBrands = parsed.filter((x) => x && !isDummyBrand(x));
    }
  } catch (e) {
    console.warn("Could not load brands from /tmp:", e.message);
  }
  return globalBrands;
}

// Tulis ke Firestore dengan token staf dulu; cache lokal baru diganti kalau berhasil.
async function persistBrands(items, idToken) {
  await simpanDokumen("brands", items, idToken);
  globalBrands = items;
  try {
    fs.writeFileSync(TMP_BRANDS_FILE, JSON.stringify(items), "utf-8");
  } catch (_) {}
}

export default async function handler(req, res) {
  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type, Authorization");
  res.setHeader("Cache-Control", "no-store, max-age=0");

  if (req.method === "OPTIONS") {
    return res.status(200).end();
  }

  await loadBrands();

  if (req.method === "GET") {
    // ?all=1 untuk admin (termasuk yang disembunyikan); pengunjung hanya melihat yang aktif.
    const semua = req.query?.all === "1";
    if (semua) {
      res.setHeader("Cache-Control", "no-store, max-age=0");
    } else {
      // Edge cache Cloudflare & Vercel: 5 menit (s-maxage=300), stale-while-revalidate 10 menit
      res.setHeader("Cache-Control", "public, s-maxage=300, stale-while-revalidate=600");
    }
    const limit = Math.max(1, Math.min(100, Number(req.query?.limit) || 50));
    const items = semua ? globalBrands : globalBrands.filter((x) => x.active !== false && x.aktif !== false);
    return res.status(200).json({ success: true, data: items.slice(0, limit) });
  }

  const idToken = bearer(req);
  if (!idToken) {
    return res.status(401).json({ success: false, error: "Login staf diperlukan untuk mengubah data" });
  }

  if (req.method === "POST") {
    try {
      let body = req.body;
      if (typeof body === "string") {
        try {
          body = JSON.parse(body);
        } catch (e) {
          body = {};
        }
      }

      if (Array.isArray(body)) {
        const cleanList = body.filter((b) => b && !isDummyBrand(b));
        if (cleanList.length > 0) {
          await persistBrands(cleanList, idToken);
        }
        return res.status(200).json({ success: true, data: globalBrands });
      }

      if (!body || (!body.name && !body.logo)) {
        return res.status(400).json({ success: false, error: "Nama atau logo brand harus diisi" });
      }

      const newBrand = {
        id: body.id || `b-${Date.now()}`,
        name: body.name || "Mitra IndoPack",
        type: body.type || "Cafe & Beverage",
        city: body.city || "Indonesia",
        logo: body.logo || "/assets/logo_mitra_ipl.png",
        active: body.active !== false,
      };

      const updated = [newBrand, ...globalBrands.filter((b) => String(b.id) !== String(newBrand.id))];
      await persistBrands(updated, idToken);
      return res.status(201).json({ success: true, data: globalBrands, item: newBrand });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  }

  if (req.method === "PUT") {
    try {
      let body = req.body;
      if (typeof body === "string") {
        try {
          body = JSON.parse(body);
        } catch (e) {
          body = [];
        }
      }
      if (Array.isArray(body)) {
        const cleanList = body.filter((b) => b && !isDummyBrand(b));
        await persistBrands(cleanList, idToken);
        return res.status(200).json({ success: true, data: globalBrands });
      }
      return res.status(400).json({ success: false, error: "Format data salah" });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  }

  if (req.method === "DELETE") {
    const { id } = req.query;
    if (id) try {
      const updated = globalBrands.filter((b) => String(b.id) !== String(id));
      await persistBrands(updated, idToken);
      return res.status(200).json({ success: true, data: globalBrands });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  }

  return res.status(405).json({ success: false, error: "Method Not Allowed" });
}
