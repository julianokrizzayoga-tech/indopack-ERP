import { useState, useRef, useEffect, useMemo } from "react";
import { Calendar, ChevronDown, ChevronLeft, ChevronRight, X } from "lucide-react";
import IndoDateInput from "./IndoDateInput";

const BULAN_ID = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"];
const BULAN_PANJANG = [
  "Januari", "Februari", "Maret", "April", "Mei", "Juni",
  "Juli", "Agustus", "September", "Oktober", "November", "Desember"
];
const HARI_ID = ["Sn", "Sl", "Rb", "Km", "Jm", "Sb", "Mg"];

function toIso(d) {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

function parseIso(s) {
  if (!s) return null;
  const [y, m, d] = String(s).slice(0, 10).split("-").map(Number);
  if (!y || !m || !d) return null;
  return new Date(y, m - 1, d);
}

function fmtShortDate(iso) {
  const d = parseIso(iso);
  if (!d) return "";
  return `${d.getDate()} ${BULAN_ID[d.getMonth()]} ${d.getFullYear()}`;
}

function getDynamicMonthLabels() {
  const now = new Date();
  const curM = BULAN_ID[now.getMonth()];
  const curY = now.getFullYear();
  const prev = new Date(now.getFullYear(), now.getMonth() - 1, 1);
  const prevM = BULAN_ID[prev.getMonth()];
  const prevY = prev.getFullYear();
  return {
    curLabel: `Bulan Ini (${curM} ${curY})`,
    prevLabel: `Bulan Lalu (${prevM} ${prevY})`,
  };
}

export const DATE_PRESETS = (() => {
  const { curLabel, prevLabel } = getDynamicMonthLabels();
  return [
    { id: "ALL", label: "Semua Periode" },
    { id: "HARI_INI", label: "Hari Ini" },
    { id: "7HARI", label: "7 Hari Terakhir" },
    { id: "BULAN", label: curLabel },
    { id: "BULAN_LALU", label: prevLabel },
    { id: "30HARI", label: "30 Hari Terakhir" },
  ];
})();

export function computePresetRange(presetId) {
  const now = new Date();
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  if (presetId === "ALL") return { from: "", to: "" };
  if (presetId === "HARI_INI") {
    const iso = toIso(today);
    return { from: iso, to: iso };
  }
  if (presetId === "7HARI") {
    const start = new Date(today);
    start.setDate(start.getDate() - 6);
    return { from: toIso(start), to: toIso(today) };
  }
  if (presetId === "BULAN") {
    return { from: toIso(new Date(today.getFullYear(), today.getMonth(), 1)), to: toIso(today) };
  }
  if (presetId === "BULAN_LALU") {
    const start = new Date(today.getFullYear(), today.getMonth() - 1, 1);
    const end = new Date(today.getFullYear(), today.getMonth(), 0);
    return { from: toIso(start), to: toIso(end) };
  }
  if (presetId === "30HARI") {
    const start = new Date(today);
    start.setDate(start.getDate() - 29);
    return { from: toIso(start), to: toIso(today) };
  }
  if (presetId === "3BULAN") {
    const start = new Date(today);
    start.setDate(start.getDate() - 89);
    return { from: toIso(start), to: toIso(today) };
  }
  if (presetId === "TAHUN") {
    return { from: `${today.getFullYear()}-01-01`, to: toIso(today) };
  }
  return { from: "", to: "" };
}

export default function DateRangePopover({
  dateFrom = "",
  dateTo = "",
  preset = "BULAN",
  onChange,
  align = "right"
}) {
  const [open, setOpen] = useState(false);
  const [draftFrom, setDraftFrom] = useState(dateFrom);
  const [draftTo, setDraftTo] = useState(dateTo);
  const [draftPreset, setDraftPreset] = useState(preset);
  const [viewDate, setViewDate] = useState(() => parseIso(dateTo) || parseIso(dateFrom) || new Date());
  const wrapRef = useRef(null);

  useEffect(() => {
    setDraftFrom(dateFrom);
    setDraftTo(dateTo);
    setDraftPreset(preset);
  }, [dateFrom, dateTo, preset, open]);

  useEffect(() => {
    if (!open) return;
    const onDocClick = (e) => {
      if (wrapRef.current && !wrapRef.current.contains(e.target)) setOpen(false);
    };
    const onKey = (e) => {
      if (e.key === "Escape") setOpen(false);
    };
    document.addEventListener("mousedown", onDocClick);
    window.addEventListener("keydown", onKey);
    return () => {
      document.removeEventListener("mousedown", onDocClick);
      window.removeEventListener("keydown", onKey);
    };
  }, [open]);

  const calendarDays = useMemo(() => {
    const year = viewDate.getFullYear();
    const month = viewDate.getMonth();
    const first = new Date(year, month, 1);
    const startOffset = (first.getDay() + 6) % 7; // Monday = 0
    const daysInMonth = new Date(year, month + 1, 0).getDate();
    const cells = [];
    for (let i = 0; i < startOffset; i++) cells.push(null);
    for (let d = 1; d <= daysInMonth; d++) {
      cells.push(toIso(new Date(year, month, d)));
    }
    return cells;
  }, [viewDate]);

  const handleDayClick = (iso) => {
    setDraftPreset("CUSTOM");
    if (!draftFrom || (draftFrom && draftTo)) {
      setDraftFrom(iso);
      setDraftTo("");
    } else if (iso < draftFrom) {
      setDraftTo(draftFrom);
      setDraftFrom(iso);
    } else {
      setDraftTo(iso);
    }
  };

  const handleSelectPreset = (id) => {
    const { from, to } = computePresetRange(id);
    setDraftPreset(id);
    setDraftFrom(from);
    setDraftTo(to);
    onChange?.({ from, to, preset: id });
    setOpen(false);
  };

  const handleApply = () => {
    const finalFrom = draftFrom;
    const finalTo = draftTo || draftFrom;
    onChange?.({ from: finalFrom, to: finalTo, preset: draftPreset });
    setOpen(false);
  };

  const triggerLabel = useMemo(() => {
    if (!dateFrom && !dateTo) return "Semua Periode";
    if (dateFrom && dateTo) {
      const f = parseIso(dateFrom);
      const t = parseIso(dateTo);
      if (f && t && f.getFullYear() === t.getFullYear()) {
        return `${f.getDate()} ${BULAN_ID[f.getMonth()]} – ${t.getDate()} ${BULAN_ID[t.getMonth()]} ${t.getFullYear()}`;
      }
      return `${fmtShortDate(dateFrom)} – ${fmtShortDate(dateTo)}`;
    }
    return fmtShortDate(dateFrom || dateTo);
  }, [dateFrom, dateTo]);

  return (
    <div ref={wrapRef} className="relative inline-block">
      <button
        type="button"
        onClick={() => setOpen((v) => !v)}
        className={`inline-flex items-center gap-2 rounded-full border px-3.5 py-2 text-xs font-semibold transition-colors cursor-pointer whitespace-nowrap tabular-nums ${
          open
            ? "bg-white dark:bg-[#1A202E] border-[#8E0E24] text-[#111827] dark:text-slate-100 ring-2 ring-[#8E0E24]/15"
            : "bg-[#F3F4F6] hover:bg-[#E5E7EB] border-[#E5E7EB] text-[#111827] dark:bg-[#1A202E] dark:hover:bg-[#1E2536] dark:border-white/10 dark:text-slate-100"
        }`}
      >
        <Calendar size={14} className="text-[#8E0E24] dark:text-rose-400 shrink-0" />
        <span>{triggerLabel}</span>
        <ChevronDown size={13} className={`text-[#6B7280] dark:text-slate-400 shrink-0 transition-transform ${open ? "rotate-180" : ""}`} />
      </button>

      {open && (
        <div
          className={`absolute z-50 mt-2 ${align === "left" ? "left-0" : "right-0"} w-[340px] sm:w-[500px] rounded-[16px] bg-white dark:bg-[#131722] border border-[#E5E7EB] dark:border-white/10 shadow-[0_8px_24px_rgba(17,24,39,0.12)] p-4`}
        >
          <div className="flex flex-col sm:flex-row gap-4">
            {/* Presets column */}
            <div className="sm:w-44 shrink-0 flex sm:flex-col gap-1.5 flex-wrap sm:border-r sm:border-[#F3F4F6] dark:sm:border-white/10 sm:pr-3">
              <div className="hidden sm:block text-[10px] font-bold uppercase tracking-wider text-[#6B7280] dark:text-slate-400 mb-1">
                Preset Cepat
              </div>
              {DATE_PRESETS.map((p) => (
                <button
                  key={p.id}
                  type="button"
                  onClick={() => handleSelectPreset(p.id)}
                  className={`text-left px-3 py-1.5 rounded-full sm:rounded-xl text-xs font-semibold transition-colors cursor-pointer whitespace-nowrap ${
                    draftPreset === p.id
                      ? "bg-[#8E0E24] text-white"
                      : "bg-[#F3F4F6] sm:bg-transparent text-[#111827] hover:bg-[#F3F4F6] dark:bg-[#1A202E] sm:dark:bg-transparent dark:text-slate-200 dark:hover:bg-[#1E2536] dark:hover:text-white"
                  }`}
                >
                  {p.label}
                </button>
              ))}
            </div>

            {/* Monthly Calendar Grid */}
            <div className="flex-1 space-y-3">
              <div className="flex items-center justify-between">
                <button
                  type="button"
                  onClick={() => setViewDate(new Date(viewDate.getFullYear(), viewDate.getMonth() - 1, 1))}
                  className="p-1.5 rounded-full hover:bg-[#F3F4F6] dark:hover:bg-[#1E2536] text-[#111827] dark:text-slate-100 cursor-pointer"
                  aria-label="Bulan sebelumnya"
                >
                  <ChevronLeft size={15} />
                </button>
                <div className="text-xs font-bold text-[#111827] dark:text-slate-100">
                  {BULAN_PANJANG[viewDate.getMonth()]} {viewDate.getFullYear()}
                </div>
                <button
                  type="button"
                  onClick={() => setViewDate(new Date(viewDate.getFullYear(), viewDate.getMonth() + 1, 1))}
                  className="p-1.5 rounded-full hover:bg-[#F3F4F6] dark:hover:bg-[#1E2536] text-[#111827] dark:text-slate-100 cursor-pointer"
                  aria-label="Bulan berikutnya"
                >
                  <ChevronRight size={15} />
                </button>
              </div>

              <div className="grid grid-cols-7 gap-1 text-center text-[10px] font-bold text-[#6B7280] dark:text-slate-400">
                {HARI_ID.map((h) => (
                  <div key={h} className="py-1">{h}</div>
                ))}
              </div>

              <div className="grid grid-cols-7 gap-1 text-center text-xs">
                {calendarDays.map((iso, idx) => {
                  if (!iso) return <div key={`empty-${idx}`} />;
                  const isStart = draftFrom && iso === draftFrom;
                  const isEnd = draftTo && iso === draftTo;
                  const inMid = draftFrom && draftTo && iso > draftFrom && iso < draftTo;
                  const dayNum = Number(iso.slice(8, 10));
                  return (
                    <button
                      key={iso}
                      type="button"
                      onClick={() => handleDayClick(iso)}
                      className={`h-8 w-full rounded-lg font-semibold tabular-nums transition-colors cursor-pointer ${
                        isStart || isEnd
                          ? "bg-[#8E0E24] text-white"
                          : inMid
                          ? "bg-[#FDF2F4] text-[#8E0E24] dark:bg-[#8E0E24]/25 dark:text-rose-200"
                          : "text-[#111827] hover:bg-[#F3F4F6] dark:text-slate-200 dark:hover:bg-[#1E2536]"
                      }`}
                    >
                      {dayNum}
                    </button>
                  );
                })}
              </div>

              {/* Direct Custom Date Inputs (Dari Tanggal - Sampai Tanggal) */}
              <div className="grid grid-cols-2 gap-2 pt-2 border-t border-[#F3F4F6] dark:border-white/10">
                <div>
                  <label className="block text-[10px] font-bold uppercase text-[#6B7280] dark:text-slate-400 mb-1">
                    Dari Tanggal
                  </label>
                  <IndoDateInput
                    size="sm"
                    value={draftFrom}
                    onChange={(iso) => {
                      setDraftPreset("CUSTOM");
                      setDraftFrom(iso);
                      const p = parseIso(iso);
                      if (p) setViewDate(p);
                    }}
                    ariaLabel="Dari Tanggal"
                  />
                </div>
                <div>
                  <label className="block text-[10px] font-bold uppercase text-[#6B7280] dark:text-slate-400 mb-1">
                    Sampai Tanggal
                  </label>
                  <IndoDateInput
                    size="sm"
                    align="right"
                    value={draftTo}
                    onChange={(iso) => {
                      setDraftPreset("CUSTOM");
                      setDraftTo(iso);
                      const p = parseIso(iso);
                      if (p) setViewDate(p);
                    }}
                    ariaLabel="Sampai Tanggal"
                  />
                </div>
              </div>

              <div className="pt-2 border-t border-[#F3F4F6] dark:border-white/10 flex items-center justify-between gap-2">
                <div className="text-[11px] text-[#6B7280] dark:text-slate-400 tabular-nums truncate">
                  {draftFrom ? `${fmtShortDate(draftFrom)}${draftTo ? ` – ${fmtShortDate(draftTo)}` : " (pilih akhir)"}` : "Pilih rentang"}
                </div>
                <div className="flex items-center gap-1.5 shrink-0">
                  <button
                    type="button"
                    onClick={() => handleSelectPreset("ALL")}
                    className="px-2.5 py-1 rounded-full text-[11px] font-semibold text-[#6B7280] hover:bg-[#F3F4F6] dark:text-slate-300 dark:hover:bg-[#1E2536] dark:hover:text-white cursor-pointer inline-flex items-center gap-1"
                  >
                    <X size={11} /> Reset
                  </button>
                  <button
                    type="button"
                    onClick={handleApply}
                    className="btn-brand text-[11px] py-1 px-3"
                  >
                    Terapkan
                  </button>
                </div>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
