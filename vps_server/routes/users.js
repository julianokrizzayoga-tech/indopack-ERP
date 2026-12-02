import express from 'express';
import path from 'path';
import { fileURLToPath } from 'url';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { readJSON, writeJSON, appendAuditLog } from '../utils/dataHelpers.js';
import { requireRole, normalizeRole } from '../middleware/security.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const usersPath = path.join(__dirname, '../data/users.json');

export const ANTI_DELETE_OWNER_MESSAGE =
  'Akun Owner tidak dapat dihapus atau dinonaktifkan melalui aplikasi; perubahan hanya dapat dilakukan langsung melalui Firebase Console';

const BASE_PROTECTED_OWNERS = [
  'andrisyah484@gmail.com',
  'julianokrizzayoga@gmail.com',
  'rafkazrul@gmail.com',
  'dinaardiva@gmail.com',
];

export function isStrongPassword(password) {
  const s = String(password || '');
  return s.length >= 10 && /[A-Z]/.test(s) && /[a-z]/.test(s) && /[0-9]/.test(s);
}

export function createUsersRouter(deps = {}) {
  const router = express.Router();
  const readUsersFn = deps.readUsers || (() => readJSON(usersPath));
  const writeUsersFn = deps.writeUsers || ((data) => writeJSON(usersPath, data));
  const addAuditLogFn =
    deps.appendAuditLog || ((action, details, user) => appendAuditLog(user || 'Owner', action, details));
  const getAuthImpl = deps.getAuth || (() => getAuth());
  const getFirestoreImpl = deps.getFirestore || (() => getFirestore());
  const ownerGuardMiddleware = deps.requireRoleOwner || requireRole('owner');
  const staffReadMiddleware = deps.requireRoleStaff || requireRole('owner', 'admin');

  const protectedOwners = new Set([
    ...BASE_PROTECTED_OWNERS,
    ...(process.env.OWNER_EMAILS || '')
      .split(',')
      .map((s) => s.trim().toLowerCase())
      .filter(Boolean),
    ...(deps.protectedOwners || []).map((s) => String(s).trim().toLowerCase()),
  ]);

  function isProtectedOwnerAccount(userObj) {
    if (!userObj) return false;
    const email = String(userObj.email || '').trim().toLowerCase();
    return normalizeRole(userObj.role) === 'owner' || protectedOwners.has(email);
  }

  // GET /api/users/me/profile — profil mandiri user yang sedang login (Owner/Admin/Operator)
  router.get('/me/profile', (req, res) => {
    const email = String(req.user?.email || '').trim().toLowerCase();
    const users = readUsersFn();
    const found = users.find((u) => String(u.email || '').trim().toLowerCase() === email);
    res.json({
      success: true,
      data: found || {
        id: req.user?.uid || `USR-${Date.now()}`,
        email,
        name: req.user?.name || (email ? email.split('@')[0] : 'Staf'),
        role: req.userRole || 'staff',
        phone: '',
        telegramId: '',
      },
    });
  });

  // PUT /api/users/me/profile — ubah nama tampilan / WA / Telegram ID sendiri (tanpa bisa ubah role)
  router.put('/me/profile', (req, res) => {
    const email = String(req.user?.email || '').trim().toLowerCase();
    if (!email) return res.status(401).json({ success: false, error: 'Sesi tidak valid.' });
    const { name, phone, telegramId } = req.body || {};
    const cleanName = String(name || '').trim();
    if (!cleanName || cleanName.length < 2) {
      return res.status(400).json({ success: false, error: 'Nama lengkap minimal 2 karakter.' });
    }
    const users = readUsersFn();
    const idx = users.findIndex((u) => String(u.email || '').trim().toLowerCase() === email);
    let updated;
    if (idx >= 0) {
      updated = {
        ...users[idx],
        name: cleanName,
        ...(phone !== undefined ? { phone: String(phone || '').trim() } : {}),
        ...(telegramId !== undefined ? { telegramId: String(telegramId || '').trim() } : {}),
        updatedAt: new Date().toISOString(),
      };
      users[idx] = updated;
    } else {
      updated = {
        id: req.user?.uid || `USR-${Date.now()}`,
        email,
        name: cleanName,
        role: req.userRole || 'admin',
        phone: String(phone || '').trim(),
        telegramId: String(telegramId || '').trim(),
        status: 'active',
        isActive: true,
        createdAt: new Date().toISOString(),
        updatedAt: new Date().toISOString(),
      };
      users.push(updated);
    }
    writeUsersFn(users);
    addAuditLogFn('UPDATE_SELF_PROFILE', `Update profil mandiri ${email} -> ${cleanName}`, email);
    res.json({ success: true, data: updated });
  });

  async function revokeUserSessionByEmail(email) {
    const cleanEmail = String(email || '').trim().toLowerCase();
    if (!cleanEmail) return;
    try {
      const auth = getAuthImpl();
      const fbUser = await auth.getUserByEmail(cleanEmail);
      if (fbUser?.uid) {
        await auth.revokeRefreshTokens(fbUser.uid);
      }
    } catch {
      // Abaikan jika Firebase Admin belum terinisialisasi atau akun belum terdaftar di Auth
    }
  }

  async function mirrorStaffWhitelistToFirestore(email, role, isActive) {
    const cleanEmail = String(email || '').trim().toLowerCase();
    if (!cleanEmail) return;
    const normRole = normalizeRole(role);
    const labelRole = normRole === 'owner' ? 'Owner' : normRole === 'admin' ? 'Admin' : 'Operator';
    try {
      await getFirestoreImpl()
        .collection('users')
        .doc(cleanEmail)
        .set(
          {
            email: cleanEmail,
            role: labelRole,
            isActive: Boolean(isActive),
            updatedAt: Date.now(),
          },
          { merge: true }
        );
    } catch {
      // Abaikan jika Firestore Admin tidak terkonfigurasi dalam unit test terisolasi
    }
  }

  // GET /api/users (Owner & Admin dapat melihat daftar, tetapi UI mutasi & endpoint tulis hanya Owner)
  router.get('/', staffReadMiddleware, (req, res) => {
    res.json({ success: true, data: readUsersFn() });
  });

  // POST /api/users (HANYA Owner; hanya bisa menambah Admin atau Operator)
  router.post('/', ownerGuardMiddleware, async (req, res) => {
    const email = String(req.body?.email || '').trim().toLowerCase();
    const name = String(req.body?.name || '').trim();
    const requestedRole = normalizeRole(req.body?.role || 'operator');

    if (!email || !name) {
      return res.status(400).json({
        success: false,
        error: 'Nama dan email staf wajib diisi.',
      });
    }
    if (requestedRole === 'owner' || protectedOwners.has(email)) {
      return res.status(403).json({
        success: false,
        error: 'Akun Owner baru tidak dapat dibuat melalui aplikasi; kelola hak Owner langsung melalui Firebase Console.',
      });
    }
    if (req.body?.password !== undefined && !isStrongPassword(req.body.password)) {
      return res.status(400).json({
        success: false,
        error: 'Kata sandi minimal 10 karakter dan wajib memuat huruf besar, huruf kecil, serta angka.',
      });
    }

    const users = readUsersFn();
    if (users.some((u) => String(u.email || '').trim().toLowerCase() === email)) {
      return res.status(409).json({
        success: false,
        error: `Email ${email} sudah terdaftar di manajemen staf.`,
      });
    }

    const newUser = {
      id: `USR-${Math.floor(100 + Math.random() * 900)}`,
      name,
      email,
      role: requestedRole,
      isActive: true,
      status: 'active',
      lastLogin: null,
      createdAt: new Date().toISOString(),
    };

    users.unshift(newUser);
    writeUsersFn(users);
    await mirrorStaffWhitelistToFirestore(newUser.email, newUser.role, true);

    addAuditLogFn(
      'CREATE_USER',
      `Menambahkan pengguna baru ${newUser.name} (${newUser.email}) sebagai ${newUser.role}`,
      req.user?.email
    );

    return res.status(201).json({ success: true, data: newUser });
  });

  // PATCH /api/users/:id/role (HANYA Owner; terlarang menyentuh sesama Owner)
  router.patch('/:id/role', ownerGuardMiddleware, async (req, res) => {
    const users = readUsersFn();
    const idx = users.findIndex(
      (u) => u.id === req.params.id || String(u.email || '').toLowerCase() === String(req.params.id || '').toLowerCase()
    );
    if (idx === -1) return res.status(404).json({ success: false, message: 'User tidak ditemukan' });

    const targetUser = users[idx];
    if (isProtectedOwnerAccount(targetUser)) {
      return res.status(403).json({
        success: false,
        error: ANTI_DELETE_OWNER_MESSAGE,
        message: ANTI_DELETE_OWNER_MESSAGE,
      });
    }

    const updates = [];
    if (req.body?.role !== undefined) {
      const nextRole = normalizeRole(req.body.role);
      if (nextRole === 'owner') {
        return res.status(403).json({
          success: false,
          error: 'Promosi ke role Owner tidak diizinkan lewat aplikasi; gunakan Firebase Console.',
        });
      }
      users[idx].role = nextRole;
      updates.push(`role=${nextRole}`);
    }
    if (req.body?.isActive !== undefined) {
      const active = Boolean(req.body.isActive);
      users[idx].isActive = active;
      users[idx].status = active ? 'active' : 'inactive';
      updates.push(`isActive=${active}`);
    }
    writeUsersFn(users);

    await mirrorStaffWhitelistToFirestore(
      users[idx].email,
      users[idx].role,
      users[idx].isActive !== false && users[idx].status !== 'inactive'
    );
    await revokeUserSessionByEmail(users[idx].email);
    addAuditLogFn(
      'UPDATE_USER_ROLE',
      `Mengubah akses ${users[idx].email} (${updates.join(', ') || 'role'}) & mencabut sesi aktif`,
      req.user?.email
    );
    return res.json({ success: true, data: users[idx] });
  });

  // DELETE /api/users/:id (HANYA Owner; terlarang menghapus sesama Owner)
  router.delete('/:id', ownerGuardMiddleware, async (req, res) => {
    const users = readUsersFn();
    const target = users.find(
      (u) => u.id === req.params.id || String(u.email || '').toLowerCase() === String(req.params.id || '').toLowerCase()
    );
    if (!target) {
      return res.status(404).json({ success: false, error: 'User tidak ditemukan' });
    }
    if (isProtectedOwnerAccount(target)) {
      return res.status(403).json({
        success: false,
        error: ANTI_DELETE_OWNER_MESSAGE,
        message: ANTI_DELETE_OWNER_MESSAGE,
      });
    }

    const remaining = users.filter((u) => u.id !== target.id);
    writeUsersFn(remaining);
    if (target.email) {
      await mirrorStaffWhitelistToFirestore(target.email, target.role, false);
      await revokeUserSessionByEmail(target.email);
      addAuditLogFn(
        'DELETE_USER',
        `Menghapus akun ${target.email} (${target.role}) dan mencabut token sesi aktif`,
        req.user?.email
      );
    }
    return res.json({ success: true, message: 'User deleted' });
  });

  return router;
}

export default createUsersRouter();
