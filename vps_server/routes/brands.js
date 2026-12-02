import express from 'express';
import { readJSON, writeJSON, DATA_PATHS, addNotification, addAuditLog } from '../utils/dataHelpers.js';

const router = express.Router();

// GET /api/brands
router.get('/', (req, res) => {
  const brands = readJSON(DATA_PATHS.brands);
  res.json({ success: true, data: brands });
});

// POST /api/brands
router.post('/', (req, res) => {
  const brands = readJSON(DATA_PATHS.brands);
  const newBrand = {
    id: `BRAND-${Date.now()}`,
    name: req.body.name || 'Brand Mitra',
    logo: req.body.logo || '', // Base64 data URL or external URL
    website: req.body.website || '',
    createdAt: new Date().toISOString()
  };

  brands.unshift(newBrand);
  writeJSON(DATA_PATHS.brands, brands);

  addAuditLog('Tambah Brand Mitra', `Menambahkan logo mitra "${newBrand.name}"`);
  res.status(201).json({ success: true, data: newBrand });
});

// PUT /api/brands/:id
router.put('/:id', (req, res) => {
  const brands = readJSON(DATA_PATHS.brands);
  const index = brands.findIndex(b => b.id === req.params.id);
  if (index === -1) return res.status(404).json({ success: false, message: 'Brand tidak ditemukan' });

  brands[index] = {
    ...brands[index],
    name: req.body.name !== undefined ? req.body.name : brands[index].name,
    logo: req.body.logo !== undefined ? req.body.logo : brands[index].logo,
    website: req.body.website !== undefined ? req.body.website : brands[index].website,
    updatedAt: new Date().toISOString()
  };

  writeJSON(DATA_PATHS.brands, brands);
  res.json({ success: true, data: brands[index] });
});

// DELETE /api/brands/:id
router.delete('/:id', (req, res) => {
  let brands = readJSON(DATA_PATHS.brands);
  const brand = brands.find(b => b.id === req.params.id);
  if (!brand) return res.status(404).json({ success: false, message: 'Brand tidak ditemukan' });

  brands = brands.filter(b => b.id !== req.params.id);
  writeJSON(DATA_PATHS.brands, brands);

  addAuditLog('Hapus Brand Mitra', `Menghapus mitra "${brand.name}"`);
  res.json({ success: true, message: 'Brand berhasil dihapus' });
});

export default router;
