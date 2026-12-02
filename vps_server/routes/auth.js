import { Router } from 'express';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import {
  verifyFirebaseAuth,
  normalizeRole,
  createRateLimiter,
  verifyTurnstileToken,
  verifyLoginTicket,
  getClientIp
} from '../middleware/security.js';
import { dbAll } from '../db/sqlite.js';
import { addAuditLog } from '../utils/dataHelpers.js';

let _pgModPromise = null;
async function tryLoadPostgresHelpers() {
  if (!process.env.DATABASE_URL) return null;
  if (!_pgModPromise) {
    _pgModPromise = import('../db/postgres.js').catch(() => null);
  }
  return _pgModPromise;
}

const SESSION_COOKIE_EXPIRY_MS = 5 * 24 * 60 * 60 * 1000;
const FORGOT_IP_WINDOW_MS = 60 * 60 * 1000; // 1 jam
const FORGOT_IP_MAX = 3;
const FORGOT_EMAIL_WINDOW_MS = 10 * 60 * 1000; // 10 menit
const FORGOT_EMAIL_MAX = 1;

export const NEUTRAL_FORGOT_PASSWORD_MESSAGE =
  'Jika email terdaftar sebagai staf aktif, tautan pengaturan ulang kata sandi telah dikirim.';

const ALLOWED_STAFF_ROLES = new Set(['Owner', 'Admin', 'Operator']);

export function normalizeWhitelistRole(rawRole) {
  const r = String(rawRole || '').trim().toLowerCase();
  if (r === 'owner' || r === 'super_admin' || r === 'superadmin') return 'Owner';
  if (r === 'admin' || r === 'finance' || r === 'finance admin' || r === 'akuntan') return 'Admin';
  if (r === 'operator' || r === 'staff' || r === 'gudang' || r === 'kasir') return 'Operator';
  return ALLOWED_STAFF_ROLES.has(rawRole) ? rawRole : null;
}

export function isStrongPassword(password) {
  const s = String(password || '');
  return s.length >= 10 && /[A-Z]/.test(s) && /[a-z]/.test(s) && /[0-9]/.test(s);
}

function defaultFindUserRecordByEmail(email) {
  const target = String(email || '').trim().toLowerCase();
  if (!target) return null;
  const users = dbAll('users') || [];
  return users.find((u) => String(u.email || '').trim().toLowerCase() === target) || null;
}

async function defaultConfirmPasswordResetOob(oobCode, newPassword) {
  const apiKey = process.env.FIREBASE_WEB_API_KEY || process.env.FIREBASE_API_KEY || '';
  if (!apiKey) {
    throw Object.assign(new Error('FIREBASE_WEB_API_KEY belum dikonfigurasi di server.'), { status: 503 });
  }
  const res = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=${encodeURIComponent(apiKey)}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ oobCode, newPassword }),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const code = data?.error?.message || 'RESET_PASSWORD_FAILED';
    throw Object.assign(new Error(`Gagal memverifikasi kode reset (${code}).`), { status: 400 });
  }
  return { email: String(data.email || '').trim().toLowerCase() };
}

export function createAuthRouter(deps = {}) {
  const router = Router();
  const getAuthImpl = deps.getAuth || (() => getAuth());
  const getFirestoreImpl = deps.getFirestore || (() => getFirestore());
  const verifyTurnstileImpl = deps.verifyTurnstileToken || verifyTurnstileToken;
  const verifyLoginTicketImpl = deps.verifyLoginTicket || verifyLoginTicket;
  const appendAuditLogImpl = deps.appendAuditLog || addAuditLog;
  const findUserByEmailImpl = deps.findUserByEmail || defaultFindUserRecordByEmail;
  const isPostgresActiveImpl = deps.isPostgresActive || null;
  const pgCariRoleEmailImpl = deps.pgCariRoleEmail || null;
  const sendResetEmailImpl = deps.sendResetEmail || null;
  const confirmOobImpl = deps.confirmPasswordResetOob || defaultConfirmPasswordResetOob;
  const nowFn = deps.now || (() => Date.now());

  const loginLimiter = deps.loginLimiter || createRateLimiter({ windowMs: 15 * 60 * 1000, max: 5, name: 'auth_login' });
  const forgotIpHits = new Map();
  const forgotEmailHits = new Map();

  function pruneHits(bucketMap, key, windowMs, now) {
    const arr = (bucketMap.get(key) || []).filter((ts) => now - ts < windowMs);
    bucketMap.set(key, arr);
    return arr;
  }

  async function recordAudit(event, details, meta = {}) {
    try {
      appendAuditLogImpl(event, details, meta.email || 'System');
    } catch {
      // Abaikan jika SQLite lokal tidak aktif dalam pengujian terisolasi
    }
    try {
      const fs = getFirestoreImpl();
      if (fs && typeof fs.collection === 'function') {
        await fs.collection('audit_logs').add({
          event,
          details,
          ...meta,
          timestamp: new Date(nowFn()).toISOString(),
          createdAt: nowFn(),
        });
      }
    } catch {
      // Best-effort Firestore audit log write
    }
  }

  /**
   * POST /api/auth/session
   * Menukar Firebase ID Token dengan Session Cookie HttpOnly
   */
  router.post('/session', loginLimiter, async (req, res) => {
    const { idToken, turnstileToken, loginTicket } = req.body || {};
    if (!idToken) {
      return res.status(400).json({ success: false, error: 'idToken diperlukan.' });
    }

    try {
      const auth = getAuthImpl();
      const decodedId = await auth.verifyIdToken(idToken, true);
      const email = String(decodedId?.email || '').trim().toLowerCase();
      const ip = getClientIp(req);

      if (loginTicket) {
        const ticketRes = await verifyLoginTicketImpl(loginTicket, ip, email);
        if (!ticketRes.success) {
          return res.status(403).json(ticketRes);
        }
      } else if (turnstileToken || process.env.CLOUDFLARE_SECRET_KEY) {
        const cfRes = await verifyTurnstileImpl(turnstileToken, ip, email);
        if (!cfRes.success) {
          return res.status(403).json(cfRes);
        }
      }

      const userRecord = findUserByEmailImpl(email);
      if (userRecord && (userRecord.isActive === false || String(userRecord.status || '').toLowerCase() === 'inactive')) {
        return res.status(403).json({
          success: false,
          error: 'Akun staf telah dinonaktifkan oleh Owner.',
        });
      }

      const sessionCookie = await auth.createSessionCookie(idToken, {
        expiresIn: SESSION_COOKIE_EXPIRY_MS,
      });

      const isProd = process.env.NODE_ENV === 'production';
      res.cookie('session', sessionCookie, {
        maxAge: SESSION_COOKIE_EXPIRY_MS,
        httpOnly: true,
        secure: isProd,
        sameSite: isProd ? 'strict' : 'lax',
        path: '/',
      });

      const decoded = await auth.verifySessionCookie(sessionCookie, false);
      const pg = !isPostgresActiveImpl ? await tryLoadPostgresHelpers() : null;
      const pgActive = isPostgresActiveImpl ? isPostgresActiveImpl() : Boolean(pg?.isPostgresActive?.());
      const role = pgActive
        ? await (pgCariRoleEmailImpl || pg?.pgCariRoleEmail)?.(email)
        : userRecord?.role;

      return res.json({
        success: true,
        message: 'Sesi login HttpOnly berhasil dibuat.',
        user: {
          uid: decoded.uid,
          email: decoded.email,
          role: normalizeRole(role),
        },
      });
    } catch (err) {
      return res.status(401).json({ success: false, error: 'Gagal membuat sesi login: ' + err.message });
    }
  });

  /**
   * POST /api/auth/forgot-password
   * Proteksi 4 lapis:
   * 1. Validasi CAPTCHA Server-Side (400 jika kosong, 403 jika tidak valid)
   * 2. Strict Rate Limiting: max 3 req/jam/IP & 1 req/10 menit/email (429)
   * 3. Whitelist Staf Aktif Firestore (`users/{email}`: isActive === true && role ∈ ['Owner','Admin','Operator'])
   * 4. Anti-Enumeration Response (selalu HTTP 200 pesan netral yang identik)
   */
  router.post('/forgot-password', async (req, res) => {
    const rawEmail = String(req.body?.email || '').trim().toLowerCase();
    const rawCaptcha = String(req.body?.turnstileToken || req.body?.captchaToken || '').trim();
    const ip = getClientIp(req);

    // Lapis 1: Server-Side CAPTCHA
    if (!rawCaptcha) {
      return res.status(400).json({
        success: false,
        error: 'Token keamanan CAPTCHA (Turnstile / reCAPTCHA) wajib dikirim.',
      });
    }
    const cfRes = await verifyTurnstileImpl(rawCaptcha, ip, rawEmail);
    if (!cfRes?.success) {
      await recordAudit('PASSWORD_RESET_BLOCKED_CAPTCHA', `Verifikasi CAPTCHA gagal untuk ${rawEmail || '-'} dari ${ip}`, {
        email: rawEmail,
        ip,
      });
      return res.status(403).json({
        success: false,
        error: cfRes?.error || 'Verifikasi CAPTCHA tidak valid.',
      });
    }

    if (!rawEmail || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(rawEmail)) {
      return res.status(400).json({ success: false, error: 'Format email tidak valid.' });
    }

    // Lapis 2: Strict Dual Rate Limiting (3/jam per IP, 1/10 menit per email)
    const now = nowFn();
    const ipRecent = pruneHits(forgotIpHits, ip, FORGOT_IP_WINDOW_MS, now);
    if (ipRecent.length >= FORGOT_IP_MAX) {
      const retrySec = Math.max(1, Math.ceil((ipRecent[0] + FORGOT_IP_WINDOW_MS - now) / 1000));
      res.setHeader('Retry-After', String(retrySec));
      return res.status(429).json({
        success: false,
        error: `Terlalu banyak permintaan reset dari IP ini. Coba lagi dalam ${retrySec} detik.`,
      });
    }
    const emailRecent = pruneHits(forgotEmailHits, rawEmail, FORGOT_EMAIL_WINDOW_MS, now);
    if (emailRecent.length >= FORGOT_EMAIL_MAX) {
      const retrySec = Math.max(1, Math.ceil((emailRecent[0] + FORGOT_EMAIL_WINDOW_MS - now) / 1000));
      res.setHeader('Retry-After', String(retrySec));
      return res.status(429).json({
        success: false,
        error: `Permintaan reset untuk email ini dibatasi 1x per 10 menit. Coba lagi dalam ${retrySec} detik.`,
      });
    }

    ipRecent.push(now);
    forgotIpHits.set(ip, ipRecent);
    emailRecent.push(now);
    forgotEmailHits.set(rawEmail, emailRecent);

    // Lapis 3: Whitelist Staf Aktif Firestore via Firebase Admin SDK
    let fsDoc = null;
    try {
      const fs = getFirestoreImpl();
      if (!fs || typeof fs.collection !== 'function') {
        throw new Error('Firestore Admin belum terinisialisasi.');
      }
      fsDoc = await fs.collection('users').doc(rawEmail).get();
    } catch (err) {
      console.error('[Forgot Password Firestore Error]', err.message);
      return res.status(503).json({
        success: false,
        error: 'Layanan verifikasi staf sedang tidak tersedia.',
      });
    }

    const userData = fsDoc?.exists ? fsDoc.data() || {} : null;
    const roleNorm = userData ? normalizeWhitelistRole(userData.role) : null;
    const isActiveStaff = Boolean(fsDoc?.exists && userData?.isActive === true && roleNorm && ALLOWED_STAFF_ROLES.has(roleNorm));

    if (!isActiveStaff) {
      const reason = !fsDoc?.exists
        ? 'NOT_REGISTERED_IN_USERS'
        : userData?.isActive !== true
        ? 'USER_INACTIVE'
        : 'INVALID_ROLE';
      await recordAudit(
        'PASSWORD_RESET_BLOCKED_UNREGISTERED',
        `Percobaan reset password ditolak (${reason}) untuk ${rawEmail} dari IP ${ip}`,
        { email: rawEmail, ip, reason }
      );
      // Lapis 4: Selalu HTTP 200 dengan pesan netral anti-enumeration
      return res.status(200).json({
        success: true,
        message: NEUTRAL_FORGOT_PASSWORD_MESSAGE,
      });
    }

    try {
      const resetLink = await getAuthImpl().generatePasswordResetLink(rawEmail);
      if (sendResetEmailImpl) {
        await sendResetEmailImpl(rawEmail, resetLink, roleNorm);
      }
      await recordAudit(
        'PASSWORD_RESET_LINK_GENERATED',
        `Tautan reset password dibuat untuk staf aktif ${rawEmail} (${roleNorm})`,
        { email: rawEmail, role: roleNorm, ip }
      );
      return res.status(200).json({
        success: true,
        message: NEUTRAL_FORGOT_PASSWORD_MESSAGE,
      });
    } catch (err) {
      console.error('[Forgot Password Generate Error]', err.message);
      await recordAudit(
        'PASSWORD_RESET_ERROR',
        `Gagal membuat link reset untuk ${rawEmail}: ${err.message}`,
        { email: rawEmail, ip }
      );
      // Tetap respons netral agar keberadaan akun tidak bocor bila user tidak ada di Auth
      return res.status(200).json({
        success: true,
        message: NEUTRAL_FORGOT_PASSWORD_MESSAGE,
      });
    }
  });

  /**
   * POST /api/auth/reset-password
   * Menegakkan kebijakan sandi >=10 karakter (huruf besar, huruf kecil, angka)
   * lalu memanggil revokeRefreshTokens(uid) agar seluruh sesi lama langsung keluar.
   */
  router.post('/reset-password', async (req, res) => {
    const { oobCode, idToken, newPassword } = req.body || {};
    if (!isStrongPassword(newPassword)) {
      return res.status(400).json({
        success: false,
        error: 'Kata sandi baru wajib minimal 10 karakter dengan kombinasi huruf besar, huruf kecil, dan angka.',
      });
    }

    const auth = getAuthImpl();
    try {
      let targetUid = null;
      let targetEmail = '';
      if (oobCode) {
        const confirmed = await confirmOobImpl(String(oobCode).trim(), newPassword);
        targetEmail = confirmed.email;
        const userRec = await auth.getUserByEmail(targetEmail);
        targetUid = userRec.uid;
      } else if (idToken) {
        const decoded = await auth.verifyIdToken(String(idToken).trim());
        targetUid = decoded.uid;
        targetEmail = String(decoded.email || '').trim().toLowerCase();
        await auth.updateUser(targetUid, { password: newPassword });
      } else {
        return res.status(400).json({
          success: false,
          error: 'Kode reset (oobCode) atau idToken wajib dikirim.',
        });
      }

      if (targetUid) {
        await auth.revokeRefreshTokens(targetUid);
      }
      await recordAudit(
        'PASSWORD_RESET_COMPLETED_SESSIONS_REVOKED',
        `Kata sandi diperbarui & seluruh sesi lama dicabut untuk ${targetEmail || targetUid}`,
        { email: targetEmail, uid: targetUid, ip: getClientIp(req) }
      );
      res.clearCookie('session', { path: '/' });
      return res.json({
        success: true,
        sessionsRevoked: true,
        message: 'Kata sandi berhasil diperbarui. Seluruh sesi perangkat lain telah dikeluarkan.',
      });
    } catch (err) {
      return res.status(err.status || 400).json({
        success: false,
        error: err.message || 'Gagal menyelesaikan pengaturan ulang kata sandi.',
      });
    }
  });

  /**
   * POST /api/auth/revoke-sessions
   * Mencabut seluruh refresh token aktif pengguna setelah ganti password
   */
  router.post('/revoke-sessions', verifyFirebaseAuth, async (req, res) => {
    const uid = req.user?.uid || req.user?.sub;
    if (!uid) {
      return res.status(400).json({ success: false, error: 'UID pengguna tidak ditemukan.' });
    }
    try {
      await getAuthImpl().revokeRefreshTokens(uid);
      await recordAudit(
        'SESSIONS_REVOKED',
        `Seluruh sesi perangkat lain dicabut untuk ${req.user?.email || uid}`,
        { email: req.user?.email || '', uid, ip: getClientIp(req) }
      );
      res.clearCookie('session', { path: '/' });
      return res.json({ success: true, sessionsRevoked: true, message: 'Semua sesi perangkat lain berhasil dicabut.' });
    } catch (err) {
      return res.status(500).json({ success: false, error: 'Gagal mencabut sesi: ' + err.message });
    }
  });

  /**
   * POST /api/auth/logout
   */
  router.post('/logout', async (req, res) => {
    const cookieHeader = req.headers.cookie || '';
    const match = cookieHeader.match(/(?:^|;\s*)session=([^;]*)/);
    const sessionCookie = match ? decodeURIComponent(match[1]) : null;

    if (sessionCookie) {
      try {
        const auth = getAuthImpl();
        const decoded = await auth.verifySessionCookie(sessionCookie, false);
        await auth.revokeRefreshTokens(decoded.sub);
      } catch {
        // Abaikan jika sudah expired
      }
    }

    res.clearCookie('session', { path: '/' });
    return res.json({ success: true, message: 'Berhasil keluar (logout).' });
  });

  /**
   * GET /api/auth/me
   */
  router.get('/me', verifyFirebaseAuth, (req, res) => {
    res.json({
      success: true,
      data: {
        uid: req.user?.uid || req.user?.sub,
        email: req.user?.email,
        role: req.userRole || 'operator',
      },
    });
  });

  return router;
}

export default createAuthRouter();
