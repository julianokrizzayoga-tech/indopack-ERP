import express from 'express';
import path from 'path';
import { fileURLToPath } from 'url';
import { readJSON } from '../utils/dataHelpers.js';

const router = express.Router();
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const logsPath = path.join(__dirname, '../data/logs.json');

const readLogs = () => readJSON(logsPath);

// GET /api/logs
router.get('/', (req, res) => {
  const { search } = req.query;
  let logs = readLogs();

  if (search) {
    const q = search.toLowerCase();
    logs = logs.filter(l => l.user.toLowerCase().includes(q) || l.action.toLowerCase().includes(q) || l.details.toLowerCase().includes(q));
  }

  res.json({ success: true, data: logs });
});

export default router;
