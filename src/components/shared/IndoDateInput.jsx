import { useState, useEffect, useMemo, useRef } from "react";
import { Calendar, ChevronLeft, ChevronRight, X } from "lucide-react";
import { BULAN_PANJANG_ID, HARI_PENDEK_ID, fmtDateDmy, normalizeToIsoDate, parseDmyToIso } from "../../utils/dateIndo";

function toIsoLocal(d) {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

export default function IndoDateInput({
  value = "",
  onChange,
  placeholder = "DD-MM-YYYY",
  className = "",
  required = false,
  disabled = false,
  ariaLabel,
  size = "md", // md (h-10) | sm (h-8)
  align = "left",
}) {
  const normVal = normalizeToIsoDate(value);
  const [text, setText] = useState(() => fmtDateDmy(normVal));
  const [open, setOpen] = useState(false);
  const [viewDate, setViewDate] = useState(() => {
    if (normVal) {
      const [y, m, d] = normVal.split("-").map(Number);
      if (y && m && d) return new Date(y, m - 1, d);
    }
    return new Date();
  });
  const wrapRef = useRef(null);

  useEffect(() => {
    setText(fmtDateDmy(normalizeToIsoDate(value)));
  }, [value]);

  useEffect(() => {
    if (!open) return;
    if (normVal) {
      const [y, m, d] = normVal.split("-").map(Number);
      if (y && m && d) setViewDate(new Date(y, m - 1, d));
    }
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
  }, [open, normVal]);

  const calendarDays = useMemo(() => {
    const year = viewDate.getFullYear();
    const month = viewDate.getMonth();
    const first = new Date(year, month, 1);
    const startOffset = (first.getDay() + 6) % 7; // Senin = 0
    const daysInMonth = new Date(year, month + 1, 0).getDate();
    const cells = [];
    for (let i = 0; i < startOffset; i++) cells.push(null);
    for (let d = 1; d <= daysInMonth; d++) {
      cells.push(toIsoLocal(new Date(year, month, d)));
    }
    return cells;
  }, [viewDate]);

  const emitIso = (isoStr) => {
    if (!onChange) return;
    onChange(isoStr);
  };

  const handleTextChange = (e) => {
    const raw = e.target.value;
    setText(raw);
    if (!raw.trim()) {
      emitIso("");
      return;
    }
    const iso = parseDmyToIso(raw);
    if (iso) {
      emitIso(iso);
      const [y, m, d] = iso.split("-").map(Number);
      setViewDate(new Date(y, m - 1, d));
    }
  };

  const handleBlur = () => {
    const iso = parseDmyToIso(text);
    if (iso) {
      setText(fmtDateDmy(iso));
      if (iso !== normVal) emitIso(iso);
    } else if (!text.trim()) {
      setText("");
      if (normVal) emitIso("");
    } else {
      setText(fmtDateDmy(normVal));
    }
  };

  const heightCls = size === "sm" ? "h-8 rounded-lg px-2.5 text-[11px]" : "h-10 rounded-xl px-3 text-xs sm:text-[13px]";

  return (
    <div ref={wrapRef} className={`relative inline-block w-full min-w-[140px] ${className}`}>
      <div
        className={`flex items-center gap-1.5 w-full border border-gray-200 dark:border-white/10 bg-white dark:bg-[#131722] text-gray-900 dark:text-slate-100 focus-within:border-[#8E0E24] focus-within:ring-2 focus-within:ring-[#8E0E24]/15 transition-colors ${heightCls} ${
          disabled ? "opacity-60 pointer-events-none" : ""
        }`}
      >
        <input
          type="text"
          inputMode="numeric"
          data-naked-input="true"
          value={text}
          onChange={handleTextChange}
          onBlur={handleBlur}
          placeholder={placeholder}
          aria-label={ariaLabel || placeholder}
          required={required}
          disabled={disabled}
          pattern="\d{2}-\d{2}-\d{4}"
          title="Format tanggal Indonesia: DD-MM-YYYY (contoh: 27-11-2026)"
          className="bg-transparent border-0 outline-none focus:ring-0 w-full pr-1 text-inherit placeholder:text-gray-400 dark:placeholder:text-slate-400 num-mono font-medium p-0"
        />
        {text && !required && !disabled && (
          <button
            type="button"
            onClick={() => {
              setText("");
              emitIso("");
            }}
            aria-label="Hapus tanggal"
            className="text-gray-400 hover:text-gray-900 dark:text-slate-400 dark:hover:text-white cursor-pointer shrink-0 p-0.5"
          >
            <X size={12} />
          </button>
        )}
        <button
          type="button"
          onClick={() => !disabled && setOpen((v) => !v)}
          aria-label="Buka kalender tanggal Indonesia"
          className="text-[#6B7280] hover:text-[#8E0E24] dark:text-slate-300 dark:hover:text-rose-400 cursor-pointer shrink-0 p-0.5"
        >
          <Calendar size={size === "sm" ? 13 : 15} />
        </button>
      </div>

      {open && (
        <div
          className={`absolute z-[90] mt-1.5 ${align === "right" ? "right-0" : "left-0"} w-[264px] rounded-2xl bg-white dark:bg-[#131722] border border-gray-200 dark:border-white/10 shadow-xl p-3 space-y-2.5`}
        >
          <div className="flex items-center justify-between">
            <button
              type="button"
              onClick={() => setViewDate(new Date(viewDate.getFullYear(), viewDate.getMonth() - 1, 1))}
              className="p-1.5 rounded-full hover:bg-[#F3F4F6] dark:hover:bg-[#1E2536] text-gray-900 dark:text-slate-100 cursor-pointer"
              aria-label="Bulan sebelumnya"
            >
              <ChevronLeft size={14} />
            </button>
            <div className="text-xs font-extrabold text-gray-900 dark:text-slate-100">
              {BULAN_PANJANG_ID[viewDate.getMonth()]} {viewDate.getFullYear()}
            </div>
            <button
              type="button"
              onClick={() => setViewDate(new Date(viewDate.getFullYear(), viewDate.getMonth() + 1, 1))}
              className="p-1.5 rounded-full hover:bg-[#F3F4F6] dark:hover:bg-[#1E2536] text-gray-900 dark:text-slate-100 cursor-pointer"
              aria-label="Bulan berikutnya"
            >
              <ChevronRight size={14} />
            </button>
          </div>

          <div className="grid grid-cols-7 gap-1 text-center text-[10px] font-bold text-[#6B7280] dark:text-slate-400">
            {HARI_PENDEK_ID.map((h) => (
              <div key={h} className="py-0.5">{h}</div>
            ))}
          </div>

          <div className="grid grid-cols-7 gap-1 text-center text-xs">
            {calendarDays.map((iso, idx) => {
              if (!iso) return <div key={`empty-${idx}`} />;
              const isSelected = normVal === iso;
              const isToday = toIsoLocal(new Date()) === iso;
              return (
                <button
                  key={iso}
                  type="button"
                  onClick={() => {
                    setText(fmtDateDmy(iso));
                    emitIso(iso);
                    setOpen(false);
                  }}
                  className={`h-7 w-full rounded-lg font-semibold num-mono transition-colors cursor-pointer ${
                    isSelected
                      ? "bg-[#8E0E24] text-white"
                      : isToday
                        ? "border border-[#8E0E24] text-[#8E0E24] dark:text-rose-300 hover:bg-[#FDF2F4] dark:hover:bg-[#8E0E24]/25"
                        : "text-gray-900 hover:bg-[#F3F4F6] dark:text-slate-200 dark:hover:bg-[#1E2536] dark:hover:text-white"
                  }`}
                >
                  {Number(iso.slice(8, 10))}
                </button>
              );
            })}
          </div>

          <div className="pt-2 border-t border-gray-200 dark:border-white/10 flex items-center justify-between gap-2 text-[11px]">
            <button
              type="button"
              onClick={() => {
                const todayIso = toIsoLocal(new Date());
                setText(fmtDateDmy(todayIso));
                emitIso(todayIso);
                setOpen(false);
              }}
              className="px-2.5 py-1 rounded-lg bg-[#FDF2F4] text-[#8E0E24] dark:bg-[#8E0E24]/25 dark:text-rose-200 font-bold cursor-pointer hover:bg-[#FCE7EB] dark:hover:bg-[#8E0E24]/40"
            >
              Hari Ini ({fmtDateDmy(toIsoLocal(new Date()))})
            </button>
            {!required && (
              <button
                type="button"
                onClick={() => {
                  setText("");
                  emitIso("");
                  setOpen(false);
                }}
                className="px-2 py-1 rounded-lg text-[#6B7280] hover:bg-[#F3F4F6] dark:text-slate-300 dark:hover:bg-[#1E2536] cursor-pointer"
              >
                Kosongkan
              </button>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
