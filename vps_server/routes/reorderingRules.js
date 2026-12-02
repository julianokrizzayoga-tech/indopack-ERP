import express from 'express';
import { dbAll, dbUpsert } from '../db/sqlite.js';
import { appendAuditLog } from '../utils/dataHelpers.js';
import { requireRole } from '../middleware/security.js';

const router = express.Router();

function computeSupplierLeadTimeMap() {
  const actualMap = new Map();
  let pos = [];
  let suppliers = [];
  try { pos = dbAll('purchaseOrders') || []; } catch {}
  try { suppliers = dbAll('suppliers') || []; } catch {}

  for (const po of pos) {
    const st = String(po?.status || '').trim().toUpperCase();
    if (!['RECEIVED', 'DITERIMA', 'SELESAI'].includes(st)) continue;
    const ordRaw = po.tanggal || po.createdAt;
    const recRaw = po.receivedAt || po.updatedAt;
    if (!ordRaw || !recRaw) continue;
    const ordMs = new Date(ordRaw).getTime();
    const recMs = new Date(recRaw).getTime();
    if (!Number.isFinite(ordMs) || !Number.isFinite(recMs) || recMs < ordMs) continue;
    const diffDays = Math.max(1, Math.round((recMs - ordMs) / 86400000));
    const supKey = String(po.supplier || po.supplierName || '').trim().toLowerCase();
    if (!supKey) continue;
    const entry = actualMap.get(supKey) || { sum: 0, count: 0 };
    entry.sum += diffDays;
    entry.count += 1;
    actualMap.set(supKey, entry);
  }

  const supplierEstMap = new Map();
  for (const s of suppliers) {
    const k = String(s?.name || '').trim().toLowerCase();
    if (k && Number(s.leadTimeDays) > 0) {
      supplierEstMap.set(k, Math.round(Number(s.leadTimeDays)));
    }
  }

  return { actualMap, supplierEstMap };
}

function buildSuggestions() {
  const products = dbAll('products');
  const { actualMap, supplierEstMap } = computeSupplierLeadTimeMap();

  return products
    .map((p) => {
      const stock = Number(p.stock ?? p.stockQty ?? 0);
      const reorderPoint = Number(p.reorderPoint ?? p.minStock ?? 1000);
      const minStock = reorderPoint;
      const isiPerDus = Number(p.isiPerDus || 1000);
      const costPrice = Number(p.costPrice ?? p.hargaBeli ?? 0);
      const supName = p.supplier || 'Supplier Utama';
      const supKey = String(supName).trim().toLowerCase();

      let leadTimeDays = Number(p.leadTimeDays ?? 0);
      let leadTimeSource = leadTimeDays > 0 ? 'ESTIMASI_SUPPLIER' : 'DEFAULT';
      const actual = actualMap.get(supKey);
      if (actual && actual.count > 0) {
        leadTimeDays = Math.max(1, Math.round(actual.sum / actual.count));
        leadTimeSource = 'PO_AKTUAL';
      } else if (supplierEstMap.has(supKey)) {
        leadTimeDays = supplierEstMap.get(supKey);
        leadTimeSource = 'ESTIMASI_SUPPLIER';
      } else if (leadTimeDays <= 0) {
        leadTimeDays = 7;
        leadTimeSource = 'DEFAULT';
      }

      if (stock > reorderPoint) return null;
      const targetStock = Math.max(reorderPoint * 2, isiPerDus * 2);
      const kekurangan = Math.max(isiPerDus, targetStock - stock);
      const saranDus = Math.ceil(kekurangan / isiPerDus);
      const saranPcs = saranDus * isiPerDus;
      return {
        productId: String(p.id || p.kodeBarang),
        sku: p.sku || p.kodeBarang || String(p.id),
        nama: p.name || p.namaBarang || '-',
        supplier: supName,
        stock,
        minStock,
        reorderPoint,
        leadTimeDays,
        leadTimeSource,
        isiPerDus,
        saranDus,
        saranPcs,
        estimasiHargaPerPcs: costPrice,
        estimasiTotal: saranPcs * costPrice,
        prioritas: stock <= 0 ? 'HABIS' : 'RESTOCK'
      };
    })
    .filter(Boolean);
}

// GET /api/reordering-rules
router.get('/', (req, res) => {
  const suggestions = buildSuggestions();
  res.json({ success: true, count: suggestions.length, data: suggestions });
});

// POST /api/reordering-rules/generate-po
router.post('/generate-po', requireRole('owner', 'admin'), (req, res) => {
  const requestedSkus = Array.isArray(req.body?.skus) ? new Set(req.body.skus) : null;
  let items = buildSuggestions();
  if (requestedSkus && requestedSkus.size > 0) {
    items = items.filter((it) => requestedSkus.has(it.sku));
  }
  if (items.length === 0) {
    return res.status(400).json({ success: false, error: 'Tidak ada item di bawah batas minimum stok.' });
  }

  // Group into Draft POs by supplier
  const bySupplier = new Map();
  for (const it of items) {
    if (!bySupplier.has(it.supplier)) bySupplier.set(it.supplier, []);
    bySupplier.get(it.supplier).push(it);
  }

  const createdPos = [];
  for (const [supplier, supItems] of bySupplier.entries()) {
    const totalEstimasi = supItems.reduce((s, x) => s + x.estimasiTotal, 0);
    const po = {
      id: `PO-AUTO-${Date.now()}-${Math.floor(Math.random() * 100)}`,
      supplier,
      tanggal: new Date().toISOString().slice(0, 10),
      status: 'DRAFT',
      source: 'Automated Reordering Rule',
      items: supItems.map((x) => ({
        sku: x.sku,
        nama: x.nama,
        qtyPcs: x.saranPcs,
        qtyDus: x.saranDus,
        hargaPerPcs: x.estimasiHargaPerPcs,
        subtotal: x.estimasiTotal
      })),
      totalEstimasi,
      createdBy: req.user?.email || 'system',
      createdAt: new Date().toISOString()
    };
    dbUpsert('purchaseOrders', po.id, po);
    createdPos.push(po);
  }

  appendAuditLog(req.user?.email, 'AUTO_GENERATE_PO', `Buat ${createdPos.length} Draft PO otomatis untuk ${items.length} SKU kritis`);
  res.status(201).json({ success: true, data: createdPos });
});

export default router;
