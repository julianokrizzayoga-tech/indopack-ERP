import { useState, useMemo } from "react";
import { isSaldoAwalTx, isVoidTx } from "../../utils/cashflowBalance";

const BULAN_ID = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"];

export function fmtCompactRp(val, { fixedDecimalMillion = false } = {}) {
  const n = Number(val) || 0;
  const abs = Math.abs(n);
  const sign = n < 0 ? "-" : "";
  if (abs >= 1_000_000_000) {
    const v = (abs / 1_000_000_000).toFixed(1).replace(".", ",");
    return `${sign}Rp ${v} M`;
  }
  if (abs >= 1_000_000) {
    const raw = (abs / 1_000_000).toFixed(1);
    const v = (fixedDecimalMillion ? raw : raw.replace(/\.0$/, "")).replace(".", ",");
    return `${sign}Rp ${v} jt`;
  }
  if (abs >= 1_000) {
    const v = Math.round(abs / 1_000).toLocaleString("id-ID");
    return `${sign}Rp ${v} rb`;
  }
  return `${sign}Rp ${Math.round(abs).toLocaleString("id-ID")}`;
}

const fmtFullRp = (val) => {
  const n = Math.round(Number(val) || 0);
  return `${n < 0 ? "-" : ""}Rp ${Math.abs(n).toLocaleString("id-ID")}`;
};

function formatPeriodLabel(isoDate, mode) {
  const clean = String(isoDate || "").slice(0, 10);
  const m = clean.match(/^(\d{4})-(\d{2})(?:-(\d{2}))?/);
  if (!m) return { key: clean || "Lainnya", label: clean || "Lainnya", fullLabel: clean || "Lainnya" };
  const year = m[1];
  const monthIdx = Math.max(0, Math.min(11, Number(m[2]) - 1));
  const monthName = BULAN_ID[monthIdx];
  const day = Number(m[3] || 1);

  if (mode === "HARIAN") {
    return {
      key: clean,
      label: `${day} ${monthName}`,
      fullLabel: `${day} ${monthName} ${year}`,
    };
  }
  if (mode === "MINGGUAN") {
    const weekNum = Math.min(5, Math.ceil(day / 7));
    const startDay = (weekNum - 1) * 7 + 1;
    const endDay = Math.min(31, weekNum * 7);
    return {
      key: `${year}-${m[2]}-W${weekNum}`,
      label: `M${weekNum} ${monthName}`,
      fullLabel: `Minggu ${weekNum} (${startDay}–${endDay} ${monthName} ${year})`,
    };
  }
  return {
    key: `${year}-${m[2]}`,
    label: `${monthName} ${year}`,
    fullLabel: `${monthName} ${year}`,
  };
}

function computeTightYAxis(maxVal) {
  if (!maxVal || maxVal <= 0) {
    return { axisMax: 100_000, ticks: [100_000, 80_000, 60_000, 40_000, 20_000, 0] };
  }
  const intervals = 5;
  const targetMax = maxVal * 1.1;
  const rawStep = targetMax / intervals;
  const exp = Math.pow(10, Math.floor(Math.log10(rawStep)));
  const frac = rawStep / exp;
  const niceFracs = [1, 1.2, 1.5, 2, 2.5, 3, 3.5, 4, 5, 6, 7, 8, 9, 10];
  const picked = niceFracs.find((f) => f >= frac) || 10;
  const step = Math.round(picked * exp);
  const axisMax = step * intervals;
  const ticks = [];
  for (let i = intervals; i >= 0; i--) {
    ticks.push(step * i);
  }
  return { axisMax, ticks };
}

export default function CashflowBarChart({ transactions = [], dateFilterSlot = null, saldoAwal = 0, summaryOverride = null }) {
  const [granularity, setGranularity] = useState("BULANAN"); // HARIAN | MINGGUAN | BULANAN
  const [selectedKey, setSelectedKey] = useState(null);

  const series = useMemo(() => {
    const map = new Map();
    for (const t of transactions) {
      if (isVoidTx(t) || isSaldoAwalTx(t)) continue;
      const kat = String(t.kategori || t.category || "");
      if (kat.toLowerCase().includes("transfer antar")) continue;
      const rawDate = String(t.tanggal || t.date || "").slice(0, 10);
      const { key, label, fullLabel } = formatPeriodLabel(rawDate, granularity);
      const cur = map.get(key) || { key, label, fullLabel, masuk: 0, keluar: 0 };
      const nom = Math.max(0, Number(t.nominal ?? t.amount ?? 0));
      const isIn = t.type === "in" || t.type === "income" || String(t.tipe || "").toUpperCase() === "MASUK";
      if (isIn) cur.masuk += nom;
      else cur.keluar += nom;
      map.set(key, cur);
    }
    const maxBuckets = granularity === "HARIAN" ? 10 : granularity === "MINGGUAN" ? 8 : 6;
    return Array.from(map.values())
      .sort((a, b) => a.key.localeCompare(b.key))
      .slice(-maxBuckets);
  }, [transactions, granularity]);

  const totals = useMemo(() => {
    const masuk = series.reduce((s, d) => s + d.masuk, 0);
    const keluar = series.reduce((s, d) => s + d.keluar, 0);
    const saldoAwalNum = Number(saldoAwal || 0);
    if (summaryOverride && typeof summaryOverride === "object") {
      const ovMasuk = Number(summaryOverride.masuk ?? masuk + saldoAwalNum);
      const ovKeluar = Number(summaryOverride.keluar ?? keluar);
      const ovNet = Number(summaryOverride.net ?? (ovMasuk - ovKeluar));
      const ovSaldoAwal = Number(summaryOverride.saldoAwal ?? saldoAwalNum);
      return { masuk: ovMasuk, keluar: ovKeluar, net: ovNet, saldoAwal: ovSaldoAwal };
    }
    const totalMasukWithOpening = masuk + saldoAwalNum;
    return {
      masuk: totalMasukWithOpening,
      keluar,
      net: totalMasukWithOpening - keluar,
      saldoAwal: saldoAwalNum,
    };
  }, [series, saldoAwal, summaryOverride]);

  const { axisMax, ticks: yTicks } = useMemo(() => {
    const rawMax = Math.max(0, ...series.flatMap((d) => [d.masuk, d.keluar]));
    return computeTightYAxis(rawMax);
  }, [series]);

  // Strip detail permanen: default ke periode terbaru (mis. Nov 2026), selalu tampil tanpa layout jump
  const activeItem = useMemo(() => {
    if (series.length === 0) return null;
    if (selectedKey) {
      const found = series.find((d) => d.key === selectedKey);
      if (found) return found;
    }
    return series[series.length - 1];
  }, [series, selectedKey]);

  const activeNet = activeItem ? activeItem.masuk - activeItem.keluar : 0;

  return (
    <div className="bento-card p-5 flex flex-col h-full">
      {/* Header + Date Range Filter + Granularity Switcher */}
      <div className="flex flex-wrap items-center justify-between gap-2.5 min-w-0">
        <div className="min-w-0">
          <h3 className="text-sm font-extrabold text-[#111827] truncate">Pemasukan vs Pengeluaran</h3>
          <p className="text-xs text-[#6B7280] truncate">
            Perbandingan arus kas operasional (di luar transfer antarrekening)
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2 shrink-0 max-w-full">
          {dateFilterSlot}
          <div className="inline-flex items-center rounded-full bg-[#F3F4F6] p-0.5 text-[11px] font-bold shrink-0 max-w-full">
          {[
            { id: "HARIAN", label: "Harian" },
            { id: "MINGGUAN", label: "Mingguan" },
            { id: "BULANAN", label: "Bulanan" },
          ].map((opt) => (
            <button
              key={opt.id}
              type="button"
              onClick={() => {
                setGranularity(opt.id);
                setSelectedKey(null);
              }}
              className={`px-2.5 py-1 rounded-full cursor-pointer transition-colors whitespace-nowrap ${
                granularity === opt.id
                  ? "bg-white text-[#8E0E24] shadow-xs"
                  : "text-[#6B7280] hover:text-[#111827]"
              }`}
            >
              {opt.label}
            </button>
          ))}
          </div>
        </div>
      </div>

      {/* 3 Badge Ringkasan Angka Nyata Periode Terpilih */}
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5 mt-3.5">
        <div className="px-3 py-2 rounded-xl bg-[#ECFDF3] border border-[#A7F3D0] dark:bg-[#0D281E] dark:border-[#164E38]">
          <div className="text-[10px] font-bold uppercase text-[#0D8A4E] dark:text-[#34D399]">Total Pemasukan</div>
          <div className="text-xs sm:text-sm font-extrabold text-[#0D8A4E] dark:text-[#34D399] tabular-nums mt-0.5">
            {fmtFullRp(totals.masuk)}
          </div>
          {totals.saldoAwal > 0 && (
            <div className="text-[10px] font-medium text-[#0D8A4E]/80 dark:text-[#34D399]/80 mt-0.5 tabular-nums">
              Termasuk Saldo Awal {fmtFullRp(totals.saldoAwal)}
            </div>
          )}
        </div>
        <div className="px-3 py-2 rounded-xl bg-[#FDF2F4] border border-[#FECDD3]">
          <div className="text-[10px] font-bold uppercase text-[#8E0E24]">Total Pengeluaran</div>
          <div className="text-xs sm:text-sm font-extrabold text-[#8E0E24] tabular-nums mt-0.5">
            {fmtFullRp(totals.keluar)}
          </div>
        </div>
        <div className="px-3 py-2 rounded-xl bg-[#F9FAFB] border border-[#E5E7EB]">
          <div className="text-[10px] font-bold uppercase text-[#6B7280]">Selisih Bersih</div>
          <div
            className={`text-xs sm:text-sm font-extrabold tabular-nums mt-0.5 ${
              totals.net >= 0 ? "text-[#0D8A4E]" : "text-[#8E0E24]"
            }`}
          >
            {totals.net >= 0 ? "+" : ""}
            {fmtFullRp(totals.net)}
          </div>
        </div>
      </div>

      {/* Area Grafik + Strip Detail Periode Permanen */}
      {series.length === 0 ? (
        <div className="mt-4 h-52 flex items-center justify-center text-xs text-[#6B7280] border border-dashed border-[#E5E7EB] rounded-xl">
          Belum ada data arus kas untuk ditampilkan pada grafik.
        </div>
      ) : (
        <div className="mt-4 space-y-3">
          {/* Strip Detail Periode Permanen (tidak pernah hilang / lompat layout) */}
          {activeItem && (
            <div className="bg-[#F8F9FA] border border-[#E5E7EB] text-[#111827] rounded-xl px-4 py-2.5 text-xs flex flex-wrap items-center justify-between gap-2">
              <div className="flex items-center gap-2">
                <span className="w-2 h-2 rounded-full bg-[#8E0E24] shrink-0" />
                <span className="font-extrabold text-[#111827]">{activeItem.fullLabel}</span>
              </div>
              <div className="flex flex-wrap items-center gap-x-4 gap-y-1 tabular-nums">
                <span className="text-[#0D8A4E] font-bold">
                  Masuk: {fmtFullRp(activeItem.masuk)}
                </span>
                <span className="text-[#8E0E24] font-bold">
                  Keluar: {fmtFullRp(activeItem.keluar)}
                </span>
                <span className={`font-extrabold ${activeNet >= 0 ? "text-[#0D8A4E]" : "text-[#8E0E24]"}`}>
                  Bersih: {activeNet >= 0 ? "+" : ""}
                  {fmtFullRp(activeNet)}
                </span>
              </div>
            </div>
          )}

          {/* Plot Grafik dengan Y-Axis + Dashed Gridlines + Label Konsisten (Tinggi 330px) */}
          <div className="flex gap-2">
            {/* Y-Axis */}
            <div className="w-16 sm:w-20 shrink-0 h-[330px] min-h-[330px] flex flex-col justify-between text-right pr-2 pb-0.5">
              {yTicks.map((tick, idx) => (
                <span key={idx} className="text-[10.5px] font-semibold text-[#6B7280] tabular-nums leading-none">
                  {fmtCompactRp(tick)}
                </span>
              ))}
            </div>

            {/* Plot Area */}
            <div className="flex-1 min-w-0">
              <div className="relative h-[330px] min-h-[330px] border-b border-[#E5E7EB]">
                {/* Horizontal Dashed Gridlines */}
                <div className="absolute inset-0 flex flex-col justify-between pointer-events-none">
                  {yTicks.map((_, idx) => (
                    <div
                      key={idx}
                      className={`w-full ${idx < yTicks.length - 1 ? "border-t border-dashed border-[#F3F4F6]" : ""}`}
                    />
                  ))}
                </div>

                {/* Bars */}
                <div className="relative z-10 h-full flex items-end justify-around gap-2 px-2">
                  {series.map((d) => {
                    const masukPct = axisMax > 0 ? Math.min(94, (d.masuk / axisMax) * 100) : 0;
                    const keluarPct = axisMax > 0 ? Math.min(94, (d.keluar / axisMax) * 100) : 0;
                    const isFocused = activeItem?.key === d.key;
                    return (
                      <div key={d.key} className="flex-1 h-full flex items-end justify-center min-w-0">
                        <div
                          onMouseEnter={() => setSelectedKey(d.key)}
                          onClick={() => setSelectedKey(d.key)}
                          className={`max-w-[140px] w-full mx-auto h-full flex items-end justify-center gap-2.5 px-2 rounded-xl cursor-pointer transition-colors ${
                            isFocused ? "bg-[#FDF2F4]/60" : "hover:bg-[#FDF2F4]/35"
                          }`}
                        >
                          {/* Bar Pemasukan */}
                          <div className="flex flex-col items-center justify-end h-full flex-1 min-w-0">
                            {d.masuk > 0 && (
                              <span className="text-[11px] font-semibold text-[#0D8A4E] tabular-nums whitespace-nowrap mb-1 leading-none">
                                {fmtCompactRp(d.masuk, { fixedDecimalMillion: true })}
                              </span>
                            )}
                            <div
                              style={{ height: d.masuk > 0 ? `${Math.max(4, masukPct)}%` : "2px" }}
                              className="w-full max-w-[36px] rounded-t-md bg-[#0D8A4E] transition-all duration-200"
                            />
                          </div>

                          {/* Bar Pengeluaran */}
                          <div className="flex flex-col items-center justify-end h-full flex-1 min-w-0">
                            {d.keluar > 0 && (
                              <span className="text-[11px] font-semibold text-[#8E0E24] tabular-nums whitespace-nowrap mb-1 leading-none">
                                {fmtCompactRp(d.keluar, { fixedDecimalMillion: true })}
                              </span>
                            )}
                            <div
                              style={{ height: d.keluar > 0 ? `${Math.max(4, keluarPct)}%` : "2px" }}
                              className="w-full max-w-[36px] rounded-t-md bg-[#8E0E24] transition-all duration-200"
                            />
                          </div>
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>

              {/* X-Axis Labels */}
              <div className="flex items-center justify-around gap-2 px-2 pt-2">
                {series.map((d) => (
                  <div
                    key={d.key}
                    className={`flex-1 text-center text-[11px] font-semibold tabular-nums truncate ${
                      activeItem?.key === d.key ? "text-[#8E0E24] font-extrabold" : "text-[#6B7280]"
                    }`}
                  >
                    {d.label}
                  </div>
                ))}
              </div>
            </div>
          </div>

          {/* Legend */}
          <div className="flex flex-wrap items-center justify-between gap-2 pt-2.5 border-t border-[#F3F4F6] text-[11px] text-[#6B7280]">
            <span>Arahkan kursor atau klik periode untuk memperbarui rincian</span>
            <div className="flex items-center gap-3 font-semibold">
              <span className="inline-flex items-center gap-1.5">
                <span className="w-2.5 h-2.5 rounded-full bg-[#0D8A4E]" /> Pemasukan
              </span>
              <span className="inline-flex items-center gap-1.5">
                <span className="w-2.5 h-2.5 rounded-full bg-[#8E0E24]" /> Pengeluaran
              </span>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
