import { useMemo, useState } from "react";
import { Calendar, Check, ChevronLeft, ChevronRight, Clock, Copy, Factory, MessageCircle, Pencil, Plus, Settings2, Trash2, UserCheck } from "lucide-react";
import { summarizeMachines } from "../shared/MachineManagerModal";

const MONTH_NAMES_ID = [
  "Januari", "Februari", "Maret", "April", "Mei", "Juni",
  "Juli", "Agustus", "September", "Oktober", "November", "Desember"
];
const DAY_HEADERS = ["Sen", "Sel", "Rab", "Kam", "Jum", "Sab", "Min"];

function pad2(n) {
  return String(n).padStart(2, "0");
}

function toIsoDate(y, mZeroBased, d) {
  return `${y}-${pad2(mZeroBased + 1)}-${pad2(d)}`;
}

function buildCalendarCells(year, monthIndex) {
  const firstDay = new Date(year, monthIndex, 1);
  const offsetMonStart = (firstDay.getDay() + 6) % 7; // 0 = Senin .. 6 = Minggu
  const daysInMonth = new Date(year, monthIndex + 1, 0).getDate();
  const prevMonthDays = new Date(year, monthIndex, 0).getDate();

  const cells = [];
  for (let i = offsetMonStart - 1; i >= 0; i--) {
    const dayNum = prevMonthDays - i;
    const d = new Date(year, monthIndex - 1, dayNum);
    cells.push({
      iso: toIsoDate(d.getFullYear(), d.getMonth(), d.getDate()),
      day: dayNum,
      inCurrentMonth: false
    });
  }
  for (let d = 1; d <= daysInMonth; d++) {
    cells.push({
      iso: toIsoDate(year, monthIndex, d),
      day: d,
      inCurrentMonth: true
    });
  }
  while (cells.length % 7 !== 0) {
    const nextIdx = cells.length - (offsetMonStart + daysInMonth) + 1;
    const d = new Date(year, monthIndex + 1, nextIdx);
    cells.push({
      iso: toIsoDate(d.getFullYear(), d.getMonth(), d.getDate()),
      day: nextIdx,
      inCurrentMonth: false
    });
  }
  return cells;
}

export function formatWhatsAppScheduleNote(dateIso, daySchedules = []) {
  const list = [...daySchedules].sort((a, b) => String(a.jamMulai || "").localeCompare(String(b.jamMulai || "")));
  const lines = [
    "*JADWAL PRODUKSI PT INDOPACK LESTARI*",
    `Tanggal: ${dateIso}`,
    `Total Tugas: ${list.length} jadwal`,
    ""
  ];
  if (list.length === 0) {
    lines.push("_Belum ada jadwal produksi tercatat untuk tanggal ini._");
    return lines.join("\n");
  }
  list.forEach((s, idx) => {
    const tag = s.jenis === "WO" ? "Work Order" : "Jadwal Manual";
    lines.push(`${idx + 1}. *[${s.jamMulai} - ${s.jamSelesai}] ${s.judul}* (${tag})`);
    lines.push(`   Mesin: ${s.mesin || "-"} | Operator: ${s.operatorName || "-"}`);
    if (Number(s.targetQty || 0) > 0) {
      lines.push(`   Target: ${Number(s.targetQty).toLocaleString("id-ID")} pcs | Status: ${s.status}`);
    } else {
      lines.push(`   Mode: Setting / Persiapan / Sampel | Status: ${s.status}`);
    }
    if (s.catatan) {
      lines.push(`   Catatan: ${s.catatan}`);
    }
  });
  return lines.join("\n");
}

export default function ProductionCalendarView({
  schedules = [],
  machines = [],
  selectedDate,
  onSelectDate,
  onOpenCreateSchedule,
  onEditSchedule,
  onDeleteSchedule,
  onOpenManageMachines,
  isOperator = false
}) {
  const { activeMachines, activeNames, totalJamHarian } = useMemo(() => summarizeMachines(machines), [machines]);
  const machineFilterOptions = useMemo(
    () => Array.from(new Set([...activeNames, "Packing / QC", "Gudang / Persiapan"])),
    [activeNames]
  );
  const todayIso = new Date().toISOString().slice(0, 10);
  const initDateObj = selectedDate ? new Date(`${selectedDate}T00:00:00`) : new Date();
  const [cursorYear, setCursorYear] = useState(initDateObj.getFullYear());
  const [cursorMonth, setCursorMonth] = useState(initDateObj.getMonth());
  const [machineFilter, setMachineFilter] = useState("ALL");
  const [copied, setCopied] = useState(false);

  const visibleSchedules = useMemo(() => {
    if (machineFilter === "ALL") return schedules;
    return schedules.filter((s) => String(s.mesin || "").toLowerCase() === machineFilter.toLowerCase());
  }, [schedules, machineFilter]);

  const byDateMap = useMemo(() => {
    const map = new Map();
    visibleSchedules.forEach((s) => {
      const iso = String(s.tanggal || "").slice(0, 10);
      if (!iso) return;
      if (!map.has(iso)) map.set(iso, []);
      map.get(iso).push(s);
    });
    for (const arr of map.values()) {
      arr.sort((a, b) => String(a.jamMulai || "").localeCompare(String(b.jamMulai || "")));
    }
    return map;
  }, [visibleSchedules]);

  const cells = useMemo(() => buildCalendarCells(cursorYear, cursorMonth), [cursorYear, cursorMonth]);
  const selectedList = byDateMap.get(selectedDate) || [];
  const waNoteText = useMemo(() => formatWhatsAppScheduleNote(selectedDate, selectedList), [selectedDate, selectedList]);

  const shiftMonth = (delta) => {
    const d = new Date(cursorYear, cursorMonth + delta, 1);
    setCursorYear(d.getFullYear());
    setCursorMonth(d.getMonth());
  };

  const jumpToday = () => {
    const now = new Date();
    setCursorYear(now.getFullYear());
    setCursorMonth(now.getMonth());
    onSelectDate?.(todayIso);
  };

  const handleCopyNote = async () => {
    try {
      await navigator.clipboard.writeText(waNoteText);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      // Fallback ignored if clipboard blocked
    }
  };

  const handleShareWa = () => {
    const url = `https://wa.me/?text=${encodeURIComponent(waNoteText)}`;
    window.open(url, "_blank", "noopener,noreferrer");
  };

  return (
    <div className="space-y-4">
      {/* Header Kalender #15 */}
      <div className="bento-card p-4 flex flex-wrap items-center justify-between gap-3">
        <div className="flex flex-wrap items-center gap-2">
          <div className="flex items-center gap-1">
            <button type="button" onClick={() => shiftMonth(-1)} className="btn-secondary p-2" aria-label="Bulan sebelumnya">
              <ChevronLeft size={14} />
            </button>
            <div className="px-3 py-1.5 text-sm font-extrabold text-[#111827] min-w-[165px] text-center">
              {MONTH_NAMES_ID[cursorMonth]} {cursorYear}
            </div>
            <button type="button" onClick={() => shiftMonth(1)} className="btn-secondary p-2" aria-label="Bulan berikutnya">
              <ChevronRight size={14} />
            </button>
          </div>
          <button type="button" onClick={jumpToday} className="btn-secondary py-1.5 px-3 text-xs">
            Hari Ini
          </button>
          <select
            className="bento-input py-1.5 px-3 text-xs w-auto"
            value={machineFilter}
            onChange={(e) => setMachineFilter(e.target.value)}
          >
            <option value="ALL">Semua Mesin ({activeMachines.length} Aktif)</option>
            {machineFilterOptions.map((m) => (
              <option key={m} value={m}>{m}</option>
            ))}
          </select>
          <span className="px-2.5 py-1 rounded-full bg-[#F5F6F8] border border-[#E5E7EB] text-[11px] font-bold text-[#4B5563] num-mono">
            {activeMachines.length} Mesin · {totalJamHarian} jam/hari
          </span>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          {!isOperator && onOpenManageMachines && (
            <button type="button" onClick={onOpenManageMachines} className="btn-secondary py-1.5 px-3 text-xs">
              <Settings2 size={13} /> Kelola Mesin
            </button>
          )}
          <button type="button" onClick={handleCopyNote} className="btn-secondary py-1.5 px-3 text-xs">
            {copied ? <Check size={13} className="text-[#0C844B]" /> : <Copy size={13} />}
            <span>{copied ? "Note Tersalin" : "Salin Note"}</span>
          </button>
          <button
            type="button"
            onClick={handleShareWa}
            className="inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-full bg-[#ECFDF3] hover:bg-[#D1FAE5] border border-[#BBF7D0] text-[#0C844B] text-xs font-bold cursor-pointer"
          >
            <MessageCircle size={13} /> Bagikan Jadwal ke WA
          </button>
          {!isOperator && (
            <button
              type="button"
              onClick={() => onOpenCreateSchedule?.(selectedDate)}
              className="btn-brand py-1.5 px-3.5 text-xs"
            >
              <Plus size={14} /> Tambah Jadwal Manual
            </button>
          )}
        </div>
      </div>

      {/* Split View Kalender (7) + Detail Tanggal & Pratinjau WA (5) */}
      <div className="grid grid-cols-1 xl:grid-cols-12 gap-4 items-start">
        <section className="xl:col-span-7 bento-card overflow-hidden">
          <div className="grid grid-cols-7 border-b border-[#E5E7EB] bg-[#F5F6F8]">
            {DAY_HEADERS.map((d) => (
              <div key={d} className="py-2.5 text-center text-[11px] font-bold uppercase text-[#6B7280]">
                {d}
              </div>
            ))}
          </div>

          <div className="grid grid-cols-7 divide-x divide-y divide-[#E5E7EB]">
            {cells.map((cell) => {
              const dayItems = byDateMap.get(cell.iso) || [];
              const isSelected = cell.iso === selectedDate;
              const isToday = cell.iso === todayIso;
              return (
                <button
                  key={cell.iso}
                  type="button"
                  onClick={() => onSelectDate?.(cell.iso)}
                  className={`min-h-[92px] p-2 text-left flex flex-col justify-between transition-colors cursor-pointer ${
                    isSelected
                      ? "bg-[#FDF2F4] ring-2 ring-inset ring-[#8E0E24]"
                      : cell.inCurrentMonth
                        ? "bg-white hover:bg-[#F8F9FA]"
                        : "bg-[#F5F6F8]/60 text-[#6B7280]/70 hover:bg-[#F2F4F7]"
                  }`}
                >
                  <div className="flex items-center justify-between gap-1 w-full">
                    <span className={`inline-flex h-6 w-6 items-center justify-center rounded-full text-xs num-mono font-bold ${
                      isToday
                        ? "bg-[#8E0E24] text-white"
                        : isSelected
                          ? "text-[#8E0E24]"
                          : cell.inCurrentMonth
                            ? "text-[#111827]"
                            : "text-[#6B7280]"
                    }`}>
                      {cell.day}
                    </span>

                    {dayItems.length > 0 && (
                      <span className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-full bg-[#FDF2F4] border border-[#F5C2C7] text-[10px] font-bold num-mono text-[#8E0E24]">
                        <span className="h-1.5 w-1.5 rounded-full bg-[#8E0E24]" />
                        {dayItems.length}
                      </span>
                    )}
                  </div>

                  <div className="space-y-1 w-full mt-1">
                    {dayItems.slice(0, 2).map((item) => (
                      <div
                        key={item.id}
                        className={`truncate rounded-[6px] px-1.5 py-0.5 text-[10px] font-semibold ${
                          item.jenis === "WO"
                            ? "bg-[#EFF6FF] text-[#1D4ED8]"
                            : "bg-[#FDF2F4] text-[#8E0E24]"
                        }`}
                      >
                        {item.jamMulai} {item.judul}
                      </div>
                    ))}
                    {dayItems.length > 2 && (
                      <div className="text-[9.5px] font-bold text-[#6B7280] pl-1">
                        +{dayItems.length - 2} jadwal lagi
                      </div>
                    )}
                  </div>
                </button>
              );
            })}
          </div>
        </section>

        {/* Panel Kanan: Detail Tanggal + Pratinjau Note WA */}
        <aside className="xl:col-span-5 space-y-4">
          <div className="bento-card p-5 space-y-3">
            <div className="flex flex-wrap items-center justify-between gap-2 pb-2.5 border-b border-[#E5E7EB]">
              <div>
                <div className="text-[10.5px] font-bold uppercase text-[#6B7280] flex items-center gap-1">
                  <Calendar size={12} className="text-[#8E0E24]" /> Detail Jadwal Tanggal
                </div>
                <h3 className="text-base font-extrabold text-[#111827] num-mono mt-0.5">{selectedDate}</h3>
              </div>

              {!isOperator && (
                <button
                  type="button"
                  onClick={() => onOpenCreateSchedule?.(selectedDate)}
                  className="btn-brand py-1.5 px-3 text-xs"
                >
                  <Plus size={13} /> Tambah Jadwal Manual
                </button>
              )}
            </div>

            {selectedList.length === 0 ? (
              <div className="py-8 text-center space-y-2">
                <div className="text-xs text-[#6B7280]">Belum ada jadwal produksi pada tanggal {selectedDate}.</div>
                {!isOperator && (
                  <button
                    type="button"
                    onClick={() => onOpenCreateSchedule?.(selectedDate)}
                    className="btn-secondary text-xs py-1.5 px-3"
                  >
                    <Plus size={13} /> Jadwalkan Shift / Sampel Sekarang
                  </button>
                )}
              </div>
            ) : (
              <div className="space-y-2.5">
                {selectedList.map((s) => (
                  <div key={s.id} className="rounded-[12px] border border-[#E5E7EB] bg-[#F8F9FA] p-3.5 space-y-2 text-xs">
                    <div className="flex items-start justify-between gap-2">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full bg-white border border-[#E5E7EB] num-mono font-bold text-[#111827] text-[11px]">
                          <Clock size={11} className="text-[#8E0E24]" /> {s.jamMulai} – {s.jamSelesai}
                        </span>
                        <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-bold ${
                          s.jenis === "WO" ? "bg-[#EFF6FF] text-[#1D4ED8]" : "bg-[#FDF2F4] text-[#8E0E24]"
                        }`}>
                          {s.jenis === "WO" ? "Work Order" : "Manual / Sampel"}
                        </span>
                        <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-bold ${
                          s.status === "SELESAI"
                            ? "bg-[#ECFDF3] text-[#0C844B]"
                            : s.status === "BERJALAN"
                              ? "bg-[#FEF3C7] text-[#B45309]"
                              : "bg-[#F2F4F7] text-[#4B5563]"
                        }`}>
                          {s.status}
                        </span>
                      </div>

                      {!isOperator && (
                        <div className="flex items-center gap-1 shrink-0">
                          <button
                            type="button"
                            onClick={() => onEditSchedule?.(s)}
                            className="p-1 rounded-lg text-[#6B7280] hover:text-[#111827] hover:bg-white cursor-pointer"
                            title="Ubah jadwal"
                          >
                            <Pencil size={13} />
                          </button>
                          <button
                            type="button"
                            onClick={() => onDeleteSchedule?.(s.id)}
                            className="p-1 rounded-lg text-[#6B7280] hover:text-[#8E0E24] hover:bg-[#FDF2F4] cursor-pointer"
                            title="Hapus jadwal"
                          >
                            <Trash2 size={13} />
                          </button>
                        </div>
                      )}
                    </div>

                    <div className="font-bold text-sm text-[#111827]">{s.judul}</div>

                    <div className="flex flex-wrap items-center gap-3 text-[11px] text-[#4B5563]">
                      <span className="inline-flex items-center gap-1 font-semibold">
                        <Factory size={12} className="text-[#8E0E24]" /> {s.mesin}
                      </span>
                      <span className="inline-flex items-center gap-1 font-semibold">
                        <UserCheck size={12} className="text-[#0C844B]" /> {s.operatorName}
                      </span>
                      {Number(s.targetQty || 0) > 0 && (
                        <span className="num-mono font-bold text-[#111827]">
                          Target: {Number(s.targetQty).toLocaleString("id-ID")} pcs
                        </span>
                      )}
                    </div>

                    {s.catatan && (
                      <div className="rounded-lg bg-white border border-[#E5E7EB] px-2.5 py-1.5 text-[11px] text-[#4B5563]">
                        <span className="font-semibold text-[#111827]">Catatan:</span> {s.catatan}
                      </div>
                    )}
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* Pratinjau Note WhatsApp */}
          <div className="bento-card p-5 space-y-3">
            <div className="flex items-center justify-between gap-2">
              <div>
                <h4 className="text-sm font-extrabold text-[#111827]">Pratinjau Note WhatsApp</h4>
                <p className="text-[11px] text-[#6B7280]">Otomatis terformat mencakup jadwal manual, jam kerja &amp; catatan</p>
              </div>
              <div className="flex items-center gap-1.5">
                <button type="button" onClick={handleCopyNote} className="btn-secondary py-1 px-2.5 text-[11px]">
                  {copied ? <Check size={12} className="text-[#0C844B]" /> : <Copy size={12} />}
                  <span>{copied ? "Tersalin" : "Salin Note"}</span>
                </button>
                <button
                  type="button"
                  onClick={handleShareWa}
                  className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-[#0C844B] text-white text-[11px] font-bold cursor-pointer"
                >
                  <MessageCircle size={12} /> Bagikan ke WA
                </button>
              </div>
            </div>

            <pre className="rounded-[12px] border border-[#E5E7EB] bg-[#F8F9FA] p-3 text-[11px] text-[#111827] whitespace-pre-wrap font-sans leading-relaxed max-h-60 overflow-y-auto">
              {waNoteText}
            </pre>
          </div>
        </aside>
      </div>
    </div>
  );
}
