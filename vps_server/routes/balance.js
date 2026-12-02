import express from 'express';
import path from 'path';
import { fileURLToPath } from 'url';
import { readJSON, writeJSON, appendAuditLog } from '../utils/dataHelpers.js';
import { requireRole } from '../middleware/security.js';

const router = express.Router();
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const balancePath = path.join(__dirname, '../data/balance.json');

const readBalance = () => readJSON(balancePath);
const writeBalance = (data) => writeJSON(balancePath, data);
const addAuditLog = (action, details, user) => appendAuditLog(user || 'Owner/Admin', action, details);

// GET /api/balance
router.get('/', (req, res) => {
  res.json({ success: true, data: readBalance() });
});

// POST /api/balance/payout (Request withdrawal - Owner only)
router.post('/payout', requireRole('owner'), (req, res) => {
  const amount = parseInt(req.body.amount);
  const data = readBalance();

  if (amount > data.availableBalance) {
    return res.status(400).json({ success: false, message: 'Saldo tersedia tidak mencukupi' });
  }

  data.availableBalance -= amount;
  const newPayout = {
    id: `PAYOUT-${Math.floor(10000 + Math.random() * 90000)}`,
    amount,
    bankName: data.bankAccount.bankName,
    accountNumber: data.bankAccount.accountNumber,
    status: 'completed',
    requestedAt: new Date().toISOString(),
    completedAt: new Date().toISOString()
  };

  data.payoutHistory.unshift(newPayout);
  writeBalance(data);

  addAuditLog('REQUEST_PAYOUT', `Pencairan dana saldo Midtrans sebesar Rp ${amount.toLocaleString('id-ID')} ke rekening ${data.bankAccount.bankName} ${data.bankAccount.accountNumber}`);

  res.json({ success: true, data: newPayout });
});

// DELETE /api/balance/payout/:id (Delete Payout history entry - Owner only)
router.delete('/payout/:id', requireRole('owner'), (req, res) => {
  const data = readBalance();
  const target = data.payoutHistory.find(p => p.id === req.params.id);
  if (!target) return res.status(404).json({ success: false, message: 'Riwayat pencairan tidak ditemukan' });

  data.payoutHistory = data.payoutHistory.filter(p => p.id !== req.params.id);
  writeBalance(data);

  addAuditLog('DELETE_PAYOUT_LOG', `Menghapus riwayat pencairan saldo #${target.id} senilai Rp ${target.amount.toLocaleString('id-ID')}`);
  res.json({ success: true, message: `Riwayat pencairan #${target.id} berhasil dihapus` });
});

export default router;
