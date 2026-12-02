import express from 'express';

export function buatRouterWorkOrders({
  dbAllFn = null,
  dbGetFn = null,
  dbUpsertFn = null,
  dbDeleteFn = null,
  appendAuditLogFn = null,
  appendJournalFn = null,
  isDateInLockedPeriodFn = null,
  requireRoleFn = null,
  withLockFn = null,
} = {}) {
  const router = express.Router();
  let _dbAll = dbAllFn;
  let _dbGet = dbGetFn;
  let _dbUpsert = dbUpsertFn;
  let _dbDelete = dbDeleteFn;
  let _audit = appendAuditLogFn;
  let _journal = appendJournalFn;
  let _isLocked = isDateInLockedPeriodFn;
  let _withLock = withLockFn || (async (_key, fn) => fn());

  async function pastikanDeps() {
    if (_dbAll && _dbGet && _dbUpsert && _dbDelete && _audit && _journal && _isLocked && _withLock) return;
    try {
      const [sq, pg, dh, sec] = await Promise.all([
        import('../db/sqlite.js'),
        import('../db/postgres.js'),
        import('../utils/dataHelpers.js'),
        import('../middleware/security.js'),
      ]);
      if (!_dbAll) _dbAll = sq.dbAll;
      if (!_dbGet) _dbGet = sq.dbGet;
      if (!_dbUpsert) _dbUpsert = sq.dbUpsert;
      if (!_dbDelete) _dbDelete = sq.dbDelete;
      if (!_audit) _audit = dh.appendAuditLog;
      if (!_journal) _journal = dh.appendJournal;
      if (!_isLocked) _isLocked = sec.isDateInLockedPeriod;
      if (!withLockFn) _withLock = pg.pgWithAdvisoryLock;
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

  if (!dbAllFn || !dbGetFn || !dbUpsertFn) {
    pastikanDeps();
  }

  function isMachineActive(m) {
    return !m?.archived && String(m?.status || 'Aktif').trim().toLowerCase() === 'aktif';
  }

  function ensureDefaultMachines() {
    const existing = (_dbAll('productionMachines') || []).slice();
    if (existing.length === 0) {
      const now = new Date().toISOString();
      const seed = {
        id: 'MESIN-ROTARY-1',
        nama: 'Rotary #1',
        kode: 'ROT-01',
        kapasitasJamPerHari: 10,
        kapasitasPcsPerHari: 6000,
        status: 'Aktif',
        archived: false,
        isDefault: true,
        createdAt: now,
        updatedAt: now,
      };
      _dbUpsert('productionMachines', seed.id, seed);
      return [seed];
    }
    return existing.sort((a, b) => {
      if (a.isDefault && !b.isDefault) return -1;
      if (!a.isDefault && b.isDefault) return 1;
      return String(a.createdAt || '').localeCompare(String(b.createdAt || ''));
    });
  }

  function countMachineUsage(machineName) {
    const target = normVal(machineName);
    if (!target) return { workOrderCount: 0, scheduleCount: 0, maintenanceCount: 0, totalUsage: 0 };
    const workOrderCount = (_dbAll('workOrders') || []).filter((w) => normVal(w.mesin) === target).length;
    const scheduleCount = (_dbAll('productionSchedules') || []).filter((s) => normVal(s.mesin) === target).length;
    const maintenanceCount = (_dbAll('maintenance') || []).filter((m) => normVal(m.mesin) === target).length;
    return {
      workOrderCount,
      scheduleCount,
      maintenanceCount,
      totalUsage: workOrderCount + scheduleCount + maintenanceCount,
    };
  }

  function buildMachinesSummary(list) {
    const active = list.filter(isMachineActive);
    return {
      totalAktif: active.length,
      totalJamHarian: active.reduce((s, m) => s + Math.max(0, Number(m.kapasitasJamPerHari || 0)), 0),
      totalPcsHarian: active.reduce((s, m) => s + Math.max(0, Number(m.kapasitasPcsPerHari || 0)), 0),
      activeNames: active.map((m) => m.nama).filter(Boolean),
    };
  }

  // GET /api/work-orders/machines
  router.get('/machines', async (_req, res) => {
    await pastikanDeps();
    const list = ensureDefaultMachines();
    const listWithUsage = list.map((m) => ({
      ...m,
      isActive: isMachineActive(m),
      usage: countMachineUsage(m.nama),
    }));
    res.json({
      success: true,
      data: listWithUsage,
      summary: buildMachinesSummary(listWithUsage),
    });
  });

  // POST /api/work-orders/machines
  router.post('/machines', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const existing = ensureDefaultMachines();
    const nama = String(req.body?.nama || '').trim();
    if (!nama) {
      return res.status(400).json({ success: false, error: 'Nama mesin wajib diisi.' });
    }
    const dup = existing.find((m) => !m.archived && normVal(m.nama) === normVal(nama));
    if (dup) {
      return res.status(409).json({ success: false, error: `Mesin "${dup.nama}" sudah terdaftar.` });
    }
    const rawJam = Number(req.body?.kapasitasJamPerHari ?? 10);
    const kapasitasJamPerHari = Math.min(24, Math.max(1, Number.isFinite(rawJam) && rawJam > 0 ? rawJam : 10));
    const rawPcs = Number(req.body?.kapasitasPcsPerHari);
    const kapasitasPcsPerHari =
      Number.isFinite(rawPcs) && rawPcs > 0 ? Math.round(rawPcs) : Math.round(kapasitasJamPerHari * 600);
    const status = String(req.body?.status || 'Aktif').trim().toLowerCase() === 'nonaktif' ? 'Nonaktif' : 'Aktif';
    const kode =
      String(req.body?.kode || '').trim() ||
      nama
        .toUpperCase()
        .replace(/[^A-Z0-9]+/g, '-')
        .replace(/^-|-$/g, '')
        .slice(0, 16) ||
      `MESIN-${existing.length + 1}`;
    const now = new Date().toISOString();
    const rec = {
      id: `MESIN-${Date.now()}-${Math.floor(Math.random() * 1000)}`,
      nama,
      kode,
      kapasitasJamPerHari,
      kapasitasPcsPerHari,
      status,
      archived: false,
      isDefault: false,
      createdBy: req.user?.email || 'admin',
      createdAt: now,
      updatedAt: now,
    };
    _dbUpsert('productionMachines', rec.id, rec);
    _audit(req.user?.email, 'CREATE_PRODUCTION_MACHINE', `Tambah mesin ${rec.nama} (${rec.kapasitasJamPerHari} jam/hari, ${rec.status})`);
    const updated = ensureDefaultMachines().map((m) => ({
      ...m,
      isActive: isMachineActive(m),
      usage: countMachineUsage(m.nama),
    }));
    res.status(201).json({
      success: true,
      data: { ...rec, isActive: isMachineActive(rec), usage: countMachineUsage(rec.nama) },
      machines: updated,
      summary: buildMachinesSummary(updated),
    });
  });

  // PUT /api/work-orders/machines/:id
  router.put('/machines/:id', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const list = ensureDefaultMachines();
    const existing = list.find((m) => m.id === req.params.id);
    if (!existing) {
      return res.status(404).json({ success: false, error: 'Mesin produksi tidak ditemukan.' });
    }
    const nextNama = req.body?.nama !== undefined ? String(req.body.nama).trim() : existing.nama;
    if (!nextNama) {
      return res.status(400).json({ success: false, error: 'Nama mesin tidak boleh kosong.' });
    }
    const dup = list.find((m) => m.id !== existing.id && !m.archived && normVal(m.nama) === normVal(nextNama));
    if (dup) {
      return res.status(409).json({ success: false, error: `Mesin "${dup.nama}" sudah terdaftar.` });
    }
    const nextStatus =
      req.body?.status !== undefined
        ? String(req.body.status).trim().toLowerCase() === 'aktif'
          ? 'Aktif'
          : String(req.body.status).trim().toLowerCase() === 'arsip'
          ? 'Arsip'
          : 'Nonaktif'
        : existing.status;
    const nextArchived = req.body?.archived !== undefined ? Boolean(req.body.archived) : nextStatus === 'Arsip';
    const nextActive = !nextArchived && nextStatus === 'Aktif';
    const otherActiveCount = list.filter((m) => m.id !== existing.id && isMachineActive(m)).length;
    if (!nextActive && otherActiveCount === 0) {
      return res.status(409).json({
        success: false,
        error: 'Minimal harus ada 1 mesin produksi aktif. Tambahkan mesin aktif lain terlebih dahulu.',
      });
    }
    const rawJam =
      req.body?.kapasitasJamPerHari !== undefined ? Number(req.body.kapasitasJamPerHari) : Number(existing.kapasitasJamPerHari || 10);
    const kapasitasJamPerHari = Math.min(24, Math.max(1, Number.isFinite(rawJam) && rawJam > 0 ? rawJam : 10));
    const rawPcs = req.body?.kapasitasPcsPerHari;
    const kapasitasPcsPerHari =
      rawPcs !== undefined && Number(rawPcs) > 0
        ? Math.round(Number(rawPcs))
        : req.body?.kapasitasJamPerHari !== undefined
        ? Math.round(kapasitasJamPerHari * 600)
        : Number(existing.kapasitasPcsPerHari || Math.round(kapasitasJamPerHari * 600));

    const updatedRecord = {
      ...existing,
      nama: nextNama,
      kapasitasJamPerHari,
      kapasitasPcsPerHari,
      status: nextStatus,
      archived: nextArchived,
      updatedBy: req.user?.email || 'admin',
      updatedAt: new Date().toISOString(),
    };
    _dbUpsert('productionMachines', existing.id, updatedRecord);
    _audit(req.user?.email, 'UPDATE_PRODUCTION_MACHINE', `Perbarui mesin ${updatedRecord.nama} (${updatedRecord.status}, ${updatedRecord.kapasitasJamPerHari} jam/hari)`);
    const updated = ensureDefaultMachines().map((m) => ({
      ...m,
      isActive: isMachineActive(m),
      usage: countMachineUsage(m.nama),
    }));
    res.json({
      success: true,
      data: { ...updatedRecord, isActive: isMachineActive(updatedRecord), usage: countMachineUsage(updatedRecord.nama) },
      machines: updated,
      summary: buildMachinesSummary(updated),
    });
  });

  // DELETE /api/work-orders/machines/:id
  router.delete('/machines/:id', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const list = ensureDefaultMachines();
    const target = list.find((m) => m.id === req.params.id);
    if (!target) {
      return res.status(404).json({ success: false, error: 'Mesin produksi tidak ditemukan.' });
    }
    const activeCount = list.filter(isMachineActive).length;
    if (isMachineActive(target) && activeCount <= 1) {
      return res.status(409).json({
        success: false,
        error: 'Tidak dapat menghapus atau mengarsipkan satu-satunya mesin produksi aktif.',
      });
    }
    const usage = countMachineUsage(target.nama);
    if (usage.totalUsage > 0) {
      const archivedRecord = {
        ...target,
        status: 'Arsip',
        archived: true,
        archivedAt: new Date().toISOString(),
        archivedBy: req.user?.email || 'admin',
        updatedAt: new Date().toISOString(),
      };
      _dbUpsert('productionMachines', target.id, archivedRecord);
      _audit(req.user?.email, 'ARCHIVE_PRODUCTION_MACHINE', `Arsipkan aman mesin ${target.nama} (punya ${usage.totalUsage} histori)`);
      return res.json({
        success: true,
        mode: 'archived',
        usage,
        data: archivedRecord,
        message: `Mesin "${target.nama}" memiliki ${usage.totalUsage} catatan histori dan diarsipkan aman agar laporan historis tetap utuh.`,
      });
    }
    if (_dbDelete) {
      await _dbDelete('productionMachines', target.id);
    } else {
      _dbUpsert('productionMachines', target.id, { ...target, status: 'Arsip', archived: true });
    }
    _audit(req.user?.email, 'DELETE_PRODUCTION_MACHINE', `Hapus permanen mesin ${target.nama} (0 histori)`);
    return res.json({
      success: true,
      mode: 'deleted',
      usage,
      message: `Mesin "${target.nama}" berhasil dihapus.`,
    });
  });

  // GET /api/work-orders
  router.get('/', async (req, res) => {
    await pastikanDeps();
    const rawList = _dbAll('workOrders');
    const SCREEN_MAX_PCS = 45000;
    const usageByDesign = new Map();
    for (const w of rawList) {
      const key = String(w.customer || w.namaHasil || w.skuHasil || w.id || '').trim().toLowerCase();
      const pcs = Math.max(Number(w.qtyJadi || 0), Number(w.qtyRencana || 0));
      usageByDesign.set(key, (usageByDesign.get(key) || 0) + pcs);
    }
    const list = rawList.map((w) => {
      const key = String(w.customer || w.namaHasil || w.skuHasil || w.id || '').trim().toLowerCase();
      const screenUsagePcs = usageByDesign.get(key) || Math.max(Number(w.qtyJadi || 0), Number(w.qtyRencana || 0));
      const screenUsagePct = Number(((screenUsagePcs / SCREEN_MAX_PCS) * 100).toFixed(1));
      const screenStatus = screenUsagePct >= 100 ? 'PERLU_AFDRUK_ULANG' : screenUsagePct >= 85 ? 'WARNING_85' : 'AMAN';
      return {
        ...w,
        screenMaxPcs: SCREEN_MAX_PCS,
        screenUsagePcs,
        screenUsagePct,
        screenStatus,
      };
    });
    const totalRencana = list.reduce((s, w) => s + Number(w.qtyRencana || 0), 0);
    const totalScrap = list.reduce((s, w) => s + Number(w.qtyScrap || 0), 0);
    const scrapRatePct = totalRencana > 0 ? Number(((totalScrap / totalRencana) * 100).toFixed(2)) : 0;
    res.json({ success: true, data: list, summary: { totalWorkOrders: list.length, totalRencana, totalScrap, scrapRatePct } });
  });

  // GET /api/work-orders/lokasi-stok (SAP MM Multi-Location: Gudang Polos vs WIP Sablon vs Barang Jadi)
  router.get('/lokasi-stok', async (req, res) => {
    await pastikanDeps();
    const products = _dbAll('products');
    const wos = _dbAll('workOrders');

    const gudangPolos = [];
    const barangJadi = [];
    for (const p of products) {
      const stk = Math.max(0, Number(p.stock || 0));
      const resv = Math.max(0, Number(p.stokReservasi || 0));
      const entry = {
        sku: p.sku || p.kodeBarang || p.id,
        nama: p.name || p.nama || '-',
        qtyFisik: stk,
        qtyReservasi: resv,
        qtyTersedia: Math.max(0, stk - resv),
      };
      const cat = String(p.category || p.nama || p.name || '').toLowerCase();
      if (cat.includes('sablon') || cat.includes('jadi') || cat.includes('custom')) {
        barangJadi.push(entry);
      } else {
        gudangPolos.push(entry);
      }
    }

    const activeWos = wos.filter((w) => String(w.status || '').toUpperCase() === 'PROSES');
    const wipSablon = activeWos.map((w) => ({
      woId: w.id,
      lotBahan: w.lotBahan || '-',
      namaHasil: w.namaHasil || '-',
      qtyRencana: Number(w.qtyRencana || 0),
      lokasiStok: w.lokasiStok || 'WIP_SABLON',
      estimasiTintaGram: Number(w.estimasiTintaGram || 0),
    }));

    const summary = {
      totalGudangPolosPcs: gudangPolos.reduce((s, x) => s + x.qtyFisik, 0),
      totalWipSablonPcs: wipSablon.reduce((s, x) => s + x.qtyRencana, 0),
      totalBarangJadiPcs: barangJadi.reduce((s, x) => s + x.qtyFisik, 0),
      activeWoCount: activeWos.length,
    };

    res.json({ success: true, data: { gudangPolos, wipSablon, barangJadi, summary } });
  });

  // GET /api/work-orders/qc-analytics (SAP QM / Odoo Batch Lot Traceability & Root-Cause Reject)
  router.get('/qc-analytics', async (req, res) => {
    await pastikanDeps();
    const wos = _dbAll('workOrders');
    let totalJadi = 0;
    let totalScrap = 0;
    const byReasonMap = new Map();
    const byLotMap = new Map();

    for (const w of wos) {
      const jadi = Number(w.qtyJadi || 0);
      const scrap = Number(w.qtyScrap || 0);
      totalJadi += jadi;
      totalScrap += scrap;
      const lotKey = w.lotBahan || 'LOT-TANPA-KODE';
      if (scrap > 0 || jadi > 0) {
        const curLot = byLotMap.get(lotKey) || { lotBahan: lotKey, totalJadi: 0, totalScrap: 0, woCount: 0 };
        curLot.totalJadi += jadi;
        curLot.totalScrap += scrap;
        curLot.woCount += 1;
        byLotMap.set(lotKey, curLot);
      }
      const reasons = Array.isArray(w.qcRejectReasons) ? w.qcRejectReasons : [];
      if (reasons.length > 0) {
        for (const r of reasons) {
          const al = String(r?.alasan || 'Lainnya').trim() || 'Lainnya';
          const qtyR = Math.max(0, Number(r?.qty || 0));
          byReasonMap.set(al, (byReasonMap.get(al) || 0) + qtyR);
        }
      } else if (scrap > 0) {
        const al = String(w.catatanScrap || 'Reject Produksi Umum').trim() || 'Reject Produksi Umum';
        byReasonMap.set(al, (byReasonMap.get(al) || 0) + scrap);
      }
    }

    const totalOutput = totalJadi + totalScrap;
    const scrapRatePct = totalOutput > 0 ? Number(((totalScrap / totalOutput) * 100).toFixed(2)) : 0;
    const byReason = Array.from(byReasonMap.entries())
      .map(([alasan, qty]) => ({ alasan, qty }))
      .sort((a, b) => b.qty - a.qty);
    const byLot = Array.from(byLotMap.values()).map((l) => ({
      ...l,
      scrapRatePct: (l.totalJadi + l.totalScrap) > 0 ? Number(((l.totalScrap / (l.totalJadi + l.totalScrap)) * 100).toFixed(2)) : 0,
    }));

    res.json({ success: true, data: { totalJadi, totalScrap, scrapRatePct, byReason, byLot } });
  });

  function parseTimeToMin(hhmm) {
    const m = /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(String(hhmm || '').trim());
    if (!m) return null;
    return Number(m[1]) * 60 + Number(m[2]);
  }

  function formatHhMmWib() {
    const parts = new Date(Date.now() + 7 * 3600 * 1000).toISOString().slice(11, 16);
    return parts;
  }

  function normVal(v) {
    return String(v || '').trim().toLowerCase().replace(/\s+/g, ' ');
  }

  function findScheduleConflicts(allSchedules, candidate, excludeId = '') {
    const cStart = parseTimeToMin(candidate.jamMulai);
    const cEnd = parseTimeToMin(candidate.jamSelesai);
    if (cStart === null || cEnd === null || cEnd <= cStart) return [];
    const candTgl = String(candidate.tanggal || '').slice(0, 10);
    const candMesin = normVal(candidate.mesin);
    const candOp = normVal(candidate.operatorName);

    const conflicts = [];
    for (const s of allSchedules) {
      if (s.id === excludeId) continue;
      if (String(s.status || '').toUpperCase() === 'BATAL') continue;
      if (String(s.tanggal || '').slice(0, 10) !== candTgl) continue;
      const sStart = parseTimeToMin(s.jamMulai);
      const sEnd = parseTimeToMin(s.jamSelesai);
      if (sStart === null || sEnd === null) continue;
      if (!(sStart < cEnd && cStart < sEnd)) continue;

      const sameMesin = candMesin && normVal(s.mesin) === candMesin;
      const sameOp = candOp && normVal(s.operatorName) === candOp;
      if (sameMesin || sameOp) {
        conflicts.push({
          id: s.id,
          judul: s.judul,
          mesin: s.mesin,
          operatorName: s.operatorName,
          jamMulai: s.jamMulai,
          jamSelesai: s.jamSelesai,
          reasons: [
            ...(sameMesin ? [`Mesin ${s.mesin} terpakai`] : []),
            ...(sameOp ? [`Operator ${s.operatorName} sudah terjadwal`] : [])
          ]
        });
      }
    }
    return conflicts;
  }

  function buildStaffOptions() {
    const users = _dbAll('users') || [];
    const gaji = _dbAll('gaji') || [];
    const map = new Map();
    for (const u of users) {
      const name = String(u.name || '').trim();
      if (!name || String(u.status || '').toLowerCase() === 'inactive') continue;
      const k = normVal(name);
      if (!map.has(k)) {
        const role = String(u.role || 'operator').toLowerCase();
        map.set(k, {
          name,
          role,
          jabatan: role === 'operator' ? 'Operator Produksi' : role === 'admin' ? 'Admin Pabrik' : 'Owner'
        });
      }
    }
    for (const g of gaji) {
      const name = String(g.nama || '').trim();
      if (!name) continue;
      const k = normVal(name);
      if (!map.has(k)) {
        map.set(k, {
          name,
          role: 'operator',
          jabatan: String(g.jabatan || 'Operator Sablon').trim()
        });
      }
    }
    return Array.from(map.values()).sort((a, b) => a.name.localeCompare(b.name, 'id-ID'));
  }

  // GET /api/work-orders/schedules
  router.get('/schedules', async (req, res) => {
    await pastikanDeps();
    let list = _dbAll('productionSchedules') || [];
    const { month, tanggal, mesin, operator } = req.query || {};
    if (month) list = list.filter((s) => String(s.tanggal || '').startsWith(String(month)));
    if (tanggal) list = list.filter((s) => String(s.tanggal || '').slice(0, 10) === String(tanggal).slice(0, 10));
    if (mesin && mesin !== 'ALL') list = list.filter((s) => normVal(s.mesin) === normVal(mesin));
    if (operator && operator !== 'ALL') list = list.filter((s) => normVal(s.operatorName) === normVal(operator));

    list.sort((a, b) => {
      const dCmp = String(a.tanggal || '').localeCompare(String(b.tanggal || ''));
      if (dCmp !== 0) return dCmp;
      return String(a.jamMulai || '').localeCompare(String(b.jamMulai || ''));
    });

    res.json({
      success: true,
      data: list,
      staffOptions: buildStaffOptions()
    });
  });

  // POST /api/work-orders/schedules
  router.post('/schedules', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const body = req.body || {};
    const jenis = String(body.jenis || 'MANUAL').toUpperCase() === 'WO' ? 'WO' : 'MANUAL';
    const workOrderId = jenis === 'WO' ? String(body.workOrderId || '').trim() : '';
    const linkedWo = workOrderId ? _dbGet('workOrders', workOrderId) : null;

    const tanggal = String(body.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10);
    const locked = _isLocked(tanggal);
    if (locked && req.userRole !== 'owner') {
      return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
    }

    const jamMulai = String(body.jamMulai || '').trim();
    const jamSelesai = String(body.jamSelesai || '').trim();
    const startMin = parseTimeToMin(jamMulai);
    const endMin = parseTimeToMin(jamSelesai);
    if (startMin === null || endMin === null || endMin <= startMin) {
      return res.status(400).json({ success: false, error: 'Jam Mulai dan Jam Selesai wajib valid serta Jam Selesai harus setelah Jam Mulai.' });
    }

    const mesin = String(body.mesin || linkedWo?.mesin || 'Rotary #1').trim();
    const operatorName = String(body.operatorName || body.operator || '').trim();
    if (!operatorName) {
      return res.status(400).json({ success: false, error: 'Nama Operator penanggung jawab wajib dipilih.' });
    }

    const judul = String(
      body.judul ||
      (linkedWo ? `${linkedWo.namaHasil || linkedWo.id}` : '')
    ).trim();
    if (!judul) {
      return res.status(400).json({ success: false, error: 'Judul tugas / jadwal produksi wajib diisi.' });
    }

    if (linkedWo && linkedWo.mrpStatus === 'STOK_TIDAK_CUKUP' && body.overrideMrp !== true) {
      return res.status(409).json({
        success: false,
        code: 'MRP_MATERIAL_SHORTAGE',
        error: `Stok bahan baku Cup Polos/Tutup belum mencukupi untuk Work Order ${linkedWo.id} (STOK_TIDAK_CUKUP). Terbitkan PO terlebih dahulu atau gunakan overrideMrp.`,
      });
    }

    const allSchedules = _dbAll('productionSchedules') || [];
    const conflicts = findScheduleConflicts(allSchedules, { tanggal, jamMulai, jamSelesai, mesin, operatorName });
    if (conflicts.length > 0 && !body.allowConflict) {
      const msg = conflicts
        .map((c) => `${c.reasons.join(' & ')} (${c.jamMulai}-${c.jamSelesai}: ${c.judul})`)
        .join('; ');
      return res.status(409).json({
        success: false,
        conflict: true,
        error: `Jadwal bentrok: ${msg}`,
        conflicts
      });
    }

    const staffMatch = buildStaffOptions().find((st) => normVal(st.name) === normVal(operatorName));
    const record = {
      id: `SCH-${Date.now()}-${Math.floor(Math.random() * 900) + 100}`,
      jenis,
      workOrderId,
      invoiceId: String(body.invoiceId || linkedWo?.invoiceId || '').trim(),
      noPoWo: String(body.noPoWo || linkedWo?.id || 'MANUAL').trim(),
      judul,
      tanggal,
      mesin,
      operatorName,
      operatorJabatan: String(body.operatorJabatan || staffMatch?.jabatan || `Operator ${mesin}`).trim(),
      jamMulai,
      jamSelesai,
      durasiRencanaMin: endMin - startMin,
      targetQty: Math.max(0, Math.round(Number(body.targetQty ?? linkedWo?.qtyRencana ?? 0))),
      catatan: String(body.catatan || '').trim(),
      status: 'TERJADWAL',
      jamAktualMulai: '',
      jamAktualSelesai: '',
      durasiAktualMin: 0,
      qtyJadi: 0,
      qtyReject: 0,
      catatanOperator: '',
      ketepatanStatus: 'Terjadwal',
      createdBy: req.user?.email || 'Admin',
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString()
    };

    _dbUpsert('productionSchedules', record.id, record);
    _audit(req.user?.email, 'CREATE_PRODUCTION_SCHEDULE', `Buat jadwal ${record.jenis} "${record.judul}" tgl ${record.tanggal} (${record.jamMulai}-${record.jamSelesai}, ${record.mesin}, Op: ${record.operatorName})`);
    return res.status(201).json({ success: true, data: record });
  });

  // PUT /api/work-orders/schedules/:id
  router.put('/schedules/:id', roleGuard('owner', 'admin', 'operator'), async (req, res) => {
    await pastikanDeps();
    const existing = _dbGet('productionSchedules', req.params.id);
    if (!existing) {
      return res.status(404).json({ success: false, error: 'Jadwal produksi tidak ditemukan.' });
    }

    const body = req.body || {};
    const isOp = String(req.userRole || '').toLowerCase() === 'operator';
    const next = { ...existing };

    if (!isOp) {
      if (body.jenis !== undefined) next.jenis = String(body.jenis).toUpperCase() === 'WO' ? 'WO' : 'MANUAL';
      if (body.workOrderId !== undefined) next.workOrderId = String(body.workOrderId || '').trim();
      if (body.judul !== undefined) next.judul = String(body.judul || '').trim() || existing.judul;
      if (body.tanggal !== undefined) next.tanggal = String(body.tanggal).slice(0, 10);
      if (body.mesin !== undefined) next.mesin = String(body.mesin).trim() || existing.mesin;
      if (body.operatorName !== undefined) next.operatorName = String(body.operatorName).trim() || existing.operatorName;
      if (body.jamMulai !== undefined) next.jamMulai = String(body.jamMulai).trim();
      if (body.jamSelesai !== undefined) next.jamSelesai = String(body.jamSelesai).trim();
      if (body.targetQty !== undefined) next.targetQty = Math.max(0, Math.round(Number(body.targetQty || 0)));
      if (body.catatan !== undefined) next.catatan = String(body.catatan || '').trim();
      if (body.noPoWo !== undefined) next.noPoWo = String(body.noPoWo || '').trim();

      const startMin = parseTimeToMin(next.jamMulai);
      const endMin = parseTimeToMin(next.jamSelesai);
      if (startMin === null || endMin === null || endMin <= startMin) {
        return res.status(400).json({ success: false, error: 'Jam Mulai dan Jam Selesai harus valid (Selesai > Mulai).' });
      }
      next.durasiRencanaMin = endMin - startMin;

      const allSchedules = _dbAll('productionSchedules') || [];
      const conflicts = findScheduleConflicts(allSchedules, next, existing.id);
      if (conflicts.length > 0 && !body.allowConflict) {
        return res.status(409).json({
          success: false,
          conflict: true,
          error: `Jadwal bentrok: ${conflicts.map((c) => `${c.reasons.join(' & ')} (${c.jamMulai}-${c.jamSelesai})`).join('; ')}`,
          conflicts
        });
      }
    }

    if (body.status !== undefined) {
      const st = String(body.status).toUpperCase();
      if (['TERJADWAL', 'BERJALAN', 'SELESAI', 'BATAL'].includes(st)) {
        next.status = st;
      }
    }
    if (body.jamAktualMulai !== undefined) next.jamAktualMulai = String(body.jamAktualMulai || '').trim();
    if (body.jamAktualSelesai !== undefined) next.jamAktualSelesai = String(body.jamAktualSelesai || '').trim();
    if (body.qtyJadi !== undefined) next.qtyJadi = Math.max(0, Math.round(Number(body.qtyJadi || 0)));
    if (body.qtyReject !== undefined) next.qtyReject = Math.max(0, Math.round(Number(body.qtyReject || 0)));
    if (body.catatanOperator !== undefined) next.catatanOperator = String(body.catatanOperator || '').trim();
    if (body.fotoHasilUrl !== undefined) next.fotoHasilUrl = String(body.fotoHasilUrl || '').slice(0, 2500000);
    if (body.fotoHasilName !== undefined) next.fotoHasilName = String(body.fotoHasilName || '').trim().slice(0, 200);
    if (body.modeSelesai !== undefined) {
      const m = String(body.modeSelesai || 'SELESAI').toUpperCase();
      next.modeSelesai = m === 'CARRY_OVER' ? 'CARRY_OVER' : 'SELESAI';
    }
    if (body.halangan !== undefined) next.halangan = String(body.halangan || '').trim().slice(0, 120);
    if (body.alasanTelat !== undefined) next.alasanTelat = String(body.alasanTelat || '').trim().slice(0, 300);

    if (next.status === 'BERJALAN' && !next.jamAktualMulai) {
      next.jamAktualMulai = formatHhMmWib();
    }
    if (next.status === 'SELESAI') {
      if (!next.jamAktualMulai) next.jamAktualMulai = next.jamMulai;
      if (!next.jamAktualSelesai) next.jamAktualSelesai = formatHhMmWib();
    }

    const actStart = parseTimeToMin(next.jamAktualMulai);
    const actEnd = parseTimeToMin(next.jamAktualSelesai);
    const planEnd = parseTimeToMin(next.jamSelesai);
    if (actStart !== null && actEnd !== null && actEnd > actStart) {
      next.durasiAktualMin = actEnd - actStart;
      next.ketepatanStatus = (next.durasiAktualMin <= next.durasiRencanaMin || (planEnd !== null && actEnd <= planEnd))
        ? 'Tepat Waktu'
        : 'Terlambat';
    } else if (next.status === 'SELESAI') {
      next.durasiAktualMin = next.durasiRencanaMin;
      next.ketepatanStatus = 'Tepat Waktu';
    }

    next.updatedAt = new Date().toISOString();
    let carryOverSchedule = null;
    if (
      next.status === 'SELESAI' &&
      next.modeSelesai === 'CARRY_OVER' &&
      Number(next.targetQty || 0) > Number(next.qtyJadi || 0) &&
      !existing.carryOverCreated
    ) {
      const sisaQty = Math.max(1, Number(next.targetQty || 0) - Number(next.qtyJadi || 0));
      const dObj = new Date(`${String(next.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10)}T00:00:00Z`);
      dObj.setUTCDate(dObj.getUTCDate() + 1);
      const nextTanggal = dObj.toISOString().slice(0, 10);
      carryOverSchedule = {
        ...next,
        id: `SCH-CO-${Date.now()}-${Math.floor(Math.random() * 900) + 100}`,
        parentScheduleId: next.id,
        judul: `[Carry-Over] ${String(next.judul || '').replace(/^\[Carry-Over\]\s*/i, '')}`,
        tanggal: nextTanggal,
        targetQty: sisaQty,
        status: 'TERJADWAL',
        modeSelesai: 'SELESAI',
        qtyJadi: 0,
        qtyReject: 0,
        jamAktualMulai: '',
        jamAktualSelesai: '',
        durasiAktualMin: 0,
        fotoHasilUrl: '',
        fotoHasilName: '',
        halangan: '',
        alasanTelat: '',
        catatanOperator: `Lanjutan carry-over dari ${next.id} (kurang ${sisaQty.toLocaleString('id-ID')} pcs)`,
        ketepatanStatus: 'Terjadwal',
        carryOverCreated: false,
        createdAt: new Date().toISOString(),
        updatedAt: new Date().toISOString(),
      };
      next.carryOverCreated = true;
      next.carryOverScheduleId = carryOverSchedule.id;
      _dbUpsert('productionSchedules', carryOverSchedule.id, carryOverSchedule);
      _audit(req.user?.email, 'CREATE_CARRYOVER_SCHEDULE', `Auto carry-over ${carryOverSchedule.id} sisa ${sisaQty} pcs ke ${nextTanggal}`);
    }
    _dbUpsert('productionSchedules', next.id, next);
    _audit(req.user?.email, 'UPDATE_PRODUCTION_SCHEDULE', `Update jadwal ${next.id} status ${next.status} (${next.operatorName})`);
    return res.json({ success: true, data: next, carryOverSchedule });
  });

  // DELETE /api/work-orders/schedules/:id
  router.delete('/schedules/:id', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const existing = _dbGet('productionSchedules', req.params.id);
    if (!existing) {
      return res.status(404).json({ success: false, error: 'Jadwal tidak ditemukan.' });
    }
    _dbDelete('productionSchedules', req.params.id);
    _audit(req.user?.email, 'DELETE_PRODUCTION_SCHEDULE', `Hapus jadwal ${req.params.id} (${existing.judul})`);
    return res.json({ success: true, message: 'Jadwal produksi dihapus.' });
  });

  // POST /api/work-orders (Buat Work Order Sablon baru + Auto-Reservasi MRP Body/Tutup/Tinta + WIP Tracking)
  router.post('/', roleGuard('owner', 'admin', 'operator'), async (req, res) => {
    await pastikanDeps();
    const {
      invoiceId = '',
      skuBahan = '',
      skuTutup = '',
      namaBahan = 'Cup Polos',
      skuHasil = '',
      namaHasil = 'Cup Sablon',
      qtyRencana = 0,
      jumlahWarna = 1,
      biayaTinta = 0,
      jasaSablon = 0,
      lotBahan = '',
      lokasiAwal = 'GUDANG_POLOS',
      mesin = 'Rotary #1',
      tanggal
    } = req.body || {};
    const tgl = tanggal || new Date().toISOString().slice(0, 10);
    const locked = _isLocked(tgl);
    if (locked && req.userRole !== 'owner') {
      return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
    }

    const qtyNum = Math.max(0, Number(qtyRencana || 0));
    const warnaNum = Math.max(1, Number(jumlahWarna || 1));
    const estimasiTintaGram = Math.round(qtyNum * warnaNum * 0.12);
    const reservasiBodyPcs = qtyNum;
    const reservasiTutupPcs = skuTutup ? qtyNum : 0;

    const { wo, mrpStatus } = await _withLock('stock_inventory', async () => {
      let localMrpStatus = 'SIAP_CETAK';
      const products = _dbAll('products');
      if (skuBahan && qtyNum > 0) {
        const bahan = products.find((p) => (p.sku || p.kodeBarang) === skuBahan);
        if (bahan) {
          const stokTersedia = Number(bahan.stock || 0) - Number(bahan.stokReservasi || 0);
          if (stokTersedia < qtyNum) localMrpStatus = 'STOK_TIDAK_CUKUP';
          bahan.stokReservasi = Number(bahan.stokReservasi || 0) + qtyNum;
          _dbUpsert('products', String(bahan.id || bahan.kodeBarang), bahan);
        }
      }
      if (skuTutup && qtyNum > 0) {
        const tutup = products.find((p) => (p.sku || p.kodeBarang) === skuTutup);
        if (tutup) {
          const stokTersediaTutup = Number(tutup.stock || 0) - Number(tutup.stokReservasi || 0);
          if (stokTersediaTutup < qtyNum) localMrpStatus = 'STOK_TIDAK_CUKUP';
          tutup.stokReservasi = Number(tutup.stokReservasi || 0) + qtyNum;
          _dbUpsert('products', String(tutup.id || tutup.kodeBarang), tutup);
        }
      }

      const createdWo = {
        id: `WO-${Date.now()}`,
        invoiceId,
        skuBahan,
        skuTutup,
        namaBahan,
        skuHasil,
        namaHasil,
        qtyRencana: qtyNum,
        jumlahWarna: warnaNum,
        reservasiBodyPcs,
        reservasiTutupPcs,
        estimasiTintaGram,
        mrpStatus: localMrpStatus,
        lotBahan: String(lotBahan || '').trim(),
        batchLot: String((req.body?.batchLot || lotBahan || `LOT-${tgl.replace(/-/g, '')}-${String(Date.now()).slice(-4)}`)).trim(),
        lokasiAwal: String(lokasiAwal || 'GUDANG_POLOS'),
        lokasiStok: 'WIP_SABLON',
        mesin: String(mesin || 'Rotary #1'),
        qcRejectReasons: [],
        qtyJadi: 0,
        qtyScrap: 0,
        biayaTinta: Number(biayaTinta),
        jasaSablon: Number(jasaSablon),
        hppEfektifPerPcs: 0,
        tanggal: tgl,
        status: 'PROSES',
        createdBy: req.user?.email || 'operator',
        createdAt: new Date().toISOString()
      };
      _dbUpsert('workOrders', createdWo.id, createdWo);
      return { wo: createdWo, mrpStatus: localMrpStatus };
    });
    _audit(
      req.user?.email,
      'CREATE_WORK_ORDER',
      `Buat Work Order ${wo.id} (${wo.namaHasil} ${wo.qtyRencana} pcs, MRP ${mrpStatus}, tinta ${estimasiTintaGram}g)`
    );
    res.status(201).json({ success: true, data: wo });
  });

  // POST /api/work-orders/:id/selesai (Selesaikan batch + catat hasil jadi & scrap/reject + lepas reservasi MRP)
  router.post('/:id/selesai', roleGuard('owner', 'admin', 'operator'), async (req, res) => {
    await pastikanDeps();
    const wo = _dbGet('workOrders', req.params.id);
    if (!wo) return res.status(404).json({ success: false, error: 'Work Order tidak ditemukan' });
    if (String(wo.status || '').toUpperCase() === 'SELESAI' || wo.stockDeducted) {
      return res.json({ success: true, deduplicated: true, data: wo });
    }

    const qtyJadi = Number(req.body?.qtyJadi ?? wo.qtyRencana);
    const qtyScrap = Math.max(0, Number(req.body?.qtyScrap ?? 0));
    const tgl = req.body?.tanggal || new Date().toISOString().slice(0, 10);
    const locked = _isLocked(tgl);
    if (locked && req.userRole !== 'owner') {
      return res.status(409).json({ success: false, code: 'PERIOD_LOCKED', error: `Periode ${locked.label || locked.dari} sudah dikunci.` });
    }

    // Update stok bahan, tutup & barang jadi + lepas stokReservasi MRP dalam advisory lock
    const resultPayload = await _withLock('stock_inventory', async () => {
      const freshWo = _dbGet('workOrders', req.params.id);
      if (!freshWo || String(freshWo.status || '').toUpperCase() === 'SELESAI' || freshWo.stockDeducted) {
        return { deduplicated: true, wo: freshWo || wo };
      }

      const products = _dbAll('products');
      let hppBahan = Number(req.body?.hargaBahanPerPcs || 0);
      if (freshWo.skuBahan) {
        const bahan = products.find((p) => (p.sku || p.kodeBarang) === freshWo.skuBahan);
        if (bahan) {
          hppBahan = hppBahan || Number(bahan.costPrice || bahan.hargaBeli || 0);
          bahan.stock = Math.max(0, Number(bahan.stock || 0) - (qtyJadi + qtyScrap));
          const lepasBody = Number(freshWo.reservasiBodyPcs ?? freshWo.qtyRencana ?? 0);
          bahan.stokReservasi = Math.max(0, Number(bahan.stokReservasi || 0) - lepasBody);
          _dbUpsert('products', String(bahan.id || bahan.kodeBarang), bahan);
        }
      }
      if (freshWo.skuTutup) {
        const tutup = products.find((p) => (p.sku || p.kodeBarang) === freshWo.skuTutup);
        if (tutup) {
          tutup.stock = Math.max(0, Number(tutup.stock || 0) - qtyJadi);
          const lepasTutup = Number(freshWo.reservasiTutupPcs ?? freshWo.qtyRencana ?? 0);
          tutup.stokReservasi = Math.max(0, Number(tutup.stokReservasi || 0) - lepasTutup);
          _dbUpsert('products', String(tutup.id || tutup.kodeBarang), tutup);
        }
      }

      const totalBiayaBahan = hppBahan * (qtyJadi + qtyScrap);
      const totalBiayaBatch = totalBiayaBahan + Number(freshWo.biayaTinta || 0) + Number(freshWo.jasaSablon || 0);
      const hppEfektifPerPcs = qtyJadi > 0 ? Math.round(totalBiayaBatch / qtyJadi) : 0;
      const nilaiScrap = Math.round(hppBahan * qtyScrap);

      if (freshWo.skuHasil) {
        const hasil = products.find((p) => (p.sku || p.kodeBarang) === freshWo.skuHasil);
        if (hasil) {
          hasil.stock = Number(hasil.stock || 0) + qtyJadi;
          if (hppEfektifPerPcs > 0) hasil.costPrice = hppEfektifPerPcs;
          _dbUpsert('products', String(hasil.id || hasil.kodeBarang), hasil);
        }
      }

      const rawReasons = Array.isArray(req.body?.qcRejectReasons) ? req.body.qcRejectReasons : [];
      freshWo.qtyJadi = qtyJadi;
      freshWo.qtyScrap = qtyScrap;
      freshWo.nilaiScrap = nilaiScrap;
      freshWo.hppEfektifPerPcs = hppEfektifPerPcs;
      freshWo.catatanScrap = req.body?.catatanScrap || '';
      freshWo.qcRejectReasons = rawReasons.map((r) => ({
        alasan: String(r?.alasan || 'Lainnya').trim(),
        qty: Math.max(0, Number(r?.qty || 0)),
      }));
      if (!freshWo.batchLot) {
        freshWo.batchLot = String(req.body?.batchLot || freshWo.lotBahan || `LOT-${tgl.replace(/-/g, '')}-${String(freshWo.id || '').slice(-4)}`).trim();
      }
      freshWo.lokasiStok = 'BARANG_JADI';
      freshWo.status = 'SELESAI';
      freshWo.stockDeducted = true;
      freshWo.completedAt = new Date().toISOString();
      _dbUpsert('workOrders', freshWo.id, freshWo);

      if (freshWo.invoiceId) {
        const invoices = _dbAll('invoices') || [];
        const linkedInv = invoices.find((inv) => inv.id === freshWo.invoiceId || inv.nomorInvoice === freshWo.invoiceId);
        if (linkedInv) {
          const deductedSet = new Set((linkedInv.deductedItemKeys || []).map((k) => normVal(k)));
          for (const keyCandidate of [freshWo.skuBahan, freshWo.skuTutup, freshWo.skuHasil]) {
            if (normVal(keyCandidate)) deductedSet.add(normVal(keyCandidate));
          }
          for (const it of linkedInv.items || []) {
            const ik = normVal(it.productId || it.sku || it.kode || it.keterangan || it.name);
            const matchCode = normVal(it.kode || it.sku);
            const matchName = normVal(it.keterangan || it.name);
            const ps = normVal(it.printSablon);
            const isSab = Boolean(ps && !['tidak', 'no', 'polos', 'none', '0', 'false'].includes(ps));
            if (isSab || matchCode === normVal(freshWo.skuBahan) || matchCode === normVal(freshWo.skuHasil) || matchName === normVal(freshWo.namaHasil)) {
              if (ik) deductedSet.add(ik);
            }
          }
          linkedInv.deductedItemKeys = Array.from(deductedSet);
          linkedInv.woStockDeducted = true;
          const allCovered = (linkedInv.items || []).length > 0 && (linkedInv.items || []).every((it) => {
            const ik = normVal(it.productId || it.sku || it.kode || it.keterangan || it.name);
            return ik && deductedSet.has(ik);
          });
          if (allCovered) linkedInv.stockDeducted = true;
          linkedInv.updatedAt = new Date().toISOString();
          _dbUpsert('invoices', linkedInv.id, linkedInv);
        }
      }

      // Jurnal double-entry CoA standar (1300 Persediaan, 5200 Jasa Sablon, 5300 Kerugian Persediaan Scrap)
      _journal({
        tanggal: tgl,
        keterangan: `Selesai WO ${freshWo.id}: ${qtyJadi} pcs jadi (${freshWo.namaHasil})`,
        debitAkun: '1300 Persediaan',
        kreditAkun: '5200 Jasa Sablon',
        nominal: totalBiayaBatch - nilaiScrap,
        refId: freshWo.id,
        user: req.user?.email
      });
      if (nilaiScrap > 0) {
        _journal({
          tanggal: tgl,
          keterangan: `Scrap/Reject Sablon WO ${freshWo.id}: ${qtyScrap} pcs`,
          debitAkun: '5300 Kerugian Persediaan (scrap/reject/opname)',
          kreditAkun: '1300 Persediaan',
          nominal: nilaiScrap,
          refId: freshWo.id,
          user: req.user?.email
        });
      }

      _audit(req.user?.email, 'COMPLETE_WORK_ORDER', `WO ${freshWo.id} selesai: ${qtyJadi} jadi, ${qtyScrap} scrap, HPP efektif Rp ${hppEfektifPerPcs}/pcs`);
      return { deduplicated: false, wo: freshWo };
    });

    if (resultPayload.deduplicated) {
      return res.json({ success: true, deduplicated: true, data: resultPayload.wo });
    }
    res.json({ success: true, data: resultPayload.wo });
  });

  return router;
}

export default buatRouterWorkOrders();
