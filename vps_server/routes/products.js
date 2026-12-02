import express from 'express';
import { randomUUID } from 'node:crypto';
import { requireRole } from '../middleware/security.js';
import { pgWithAdvisoryLock } from '../db/postgres.js';
import { dbAll, dbUpsert } from '../db/sqlite.js';
import { listJournalEntries, postJournalEntry } from '../utils/doubleEntry.js';
import multer from 'multer';
import * as XLSX from 'xlsx';
import { readJSON, writeJSON, DATA_PATHS, addNotification, addAuditLog, addRestockLog } from '../utils/dataHelpers.js';

const router = express.Router();

function canViewCostFields(req) {
  return req.userRole === 'owner' || req.userRole === 'admin';
}

function sanitizeProductForRole(req, product) {
  if (!product || typeof product !== 'object' || canViewCostFields(req)) return product;
  const role = String(req.userRole || '').toLowerCase();
  if (role === 'operator') {
    const {
      costPrice, hpp, modalCup, hargaBeli, hargaBeliTerakhir,
      fifoBatches, price, harga, hargaJual, margin, nilaiStok,
      ...safeOp
    } = product;
    return safeOp;
  }
  // Publik / tidak terautentikasi: sembunyikan seluruh stok, HPP, supplier, dan catatan impor internal.
  const {
    stock, stockQty, stokFisik, stokReservasi, minStock, reorderPoint,
    costPrice, hpp, modalCup, hargaBeli, hargaBeliTerakhir, fifoBatches,
    supplier, supplierId, supplierName, margin, nilaiStok,
    importNote, importSource,
    ...safePub
  } = product;
  const desc = String(safePub.description || '').trim();
  if (/^import\s*excel\s*:/i.test(desc)) {
    safePub.description = '';
  }
  safePub.inStock = Number(product.stock || 0) > 0;
  return safePub;
}

// Multer in-memory storage for Excel file upload
const storage = multer.memoryStorage();
const upload = multer({
  storage,
  limits: { fileSize: 5 * 1024 * 1024 }, // 5MB max
  fileFilter: (req, file, cb) => {
    if (file.originalname.match(/\.(xlsx|xls)$/i)) {
      cb(null, true);
    } else {
      cb(new Error('Format file tidak didukung! Hanya file .xlsx atau .xls yang diperbolehkan.'));
    }
  }
});

// Helper: Normalize & extract row fields from Excel row object
function extractRowData(row) {
  const normalized = {};
  for (const [key, val] of Object.entries(row)) {
    if (key !== undefined && key !== null) {
      const cleanKey = String(key).trim().toLowerCase().replace(/[\s_\-.]+/g, '');
      normalized[cleanKey] = val;
    }
  }

  const no = normalized['no'] || normalized['nomor'] || '';
  const namaBarang = normalized['namabarang'] || normalized['nama'] || normalized['name'] || normalized['barang'] || '';
  const merk = normalized['merk'] || normalized['brand'] || '';
  const material = normalized['material'] || normalized['bahan'] || '';
  const bottomType = normalized['bottomtype'] || normalized['bottom'] || normalized['tipebottom'] || '';
  const model = normalized['model'] || normalized['tipe'] || '';
  const ukuran = normalized['ukuran'] || normalized['size'] || '';
  const warna = normalized['warna'] || normalized['color'] || '';
  const kodeBarang = normalized['kodebarang'] || normalized['kode'] || normalized['sku'] || normalized['barcode'] || '';
  const hargaRaw = normalized['harga'] || normalized['price'] || normalized['hargasatuan'] || 0;
  const quantityRaw = normalized['quantity'] || normalized['qty'] || normalized['jumlah'] || normalized['stok'] || normalized['stock'];
  const itemTypeRaw = normalized['itemtype'] || normalized['jenis'] || normalized['tipeitem'] || '';

  // Clean and parse quantity
  let quantity = NaN;
  if (quantityRaw !== undefined && quantityRaw !== null && quantityRaw !== '') {
    if (typeof quantityRaw === 'number') {
      quantity = Math.floor(quantityRaw);
    } else {
      const cleanQty = String(quantityRaw).trim().replace(/,/g, '.');
      const parsed = parseFloat(cleanQty);
      if (!isNaN(parsed) && Number.isFinite(parsed)) {
        quantity = Math.floor(parsed);
      }
    }
  }

  // Clean and parse price
  let harga = 0;
  if (hargaRaw !== undefined && hargaRaw !== null && hargaRaw !== '') {
    if (typeof hargaRaw === 'number') {
      harga = Math.round(hargaRaw);
    } else {
      const cleanPrice = String(hargaRaw).replace(/[^0-9.-]+/g, '');
      harga = Math.round(parseFloat(cleanPrice) || 0);
    }
  }

  let itemType = 'body';
  const typeCheck = `${itemTypeRaw} ${namaBarang} ${model}`.toLowerCase();
  if (typeCheck.includes('tutup') || typeCheck.includes('lid') || typeCheck.includes('cap')) {
    itemType = 'tutup';
  }

  return {
    no: String(no).trim(),
    namaBarang: String(namaBarang).trim(),
    merk: String(merk).trim(),
    material: String(material).trim(),
    bottomType: String(bottomType).trim(),
    model: String(model).trim(),
    ukuran: String(ukuran).trim(),
    warna: String(warna).trim(),
    kodeBarang: String(kodeBarang).trim(),
    itemType,
    harga,
    quantity,
    raw: row
  };
}

// Core Restock Processing Engine
function processRestockItems(rawRows, fileName = 'file_excel.xlsx', uploadedBy = 'Admin Gudang') {
  if (!Array.isArray(rawRows) || rawRows.length === 0) {
    return {
      success: false,
      message: 'Tidak ada data baris Excel yang dapat diproses.',
      summary: { totalRows: 0, createdCount: 0, updatedCount: 0, errorCount: 0, errors: [] }
    };
  }

  if (rawRows.length > 5000) {
    return {
      success: false,
      message: 'Jumlah baris melebihi batas maksimal 5.000 baris per file.',
      summary: { totalRows: rawRows.length, createdCount: 0, updatedCount: 0, errorCount: 1, errors: [{ baris: 0, alasan: 'File terlalu besar (> 5000 baris)' }] }
    };
  }

  const errors = [];
  const validRowsMap = new Map(); // Group by Kode Barang (case insensitive)

  // 1. Grouping & Validation
  rawRows.forEach((row, index) => {
    const barisKe = index + 2;
    const data = extractRowData(row);

    // Validasi Kode Barang
    if (!data.kodeBarang) {
      errors.push({
        baris: barisKe,
        kodeBarang: '-',
        namaBarang: data.namaBarang || '-',
        alasan: 'Kolom "Kode Barang" wajib diisi dan tidak boleh kosong'
      });
      return;
    }

    // Validasi Quantity
    if (isNaN(data.quantity) || data.quantity <= 0) {
      errors.push({
        baris: barisKe,
        kodeBarang: data.kodeBarang,
        namaBarang: data.namaBarang || '-',
        alasan: `Quantity harus berupa angka positif (> 0). Nilai diterima: "${data.quantity}"`
      });
      return;
    }

    // Validasi Harga
    if (isNaN(data.harga) || data.harga < 0) {
      errors.push({
        baris: barisKe,
        kodeBarang: data.kodeBarang,
        namaBarang: data.namaBarang || '-',
        alasan: 'Harga tidak boleh bernilai negatif'
      });
      return;
    }

    const key = data.kodeBarang.toLowerCase();
    if (validRowsMap.has(key)) {
      // Sum Quantity for duplicate Kode Barang in the same file!
      const existing = validRowsMap.get(key);
      existing.quantity += data.quantity;
      if (data.harga > 0) existing.harga = data.harga; // update latest price
      if (data.namaBarang) existing.namaBarang = data.namaBarang;
    } else {
      validRowsMap.set(key, { ...data, barisKe });
    }
  });

  // 2. Atomic Database Update (JSON Write Transaction)
  const products = readJSON(DATA_PATHS.products);
  const berhasilBaru = [];
  const berhasilUpdate = [];

  validRowsMap.forEach((item) => {
    const pIdx = products.findIndex(p => 
      p.sku?.toLowerCase() === item.kodeBarang.toLowerCase() || 
      p.id?.toLowerCase() === item.kodeBarang.toLowerCase()
    );

    if (pIdx !== -1) {
      // INCREMENT EXISTING STOCK
      const prevStock = products[pIdx].stock || 0;
      const newStock = prevStock + item.quantity;
      products[pIdx].stock = newStock;
      products[pIdx].updatedAt = new Date().toISOString();

      if (item.namaBarang) products[pIdx].name = item.namaBarang;
      if (item.merk) products[pIdx].brand = item.merk;
      if (item.material) products[pIdx].material = item.material;
      if (item.bottomType) products[pIdx].bottomType = item.bottomType;
      if (item.model) products[pIdx].model = item.model;
      if (item.ukuran) products[pIdx].size = item.ukuran;
      if (item.warna) products[pIdx].color = item.warna;
      if (item.harga > 0) products[pIdx].price = item.harga;

      berhasilUpdate.push({
        baris: item.barisKe,
        id: products[pIdx].id,
        sku: products[pIdx].sku,
        name: products[pIdx].name,
        qtyAdded: item.quantity,
        prevStock,
        totalStock: newStock,
        price: products[pIdx].price
      });
    } else {
      // CREATE NEW PRODUCT
      const newProd = {
        id: `PROD-${Date.now()}-${Math.random().toString(36).substring(2, 6)}`,
        sku: item.kodeBarang,
        name: item.namaBarang || `Barang ${item.kodeBarang}`,
        itemType: item.itemType || 'body',
        category: 'Cup & Kemasan Minuman',
        brand: item.merk || '',
        material: item.material || '',
        bottomType: item.bottomType || '',
        model: item.model || '',
        size: item.ukuran || '16 oz',
        color: item.warna || '',
        price: item.harga > 0 ? item.harga : 750,
        stock: item.quantity,
        minStock: 1000,
        description: `Stok Restock Excel: ${item.merk ? item.merk + ' - ' : ''}${item.material ? item.material : ''}`,
        createdAt: new Date().toISOString()
      };

      products.unshift(newProd);
      berhasilBaru.push({
        baris: item.barisKe,
        id: newProd.id,
        sku: newProd.sku,
        name: newProd.name,
        qtyAdded: newProd.stock,
        prevStock: 0,
        totalStock: newProd.stock,
        price: newProd.price
      });
    }
  });

  // Save changes atomically if any items succeeded
  if (berhasilBaru.length > 0 || berhasilUpdate.length > 0) {
    writeJSON(DATA_PATHS.products, products);

    // Save Restock Log History
    addRestockLog({
      id: `RESTOCK-${Date.now()}`,
      uploadedBy,
      fileName,
      timestamp: new Date().toISOString(),
      summary: {
        totalRows: rawRows.length,
        createdCount: berhasilBaru.length,
        updatedCount: berhasilUpdate.length,
        errorCount: errors.length
      },
      details: [...berhasilBaru, ...berhasilUpdate]
    });

    addNotification(
      '📊 Restock Stok Excel Berhasil!',
      `Restock selesai: ${berhasilBaru.length} barang baru ditambahkan, ${berhasilUpdate.length} stok barang diperbarui.`,
      'stock',
      '/stock'
    );

    addAuditLog(
      'RESTOCK_EXCEL_STOCK',
      `Restock file "${fileName}": ${berhasilBaru.length} barang baru, ${berhasilUpdate.length} update stok, ${errors.length} error.`
    );
  }

  return {
    success: true,
    message: `Restock Excel berhasil diproses: ${berhasilBaru.length} barang baru, ${berhasilUpdate.length} barang di-update, ${errors.length} gagal.`,
    summary: {
      totalRows: rawRows.length,
      createdCount: berhasilBaru.length,
      updatedCount: berhasilUpdate.length,
      errorCount: errors.length,
      errors,
      berhasilBaru,
      berhasilUpdate
    }
  };
}

// GET /api/products
router.get('/', (req, res) => {
  const { search, category, itemType } = req.query;
  let products = readJSON(DATA_PATHS.products);

  if (search) {
    const q = search.toLowerCase();
    products = products.filter(p => 
      p.name?.toLowerCase().includes(q) || 
      p.sku?.toLowerCase().includes(q) ||
      p.brand?.toLowerCase().includes(q) ||
      p.model?.toLowerCase().includes(q)
    );
  }

  if (category && category !== 'Semua') {
    products = products.filter(p => p.category === category);
  }

  if (itemType && itemType !== 'Semua') {
    products = products.filter(p => (p.itemType || 'body').toLowerCase() === itemType.toLowerCase());
  }

  const payload = products.map((p) => sanitizeProductForRole(req, p));
  res.json({ success: true, count: payload.length, data: payload });
});

// GET /api/products/trace-batch/:batchId (Lacak asal PO/WO & distribusi batch QR Dus)
router.get('/trace-batch/:batchId', requireRole('owner', 'admin', 'operator'), (req, res) => {
  const batchId = decodeURIComponent(String(req.params.batchId || '')).trim();
  if (!batchId) {
    return res.status(400).json({ success: false, message: 'Parameter batchId wajib diisi' });
  }
  const q = batchId.toLowerCase();
  const isOp = req.userRole === 'operator';

  const products = readJSON(DATA_PATHS.products);
  const matchedProducts = [];
  for (const p of products) {
    const batches = Array.isArray(p.fifoBatches) ? p.fifoBatches : [];
    const hits = batches.filter((b) =>
      String(b?.id || '').toLowerCase().includes(q) ||
      String(b?.keterangan || '').toLowerCase().includes(q)
    );
    if (hits.length > 0 || String(p.sku || '').toLowerCase() === q) {
      matchedProducts.push({
        productId: p.id,
        sku: p.sku || p.kodeBarang || p.id,
        nama: p.name || p.nama || '-',
        stock: Number(p.stock || 0),
        batches: hits.map((b) => (isOp ? { id: b.id, qty: b.qty, sisaQty: b.sisaQty, tanggal: b.tanggal, keterangan: b.keterangan } : b)),
      });
    }
  }

  let purchaseOrders = [];
  try {
    purchaseOrders = dbAll('purchaseOrders')
      .filter((po) => {
        const hay = `${po.id || ''} ${po.noPo || ''} ${po.supplier || po.supplierName || ''} ${(po.items || []).map((i) => `${i.batchId || ''} ${i.sku || ''}`).join(' ')}`.toLowerCase();
        return hay.includes(q);
      })
      .map((po) => ({
        id: po.id,
        noPo: po.noPo || po.id,
        supplier: po.supplier || po.supplierName || '-',
        tanggal: po.tanggal || po.createdAt || '',
        status: po.status || '',
      }));
  } catch {}

  let workOrders = [];
  try {
    workOrders = dbAll('workOrders')
      .filter((wo) => {
        const hay = `${wo.id || ''} ${wo.batchId || ''} ${wo.noSpk || ''} ${wo.namaHasil || ''} ${wo.skuHasil || ''}`.toLowerCase();
        return hay.includes(q);
      })
      .map((wo) => ({
        id: wo.id,
        batchId: wo.batchId || wo.id,
        skuHasil: wo.skuHasil || '',
        namaHasil: wo.namaHasil || '',
        operator: wo.operator || wo.operatorName || '-',
        status: wo.status || '',
        tanggal: wo.tanggal || wo.createdAt || '',
      }));
  } catch {}

  const allLogs = readJSON(DATA_PATHS.logs);
  const logs = allLogs.filter((l) => {
    const hay = `${l.batchId || ''} ${l.reason || ''} ${l.keterangan || ''} ${l.details || ''} ${l.workOrderId || ''}`.toLowerCase();
    return hay.includes(q);
  }).slice(0, 50);

  let shipments = [];
  try {
    shipments = dbAll('suratJalan')
      .filter((sj) => {
        const hay = `${sj.id || ''} ${sj.nomorSuratJalan || ''} ${sj.batchId || ''} ${sj.customerName || ''} ${(sj.items || []).map((i) => `${i.batchId || ''} ${i.sku || ''}`).join(' ')}`.toLowerCase();
        return hay.includes(q);
      })
      .map((sj) => ({
        id: sj.id,
        nomorSuratJalan: sj.nomorSuratJalan || sj.id,
        customerName: sj.customerName || sj.penerima || '-',
        tanggal: sj.tanggal || sj.createdAt || '',
        status: sj.status || '',
      }));
  } catch {}

  res.json({
    success: true,
    data: { batchId, matchedProducts, purchaseOrders, workOrders, logs, shipments },
  });
});

// GET /api/products/:id
router.get('/:id', (req, res) => {
  const products = readJSON(DATA_PATHS.products);
  const product = products.find(p => p.id === req.params.id || p.sku === req.params.id);
  if (!product) return res.status(404).json({ success: false, message: 'Produk tidak ditemukan' });
  res.json({ success: true, data: sanitizeProductForRole(req, product) });
});

function resolveUnifiedProductImage(body = {}, existing = null) {
  const existingImg = String(
    existing?.product_image_url ||
      existing?.image_url ||
      existing?.imageUrl ||
      existing?.img ||
      existing?.image ||
      existing?.fotoUrl ||
      ''
  ).trim();
  const candidateRaw =
    body.product_image_url ??
    body.image_url ??
    body.imageUrl ??
    body.img ??
    body.image ??
    body.fotoUrl ??
    body.foto;
  const candidate = candidateRaw !== undefined && candidateRaw !== null ? String(candidateRaw).trim() : '';
  // Aturan Proteksi ("Jangan Timpa Jika Sudah Ada"):
  // Pertahankan foto eksisting kecuali user mengirim URL foto baru non-kosong atau secara eksplisit meminta replaceImage/removeImage.
  if (body.removeImage === true) return '';
  if (candidate) return candidate;
  if (existingImg) return existingImg;
  return '';
}

function buildProductRecord(body = {}, existing = null, cutOffDate = '') {
  const nowIso = new Date().toISOString();
  const sku = String(body.sku || existing?.sku || `SKU-${randomUUID().slice(0, 8)}`).trim();
  const stock = body.stock !== undefined
    ? (parseInt(body.stock, 10) || 0)
    : body.stockQty !== undefined
      ? (parseInt(body.stockQty, 10) || 0)
      : Number(existing?.stock || 0);
  const costPrice = Math.max(
    0,
    Math.round(Number(body.costPrice ?? body.hpp ?? body.hargaBeli ?? existing?.costPrice ?? existing?.hpp ?? 0) || 0)
  );
  const sellPrice = Math.max(
    0,
    Math.round(Number(body.price ?? body.hargaJual ?? existing?.price ?? 0) || 0)
  );
  const tgl = String(cutOffDate || body.tanggalCutOff || body.tanggal || nowIso.slice(0, 10)).slice(0, 10);
  const existingBatches = Array.isArray(body.fifoBatches) && body.fifoBatches.length > 0
    ? body.fifoBatches
    : Array.isArray(existing?.fifoBatches) && existing.fifoBatches.length > 0
      ? existing.fifoBatches
      : stock > 0 && costPrice > 0
        ? [{ id: `BATCH-${sku}`, qty: stock, sisaQty: stock, costPerUnit: costPrice, tanggal: tgl, keterangan: 'Stok Awal' }]
        : [];
  const nilaiStok = body.nilaiStok !== undefined
    ? Math.round(Number(body.nilaiStok) || 0)
    : Math.round(stock * costPrice);
  const unifiedImg = resolveUnifiedProductImage(body, existing);
  const isiPerDus = body.isiPerDus !== undefined ? Math.max(1, Number(body.isiPerDus) || 1000) : Number(existing?.isiPerDus || 1000);
  const isiPerSlop = body.isiPerSlop !== undefined ? Math.max(1, Number(body.isiPerSlop) || 50) : Number(existing?.isiPerSlop || 50);
  const panjangCm = body.panjangCm !== undefined ? Math.max(0, Number(body.panjangCm) || 0) : Number(existing?.panjangCm || existing?.lengthCm || 0);
  const lebarCm = body.lebarCm !== undefined ? Math.max(0, Number(body.lebarCm) || 0) : Number(existing?.lebarCm || existing?.widthCm || 0);
  const tinggiCm = body.tinggiCm !== undefined ? Math.max(0, Number(body.tinggiCm) || 0) : Number(existing?.tinggiCm || existing?.heightCm || 0);
  const gramasiPcs = body.gramasiPcs !== undefined ? Math.max(0, Number(body.gramasiPcs) || 0) : Number(existing?.gramasiPcs || existing?.beratPerPcs || 0);
  const beratKosongDusKg = body.beratKosongDusKg !== undefined ? Math.max(0, Number(body.beratKosongDusKg) || 0) : Number(existing?.beratKosongDusKg ?? 0.6);
  const beratDusAuto = gramasiPcs > 0 ? Number(((gramasiPcs * isiPerDus) / 1000 + beratKosongDusKg).toFixed(2)) : 0;
  const beratDusKg = body.beratDusKg !== undefined
    ? Math.max(0, Number(body.beratDusKg) || 0)
    : Number(existing?.beratDusKg || beratDusAuto || 0);
  const stokReservasi = body.stokReservasi !== undefined
    ? Math.max(0, Math.round(Number(body.stokReservasi) || 0))
    : Math.max(0, Math.round(Number(existing?.stokReservasi || 0)));
  const stokTersedia = Math.max(0, stock - stokReservasi);

  return {
    ...(existing || {}),
    id: String(body.id || existing?.id || `PROD-${randomUUID().slice(0, 8)}`),
    name: String(body.name || existing?.name || sku).trim(),
    sku,
    kode: body.kode !== undefined ? String(body.kode).trim() : (existing?.kode || ''),
    itemType: body.itemType || existing?.itemType || 'body',
    category: body.category || existing?.category || 'Cup & Kemasan Minuman',
    size: body.size || existing?.size || '16 oz',
    material: body.material || existing?.material || 'PP Cup Bening',
    jumlahDus: body.jumlahDus !== undefined ? (Number(body.jumlahDus) || 0) : Number(existing?.jumlahDus || 0),
    isiPerDus,
    isiPerSlop,
    panjangCm,
    lebarCm,
    tinggiCm,
    gramasiPcs,
    beratKosongDusKg,
    beratDusKg,
    price: sellPrice,
    costPrice,
    hpp: costPrice,
    hargaBeli: costPrice,
    stock,
    stockQty: stock,
    stokReservasi,
    stokTersedia,
    minStock: body.minStock !== undefined ? (parseInt(body.minStock, 10) || 1000) : Number(existing?.minStock || 1000),
    reorderPoint: body.reorderPoint !== undefined
      ? Math.max(0, parseInt(body.reorderPoint, 10) || 0)
      : (existing?.reorderPoint !== undefined ? Number(existing.reorderPoint) : (body.minStock !== undefined ? (parseInt(body.minStock, 10) || 1000) : Number(existing?.minStock || 1000))),
    leadTimeDays: body.leadTimeDays !== undefined ? Math.max(0, parseInt(body.leadTimeDays, 10) || 0) : Number(existing?.leadTimeDays ?? 7),
    safetyStock: body.safetyStock !== undefined ? Math.max(0, parseInt(body.safetyStock, 10) || 0) : Number(existing?.safetyStock ?? 0),
    lastOpnameAt: body.lastOpnameAt !== undefined ? String(body.lastOpnameAt || '') : (existing?.lastOpnameAt || null),
    unit: body.unit || existing?.unit || 'Pcs',
    nilaiStok,
    fifoBatches: existingBatches,
    img: unifiedImg,
    imageUrl: unifiedImg,
    image_url: unifiedImg,
    product_image_url: unifiedImg,
    description: body.description !== undefined ? body.description : (existing?.description || ''),
    createdAt: existing?.createdAt || nowIso,
    updatedAt: nowIso,
  };
}

// POST /api/products (Tambah atau upsert per SKU dengan persistensi HPP/FIFO + Advisory Lock)
router.post('/', requireRole('owner', 'admin'), async (req, res, next) => {
  try {
    const newProduct = await pgWithAdvisoryLock('stock_inventory', async () => {
      const products = readJSON(DATA_PATHS.products);
      const cleanSku = String(req.body?.sku || '').trim().toLowerCase();
      const existing = products.find(
        (p) =>
          (req.body?.id && p.id === req.body.id) ||
          (cleanSku && String(p.sku || '').trim().toLowerCase() === cleanSku)
      );
      const record = buildProductRecord(req.body, existing);
      dbUpsert('products', record.id, record);
      return record;
    });
    addAuditLog('CREATE_PRODUCT', `Menyimpan produk: "${newProduct.name}" (SKU: ${newProduct.sku}, stok: ${newProduct.stock})`, req.user?.email);
    res.json({ success: true, data: newProduct });
  } catch (err) {
    return next(err);
  }
});

// POST /api/products/bulk-upsert (Impor/Upsert massal Master SKU & FIFO Saldo Awal dalam 1 request atomik)
router.post('/bulk-upsert', requireRole('owner', 'admin'), async (req, res, next) => {
  const { items, postOpeningJournal = false, cutOffDate = '' } = req.body || {};
  if (!Array.isArray(items) || items.length === 0) {
    return res.status(400).json({ success: false, error: 'Payload "items" array wajib diisi.' });
  }
  try {
    const summary = await pgWithAdvisoryLock('stock_inventory', async () => {
      const existingList = readJSON(DATA_PATHS.products);
      const bySku = new Map(
        existingList
          .filter((p) => p?.sku)
          .map((p) => [String(p.sku).trim().toLowerCase(), p])
      );
      const savedItems = [];
      for (const raw of items) {
        const cleanSku = String(raw?.sku || '').trim().toLowerCase();
        const existing = (cleanSku && bySku.get(cleanSku)) || null;
        const record = buildProductRecord(raw, existing, cutOffDate);
        if (cleanSku) bySku.set(cleanSku, record);
        dbUpsert('products', record.id, record);
        savedItems.push(record);
      }

      const totalPcs = savedItems.reduce((s, p) => s + Number(p.stock || 0), 0);
      const totalValue = savedItems.reduce(
        (s, p) => s + Math.round(Number(p.stock || 0) * Number(p.costPrice || p.hpp || 0)),
        0
      );

      let journalEntryId = null;
      if (postOpeningJournal === true && totalValue > 0) {
        const alreadyPosted = listJournalEntries({ refType: 'SALDO_AWAL' }).some(
          (e) => e.refId === 'OPEN-STOK' && e.status === 'POSTED'
        );
        if (!alreadyPosted) {
          const posted = await postJournalEntry({
            tanggal: String(cutOffDate || new Date().toISOString().slice(0, 10)).slice(0, 10),
            keterangan: `Saldo Awal Persediaan (${savedItems.length} SKU, ${totalPcs.toLocaleString('id-ID')} pcs)`,
            refType: 'SALDO_AWAL',
            refId: 'OPEN-STOK',
            user: req.user?.email || 'Owner',
            bypassLock: true,
            lines: [
              { accountCode: '1300', debit: totalValue, kredit: 0, memo: `Persediaan Pembukaan (${savedItems.length} SKU)` },
              { accountCode: '3300', debit: 0, kredit: totalValue, memo: 'Ekuitas Saldo Awal Persediaan' },
            ],
          });
          journalEntryId = posted.entry.id;
        }
      }

      return { savedItems, totalPcs, totalValue, journalEntryId };
    });

    addAuditLog(
      'BULK_UPSERT_PRODUCTS',
      `Impor massal ${summary.savedItems.length} SKU (${summary.totalPcs.toLocaleString('id-ID')} pcs, nilai Rp ${summary.totalValue.toLocaleString('id-ID')})`,
      req.user?.email
    );
    return res.json({
      success: true,
      count: summary.savedItems.length,
      totalPcs: summary.totalPcs,
      totalValue: summary.totalValue,
      journalEntryId: summary.journalEntryId,
      data: summary.savedItems,
    });
  } catch (err) {
    return next(err);
  }
});

// POST /api/stock/restock & POST /api/products/restock (Direct File Upload via Multipart or JSON + Advisory Lock)
const restockHandler = async (req, res) => {
  try {
    let rows = [];
    let fileName = 'file_excel.xlsx';

    if (req.file) {
      // Excel File uploaded via multipart form-data (Multer)
      fileName = req.file.originalname;
      const workbook = XLSX.read(req.file.buffer, { type: 'buffer' });
      const sheetName = workbook.SheetNames[0];
      rows = XLSX.utils.sheet_to_json(workbook.Sheets[sheetName]);
    } else if (req.body && Array.isArray(req.body.items)) {
      // JSON Payload from browser parser
      rows = req.body.items;
      fileName = req.body.fileName || 'restock_payload.json';
    } else if (req.body && Array.isArray(req.body)) {
      rows = req.body;
    } else {
      return res.status(400).json({
        success: false,
        message: 'Mohon upload file Excel (.xlsx/.xls) atau kirimkan array data barang.'
      });
    }

    const result = await pgWithAdvisoryLock('stock_inventory', async () =>
      processRestockItems(rows, fileName, req.body?.uploadedBy || 'Admin Gudang')
    );
    return res.status(result.success ? 200 : 400).json(result);
  } catch (err) {
    console.error('Error restock:', err);
    return res.status(500).json({
      success: false,
      message: 'Gagal memproses restock file Excel: ' + err.message
    });
  }
};

router.post('/restock', requireRole('owner', 'admin'), upload.single('file'), restockHandler);
router.post('/import', requireRole('owner', 'admin'), upload.single('file'), restockHandler);

// PUT /api/products/:id
router.put('/:id', requireRole('owner', 'admin'), (req, res) => {
  const products = readJSON(DATA_PATHS.products);
  const idx = products.findIndex(p => p.id === req.params.id);
  if (idx === -1) return res.status(404).json({ success: false, message: 'Produk tidak ditemukan' });

  const unifiedImg = resolveUnifiedProductImage(req.body, products[idx]);
  products[idx] = {
    ...products[idx],
    ...req.body,
    img: unifiedImg,
    imageUrl: unifiedImg,
    image_url: unifiedImg,
    product_image_url: unifiedImg,
    itemType: req.body.itemType !== undefined ? req.body.itemType : (products[idx].itemType || 'body'),
    price: req.body.price ? parseInt(req.body.price) : products[idx].price,
    stock: req.body.stock !== undefined ? parseInt(req.body.stock) : products[idx].stock,
    minStock: req.body.minStock !== undefined ? parseInt(req.body.minStock) : products[idx].minStock,
    reorderPoint: req.body.reorderPoint !== undefined
      ? Math.max(0, parseInt(req.body.reorderPoint, 10) || 0)
      : (req.body.minStock !== undefined ? Math.max(0, parseInt(req.body.minStock, 10) || 0) : (products[idx].reorderPoint ?? products[idx].minStock ?? 1000)),
    leadTimeDays: req.body.leadTimeDays !== undefined ? Math.max(0, parseInt(req.body.leadTimeDays, 10) || 0) : Number(products[idx].leadTimeDays ?? 7),
    safetyStock: req.body.safetyStock !== undefined ? Math.max(0, parseInt(req.body.safetyStock, 10) || 0) : Number(products[idx].safetyStock ?? 0),
    lastOpnameAt: req.body.lastOpnameAt !== undefined ? req.body.lastOpnameAt : (products[idx].lastOpnameAt || null)
  };

  writeJSON(DATA_PATHS.products, products);
  res.json({ success: true, data: products[idx] });
});

// DELETE /api/products/:id
router.delete('/:id', requireRole('owner', 'admin'), (req, res) => {
  let products = readJSON(DATA_PATHS.products);
  products = products.filter(p => p.id !== req.params.id);
  writeJSON(DATA_PATHS.products, products);
  res.json({ success: true, message: 'Produk berhasil dihapus' });
});

// POST /api/products/:id/stock (Adjust stock manual + FIFO + Scrap/Opname tracking + Advisory Lock)
router.post('/:id/stock', requireRole('owner', 'admin'), async (req, res, next) => {
  try {
    const result = await pgWithAdvisoryLock('stock_inventory', async () => {
      const {
        type,
        quantity,
        quantityChange,
        movementType,
        reasonCode,
        reason,
        workOrderId,
        batchId,
      } = req.body || {};
      const products = readJSON(DATA_PATHS.products);
      const idx = products.findIndex(p => p.id === req.params.id);
      if (idx === -1) return null;

      const cur = Number(products[idx].stock || 0);
      const rawType = String(type || '').toUpperCase();
      const mvType = String(movementType || '').toUpperCase();
      const isScrap = rawType === 'SCRAP' || mvType === 'SCRAP_REJECT';

      let delta = 0;
      if (quantityChange !== undefined && quantityChange !== null && !Number.isNaN(Number(quantityChange))) {
        delta = Math.round(Number(quantityChange));
        if (isScrap && delta > 0) delta = -delta;
      } else {
        const qty = Math.abs(parseInt(quantity || 0, 10) || 0);
        if (rawType === 'IN') delta = qty;
        else if (rawType === 'OUT' || isScrap) delta = -qty;
      }

      const nextStock = Math.max(0, cur + delta);
      products[idx].stock = nextStock;
      products[idx].stockQty = nextStock;

      // Deduct FIFO batches on outgoing / scrap adjustments
      if (delta < 0 && Array.isArray(products[idx].fifoBatches)) {
        let remain = Math.abs(delta);
        for (const batch of products[idx].fifoBatches) {
          if (remain <= 0) break;
          const avail = Math.max(0, Number(batch?.sisaQty ?? batch?.qty ?? 0));
          if (avail <= 0) continue;
          const take = Math.min(avail, remain);
          batch.sisaQty = avail - take;
          remain -= take;
        }
      }

      const reasonStr = String(reason || '').trim();
      const isOpname = mvType === 'OPNAME' || /opname/i.test(reasonStr);
      if (isOpname) {
        products[idx].lastOpnameAt = new Date().toISOString();
      }
      products[idx].updatedAt = new Date().toISOString();

      writeJSON(DATA_PATHS.products, products);

      const logAction = isScrap ? 'SCRAP_REJECT' : isOpname ? 'STOCK_OPNAME' : 'STOCK_ADJUSTMENT';
      const userName = req.userEmail || req.user?.email || req.userRole || 'admin';
      const cleanReasonCode = reasonCode ? String(reasonCode).trim().toUpperCase() : (isScrap ? 'GAGAL_SABLON' : '');
      const logs = readJSON(DATA_PATHS.logs);
      logs.unshift({
        id: `LOG-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
        user: userName,
        action: logAction,
        movementType: mvType || logAction,
        productId: products[idx].id,
        sku: products[idx].sku || products[idx].kodeBarang || products[idx].id,
        nama: products[idx].name || products[idx].nama || '-',
        qtyChange: delta,
        reasonCode: cleanReasonCode || undefined,
        reason: reasonStr || (isScrap ? 'Scrap / Reject Produksi' : 'Penyesuaian Kartu Stok FIFO'),
        workOrderId: workOrderId ? String(workOrderId).trim() : undefined,
        batchId: batchId ? String(batchId).trim() : undefined,
        details: `${logAction} ${products[idx].sku || products[idx].id} (${delta >= 0 ? `+${delta}` : delta} pcs)${cleanReasonCode ? ` [${cleanReasonCode}]` : ''}${reasonStr ? ` - ${reasonStr}` : ''}`,
        ipAddress: req.ip || '127.0.0.1',
        timestamp: new Date().toISOString(),
      });
      writeJSON(DATA_PATHS.logs, logs.slice(0, 500));

      return products[idx];
    });
    if (!result) return res.status(404).json({ success: false, message: 'Produk tidak ditemukan' });
    res.json({ success: true, data: sanitizeProductForRole(req, result) });
  } catch (err) {
    return next(err);
  }
});

export default router;
