export const BULAN_PENDEK_ID = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"];
export const BULAN_PANJANG_ID = [
  "Januari", "Februari", "Maret", "April", "Mei", "Juni",
  "Juli", "Agustus", "September", "Oktober", "November", "Desember",
];
export const HARI_PENDEK_ID = ["Sn", "Sl", "Rb", "Km", "Jm", "Sb", "Mg"];

/**
 * Ekstrak YYYY-MM-DD murni dari string tanggal ISO/timestamp/DD-MM-YYYY.
 */
export function normalizeToIsoDate(raw) {
  if (!raw) return "";
  const s = String(raw).trim();
  const isoMatch = s.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (isoMatch) return `${isoMatch[1]}-${isoMatch[2]}-${isoMatch[3]}`;
  return parseDmyToIso(s);
}

/**
 * Format ISO YYYY-MM-DD -> DD-MM-YYYY (urutan standar Indonesia).
 */
export function fmtDateDmy(raw) {
  const iso = normalizeToIsoDate(raw);
  if (!iso) return "";
  const [y, m, d] = iso.split("-");
  return `${d}-${m}-${y}`;
}

/**
 * Format ISO YYYY-MM-DD -> "27 Nov 2026" (atau bulan panjang jika long = true).
 */
export function fmtDateIndo(raw, long = false) {
  const iso = normalizeToIsoDate(raw);
  if (!iso) return raw ? String(raw) : "-";
  const [y, m, d] = iso.split("-").map(Number);
  if (!y || !m || !d || m < 1 || m > 12) return String(raw);
  const label = long ? BULAN_PANJANG_ID[m - 1] : BULAN_PENDEK_ID[m - 1];
  return `${String(d).padStart(2, "0")} ${label} ${y}`;
}

/**
 * Parse teks DD-MM-YYYY, DD/MM/YYYY, atau DDMMYYYY -> YYYY-MM-DD valid.
 */
export function parseDmyToIso(raw) {
  if (!raw) return "";
  const clean = String(raw).trim();
  let d = 0;
  let m = 0;
  let y = 0;
  const sep = clean.match(/^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$/);
  const compact = clean.match(/^(\d{2})(\d{2})(\d{4})$/);
  if (sep) {
    d = Number(sep[1]);
    m = Number(sep[2]);
    y = Number(sep[3]);
  } else if (compact) {
    d = Number(compact[1]);
    m = Number(compact[2]);
    y = Number(compact[3]);
  } else {
    return "";
  }
  if (y < 1900 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) return "";
  const dt = new Date(y, m - 1, d);
  if (dt.getFullYear() !== y || dt.getMonth() !== m - 1 || dt.getDate() !== d) return "";
  return `${String(y).padStart(4, "0")}-${String(m).padStart(2, "0")}-${String(d).padStart(2, "0")}`;
}
