import { Calendar } from "lucide-react";
import { PERIOD_PRESETS } from "../../utils/periodFilter";
import IndoDateInput from "./IndoDateInput";

export default function PeriodFilterBar({
  period = "today",
  onPeriodChange,
  customStart = "",
  customEnd = "",
  onCustomChange,
  presets = PERIOD_PRESETS,
}) {
  return (
    <div className="flex flex-wrap items-center gap-1.5">
      <span className="inline-flex items-center gap-1 text-[11px] font-bold text-[#6B7280] dark:text-[#9CA3AF] mr-1">
        <Calendar size={12} className="text-[#8E0E24]" /> Periode:
      </span>
      {presets.map((p) => {
        const active = period === p.id;
        return (
          <button
            key={p.id}
            type="button"
            onClick={() => onPeriodChange?.(p.id)}
            className={`px-2.5 py-1 rounded-full text-[11px] font-bold border transition-colors cursor-pointer whitespace-nowrap ${
              active
                ? "bg-[#8E0E24] text-white border-[#8E0E24]"
                : "bg-white text-[#374151] border-[#E5E7EB] hover:border-[#8E0E24]/50 dark:bg-[#1F2937] dark:text-[#D1D5DB] dark:border-[#374151]"
            }`}
          >
            {p.label}
          </button>
        );
      })}
      {period === "custom" && (
        <div className="flex flex-wrap items-center gap-1.5 ml-1">
          <IndoDateInput
            size="sm"
            value={customStart}
            onChange={(iso) => onCustomChange?.({ start: iso, end: customEnd || iso })}
            className="w-[140px]"
            ariaLabel="Tanggal mulai"
          />
          <span className="text-[11px] text-[#6B7280] dark:text-[#9CA3AF]">s/d</span>
          <IndoDateInput
            size="sm"
            value={customEnd}
            onChange={(iso) => onCustomChange?.({ start: customStart || iso, end: iso })}
            className="w-[140px]"
            ariaLabel="Tanggal akhir"
          />
        </div>
      )}
    </div>
  );
}
