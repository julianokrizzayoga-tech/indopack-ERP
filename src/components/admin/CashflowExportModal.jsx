import { useState, useMemo } from "react";
import { X, FileSpreadsheet, Printer, Calendar, CheckCircle2 } from "lucide-react";
import { computeCashflowPeriodSummary } from "../../utils/cashflowBalance";
import { exportCashflowPerPeriodeExcel } from "../../utils/excelExport";
import { fmtDateDmy } from "../../utils/dateIndo";
import IndoDateInput from "../shared/IndoDateInput";

const fmtRp = (v) => {
  const n = Math.round(Number(v || 0));
  return `${n < 0 ? "-" : ""}Rp ${Math.abs(n).toLocaleString("id-ID")}`;
};

function toIso(d) {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

function getPresetDates(presetKey) {
  const now = new Date();
  const today = toIso(now);
  if (presetKey === "TODAY") return { from: today, to: today, label: `Hari Ini (${fmtDateDmy(today)})` };
  if (presetKey === "7D") {
    const d = new Date(now);
    d.setDate(d.getDate() - 6);
    return { from: toIso(d), to: today, label: `7 Hari Terakhir (${fmtDateDmy(toIso(d))} s/d ${fmtDateDmy(today)})` };
  }
  if (presetKey === "THIS_MONTH") {
    const start = toIso(new Date(now.getFullYear(), now.getMonth(), 1));
    return { from: start, to: today, label: `Bulan Ini (${start} s/d ${today})` };
  }
  if (presetKey === "LAST_MONTH") {
    const start = toIso(new Date(now.getFullYear(), now.getMonth() - 1, 1));
    const end = toIso(new Date(now.getFullYear(), now.getMonth(), 0));
    return { from: start, to: end, label: `Bulan Lalu (${start} s/d ${end})` };
  }
  if (presetKey === "ALL") {
    return { from: "", to: "", label: "Semua Periode" };
  }
  return { from: "", to: "", label: "Rentang Custom" };
}

export default function CashflowExportModal({
  open,
  onClose,
  transactions = [],
  bankAccounts = [],
}) {
  const [preset, setPreset] = useState("THIS_MONTH");
  const initial = getPresetDates("THIS_MONTH");
  const [dateFrom, setDateFrom] = useState(initial.from);
  const [dateTo, setDateTo] = useState(initial.to);
  const [rekening, setRekening] = useState("ALL");
  const [arah, setArah] = useState("ALL");
  const [downloadedMsg, setDownloadedMsg] = useState("");

  const applyPreset = (key) => {
    setPreset(key);
    setDownloadedMsg("");
    if (key !== "CUSTOM") {
      const r = getPresetDates(key);
      setDateFrom(r.from);
      setDateTo(r.to);
    }
  };

  const summary = useMemo(
    () =>
      computeCashflowPeriodSummary(transactions, bankAccounts, {
        dateFrom,
        dateTo,
        rekening,
        arah,
      }),
    [transactions, bankAccounts, dateFrom, dateTo, rekening, arah]
  );

  if (!open) return null;

  const periodLabel =
    dateFrom && dateTo
      ? `${dateFrom} s/d ${dateTo}`
      : dateFrom
      ? `Mulai ${dateFrom}`
      : dateTo
      ? `Sampai ${dateTo}`
      : "Semua Periode";

  const handleExportExcel = () => {
    const { filename } = exportCashflowPerPeriodeExcel({
      transactions,
      bankAccounts,
      dateFrom,
      dateTo,
      rekening,
      arah,
      periodLabel,
    });
    setDownloadedMsg(`File Excel berhasil diunduh: ${filename}`);
  };

  const handleExportPdf = () => {
    const win = window.open("", "_blank", "width=1024,height=768");
    if (!win) return;
    const esc = (s) =>
      String(s ?? "")
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;");
    const rowsHtml = summary.rows
      .map(
        (r, idx) => `
        <tr>
          <td style="text-align:center">${idx + 1}</td>
          <td>${esc(r._tanggal)}</td>
          <td>${esc(r._kategori)}</td>
          <td>${esc(r._keterangan)}</td>
          <td style="text-align:right;color:#0D8A4E">${r._masuk > 0 ? esc(fmtRp(r._masuk)) : "-"}</td>
          <td style="text-align:right;color:#8E0E24">${r._keluar > 0 ? esc(fmtRp(r._keluar)) : "-"}</td>
          <td style="text-align:right;font-weight:600">${esc(fmtRp(r._saldoBerjalan))}</td>
        </tr>`
      )
      .join("");

    const catHtml = summary.categoryBreakdown
      .map(
        (c) => `
        <tr>
          <td>${c.arah === "MASUK" ? "Pemasukan" : "Pengeluaran"}</td>
          <td>${esc(c.kategori)}</td>
          <td style="text-align:center">${c.count}</td>
          <td style="text-align:right;font-weight:600">${esc(fmtRp(c.total))}</td>
        </tr>`
      )
      .join("");

    win.document.write(`<!doctype html>
<html lang="id"><head><meta charset="utf-8" />
<title>Laporan Cashflow PT IndoPack Lestari — ${esc(periodLabel)}</title>
<style>
  body { font-family: 'Segoe UI', Arial, sans-serif; color: #111827; margin: 24px; font-size: 11px; }
  .header { border-bottom: 3px solid #8E0E24; padding-bottom: 10px; margin-bottom: 16px; display: flex; justify-content: space-between; align-items: flex-end; }
  .header h1 { margin: 0; font-size: 18px; color: #8E0E24; }
  .meta { color: #4B5563; font-size: 11px; margin-top: 4px; }
  .summary-grid { display: grid; grid-template-columns: repeat(5, 1fr); gap: 8px; margin-bottom: 16px; }
  .card { border: 1px solid #E5E7EB; border-radius: 8px; padding: 8px 10px; background: #F9FAFB; }
  .card .lbl { font-size: 9px; text-transform: uppercase; color: #6B7280; font-weight: 700; }
  .card .val { font-size: 13px; font-weight: 700; margin-top: 3px; }
  table { width: 100%; border-collapse: collapse; margin-bottom: 18px; }
  th { background: #8E0E24; color: #fff; text-align: left; padding: 6px 8px; font-size: 10px; }
  td { border-bottom: 1px solid #E5E7EB; padding: 5px 8px; }
  tr:nth-child(even) td { background: #FAFAFA; }
  @media print { body { margin: 10mm; } }
</style></head><body>
  <div class="header">
    <div>
      <h1>PT INDOPACK LESTARI</h1>
      <div class="meta">Laporan Arus Kas Per Periode: <strong>${esc(periodLabel)}</strong> | Rekening: ${esc(rekening === "ALL" ? "Semua Rekening" : rekening)}</div>
    </div>
    <div class="meta">Dicetak: ${esc(new Date().toLocaleString("id-ID"))}</div>
  </div>
  <div class="summary-grid">
    <div class="card"><div class="lbl">Saldo Awal Periode</div><div class="val">${esc(fmtRp(summary.saldoAwalPeriode))}</div></div>
    <div class="card"><div class="lbl">Total Pemasukan</div><div class="val" style="color:#0D8A4E">${esc(fmtRp(summary.totalMasuk))}</div></div>
    <div class="card"><div class="lbl">Total Pengeluaran</div><div class="val" style="color:#8E0E24">${esc(fmtRp(summary.totalKeluar))}</div></div>
    <div class="card"><div class="lbl">Arus Kas Bersih</div><div class="val">${esc(fmtRp(summary.arusKasBersih))}</div></div>
    <div class="card"><div class="lbl">Saldo Akhir Periode</div><div class="val">${esc(fmtRp(summary.saldoAkhirPeriode))}</div></div>
  </div>
  <h3 style="margin:0 0 6px;font-size:13px">1. Rincian Mutasi Arus Kas (${summary.txCount} Transaksi)</h3>
  <table>
    <thead><tr><th style="width:32px;text-align:center">No</th><th style="width:82px">Tanggal</th><th>Kategori</th><th>Keterangan</th><th style="text-align:right">Pemasukan</th><th style="text-align:right">Pengeluaran</th><th style="text-align:right">Saldo Berjalan</th></tr></thead>
    <tbody>
      <tr style="background:#FDF2F4;font-weight:700"><td style="text-align:center">-</td><td>${esc(dateFrom || "-")}</td><td>SALDO AWAL PERIODE</td><td>Saldo akhir sebelum periode terpilih</td><td style="text-align:right">-</td><td style="text-align:right">-</td><td style="text-align:right">${esc(fmtRp(summary.saldoAwalPeriode))}</td></tr>
      ${rowsHtml}
    </tbody>
  </table>
  <h3 style="margin:0 0 6px;font-size:13px">2. Rekap Per Kategori</h3>
  <table>
    <thead><tr><th>Jenis</th><th>Kategori</th><th style="text-align:center">Transaksi</th><th style="text-align:right">Total Nominal</th></tr></thead>
    <tbody>${catHtml}</tbody>
  </table>
  <script>window.onload = () => { window.print(); };</script>
</body></html>`);
    win.document.close();
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/45 p-4 backdrop-blur-[2px]">
      <div className="w-full max-w-2xl max-h-[90vh] overflow-y-auto rounded-2xl bg-white shadow-2xl border border-[#E5E7EB]">
        <div className="sticky top-0 z-10 flex items-center justify-between gap-3 border-b border-[#E5E7EB] bg-white px-6 py-4">
          <div className="flex items-center gap-2.5">
            <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-[#FDF2F4] text-[#8E0E24]">
              <FileSpreadsheet className="h-5 w-5" />
            </div>
            <div>
              <h3 className="text-base font-bold text-[#111827]">Unduh Laporan Cashflow Per Periode</h3>
              <p className="text-xs text-[#6B7280]">
                Ekspor Excel (.xlsx) 2 Sheet (Arus Kas + Rekap Kategori berformula SUM/SUMIFS) &amp; PDF siap cetak.
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="rounded-lg p-1.5 text-[#6B7280] hover:bg-[#F3F4F6] hover:text-[#111827] cursor-pointer"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        <div className="space-y-5 p-6">
          {/* Preset Periode */}
          <div>
            <label className="block text-xs font-semibold text-[#374151] mb-2">Pilih Periode Laporan</label>
            <div className="flex flex-wrap gap-2">
              {[
                { key: "TODAY", label: "Hari Ini" },
                { key: "7D", label: "7 Hari Terakhir" },
                { key: "THIS_MONTH", label: "Bulan Ini" },
                { key: "LAST_MONTH", label: "Bulan Lalu" },
                { key: "ALL", label: "Semua Periode" },
                { key: "CUSTOM", label: "Rentang Custom" },
              ].map((p) => (
                <button
                  key={p.key}
                  type="button"
                  onClick={() => applyPreset(p.key)}
                  className={`h-8 rounded-full px-3.5 text-xs font-semibold transition cursor-pointer ${
                    preset === p.key
                      ? "bg-[#8E0E24] text-white shadow-sm"
                      : "bg-[#F3F4F6] text-[#374151] hover:bg-[#E5E7EB]"
                  }`}
                >
                  {p.label}
                </button>
              ))}
            </div>
          </div>

          {/* Rentang Tanggal Custom */}
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1">
                <Calendar className="inline h-3.5 w-3.5 mr-1 text-[#6B7280]" />
                Dari Tanggal
              </label>
              <IndoDateInput
                value={dateFrom}
                onChange={(iso) => {
                  setPreset("CUSTOM");
                  setDateFrom(iso);
                  setDownloadedMsg("");
                }}
                ariaLabel="Dari Tanggal"
              />
            </div>
            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1">
                <Calendar className="inline h-3.5 w-3.5 mr-1 text-[#6B7280]" />
                Sampai Tanggal
              </label>
              <IndoDateInput
                align="right"
                value={dateTo}
                onChange={(iso) => {
                  setPreset("CUSTOM");
                  setDateTo(iso);
                  setDownloadedMsg("");
                }}
                ariaLabel="Sampai Tanggal"
              />
            </div>
          </div>

          {/* Filter Rekening & Jenis */}
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1">Filter Rekening</label>
              <select
                value={rekening}
                onChange={(e) => setRekening(e.target.value)}
                className="w-full h-10 rounded-xl border border-[#D1D5DB] bg-white px-3 text-sm text-[#111827]"
              >
                <option value="ALL">Semua Rekening Kas &amp; Bank</option>
                {bankAccounts.map((b) => (
                  <option key={b.id} value={b.id}>
                    {b.bank} — {b.nama || b.bank}
                  </option>
                ))}
              </select>
            </div>
            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1">Filter Jenis Mutasi</label>
              <select
                value={arah}
                onChange={(e) => setArah(e.target.value)}
                className="w-full h-10 rounded-xl border border-[#D1D5DB] bg-white px-3 text-sm text-[#111827]"
              >
                <option value="ALL">Semua (Pemasukan &amp; Pengeluaran)</option>
                <option value="MASUK">Hanya Pemasukan</option>
                <option value="KELUAR">Hanya Pengeluaran</option>
              </select>
            </div>
          </div>

          {/* Preview Ringkasan Angka */}
          <div className="rounded-xl border border-[#E5E7EB] bg-[#F9FAFB] p-4 space-y-3">
            <div className="flex items-center justify-between text-xs">
              <span className="font-bold text-[#111827]">Pratinjau Ringkasan ({periodLabel})</span>
              <span className="rounded-full bg-white border border-[#E5E7EB] px-2.5 py-0.5 font-semibold text-[#4B5563]">
                {summary.txCount} transaksi • {summary.categoryBreakdown.length} kategori
              </span>
            </div>
            <div className="grid grid-cols-2 sm:grid-cols-5 gap-2.5">
              <div className="rounded-lg bg-white border border-[#E5E7EB] p-2.5">
                <div className="text-[10px] font-semibold uppercase text-[#6B7280]">Saldo Awal</div>
                <div className="mt-0.5 text-xs font-bold tabular-nums text-[#111827]">{fmtRp(summary.saldoAwalPeriode)}</div>
              </div>
              <div className="rounded-lg bg-white border border-[#E5E7EB] p-2.5">
                <div className="text-[10px] font-semibold uppercase text-[#6B7280]">Pemasukan</div>
                <div className="mt-0.5 text-xs font-bold tabular-nums text-[#0D8A4E]">{fmtRp(summary.totalMasuk)}</div>
              </div>
              <div className="rounded-lg bg-white border border-[#E5E7EB] p-2.5">
                <div className="text-[10px] font-semibold uppercase text-[#6B7280]">Pengeluaran</div>
                <div className="mt-0.5 text-xs font-bold tabular-nums text-[#8E0E24]">{fmtRp(summary.totalKeluar)}</div>
              </div>
              <div className="rounded-lg bg-white border border-[#E5E7EB] p-2.5">
                <div className="text-[10px] font-semibold uppercase text-[#6B7280]">Arus Kas Bersih</div>
                <div className={`mt-0.5 text-xs font-bold tabular-nums ${summary.arusKasBersih >= 0 ? "text-[#0D8A4E]" : "text-[#8E0E24]"}`}>
                  {summary.arusKasBersih > 0 ? "+" : ""}
                  {fmtRp(summary.arusKasBersih)}
                </div>
              </div>
              <div className="rounded-lg bg-[#FDF2F4] border border-[#F5C2C7] p-2.5 col-span-2 sm:col-span-1">
                <div className="text-[10px] font-semibold uppercase text-[#8E0E24]">Saldo Akhir</div>
                <div className="mt-0.5 text-xs font-bold tabular-nums text-[#8E0E24]">{fmtRp(summary.saldoAkhirPeriode)}</div>
              </div>
            </div>
          </div>

          {downloadedMsg && (
            <div className="flex items-center gap-2 rounded-xl border border-emerald-200 bg-emerald-50 px-3.5 py-2.5 text-xs font-semibold text-emerald-800">
              <CheckCircle2 className="h-4 w-4 text-emerald-600 shrink-0" />
              {downloadedMsg}
            </div>
          )}

          {/* Action Buttons */}
          <div className="flex flex-wrap items-center justify-end gap-2.5 pt-1">
            <button
              type="button"
              onClick={onClose}
              className="h-10 rounded-xl border border-[#D1D5DB] bg-white px-4 text-xs font-semibold text-[#374151] hover:bg-[#F3F4F6] cursor-pointer"
            >
              Tutup
            </button>
            <button
              type="button"
              onClick={handleExportPdf}
              className="inline-flex h-10 items-center gap-1.5 rounded-xl border border-[#D1D5DB] bg-white px-4 text-xs font-semibold text-[#111827] hover:bg-[#F9FAFB] cursor-pointer"
            >
              <Printer className="h-4 w-4 text-[#6B7280]" />
              Cetak / Simpan PDF
            </button>
            <button
              type="button"
              onClick={handleExportExcel}
              className="inline-flex h-10 items-center gap-1.5 rounded-xl bg-[#8E0E24] px-5 text-xs font-semibold text-white hover:bg-[#740B1D] shadow-sm cursor-pointer"
            >
              <FileSpreadsheet className="h-4 w-4" />
              Unduh Excel (.xlsx)
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
