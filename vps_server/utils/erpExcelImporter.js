import { createHash, randomUUID } from 'node:crypto';
import * as XLSX from 'xlsx';
import { dbAll, dbGet, dbUpsert } from '../db/sqlite.js';
import { pgWithAdvisoryLock } from '../db/postgres.js';
import { postJournalEntry } from './doubleEntry.js';
import { appendJournal, appendAuditLog } from './dataHelpers.js';
import { simpanAturanKategori } from './mutasiAgentEngine.js';

const MONTH_MAP = {
  jan: 1, januari: 1, january: 1,
  feb: 2, februari: 2, february: 2,
  mar: 3, maret: 3, march: 3,
  apr: 4, april: 4,
  mei: 5, may: 5,
  jun: 6, juni: 6, june: 6,
  jul: 7, juli: 7, july: 7,
  agu: 8, agustus: 8, aug: 8, august: 8,
  sep: 9, sept: 9, september: 9,
  okt: 10, oktober: 10, oct: 10, october: 10,
  nov: 11, november: 11,
  des: 12, desember: 12, dec: 12, december: 12,
};

function pad2(n) {
  return String(n).padStart(2, '0');
}

export function computeSha256(buffer) {
  return createHash('sha256').update(buffer).digest('hex');
}

export function excelDateToIso(val) {
  if (val === null || val === undefined || val === '') return '';
  if (val instanceof Date && !Number.isNaN(val.getTime())) return val.toISOString().slice(0, 10);
  if (typeof val === 'number' && Number.isFinite(val)) {
    if (val > 20000 && val < 90000) {
      const ms = Date.UTC(1899, 11, 30) + Math.round(val) * 86400000;
      return new Date(ms).toISOString().slice(0, 10);
    }
    return '';
  }
  const s = String(val).trim();
  if (!s) return '';
  if (/^\d{5}(\.\d+)?$/.test(s)) {
    const num = Number(s);
    if (num > 20000 && num < 90000) {
      return new Date(Date.UTC(1899, 11, 30) + Math.round(num) * 86400000).toISOString().slice(0, 10);
    }
  }
  const isoMatch = s.match(/^(\d{4})[-/](\d{1,2})[-/](\d{1,2})/);
  if (isoMatch) return `${isoMatch[1]}-${pad2(isoMatch[2])}-${pad2(isoMatch[3])}`;
  const dmyMatch = s.match(/^(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})$/);
  if (dmyMatch) {
    const day = Number(dmyMatch[1]);
    const month = Number(dmyMatch[2]);
    let year = Number(dmyMatch[3]);
    if (year < 100) year += 2000;
    if (month >= 1 && month <= 12 && day >= 1 && day <= 31) return `${year}-${pad2(month)}-${pad2(day)}`;
  }
  const textMonth = s.match(/^(\d{1,2})\s+([A-Za-z]+)\s+(\d{4})$/);
  if (textMonth) {
    const day = Number(textMonth[1]);
    const m = MONTH_MAP[textMonth[2].toLowerCase()];
    if (m && day >= 1 && day <= 31) return `${textMonth[3]}-${pad2(m)}-${pad2(day)}`;
  }
  return '';
}

export function parseNumberId(val) {
  if (typeof val === 'number') return Number.isFinite(val) ? val : 0;
  const raw = String(val ?? '').trim();
  if (!raw || raw === '-' || raw === '--') return 0;
  const cleaned = raw.replace(/rp/gi, '').replace(/\s+/g, '').replace(/[^0-9.,-]/g, '');
  if (!cleaned || cleaned === '-') return 0;
  if (/^-?\d{1,3}(,\d{3})+(\.\d+)?$/.test(cleaned)) return Number(cleaned.replace(/,/g, '')) || 0;
  if (/^-?\d{1,3}(\.\d{3})+(,\d+)?$/.test(cleaned)) return Number(cleaned.replace(/\./g, '').replace(',', '.')) || 0;
  if (cleaned.includes(',') && !cleaned.includes('.')) {
    const parts = cleaned.split(',');
    if (parts[parts.length - 1].length === 3) return Number(cleaned.replace(/,/g, '')) || 0;
    return Number(cleaned.replace(',', '.')) || 0;
  }
  return Number(cleaned.replace(/,/g, '')) || 0;
}

function normHeader(v) {
  return String(v ?? '').trim().toLowerCase().replace(/\s+/g, ' ');
}

function findColIdx(headerCells, patterns) {
  for (const pat of patterns) {
    const idx = headerCells.findIndex((h) => h && pat(h));
    if (idx !== -1) return idx;
  }
  return -1;
}

function slugToken(str) {
  return String(str || '')
    .toUpperCase()
    .replace(/[^A-Z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
}

function toMatrix(sheet) {
  return XLSX.utils.sheet_to_json(sheet, { header: 1, defval: '' });
}

export function detectIndoPackExcelKind(workbook) {
  const names = (workbook?.SheetNames || []).map((n) => String(n).trim().toLowerCase());
  const hasCashflow = names.some((n) => n === 'cashflow' || n === 'cash flow');
  const hasPiutang = names.some((n) => n === 'piutang' || n.includes('piutang'));
  const hasHutang = names.some((n) => n === 'hutang' || n.includes('hutang'));
  if (hasCashflow && (hasPiutang || hasHutang)) return 'PEMBUKUAN_XLSX';

  const hasStockSheet = names.some(
    (n) => n.startsWith('stock harian') || n.startsWith('stok harian') || n.includes('dashboard stock') || n.includes('dashboard stok')
  );
  if (hasStockSheet) return 'STOCK_XLSX';

  return 'UNKNOWN';
}

export function parseStockWorkbookServer(workbook) {
  if (!workbook?.SheetNames?.length) return { sheetName: '', items: [], totalPcs: 0, totalValue: 0 };
  const orderedNames = [...workbook.SheetNames].sort((a, b) => {
    const score = (name) => {
      const n = name.trim().toLowerCase();
      if (n === 'stock harian' || n.startsWith('stock harian')) return 0;
      if (n.includes('dashboard stock') || n.includes('dashboard stok')) return 1;
      if (n.includes('stok') || n.includes('stock')) return 2;
      return 3;
    };
    return score(a) - score(b);
  });

  let chosenName = '';
  let rows = [];
  let headerRowIdx = -1;
  let cols = null;
  for (const name of orderedNames) {
    const matrix = toMatrix(workbook.Sheets[name]);
    for (let r = 0; r < Math.min(25, matrix.length); r++) {
      const hdr = (matrix[r] || []).map(normHeader);
      const itemCol = findColIdx(hdr, [
        (h) => h === 'item' || h === 'nama barang' || h === 'namabarang',
        (h) => h.includes('nama') || h.includes('produk'),
      ]);
      const catOrCodeCol = findColIdx(hdr, [
        (h) => h === 'kategori' || h === 'category',
        (h) => h === 'kode' || h === 'kode barang' || h === 'sku',
      ]);
      const stockCol = findColIdx(hdr, [
        (h) => h.includes('sisa stock') || h.includes('sisa stok'),
        (h) => h.includes('stock awal') || h.includes('stok awal') || h === 'stok' || h === 'stock' || h === 'qty',
      ]);
      if (itemCol !== -1 && (catOrCodeCol !== -1 || stockCol !== -1)) {
        chosenName = name;
        rows = matrix;
        headerRowIdx = r;
        cols = {
          no: findColIdx(hdr, [(h) => h === 'no' || h === 'nomor']),
          category: findColIdx(hdr, [(h) => h === 'kategori' || h === 'category' || h.includes('material')]),
          kode: findColIdx(hdr, [(h) => h === 'kode' || h === 'kode barang' || h === 'sku' || h === 'code']),
          item: itemCol,
          dus: findColIdx(hdr, [(h) => h.includes('jumlah dus') || h === 'dus']),
          isi: findColIdx(hdr, [(h) => h.includes('isi per dus') || h.includes('isi/dus')]),
          minStock: findColIdx(hdr, [(h) => h.includes('minimum') || h.includes('min stock') || h.includes('min stok')]),
          sisaStock: findColIdx(hdr, [(h) => h.includes('sisa stock') || h.includes('sisa stok') || h.includes('stock terkini')]),
          stockAwal: findColIdx(hdr, [(h) => h.includes('stock awal') || h.includes('stok awal') || h === 'stok' || h === 'stock' || h === 'qty']),
          hargaPcs: findColIdx(hdr, [(h) => h.includes('harga per pcs') || h.includes('harga/pcs') || h.includes('hpp') || h.includes('harga beli') || h === 'harga']),
        };
        break;
      }
    }
    if (cols) break;
  }
  if (!cols) return { sheetName: '', items: [], totalPcs: 0, totalValue: 0 };

  const seenSkus = new Map();
  const items = [];
  for (let r = headerRowIdx + 1; r < rows.length; r++) {
    const row = rows[r] || [];
    const itemRaw = String(row[cols.item] ?? '').trim();
    if (!itemRaw || /^(total|grand total|subtotal|item|sekarang|qty)$/i.test(itemRaw)) continue;
    const categoryRaw = cols.category !== -1 ? String(row[cols.category] ?? '').trim() : 'CUP PP';
    const kodeRaw = cols.kode !== -1 ? String(row[cols.kode] ?? '').trim() : '';
    const noRaw = cols.no !== -1 ? String(row[cols.no] ?? '').trim() : '';
    if (/per tgl/i.test(itemRaw) || (!categoryRaw && !kodeRaw && !noRaw && parseNumberId(row[cols.stockAwal]) <= 0 && parseNumberId(row[cols.hargaPcs]) <= 0)) {
      continue;
    }

    const dusVal = cols.dus !== -1 ? parseNumberId(row[cols.dus]) : 0;
    const isiValRaw = cols.isi !== -1 ? parseNumberId(row[cols.isi]) : 1000;
    const isiPerDus = isiValRaw > 0 ? Math.round(isiValRaw) : 1000;
    const hasSisaCell = cols.sisaStock !== -1 && String(row[cols.sisaStock] ?? '').trim() !== '';
    const hasAwalCell = cols.stockAwal !== -1 && String(row[cols.stockAwal] ?? '').trim() !== '';
    let stockPcs = 0;
    if (hasSisaCell) stockPcs = Math.max(0, Math.round(parseNumberId(row[cols.sisaStock])));
    else if (hasAwalCell) stockPcs = Math.max(0, Math.round(parseNumberId(row[cols.stockAwal])));
    else if (dusVal > 0) stockPcs = Math.round(dusVal * isiPerDus);

    const minStockRaw = cols.minStock !== -1 ? parseNumberId(row[cols.minStock]) : 1000;
    const minStock = minStockRaw > 0 ? Math.round(minStockRaw) : 1000;
    const costPrice = cols.hargaPcs !== -1 ? Math.max(0, Math.round(parseNumberId(row[cols.hargaPcs]))) : 0;
    const price = costPrice > 0 ? Math.round(costPrice * 1.35) : 0;

    const cleanKode = kodeRaw && kodeRaw !== '-' ? kodeRaw : '';
    const baseSku = [slugToken(categoryRaw || 'CUP'), slugToken(cleanKode), slugToken(itemRaw)].filter(Boolean).join('-');
    const dupCount = (seenSkus.get(baseSku) || 0) + 1;
    seenSkus.set(baseSku, dupCount);
    const sku = dupCount > 1 ? `${baseSku}-${dupCount}` : baseSku;
    const isLid = /\b(lid|tutup|cap)\b/i.test(`${categoryRaw} ${itemRaw}`);
    const ozMatch = itemRaw.match(/(\d+(?:[.,]\d+)?\s*(?:oz|ml))/i);

    items.push({
      sku,
      kode: cleanKode,
      category: categoryRaw || 'CUP PP',
      kategori: categoryRaw || 'CUP PP',
      name: `${categoryRaw || 'CUP'} ${cleanKode ? `${cleanKode} ` : ''}- ${itemRaw}`.replace(/\s+/g, ' ').trim(),
      size: ozMatch ? ozMatch[1] : '-',
      itemType: isLid ? 'lid' : 'body',
      jumlahDus: dusVal,
      isiPerDus,
      minStock,
      stock: stockPcs,
      costPrice,
      hpp: costPrice,
      hargaBeli: costPrice,
      price,
      nilaiStok: stockPcs * costPrice,
    });
  }

  return {
    sheetName: chosenName,
    items,
    totalPcs: items.reduce((s, it) => s + it.stock, 0),
    totalValue: items.reduce((s, it) => s + it.nilaiStok, 0),
  };
}

export function parsePembukuanWorkbookServer(workbook) {
  if (!workbook?.SheetNames?.length) {
    return {
      sheetsFound: [],
      cashflow: { sheetName: '', rows: [], totalMasuk: 0, totalKeluar: 0 },
      openingAccounts: [],
      piutang: { sheetName: '', customers: [], openInvoices: [], totalSisaPiutang: 0 },
      hutang: { sheetName: '', suppliers: [], openHutang: [], totalSisaHutang: 0 },
    };
  }

  // 1. CASHFLOW
  const cfPriority = [...workbook.SheetNames].sort((a, b) => {
    const score = (n) => {
      const s = n.trim().toLowerCase();
      if (s === 'cashflow' || s === 'cash flow') return 0;
      if (MONTH_MAP[s.replace(/[^a-z]/g, '')]) return 1;
      if (s.includes('mutasi') || s.includes('rekening')) return 2;
      return 3;
    };
    return score(a) - score(b);
  });

  let cfName = '';
  let cfMatrix = [];
  let cfHdrIdx = -1;
  let cfCols = null;
  for (const name of cfPriority) {
    const m = toMatrix(workbook.Sheets[name]);
    for (let r = 0; r < Math.min(25, m.length); r++) {
      const hdr = (m[r] || []).map(normHeader);
      const tglCol = findColIdx(hdr, [(h) => h === 'tanggal' || h === 'tgl' || h === 'date' || h.includes('tanggal')]);
      const ketCol = findColIdx(hdr, [
        (h) => h === 'keterangan' || h === 'item' || h === 'uraian',
        (h) => h.includes('ket') || h.includes('desc') || h.includes('berita'),
      ]);
      const debCol = findColIdx(hdr, [(h) => h.startsWith('debet') || h.startsWith('debit') || h === 'db']);
      const kredCol = findColIdx(hdr, [(h) => h.startsWith('kredit') || h.startsWith('credit') || h === 'cr']);
      const masukCol = findColIdx(hdr, [(h) => h === 'masuk' || h.includes('uang masuk')]);
      const keluarCol = findColIdx(hdr, [(h) => h === 'keluar' || h.includes('uang keluar')]);
      if (ketCol !== -1 && (debCol !== -1 || kredCol !== -1 || masukCol !== -1 || keluarCol !== -1)) {
        cfName = name;
        cfMatrix = m;
        cfHdrIdx = r;
        cfCols = {
          tgl: tglCol,
          kat: findColIdx(hdr, [(h) => h === 'kategori' || h === 'category']),
          ket: ketCol,
          deb: debCol,
          kred: kredCol,
          masuk: masukCol,
          keluar: keluarCol,
          saldo: findColIdx(hdr, [(h) => h === 'saldo' || h === 'total' || h === 'balance']),
        };
        break;
      }
    }
    if (cfCols) break;
  }

  const cfRows = [];
  if (cfCols) {
    let bukuKasVotes = 0;
    let bankVotes = 0;
    if (cfCols.saldo !== -1 && cfCols.deb !== -1 && cfCols.kred !== -1) {
      let prevSaldo = null;
      for (let r = cfHdrIdx + 1; r < Math.min(cfMatrix.length, cfHdrIdx + 40); r++) {
        const row = cfMatrix[r] || [];
        const sal = parseNumberId(row[cfCols.saldo]);
        const deb = parseNumberId(row[cfCols.deb]);
        const kred = parseNumberId(row[cfCols.kred]);
        if (String(row[cfCols.saldo] ?? '').trim() === '') continue;
        if (prevSaldo !== null && (deb > 0 || kred > 0)) {
          if (Math.abs((prevSaldo + deb - kred) - sal) <= 1) bukuKasVotes++;
          if (Math.abs((prevSaldo + kred - deb) - sal) <= 1) bankVotes++;
        }
        prevSaldo = sal;
      }
    }
    const isBukuKas =
      bukuKasVotes > bankVotes ||
      (bukuKasVotes === bankVotes && (cfCols.kat !== -1 || /cash\s*flow/i.test(cfName)));

    for (let r = cfHdrIdx + 1; r < cfMatrix.length; r++) {
      const row = cfMatrix[r] || [];
      const tglRaw = cfCols.tgl !== -1 ? row[cfCols.tgl] : '';
      const isoDate = excelDateToIso(tglRaw);
      const katRaw = cfCols.kat !== -1 ? String(row[cfCols.kat] ?? '').trim().replace(/\s+/g, ' ') : '';
      const ketRaw = String(row[cfCols.ket] ?? '').trim().replace(/\s+/g, ' ');
      if (!isoDate && !katRaw && /^(total|grand total|jumlah total)\s*$/i.test(ketRaw)) break;
      if (!isoDate && /^note\s*:?$/i.test(String(tglRaw ?? '').trim())) break;
      if ((!ketRaw && !katRaw) || (cfCols.tgl !== -1 && !isoDate)) continue;

      let masuk = 0;
      let keluar = 0;
      if (cfCols.masuk !== -1 || cfCols.keluar !== -1) {
        masuk = cfCols.masuk !== -1 ? parseNumberId(row[cfCols.masuk]) : 0;
        keluar = cfCols.keluar !== -1 ? parseNumberId(row[cfCols.keluar]) : 0;
      } else {
        const deb = cfCols.deb !== -1 ? parseNumberId(row[cfCols.deb]) : 0;
        const kred = cfCols.kred !== -1 ? parseNumberId(row[cfCols.kred]) : 0;
        if (isBukuKas) {
          masuk = deb;
          keluar = kred;
        } else {
          masuk = kred;
          keluar = deb;
        }
      }
      if (masuk === 0 && keluar === 0) continue;
      cfRows.push({
        tanggal: isoDate || new Date().toISOString().slice(0, 10),
        kategori: katRaw || (masuk > 0 ? 'PEMASUKAN USAHA' : 'BIAYA OPERASIONAL'),
        keterangan: ketRaw || katRaw || '-',
        debet: masuk,
        kredit: keluar,
      });
    }
  }

  // 2. PIUTANG & CUSTOMER
  const piutSheetName = workbook.SheetNames.find((n) => n.trim().toLowerCase().includes('piutang'));
  const custMap = new Map();
  const openInvoices = [];
  if (piutSheetName) {
    const matrix = toMatrix(workbook.Sheets[piutSheetName]);
    let hdrIdx = -1;
    let pCols = null;
    for (let r = 0; r < Math.min(25, matrix.length); r++) {
      const hdr = (matrix[r] || []).map(normHeader);
      const custCol = findColIdx(hdr, [(h) => h === 'customer' || h.includes('pelanggan') || h.includes('pembeli')]);
      const sisaCol = findColIdx(hdr, [(h) => h.includes('sisa piutang') || h === 'sisa' || h.includes('sisa tagihan')]);
      if (custCol !== -1 && sisaCol !== -1) {
        hdrIdx = r;
        pCols = {
          tgl: findColIdx(hdr, [(h) => h === 'tanggal' || h === 'tgl']),
          cust: custCol,
          noInv: findColIdx(hdr, [(h) => h.includes('no.invoice') || h.includes('no invoice') || h === 'invoice']),
          noPo: findColIdx(hdr, [(h) => h.includes('no po') || h === 'po']),
          total: findColIdx(hdr, [(h) => h.includes('total tagihan') || h === 'total']),
          sudahBayar: findColIdx(hdr, [(h) => h.includes('sudah bayar') || h.includes('dibayar')]),
          sisa: sisaCol,
          jatuhTempo: findColIdx(hdr, [(h) => h.includes('jatuh tempo') || h === 'tempo']),
          rekening: findColIdx(hdr, [(h) => h.includes('nama rekening') || h.includes('rekening')]),
        };
        break;
      }
    }
    if (pCols) {
      let idxCount = 0;
      for (let r = hdrIdx + 1; r < matrix.length; r++) {
        const row = matrix[r] || [];
        const custName = String(row[pCols.cust] ?? '').trim().replace(/\s+/g, ' ');
        const noInv = pCols.noInv !== -1 ? String(row[pCols.noInv] ?? '').trim() : '';
        if (!custName && !noInv) continue;
        if (/^(total|grand total|subtotal)$/i.test(custName) || /^(total|grand total)$/i.test(noInv)) break;
        idxCount += 1;
        const custKey = custName.toLowerCase();
        const custId = `CUST-${slugToken(custName) || idxCount}`;
        if (custName && !custMap.has(custKey)) {
          custMap.set(custKey, {
            id: custId,
            name: custName,
            namaCustomer: custName,
            terminDefault: 'dp',
            batasKredit: 0,
            bolehTanpaDp: false,
          });
        }
        const totalTag = pCols.total !== -1 ? Math.round(parseNumberId(row[pCols.total])) : 0;
        const sudahBayar = pCols.sudahBayar !== -1 ? Math.round(parseNumberId(row[pCols.sudahBayar])) : 0;
        const sisa = Math.round(parseNumberId(row[pCols.sisa]));
        if (sisa > 0) {
          const invId = noInv ? noInv.replace(/[/\\#?]+/g, '-') : `INV-OPEN-${r + 1}`;
          const invTotal = totalTag || sudahBayar + sisa;
          openInvoices.push({
            id: invId,
            nomorInvoice: noInv || invId,
            tanggal: excelDateToIso(pCols.tgl !== -1 ? row[pCols.tgl] : '') || new Date().toISOString().slice(0, 10),
            customerId: custId,
            customerName: custName,
            noPo: pCols.noPo !== -1 ? String(row[pCols.noPo] ?? '').trim() : '',
            items: [
              {
                id: `${invId}-OPEN-AR`,
                sku: 'SALDO-AWAL-PIUTANG',
                kode: 'SALDO-AWAL-PIUTANG',
                name: `Saldo Awal Piutang${noInv ? ` (${noInv})` : ''}`,
                keterangan: `Saldo Awal Piutang${noInv ? ` (${noInv})` : ''}`,
                qty: 1,
                quantity: 1,
                unit: 'Paket',
                price: invTotal,
                subtotal: invTotal,
                bypassProduksi: true,
                routingProduksi: 'SIAP_KIRIM',
              },
            ],
            totalAmount: invTotal,
            totalAkhir: invTotal,
            downPayment: sudahBayar,
            dpAmount: sudahBayar,
            jumlahBayar: sudahBayar,
            sisaTagihan: sisa,
            remainingAmount: sisa,
            dueDate: pCols.jatuhTempo !== -1 ? excelDateToIso(row[pCols.jatuhTempo]) : '',
            statusPesanan: 'Menunggu Pelunasan',
            status: sudahBayar > 0 ? 'partial' : 'unpaid',
            namaRekening: pCols.rekening !== -1 ? String(row[pCols.rekening] ?? '').trim() : '',
            skipStockDeduction: true,
            stockDeducted: true,
            source: 'Impor Pembukaan Piutang',
          });
        }
      }
    }
  }

  // 3. HUTANG & SUPPLIER
  const hutSheetName = workbook.SheetNames.find((n) => n.trim().toLowerCase().includes('hutang'));
  const supMap = new Map();
  const openHutang = [];
  if (hutSheetName) {
    const matrix = toMatrix(workbook.Sheets[hutSheetName]);
    let hdrIdx = -1;
    let hCols = null;
    for (let r = 0; r < Math.min(25, matrix.length); r++) {
      const hdr = (matrix[r] || []).map(normHeader);
      const supCol = findColIdx(hdr, [(h) => h === 'supplier' || h.includes('pemasok') || h.includes('vendor')]);
      const sisaCol = findColIdx(hdr, [(h) => h.includes('sisa hutang') || h === 'sisa' || h.includes('sisa utang')]);
      if (supCol !== -1 && sisaCol !== -1) {
        hdrIdx = r;
        hCols = {
          tgl: findColIdx(hdr, [(h) => h === 'tanggal' || h === 'tgl']),
          sup: supCol,
          noInv: findColIdx(hdr, [(h) => h.includes('no.invoice') || h.includes('no invoice') || h.includes('faktur')]),
          total: findColIdx(hdr, [(h) => h.includes('total hutang') || h === 'total']),
          sudahBayar: findColIdx(hdr, [(h) => h.includes('sudah dibayar') || h.includes('dibayar')]),
          sisa: sisaCol,
          jatuhTempo: findColIdx(hdr, [(h) => h.includes('jatuh tempo')]),
        };
        break;
      }
    }
    if (hCols) {
      for (let r = hdrIdx + 1; r < matrix.length; r++) {
        const row = matrix[r] || [];
        const supName = String(row[hCols.sup] ?? '').trim().replace(/\s+/g, ' ');
        const noInv = hCols.noInv !== -1 ? String(row[hCols.noInv] ?? '').trim() : '';
        if (!supName && !noInv) continue;
        if (/^(total|grand total)$/i.test(supName)) break;
        const supKey = supName.toLowerCase();
        const supId = `SUP-${slugToken(supName) || r}`;
        if (supName && !supMap.has(supKey)) {
          supMap.set(supKey, { id: supId, name: supName, nama: supName, active: true });
        }
        const totalHut = hCols.total !== -1 ? Math.round(parseNumberId(row[hCols.total])) : 0;
        const sudahBayar = hCols.sudahBayar !== -1 ? Math.round(parseNumberId(row[hCols.sudahBayar])) : 0;
        const sisa = Math.round(parseNumberId(row[hCols.sisa]));
        if (sisa > 0) {
          const debtId = noInv ? `HUT-${noInv.replace(/[/\\#?]+/g, '-')}` : `HUT-OPEN-${r + 1}`;
          openHutang.push({
            id: debtId,
            tipe: 'HUTANG',
            pihak: supName,
            pihakId: supId,
            nomorFaktur: noInv || debtId,
            keterangan: `Utang Pembukaan Supplier ${supName} (${noInv || '-'})`,
            total: totalHut || sudahBayar + sisa,
            nominal: sisa,
            sudahBayar,
            sisa,
            sisaHutang: sisa,
            tanggal: excelDateToIso(hCols.tgl !== -1 ? row[hCols.tgl] : '') || new Date().toISOString().slice(0, 10),
            jatuhTempo: hCols.jatuhTempo !== -1 ? String(row[hCols.jatuhTempo] ?? '').trim() : '',
            status: 'Belum Lunas',
          });
        }
      }
    }
  }

  const openingRow = cfRows.find((r) => /saldo awal/i.test(r.kategori) || /saldo awal/i.test(r.keterangan));
  const openingAccounts = openingRow
    ? [
        {
          id: 'rek_bca_operasional_ipl',
          nama: 'Bank Operasional IndoPack',
          bank: 'BCA',
          nomorRekening: '',
          atasNama: 'PT IndoPack Lestari',
          kodeAkun: '1102',
          saldoAwal: openingRow.debet,
          tanggalCutOff: openingRow.tanggal,
          isPrimary: true,
        },
      ]
    : [];

  return {
    sheetsFound: [...workbook.SheetNames],
    cashflow: {
      sheetName: cfName,
      rows: cfRows,
      totalMasuk: cfRows.reduce((s, r) => s + r.debet, 0),
      totalKeluar: cfRows.reduce((s, r) => s + r.kredit, 0),
    },
    openingAccounts,
    piutang: {
      sheetName: piutSheetName || '',
      customers: Array.from(custMap.values()),
      openInvoices,
      totalSisaPiutang: openInvoices.reduce((s, x) => s + x.sisaTagihan, 0),
    },
    hutang: {
      sheetName: hutSheetName || '',
      suppliers: Array.from(supMap.values()),
      openHutang,
      totalSisaHutang: openHutang.reduce((s, x) => s + x.sisa, 0),
    },
  };
}

export function checkImportHash(fileHash, { dbGetFn = dbGet } = {}) {
  if (!fileHash) return false;
  const row = dbGetFn('kv', 'app_settings_import_hashes');
  const map = row?.value && typeof row.value === 'object' ? row.value : {};
  return Boolean(map[fileHash]);
}

export function recordImportHash(fileHash, meta = {}, { dbGetFn = dbGet, dbUpsertFn = dbUpsert } = {}) {
  if (!fileHash) return false;
  const row = dbGetFn('kv', 'app_settings_import_hashes');
  const prev = row?.value && typeof row.value === 'object' ? row.value : {};
  const next = {
    ...prev,
    [fileHash]: {
      fileName: String(meta.fileName || ''),
      kind: String(meta.kind || ''),
      importedBy: String(meta.importedBy || 'Owner'),
      importedAt: new Date().toISOString(),
    },
  };
  dbUpsertFn('kv', 'app_settings_import_hashes', {
    id: 'app_settings_import_hashes',
    value: next,
    updatedAt: new Date().toISOString(),
  });
  return true;
}

export async function stageErpExcelImport({ buffer, filename = 'dokumen.xlsx', role = 'operator', deps = {} } = {}) {
  const normRole = String(role || 'operator').trim().toLowerCase();
  if (!['owner', 'admin'].includes(normRole)) {
    const err = new Error('Akses ditolak: Impor Excel ERP hanya untuk Owner atau Admin terdaftar.');
    err.status = 403;
    throw err;
  }
  if (!Buffer.isBuffer(buffer) || buffer.length === 0) {
    const err = new Error('Buffer file Excel kosong.');
    err.status = 400;
    throw err;
  }

  const workbook = XLSX.read(buffer, { type: 'buffer' });
  const kind = detectIndoPackExcelKind(workbook);
  if (kind === 'UNKNOWN') {
    return { kind: 'UNKNOWN' };
  }

  const fileHash = computeSha256(buffer);
  if (checkImportHash(fileHash, deps)) {
    const err = new Error(`Ditolak Idempotency Guard: File \`${filename}\` (hash \`${fileHash.slice(0, 10)}\`) sudah pernah diimpor sebelumnya.`);
    err.status = 409;
    err.code = 'ALREADY_IMPORTED';
    throw err;
  }

  if (kind === 'STOCK_XLSX') {
    const parsed = parseStockWorkbookServer(workbook);
    const previewText = [
      `📦 *PRATINJAU IMPOR STOK EXCEL* (\`${filename}\`)`,
      '━━━━━━━━━━━━━━━━━━━━',
      `• *Sheet:* \`${parsed.sheetName}\``,
      `• *Total Master SKU:* *${parsed.items.length} SKU*`,
      `• *Total Fisik Stok:* *${parsed.totalPcs.toLocaleString('id-ID')} pcs*`,
      `• *Nilai Stok (FIFO):* *Rp ${parsed.totalValue.toLocaleString('id-ID')}*`,
      `• *SHA-256 Guard:* \`${fileHash.slice(0, 12)}\``,
      '',
      'Ketik *`KONFIRMASI IMPOR`* atau tekan tombol di bawah untuk commit atomik ke VPS, Web Admin & APK.',
    ].join('\n');
    return {
      kind,
      filename,
      fileHash,
      summary: {
        skuCount: parsed.items.length,
        totalPcs: parsed.totalPcs,
        totalValue: parsed.totalValue,
      },
      payload: parsed,
      previewText,
    };
  }

  const parsed = parsePembukuanWorkbookServer(workbook);
  const previewText = [
    `📒 *PRATINJAU IMPOR PEMBUKUAN EXCEL* (\`${filename}\`)`,
    '━━━━━━━━━━━━━━━━━━━━',
    `• *Cashflow:* *${parsed.cashflow.rows.length} baris* (+Rp ${parsed.cashflow.totalMasuk.toLocaleString('id-ID')} / -Rp ${parsed.cashflow.totalKeluar.toLocaleString('id-ID')})`,
    `• *Customer:* *${parsed.piutang.customers.length} customer*`,
    `• *Piutang Terbuka:* *${parsed.piutang.openInvoices.length} faktur* (*Rp ${parsed.piutang.totalSisaPiutang.toLocaleString('id-ID')}*) _(tanpa potong stok)_`,
    `• *Utang Supplier:* *${parsed.hutang.openHutang.length} faktur* (*Rp ${parsed.hutang.totalSisaHutang.toLocaleString('id-ID')}*)`,
    `• *SHA-256 Guard:* \`${fileHash.slice(0, 12)}\``,
    '',
    'Ketik *`KONFIRMASI IMPOR`* atau tekan tombol di bawah untuk commit atomik ke VPS, Web Admin & APK.',
  ].join('\n');

  return {
    kind,
    filename,
    fileHash,
    summary: {
      cashflowCount: parsed.cashflow.rows.length,
      totalMasuk: parsed.cashflow.totalMasuk,
      totalKeluar: parsed.cashflow.totalKeluar,
      customerCount: parsed.piutang.customers.length,
      openInvoiceCount: parsed.piutang.openInvoices.length,
      totalSisaPiutang: parsed.piutang.totalSisaPiutang,
      supplierCount: parsed.hutang.suppliers.length,
      openHutangCount: parsed.hutang.openHutang.length,
      totalSisaHutang: parsed.hutang.totalSisaHutang,
    },
    payload: parsed,
    previewText,
  };
}

export async function commitErpExcelImport(staged, { user = 'Telegram Admin', deps = {} } = {}) {
  const dbAllFn = deps.dbAllFn || dbAll;
  const dbGetFn = deps.dbGetFn || dbGet;
  const dbUpsertFn = deps.dbUpsertFn || dbUpsert;
  const withLockFn = deps.withLockFn || pgWithAdvisoryLock;
  const postJournalFn = deps.postJournalFn || postJournalEntry;
  const appendJournalFn = deps.appendJournalFn || appendJournal;
  const appendAuditLogFn = deps.appendAuditLogFn || appendAuditLog;
  const simpanKebiasaanFn = deps.simpanKebiasaanFn || simpanAturanKategori;

  if (!staged || !staged.fileHash || !staged.kind) {
    const err = new Error('Payload staging impor Excel tidak valid.');
    err.status = 400;
    throw err;
  }

  return withLockFn('stock_inventory', async () => {
    if (checkImportHash(staged.fileHash, { dbGetFn })) {
      const err = new Error(`Ditolak Idempotency Guard: File \`${staged.filename || staged.kind}\` sudah pernah diimpor.`);
      err.status = 409;
      err.code = 'ALREADY_IMPORTED';
      throw err;
    }

    const nowIso = new Date().toISOString();
    if (staged.kind === 'STOCK_XLSX') {
      const items = staged.payload?.items || [];
      const existing = dbAllFn('products') || [];
      const bySku = new Map(existing.filter((p) => p?.sku).map((p) => [String(p.sku).trim().toLowerCase(), p]));
      let totalPcs = 0;
      let totalValue = 0;

      for (const raw of items) {
        const cleanSku = String(raw.sku || '').trim().toLowerCase();
        const prev = bySku.get(cleanSku) || null;
        const stock = Math.max(0, Math.round(Number(raw.stock || 0)));
        const costPrice = Math.max(0, Math.round(Number(raw.costPrice || 0)));
        const rec = {
          ...(prev || {}),
          id: String(prev?.id || `PROD-${randomUUID().slice(0, 8)}`),
          sku: raw.sku,
          kode: raw.kode || '',
          name: raw.name,
          category: raw.category || 'CUP PP',
          kategori: raw.category || 'CUP PP',
          itemType: raw.itemType || 'body',
          size: raw.size || '-',
          jumlahDus: Number(raw.jumlahDus || 0),
          isiPerDus: Number(raw.isiPerDus || 1000),
          minStock: Number(raw.minStock || 1000),
          stock,
          stockQty: stock,
          costPrice,
          hpp: costPrice,
          hargaBeli: costPrice,
          price: Number(raw.price || 0),
          nilaiStok: stock * costPrice,
          fifoBatches:
            stock > 0 && costPrice > 0
              ? [{ id: `BATCH-${raw.sku}`, qty: stock, sisaQty: stock, costPerUnit: costPrice, tanggal: nowIso.slice(0, 10), keterangan: 'Impor Chat Stok Awal' }]
              : [],
          createdAt: prev?.createdAt || nowIso,
          updatedAt: nowIso,
        };
        dbUpsertFn('products', rec.id, rec);
        totalPcs += stock;
        totalValue += stock * costPrice;
      }

      if (totalValue > 0) {
        await postJournalFn({
          tanggal: nowIso.slice(0, 10),
          keterangan: `Impor Chat Stok Pembukaan (${items.length} SKU, ${totalPcs.toLocaleString('id-ID')} pcs)`,
          refType: 'SALDO_AWAL',
          refId: `OPEN-STOK-${staged.fileHash.slice(0, 8)}`,
          user,
          bypassLock: true,
          lines: [
            { accountCode: '1300', debit: totalValue, kredit: 0, memo: 'Persediaan Impor Excel Chat' },
            { accountCode: '3300', debit: 0, kredit: totalValue, memo: 'Ekuitas Saldo Awal' },
          ],
        });
      }

      recordImportHash(staged.fileHash, { fileName: staged.filename, kind: 'STOCK_XLSX', importedBy: user }, { dbGetFn, dbUpsertFn });
      appendAuditLogFn(user, 'CHAT_IMPORT_STOCK_XLSX', `Impor ${items.length} SKU (${totalPcs} pcs) dari ${staged.filename}`);
      return {
        success: true,
        kind: 'STOCK_XLSX',
        fileHash: staged.fileHash,
        counts: { skuCount: items.length, totalPcs, totalValue },
        summaryText: `✅ *Impor Stok Berhasil!*\n• ${items.length} SKU · *${totalPcs.toLocaleString('id-ID')} pcs* · *Rp ${totalValue.toLocaleString('id-ID')}*\n• Sinkron real-time ke VPS, Web Admin & APK.`,
      };
    }

    // PEMBUKUAN_XLSX
    const p = staged.payload || {};
    if (Array.isArray(p.openingAccounts) && p.openingAccounts.length > 0) {
      dbUpsertFn('kv', 'app_settings_bank_accounts', {
        id: 'app_settings_bank_accounts',
        value: p.openingAccounts,
        updatedAt: nowIso,
      });
    }

    const rekLabel = p.openingAccounts?.[0]?.nama || '1102 Bank BCA';
    let txCount = 0;
    for (const r of p.cashflow?.rows || []) {
      const isIn = Number(r.debet || 0) > 0;
      const nom = Math.round(Number(isIn ? r.debet : r.kredit) || 0);
      if (nom <= 0) continue;
      const txId = `TRX-XLS-${randomUUID().slice(0, 8)}`;
      const tgl = String(r.tanggal || nowIso.slice(0, 10)).slice(0, 10);
      const kat = r.kategori || (isIn ? 'PEMASUKAN USAHA' : 'BIAYA OPERASIONAL');
      const ket = r.keterangan || kat;
      dbUpsertFn('transactions', txId, {
        id: txId,
        date: tgl,
        tanggal: tgl,
        type: isIn ? 'in' : 'out',
        tipe: isIn ? 'MASUK' : 'KELUAR',
        category: kat,
        kategori: kat,
        amount: nom,
        nominal: nom,
        description: ket,
        keterangan: ket,
        rekening: rekLabel,
        source: 'Impor Excel Pembukaan Chat',
        createdBy: user,
        createdAt: nowIso,
      });
      if (typeof simpanKebiasaanFn === 'function') {
        simpanKebiasaanFn({ deskripsi: ket, kategori: kat, tipe: isIn ? 'MASUK' : 'KELUAR', dbAll: dbAllFn, dbUpsert: dbUpsertFn });
      }
      let lawan = isIn ? '4100 Penjualan' : '6300 Biaya Operasional';
      if (/saldo awal/i.test(`${kat} ${ket}`)) lawan = '3300 Ekuitas Saldo Awal';
      else if (/deviden|owner|prive/i.test(kat)) lawan = '3200 Pengembalian Modal / Bagi Hasil';
      else if (/gaji/i.test(kat)) lawan = '6500 Beban Produksi';
      else if (/ongkir/i.test(kat)) lawan = '6100 Ongkir Pengiriman';
      else if (/bahan/i.test(kat)) lawan = '2100 Utang Usaha';

      appendJournalFn({
        tanggal: tgl,
        keterangan: `[Impor Chat] ${ket}`,
        debitAkun: isIn ? '1100 Kas & Bank' : lawan,
        kreditAkun: isIn ? lawan : '1100 Kas & Bank',
        nominal: nom,
        refId: txId,
        refType: /saldo awal/i.test(`${kat} ${ket}`) ? 'SALDO_AWAL' : 'AUTO',
        user,
        bypassLock: true,
      });
      txCount += 1;
    }

    for (const cust of p.piutang?.customers || []) {
      dbUpsertFn('customers', cust.id, { ...cust, createdAt: nowIso, updatedAt: nowIso });
    }
    for (const inv of p.piutang?.openInvoices || []) {
      dbUpsertFn('invoices', inv.id, { ...inv, createdAt: nowIso, updatedAt: nowIso });
    }
    for (const sup of p.hutang?.suppliers || []) {
      dbUpsertFn('suppliers', sup.id, { ...sup, createdAt: nowIso, updatedAt: nowIso });
    }
    for (const hut of p.hutang?.openHutang || []) {
      dbUpsertFn('hutangPiutang', hut.id, { ...hut, createdAt: nowIso, updatedAt: nowIso });
    }

    recordImportHash(staged.fileHash, { fileName: staged.filename, kind: 'PEMBUKUAN_XLSX', importedBy: user }, { dbGetFn, dbUpsertFn });
    appendAuditLogFn(user, 'CHAT_IMPORT_PEMBUKUAN_XLSX', `Impor ${txCount} kas, ${p.piutang?.openInvoices?.length || 0} piutang, ${p.hutang?.openHutang?.length || 0} utang dari ${staged.filename}`);

    return {
      success: true,
      kind: 'PEMBUKUAN_XLSX',
      fileHash: staged.fileHash,
      counts: {
        cashflowCount: txCount,
        customerCount: p.piutang?.customers?.length || 0,
        openInvoiceCount: p.piutang?.openInvoices?.length || 0,
        openHutangCount: p.hutang?.openHutang?.length || 0,
      },
      summaryText: [
        '✅ *Impor Pembukuan Berhasil!*',
        `• Cashflow: *${txCount} mutasi*`,
        `• Piutang Terbuka: *${p.piutang?.openInvoices?.length || 0} faktur* (tanpa potong stok)`,
        `• Utang Supplier: *${p.hutang?.openHutang?.length || 0} faktur*`,
        '• Sinkron real-time ke VPS, Web Admin & APK.',
      ].join('\n'),
    };
  });
}
