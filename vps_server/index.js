import './instrument.mjs';
import express from 'express';
import cors from 'cors';
import dotenv from 'dotenv';
import * as Sentry from '@sentry/node';
import {
  securityHeaders,
  createRateLimiter,
  payloadGuard,
  initRedisRateLimiter,
  initFirebaseAdmin,
  verifyFirebaseAuth,
  optionalFirebaseAuth,
  requireRole,
  verifyTurnstileToken,
  verifyLoginTicket,
  getClientIp
} from './middleware/security.js';
import { initSqliteDb, registerSseClient, sendPushNotification } from './db/sqlite.js';
import { initPostgresDb, isPostgresActive } from './db/postgres.js';
import { assertPrimaryDatabase } from './db/primaryStore.js';
import { seedCoaAccounts } from './utils/doubleEntry.js';
import productsRouter from './routes/products.js';
import ordersRouter from './routes/orders.js';
import shippingRouter from './routes/shipping.js';
import ongkirRouter from './routes/ongkir.js';
import { prosesWebhookBiteship } from './utils/ongkirBiteship.js';
import { kirimAlertStandbyGudang } from './utils/gudangStandbyAlert.js';
import notificationsRouter from './routes/notifications.js';
import reportsRouter from './routes/reports.js';
import invoicesRouter from './routes/invoices.js';
import transactionsRouter from './routes/transactions.js';
import buktiKasRouter from './routes/buktiKas.js';
import usersRouter from './routes/users.js';
import authRouter from './routes/auth.js';
import logsRouter from './routes/logs.js';
import promosRouter from './routes/promos.js';
import balanceRouter from './routes/balance.js';
import customersRouter from './routes/customers.js';
import suratJalanRouter from './routes/suratJalan.js';
import brandsRouter from './routes/brands.js';
import hutangPiutangRouter from './routes/hutangPiutang.js';
import gajiRouter from './routes/gaji.js';
import resepHppRouter from './routes/resepHpp.js';
import appSettingsRouter from './routes/appSettings.js';
import kunciPeriodeRouter from './routes/kunciPeriode.js';
import jurnalRouter from './routes/jurnal.js';
import workOrdersRouter from './routes/workOrders.js';
import quotationsRouter from './routes/quotations.js';
import rekonsiliasiRouter from './routes/rekonsiliasi.js';
import maintenanceRouter from './routes/maintenance.js';
import reorderingRulesRouter from './routes/reorderingRules.js';
import purchaseOrdersRouter from './routes/purchaseOrders.js';
import screensRouter from './routes/screens.js';
import { buatDefaultRouterHermesStaging } from './routes/hermesWa.js';
import { buatRouterTelegram } from './routes/telegramBot.js';
import { buatRouterAgentWeb } from './routes/agentWeb.js';

dotenv.config();

initFirebaseAdmin();
initSqliteDb();
await initPostgresDb();
assertPrimaryDatabase({ postgresActive: isPostgresActive() });
await seedCoaAccounts();
initRedisRateLimiter();



const app = express();
app.set('trust proxy', 1);
const port = process.env.PORT || 3001;
const host = process.env.HOST || '127.0.0.1';

const defaultOrigins = [
  'http://localhost:5173',
  'http://localhost:8080',
  'http://127.0.0.1:5173',
  'http://124.156.207.199',
  'http://124.156.207.199:8080'
];
const allowedOrigins = process.env.ALLOWED_ORIGINS
  ? process.env.ALLOWED_ORIGINS.split(',').map(s => s.trim()).filter(Boolean)
  : defaultOrigins;

app.use(securityHeaders);
app.use(cors({
  origin(origin, callback) {
    if (!origin || allowedOrigins.includes(origin)) {
      return callback(null, true);
    }
    return callback(new Error('Origin tidak diizinkan oleh CORS'));
  },
  credentials: true
}));

// BiteShip installation handshake: terima request kosong untuk application/json sebelum express.json()
app.use('/api/ongkir/webhook', (req, res, next) => {
  if (req.method === 'GET' || req.method === 'HEAD') {
    return res.status(200).send('ok');
  }
  const len = req.headers['content-length'];
  if (len === '0' || len === 0) {
    return res.status(200).send('ok');
  }
  next();
});

app.use(express.json({
  limit: '5mb',
  verify: (req, _res, buf) => {
    req.rawBody = buf;
  },
}));

// Tangani SyntaxError dari body parser jika request ke webhook mengirim body kosong / spasi
app.use((err, req, res, next) => {
  if (err instanceof SyntaxError && req.path === '/api/ongkir/webhook') {
    return res.status(200).send('ok');
  }
  next(err);
});

app.use(express.urlencoded({ extended: true, limit: '5mb' }));
app.use(payloadGuard);

// Multi-layer rate limiting (global + stricter limit for sensitive routes)
const globalLimiter = createRateLimiter({ windowMs: 60_000, max: 180, name: 'global' });
const strictLimiter = createRateLimiter({ windowMs: 60_000, max: 30, name: 'strict' });
const ongkirLimiter = createRateLimiter({ windowMs: 60_000, max: 30, name: 'ongkir' });
app.use('/api/', globalLimiter);

app.post('/api/verify-turnstile', strictLimiter, async (req, res) => {
  const token = req.body?.token;
  const email = req.body?.email;
  const result = await verifyTurnstileToken(token, getClientIp(req), email);
  if (!result.success) {
    return res.status(403).json(result);
  }
  return res.json({
    success: true,
    message: 'Cloudflare Turnstile verified',
    ticket: result.ticket,
    expiresAt: result.expiresAt
  });
});

app.post('/api/auth/verify-ticket', strictLimiter, async (req, res) => {
  const { ticket, email } = req.body || {};
  const result = await verifyLoginTicket(ticket, getClientIp(req), email);
  if (!result.success) {
    return res.status(403).json(result);
  }
  return res.json({ success: true, message: 'Tiket login sah' });
});

app.get('/api/health', (req, res) => {
  res.json({
    success: true,
    storage: isPostgresActive() ? 'postgresql-drizzle-multiworker' : 'sqlite-prepared-statement',
    workerPid: process.pid,
    authEnforced: process.env.NODE_ENV === 'production' || process.env.REQUIRE_AUTH === 'true',
    timestamp: new Date().toISOString()
  });
});

// Realtime Server-Sent Events (SSE) stream for Web & APK sync
app.get('/api/events', verifyFirebaseAuth, (req, res) => {
  res.setHeader('Content-Type', 'text/event-stream');
  res.setHeader('Cache-Control', 'no-cache');
  res.setHeader('Connection', 'keep-alive');
  res.flushHeaders?.();
  res.write(`event: connected\ndata: ${JSON.stringify({ ok: true })}\n\n`);
  registerSseClient(res);
});

// Push notification trigger (FCM to indopack_staff APK topic)
app.post('/api/push', strictLimiter, verifyFirebaseAuth, async (req, res) => {
  const { title, body, data } = req.body || {};
  const result = await sendPushNotification({
    title: title || 'IndoPack Lestari',
    body: body || 'Pembaruan data operasional pabrik.',
    data: data || {}
  });
  res.json({ success: true, ...result });
});

// Public read for storefront catalog, auth-protected for writes
const authOnWrite = (req, res, next) => (req.method === 'GET' ? next() : verifyFirebaseAuth(req, res, next));
const authProductsRead = (req, res, next) => (req.method === 'GET' ? optionalFirebaseAuth(req, res, next) : verifyFirebaseAuth(req, res, next));
const adminOnDelete = (req, res, next) => (req.method === 'DELETE' ? requireRole('owner', 'admin')(req, res, next) : next());
const adminOnProductWrite = (req, res, next) => (['GET', 'HEAD', 'OPTIONS'].includes(req.method) ? next() : requireRole('owner', 'admin')(req, res, next));
const onlyOwnerAdmin = requireRole('owner', 'admin');

app.get('/api/me', verifyFirebaseAuth, (req, res) => {
  res.json({
    success: true,
    data: {
      uid: req.user?.uid || 'dev',
      email: req.user?.email || 'owner@indopacklestari.com',
      role: req.userRole || 'owner'
    }
  });
});

app.use('/api/products', authProductsRead, adminOnProductWrite, productsRouter);
app.use('/api/stok', authProductsRead, adminOnProductWrite, productsRouter);
app.use('/api/stock', authProductsRead, adminOnProductWrite, productsRouter);

app.use('/api/orders', strictLimiter, ordersRouter);
app.use('/api/midtrans', (req, res) => res.status(410).json({ success: false, error: 'Midtrans dinonaktifkan pada sistem IndoPack ERP.' }));
app.use('/api/shipping', strictLimiter, verifyFirebaseAuth, onlyOwnerAdmin, shippingRouter);
const biteshipWebhookState = new Map();
app.all('/api/ongkir/webhook', strictLimiter, (req, res) => {
  // Ping instalasi BiteShip mengirim GET/POST body kosong `{}` atau `{ event: 'ping' }` dan mengharapkan HTTP 200 OK dengan respons 'ok'.
  if (req.method === 'GET' || req.method === 'HEAD') {
    return res.status(200).send('ok');
  }
  if (!req.body || (typeof req.body === 'object' && Object.keys(req.body).length === 0) || req.body?.event === 'ping') {
    return res.status(200).send('ok');
  }
  const secret = process.env.BITESHIP_WEBHOOK_SECRET;
  if (process.env.NODE_ENV === 'production' && !secret) {
    return res.status(503).json({ success: false, error: 'BITESHIP_WEBHOOK_SECRET belum dikonfigurasi di server.' });
  }
  if (secret && req.header('x-biteship-signature') !== secret && req.query.secret !== secret) {
    return res.status(403).json({ success: false, error: 'Signature webhook BiteShip tidak valid.' });
  }
  try {
    const data = prosesWebhookBiteship(req.body, { stateMap: biteshipWebhookState });
    // === GUDANG STANDBY ALERT (BiteShip kurir ditetapkan -> notif ke staf) ===
    setImmediate(async () => {
      try {
        const rawStatusWh = String(req.body?.status || '').trim().toLowerCase();
        const courierInfoWh = req.body?.courier || {};
        const sjIdWh = String(req.body?.reference_id || req.body?.order_id || '').trim();
        const staffMapRaw = String(process.env.TELEGRAM_STAFF_MAP_JSON || '{}').trim();
        const staffMapWh = JSON.parse(staffMapRaw.replace(/^['"](.*)['"]\$/, '$1'));
        await kirimAlertStandbyGudang({
          rawStatus: rawStatusWh,
          orderId: data.orderId,
          waybill: data.waybill,
          suratJalanId: sjIdWh,
          courierInfo: courierInfoWh,
          botToken: process.env.TELEGRAM_BOT_TOKEN,
          staffMap: staffMapWh,
        });
      } catch (alertErr) {
        console.error('[GudangAlert] Error async standby alert:', alertErr.message);
      }
    });
    return res.status(200).json({ success: true, data });
  } catch (err) {
    return res.status(err.status || 400).json({ success: false, error: err.message });
  }
});
app.use('/api/ongkir', ongkirLimiter, verifyFirebaseAuth, ongkirRouter);
app.use('/api/notifications', verifyFirebaseAuth, notificationsRouter);
app.use('/api/reports', verifyFirebaseAuth, onlyOwnerAdmin, reportsRouter);
app.use('/api/invoices', verifyFirebaseAuth, onlyOwnerAdmin, invoicesRouter);
app.use('/api/customers', verifyFirebaseAuth, onlyOwnerAdmin, customersRouter);
app.use('/api/surat-jalan', verifyFirebaseAuth, adminOnDelete, suratJalanRouter);
app.use('/api/transactions', verifyFirebaseAuth, onlyOwnerAdmin, transactionsRouter);
app.use('/api/bukti-kas', verifyFirebaseAuth, onlyOwnerAdmin, strictLimiter, buktiKasRouter);
app.use('/api/auth', authRouter);
app.use('/api/users', strictLimiter, verifyFirebaseAuth, usersRouter);
app.use('/api/logs', verifyFirebaseAuth, onlyOwnerAdmin, logsRouter);
app.use('/api/promos', authOnWrite, promosRouter);
app.use('/api/balance', verifyFirebaseAuth, onlyOwnerAdmin, balanceRouter);
app.use('/api/brands', authOnWrite, brandsRouter);
app.use('/api/hutang-piutang', verifyFirebaseAuth, hutangPiutangRouter);
app.use('/api/gaji', verifyFirebaseAuth, gajiRouter);
app.use('/api/resep-hpp', verifyFirebaseAuth, onlyOwnerAdmin, resepHppRouter);
app.use('/api/app-settings', verifyFirebaseAuth, appSettingsRouter);
app.use('/api/kunci-periode', verifyFirebaseAuth, kunciPeriodeRouter);
app.use('/api/jurnal', verifyFirebaseAuth, jurnalRouter);
app.use('/api/work-orders', verifyFirebaseAuth, workOrdersRouter);
app.use('/api/quotations', verifyFirebaseAuth, onlyOwnerAdmin, quotationsRouter);
app.use('/api/rekonsiliasi', verifyFirebaseAuth, onlyOwnerAdmin, rekonsiliasiRouter);
app.use('/api/maintenance', verifyFirebaseAuth, maintenanceRouter);
app.use('/api/reordering-rules', verifyFirebaseAuth, onlyOwnerAdmin, reorderingRulesRouter);
app.use('/api/purchase-orders', verifyFirebaseAuth, purchaseOrdersRouter);
app.use('/api/screens', verifyFirebaseAuth, screensRouter);
app.use('/api/agent', verifyFirebaseAuth, buatRouterAgentWeb());
if (process.env.HERMES_STAGING_ENABLED === 'true' || process.env.TELEGRAM_BOT_TOKEN) {
  const hermesStaging = buatDefaultRouterHermesStaging();
  app.use('/api/hermes-wa', strictLimiter, hermesStaging.router);
  app.use('/api/telegram', strictLimiter, buatRouterTelegram({ layananHermes: hermesStaging.layanan }));
}

if (process.env.SENTRY_DSN) {
  Sentry.setupExpressErrorHandler(app);
}

app.use((err, req, res, next) => {
  console.error('[Server Error]', err?.stack || err);
  res.status(err?.status || 500).json({
    success: false,
    error: process.env.NODE_ENV === 'production' ? 'Terjadi kesalahan pada server.' : (err?.message || 'Internal Server Error')
  });
});

app.listen(port, host, () => {
  console.log(`Warehouse Admin API running on http://${host}:${port}`);
});
