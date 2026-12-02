import express from 'express';
import { dbAll } from '../db/sqlite.js';
import { reverseEntriesByRef } from '../utils/doubleEntry.js';
import PDFDocument from 'pdfkit';
import {
  pgBacaSuratJalanStaging,
  pgDaftarSuratJalanStaging,
  pgKonfirmasiTerimaSuratJalan,
} from '../db/postgres.js';
import { 
  readJSON, 
  writeJSON, 
  DATA_PATHS, 
  generateSuratJalanNumber, 
  formatTanggalPendek, 
  addAuditLog, 
  addNotification 
} from '../utils/dataHelpers.js';

const router = express.Router();

function sjNormKey(v) {
  return String(v || '').trim().toLowerCase();
}
function sjItemKey(it) {
  return sjNormKey(it?.productId || it?.kode || it?.sku || it?.keterangan || it?.name);
}
function isSjSablonItem(it) {
  const ps = sjNormKey(it?.printSablon);
  return Boolean(ps && !['tidak', 'no', 'polos', 'none', '0', 'false'].includes(ps));
}
function deductSuratJalanStockOnce(sj) {
  if (sj.stockDeducted) return false;
  const invoices = readJSON(DATA_PATHS.invoices);
  const invIdx = invoices.findIndex((i) =>
    (sj.invoiceId && (i.id === sj.invoiceId || i.nomorInvoice === sj.invoiceId)) ||
    (sj.nomorInvoice && i.nomorInvoice === sj.nomorInvoice)
  );
  const linkedInv = invIdx !== -1 ? invoices[invIdx] : null;
  if (linkedInv && linkedInv.stockDeducted) {
    sj.stockDeducted = false;
    sj.stockDeductionSkippedReason = 'ALREADY_DEDUCTED_BY_INVOICE_OR_WO';
    return false;
  }

  const products = readJSON(DATA_PATHS.products);
  const workOrders = dbAll('workOrders') || [];
  const linkedWos = linkedInv
    ? workOrders.filter((w) => w.invoiceId === linkedInv.id || w.invoiceId === linkedInv.nomorInvoice)
    : [];
  const deductedSet = new Set((linkedInv?.deductedItemKeys || []).map(sjNormKey));
  let anyDeducted = false;
  let deferredSablon = false;

  for (const item of sj.items || []) {
    const k = sjItemKey(item);
    if (k && deductedSet.has(k)) continue;
    if (linkedInv) {
      const invItem = (linkedInv.items || []).find((ii) => sjItemKey(ii) === k || (item.kode && sjNormKey(ii.kode || ii.sku) === sjNormKey(item.kode)));
      const matchesWo = linkedWos.some((w) =>
        sjNormKey(w.skuBahan) === sjNormKey(item.kode || item.sku) ||
        sjNormKey(w.skuHasil) === sjNormKey(item.kode || item.sku) ||
        sjNormKey(w.namaHasil) === sjNormKey(item.keterangan || item.name)
      );
      if (isSjSablonItem(item) || (invItem && isSjSablonItem(invItem)) || matchesWo) {
        deferredSablon = true;
        continue;
      }
    }
    const pIdx = products.findIndex((p) =>
      p.id === item.productId ||
      (item.kode && sjNormKey(p.sku || p.kodeBarang) === sjNormKey(item.kode)) ||
      sjNormKey(p.name || p.namaBarang) === sjNormKey(item.keterangan)
    );
    if (pIdx !== -1) {
      products[pIdx].stock = Math.max(0, Number(products[pIdx].stock || 0) - Number(item.qty || 1));
      if (k) deductedSet.add(k);
      anyDeducted = true;
    }
  }

  if (anyDeducted) {
    writeJSON(DATA_PATHS.products, products);
    sj.stockDeducted = true;
  } else if (linkedInv) {
    sj.stockDeducted = false;
    sj.stockDeductionSkippedReason = 'ALREADY_DEDUCTED_BY_INVOICE_OR_WO';
  }

  if (linkedInv) {
    linkedInv.deductedItemKeys = Array.from(deductedSet);
    if (!deferredSablon || linkedInv.woStockDeducted) {
      linkedInv.stockDeducted = true;
    }
    invoices[invIdx] = linkedInv;
    writeJSON(DATA_PATHS.invoices, invoices);
  }
  return anyDeducted;
}


function khususStagingSuratJalan(req, res, next) {
  if (process.env.NODE_ENV === 'production' || process.env.INDOPACK_ATOMIC_PAYMENT_STAGING !== '1') {
    return res.sendStatus(404);
  }
  if (!req.user?.uid || !req.user.email) return res.sendStatus(401);
  return next();
}

router.get('/:id/terima-staging', khususStagingSuratJalan, async (req, res, next) => {
  try {
    const data = await pgBacaSuratJalanStaging(req.params.id);
    return data ? res.json({ success: true, data }) : res.sendStatus(404);
  } catch (error) {
    if ([400, 404, 409, 503].includes(error.status)) {
      return res.status(error.status).json({ success: false, error: error.message });
    }
    return next(error);
  }
});

router.post('/:id/terima-staging', khususStagingSuratJalan, async (req, res, next) => {
  const { namaPenerima, buktiFotoPath, isCodPaid = false, tanggal } = req.body ?? {};
  if (isCodPaid && !['owner', 'admin'].includes(req.userRole)) {
    return res.status(403).json({
      success: false,
      error: "Akses ditolak. Pelunasan COD memerlukan peran 'owner' atau 'admin'.",
    });
  }
  try {
    const data = await pgKonfirmasiTerimaSuratJalan({
      suratJalanId: req.params.id,
      namaPenerima,
      buktiFotoPath,
      isCodPaid: Boolean(isCodPaid),
      tanggal: String(tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10),
      oleh: req.user?.email,
    });
    return res.json({ success: true, data });
  } catch (error) {
    if ([400, 404, 409, 503].includes(error.status)) {
      return res.status(error.status).json({ success: false, error: error.message });
    }
    return next(error);
  }
});

// GET /api/surat-jalan (List, filter by search, customerId, invoiceId, status)
router.get('/', async (req, res, next) => {
  const { search, customerId, invoiceId, status, includeVoid } = req.query;
  let list;
  if (process.env.NODE_ENV !== 'production' && process.env.INDOPACK_ATOMIC_PAYMENT_STAGING === '1') {
    try {
      list = await pgDaftarSuratJalanStaging();
    } catch (error) {
      return next(error);
    }
  } else {
    list = readJSON(DATA_PATHS.suratJalan);
  }
  if (includeVoid !== '1') {
    list = list.filter((sj) => !sj?.isVoid && sjNormKey(sj?.status) !== 'void');
  }

  if (search) {
    const q = search.toLowerCase();
    list = list.filter(sj => 
      sj.nomorSuratJalan?.toLowerCase().includes(q) ||
      sj.customer?.name?.toLowerCase().includes(q) ||
      sj.customer?.businessName?.toLowerCase().includes(q) ||
      sj.invoiceId?.toLowerCase().includes(q)
    );
  }

  if (customerId) {
    list = list.filter(sj => sj.customerId === customerId);
  }

  if (invoiceId) {
    list = list.filter(sj => sj.invoiceId === invoiceId);
  }

  if (status && status !== 'Semua') {
    list = list.filter(sj => (sj.status || '').toLowerCase() === status.toLowerCase());
  }

  res.json({ success: true, data: list });
});

// GET /api/surat-jalan/:id
router.get('/:id', (req, res) => {
  const list = readJSON(DATA_PATHS.suratJalan);
  const item = list.find(s => s.id === req.params.id || s.nomorSuratJalan === req.params.id);
  if (!item) return res.status(404).json({ success: false, message: 'Surat jalan tidak ditemukan' });
  res.json({ success: true, data: item });
});

// POST /api/surat-jalan (Create Surat Jalan)
router.post('/', (req, res) => {
  const list = readJSON(DATA_PATHS.suratJalan);
  const reqId = String(req.body?.requestId || req.header('x-idempotency-key') || '').trim();
  if (reqId) {
    const dup = list.find((item) => item.requestId === reqId);
    if (dup) return res.json({ success: true, deduplicated: true, data: dup });
  }
  const {
    nomorSuratJalan,
    tanggal,
    invoiceId,
    customerId,
    customer,
    shippingMethod = 'SELF_DELIVERY',
    items = [],
    jamDatang = '',
    jamKeluar = '',
    note = '',
    status = 'draft'
  } = req.body;

  const finalNomor = (nomorSuratJalan && nomorSuratJalan.trim()) ? nomorSuratJalan.trim() : generateSuratJalanNumber();

  // If customer object provided without customerId, save/upsert customer
  let finalCustomerId = customerId;
  if (customer && customer.name) {
    const customers = readJSON(DATA_PATHS.customers);
    let existingCust = customers.find(c => c.id === customerId || (c.name.toLowerCase() === customer.name.toLowerCase() && (!customer.phone || c.phone === customer.phone)));
    if (!existingCust) {
      existingCust = {
        id: `CUST-${Date.now()}`,
        name: customer.name.trim(),
        businessName: (customer.businessName || '').trim(),
        address: (customer.address || '').trim(),
        location: (customer.location || '').trim(),
        phone: (customer.phone || '').trim(),
        email: (customer.email || '').trim(),
        createdAt: new Date().toISOString()
      };
      customers.unshift(existingCust);
      writeJSON(DATA_PATHS.customers, customers);
    }
    finalCustomerId = existingCust.id;
  }

  let resolvedBatchLot = String(req.body?.batchLot || '').trim();
  if (!resolvedBatchLot && (invoiceId || req.body?.workOrderId)) {
    try {
      const wos = dbAll('workOrders') || [];
      const linkedWo = wos.find(
        (w) =>
          (req.body?.workOrderId && w.id === req.body.workOrderId) ||
          (invoiceId && (w.invoiceId === invoiceId || w.nomorInvoice === invoiceId))
      );
      if (linkedWo?.batchLot) resolvedBatchLot = String(linkedWo.batchLot);
    } catch {}
  }

  const newSJ = {
    id: `SJ-${Date.now()}`,
    ...(resolvedBatchLot ? { batchLot: resolvedBatchLot } : {}),
    nomorSuratJalan: finalNomor,
    tanggal: tanggal || new Date().toISOString(),
    invoiceId: invoiceId || null,
    customerId: finalCustomerId || null,
    customer: customer || { name: 'Penerima' },
    shippingMethod: shippingMethod || 'SELF_DELIVERY',
    items: items.map((it, idx) => ({
      no: idx + 1,
      productId: it.productId || null,
      kode: it.kode || it.sku || '',
      keterangan: it.keterangan || it.name || '',
      qty: parseInt(it.qty || it.quantity || 1),
      unit: it.unit || 'Pcs'
    })),
    jamDatang: jamDatang || '',
    jamKeluar: jamKeluar || '',
    note: note || '',
    ...(reqId ? { requestId: reqId } : {}),
    status: status || 'draft', // 'draft' | 'terkirim'
    stockDeducted: false,
    createdAt: new Date().toISOString()
  };

  // Jika langsung 'terkirim', hanya potong stok 1x bila belum dipotong oleh Invoice / Work Order
  if (newSJ.status === 'terkirim') {
    deductSuratJalanStockOnce(newSJ);
  }

  list.unshift(newSJ);
  writeJSON(DATA_PATHS.suratJalan, list);

  addAuditLog('CREATE_SURAT_JALAN', `Membuat Surat Jalan ${newSJ.nomorSuratJalan} untuk ${newSJ.customer.name}`);
  addNotification('🚚 Surat Jalan Diterbitkan', `Surat Jalan ${newSJ.nomorSuratJalan} berhasil dibuat (${newSJ.customer.name})`, 'shipping', '/surat-jalan');

  res.status(201).json({ success: true, data: newSJ });
});

// PUT /api/surat-jalan/:id (Update Surat Jalan)
router.put('/:id', (req, res) => {
  const list = readJSON(DATA_PATHS.suratJalan);
  const idx = list.findIndex(s => s.id === req.params.id || s.nomorSuratJalan === req.params.id);
  if (idx === -1) return res.status(404).json({ success: false, message: 'Surat jalan tidak ditemukan' });

  const existing = list[idx];
  const items = req.body.items !== undefined ? req.body.items : existing.items;

  list[idx] = {
    ...existing,
    ...req.body,
    items: items.map((it, i) => ({
      no: i + 1,
      productId: it.productId || null,
      kode: it.kode || it.sku || '',
      keterangan: it.keterangan || it.name || '',
      qty: parseInt(it.qty || it.quantity || 1),
      unit: it.unit || 'Pcs'
    })),
    updatedAt: new Date().toISOString()
  };

  writeJSON(DATA_PATHS.suratJalan, list);
  addAuditLog('UPDATE_SURAT_JALAN', `Memperbarui Surat Jalan #${list[idx].nomorSuratJalan}`);

  res.json({ success: true, data: list[idx] });
});

// PUT /api/surat-jalan/:id/status (Update Status & Deduct Stock when 'terkirim')
router.put('/:id/status', (req, res) => {
  const list = readJSON(DATA_PATHS.suratJalan);
  const idx = list.findIndex(s => s.id === req.params.id || s.nomorSuratJalan === req.params.id);
  if (idx === -1) return res.status(404).json({ success: false, message: 'Surat jalan tidak ditemukan' });

  const { status } = req.body;
  const sj = list[idx];
  const oldStatus = sj.status;
  sj.status = status;
  sj.updatedAt = new Date().toISOString();

  // Anti-Double-Cut: Surat Jalan TIDAK pernah memotong ulang stok yang sudah dipotong Invoice atau Work Order
  if (status === 'terkirim' && !sj.stockDeducted) {
    const deductedNow = deductSuratJalanStockOnce(sj);
    if (deductedNow) {
      addAuditLog('SURAT_JALAN_STOCK_DEDUCTED', `Stok item bypass dipotong 1x saat kirim Surat Jalan ${sj.nomorSuratJalan}`);
    }
  }

  writeJSON(DATA_PATHS.suratJalan, list);
  addAuditLog('UPDATE_SURAT_JALAN_STATUS', `Status Surat Jalan ${sj.nomorSuratJalan} diubah dari "${oldStatus}" ke "${status}"`);
  addNotification('📦 Surat Jalan Terkirim', `Surat Jalan ${sj.nomorSuratJalan} telah dikonfirmasi terkirim. Stok gudang terpotong.`, 'shipping', '/surat-jalan');

  res.json({ success: true, data: sj });
});

// DELETE /api/surat-jalan/:id (Soft-Delete / Void + Jurnal Pembalik bila ada)
router.delete('/:id', async (req, res, next) => {
  let list = readJSON(DATA_PATHS.suratJalan);
  const idx = list.findIndex(s => s.id === req.params.id || s.nomorSuratJalan === req.params.id);
  if (idx === -1) return res.status(404).json({ success: false, message: 'Surat jalan tidak ditemukan' });

  const target = list[idx];
  try {
    const rev = await reverseEntriesByRef(target.id, {
      tanggal: new Date().toISOString().slice(0, 10),
      keterangan: `Void Surat Jalan ${target.nomorSuratJalan}`,
      user: req.user?.email,
      bypassLock: req.userRole === 'owner',
    });
    if (req.query.hard === '1' && req.userRole === 'owner' && sjNormKey(target.status) === 'draft' && rev.length === 0) {
      list = list.filter(s => s.id !== target.id);
      writeJSON(DATA_PATHS.suratJalan, list);
      addAuditLog('DELETE_SURAT_JALAN', `Menghapus draft Surat Jalan ${target.nomorSuratJalan}`);
      return res.json({ success: true, message: 'Surat jalan draft berhasil dihapus' });
    }
    list[idx] = {
      ...target,
      isVoid: true,
      status: 'Void',
      voidedAt: new Date().toISOString(),
      voidedBy: req.user?.email || 'admin',
    };
    writeJSON(DATA_PATHS.suratJalan, list);
    addAuditLog('VOID_SURAT_JALAN', `Void Surat Jalan ${target.nomorSuratJalan} (+${rev.length} jurnal pembalik)`);
    return res.json({ success: true, message: 'Surat jalan di-void & jurnal dibalik', reversedCount: rev.length, data: list[idx] });
  } catch (err) {
    return next(err);
  }
});

// GET /api/surat-jalan/:id/pdf (Generate Professional Surat Jalan PDF)
router.get('/:id/pdf', (req, res) => {
  const list = readJSON(DATA_PATHS.suratJalan);
  const sj = list.find(s => s.id === req.params.id || s.nomorSuratJalan === req.params.id);
  if (!sj) return res.status(404).json({ success: false, message: 'Surat jalan tidak ditemukan' });

  try {
    const doc = new PDFDocument({ size: 'A4', margin: 40 });

    res.setHeader('Content-Type', 'application/pdf');
    res.setHeader('Content-Disposition', `inline; filename="SuratJalan-${(sj.nomorSuratJalan || sj.id).replace(/\//g, '_')}.pdf"`);

    doc.pipe(res);

    const darkGray = '#1e293b';
    const lightGray = '#64748b';
    const borderGray = '#cbd5e1';

    // 1. Header: Left (Company Name & Sender Address) | Right (SURAT JALAN, Date & No)
    doc.fontSize(18).fillColor('#8E0E24').text('PT IndoPack Lestari', 40, 40, { bold: true });
    doc.fontSize(8.5).fillColor(lightGray).text('Jl. Raya Industri Pergudangan No. 88, Jakarta', 40, 62);
    doc.text('Telp: (021) 555-1234 | Logistik & Pengiriman Gudang', 40, 74);

    doc.fontSize(18).fillColor('#0f172a').text('SURAT JALAN', 320, 40, { align: 'right', bold: true });
    doc.fontSize(9).fillColor(darkGray).text(`Tanggal  : ${formatTanggalPendek(sj.tanggal)}`, 320, 62, { align: 'right' });
    doc.fontSize(9).fillColor(darkGray).text(`No. SJ    : ${sj.nomorSuratJalan || sj.id}`, 320, 74, { align: 'right' });

    doc.moveTo(40, 92).lineTo(555, 92).strokeColor(borderGray).lineWidth(1).stroke();

    // 2. Recipient ("Kepada") & Arrival/Departure Time
    doc.fontSize(9).fillColor(lightGray).text('KEPADA :', 40, 102, { bold: true });
    const custName = sj.customer?.name || 'Penerima';
    const businessName = sj.customer?.businessName ? ` (${sj.customer.businessName})` : '';
    doc.fontSize(10).fillColor('#0f172a').text(`${custName}${businessName}`, 40, 115, { bold: true });
    doc.fontSize(8.5).fillColor(darkGray).text(sj.customer?.address || 'Alamat tujuan pengiriman', 40, 128, { width: 280 });
    if (sj.customer?.phone) {
      doc.text(`Telp/WA: ${sj.customer.phone}`, 40, 142);
    }

    // Right Box: Jam Datang / Jam Keluar
    doc.rect(340, 100, 215, 52).fillAndStroke('#f8fafc', borderGray);
    doc.fontSize(8.5).fillColor(darkGray);
    doc.text(`Jam Datang : ${sj.jamDatang || '....................'}`, 350, 110);
    doc.text(`Jam Keluar  : ${sj.jamKeluar || '....................'}`, 350, 126);
    if (sj.invoiceId) {
      doc.fontSize(7.5).fillColor(lightGray).text(`Ref Invoice : ${sj.invoiceId}`, 350, 140);
    }

    doc.moveTo(40, 162).lineTo(555, 162).strokeColor(borderGray).lineWidth(0.5).stroke();

    // 3. Item Table Header (WITHOUT prices/totals)
    let currentY = 172;
    doc.rect(40, currentY, 515, 20).fill('#f1f5f9');
    doc.fontSize(8.5).fillColor('#1e293b');
    doc.text('NO', 45, currentY + 5, { width: 30, align: 'center', bold: true });
    doc.text('KODE BARANG', 85, currentY + 5, { width: 100, bold: true });
    doc.text('KETERANGAN / NAMA BARANG', 195, currentY + 5, { width: 220, bold: true });
    doc.text('QTY', 425, currentY + 5, { width: 55, align: 'center', bold: true });
    doc.text('UNIT', 490, currentY + 5, { width: 60, align: 'center', bold: true });

    currentY += 24;

    // 4. Item Rows
    const sjItems = Array.isArray(sj.items) ? sj.items : [];
    sjItems.forEach((item, index) => {
      doc.save();
      doc.dash(2, { space: 2 });
      doc.moveTo(40, currentY + 18).lineTo(555, currentY + 18).strokeColor('#e2e8f0').stroke();
      doc.restore();

      const itemQty = parseInt(item.qty || item.quantity || 0);
      const rawName = String(item.keterangan || item.name || item.kode || `Item ${index + 1}`);

      doc.fontSize(8.5).fillColor(darkGray);
      doc.text(String(index + 1), 45, currentY + 3, { width: 30, align: 'center' });
      doc.text(String(item.kode || item.sku || '-'), 85, currentY + 3, { width: 100 });
      doc.text(rawName, 195, currentY + 3, { width: 220, bold: true });
      doc.text(String(itemQty), 425, currentY + 3, { width: 55, align: 'center', bold: true });
      doc.text(String(item.unit || 'Pcs'), 490, currentY + 3, { width: 60, align: 'center' });

      currentY += 20;
    });

    currentY += 12;

    // 5. Note Section
    if (sj.note) {
      doc.fontSize(8).fillColor(lightGray).text('NOTE / CATATAN KHUSUS :', 40, currentY, { bold: true });
      doc.fontSize(8.5).fillColor(darkGray).text(String(sj.note), 40, currentY + 11, { width: 515 });
      currentY += 32;
    }

    // 6. 4 Signature Columns Aligned: "Penerima", "TTD Pengangkut", "Kepala Gudang", "Hormat Kami"
    currentY = Math.max(currentY + 20, 660);
    const colWidth = 115;
    const colGap = 18;
    const startX = 40;

    doc.fontSize(8.5).fillColor(darkGray);
    doc.text('Penerima,', startX, currentY, { align: 'center', width: colWidth });
    doc.text('TTD Pengangkut,', startX + colWidth + colGap, currentY, { align: 'center', width: colWidth });
    doc.text('Kepala Gudang,', startX + (colWidth + colGap) * 2, currentY, { align: 'center', width: colWidth });
    doc.text('Hormat Kami,', startX + (colWidth + colGap) * 3, currentY, { align: 'center', width: colWidth });

    const signBottomY = currentY + 60;
    doc.text('( ........................... )', startX, signBottomY, { align: 'center', width: colWidth });
    doc.text('( ........................... )', startX + colWidth + colGap, signBottomY, { align: 'center', width: colWidth });
    doc.text('( ........................... )', startX + (colWidth + colGap) * 2, signBottomY, { align: 'center', width: colWidth });
    doc.text('( GudangKu )', startX + (colWidth + colGap) * 3, signBottomY, { align: 'center', width: colWidth, bold: true });

    doc.end();
  } catch (err) {
    console.error('Surat Jalan PDF Error:', err);
    if (!res.headersSent) {
      res.status(500).json({ success: false, message: 'Gagal membuat PDF Surat Jalan: ' + err.message });
    }
  }
});

export default router;
