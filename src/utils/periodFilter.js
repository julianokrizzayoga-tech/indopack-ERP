export const PERIOD_PRESETS = [
  { id: "today", label: "Hari Ini" },
  { id: "yesterday", label: "Kemarin" },
  { id: "7days", label: "7 Hari" },
  { id: "month", label: "Bulan Ini" },
  { id: "custom", label: "Pilih Tanggal" },
  { id: "all", label: "Semua" },
];

export function toIsoDateStr(raw, nowDate = new Date()) {
  if (raw === null || raw === undefined || raw === "") return "";
  if (typeof raw === "number" && Number.isFinite(raw)) {
    const d = new Date(raw);
    if (!Number.isNaN(d.getTime())) {
      return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
    }
  }
  const str = String(raw).trim();
  const isoMatch = str.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (isoMatch) return `${isoMatch[1]}-${isoMatch[2]}-${isoMatch[3]}`;
  const dmyMatch = str.match(/^(\d{1,2})[/-](\d{1,2})[/-](\d{4})/);
  if (dmyMatch) {
    return `${dmyMatch[3]}-${String(Number(dmyMatch[2])).padStart(2, "0")}-${String(Number(dmyMatch[1])).padStart(2, "0")}`;
  }
  const parsed = new Date(str);
  if (!Number.isNaN(parsed.getTime())) {
    return `${parsed.getFullYear()}-${String(parsed.getMonth() + 1).padStart(2, "0")}-${String(parsed.getDate()).padStart(2, "0")}`;
  }
  void nowDate;
  return "";
}

export function getTodayIso(nowDate = new Date()) {
  return `${nowDate.getFullYear()}-${String(nowDate.getMonth() + 1).padStart(2, "0")}-${String(nowDate.getDate()).padStart(2, "0")}`;
}

export function isTodayDate(raw, nowDate = new Date()) {
  const iso = toIsoDateStr(raw, nowDate);
  return Boolean(iso) && iso === getTodayIso(nowDate);
}

export function getPeriodBounds(period = "today", customStart = "", customEnd = "", nowDate = new Date()) {
  const today = new Date(nowDate.getFullYear(), nowDate.getMonth(), nowDate.getDate());
  const fmt = (d) => getTodayIso(d);
  if (period === "today") return { start: fmt(today), end: fmt(today) };
  if (period === "yesterday") {
    const y = new Date(today.getFullYear(), today.getMonth(), today.getDate() - 1);
    return { start: fmt(y), end: fmt(y) };
  }
  if (period === "7days") {
    const w = new Date(today.getFullYear(), today.getMonth(), today.getDate() - 6);
    return { start: fmt(w), end: fmt(today) };
  }
  if (period === "month") {
    const m = new Date(today.getFullYear(), today.getMonth(), 1);
    return { start: fmt(m), end: fmt(today) };
  }
  if (period === "custom") {
    const s = toIsoDateStr(customStart);
    const e = toIsoDateStr(customEnd) || s;
    if (!s && !e) return null;
    if (s && e && s > e) return { start: e, end: s };
    return { start: s || e, end: e || s };
  }
  return null;
}

export function matchPeriodDate(rawDate, period = "today", customStart = "", customEnd = "", nowDate = new Date()) {
  if (!period || period === "all") return true;
  const bounds = getPeriodBounds(period, customStart, customEnd, nowDate);
  if (!bounds) return true;
  const iso = toIsoDateStr(rawDate, nowDate);
  if (!iso) return false;
  return iso >= bounds.start && iso <= bounds.end;
}

export function getPeriodLabel(period = "today", customStart = "", customEnd = "") {
  const found = PERIOD_PRESETS.find((p) => p.id === period);
  if (period === "custom" && (customStart || customEnd)) {
    const s = customStart || customEnd;
    const e = customEnd || customStart;
    return s === e ? s : `${s} s/d ${e}`;
  }
  return found?.label || "Hari Ini";
}
