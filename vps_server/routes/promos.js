import express from 'express';
import path from 'path';
import { fileURLToPath } from 'url';
import { readJSON, writeJSON, appendAuditLog } from '../utils/dataHelpers.js';
import { requireRole } from '../middleware/security.js';

const router = express.Router();
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const promosPath = path.join(__dirname, '../data/promos.json');

const readPromos = () => readJSON(promosPath);
const writePromos = (data) => writeJSON(promosPath, data);
const addAuditLog = (action, details, user) => appendAuditLog(user || 'Admin Gudang', action, details);

// GET /api/promos
router.get('/', (req, res) => {
  res.json({ success: true, data: readPromos() });
});

// POST /api/promos
router.post('/', requireRole('owner', 'admin'), (req, res) => {
  const promos = readPromos();
  const newPromo = {
    id: `PRM-${Math.floor(100 + Math.random() * 900)}`,
    code: req.body.code.toUpperCase(),
    discountType: req.body.discountType || 'fixed',
    discountValue: parseInt(req.body.discountValue),
    minPurchase: parseInt(req.body.minPurchase || 0),
    usageLimit: parseInt(req.body.usageLimit || 100),
    usedCount: 0,
    status: 'active',
    expiryDate: req.body.expiryDate || new Date(Date.now() + 86400000 * 30).toISOString()
  };

  promos.unshift(newPromo);
  writePromos(promos);

  addAuditLog('CREATE_PROMO', `Menambahkan kode kupon promo baru: ${newPromo.code}`);

  res.status(201).json({ success: true, data: newPromo });
});

// DELETE /api/promos/:id
router.delete('/:id', requireRole('owner', 'admin'), (req, res) => {
  let promos = readPromos();
  promos = promos.filter(p => p.id !== req.params.id);
  writePromos(promos);
  res.json({ success: true, message: 'Promo deleted' });
});

export default router;
