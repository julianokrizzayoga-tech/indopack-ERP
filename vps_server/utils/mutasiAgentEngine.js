// Engine Cerdas Mutasi Bank Massal, Batch Struk & Manajemen Kategori Kas (Auto-Learning)
import { parseIndonesianNumber } from './nlpClassifier.js';

export const DEFAULT_KATEGORI_KAS = {
  MASUK: [
    'Penjualan',
    'DP Customer',
    'Pelunasan Invoice',
    'Penjualan tunai lain',
    'Jual scrap',
    'Bunga bank',
    'Pendapatan lain',
  ],
  KELUAR: [
    'Bensin & Transportasi',
    'Listrik & Air',
    'Gaji & Upah',
    'Perlengkapan Produksi',
    'Ongkir & Ekspedisi',
    'Pemeliharaan Mesin',
    'Konsumsi & Lembur',
    'Bahan Baku',
    'Operasional',
  ],
};

function normalTipeKas(tipe) {
  const t = String(tipe || '').toUpperCase().trim();
  if (t === 'MASUK' || t === 'IN' || t === 'KREDIT' || t === 'CR') return 'MASUK';
  return 'KELUAR';
}

function slugKategori(s) {
  return String(s || '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '');
}

function bacaKoleksiAman(dbAll, nama) {
  if (typeof dbAll !== 'function') return [];
  try {
    return dbAll(nama) || [];
  } catch {
    return [];
  }
}

/// Mengembalikan daftar kategori aktif per tipe (MASUK / KELUAR) setelah menggabungkan bawaan + DB kustom & soft-delete.
export function daftarKategoriKas(dbAll) {
  const tersimpan = bacaKoleksiAman(dbAll, 'kategori_kas');
  const hiddenMasuk = new Set();
  const hiddenKeluar = new Set();
  const customMasuk = [];
  const customKeluar = [];

  for (const row of tersimpan) {
    const nama = String(row.nama || '').trim();
    if (!nama) continue;
    const tipe = normalTipeKas(row.tipe);
    const key = nama.toLowerCase();
    if (row.aktif === false) {
      if (tipe === 'MASUK') hiddenMasuk.add(key);
      else hiddenKeluar.add(key);
      continue;
    }
    if (tipe === 'MASUK') customMasuk.push(nama);
    else customKeluar.push(nama);
  }

  const dedup = (arr, hidden) => {
    const seen = new Set();
    const out = [];
    for (const item of arr) {
      const k = item.toLowerCase();
      if (hidden.has(k) || !seen.add(k)) continue;
      out.push(item);
    }
    return out;
  };

  const masuk = dedup([...DEFAULT_KATEGORI_KAS.MASUK, ...customMasuk], hiddenMasuk);
  const keluar = dedup([...DEFAULT_KATEGORI_KAS.KELUAR, ...customKeluar], hiddenKeluar);
  return { masuk, keluar, all: [...new Set([...masuk, ...keluar])] };
}

export function tambahKategoriKas({ tipe = 'KELUAR', nama, dbAll, dbUpsert } = {}) {
  const cleanNama = String(nama || '').trim();
  if (!cleanNama) throw new Error('Nama kategori wajib diisi.');
  const t = normalTipeKas(tipe);
  const id = `KAT-${t}-${slugKategori(cleanNama)}`;
  const item = {
    id,
    nama: cleanNama,
    tipe: t,
    aktif: true,
    updatedAt: new Date().toISOString(),
  };
  if (typeof dbUpsert === 'function') {
    dbUpsert('kategori_kas', id, item);
  }
  return { added: item, list: daftarKategoriKas(dbAll) };
}

/// Soft-delete / arsip kategori (termasuk kategori bawaan) agar histori transaksi lama tetap aman.
export function hapusKategoriKas({ tipe = '', nama, dbAll, dbUpsert } = {}) {
  const cleanNama = String(nama || '').trim();
  if (!cleanNama) throw new Error('Nama kategori yang akan dihapus wajib diisi.');
  const targetLower = cleanNama.toLowerCase();

  let targetTipe = tipe ? normalTipeKas(tipe) : '';
  if (!targetTipe) {
    const skrg = daftarKategoriKas(dbAll);
    if (skrg.masuk.some((x) => x.toLowerCase() === targetLower)) targetTipe = 'MASUK';
    else targetTipe = 'KELUAR';
  }

  const id = `KAT-${targetTipe}-${slugKategori(cleanNama)}`;
  const item = {
    id,
    nama: cleanNama,
    tipe: targetTipe,
    aktif: false,
    archivedAt: new Date().toISOString(),
  };
  if (typeof dbUpsert === 'function') {
    dbUpsert('kategori_kas', id, item);
  }
  return { removed: item, list: daftarKategoriKas(dbAll) };
}

const STOP_KEYWORDS = new Set([
  'TRSF', 'TRANSFER', 'EBANKING', 'E-BANKING', 'MBANKING', 'BYR', 'PEMBAYARAN',
  'DB', 'CR', 'KE', 'DARI', 'PT', 'CV', 'TBK', 'NO', 'REF', 'INV', 'RP', 'IDR',
  'ATM', 'QRIS', 'SWITCHING', 'BI', 'FAST', 'BIFAST', 'VA', 'TOPUP', 'TGL',
]);

/// Mengekstrak frasa merchant/keterangan dominan agar pola berulang bisa dipelajari otomatis.
export function ekstrakKunciAturan(deskripsi) {
  const cleaned = String(deskripsi || '')
    .toUpperCase()
    .replace(/\b\d+(?:[.,/:-]\d+)*\b/g, ' ')
    .replace(/[^A-Z\s]/g, ' ')
    .split(/\s+/)
    .filter((w) => w.length >= 3 && !STOP_KEYWORDS.has(w));
  if (cleaned.length === 0) return '';
  return cleaned.slice(0, 3).join(' ');
}

export function simpanAturanKategori({ deskripsi, kategori, tipe = 'KELUAR', dbAll, dbUpsert } = {}) {
  const keyword = ekstrakKunciAturan(deskripsi);
  const kat = String(kategori || '').trim();
  if (!keyword || !kat || typeof dbUpsert !== 'function') return null;
  const t = normalTipeKas(tipe);
  const id = `RULE-${t}-${slugKategori(keyword)}`;
  const existing = bacaKoleksiAman(dbAll, 'kategori_kas_rules').find((r) => r.id === id);
  const rule = {
    id,
    keyword,
    tipe: t,
    kategori: kat,
    hitCount: Number(existing?.hitCount || 0) + 1,
    updatedAt: new Date().toISOString(),
  };
  dbUpsert('kategori_kas_rules', id, rule);
  return rule;
}

export function tebakKategoriOtomatis({ deskripsi, tipe = 'KELUAR', dbAll } = {}) {
  const t = normalTipeKas(tipe);
  const upperDesc = String(deskripsi || '').toUpperCase().trim();
  const kunciDesc = ekstrakKunciAturan(deskripsi);

  // 1. Cek aturan kebiasaan yang pernah dipelajari / dikoreksi staf sebelumnya
  const rules = bacaKoleksiAman(dbAll, 'kategori_kas_rules')
    .filter((r) => !r.tipe || normalTipeKas(r.tipe) === t)
    .sort((a, b) => String(b.keyword || '').length - String(a.keyword || '').length || Number(b.hitCount || 0) - Number(a.hitCount || 0));

  for (const r of rules) {
    const kw = String(r.keyword || '').toUpperCase().trim();
    if (!kw) continue;
    if (upperDesc.includes(kw) || (kunciDesc && kunciDesc.includes(kw))) {
      return {
        kategori: r.kategori,
        sumber: 'KEBIASAAN_OTOMATIS',
        keyword: kw,
      };
    }
  }

  // 2. Fallback klasifikasi bawaan IndoPack
  const text = upperDesc.toLowerCase();
  if (t === 'MASUK') {
    if (/\b(dp|uang\s*muka)\b/i.test(text)) return { kategori: 'DP Customer', sumber: 'ATURAN_BAWAAN' };
    if (/\b(pelunasan|lunas|inv|invoice|kopi|cafe|resto|trsf|transfer)\b/i.test(text)) return { kategori: 'Pelunasan Invoice', sumber: 'ATURAN_BAWAAN' };
    if (/scrap|afkir|limbah/i.test(text)) return { kategori: 'Jual scrap', sumber: 'ATURAN_BAWAAN' };
    if (/bunga/i.test(text)) return { kategori: 'Bunga bank', sumber: 'ATURAN_BAWAAN' };
    return { kategori: 'Penjualan', sumber: 'ATURAN_BAWAAN' };
  }

  if (/bensin|solar|pertamina|spbu|tol|parkir|bbm|shell/i.test(text)) return { kategori: 'Bensin & Transportasi', sumber: 'ATURAN_BAWAAN' };
  if (/pln|listrik|pdam|token|air\s+pam/i.test(text)) return { kategori: 'Listrik & Air', sumber: 'ATURAN_BAWAAN' };
  if (/gaji|upah|thr|borongan|kasbon/i.test(text)) return { kategori: 'Gaji & Upah', sumber: 'ATURAN_BAWAAN' };
  if (/tinta|lakban|plastik|kardus|screen|film|solusi|lem|oli|kimia/i.test(text)) return { kategori: 'Perlengkapan Produksi', sumber: 'ATURAN_BAWAAN' };
  if (/indah|jne|jnt|j&t|cargo|kargo|lalamove|deliveree|gobox|sicepat|ongkir/i.test(text)) return { kategori: 'Ongkir & Ekspedisi', sumber: 'ATURAN_BAWAAN' };
  if (/servis|service|sparepart|bearing|mesin|rotary/i.test(text)) return { kategori: 'Pemeliharaan Mesin', sumber: 'ATURAN_BAWAAN' };
  if (/makan|minum|lembur|konsumsi|galon|kopi\s+staf/i.test(text)) return { kategori: 'Konsumsi & Lembur', sumber: 'ATURAN_BAWAAN' };
  if (/supplier|bahan|polipack|polycup|cup\s+polos|lid\s+polos/i.test(text)) return { kategori: 'Bahan Baku', sumber: 'ATURAN_BAWAAN' };
  return { kategori: 'Operasional', sumber: 'ATURAN_BAWAAN' };
}

function splitBarisCsv(line, delimiter = ',') {
  const out = [];
  let cur = '';
  let inQuotes = false;
  for (let i = 0; i < line.length; i++) {
    const ch = line[i];
    if (ch === '"') {
      if (inQuotes && line[i + 1] === '"') {
        cur += '"';
        i++;
      } else {
        inQuotes = !inQuotes;
      }
    } else if (ch === delimiter && !inQuotes) {
      out.push(cur.trim());
      cur = '';
    } else {
      cur += ch;
    }
  }
  out.push(cur.trim());
  return out;
}

export function parseNominalBank(raw) {
  if (raw == null || raw === '') return 0;
  let s = String(raw).trim();
  const isNegative = s.startsWith('-') || (s.startsWith('(') && s.endsWith(')'));
  s = s.replace(/[()RpIDR\s]/gi, '').replace(/^[+-]/, '');
  // Hilangkan 2 digit desimal (.00 atau ,00) di akhir agar tidak dikira ribuan x100
  s = s.replace(/[.,]\d{2}$/, '');
  const clean = s.replace(/[^\d]/g, '');
  const val = parseInt(clean, 10) || 0;
  return isNegative ? -val : val;
}

function normalisasiTanggalMutasi(raw) {
  const s = String(raw || '').trim();
  if (!s) return new Date().toISOString().slice(0, 10);
  if (/^\d{4}-\d{2}-\d{2}/.test(s)) return s.slice(0, 10);
  const dmy = s.match(/^(\d{1,2})[\/\-](\d{1,2})(?:[\/\-](\d{2,4}))?$/);
  if (dmy) {
    const d = dmy[1].padStart(2, '0');
    const m = dmy[2].padStart(2, '0');
    const yRaw = dmy[3] || String(new Date().getFullYear());
    const y = yRaw.length === 2 ? `20${yRaw}` : yRaw;
    return `${y}-${m}-${d}`;
  }
  return new Date().toISOString().slice(0, 10);
}

/// Parser mutasi rekening bank CSV (BCA, Mandiri, BNI, atau format kolom Tanggal, Keterangan, Debit, Kredit / Jumlah DB-CR).
export function parseMutasiCsvText(csvText) {
  const lines = String(csvText || '')
    .replace(/^\uFEFF/, '')
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean);
  if (lines.length < 2) return [];

  // Deteksi baris header
  let headerIdx = -1;
  let delimiter = ',';
  for (let i = 0; i < Math.min(lines.length, 15); i++) {
    const l = lines[i];
    const semiCount = (l.match(/;/g) || []).length;
    const commaCount = (l.match(/,/g) || []).length;
    const tabCount = (l.match(/\t/g) || []).length;
    const candDelim = tabCount >= Math.max(semiCount, commaCount) && tabCount > 0 ? '\t' : (semiCount > commaCount ? ';' : ',');
    const cols = splitBarisCsv(l, candDelim).map((c) => c.toLowerCase());
    const hasTgl = cols.some((c) => /tanggal|tgl|date/.test(c));
    const hasDescOrAmt = cols.some((c) => /keterangan|deskripsi|uraian|remark|jumlah|debit|kredit|nominal/.test(c));
    if (hasTgl && hasDescOrAmt) {
      headerIdx = i;
      delimiter = candDelim;
      break;
    }
  }
  if (headerIdx === -1) return [];

  const headers = splitBarisCsv(lines[headerIdx], delimiter).map((h) => h.toLowerCase());
  const idxTgl = headers.findIndex((h) => /tanggal|tgl|date/.test(h));
  const idxKet = headers.findIndex((h) => /keterangan|deskripsi|uraian|remark/.test(h));
  const idxDebit = headers.findIndex((h) => /^debit$|^db$|mutasi\s*debit|keluar/.test(h));
  const idxKredit = headers.findIndex((h) => /^kredit$|^cr$|mutasi\s*kredit|masuk/.test(h));
  const idxJumlah = headers.findIndex((h) => /jumlah|nominal|amount|mutasi/.test(h) && !/debit|kredit/.test(h));
  const idxTipe = headers.findIndex((h) => /^tipe$|^jenis$|^dk$|db\/cr/.test(h));

  const out = [];
  for (let i = headerIdx + 1; i < lines.length; i++) {
    const cols = splitBarisCsv(lines[i], delimiter);
    if (cols.length < 2) continue;
    const rawKet = idxKet >= 0 ? cols[idxKet] : '';
    const tanggal = normalisasiTanggalMutasi(idxTgl >= 0 ? cols[idxTgl] : '');

    let debit = 0;
    let kredit = 0;
    if (idxDebit >= 0 || idxKredit >= 0) {
      debit = Math.abs(parseNominalBank(idxDebit >= 0 ? cols[idxDebit] : ''));
      kredit = Math.abs(parseNominalBank(idxKredit >= 0 ? cols[idxKredit] : ''));
    } else if (idxJumlah >= 0) {
      const rawAmt = String(cols[idxJumlah] || '');
      const val = parseNominalBank(rawAmt);
      const rawType = idxTipe >= 0 ? String(cols[idxTipe] || '').toUpperCase() : rawAmt.toUpperCase();
      if (/\bCR\b|KREDIT|MASUK|\bIN\b/.test(rawType) || (val > 0 && !/\bDB\b|DEBIT|KELUAR|\bOUT\b/.test(rawType))) {
        if (/\bDB\b|DEBIT|KELUAR|\bOUT\b/.test(rawType) || val < 0) debit = Math.abs(val);
        else kredit = Math.abs(val);
      } else {
        debit = Math.abs(val);
      }
    }

    const nominal = kredit > 0 ? kredit : debit;
    if (nominal <= 0) continue;

    // Pada rekening koran bank (Perspektif Perusahaan):
    // Kredit (CR / Uang Masuk) -> MASUK, Debit (DB / Uang Keluar) -> KELUAR.
    const tipe = kredit > 0 ? 'MASUK' : 'KELUAR';
    out.push({
      tanggal,
      keterangan: (rawKet || 'Mutasi Bank').trim(),
      debit,
      kredit,
      tipe,
      nominal,
    });
  }
  return out;
}

export async function parseMutasiBuffer({ buffer, filename = 'mutasi.csv' } = {}) {
  if (!buffer) return [];
  const lower = String(filename || '').toLowerCase();
  if (lower.endsWith('.csv') || lower.endsWith('.txt')) {
    return parseMutasiCsvText(Buffer.from(buffer).toString('utf8'));
  }
  if (lower.endsWith('.xlsx') || lower.endsWith('.xls')) {
    const XLSX = await import('xlsx');
    const wb = XLSX.read(buffer, { type: 'buffer' });
    const firstSheetName = wb.SheetNames[0];
    if (!firstSheetName) return [];
    const csv = XLSX.utils.sheet_to_csv(wb.Sheets[firstSheetName]);
    return parseMutasiCsvText(csv);
  }
  return [];
}

/// Parser input massal struk / pengeluaran / pemasukan multi-baris via chat Telegram.
export function parseBatchStrukTeks(rawText, defaultTgl = new Date().toISOString().slice(0, 10)) {
  const lines = String(rawText || '')
    .split(/\r?\n|;/)
    .map((l) => l.replace(/^(?:[-•*]|\d+[.)])\s*/, '').trim())
    .filter(Boolean);

  const hasil = [];
  for (const line of lines) {
    if (/^(?:batch\s*struk|input\s*struk|catat\s*struk|struk\s*massal)\s*:?$/i.test(line)) continue;
    const cleanLine = line.replace(/^(?:batch\s*struk|input\s*struk|catat\s*struk|struk\s*massal)\s*:?\s*/i, '');
    const matchAmt = cleanLine.match(/(?:rp\.?\s*)?([\d.,]+\s*(?:jt|juta|rb|ribu|k)\b|\b\d{4,}\b|\b\d{1,3}(?:\.\d{3})+\b)/i);
    if (!matchAmt) continue;
    const nominal = parseIndonesianNumber(matchAmt[1] || matchAmt[0]);
    if (nominal <= 0) continue;

    const isMasuk = /\b(masuk|terima|pelunasan|dp|transfer\s+masuk|jual)\b/i.test(cleanLine);
    const rekening = /bca/i.test(cleanLine)
      ? '1102 Bank BCA'
      : (/mandiri/i.test(cleanLine)
          ? '1103 Mandiri'
          : (/bni/i.test(cleanLine) ? '1104 BNI' : '1101 Kas Tunai'));

    const ket = cleanLine
      .replace(matchAmt[0], ' ')
      .replace(/\b(bca|mandiri|bni|tunai|cash|kas)\b/gi, ' ')
      .replace(/\s+/g, ' ')
      .trim();

    hasil.push({
      tanggal: defaultTgl,
      keterangan: ket || cleanLine,
      tipe: isMasuk ? 'MASUK' : 'KELUAR',
      nominal,
      rekening,
    });
  }
  return hasil;
}
