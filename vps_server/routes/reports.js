import express from 'express';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { dbAll, dbGet } from '../db/sqlite.js';
import { readJSON, DATA_PATHS } from '../utils/dataHelpers.js';
import {
  getBalanceSheet,
  getGeneralLedger,
  getProfitLoss,
  getTrialBalance,
} from '../utils/doubleEntry.js';

const router = express.Router();
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ordersPath = path.join(__dirname, '../data/orders.json');

const readOrders = () => {
  try { return readJSON(ordersPath); } catch { return []; }
};

function norm(v) {
  return String(v || '').trim().toLowerCase();
}

function txIsIn(t) {
  const tipe = String(t?.tipe || t?.type || '').trim().toLowerCase();
  return tipe === 'in' || tipe === 'masuk' || tipe === 'income';
}

function fifoValueOf(p) {
  const qty = Math.max(0, Number(p?.stock ?? p?.stockQty ?? 0));
  const batches = Array.isArray(p?.fifoBatches) ? p.fifoBatches : [];
  if (batches.length > 0) {
    let rem = qty;
    let total = 0;
    for (const b of batches) {
      if (rem <= 0) break;
      const bQty = Math.min(rem, Math.max(0, Number(b?.qty || b?.sisaQty || 0)));
      const bCost = Number(b?.costPerUnit ?? b?.hargaBeli ?? p?.costPrice ?? p?.hpp ?? 0);
      total += bQty * bCost;
      rem -= bQty;
    }
    if (rem > 0) total += rem * Number(p?.costPrice ?? p?.hpp ?? 0);
    return Math.round(total);
  }
  return Math.round(qty * Number(p?.costPrice ?? p?.hpp ?? p?.hargaBeli ?? 0));
}

function buildLiveDailyTrend(invoices, orders, transactions, daysBack = 7) {
  const days = [];
  const today = new Date();
  for (let i = daysBack - 1; i >= 0; i--) {
    const d = new Date(today);
    d.setDate(today.getDate() - i);
    const iso = d.toISOString().slice(0, 10);
    const label = d.toLocaleDateString('id-ID', { day: '2-digit', month: 'short' });
    days.push({ iso, date: label, sales: 0, expense: 0 });
  }
  const byIso = new Map(days.map((d) => [d.iso, d]));
  for (const inv of invoices) {
    if (['batal', 'cancelled', 'canceled'].includes(norm(inv.statusPesanan || inv.status))) continue;
    const iso = String(inv.tanggal || inv.createdAt || '').slice(0, 10);
    const slot = byIso.get(iso);
    if (slot) slot.sales += Number(inv.totalAkhir ?? inv.totalAmount ?? inv.total ?? 0);
  }
  if (invoices.length === 0) {
    for (const o of orders) {
      const iso = String(o.createdAt || o.tanggal || '').slice(0, 10);
      const slot = byIso.get(iso);
      if (slot) slot.sales += Number(o.totalAmount || o.total || 0);
    }
  }
  for (const t of transactions) {
    const iso = String(t.tanggal || t.date || t.createdAt || '').slice(0, 10);
    const slot = byIso.get(iso);
    if (!slot) continue;
    const nom = Number(t.nominal ?? t.amount ?? 0);
    if (!txIsIn(t)) slot.expense += nom;
  }
  return days;
}

// GET /api/reports/summary
router.get('/summary', (req, res) => {
  const orders = readOrders();
  const invoices = readJSON(DATA_PATHS.invoices);
  const products = readJSON(DATA_PATHS.products);
  const transactions = (dbAll('transactions') || []);

  const activeInvoices = invoices.filter((i) => !['batal', 'cancelled', 'canceled'].includes(norm(i.statusPesanan || i.status)));
  const totalInvoiceRevenue = activeInvoices.reduce((sum, i) => sum + Number(i.totalAkhir ?? i.totalAmount ?? i.total ?? 0), 0);
  const totalOrderRevenue = orders
    .filter((o) => o.paymentStatus === 'settlement' || o.status === 'paid' || o.status === 'delivered')
    .reduce((sum, o) => sum + Number(o.totalAmount || 0), 0);

  const totalRevenue = totalInvoiceRevenue > 0 ? totalInvoiceRevenue : totalOrderRevenue;
  const lowStockProducts = products.filter((p) => Number(p.stock || 0) <= Number(p.minStock || 1000));
  const salesTrend = buildLiveDailyTrend(activeInvoices, orders, transactions, 7);

  res.json({
    success: true,
    data: {
      stats: {
        totalRevenue,
        totalOrders: activeInvoices.length || orders.length,
        lowStockCount: lowStockProducts.length,
        pendingOrdersCount: activeInvoices.filter((i) => ['draft', 'pending', 'unpaid', 'dp diterima', 'proses'].includes(norm(i.status))).length,
      },
      salesTrend,
      lowStockProducts: lowStockProducts.slice(0, 10),
      recentOrders: (activeInvoices.length ? activeInvoices : orders).slice(0, 8),
    },
  });
});

// GET /api/reports/sales
router.get('/sales', (req, res) => {
  const orders = readOrders();
  const invoices = readJSON(DATA_PATHS.invoices);
  const transactions = (dbAll('transactions') || []);
  const activeInvoices = invoices.filter((i) => !['batal', 'cancelled', 'canceled'].includes(norm(i.statusPesanan || i.status)));
  const completedCount = activeInvoices.filter((i) => ['paid', 'lunas', 'delivered', 'dikirim'].includes(norm(i.status))).length;
  const totalRevenue = activeInvoices.reduce((s, i) => s + Number(i.totalAkhir ?? i.totalAmount ?? i.total ?? 0), 0);
  const dailySales = buildLiveDailyTrend(activeInvoices, orders, transactions, 14);

  res.json({
    success: true,
    data: {
      totalRevenue,
      completedOrdersCount: completedCount,
      averageOrderValue: activeInvoices.length > 0 ? Math.round(totalRevenue / activeInvoices.length) : 0,
      dailySales,
    },
  });
});

// GET /api/reports/stock
router.get('/stock', (req, res) => {
  const products = readJSON(DATA_PATHS.products);
  const invoices = readJSON(DATA_PATHS.invoices);

  const categoryStockMap = {};
  products.forEach((p) => {
    const cat = p.category || p.kategori || 'CUP PP';
    categoryStockMap[cat] = (categoryStockMap[cat] || 0) + Number(p.stock || 0);
  });
  const categoryStock = Object.keys(categoryStockMap).map((name) => ({
    name,
    value: categoryStockMap[name],
  }));

  const soldByKey = new Map();
  for (const inv of invoices) {
    if (['batal', 'cancelled', 'canceled'].includes(norm(inv.statusPesanan || inv.status))) continue;
    for (const it of inv.items || []) {
      const k = norm(it.kode || it.sku || it.productId || it.keterangan || it.name);
      if (!k) continue;
      const qty = Number(it.qty || it.quantity || 0);
      const rev = Number(it.total || qty * Number(it.price || 0));
      const prev = soldByKey.get(k) || { soldCount: 0, revenue: 0 };
      soldByKey.set(k, { soldCount: prev.soldCount + qty, revenue: prev.revenue + rev });
    }
  }

  const topSellingProducts = products
    .map((p) => {
      const stats = soldByKey.get(norm(p.sku || p.kodeBarang)) || soldByKey.get(norm(p.id)) || soldByKey.get(norm(p.name)) || { soldCount: 0, revenue: 0 };
      return { ...p, soldCount: stats.soldCount, revenue: stats.revenue };
    })
    .sort((a, b) => b.revenue - a.revenue || b.soldCount - a.soldCount)
    .slice(0, 10);

  res.json({
    success: true,
    data: {
      categoryStock,
      topSellingProducts,
    },
  });
});

// GET /api/reports/trial-balance (Neraca Saldo murni dari journal_lines)
router.get('/trial-balance', (req, res) => {
  const { from, to, asOf, excludeClosing } = req.query;
  const data = getTrialBalance({
    from,
    to,
    asOf,
    excludeClosing: excludeClosing === '1' || excludeClosing === 'true',
  });
  res.json({ success: true, data });
});

// GET /api/reports/general-ledger (Buku Besar per Akun CoA dengan Saldo Berjalan)
router.get('/general-ledger', (req, res) => {
  const { accountCode, from, to } = req.query;
  try {
    const data = getGeneralLedger({ accountCode, from, to });
    return res.json({ success: true, data });
  } catch (err) {
    if ([400, 404].includes(err.status)) {
      return res.status(err.status).json({ success: false, code: err.code, error: err.message });
    }
    throw err;
  }
});

// GET /api/reports/profit-loss (Laba Rugi murni dari journal_lines Pendapatan, HPP & Beban)
router.get('/profit-loss', (req, res) => {
  const { from, to } = req.query;
  const data = getProfitLoss({ from, to });
  res.json({ success: true, data });
});

// GET /api/reports/balance-sheet (Neraca murni dari journal_lines — ZERO plug figure)
router.get('/balance-sheet', (req, res) => {
  const { asOf } = req.query;
  const data = getBalanceSheet({ asOf });
  res.json({ success: true, data });
});

// GET /api/reports/neraca (Neraca Terpusat dari Ledger + cross-check operasional tanpa plug)
router.get('/neraca', (req, res) => {
  const { asOf } = req.query;
  const ledgerBalanceSheet = getBalanceSheet({ asOf });

  const products = readJSON(DATA_PATHS.products);
  const invoices = readJSON(DATA_PATHS.invoices);
  const transactions = (dbAll('transactions') || []).filter((t) => !t?.isVoid);
  const hutangList = (dbAll('hutangPiutang') || []).filter((h) => !h?.isVoid);
  const gajiList = (dbAll('gaji') || []).filter((g) => !g?.isVoid);
  const balKv = dbGet('kv', 'balance');

  let kasBankOp = Number(balKv?.amount ?? balKv?.saldo ?? 0);
  let totalKasMasuk = 0;
  let totalKasKeluar = 0;
  for (const t of transactions) {
    const nom = Number(t?.nominal ?? t?.amount ?? 0);
    if (txIsIn(t)) {
      kasBankOp += nom;
      totalKasMasuk += nom;
    } else {
      kasBankOp -= nom;
      totalKasKeluar += nom;
    }
  }

  const activeInvoices = invoices.filter((i) => !i?.isVoid && !['batal', 'cancelled', 'canceled', 'draft', 'void'].includes(norm(i.statusPesanan || i.status)));
  const piutangUsahaOp = activeInvoices.reduce((sum, inv) => {
    const total = Number(inv.totalAkhir ?? inv.totalAmount ?? inv.total ?? 0);
    const paid = Number(inv.downPayment ?? inv.dpAmount ?? inv.jumlahBayar ?? 0);
    const sisa = inv.sisaTagihan !== undefined ? Number(inv.sisaTagihan) : Math.max(0, total - paid);
    return sum + Math.max(0, sisa);
  }, 0);

  const persediaanFifoOp = products.reduce((sum, p) => sum + fifoValueOf(p), 0);
  const hutangUsahaOp = hutangList
    .filter((h) => String(h.tipe || 'HUTANG').toUpperCase() === 'HUTANG')
    .reduce((sum, h) => sum + Math.max(0, Number(h.sisa ?? (Number(h.total || 0) - Number(h.sudahBayar || 0)))), 0);
  const hutangGajiOp = gajiList
    .filter((g) => !['dibayar', 'lunas', 'paid', 'void'].includes(norm(g.status)))
    .reduce((sum, g) => sum + Math.max(0, Number(g.totalBersih || 0)), 0);

  res.json({
    success: true,
    data: {
      ...ledgerBalanceSheet,
      ringkasanKas: { totalKasMasuk, totalKasKeluar },
      operationalCrossCheck: {
        kasBank: kasBankOp,
        piutangUsaha: piutangUsahaOp,
        persediaanFifo: persediaanFifoOp,
        hutangUsaha: hutangUsahaOp,
        hutangGaji: hutangGajiOp,
      },
    },
  });
});

export default router;
