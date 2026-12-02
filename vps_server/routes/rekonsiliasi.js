import express from 'express';
import { isDateInLockedPeriod } from '../middleware/security.js';

/**
 * Router Rekonsiliasi Bank 2-Sisi, Anti-Duplikasi Referensi & CoreTax PPN Summary
 * Setara modul Bank Reconciliation & Indonesia Tax Localization di Odoo Accounting / SAP FI.
 */
export function buatRouterRekonsiliasi({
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

  function skorKandidat(txNominal, txKet, pihak, sisaDoc) {
    const selisih = Math.abs(Number(txNominal || 0) - Number(sisaDoc || 0));
    let score = 0;
    if (selisih === 0 && txNominal > 0) score += 70;
    else if (sisaDoc > 0 && selisih <= Math.max(5000, sisaDoc * 0.02)) score += 35;

    const hay = String(txKet || '').toLowerCase();
    const tokens = String(pihak || '').toLowerCase().split(/\s+/).filter((w) => w.length >= 3);
    if (tokens.some((tok) => hay.includes(tok))) score += 30;
    return score;
  }

  // GET /api/rekonsiliasi/kandidat (2-Sided Bank Reconciliation Matching Candidates)
  router.get('/kandidat', async (_req, res) => {
    await pastikanDeps();
    const txs = _dbAll('transactions');
    const invoices = _dbAll('invoices');
    const hutangList = _dbAll('hutangPiutang');
    const rekonLogs = _dbAll('rekonsiliasi');
    const reconciledTxIds = new Set(rekonLogs.map((r) => String(r.transactionId || '')));

    const openInvoices = invoices
      .filter((inv) => !inv?.isVoid && inv.statusPesanan !== 'Batal' && String(inv.status || '').toLowerCase() !== 'void')
      .map((inv) => {
        const total = Number(inv.totalAmount ?? inv.totalTagihan ?? inv.grandTotal ?? 0);
        const bayar = Number(inv.jumlahBayar ?? inv.dpMasuk ?? 0);
        const sisa = Math.max(0, Number(inv.sisaTagihan ?? (total - bayar)));
        return {
          id: inv.id,
          nomor: inv.nomorInvoice || inv.id,
          pihak: inv.customerName || inv.customer?.name || 'Customer',
          sisa,
          total,
          tanggal: inv.tanggal || '',
        };
      })
      .filter((i) => i.sisa > 0);

    const openHutang = hutangList
      .filter((h) => String(h.status || '').toLowerCase() !== 'lunas' && String(h.status || '').toLowerCase() !== 'done')
      .map((h) => ({
        id: h.id,
        nomor: h.nomorRef || h.id,
        pihak: h.pihak || h.supplier || 'Supplier',
        sisa: Math.max(0, Number(h.sisa ?? h.sisaHutang ?? (Number(h.total || 0) - Number(h.sudahBayar || 0)))),
        total: Number(h.total || h.totalNilai || 0),
        tanggal: h.tanggal || '',
      }))
      .filter((h) => h.sisa > 0);

    const unreconciledTx = txs
      .filter((t) => !t.reconciled && !reconciledTxIds.has(String(t.id)))
      .slice(0, 60)
      .map((t) => {
        const tp = String(t.type || t.tipe || '').toLowerCase();
        const isIn = tp === 'in' || tp === 'income' || tp === 'masuk';
        const nom = Number(t.nominal ?? t.amount ?? 0);
        const ket = t.description || t.keterangan || t.category || '';
        const pool = isIn ? openInvoices : openHutang;
        const ranked = pool
          .map((doc) => ({ ...doc, matchScore: skorKandidat(nom, ket, doc.pihak, doc.sisa), tipeDoc: isIn ? 'INVOICE' : 'HUTANG' }))
          .sort((a, b) => b.matchScore - a.matchScore)
          .slice(0, 3);
        return {
          id: t.id,
          tanggal: String(t.tanggal || t.date || t.createdAt || '').slice(0, 10),
          tipe: isIn ? 'MASUK' : 'KELUAR',
          nominal: nom,
          rekening: t.rekening || '1102 Bank BCA',
          keterangan: ket,
          referensiTransaksi: t.referensiTransaksi || '',
          kandidat: ranked,
        };
      });

    res.json({
      success: true,
      data: {
        mutasiBelumCocok: unreconciledTx,
        openInvoices,
        openHutang,
        riwayatRekonsiliasi: rekonLogs.slice(-30).reverse(),
      },
    });
  });

  // POST /api/rekonsiliasi/cocokkan (Cocokkan 1 mutasi bank ke 1 invoice/hutang + guard 409 duplikasi referensiBank)
  router.post('/cocokkan', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const {
      transactionId = '',
      targetType = 'INVOICE',
      targetId = '',
      referensiBank = '',
      nominal,
    } = req.body || {};

    const cleanRef = String(referensiBank || '').trim();
    if (!cleanRef) {
      return res.status(400).json({ success: false, error: 'Nomor referensi mutasi bank (referensiBank) wajib diisi.' });
    }
    if (!transactionId || !targetId) {
      return res.status(400).json({ success: false, error: 'transactionId dan targetId wajib diisi.' });
    }

    const existingLogs = _dbAll('rekonsiliasi');
    const dup = existingLogs.find((r) => String(r.referensiBank || '').toLowerCase() === cleanRef.toLowerCase());
    if (dup) {
      return res.status(409).json({
        success: false,
        error: `Referensi bank "${cleanRef}" sudah pernah direkonsiliasi pada dokumen ${dup.targetId}.`,
      });
    }

    const tx = _dbGet('transactions', String(transactionId));
    if (!tx) {
      return res.status(404).json({ success: false, error: 'Transaksi mutasi kas/bank tidak ditemukan.' });
    }

    const nomMatch = Math.max(0, Number(nominal ?? tx.nominal ?? tx.amount ?? 0));
    if (nomMatch <= 0) {
      return res.status(400).json({ success: false, error: 'Nominal rekonsiliasi harus lebih dari 0.' });
    }

    const tp = String(targetType || 'INVOICE').toUpperCase();
    let updatedDoc = null;
    if (tp === 'INVOICE') {
      const inv = _dbGet('invoices', String(targetId));
      if (!inv) return res.status(404).json({ success: false, error: 'Invoice target tidak ditemukan.' });
      const total = Number(inv.totalAmount ?? inv.totalTagihan ?? inv.grandTotal ?? 0);
      const bayarBaru = Math.min(total, Number(inv.jumlahBayar ?? inv.dpMasuk ?? 0) + nomMatch);
      const sisaBaru = Math.max(0, total - bayarBaru);
      updatedDoc = {
        ...inv,
        jumlahBayar: bayarBaru,
        sisaTagihan: sisaBaru,
        status: sisaBaru <= 0 ? 'lunas' : 'dp',
        updatedAt: new Date().toISOString(),
      };
      _dbUpsert('invoices', updatedDoc.id, updatedDoc);
    } else if (tp === 'HUTANG') {
      const htg = _dbGet('hutangPiutang', String(targetId));
      if (!htg) return res.status(404).json({ success: false, error: 'Hutang supplier target tidak ditemukan.' });
      const total = Number(htg.total ?? htg.totalNilai ?? 0);
      const bayarBaru = Math.min(total, Number(htg.sudahBayar || 0) + nomMatch);
      const sisaBaru = Math.max(0, total - bayarBaru);
      updatedDoc = {
        ...htg,
        sudahBayar: bayarBaru,
        sisa: sisaBaru,
        status: sisaBaru <= 0 ? 'Done' : 'Belum Lunas',
        updatedAt: new Date().toISOString(),
      };
      _dbUpsert('hutangPiutang', updatedDoc.id, updatedDoc);
    }

    const updatedTx = {
      ...tx,
      reconciled: true,
      reconciledTargetType: tp,
      reconciledTargetId: String(targetId),
      referensiTransaksi: cleanRef,
      reconciledAt: new Date().toISOString(),
    };
    _dbUpsert('transactions', updatedTx.id, updatedTx);

    const logEntry = {
      id: `REK-${Date.now()}`,
      transactionId: String(transactionId),
      targetType: tp,
      targetId: String(targetId),
      referensiBank: cleanRef,
      nominal: nomMatch,
      oleh: req.user?.email || 'admin',
      createdAt: new Date().toISOString(),
    };
    _dbUpsert('rekonsiliasi', logEntry.id, logEntry);
    _audit(req.user?.email, 'RECONCILE_BANK', `Cocokkan ${cleanRef} (Rp ${nomMatch.toLocaleString('id-ID')}) -> ${tp} ${targetId}`);

    res.json({ success: true, data: { log: logEntry, transaction: updatedTx, target: updatedDoc } });
  });

  // POST /api/rekonsiliasi/unreconcile — batal pasang mutasi bank yang keliru direkonsiliasi
  router.post('/unreconcile', roleGuard('owner', 'admin'), async (req, res) => {
    await pastikanDeps();
    const { transactionId, alasan = '' } = req.body || {};
    if (!transactionId) {
      return res.status(400).json({ success: false, error: 'transactionId wajib diisi.' });
    }
    const tx = _dbGet('transactions', String(transactionId));
    if (!tx) {
      return res.status(404).json({ success: false, error: 'Transaksi mutasi tidak ditemukan.' });
    }
    if (!tx.reconciled) {
      return res.status(409).json({ success: false, error: 'Transaksi ini belum direkonsiliasi.' });
    }
    const tgl = String(tx.tanggal || '').slice(0, 10);
    const locked = isDateInLockedPeriod(tgl);
    if (locked && req.userRole !== 'owner') {
      return res.status(409).json({
        success: false,
        code: 'PERIOD_LOCKED',
        error: `Periode ${locked.label || locked.dari} sudah dikunci.`,
      });
    }

    const prevTarget = `${tx.reconciledType || 'TARGET'} ${tx.reconciledTargetId || '-'}`;
    const updatedTx = {
      ...tx,
      reconciled: false,
      reconciledType: null,
      reconciledTargetId: null,
      reconciledAt: null,
      unreconciledAt: new Date().toISOString(),
      unreconciledBy: req.user?.email || 'admin',
      unreconcileReason: String(alasan || '').trim(),
    };
    _dbUpsert('transactions', updatedTx.id, updatedTx);

    for (const log of _dbAll('rekonsiliasi')) {
      if (String(log.transactionId) === String(transactionId) && !log.unreconciledAt) {
        _dbUpsert('rekonsiliasi', log.id, {
          ...log,
          unreconciledAt: updatedTx.unreconciledAt,
          unreconciledBy: updatedTx.unreconciledBy,
          unreconcileReason: updatedTx.unreconcileReason,
        });
      }
    }
    _audit(
      req.user?.email,
      'UNRECONCILE_BANK',
      `Batal pasang ${tx.referensiTransaksi || tx.id} dari ${prevTarget}${updatedTx.unreconcileReason ? ` (${updatedTx.unreconcileReason})` : ''}`
    );
    return res.json({ success: true, data: { transaction: updatedTx } });
  });

  // GET /api/rekonsiliasi/ppn-summary (CoreTax Pajak PPN Keluaran vs PPN Masukan)
  router.get('/ppn-summary', async (req, res) => {
    await pastikanDeps();
    const periode = String(req.query?.periode || '');
    const invoices = _dbAll('invoices').filter((inv) => !inv?.isVoid && inv.statusPesanan !== 'Batal' && String(inv.status || '').toLowerCase() !== 'void');
    const hutangList = _dbAll('hutangPiutang').filter((h) => !h?.isVoid && String(h.status || '').toLowerCase() !== 'void');

    const matchPeriode = (tgl) => (!periode ? true : String(tgl || '').startsWith(periode));

    const rowsKeluaran = [];
    let totalDppKeluaran = 0;
    let totalPpnKeluaran = 0;
    for (const inv of invoices) {
      const tgl = String(inv.tanggal || inv.createdAt || '').slice(0, 10);
      if (!matchPeriode(tgl)) continue;
      const dpp = Number(inv.dpp ?? inv.subTotal ?? inv.totalAmount ?? inv.totalTagihan ?? 0);
      const ppnPct = Number(inv.ppnPct ?? 0);
      const ppn = Number(inv.ppnNominal ?? (ppnPct > 0 ? Math.round((dpp * ppnPct) / 100) : 0));
      const isPkp = Boolean(inv.pkp || ppn > 0);
      totalDppKeluaran += dpp;
      totalPpnKeluaran += ppn;
      rowsKeluaran.push({
        jenis: 'PPN KELUARAN',
        tanggal: tgl,
        nomorDokumen: inv.nomorInvoice || inv.id,
        lawanTransaksi: inv.customerName || 'Customer',
        npwp: inv.customerNpwp || '-',
        statusPajak: isPkp ? 'PKP 11%' : 'Non-PKP 0%',
        dpp,
        ppn,
      });
    }

    const rowsMasukan = [];
    let totalDppMasukan = 0;
    let totalPpnMasukan = 0;
    for (const h of hutangList) {
      const tgl = String(h.tanggal || h.createdAt || '').slice(0, 10);
      if (!matchPeriode(tgl)) continue;
      const ppn = Number(h.ppnMasukan ?? (h.pkp ? Math.round(Number(h.total || 0) * 11 / 111) : 0));
      const dpp = Math.max(0, Number(h.total || 0) - ppn);
      totalDppMasukan += dpp;
      totalPpnMasukan += ppn;
      rowsMasukan.push({
        jenis: 'PPN MASUKAN',
        tanggal: tgl,
        nomorDokumen: h.nomorRef || h.id,
        lawanTransaksi: h.pihak || h.supplier || 'Supplier',
        npwp: h.supplierNpwp || '-',
        statusPajak: ppn > 0 ? 'PKP 11%' : 'Non-PKP 0%',
        dpp,
        ppn,
      });
    }

    const ppnKurangLebihBayar = totalPpnKeluaran - totalPpnMasukan;
    res.json({
      success: true,
      data: {
        periode: periode || 'SEMUA',
        totalDppKeluaran,
        totalPpnKeluaran,
        totalDppMasukan,
        totalPpnMasukan,
        ppnKurangLebihBayar,
        statusSpt: ppnKurangLebihBayar > 0 ? 'KURANG_BAYAR' : ppnKurangLebihBayar < 0 ? 'LEBIH_BAYAR' : 'NIHIL',
        rows: [...rowsKeluaran, ...rowsMasukan].sort((a, b) => String(b.tanggal).localeCompare(String(a.tanggal))),
      },
    });
  });

  return router;
}

export default buatRouterRekonsiliasi();
