import express from 'express';
import { requireRole } from '../middleware/security.js';
import { layaniOngkir } from '../utils/ongkirBiteship.js';

const router = express.Router();
const onlyOwnerAdmin = requireRole('owner', 'admin');

router.post('/', (req, res, next) => {
  if (req.body?.pesan === true || req.body?.batal === true) {
    return onlyOwnerAdmin(req, res, next);
  }
  next();
}, async (req, res) => {
  try {
    res.json(await layaniOngkir(req.body));
  } catch (error) {
    const status = error.status ?? 502;
    res.status(status).json({
      error: error.status ? error.message : 'BiteShip tidak merespons. Periksa status pesanan sebelum mencoba lagi.',
    });
  }
});

export default router;
