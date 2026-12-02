import express from 'express';

/**
 * Router Preventive Maintenance, Log Downtime & Kalkulasi OEE Mesin Rotary Sablon
 * Setara modul Odoo Maintenance / SAP PM untuk Mesin Rotary #1 & Rotary #2.
 */
export function buatRouterMaintenance({
  dbAllFn = null,
  dbUpsertFn = null,
  appendAuditLogFn = null,
  requireRoleFn = null,
} = {}) {
  const router = express.Router();
  let _dbAll = dbAllFn;
  let _dbUpsert = dbUpsertFn;
  let _audit = appendAuditLogFn;

  async function pastikanDeps() {
    if (_dbAll && _dbUpsert && _audit) return;
    try {
      const [sq, dh] = await Promise.all([
        import('../db/sqlite.js'),
        import('../utils/dataHelpers.js'),
      ]);
      if (!_dbAll) _dbAll = sq.dbAll;
      if (!_dbUpsert) _dbUpsert = sq.dbUpsert;
      if (!_audit) _audit = dh.appendAuditLog;
    } catch {}
  }

  const roleGuard = (...roles) => {
    if (requireRoleFn) return requireRoleFn(...roles);
    return async (req, res, next) => {
      try {
        const sec = await import('../middleware/security.js');
        return sec.requireRole(...roles)(req, res, next);
      } catch (e) {
        return next(e);
      }
    };
  };

  if (!dbAllFn || !dbUpsertFn) {
    pastikanDeps();
  }

  // GET /api/maintenance
  router.get('/', async (_req, res) => {
    await pastikanDeps();
    const logs = _dbAll('maintenance');
    const today = new Date().toISOString().slice(0, 10);
    const machines = (_dbAll('productionMachines') || []).filter(
      (m) => !m.archived && String(m.status || 'Aktif').trim().toLowerCase() === 'aktif'
    );
    const mesinDefault = machines.length > 0 ? machines.map((m) => m.nama).filter(Boolean) : ['Rotary #1'];
    const mesinSet = new Set([...mesinDefault, ...logs.map((l) => l.mesin).filter(Boolean)]);

    const oeeByMesin = [];
    for (const m of mesinSet) {
      const entries = logs.filter((l) => l.mesin === m);
      const downtimes = entries.filter((e) => e.jenis === 'DOWNTIME');
      const services = entries.filter((e) => e.jenis === 'SERVIS');
      const totalDowntimeMenit = downtimes.reduce((s, d) => s + Math.max(0, Number(d.durasiMenit || 0)), 0);
      const plannedMenit = 8 * 60 * 26; // 1 shift standar 26 hari kerja/bulan = 12.480 menit
      const availabilityPct = Number((Math.max(0, (plannedMenit - totalDowntimeMenit) / plannedMenit) * 100).toFixed(2));
      const latestService = services.sort((a, b) => String(b.tanggal || '').localeCompare(String(a.tanggal || '')))[0];
      const nextDue = latestService?.jadwalBerikutnya || '';
      const overdueService = Boolean(nextDue && nextDue < today);
      oeeByMesin.push({
        mesin: m,
        plannedMenit,
        totalDowntimeMenit,
        availabilityPct,
        jumlahDowntime: downtimes.length,
        jumlahServis: services.length,
        jadwalServisBerikutnya: nextDue || '-',
        overdueService,
      });
    }

    res.json({
      success: true,
      data: {
        logs: logs.sort((a, b) => String(b.tanggal || b.createdAt || '').localeCompare(String(a.tanggal || a.createdAt || ''))),
        oeeByMesin,
        overdueCount: oeeByMesin.filter((x) => x.overdueService).length,
      },
    });
  });

  // POST /api/maintenance/downtime
  router.post('/downtime', roleGuard('owner', 'admin', 'operator'), async (req, res) => {
    await pastikanDeps();
    const {
      mesin = 'Rotary #1',
      durasiMenit = 0,
      alasan = 'Setting screen / pembersihan rakel',
      operator = '',
      tanggal,
    } = req.body || {};
    const dur = Math.max(1, Number(durasiMenit || 0));
    const now = new Date().toISOString();
    const item = {
      id: `MNT-DT-${Date.now()}`,
      jenis: 'DOWNTIME',
      mesin: String(mesin || 'Rotary #1').trim(),
      durasiMenit: dur,
      alasan: String(alasan || 'Downtime mesin').trim(),
      operator: String(operator || req.user?.email || 'operator').trim(),
      tanggal: tanggal || now.slice(0, 10),
      createdAt: now,
    };
    _dbUpsert('maintenance', item.id, item);
    _audit(req.user?.email, 'LOG_DOWNTIME', `${item.mesin} downtime ${item.durasiMenit} mnt: ${item.alasan}`);
    res.status(201).json({ success: true, data: item });
  });

  // POST /api/maintenance/servis
  router.post('/servis', roleGuard('owner', 'admin', 'operator'), async (req, res) => {
    await pastikanDeps();
    const {
      mesin = 'Rotary #1',
      jenisServis = 'Servis Berkala & Kalibrasi Rakel',
      biaya = 0,
      jadwalBerikutnya = '',
      catatan = '',
      tanggal,
    } = req.body || {};
    const now = new Date().toISOString();
    const tgl = tanggal || now.slice(0, 10);
    const defaultNext = new Date(Date.now() + 30 * 86400000).toISOString().slice(0, 10);
    const item = {
      id: `MNT-SV-${Date.now()}`,
      jenis: 'SERVIS',
      mesin: String(mesin || 'Rotary #1').trim(),
      jenisServis: String(jenisServis).trim(),
      biaya: Math.max(0, Number(biaya || 0)),
      jadwalBerikutnya: jadwalBerikutnya || defaultNext,
      catatan: String(catatan || '').trim(),
      teknisi: req.user?.email || 'operator',
      tanggal: tgl,
      createdAt: now,
    };
    _dbUpsert('maintenance', item.id, item);
    _audit(req.user?.email, 'LOG_SERVIS_MESIN', `${item.mesin}: ${item.jenisServis} (berikutnya ${item.jadwalBerikutnya})`);
    res.status(201).json({ success: true, data: item });
  });

  return router;
}

export default buatRouterMaintenance();
