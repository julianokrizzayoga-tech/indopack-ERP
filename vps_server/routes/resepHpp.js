import express from 'express';
import { dbAll, dbUpsert, dbDelete } from '../db/sqlite.js';
import { appendAuditLog } from '../utils/dataHelpers.js';
import { requireRole } from '../middleware/security.js';

const router = express.Router();

// GET /api/resep-hpp
router.get('/', (req, res) => {
  res.json({ success: true, data: dbAll('resepHpp') });
});

// POST /api/resep-hpp (Create or update BoM / Resep HPP Sablon + full BOM components)
router.post('/', requireRole('owner', 'admin'), (req, res) => {
  const body = req.body || {};
  const { id, sku, namaProduk, hargaCupPolos = 0, hargaTutup = 0, biayaTinta = 0, jasaSablon = 35, overhead = 15, hargaJual = 0 } = body;
  const totalHpp = body.totalHpp !== undefined
    ? Number(body.totalHpp)
    : Number(hargaCupPolos) + Number(hargaTutup) + Number(biayaTinta) + Number(jasaSablon) + Number(overhead);
  const jual = Number(hargaJual || body.priceDefault || 0);
  const marginPct = jual > 0 ? Number((((jual - totalHpp) / jual) * 100).toFixed(2)) : 0;
  const item = {
    ...body,
    id: id || (sku ? `BOM-${sku}` : `BOM-${Date.now()}`),
    sku: sku || '',
    namaProduk: namaProduk || body.name || 'Produk Custom',
    hargaCupPolos: Number(hargaCupPolos),
    hargaTutup: Number(hargaTutup),
    biayaTinta: Number(biayaTinta),
    jasaSablon: Number(jasaSablon),
    overhead: Number(overhead),
    totalHpp,
    hargaJual: jual,
    marginPct,
    updatedAt: new Date().toISOString()
  };
  dbUpsert('resepHpp', item.id, item);
  appendAuditLog(req.user?.email, 'SAVE_RESEP_HPP', `Simpan resep HPP ${item.namaProduk} (HPP Rp ${totalHpp}, Margin ${marginPct}%)`);
  res.status(201).json({ success: true, data: item });
});

// DELETE /api/resep-hpp/:id
router.delete('/:id', requireRole('owner', 'admin'), (req, res) => {
  dbDelete('resepHpp', req.params.id);
  appendAuditLog(req.user?.email, 'DELETE_RESEP_HPP', `Hapus resep HPP #${req.params.id}`);
  res.json({ success: true, message: 'Resep HPP dihapus' });
});

export default router;
