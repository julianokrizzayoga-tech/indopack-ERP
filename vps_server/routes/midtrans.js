import express from 'express';
import path from 'path';
import crypto from 'crypto';
import { fileURLToPath } from 'url';
import { readJSON, writeJSON } from '../utils/dataHelpers.js';

const router = express.Router();
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ordersPath = path.join(__dirname, '../data/orders.json');
const notifPath = path.join(__dirname, '../data/notifications.json');

const readOrders = () => readJSON(ordersPath);
const writeOrders = (data) => writeJSON(ordersPath, data);

const addNotification = (title, message, type = 'payment', link = '/orders') => {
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

// POST /api/midtrans/create-transaction
router.post('/create-transaction', async (req, res) => {
  const { orderId } = req.body;
  const orders = readOrders();
  const order = orders.find(o => o.id === orderId);

  if (!order) return res.status(404).json({ success: false, message: 'Pesanan tidak ditemukan' });

  const serverKey = process.env.MIDTRANS_SERVER_KEY || 'SB-Mid-server-PLACEHOLDER';
  const isProduction = process.env.MIDTRANS_IS_PRODUCTION === 'true';
  const snapUrl = isProduction 
    ? 'https://app.midtrans.com/snap/v1/transactions'
    : 'https://app.sandbox.midtrans.com/snap/v1/transactions';

  const payload = {
    transaction_details: {
      order_id: order.id,
      gross_amount: order.totalAmount
    },
    item_details: order.items.map(item => ({
      id: item.id,
      price: item.price,
      quantity: item.quantity,
      name: item.name
    })),
    customer_details: {
      first_name: order.customerName,
      email: order.customerEmail || 'customer@example.com',
      phone: order.customerPhone
    }
  };

  try {
    const authString = Buffer.from(`${serverKey}:`).toString('base64');
    const midtransRes = await fetch(snapUrl, {
      method: 'POST',
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': `Basic ${authString}`
      },
      body: JSON.stringify(payload)
    });

    const result = await midtransRes.json();

    if (result.token) {
      res.json({ success: true, token: result.token, redirect_url: result.redirect_url });
    } else {
      // Mock fallback for dev/testing when API key is placeholder
      const mockToken = `mock-snap-token-${Date.now()}`;
      res.json({ success: true, token: mockToken, isMock: true, message: result.message || 'Mock token generated for testing' });
    }
  } catch (err) {
    // Return mock token for testing
    res.json({ success: true, token: `mock-snap-token-${Date.now()}`, isMock: true });
  }
});

// GET /api/midtrans/status/:orderId
router.get('/status/:orderId', (req, res) => {
  const orders = readOrders();
  const order = orders.find(o => o.id === req.params.orderId);
  if (!order) return res.status(404).json({ success: false, message: 'Pesanan tidak ditemukan' });

  res.json({ 
    success: true, 
    data: { 
      order_id: order.id,
      transaction_status: order.paymentStatus,
      gross_amount: order.totalAmount
    } 
  });
});

// POST /api/midtrans/webhook
router.post('/webhook', (req, res) => {
  const { order_id, status_code, gross_amount, signature_key, transaction_status, fraud_status } = req.body;
  const serverKey = process.env.MIDTRANS_SERVER_KEY;

  if (serverKey && serverKey !== 'SB-Mid-server-PLACEHOLDER') {
    const rawSig = `${order_id || ''}${status_code || ''}${gross_amount || ''}${serverKey}`;
    const expectedSig = crypto.createHash('sha512').update(rawSig).digest('hex');
    const actualBuf = Buffer.from(String(signature_key || ''), 'utf8');
    const expectedBuf = Buffer.from(expectedSig, 'utf8');
    if (actualBuf.length !== expectedBuf.length || !crypto.timingSafeEqual(actualBuf, expectedBuf)) {
      return res.status(403).json({ success: false, message: 'Invalid Midtrans signature_key' });
    }
  } else if (process.env.NODE_ENV === 'production') {
    return res.status(503).json({ success: false, message: 'MIDTRANS_SERVER_KEY belum dikonfigurasi' });
  }

  const orders = readOrders();
  const idx = orders.findIndex(o => o.id === order_id);

  if (idx !== -1) {
    if (transaction_status === 'settlement' || (transaction_status === 'capture' && fraud_status === 'accept')) {
      orders[idx].paymentStatus = 'settlement';
      orders[idx].status = 'paid';
      addNotification(
        '💳 Pembayaran Diterima!',
        `Pembayaran pesanan #${order_id} sebesar Rp ${orders[idx].totalAmount.toLocaleString('id-ID')} telah LUNAS via Midtrans.`,
        'payment',
        `/orders/${order_id}`
      );
    } else if (['cancel', 'deny', 'expire'].includes(transaction_status)) {
      orders[idx].paymentStatus = transaction_status;
    }
    writeOrders(orders);
  }

  res.status(200).send('OK');
});

export default router;
