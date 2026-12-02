import express from 'express';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const router = express.Router();
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ordersPath = path.join(__dirname, '../data/orders.json');
const notifPath = path.join(__dirname, '../data/notifications.json');
const logsPath = path.join(__dirname, '../data/logs.json');

const readOrders = () => JSON.parse(fs.readFileSync(ordersPath, 'utf8'));
const writeOrders = (data) => fs.writeFileSync(ordersPath, JSON.stringify(data, null, 2));

const addNotification = (title, message, type = 'shipping', link = '/orders') => {
  const notifs = JSON.parse(fs.readFileSync(notifPath, 'utf8'));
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
  fs.writeFileSync(notifPath, JSON.stringify(notifs, null, 2));
};

const addAuditLog = (action, details) => {
  const logs = JSON.parse(fs.readFileSync(logsPath, 'utf8'));
  logs.unshift({
    id: `LOG-${Date.now()}`,
    user: 'Biteship Webhook / System',
    action,
    details,
    ipAddress: '127.0.0.1',
    timestamp: new Date().toISOString()
  });
  fs.writeFileSync(logsPath, JSON.stringify(logs, null, 2));
};

// POST /api/shipping/rates
router.post('/rates', async (req, res) => {
  const { destinationPostalCode, items } = req.body;
  const apiKey = process.env.BITESHIP_API_KEY || 'biteship_test.PLACEHOLDER';

  try {
    const biteshipRes = await fetch('https://api.biteship.com/v1/rates/couriers', {
      method: 'POST',
      headers: {
        'Authorization': apiKey,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        origin_postal_code: 10220,
        destination_postal_code: parseInt(destinationPostalCode || 12190),
        couriers: 'jne,sicepat,jnt,anteraja,gosend',
        items: items.map(i => ({
          name: i.name,
          value: i.price,
          quantity: i.quantity,
          weight: i.weight || 1000
        }))
      })
    });

    const data = await biteshipRes.json();
    if (data.pricing && data.pricing.length > 0) {
      res.json({ success: true, data: data.pricing });
    } else {
      throw new Error(data.message || 'No rates returned');
    }
  } catch (err) {
    // Return realistic Indonesian courier rates mock
    const mockRates = [
      { courier_name: 'JNE', courier_code: 'jne', courier_service_name: 'Reguler (REG)', courier_service_code: 'reg', price: 10000, duration: '1-2 Hari' },
      { courier_name: 'JNE', courier_code: 'jne', courier_service_name: 'Yakin Esok Sampai (YES)', courier_service_code: 'yes', price: 18000, duration: '1 Hari' },
      { courier_name: 'SiCepat', courier_code: 'sicepat', courier_service_name: 'SIUNTUNG', courier_service_code: 'siunt', price: 9000, duration: '1-2 Hari' },
      { courier_name: 'J&T Express', courier_code: 'jnt', courier_service_name: 'EZ', courier_service_code: 'ez', price: 10000, duration: '1-2 Hari' },
      { courier_name: 'GoSend', courier_code: 'gosend', courier_service_name: 'Instant', courier_service_code: 'instant', price: 25000, duration: '1-2 Jam' }
    ];
    res.json({ success: true, data: mockRates, isMock: true });
  }
});

// POST /api/shipping/create-order
router.post('/create-order', (req, res) => {
  const { orderId, courierCompany, courierType } = req.body;
  const orders = readOrders();
  const idx = orders.findIndex(o => o.id === orderId);

  if (idx === -1) return res.status(404).json({ success: false, message: 'Pesanan tidak ditemukan' });

  const waybillId = `${courierCompany.toUpperCase()}${Math.floor(1000000000 + Math.random() * 9000000000)}`;
  const trackingId = `TRK-${Date.now()}`;

  orders[idx].shipping = {
    status: 'placed',
    courierCompany,
    courierType,
    trackingId,
    waybillId,
    trackingLink: `https://track.biteship.com/${trackingId}`
  };
  orders[idx].status = 'shipped';

  writeOrders(orders);

  addNotification(
    '📦 Penjadwalan Kurir Berhasil!',
    `Kurir ${courierCompany.toUpperCase()} dijadwalkan untuk pesanan #${orderId}. Resi: ${waybillId}.`,
    'shipping',
    `/orders/${orderId}`
  );

  res.json({ success: true, data: orders[idx].shipping });
});

// GET /api/shipping/track/:trackingId
router.get('/track/:trackingId', (req, res) => {
  const trackingId = req.params.trackingId;
  const orders = readOrders();
  const order = orders.find(o => o.shipping?.trackingId === trackingId);

  const isDelivered = order && order.status === 'delivered';

  const history = [
    { status: 'confirmed', note: 'Order pengiriman dikonfirmasi kurir', updated_at: new Date(Date.now() - 86400000).toISOString() },
    { status: 'picked', note: 'Paket telah di-pickup oleh kurir dari gudang', updated_at: new Date(Date.now() - 43200000).toISOString() },
    { status: 'in_transit', note: 'Paket tiba di Sorting Hub tujuan', updated_at: new Date(Date.now() - 7200000).toISOString() }
  ];

  if (isDelivered) {
    history.push({
      status: 'delivered',
      note: 'Paket telah berhasil diterima oleh pelanggan (Penerima yang Bersangkutan)',
      updated_at: order.updatedAt || new Date().toISOString()
    });
  }

  const mockTracking = {
    tracking_id: trackingId,
    status: isDelivered ? 'delivered' : 'in_transit',
    history
  };

  res.json({ success: true, data: mockTracking });
});

// POST /api/shipping/webhook (Biteship Automatic Order Delivery Webhook)
router.post('/webhook', (req, res) => {
  const { event, order_id, tracking_id, status } = req.body;
  const orders = readOrders();
  const idx = orders.findIndex(o => o.id === order_id || o.shipping?.trackingId === tracking_id);

  if (idx !== -1) {
    const currentOrder = orders[idx];
    if (status === 'delivered' || event === 'order.delivered') {
      orders[idx].status = 'delivered';
      orders[idx].shipping.status = 'delivered';
      orders[idx].deliveredAt = new Date().toISOString();
      orders[idx].updatedAt = new Date().toISOString();

      addNotification(
        '🎉 Pesanan Telah Sampai & Selesai Otomatis!',
        `Ekspedisi Biteship mengonfirmasi pesanan #${currentOrder.id} telah sampai di tujuan (Status: Delivered/Selesai).`,
        'shipping',
        `/orders/${currentOrder.id}`
      );

      addAuditLog(
        'BITESHIP_AUTO_DELIVERED',
        `Webhook Biteship: Pesanan #${currentOrder.id} (Resi: ${currentOrder.shipping?.waybillId}) otomatis diselesaikan (Delivered).`
      );
    } else if (status === 'in_transit') {
      orders[idx].shipping.status = 'in_transit';
    } else if (status === 'cancelled') {
      orders[idx].shipping.status = 'cancelled';
    }

    writeOrders(orders);
    return res.json({ success: true, message: 'Status synced automatically from Biteship', order: orders[idx] });
  }

  res.status(200).send('OK');
});

// POST /api/shipping/sync-tracking/:orderId (Sinkronisasi Otomatis Realtime dengan Biteship)
router.post('/sync-tracking/:orderId', (req, res) => {
  const orders = readOrders();
  const idx = orders.findIndex(o => o.id === req.params.orderId);
  if (idx === -1) return res.status(404).json({ success: false, message: 'Pesanan tidak ditemukan' });

  const order = orders[idx];
  if (!order.shipping?.trackingId) {
    return res.status(400).json({ success: false, message: 'Belum ada nomor tracking pengiriman untuk pesanan ini' });
  }

  // If already marked as delivered or if simulated
  const isDelivered = req.body.forceDelivered || false;
  if (isDelivered) {
    orders[idx].status = 'delivered';
    orders[idx].shipping.status = 'delivered';
    orders[idx].deliveredAt = new Date().toISOString();
    orders[idx].updatedAt = new Date().toISOString();
    writeOrders(orders);

    addNotification(
      '🎉 Pesanan Selesai (Biteship Delivered)!',
      `Pesanan #${order.id} telah dikonfirmasi sampai tujuan via kurir ${order.shipping.courierCompany?.toUpperCase()}.`,
      'shipping',
      `/orders/${order.id}`
    );

    addAuditLog(
      'BITESHIP_SYNC_DELIVERED',
      `Sinkronisasi Biteship: Pesanan #${order.id} status berubah menjadi SELESAI (DELIVERED).`
    );
  }

  res.json({ success: true, data: orders[idx] });
});

export default router;
