import express from 'express';

/**
 * Router Penawaran / Quotation B2B berantai (Odoo Sales / SAP SD):
 * Menyimpan versi revisi penawaran, menerapkan margin guard (butuh ACC Owner bila margin < minMarginPct),
 * dan mengonversi 1-klik Quotation ACC menjadi Invoice + Work Order Sablon.
 */
export function buatRouterQuotations({
  dbAllFn = null,
  dbGetFn = null,
  dbUpsertFn = null,
  appendAuditLogFn = null,
  requireRoleFn = null,
} = {}) {
  const router = express.Router();
  let _dbAll = dbAllFn;
  let _dbGet = dbGetFn;
  let _dbUpsert = dbUpsertFn;
  let _audit = appendAuditLogFn;

  async function pastikanDeps() {
    if (_dbAll && _dbGet && _dbUpsert && _audit) return;
    try {
      const [sq, dh] = await Promise.all([
        import('../db/sqlite.js'),
        import('../utils/dataHelpers.js'),
      ]);
      if (!_dbAll) _dbAll = sq.dbAll;
      if (!_dbGet) _dbGet = sq.dbGet;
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

  if (!dbAllFn || !dbGetFn || !dbUpsertFn) {
    pastikanDeps();
  }

  function hitungPenawaran({ qty = 0, hargaSatuan = 0, hppPerPcs = 0, diskonNominal = 0, minMarginPct = 15 }) {
    const q = Math.max(1, Number(qty || 0));
    const h = Math.max(0, Number(hargaSatuan || 0));
    const hpp = Math.max(0, Number(hppPerPcs || 0));
    const dsk = Math.max(0, Number(diskonNominal || 0));
    const kotor = q * h;
    const subtotal = Math.max(0, kotor - dsk);
    const estHppTotal = q * hpp;
    const labaKotor = subtotal - estHppTotal;
    const marginPct = subtotal > 0 ? Number(((labaKotor / subtotal) * 100).toFixed(1)) : 0;
    const butuhAccOwner = hpp > 0 && marginPct < Number(minMarginPct || 15);
    return { qty: q, hargaSatuan: h, hppPerPcs: hpp, diskonNominal: dsk, subtotal, estHppTotal, marginPct, butuhAccOwner };
  }

  // GET /api/quotations
  router.get('/', async (_req, res) => {
    await pastikanDeps();
    const list = _dbAll('quotations').sort((a, b) => String(b.updatedAt || b.createdAt || '').localeCompare(String(a.updatedAt || a.createdAt || '')));
    const summary = {
      total: list.length,
      draft: list.filter((x) => x.status === 'DRAFT').length,
      butuhAccOwner: list.filter((x) => x.status === 'BUTUH_ACC_OWNER').length,
      acc: list.filter((x) => x.status === 'ACC').length,
      converted: list.filter((x) => x.status === 'CONVERTED').length,
      nilaiPipeline: list.filter((x) => x.status !== 'BATAL').reduce((s, x) => s + Number(x.subtotal || 0), 0),
    };
    res.json({ success: true, data: list, summary });
  });

  // POST /api/quotations (Buat Penawaran B2B v1)
  router.post('/', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const {
      customerName = '',
      customerPhone = '',
      sku = '',
      namaProduk = 'Cup Sablon Custom',
      qty = 1000,
      hargaSatuan = 750,
      hppPerPcs = 500,
      diskonNominal = 0,
      minMarginPct = 15,
      catatan = '',
      tanggal,
    } = req.body || {};
    if (!String(customerName || '').trim()) {
      return res.status(400).json({ success: false, error: 'Nama customer wajib diisi.' });
    }
    const calc = hitungPenawaran({ qty, hargaSatuan, hppPerPcs, diskonNominal, minMarginPct });
    const now = new Date().toISOString();
    const id = `QT-${Date.now()}`;
    const q = {
      id,
      nomorQuotation: `QT/IPL/${now.slice(2, 4)}${now.slice(5, 7)}/${String(Date.now()).slice(-4)}`,
      customerName: String(customerName).trim(),
      customerPhone: String(customerPhone || '').trim(),
      sku: String(sku || '').trim(),
      namaProduk: String(namaProduk || 'Cup Sablon Custom').trim(),
      ...calc,
      minMarginPct: Number(minMarginPct || 15),
      versi: 1,
      status: calc.butuhAccOwner ? 'BUTUH_ACC_OWNER' : 'DRAFT',
      catatan: String(catatan || '').trim(),
      revisions: [],
      tanggal: tanggal || now.slice(0, 10),
      createdBy: req.user?.email || 'admin',
      createdAt: now,
      updatedAt: now,
    };
    _dbUpsert('quotations', q.id, q);
    _audit(req.user?.email, 'CREATE_QUOTATION', `Buat ${q.nomorQuotation} (${q.customerName}, v${q.versi}, margin ${q.marginPct}%)`);
    res.status(201).json({ success: true, data: q });
  });

  // POST /api/quotations/:id/revisi (Simpan snapshot versi lama + update harga/qty/diskon -> v2, v3...)
  router.post('/:id/revisi', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const q = _dbGet('quotations', req.params.id);
    if (!q) return res.status(404).json({ success: false, error: 'Penawaran tidak ditemukan.' });
    if (q.status === 'CONVERTED') {
      return res.status(409).json({ success: false, error: 'Penawaran sudah dikonversi menjadi Invoice & Work Order.' });
    }

    const snap = {
      versi: q.versi || 1,
      qty: q.qty,
      hargaSatuan: q.hargaSatuan,
      diskonNominal: q.diskonNominal,
      subtotal: q.subtotal,
      marginPct: q.marginPct,
      catatan: q.catatan,
      updatedAt: q.updatedAt,
      oleh: q.createdBy,
    };
    const nextQty = req.body?.qty ?? q.qty;
    const nextHarga = req.body?.hargaSatuan ?? q.hargaSatuan;
    const nextHpp = req.body?.hppPerPcs ?? q.hppPerPcs;
    const nextDiskon = req.body?.diskonNominal ?? q.diskonNominal;
    const minMarginPct = Number(q.minMarginPct ?? 15);
    const calc = hitungPenawaran({
      qty: nextQty,
      hargaSatuan: nextHarga,
      hppPerPcs: nextHpp,
      diskonNominal: nextDiskon,
      minMarginPct,
    });

    const updated = {
      ...q,
      ...calc,
      namaProduk: req.body?.namaProduk ? String(req.body.namaProduk).trim() : q.namaProduk,
      catatan: req.body?.catatan !== undefined ? String(req.body.catatan).trim() : q.catatan,
      versi: Number(q.versi || 1) + 1,
      revisions: [...(Array.isArray(q.revisions) ? q.revisions : []), snap],
      status: calc.butuhAccOwner ? 'BUTUH_ACC_OWNER' : 'DRAFT',
      updatedAt: new Date().toISOString(),
    };
    _dbUpsert('quotations', updated.id, updated);
    _audit(req.user?.email, 'REVISE_QUOTATION', `Revisi ${updated.nomorQuotation} ke v${updated.versi} (margin ${updated.marginPct}%)`);
    res.json({ success: true, data: updated });
  });

  // POST /api/quotations/:id/acc (ACC Penawaran - khusus Owner jika margin di bawah minMarginPct)
  router.post('/:id/acc', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const q = _dbGet('quotations', req.params.id);
    if (!q) return res.status(404).json({ success: false, error: 'Penawaran tidak ditemukan.' });
    if (q.butuhAccOwner && req.userRole !== 'owner') {
      return res.status(403).json({
        success: false,
        error: `Margin (${q.marginPct}%) di bawah batas minimum (${q.minMarginPct}%). Persetujuan hanya dapat diberikan oleh Owner.`,
      });
    }
    const updated = {
      ...q,
      status: 'ACC',
      approvedBy: req.user?.email || req.userRole,
      approvedAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    };
    _dbUpsert('quotations', updated.id, updated);
    _audit(req.user?.email, 'APPROVE_QUOTATION', `ACC ${updated.nomorQuotation} (${updated.customerName})`);
    res.json({ success: true, data: updated });
  });

  // POST /api/quotations/:id/convert (1-Klik Konversi Quotation ACC -> Invoice + Work Order)
  router.post('/:id/convert', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const q = _dbGet('quotations', req.params.id);
    if (!q) return res.status(404).json({ success: false, error: 'Penawaran tidak ditemukan.' });
    if (q.status === 'CONVERTED') {
      return res.status(409).json({ success: false, error: 'Penawaran ini sudah dikonversi sebelumnya.' });
    }
    if (q.status === 'BUTUH_ACC_OWNER' && req.userRole !== 'owner') {
      return res.status(403).json({ success: false, error: 'Penawaran membutuhkan ACC Owner karena margin di bawah standar.' });
    }

    const now = new Date().toISOString();
    const tgl = now.slice(0, 10);
    const invId = `INV-QT-${Date.now()}`;
    const nomorInvoice = `IN/IPL/${now.slice(5, 7)}/${now.slice(2, 4)}/${String(Date.now()).slice(-5)}`;
    const woId = `WO-QT-${Date.now()}`;

    const inv = {
      id: invId,
      nomorInvoice,
      quotationId: q.id,
      customerName: q.customerName,
      customerPhone: q.customerPhone || '',
      tanggal: tgl,
      jatuhTempo: new Date(Date.now() + 14 * 86400000).toISOString().slice(0, 10),
      items: [{ sku: q.sku, name: q.namaProduk, qty: q.qty, price: q.hargaSatuan }],
      totalAmount: q.subtotal,
      totalTagihan: q.subtotal,
      grandTotal: q.subtotal,
      jumlahBayar: 0,
      sisaTagihan: q.subtotal,
      status: 'unpaid',
      statusPesanan: 'Diproses',
      createdBy: req.user?.email || 'admin',
      createdAt: now,
    };

    const wo = {
      id: woId,
      invoiceId: invId,
      nomorInvoice,
      quotationId: q.id,
      skuBahan: q.sku || '',
      namaBahan: q.namaProduk,
      skuHasil: q.sku ? `${q.sku}-SBL` : '',
      namaHasil: q.namaProduk,
      qtyRencana: q.qty,
      jumlahWarna: Number(req.body?.jumlahWarna || 1),
      estimasiTintaGram: Math.round(q.qty * Number(req.body?.jumlahWarna || 1) * 0.12),
      mrpStatus: 'SIAP_CETAK',
      lokasiStok: 'WIP_SABLON',
      mesin: String(req.body?.mesin || 'Rotary #1'),
      qtyJadi: 0,
      qtyScrap: 0,
      tanggal: tgl,
      status: 'PROSES',
      createdBy: req.user?.email || 'admin',
      createdAt: now,
    };

    _dbUpsert('invoices', inv.id, inv);
    _dbUpsert('workOrders', wo.id, wo);

    const updatedQ = {
      ...q,
      status: 'CONVERTED',
      convertedInvoiceId: inv.id,
      convertedNomorInvoice: inv.nomorInvoice,
      convertedWorkOrderId: wo.id,
      convertedAt: now,
      updatedAt: now,
    };
    _dbUpsert('quotations', updatedQ.id, updatedQ);
    _audit(req.user?.email, 'CONVERT_QUOTATION', `Konversi ${q.nomorQuotation} -> ${inv.nomorInvoice} & ${wo.id}`);

    res.status(201).json({ success: true, data: { quotation: updatedQ, invoice: inv, workOrder: wo } });
  });

  return router;
}

export default buatRouterQuotations();
