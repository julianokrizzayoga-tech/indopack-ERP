import express from 'express';
import path from 'path';
import { fileURLToPath } from 'url';
import { readJSON, writeJSON, appendAuditLog } from '../utils/dataHelpers.js';
import { verifyFirebaseAuth, requireRole, verifyTurnstileToken, getClientIp } from '../middleware/security.js';

const router = express.Router();
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ordersPath = path.join(__dirname, '../data/orders.json');
const productsPath = path.join(__dirname, '../data/products.json');
const invoicesPath = path.join(__dirname, '../data/invoices.json');
const notifPath = path.join(__dirname, '../data/notifications.json');

const readOrders = () => readJSON(ordersPath);
const writeOrders = (data) => writeJSON(ordersPath, data);

const readProducts = () => readJSON(productsPath);
const writeProducts = (data) => writeJSON(productsPath, data);

const readInvoices = () => readJSON(invoicesPath);
const writeInvoices = (data) => writeJSON(invoicesPath, data);

const addNotification = (title, message, type = 'order', link = '/orders') => {
  const notifs = readJSON(notifPath);
  const newNotif = {
    id: `NOTIF-${Date.now()}`,
    title,
    message,
    type,
    read: false,
    link,
    createdAt: new Date().toISOString()
  };
  notifs.unshift(newNotif);
  writeJSON(notifPath, notifs);
};

const addAuditLog = (action, details) => appendAuditLog('Admin Gudang', action, details);

// GET /api/orders
router.get('/', verifyFirebaseAuth, requireRole('owner', 'admin'), (req, res) => {
  const { search, status } = req.query;
  let orders = readOrders();

  if (search) {
    const q = search.toLowerCase();
    orders = orders.filter(o => o.id.toLowerCase().includes(q) || o.customerName.toLowerCase().includes(q) || (o.customerEmail && o.customerEmail.toLowerCase().includes(q)));
  }

  if (status) {
    orders = orders.filter(o => o.status === status);
  }

  res.json({ success: true, data: orders });
});

// GET /api/orders/:id
router.get('/:id', verifyFirebaseAuth, requireRole('owner', 'admin'), (req, res) => {
  const orders = readOrders();
  const order = orders.find(o => o.id === req.params.id);
  if (!order) return res.status(404).json({ success: false, message: 'Pesanan tidak ditemukan' });

  // Attach linked invoice if available
  const invoices = readInvoices();
  const invoice = invoices.find(i => i.orderId === order.id);

  res.json({ 
    success: true, 
    data: {
      ...order,
      invoice: invoice || null
    }
  });
});

// POST /api/orders (Create Order, Deduct Warehouse Stock & Generate Invoice)
router.post('/', verifyFirebaseAuth, requireRole('owner', 'admin'), (req, res) => {
  const orders = readOrders();
  const subtotal = req.body.items.reduce((sum, item) => sum + (item.price * item.quantity), 0);
  const discount = parseInt(req.body.discount || 0);
  const totalAmount = Math.max(0, subtotal - discount);

  // Manual payment input options from admin
  const isPaid = req.body.paymentStatus === 'settlement' || req.body.paymentStatus === 'paid';
  const paymentStatus = isPaid ? 'settlement' : 'pending';
  const orderStatus = isPaid ? (req.body.status || 'processing') : 'pending';
  const paymentMethod = req.body.paymentMethod || 'Transfer Bank BCA (Manual)';

  // 1. DEDUCT WAREHOUSE STOCK AUTOMATICALLY
  const products = readProducts();
  const stockDeductionLogs = [];

  for (const item of req.body.items) {
    const pIdx = products.findIndex(p => p.id === item.id || p.sku === item.id || p.name === item.name);
    if (pIdx !== -1) {
      const prevStock = products[pIdx].stock;
      products[pIdx].stock = Math.max(0, products[pIdx].stock - (item.quantity || 1));
      stockDeductionLogs.push(`${products[pIdx].name} (-${item.quantity} unit: sisa ${products[pIdx].stock})`);

      // Alert if below minimum stock threshold
      if (products[pIdx].stock <= (products[pIdx].minStock || 10)) {
        addNotification(
          '⚠️ Peringatan Stok Menipis!',
          `Stok barang ${products[pIdx].name} tersisa ${products[pIdx].stock} unit di gudang setelah order baru. Segera restock!`,
          'stock',
          '/stock'
        );
      }
    }
  }
  writeProducts(products);

  const newOrder = {
    id: `ORD-${Date.now().toString().slice(-6)}`,
    customerName: req.body.customerName,
    customerPhone: req.body.customerPhone,
    customerEmail: req.body.customerEmail || '',
    shippingAddress: req.body.shippingAddress,
    postalCode: req.body.postalCode || '12190',
    items: req.body.items,
    subtotal,
    discount,
    totalAmount,
    status: orderStatus,
    paymentStatus: paymentStatus,
    paymentMethod: paymentMethod,
    shipping: {
      status: 'pending',
      courierCompany: null,
      trackingId: null,
      waybillId: null
    },
    createdAt: new Date().toISOString(),
    paidAt: isPaid ? new Date().toISOString() : null
  };

  orders.unshift(newOrder);
  writeOrders(orders);

  // 2. AUTOMATICALLY CREATE LINKED INVOICE
  const invoices = readInvoices();
  const newInvoice = {
    id: `INV-${new Date().getFullYear()}-${newOrder.id.replace('ORD-', '')}`,
    orderId: newOrder.id,
    customerName: newOrder.customerName,
    customerEmail: newOrder.customerEmail,
    customerPhone: newOrder.customerPhone,
    items: newOrder.items,
    subtotal,
    discount,
    totalAmount,
    status: isPaid ? 'paid' : 'pending',
    paymentMethod: paymentMethod,
    dueDate: new Date(Date.now() + 86400000 * 3).toISOString(),
    createdAt: newOrder.createdAt,
    paidAt: isPaid ? new Date().toISOString() : null
  };

  invoices.unshift(newInvoice);
  writeInvoices(invoices);

  addNotification(
    '🛒 Pesanan Baru & Stok Gudang Terpotong!',
    `Pesanan #${newOrder.id} dari ${newOrder.customerName} - Rp ${totalAmount.toLocaleString('id-ID')}. Stok barang otomatis terpotong.`,
    'order',
    `/orders/${newOrder.id}`
  );

  addAuditLog(
    'CREATE_ORDER_AUTO_STOCK',
    `Pesanan #${newOrder.id} dibuat untuk ${newOrder.customerName}. Stok terpotong otomatis: ${stockDeductionLogs.join(', ')}`
  );

  res.status(201).json({ 
    success: true, 
    data: {
      ...newOrder,
      invoice: newInvoice
    }
  });
});

// PUT /api/orders/:id/status (Update Order Workflow Status & Auto Return Stock on Cancellation)
router.put('/:id/status', verifyFirebaseAuth, requireRole('owner', 'admin'), (req, res) => {
  const orders = readOrders();
  const idx = orders.findIndex(o => o.id === req.params.id);
  if (idx === -1) return res.status(404).json({ success: false, message: 'Pesanan tidak ditemukan' });

  const oldStatus = orders[idx].status;
  const newStatus = req.body.status || orders[idx].status;
  orders[idx].status = newStatus;
  orders[idx].updatedAt = new Date().toISOString();

  // If order cancelled, return stock back to warehouse inventory
  if (newStatus === 'cancelled' && oldStatus !== 'cancelled') {
    const products = readProducts();
    for (const item of orders[idx].items) {
      const pIdx = products.findIndex(p => p.id === item.id || p.sku === item.id || p.name === item.name);
      if (pIdx !== -1) {
        products[pIdx].stock += (item.quantity || 1);
      }
    }
    writeProducts(products);

    addAuditLog(
      'ORDER_CANCELLED_RESTORE_STOCK',
      `Pesanan #${orders[idx].id} dibatalkan. Stok barang otomatis dikembalikan ke inventori gudang.`
    );
  }

  writeOrders(orders);
  res.json({ success: true, data: orders[idx] });
});

// PUT /api/orders/:id/payment-status (Manual / Auto Payment Status Toggle & Invoice Sync)
router.put('/:id/payment-status', verifyFirebaseAuth, requireRole('owner', 'admin'), (req, res) => {
  const orders = readOrders();
  const idx = orders.findIndex(o => o.id === req.params.id);
  if (idx === -1) return res.status(404).json({ success: false, message: 'Pesanan tidak ditemukan' });

  const isPaid = req.body.paymentStatus === 'settlement' || req.body.paymentStatus === 'paid';
  orders[idx].paymentStatus = isPaid ? 'settlement' : 'pending';
  if (isPaid && orders[idx].status === 'pending') {
    orders[idx].status = 'processing';
  }
  if (req.body.paymentMethod) {
    orders[idx].paymentMethod = req.body.paymentMethod;
  }
  orders[idx].paidAt = isPaid ? (orders[idx].paidAt || new Date().toISOString()) : null;
  orders[idx].updatedAt = new Date().toISOString();

  writeOrders(orders);

  // Sync with Linked Invoice
  const invoices = readInvoices();
  const invIdx = invoices.findIndex(i => i.orderId === orders[idx].id);
  if (invIdx !== -1) {
    invoices[invIdx].status = isPaid ? 'paid' : 'pending';
    invoices[invIdx].paidAt = isPaid ? (invoices[invIdx].paidAt || new Date().toISOString()) : null;
    if (req.body.paymentMethod) {
      invoices[invIdx].paymentMethod = req.body.paymentMethod;
    }
    writeInvoices(invoices);
  }

  addAuditLog(
    'UPDATE_PAYMENT_STATUS',
    `Status pembayaran pesanan #${orders[idx].id} diubah menjadi: ${isPaid ? 'LUNAS (SETTLEMENT)' : 'BELUM BAYAR (PENDING)'} oleh Admin`
  );

  res.json({ 
    success: true, 
    data: {
      ...orders[idx],
      invoice: invIdx !== -1 ? invoices[invIdx] : null
    }
  });
});

// DELETE /api/orders/:id (Delete Order & Clean Linked Invoice & Surat Jalan)
router.delete('/:id', verifyFirebaseAuth, requireRole('owner', 'admin'), (req, res) => {
  let orders = readOrders();
  const target = orders.find(o => o.id === req.params.id);
  if (!target) return res.status(404).json({ success: false, message: 'Pesanan tidak ditemukan' });

  // 1. Remove order
  orders = orders.filter(o => o.id !== req.params.id);
  writeOrders(orders);

  // 2. Remove linked invoice if any
  try {
    let invoices = readInvoices();
    const invIdx = invoices.findIndex(i => i.orderId === req.params.id || i.id === req.params.id);
    if (invIdx !== -1) {
      const deletedInvId = invoices[invIdx].id;
      invoices = invoices.filter((_, idx) => idx !== invIdx);
      writeInvoices(invoices);

      // 3. Remove linked surat jalan if any
      const sjPath = path.join(__dirname, '../data/suratJalan.json');
      let sjList = readJSON(sjPath);
      sjList = sjList.filter(s => s.invoiceId !== deletedInvId && s.invoiceId !== req.params.id);
      writeJSON(sjPath, sjList);
    }
  } catch (err) {
    console.error('Error cleaning linked invoice/surat jalan:', err);
  }

  addAuditLog('DELETE_ORDER', `Menghapus Pesanan #${req.params.id} beserta invoice dan surat jalan terkait`);

  res.json({ success: true, message: `Pesanan #${req.params.id} dan seluruh berkas terkait berhasil dihapus.` });
});


// POST /api/orders/storefront (Direct order inquiry from IndoPack E-Commerce web)
router.post('/storefront', async (req, res) => {
  try {
    const cf = await verifyTurnstileToken(req.body?.turnstileToken, getClientIp(req));
    if (!cf.success) {
      return res.status(403).json({ success: false, message: cf.error || 'Verifikasi Turnstile gagal.' });
    }
    const orders = readOrders();
    const { nama, customerPhone, customerEmail, shippingAddress, cupSize, cupType, lidType, strawType, material, quantity, notes } = req.body;
    
    const qtyNumber = parseInt(quantity) || 1000;
    const estPricePerPcs = material?.includes('Paper') ? 900 : material?.includes('Dof') ? 850 : 750;
    const subtotal = estPricePerPcs * qtyNumber;
    const orderId = `ORD-IPL-${Date.now().toString().slice(-6)}`;

    const items = [
      {
        id: `ITEM-1`,
        name: `Cup ${cupSize || '16 oz'} ${material || 'PP Cup Bening'} (${cupType || 'Single Wall'})`,
        quantity: qtyNumber,
        price: estPricePerPcs,
        weight: 10
      }
    ];

    if (lidType && lidType !== 'Tanpa Lid Cup') {
      items.push({
        id: `ITEM-2`,
        name: `Lid ${lidType} (${cupSize || '16 oz'})`,
        quantity: qtyNumber,
        price: 150,
        weight: 3
      });
    }

    if (strawType && strawType !== 'Tanpa Sedotan') {
      items.push({
        id: `ITEM-3`,
        name: `Sedotan ${strawType}`,
        quantity: qtyNumber,
        price: 50,
        weight: 1
      });
    }

    const totalOrderAmount = items.reduce((acc, it) => acc + (it.price * it.quantity), 0);

    const newOrder = {
      id: orderId,
      customerName: nama || 'Pelanggan IndoPack Store',
      customerPhone: customerPhone || '-',
      customerEmail: customerEmail || '-',
      shippingAddress: shippingAddress || 'Pengambilan / Pengiriman Langsung',
      items,
      subtotal: totalOrderAmount,
      discount: 0,
      totalAmount: totalOrderAmount,
      status: 'pending',
      paymentStatus: 'pending',
      paymentMethod: 'Transfer / Invoice DP',
      source: 'IndoPack Cup Storefront Web',
      shipping: {
        status: 'pending',
        courierCompany: 'IndoPack Logistics',
        courierType: 'Standard'
      },
      notes: notes || `Spesifikasi: ${cupSize}, ${material}, ${cupType}, ${lidType}, ${strawType}`,
      createdAt: new Date().toISOString()
    };

    orders.unshift(newOrder);
    writeOrders(orders);

    addNotification(
      'Pesanan E-Commerce Baru Masuk!',
      `Pesanan baru #${orderId} dari ${newOrder.customerName} (${qtyNumber} pcs Cup).`,
      'order',
      `/orders/${orderId}`
    );
    addAuditLog('Pesanan Storefront Baru', `Pesanan online #${orderId} oleh ${newOrder.customerName}`);

    res.status(201).json({ success: true, data: newOrder });
  } catch (err) {
    console.error('Error creating storefront order:', err);
    res.status(500).json({ success: false, message: 'Gagal membuat pesanan e-commerce: ' + err.message });
  }
});

export default router;
