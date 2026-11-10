// Vercel Serverless Function to manage store products across all clients (Web, Mobile Browser, & Flutter App)
// Persists permanently to Google Cloud Firestore (indopack-lestari -> storefront/products) + local /tmp cache
import fs from "fs";
import path from "path";
import { bearer, bacaDokumen, simpanDokumen } from "./_storefront.js";

const TMP_PRODUCTS_FILE = path.join("/tmp", "indopack_products.json");
const FIRESTORE_DOC_URL =
  "https://firestore.googleapis.com/v1/projects/indopack-lestari/databases/(default)/documents/storefront/products";

const DEFAULT_SIZE_IMAGES = {
  "8 oz": "/assets/cup_8oz.jpeg",
  "12 oz": "/assets/cup_12oz.jpeg",
  "14 oz": "/assets/cup_14oz.jpeg",
  "16 oz": "/assets/cup_16oz.jpeg",
  "18 oz": "/assets/cup_18oz.jpeg",
  "22 oz": "/assets/cup_22oz.jpeg",
};

const INITIAL_DEFAULT_PRODUCTS = [
  {
    id: "CUP-16-PP-OVAL",
    kodeBarang: "CUP-16-PP-OVAL",
    name: "Cup PP 16oz Oval Terlaris",
    nama: "Cup PP 16oz Oval Terlaris",
    size: "16 oz",
    ukuran: "16 oz",
    sizes: ["8 oz", "12 oz", "14 oz", "16 oz", "18 oz", "22 oz"],
    material: "PP Bening",
    materials: ["PP Bening", "PP Dof", "PET Kristal", "Paper Cup"],
    price: 750,
    harga: 750,
    moq: "MOQ 1.000 pcs",
    tag: "Baru",
    desc: "Cup berkualitas tinggi food grade untuk cafe & UMKM.",
    lids: ["Dome Lid 95mm (Cembung)", "Flat Lid 95mm (Datar)", "Strawless Lid (Kopi Panas/Cold Foam)"],
    straws: [],
    img: "/assets/cup_16oz.jpeg",
    fotoUrl: "/assets/cup_16oz.jpeg",
    img2: "/assets/cup2.jpeg",
    fotoUrl2: "/assets/cup2.jpeg",
    img3: "/assets/cup3.jpeg",
    fotoUrl3: "/assets/cup3.jpeg",
    images: ["/assets/cup_16oz.jpeg", "/assets/cup2.jpeg", "/assets/cup3.jpeg"],
    sizeImages: DEFAULT_SIZE_IMAGES,
    lidImg: "",
    lidFotoUrl: "",
    active: true,
    aktif: true,
  },
];

const isDummyProduct = (p) => {
  if (!p) return true;
  if (p.isDummy === true) return true;
  if (p.id === 1 || p.id === 2 || p.id === 3 || p.id === 4 || p.id === 5 || p.id === 6) return true;
  if (typeof p.id === "string") {
    if (
      p.id.startsWith("dummy-") ||
      p.id.startsWith("prod-pp-") ||
      p.id.startsWith("prod-pet-") ||
      p.id.startsWith("prod-paper-")
    ) {
      return true;
    }
  }
  return false;
};


let globalProducts = [...INITIAL_DEFAULT_PRODUCTS];

async function loadProducts() {
  // Simpan semua (termasuk yang disembunyikan); yang tampil di web disaring saat GET.
  try {
    const list = await bacaDokumen("products");
    if (list) {
      globalProducts = list.filter((x) => x && !isDummyProduct(x));
      try {
        fs.writeFileSync(TMP_PRODUCTS_FILE, JSON.stringify(globalProducts), "utf-8");
      } catch (_) {}
      return globalProducts;
    }
  } catch (e) {
    console.warn("Could not load products from Firestore:", e.message);
  }
  try {
    if (fs.existsSync(TMP_PRODUCTS_FILE)) {
      const parsed = JSON.parse(fs.readFileSync(TMP_PRODUCTS_FILE, "utf-8"));
      if (Array.isArray(parsed) && parsed.length > 0) globalProducts = parsed.filter((x) => x && !isDummyProduct(x));
    }
  } catch (e) {
    console.warn("Could not load products from /tmp:", e.message);
  }
  return globalProducts;
}

// Tulis ke Firestore dengan token staf dulu; cache lokal baru diganti kalau berhasil.
async function persistProducts(items, idToken) {
  await simpanDokumen("products", items, idToken);
  globalProducts = items;
  try {
    fs.writeFileSync(TMP_PRODUCTS_FILE, JSON.stringify(items), "utf-8");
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

  await loadProducts();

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
    const items = semua ? globalProducts : globalProducts.filter((x) => x.active !== false && x.aktif !== false);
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
        const clean = body.filter((p) => p && !isDummyProduct(p));
        if (clean.length > 0) {
          await persistProducts(clean, idToken);
        }
        return res.status(200).json({ success: true, data: globalProducts });
      }

      const nameVal = body?.name || body?.nama;
      if (!body || !nameVal) {
        return res.status(400).json({ success: false, error: "Data produk tidak lengkap" });
      }

      const sizeVal = body.size || body.ukuran || "16 oz";
      const imgVal = body.img || body.fotoUrl || DEFAULT_SIZE_IMAGES[sizeVal] || "/assets/cup_16oz.jpeg";
      const img2Val = body.img2 || body.fotoUrl2 || "/assets/cup2.jpeg";
      const img3Val = body.img3 || body.fotoUrl3 || "/assets/cup3.jpeg";

      const newProduct = {
        id: body.id || `cup-${Date.now()}`,
        kodeBarang: body.kodeBarang || body.id || `cup-${Date.now()}`,
        name: nameVal,
        nama: nameVal,
        size: sizeVal,
        ukuran: sizeVal,
        sizes:
          Array.isArray(body.sizes) && body.sizes.length > 0
            ? body.sizes
            : ["8 oz", "12 oz", "14 oz", "16 oz", "18 oz", "22 oz"],
        material: body.material || "PP Bening",
        materials: Array.isArray(body.materials) ? body.materials : [body.material || "PP Bening"],
        price: Number(body.price ?? body.harga) || 0,
        harga: Number(body.harga ?? body.price) || 0,
        moq: body.moq || "MOQ 1.000 pcs",
        tag: body.tag || "",
        desc: body.desc || nameVal,
        lids:
          Array.isArray(body.lids) && body.lids.length > 0
            ? body.lids
            : ["Flat Lid 95mm", "Dome Lid 95mm"],
        straws: [],
        img: imgVal,
        fotoUrl: imgVal,
        img2: img2Val,
        fotoUrl2: img2Val,
        img3: img3Val,
        fotoUrl3: img3Val,
        images: Array.isArray(body.images)
          ? body.images
          : [imgVal, img2Val, img3Val].filter(Boolean),
        sizeImages:
          body.sizeImages && typeof body.sizeImages === "object"
            ? { ...DEFAULT_SIZE_IMAGES, ...body.sizeImages }
            : { ...DEFAULT_SIZE_IMAGES },
        lidImg: body.lidImg || body.lidFotoUrl || "",
        lidFotoUrl: body.lidFotoUrl || body.lidImg || "",
        active: body.active !== false && body.aktif !== false,
        aktif: body.aktif !== false && body.active !== false,
      };

      const updated = [
        newProduct,
        ...globalProducts.filter((p) => String(p.id) !== String(newProduct.id)),
      ];
      await persistProducts(updated, idToken);
      return res.status(201).json({ success: true, data: globalProducts, item: newProduct });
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
        const clean = body.filter((p) => p && !isDummyProduct(p));
        await persistProducts(clean, idToken);
        return res.status(200).json({ success: true, data: globalProducts });
      }
      return res.status(400).json({ success: false, error: "Format data salah" });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  }

  if (req.method === "DELETE") {
    const { id } = req.query;
    if (id) try {
      const updated = globalProducts.filter((p) => String(p.id) !== String(id));
      await persistProducts(updated, idToken);
      return res.status(200).json({ success: true, data: globalProducts });
    } catch (err) {
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  }

  return res.status(405).json({ success: false, error: "Method Not Allowed" });
}
