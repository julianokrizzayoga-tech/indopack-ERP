import { memo, useState, useMemo } from "react";
import { Search } from "lucide-react";

const OTHERS_KEY = "__LAINNYA__";
const MAX_DONUT_SLICES = 6;
const MIN_SLICE_RATIO = 0.015; // 1.5%

/**
 * CategoryDonutChart
 * Standard Reusable SVG Clean Donut Chart for PT IndoPack Lestari ERP
 * Features:
 * - Anti-flicker SVG: caps visual ring to Top 6 slices (>=1.5%) + 1 "Lainnya" slice,
 *   using stable strokeWidth + CSS transition-opacity (no hit-area jitter, no scrollIntoView)
 * - Complete scrollable right legend (max-h-[330px], custom 6px thin scrollbar) + mini search
 * - Compact center metric + fixed-height exact full-value hover strip
 */
function CategoryDonutChartBase({
  data = [],
  centerLabel = "Total",
  centerValue = "",
  size = 180,
  strokeWidth = 22,
  formatValue = (val) => (typeof val === "number" ? val.toLocaleString("id-ID") : val),
  formatCenterValue = null,
  onSelectItem = null,
  selectedLabel = "",
  maxListHeightClass = "max-h-[330px]",
  fillHeight = false,
  enableSearchThreshold = 6,
  className = "",
}) {
  const [hoveredKey, setHoveredKey] = useState(null);
  const [isCenterHovered, setIsCenterHovered] = useState(false);
  const [legendSearch, setLegendSearch] = useState("");

  const validData = useMemo(
    () =>
      Array.isArray(data)
        ? data.filter((d) => d && typeof d.value === "number" && d.value > 0)
        : [],
    [data]
  );

  const total = useMemo(
    () => validData.reduce((acc, curr) => acc + curr.value, 0),
    [validData]
  );

  // Build visual SVG slices: max 6 top categories (>= 1.5%), rest grouped into 1 "Lainnya" slice
  const { visualSegments, labelToSliceKey, othersBucket } = useMemo(() => {
    const radius = (size - strokeWidth) / 2;
    const circumference = 2 * Math.PI * radius;

    const topItems = [];
    const minorItems = [];
    for (const item of validData) {
      const ratio = total > 0 ? item.value / total : 0;
      if (topItems.length < MAX_DONUT_SLICES && ratio >= MIN_SLICE_RATIO) {
        topItems.push(item);
      } else {
        minorItems.push(item);
      }
    }

    // If all items were <1.5% (edge case), still render up to 6
    if (topItems.length === 0 && minorItems.length > 0) {
      topItems.push(...minorItems.splice(0, MAX_DONUT_SLICES));
    }

    const labelMap = new Map();
    const rawSlices = topItems.map((item) => {
      labelMap.set(item.label, item.label);
      return {
        key: item.label,
        label: item.label,
        value: item.value,
        color: item.color || "#8E0E24",
        isOthers: false,
      };
    });

    let othersInfo = null;
    if (minorItems.length === 1) {
      const only = minorItems[0];
      labelMap.set(only.label, only.label);
      rawSlices.push({
        key: only.label,
        label: only.label,
        value: only.value,
        color: only.color || "#9CA3AF",
        isOthers: false,
      });
    } else if (minorItems.length > 1) {
      const othersVal = minorItems.reduce((s, it) => s + it.value, 0);
      minorItems.forEach((it) => labelMap.set(it.label, OTHERS_KEY));
      othersInfo = {
        key: OTHERS_KEY,
        label: `Lainnya (${minorItems.length})`,
        value: othersVal,
        color: "#9CA3AF",
        isOthers: true,
        count: minorItems.length,
      };
      rawSlices.push(othersInfo);
    }

    let accumulatedPercent = 0;
    const segs = rawSlices.map((s) => {
      const percent = total > 0 ? s.value / total : 0;
      const strokeDasharray = `${percent * circumference} ${circumference}`;
      const strokeDashoffset = -(accumulatedPercent * circumference);
      accumulatedPercent += percent;
      return { ...s, percent, strokeDasharray, strokeDashoffset };
    });

    return { visualSegments: segs, labelToSliceKey: labelMap, othersBucket: othersInfo };
  }, [validData, total, size, strokeWidth]);

  const radius = (size - strokeWidth) / 2;

  const renderCenterAmount = (val) => {
    if (typeof formatCenterValue === "function") return formatCenterValue(val);
    return formatValue(val);
  };

  const displayCenterValue =
    centerValue !== ""
      ? centerValue
      : total > 0
      ? renderCenterAmount(total)
      : "Rp 0";

  const activeItem = useMemo(() => {
    if (!hoveredKey) return null;
    if (hoveredKey === OTHERS_KEY) return othersBucket;
    return validData.find((d) => d.label === hoveredKey) || null;
  }, [hoveredKey, validData, othersBucket]);

  const activeSliceKey = useMemo(() => {
    if (hoveredKey) {
      return hoveredKey === OTHERS_KEY ? OTHERS_KEY : labelToSliceKey.get(hoveredKey) || null;
    }
    if (selectedLabel) {
      return labelToSliceKey.get(selectedLabel) || null;
    }
    return null;
  }, [hoveredKey, selectedLabel, labelToSliceKey]);

  const filteredLegend = useMemo(() => {
    const q = legendSearch.trim().toLowerCase();
    return validData
      .map((item, idx) => ({ item, idx }))
      .filter(({ item }) => !q || String(item.label || "").toLowerCase().includes(q));
  }, [validData, legendSearch]);

  const showSearch = validData.length > enableSearchThreshold;
  const tooltipLabel = activeItem ? activeItem.label : centerLabel;
  const tooltipExact = activeItem ? formatValue(activeItem.value) : formatValue(total);
  const tooltipPct =
    activeItem && total > 0 ? `${((activeItem.value / total) * 100).toFixed(1)}%` : "100%";

  return (
    <div className={`flex flex-col ${fillHeight ? "flex-1 min-h-[340px] lg:min-h-0 lg:relative" : "gap-3"} ${className}`}>
      <div
        className={`flex flex-col sm:flex-row gap-5 ${
          fillHeight
            ? "flex-1 min-h-0 items-center sm:items-stretch lg:absolute lg:inset-0"
            : "items-center"
        }`}
      >
        {/* Donut Graphic + Fixed-Height Exact Nominal Strip */}
        <div className="flex flex-col items-center justify-center shrink-0">
          <div
            className="relative shrink-0"
            style={{ width: size, height: size }}
            onMouseEnter={() => setIsCenterHovered(true)}
            onMouseLeave={() => {
              setIsCenterHovered(false);
              setHoveredKey(null);
            }}
            title={`${tooltipLabel}: ${tooltipExact}`}
          >
            <svg
              width={size}
              height={size}
              viewBox={`0 0 ${size} ${size}`}
              className="transform -rotate-90"
            >
              <circle
                cx={size / 2}
                cy={size / 2}
                r={radius}
                fill="transparent"
                stroke="#F2F4F7"
                strokeWidth={strokeWidth}
              />

              {visualSegments.map((seg) => {
                const isDimmed = Boolean(activeSliceKey) && activeSliceKey !== seg.key;
                return (
                  <circle
                    key={seg.key}
                    cx={size / 2}
                    cy={size / 2}
                    r={radius}
                    fill="transparent"
                    stroke={seg.color}
                    strokeWidth={strokeWidth}
                    strokeDasharray={seg.strokeDasharray}
                    strokeDashoffset={seg.strokeDashoffset}
                    strokeLinecap="butt"
                    className={`transition-opacity duration-150 ${
                      seg.isOthers ? "cursor-default" : "cursor-pointer"
                    } ${isDimmed ? "opacity-30" : "opacity-100"}`}
                    onMouseEnter={() => setHoveredKey(seg.key)}
                    onMouseLeave={() => setHoveredKey(null)}
                    onClick={() => {
                      if (!seg.isOthers) onSelectItem?.(seg.label, seg);
                    }}
                  />
                );
              })}
            </svg>

            {/* Center Label — Compact so it never collides with ring */}
            <div className="absolute inset-0 flex flex-col items-center justify-center pointer-events-none text-center px-5">
              <span className="text-[10px] font-bold text-[#6B7280] uppercase tracking-wider max-w-[104px] truncate leading-tight">
                {activeItem ? activeItem.label : centerLabel}
              </span>
              <span className="text-[15px] font-extrabold text-[#111827] tabular-nums whitespace-nowrap mt-0.5 leading-tight">
                {activeItem ? renderCenterAmount(activeItem.value) : displayCenterValue}
              </span>
              <span
                className={`text-[10px] font-bold text-[#8E0E24] tabular-nums mt-0.5 leading-none h-3 transition-opacity duration-150 ${
                  activeItem && total > 0 ? "opacity-100" : "opacity-0"
                }`}
              >
                {activeItem && total > 0 ? `${((activeItem.value / total) * 100).toFixed(1)}%` : "0%"}
              </span>
            </div>
          </div>

          {/* Exact Full Nominal Strip — Fixed height to prevent layout shift */}
          <div className="mt-2.5 h-[30px] flex items-center justify-center max-w-[205px]">
            {activeItem || isCenterHovered ? (
              <div className="px-2.5 py-1 rounded-lg bg-[#F8F9FA] border border-[#E5E7EB] text-[10.5px] text-[#111827] tabular-nums text-center truncate max-w-full">
                <span className="font-extrabold">{tooltipExact}</span>{" "}
                <span className="text-[#8E0E24] font-bold">({tooltipPct})</span>
              </div>
            ) : (
              <div className="text-[10.5px] text-[#6B7280] tabular-nums whitespace-nowrap">
                Eksak: <strong className="text-[#111827]">{formatValue(total)}</strong>
              </div>
            )}
          </div>
        </div>

        {/* Complete Scrollable Legend List + Mini Search */}
        <div className={`flex-1 w-full min-w-0 flex flex-col gap-2 ${fillHeight ? "min-h-0 h-full" : ""}`}>
          {showSearch && (
            <div className="relative shrink-0">
              <Search size={12} className="absolute left-2.5 top-1/2 -translate-y-1/2 text-[#9CA3AF]" />
              <input
                type="text"
                value={legendSearch}
                onChange={(e) => setLegendSearch(e.target.value)}
                placeholder="Cari kategori..."
                className="w-full pl-7 pr-2.5 py-1.5 rounded-xl bg-[#F5F6F8] border border-[#E5E7EB] text-[11.5px] text-[#111827] focus:outline-none focus:border-[#8E0E24]"
              />
            </div>
          )}

          {validData.length === 0 ? (
            <div className="text-xs text-[#6B7280] italic py-4">Belum ada data komposisi</div>
          ) : filteredLegend.length === 0 ? (
            <div className="text-xs text-[#6B7280] italic py-4 text-center">
              Kategori &ldquo;{legendSearch.trim()}&rdquo; tidak ditemukan.
            </div>
          ) : (
            <div
              className={`${
                fillHeight ? "flex-1 min-h-0 max-h-[360px] lg:max-h-none" : maxListHeightClass
              } overflow-y-auto scrollbar-thin pr-1.5 space-y-0.5`}
            >
              {filteredLegend.map(({ item, idx }) => {
                const sliceKey = labelToSliceKey.get(item.label);
                const isDirectHover = hoveredKey === item.label;
                const isOthersHover = hoveredKey === OTHERS_KEY && sliceKey === OTHERS_KEY;
                const isSelected = Boolean(selectedLabel) && item.label === selectedLabel;
                const isActive = isDirectHover || isOthersHover || isSelected;
                const pct = total > 0 ? ((item.value / total) * 100).toFixed(1) : "0.0";
                return (
                  <button
                    key={`${item.label}-${idx}`}
                    type="button"
                    title={`${item.label}: ${formatValue(item.value)} (${pct}%) — Klik untuk filter tabel`}
                    onMouseEnter={() => setHoveredKey(item.label)}
                    onMouseLeave={() => setHoveredKey(null)}
                    onClick={() => onSelectItem?.(item.label, item)}
                    className={`w-full flex items-center justify-between text-xs py-1.5 px-2 rounded-lg cursor-pointer transition-colors duration-150 text-left ${
                      isActive ? "bg-[#FDF2F4] text-[#8E0E24]" : "hover:bg-[#F9FAFB] text-[#111827]"
                    }`}
                  >
                    <div className="flex items-center gap-2 min-w-0 pr-2">
                      <span
                        className="w-2.5 h-2.5 rounded-full shrink-0"
                        style={{ backgroundColor: item.color || "#8E0E24" }}
                      />
                      <span className="truncate font-medium text-[12px]">
                        {item.label}
                      </span>
                    </div>
                    <div className="flex items-center gap-1.5 shrink-0 tabular-nums">
                      <span className="font-semibold text-[11.5px] text-[#111827]">
                        {renderCenterAmount(item.value)}
                      </span>
                      <span className="text-[10.5px] text-[#6B7280] w-10 text-right">
                        {pct}%
                      </span>
                    </div>
                  </button>
                );
              })}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

const CategoryDonutChart = memo(CategoryDonutChartBase);
export default CategoryDonutChart;
