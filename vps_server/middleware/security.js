import { createClient } from 'redis';
import { randomBytes } from 'node:crypto';
import { initializeApp, cert, getApps } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { dbAll } from '../db/sqlite.js';

let _pgSecModPromise = null;
async function tryGetPostgresSec() {
  if (!process.env.DATABASE_URL) return null;
  if (!_pgSecModPromise) {
    _pgSecModPromise = import('../db/postgres.js').catch(() => null);
  }
  return _pgSecModPromise;
}

/**
 * Multi-layer server-side security middleware:
 * 1. Security HTTP headers (XSS, clickjacking, MIME sniffing)
 * 2. Redis-backed per-IP + per-endpoint rate limiter (with automatic in-memory fallback)
 * 3. Prototype pollution & honeypot payload guard
 * 4. Firebase Admin ID Token authentication middleware
 * 5. Server-side Cloudflare Turnstile verification helper
 */

const rateBuckets = new Map();
let redisClient = null;
let redisReady = false;

export async function initRedisRateLimiter() {
  const url = process.env.REDIS_URL;
  if (!url) return false;
  try {
    redisClient = createClient({ url });
    redisClient.on('error', (err) => {
      if (redisReady) {
        console.warn('[Redis] Connection lost, falling back to memory limiter:', err.message);
      }
      redisReady = false;
    });
    redisClient.on('ready', () => {
      redisReady = true;
      console.log('[Redis] Rate limiter connected');
    });
    await redisClient.connect();
    return true;
  } catch (err) {
    console.warn('[Redis] Failed to connect, using memory rate limiter:', err.message);
    redisReady = false;
    return false;
  }
}

let firebaseReady = false;

export function initFirebaseAdmin() {
  if (process.env.FIREBASE_AUTH_EMULATOR_HOST) {
    const database = new URL(process.env.DATABASE_URL ?? 'postgresql://invalid');
    const localStaging = process.env.NODE_ENV !== 'production' &&
      process.env.HOST === '127.0.0.1' &&
      process.env.GCLOUD_PROJECT === 'demo-indopack-staging' &&
      process.env.FIREBASE_AUTH_EMULATOR_HOST === '127.0.0.1:19099' &&
      database.hostname === '127.0.0.1' &&
      process.env.REQUIRE_AUTH === 'true';
    if (!localStaging) throw new Error('Firebase Auth Emulator memerlukan staging demo pada loopback.');
    if (getApps().length === 0) initializeApp({ projectId: process.env.GCLOUD_PROJECT });
    firebaseReady = true;
    return true;
  }
  if (firebaseReady || getApps().length > 0) {
    firebaseReady = true;
    return true;
  }
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT;
  if (!raw) {
    console.warn('[Auth] FIREBASE_SERVICE_ACCOUNT not set — admin token auth is in permissive mode until configured.');
    return false;
  }
  try {
    const serviceAccount = JSON.parse(raw);
    initializeApp({
      credential: cert(serviceAccount)
    });
    firebaseReady = true;
    console.log('[Auth] Firebase Admin initialized for ID token verification');
    return true;
  } catch (err) {
    console.error('[Auth] Failed to parse FIREBASE_SERVICE_ACCOUNT:', err.message);
    return false;
  }
}

// Periodic cleanup every 5 minutes for in-memory fallback
setInterval(() => {
  const now = Date.now();
  for (const [key, entry] of rateBuckets.entries()) {
    if (now - entry.windowStart > entry.windowMs * 2) {
      rateBuckets.delete(key);
    }
  }
}, 5 * 60 * 1000).unref();

export function getClientIp(req) {
  const forwarded = req.headers['x-forwarded-for'] || req.headers['cf-connecting-ip'] || req.headers['x-real-ip'];
  if (forwarded) {
    return String(forwarded).split(',')[0].trim();
  }
  return req.ip || req.socket?.remoteAddress || '127.0.0.1';
}

export function securityHeaders(req, res, next) {
  res.removeHeader('X-Powered-By');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('X-Frame-Options', 'DENY');
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.setHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=()');
  next();
}

export function createRateLimiter({ windowMs = 60_000, max = 120, name = 'global' } = {}) {
  return async (req, res, next) => {
    const ip = getClientIp(req);
    const key = `rl:${name}:${ip}:${req.method}`;

    // 1. Redis path (shared across PM2 cluster workers & restarts)
    if (redisReady && redisClient) {
      try {
        const count = await redisClient.incr(key);
        if (count === 1) {
          await redisClient.pExpire(key, windowMs);
        }
        const ttlMs = Math.max(1000, await redisClient.pTTL(key));
        const remaining = Math.max(0, max - count);
        res.setHeader('X-RateLimit-Limit', String(max));
        res.setHeader('X-RateLimit-Remaining', String(remaining));

        if (count > max) {
          const retryAfterSec = Math.max(1, Math.ceil(ttlMs / 1000));
          res.setHeader('Retry-After', String(retryAfterSec));
          return res.status(429).json({
            success: false,
            error: `Terlalu banyak permintaan. Coba lagi dalam ${retryAfterSec} detik.`
          });
        }
        return next();
      } catch {
        // Fallback to in-memory limiter if Redis errors mid-request
      }
    }

    // 2. In-memory fallback
    const now = Date.now();
    const existing = rateBuckets.get(key);

    if (!existing || now - existing.windowStart >= windowMs) {
      rateBuckets.set(key, { count: 1, windowStart: now, windowMs });
      res.setHeader('X-RateLimit-Limit', String(max));
      res.setHeader('X-RateLimit-Remaining', String(max - 1));
      return next();
    }

    existing.count += 1;
    const remaining = Math.max(0, max - existing.count);
    res.setHeader('X-RateLimit-Limit', String(max));
    res.setHeader('X-RateLimit-Remaining', String(remaining));

    if (existing.count > max) {
      const retryAfterSec = Math.max(1, Math.ceil((existing.windowStart + windowMs - now) / 1000));
      res.setHeader('Retry-After', String(retryAfterSec));
      return res.status(429).json({
        success: false,
        error: `Terlalu banyak permintaan. Coba lagi dalam ${retryAfterSec} detik.`
      });
    }

    return next();
  };
}

export function normalizeRole(rawRole) {
  const r = String(rawRole || '').trim().toLowerCase();
  if (r === 'owner' || r === 'super admin' || r === 'superadmin') return 'owner';
  if (r === 'admin' || r === 'finance admin' || r === 'finance') return 'admin';
  if (r === 'operator' || r === 'warehouse staff' || r === 'staff' || r === 'kasir' || r === 'gudang') return 'operator';
  return 'operator';
}

async function resolveUserRole(decoded) {
  if (decoded?.role) return normalizeRole(decoded.role);
  const email = String(decoded?.email || '').trim().toLowerCase();
  const ownerList = (process.env.OWNER_EMAILS || '').split(',').map((s) => s.trim().toLowerCase()).filter(Boolean);
  if (email && ownerList.includes(email)) return 'owner';

  if (!email) return 'operator';
  const pg = await tryGetPostgresSec();
  const role = pg?.isPostgresActive?.()
    ? await pg.pgCariRoleEmail(email)
    : dbAll('users').find((u) => String(u.email || '').trim().toLowerCase() === email)?.role;
  return normalizeRole(role);
}

export async function verifyFirebaseAuth(req, res, next) {
  const production = process.env.NODE_ENV === 'production';
  const enforceAuth = production || process.env.REQUIRE_AUTH === 'true' ||
    (firebaseReady && process.env.REQUIRE_AUTH !== 'false');
  if (!enforceAuth) {
    req.userRole = 'owner';
    return next();
  }
  if (!firebaseReady) {
    return res.status(503).json({
      success: false,
      error: 'Autentikasi server belum dikonfigurasi (FIREBASE_SERVICE_ACCOUNT).'
    });
  }

  // 1. Cek Bearer ID Token (digunakan oleh Flutter Mobile APK)
  const authHeader = req.headers.authorization || '';
  const match = authHeader.match(/^Bearer\s+(.+)$/i);
  if (match) {
    try {
      const decoded = await getAuth().verifyIdToken(match[1]);
      req.user = decoded;
      req.userRole = await resolveUserRole(decoded);
      return next();
    } catch (err) {
      // Jika Bearer token gagal, coba periksa session cookie jika ada
    }
  }

  // 2. Cek Firebase Session Cookie (HttpOnly) pengganti Better Auth untuk Web Admin
  const cookieHeader = req.headers.cookie || '';
  const cookieMatch = cookieHeader.match(/(?:^|;\s*)(?:session|__session)=([^;]*)/);
  const sessionCookie = cookieMatch ? decodeURIComponent(cookieMatch[1]) : null;

  if (sessionCookie) {
    try {
      const decoded = await getAuth().verifySessionCookie(sessionCookie, true);
      req.user = decoded;
      req.userRole = await resolveUserRole(decoded);
      return next();
    } catch (err) {
      return res.status(401).json({
        success: false,
        error: 'Sesi login telah berakhir atau dibatalkan. Silakan masuk kembali.'
      });
    }
  }

  return res.status(401).json({
    success: false,
    error: 'Akses ditolak. Token autentikasi atau sesi login diperlukan.'
  });
}

export function optionalFirebaseAuth(req, res, next) {
  const hasSession = /(?:^|;\s*)(?:session|__session)=/.test(req.headers.cookie || '');
  if (req.headers.authorization || hasSession) {
    return verifyFirebaseAuth(req, res, next);
  }
  return next();
}

export function requireRole(...allowedRoles) {
  const allowed = new Set(allowedRoles.map(normalizeRole));
  return (req, res, next) => {
    const role = req.userRole || 'operator';
    if (!allowed.has(role)) {
      return res.status(403).json({
        success: false,
        error: `Akses ditolak. Role '${role}' tidak diizinkan (butuh: ${[...allowed].join('/')}).`
      });
    }
    return next();
  };
}

export function isDateInLockedPeriod(dateStr) {
  if (!dateStr) return null;
  const iso = String(dateStr).slice(0, 10);
  const locks = dbAll('kunciPeriode').filter((k) => k.locked !== false);
  return locks.find((k) => k.dari && k.sampai && iso >= k.dari && iso <= k.sampai) || null;
}

const DANGEROUS_KEYS = new Set(['__proto__', 'constructor', 'prototype']);
const loginTickets = new Map();
const LOGIN_TICKET_TTL_MS = 5 * 60 * 1000;

setInterval(() => {
  const now = Date.now();
  for (const [k, v] of loginTickets.entries()) {
    if (!v || now > v.expiresAt) loginTickets.delete(k);
  }
}, 5 * 60 * 1000).unref();

function hasDangerousKeys(obj, depth = 0) {
  if (!obj || typeof obj !== 'object' || depth > 8) return false;
  for (const key of Object.keys(obj)) {
    if (DANGEROUS_KEYS.has(key)) return true;
    if (typeof obj[key] === 'object' && hasDangerousKeys(obj[key], depth + 1)) {
      return true;
    }
  }
  return false;
}

export function payloadGuard(req, res, next) {
  if (req.body && typeof req.body === 'object') {
    if (hasDangerousKeys(req.body)) {
      return res.status(400).json({ success: false, error: 'Payload tidak valid.' });
    }
    if (req.body._hp_website || req.body.honeypot) {
      return res.status(403).json({ success: false, error: 'Permintaan ditolak.' });
    }
  }
  next();
}

function issueLoginTicket(remoteIp, email = '') {
  const ticket = randomBytes(24).toString('base64url');
  const expiresAt = new Date(Date.now() + LOGIN_TICKET_TTL_MS).toISOString();
  loginTickets.set(ticket, {
    ip: String(remoteIp || ''),
    email: String(email || '').trim().toLowerCase(),
    expiresAt: Date.now() + LOGIN_TICKET_TTL_MS
  });
  return { ticket, expiresAt };
}

export async function verifyLoginTicket(ticket, remoteIp, email = '') {
  const secretKey = process.env.CLOUDFLARE_SECRET_KEY;
  if (!secretKey && process.env.NODE_ENV !== 'production') {
    return { success: true };
  }
  if (!ticket || typeof ticket !== 'string') {
    return { success: false, error: 'Tiket login Cloudflare diperlukan.' };
  }
  const entry = loginTickets.get(ticket);
  if (!entry || Date.now() > entry.expiresAt) {
    loginTickets.delete(ticket);
    return { success: false, error: 'Tiket login sudah kedaluwarsa atau tidak valid.' };
  }
  const normEmail = String(email || '').trim().toLowerCase();
  if (entry.email && normEmail && entry.email !== normEmail) {
    return { success: false, error: 'Tiket login tidak cocok dengan email.' };
  }
  if (entry.ip && remoteIp && entry.ip !== String(remoteIp)) {
    return { success: false, error: 'Tiket login tidak cocok dengan alamat IP.' };
  }
  loginTickets.delete(ticket);
  return { success: true };
}

export async function verifyTurnstileToken(token, remoteIp, email = '') {
  const secretKey = process.env.CLOUDFLARE_SECRET_KEY;
  if (!secretKey) {
    if (process.env.NODE_ENV === 'production') {
      return { success: false, error: 'CLOUDFLARE_SECRET_KEY belum dikonfigurasi di server.' };
    }
    return { success: true, ...issueLoginTicket(remoteIp, email) };
  }
  if (!token) {
    return { success: false, error: 'Token Cloudflare Turnstile wajib dikirim.' };
  }
  const form = new URLSearchParams();
  form.append('secret', secretKey);
  form.append('response', String(token));
  if (remoteIp) form.append('remoteip', remoteIp);

  const response = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', {
    method: 'POST',
    body: form,
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' }
  });
  const outcome = await response.json().catch(() => ({}));
  return outcome?.success
    ? { success: true, ...issueLoginTicket(remoteIp, email) }
    : { success: false, error: 'Verifikasi Cloudflare Turnstile gagal.', codes: outcome?.['error-codes'] };
}
