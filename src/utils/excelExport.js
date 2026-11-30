import * as XLSX from "xlsx";
import { buildIndopackWorkbook, applyCleanCorporateSheetStyle } from "./indopackExcelTemplate.js";
import { computeCashflowPeriodSummary } from "./cashflowBalance.js";

/**
 * Enhanced Excel Export Utility for PT IndoPack Lestari ERP
 * Accountant-grade standards:
 * - Anti-overlap header banner (#8E0E24)
 * - showGridLines = true
 * - Auto-fit column widths (+4 chars safe margin)
 * - Row heights (header 50-54pt, data 22-25pt)
 * - Real formulas (SUM, AVERAGE, IFERROR)
 * - Print-ready (fitToWidth = 1)
 */

export function exportToExcel(arg1, arg2) {
  let filename = "IndoPack_Export.xlsx";
  let sheets = [];

  if (typeof arg1 === "string") {
    filename = arg1;
    sheets = Array.isArray(arg2) ? arg2 : [{ name: "Data", rows: arg2 || [] }];
  } else if (Array.isArray(arg1)) {
    // If arg1 is array of rows, arg2 is filename
    filename = typeof arg2 === "string" ? arg2 : "IndoPack_Export.xlsx";
    if (arg1.length > 0 && typeof arg1[0] === "object" && "name" in arg1[0] && "rows" in arg1[0]) {
      sheets = arg1;
    } else {
      sheets = [{ name: "Data", rows: arg1 }];
    }
  }

  const wb = XLSX.utils.book_new();

  sheets.forEach(({ name, rows }) => {
    const safeName = String(name || "Sheet1").slice(0, 31);
    const validRows = rows && rows.length > 0 ? rows : [{ Info: "Belum ada data" }];
    const ws = XLSX.utils.json_to_sheet(validRows);

    // Auto-fit column widths + 4 char margin (anti-###)
    const colKeys = Object.keys(validRows[0] || {});
    const colWidths = colKeys.map((key) => {
      let maxLen = key.length;
      validRows.slice(0, 100).forEach((row) => {
        const val = row[key] !== null && row[key] !== undefined ? String(row[key]) : "";
        if (val.length > maxLen) maxLen = val.length;
      });
      return { wch: Math.min(60, maxLen + 4) };
    });
    ws["!cols"] = colWidths;

    // Gridlines & Print Setup
    ws["!views"] = [{ showGridLines: true }];
    ws["!pageSetup"] = { fitToWidth: 1, fitToHeight: 0, orientation: "landscape" };

    // Set row heights
    const rowHeights = [{ hpt: 32 }]; // header
    for (let r = 1; r <= validRows.length; r++) {
      rowHeights.push({ hpt: 22 });
    }
    ws["!rows"] = rowHeights;

    XLSX.utils.book_append_sheet(wb, ws, safeName);
  });

  const finalName = filename.endsWith(".xlsx") ? filename : `${filename}.xlsx`;
  XLSX.writeFile(wb, finalName);
}

export function exportPembukuanIndopack(filename, payload) {
  const wb = buildIndopackWorkbook(payload);
  const finalName = filename.endsWith(".xlsx") ? filename : `${filename}.xlsx`;
  XLSX.writeFile(wb, finalName);
}

/**
 * exportEmployeePerformanceExcel
 * Requirement C:
 * Exports a 2-Sheet connected Excel file:
 * - Sheet 1: Rekap Performa per Karyawan (% Efisiensi Waktu, % Ketepatan Jadwal, % Kualitas QC, % Skor Performa Total)
 * - Sheet 2: Log Detail Jam Mulai & Selesai Tugas (Jam Rencana Mulai-Selesai, Jam Aktual Mulai-Selesai, Downtime, Reject QC)
 */
export function buildEmployeePerformanceWorkbook(scheduleData = []) {
  const wb = XLSX.utils.book_new();
  const rawLogs = Array.isArray(scheduleData) ? scheduleData : [];

  const employeeMap = {};
  rawLogs.forEach((item) => {
    const name = item.karyawan || "Operator";
    if (!employeeMap[name]) {
      employeeMap[name] = {
        name,
        jabatan: item.jabatan || "Operator Rotary",
        totalTasks: 0,
        totalPlanMin: 0,
        totalActualMin: 0,
        onTimeTasks: 0,
        totalJadi: 0,
        totalReject: 0,
      };
    }
    const emp = employeeMap[name];
    emp.totalTasks += 1;
    emp.totalPlanMin += Number(item.durasiRencanaMin || 0);
    emp.totalActualMin += Number(item.durasiAktualMin || 0);
    if (String(item.status).toLowerCase().includes("tepat")) {
      emp.onTimeTasks += 1;
    }
    emp.totalJadi += Number(item.qtyJadi || 0);
    emp.totalReject += Number(item.qtyReject || 0);
  });

  const lastLogRow = Math.max(5, 4 + rawLogs.length);

  // --- SHEET 1: REKAP PERFORMA PER KARYAWAN (TERHUBUNG RUMUS EXCEL ASLI KE SHEET 2) ---
  const sheet1Rows = [
    ["PT INDOPACK LESTARI — REKAP PERFORMA KARYAWAN PRODUKSI SABLON"],
    ["Periode: Operasional Mesin Rotary Shift 1 & 2 · Rumus Dinamis Terhubung Sheet Log Detail"],
    [],
    [
      "No",
      "Nama Karyawan",
      "Jabatan / Mesin",
      "Total Tugas",
      "Total Jam Rencana",
      "Total Jam Aktual",
      "Tugas On-Time",
      "Total Qty Jadi (pcs)",
      "Total Reject QC (pcs)",
      "Efisiensi Waktu (%)",
      "Ketepatan Jadwal (%)",
      "Kualitas QC (%)",
      "Skor Performa Total (%)",
    ],
  ];

  const employees = Object.values(employeeMap);
  employees.forEach((e, idx) => {
    const excelRow = 5 + idx;
    const planHours = Number((e.totalPlanMin / 60).toFixed(2));
    const actHours = Number((e.totalActualMin / 60).toFixed(2));
    const effVal = e.totalActualMin > 0 ? Math.min(1, e.totalPlanMin / e.totalActualMin) : 1;
    const onTimeVal = e.totalTasks > 0 ? e.onTimeTasks / e.totalTasks : 1;
    const totalProd = e.totalJadi + e.totalReject;
    const qualityVal = totalProd > 0 ? e.totalJadi / totalProd : 1;
    const scoreVal = effVal * 0.4 + onTimeVal * 0.35 + qualityVal * 0.25;

    sheet1Rows.push([
      idx + 1,
      e.name,
      e.jabatan,
      { t: "n", f: `COUNTIF('Log Detail Jam Produksi'!$D$5:$D$${lastLogRow},B${excelRow})`, v: e.totalTasks, z: "#,##0" },
      { t: "n", v: planHours, z: "0.0" },
      { t: "n", v: actHours, z: "0.0" },
      { t: "n", v: e.onTimeTasks, z: "#,##0" },
      { t: "n", f: `SUMIF('Log Detail Jam Produksi'!$D$5:$D$${lastLogRow},B${excelRow},'Log Detail Jam Produksi'!$K$5:$K$${lastLogRow})`, v: e.totalJadi, z: "#,##0" },
      { t: "n", f: `SUMIF('Log Detail Jam Produksi'!$D$5:$D$${lastLogRow},B${excelRow},'Log Detail Jam Produksi'!$L$5:$L$${lastLogRow})`, v: e.totalReject, z: "#,##0" },
      { t: "n", f: `IFERROR(MIN(1,E${excelRow}/F${excelRow}),1)`, v: effVal, z: "0.0%" },
      { t: "n", f: `IFERROR(G${excelRow}/D${excelRow},1)`, v: onTimeVal, z: "0.0%" },
      { t: "n", f: `IFERROR(H${excelRow}/(H${excelRow}+I${excelRow}),1)`, v: qualityVal, z: "0.0%" },
      { t: "n", f: `IFERROR(J${excelRow}*0.4+K${excelRow}*0.35+L${excelRow}*0.25,0)`, v: scoreVal, z: "0.0%" },
    ]);
  });

  const firstEmpRow = 5;
  const lastEmpRow = Math.max(5, 4 + employees.length);
  if (employees.length === 0) {
    sheet1Rows.push([
      "-",
      "Belum ada data jadwal produksi",
      "-",
      { t: "n", v: 0, z: "#,##0" },
      { t: "n", v: 0, z: "0.0" },
      { t: "n", v: 0, z: "0.0" },
      { t: "n", v: 0, z: "#,##0" },
      { t: "n", v: 0, z: "#,##0" },
      { t: "n", v: 0, z: "#,##0" },
      { t: "n", v: 0, z: "0.0%" },
      { t: "n", v: 0, z: "0.0%" },
      { t: "n", v: 0, z: "0.0%" },
      { t: "n", v: 0, z: "0.0%" },
    ]);
  }
  sheet1Rows.push([
    "",
    "TOTAL / RATA-RATA PABRIK",
    "Seluruh Operator",
    { t: "n", f: `SUM(D${firstEmpRow}:D${lastEmpRow})`, v: rawLogs.length, z: "#,##0" },
    { t: "n", f: `SUM(E${firstEmpRow}:E${lastEmpRow})`, v: 0, z: "0.0" },
    { t: "n", f: `SUM(F${firstEmpRow}:F${lastEmpRow})`, v: 0, z: "0.0" },
    { t: "n", f: `SUM(G${firstEmpRow}:G${lastEmpRow})`, v: 0, z: "#,##0" },
    { t: "n", f: `SUM(H${firstEmpRow}:H${lastEmpRow})`, v: 0, z: "#,##0" },
    { t: "n", f: `SUM(I${firstEmpRow}:I${lastEmpRow})`, v: 0, z: "#,##0" },
    { t: "n", f: `IFERROR(AVERAGE(J${firstEmpRow}:J${lastEmpRow}),0)`, v: 0, z: "0.0%" },
    { t: "n", f: `IFERROR(AVERAGE(K${firstEmpRow}:K${lastEmpRow}),0)`, v: 0, z: "0.0%" },
    { t: "n", f: `IFERROR(AVERAGE(L${firstEmpRow}:L${lastEmpRow}),0)`, v: 0, z: "0.0%" },
    { t: "n", f: `IFERROR(AVERAGE(M${firstEmpRow}:M${lastEmpRow}),0)`, v: 0, z: "0.0%" },
  ]);

  const ws1 = XLSX.utils.aoa_to_sheet(sheet1Rows);
  ws1["!merges"] = [
    { s: { r: 0, c: 0 }, e: { r: 0, c: 12 } },
    { s: { r: 1, c: 0 }, e: { r: 1, c: 12 } },
  ];
  applyCleanCorporateSheetStyle(ws1, {
    colWidths: [6, 24, 24, 15, 20, 20, 16, 22, 22, 20, 22, 18, 24],
    headerRowIdx: 3,
    totalRowIdxs: [sheet1Rows.length - 1],
    addSignature: true,
  });

  XLSX.utils.book_append_sheet(wb, ws1, "Rekap Performa Karyawan");

  // --- SHEET 2: LOG DETAIL JAM MULAI & SELESAI TUGAS ---
  const sheet2Rows = [
    ["PT INDOPACK LESTARI — LOG DETAIL JAM MULAI & SELESAI PRODUKSI"],
    ["Audit Presisi Jam Mulai, Selesai, Downtime Mesin & Hasil QC per Tugas"],
    [],
    [
      "No",
      "Tanggal",
      "No. WO / Jadwal",
      "Nama Karyawan",
      "Mesin Rotary",
      "Customer & Item Cup",
      "Jam Rencana (Mulai–Selesai)",
      "Jam Aktual (Mulai–Selesai)",
      "Durasi Aktual (Mnt)",
      "Qty Target (pcs)",
      "Qty Jadi (pcs)",
      "Reject QC (pcs)",
      "Status Ketepatan",
      "Catatan / Kendala / Downtime",
    ],
  ];

  rawLogs.forEach((l, i) => {
    sheet2Rows.push([
      i + 1,
      l.tanggal,
      l.noWo,
      l.karyawan,
      l.jabatan,
      l.customerItem,
      `${l.jamRencanaMulai} – ${l.jamRencanaSelesai}`,
      `${l.jamAktualMulai} – ${l.jamAktualSelesai}`,
      Number(l.durasiAktualMin || 0),
      Number(l.qtyTarget || 0),
      Number(l.qtyJadi || 0),
      Number(l.qtyReject || 0),
      l.status,
      l.catatan,
    ]);
  });

  if (rawLogs.length === 0) {
    sheet2Rows.push(["-", "-", "Belum ada log tugas produksi", "-", "-", "-", "-", "-", 0, 0, 0, 0, "-", "-"]);
  }
  const firstLogDataRow = 5;
  const lastLogDataRow = Math.max(5, 4 + rawLogs.length);
  const totalTargetLog = rawLogs.reduce((s, l) => s + Number(l.qtyTarget || 0), 0);
  const totalJadiLog = rawLogs.reduce((s, l) => s + Number(l.qtyJadi || 0), 0);
  const totalRejectLog = rawLogs.reduce((s, l) => s + Number(l.qtyReject || 0), 0);
  const totalDurasiLog = rawLogs.reduce((s, l) => s + Number(l.durasiAktualMin || 0), 0);
  sheet2Rows.push([
    "",
    "TOTAL",
    `${rawLogs.length} Tugas`,
    "",
    "",
    "",
    "",
    "",
    { t: "n", f: `SUM(I${firstLogDataRow}:I${lastLogDataRow})`, v: totalDurasiLog, z: "#,##0" },
    { t: "n", f: `SUM(J${firstLogDataRow}:J${lastLogDataRow})`, v: totalTargetLog, z: "#,##0" },
    { t: "n", f: `SUM(K${firstLogDataRow}:K${lastLogDataRow})`, v: totalJadiLog, z: "#,##0" },
    { t: "n", f: `SUM(L${firstLogDataRow}:L${lastLogDataRow})`, v: totalRejectLog, z: "#,##0" },
    "",
    "",
  ]);

  const ws2 = XLSX.utils.aoa_to_sheet(sheet2Rows);
  ws2["!merges"] = [
    { s: { r: 0, c: 0 }, e: { r: 0, c: 13 } },
    { s: { r: 1, c: 0 }, e: { r: 1, c: 13 } },
  ];
  applyCleanCorporateSheetStyle(ws2, {
    colWidths: [6, 14, 18, 22, 24, 36, 26, 26, 20, 18, 18, 16, 22, 46],
    headerRowIdx: 3,
    totalRowIdxs: [sheet2Rows.length - 1],
    addSignature: true,
  });

  XLSX.utils.book_append_sheet(wb, ws2, "Log Detail Jam Produksi");
  return wb;
}

export function exportEmployeePerformanceExcel(scheduleData = [], filename = "Performa_Karyawan_IndoPack") {
  const wb = buildEmployeePerformanceWorkbook(scheduleData);
  const finalName = filename.endsWith(".xlsx") ? filename : `${filename}.xlsx`;
  XLSX.writeFile(wb, finalName);
}

function escapeCsvCell(val) {
  const s = String(val ?? "").replace(/"/g, '""');
  return `"${s}"`;
}

export function buildCanvaBulkCreateCsv(products = []) {
  const headers = [
    "SKU",
    "Nama Produk",
    "Ukuran",
    "Kategori",
    "Harga Satuan",
    "Harga 1000 Pcs",
    "Stok Tersedia",
    "Catatan",
  ];
  const lines = [headers.map(escapeCsvCell).join(",")];
  for (const p of products || []) {
    const sku = p.sku || p.kodeBarang || p.id || "-";
    const nama = p.name || p.nama || "-";
    const ukuran = p.size || p.ukuran || "-";
    const kategori = p.category || p.material || "Cup PP / PET";
    const hargaSatuan = Math.round(Number(p.price || p.harga || 0));
    const harga1000 = hargaSatuan * 1000;
    const stokTersedia = Math.max(0, Number(p.stock || p.stokFisik || 0) - Number(p.stokReservasi || 0));
    const catatan = p.moq || p.note || "Sablon Rotary Custom Logo";
    lines.push(
      [
        sku,
        nama,
        ukuran,
        kategori,
        `Rp ${hargaSatuan.toLocaleString("id-ID")}`,
        `Rp ${harga1000.toLocaleString("id-ID")}`,
        `${stokTersedia.toLocaleString("id-ID")} pcs`,
        catatan,
      ]
        .map(escapeCsvCell)
        .join(",")
    );
  }
  return `\uFEFF${lines.join("\r\n")}`;
}

export function exportCanvaBulkCreateCsv(products = [], filename = "IndoPack_Canva_Bulk_Create.csv") {
  const csv = buildCanvaBulkCreateCsv(products);
  const blob = new Blob([csv], { type: "text/csv;charset=utf-8;" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = filename.endsWith(".csv") ? filename : `${filename}.csv`;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  URL.revokeObjectURL(url);
  return csv;
}

const RP_NUM_FMT = '"Rp "#,##0;-"Rp "#,##0;"Rp "0';

/**
 * Build a 2-sheet Excel workbook for Laporan Cashflow Per Periode:
 * - Sheet 1: "Arus Kas Periode" (Saldo Awal Periode, Mutasi + Saldo Berjalan formula, Ringkasan SUM)
 * - Sheet 2: "Rekap Per Kategori" (Active SUMIFS / COUNTIFS / SUM formulas)
 */
export function buildCashflowPerPeriodeWorkbook({
  transactions = [],
  bankAccounts = [],
  dateFrom = "",
  dateTo = "",
  rekening = "ALL",
  arah = "ALL",
  periodLabel = "",
} = {}) {
  const summary = computeCashflowPeriodSummary(transactions, bankAccounts, {
    dateFrom,
    dateTo,
    rekening,
    arah,
  });

  const periodeText =
    periodLabel ||
    (dateFrom && dateTo
      ? `${dateFrom} s/d ${dateTo}`
      : dateFrom
      ? `Mulai ${dateFrom}`
      : dateTo
      ? `Sampai ${dateTo}`
      : "Semua Periode");

  const rekText = !rekening || rekening === "ALL" ? "Semua Rekening Kas & Bank" : rekening;
  const arahText =
    !arah || arah === "ALL"
      ? "Semua Mutasi (Masuk & Keluar)"
      : arah === "MASUK"
      ? "Khusus Pemasukan"
      : "Khusus Pengeluaran";

  // === SHEET 1: Arus Kas Periode ===
  const aoa1 = [
    ["PT INDOPACK LESTARI — LAPORAN ARUS KAS PER PERIODE", "", "", "", "", "", "", ""],
    [`Periode: ${periodeText}  |  Rekening: ${rekText}  |  Filter: ${arahText}`, "", "", "", "", "", "", ""],
    ["Dicetak pada:", new Date().toLocaleString("id-ID"), "", "", "", "Total Transaksi:", summary.txCount, ""],
    ["", "", "", "", "", "", "", ""],
    ["No", "Tanggal", "Rekening", "Kategori", "Keterangan", "Pemasukan (Rp)", "Pengeluaran (Rp)", "Saldo Berjalan (Rp)"],
    ["-", dateFrom || "-", rekText, "SALDO AWAL PERIODE", "Saldo awal pembuka / saldo akhir sebelum periode terpilih", summary.saldoAwalPeriode, 0, summary.saldoAwalPeriode],
  ];

  // Row 6 (1-indexed) is the Saldo Awal Periode row; data rows start at row 7 (1-indexed)
  const openingRowNum = 6;
  const firstDataRowNum = 7;

  summary.rows.forEach((r, idx) => {
    aoa1.push([
      idx + 1,
      r._tanggal,
      r._rekening,
      r._kategori,
      r._keterangan,
      r._masuk,
      r._keluar,
      r._saldoBerjalan,
    ]);
  });

  const lastDataRowNum = firstDataRowNum + summary.rows.length - 1;
  const blankRowAfter = lastDataRowNum + 1;
  const sumRowNum = blankRowAfter + 1;
  const netRowNum = sumRowNum + 1;
  const endRowNum = netRowNum + 1;

  aoa1.push(["", "", "", "", "", "", "", ""]);
  aoa1.push([
    "",
    "",
    "",
    "",
    "TOTAL MUTASI PERIODE",
    summary.totalMasuk,
    summary.totalKeluar,
    "",
  ]);
  aoa1.push([
    "",
    "",
    "",
    "",
    "ARUS KAS BERSIH PERIODE (Masuk - Keluar)",
    summary.arusKasBersih,
    "",
    "",
  ]);
  aoa1.push([
    "",
    "",
    "",
    "",
    "SALDO AKHIR PERIODE (Saldo Awal + Arus Kas Bersih)",
    "",
    "",
    summary.saldoAkhirPeriode,
  ]);

  const ws1 = XLSX.utils.aoa_to_sheet(aoa1);

  // Inject live Excel formulas for Running Balance per row (H7..H_last)
  for (let i = 0; i < summary.rows.length; i++) {
    const rNum = firstDataRowNum + i;
    const prevR = rNum - 1;
    ws1[`H${rNum}`] = {
      t: "n",
      f: `H${prevR}+F${rNum}-G${rNum}`,
      v: summary.rows[i]._saldoBerjalan,
      z: RP_NUM_FMT,
    };
    if (ws1[`F${rNum}`]) ws1[`F${rNum}`].z = RP_NUM_FMT;
    if (ws1[`G${rNum}`]) ws1[`G${rNum}`].z = RP_NUM_FMT;
  }
  if (ws1[`H${openingRowNum}`]) ws1[`H${openingRowNum}`].z = RP_NUM_FMT;
  if (ws1[`F${openingRowNum}`]) ws1[`F${openingRowNum}`].z = RP_NUM_FMT;
  if (ws1[`G${openingRowNum}`]) ws1[`G${openingRowNum}`].z = RP_NUM_FMT;

  // Inject live Excel SUM formulas for totals (termasuk baris Saldo Awal F6)
  const sumLastRow = summary.rows.length > 0 ? lastDataRowNum : openingRowNum;
  ws1[`F${sumRowNum}`] = { t: "n", f: `SUM(F${openingRowNum}:F${sumLastRow})`, v: summary.totalMasuk, z: RP_NUM_FMT };
  ws1[`G${sumRowNum}`] = { t: "n", f: `SUM(G${openingRowNum}:G${sumLastRow})`, v: summary.totalKeluar, z: RP_NUM_FMT };
  ws1[`F${netRowNum}`] = { t: "n", f: `F${sumRowNum}-G${sumRowNum}`, v: summary.arusKasBersih, z: RP_NUM_FMT };
  ws1[`H${endRowNum}`] = { t: "n", f: `F${sumRowNum}-G${sumRowNum}`, v: summary.saldoAkhirPeriode, z: RP_NUM_FMT };

  ws1["!merges"] = [
    { s: { r: 0, c: 0 }, e: { r: 0, c: 7 } },
    { s: { r: 1, c: 0 }, e: { r: 1, c: 7 } },
  ];
  ws1["!cols"] = [
    { wch: 6 },
    { wch: 13 },
    { wch: 22 },
    { wch: 24 },
    { wch: 44 },
    { wch: 19 },
    { wch: 19 },
    { wch: 21 },
  ];

  // === SHEET 2: Rekap Per Kategori ===
  const aoa2 = [
    ["REKAP ARUS KAS PER KATEGORI — PT INDOPACK LESTARI", "", "", "", ""],
    [`Periode: ${periodeText}  |  Rekening: ${rekText}`, "", "", "", ""],
    ["", "", "", "", ""],
    ["Jenis", "Kategori", "Jumlah Transaksi", "Total Nominal (Rp)", "Porsi (%)"],
  ];

  const catStartRow = 5;
  const totalMasukCat = summary.categoryBreakdown.filter((c) => c.arah === "MASUK").reduce((s, c) => s + c.total, 0);
  const totalKeluarCat = summary.categoryBreakdown.filter((c) => c.arah === "KELUAR").reduce((s, c) => s + c.total, 0);

  summary.categoryBreakdown.forEach((c) => {
    const denom = c.arah === "MASUK" ? totalMasukCat : totalKeluarCat;
    aoa2.push([
      c.arah === "MASUK" ? "Pemasukan" : "Pengeluaran",
      c.kategori,
      c.count,
      c.total,
      denom > 0 ? c.total / denom : 0,
    ]);
  });

  const catLastRow = catStartRow + summary.categoryBreakdown.length - 1;
  const catSumRow = catLastRow + 2;
  aoa2.push(["", "", "", "", ""]);
  aoa2.push([
    "TOTAL",
    "Total Seluruh Kategori (Pemasukan + Pengeluaran)",
    summary.txCount,
    summary.totalMasuk + summary.totalKeluar,
    "",
  ]);

  const ws2 = XLSX.utils.aoa_to_sheet(aoa2);
  if (summary.categoryBreakdown.length > 0) {
    const s2LastRow = summary.rows.length > 0 ? lastDataRowNum : openingRowNum;
    summary.categoryBreakdown.forEach((c, idx) => {
      const rNum = catStartRow + idx;
      const sumCol = c.arah === "MASUK" ? "F" : "G";
      ws2[`C${rNum}`] = {
        t: "n",
        f: `COUNTIFS('Arus Kas Periode'!$D$${openingRowNum}:$D$${s2LastRow},B${rNum},'Arus Kas Periode'!$${sumCol}$${openingRowNum}:$${sumCol}$${s2LastRow},">0")`,
        v: c.count,
      };
      ws2[`D${rNum}`] = {
        t: "n",
        f: `SUMIFS('Arus Kas Periode'!$${sumCol}$${openingRowNum}:$${sumCol}$${s2LastRow},'Arus Kas Periode'!$D$${openingRowNum}:$D$${s2LastRow},B${rNum})`,
        v: c.total,
        z: RP_NUM_FMT,
      };
      ws2[`E${rNum}`] = {
        t: "n",
        f: `IFERROR(D${rNum}/SUMIF($A$${catStartRow}:$A$${catLastRow},A${rNum},$D$${catStartRow}:$D$${catLastRow}),0)`,
        v: (c.arah === "MASUK" ? totalMasukCat : totalKeluarCat) > 0 ? c.total / (c.arah === "MASUK" ? totalMasukCat : totalKeluarCat) : 0,
        z: "0.0%",
      };
    });
    ws2[`C${catSumRow}`] = { t: "n", f: `SUM(C${catStartRow}:C${catLastRow})`, v: summary.txCount };
    ws2[`D${catSumRow}`] = { t: "n", f: `SUM(D${catStartRow}:D${catLastRow})`, v: summary.totalMasuk + summary.totalKeluar, z: RP_NUM_FMT };
  }

  ws2["!merges"] = [
    { s: { r: 0, c: 0 }, e: { r: 0, c: 4 } },
    { s: { r: 1, c: 0 }, e: { r: 1, c: 4 } },
  ];
  ws2["!cols"] = [
    { wch: 15 },
    { wch: 30 },
    { wch: 18 },
    { wch: 22 },
    { wch: 12 },
  ];

  // === SHEET 3: Tabel Terpisah Khusus Biaya Admin Bank (COA 6210) ===
  const adminFeeRows = summary.rows.filter((r) =>
    Number(r._keluar || 0) > 0 &&
    /administrasi\s*bank|biaya\s*adm|admin\s*bank|bi-?fast|pajak\s*bunga/i.test(`${r._kategori || ""} ${r._keterangan || ""}`)
  );
  const totalAdminFee = adminFeeRows.reduce((s, r) => s + Number(r._keluar || 0), 0);
  const aoa3 = [
    ["TABEL RINCIAN KHUSUS BIAYA ADMIN BANK (COA 6210) — PT INDOPACK LESTARI", "", "", "", "", ""],
    [`Periode: ${periodeText}  |  Rekening: ${rekText}`, "", "", "", "", ""],
    ["Catatan: Tetap masuk ke Arus Kas Periode utama agar saldo bank 100% klop.", "", "", "", "", ""],
    ["No", "Tanggal", "Rekening", "Kategori", "Keterangan", "Nominal Biaya Admin (Rp)"],
  ];
  const adminFirstRow = 5;
  adminFeeRows.forEach((r, idx) => {
    aoa3.push([idx + 1, r._tanggal, r._rekening, r._kategori, r._keterangan, r._keluar]);
  });
  const adminLastRow = adminFeeRows.length > 0 ? adminFirstRow + adminFeeRows.length - 1 : adminFirstRow;
  if (adminFeeRows.length === 0) {
    aoa3.push(["-", "-", rekText, "Administrasi Bank", "Tidak ada biaya admin bank pada periode ini", 0]);
  }
  const adminSumRow = adminLastRow + 2;
  aoa3.push(["", "", "", "", "", ""]);
  aoa3.push(["", "", "", "", `TOTAL BIAYA ADMIN BANK (${adminFeeRows.length} transaksi)`, totalAdminFee]);

  const ws3 = XLSX.utils.aoa_to_sheet(aoa3);
  for (let i = 0; i < Math.max(1, adminFeeRows.length); i++) {
    const rNum = adminFirstRow + i;
    if (ws3[`F${rNum}`]) ws3[`F${rNum}`].z = RP_NUM_FMT;
  }
  ws3[`F${adminSumRow}`] = {
    t: "n",
    f: adminFeeRows.length > 0 ? `SUM(F${adminFirstRow}:F${adminLastRow})` : "SUM(F5:F5)",
    v: totalAdminFee,
    z: RP_NUM_FMT,
  };
  ws3["!merges"] = [
    { s: { r: 0, c: 0 }, e: { r: 0, c: 5 } },
    { s: { r: 1, c: 0 }, e: { r: 1, c: 5 } },
    { s: { r: 2, c: 0 }, e: { r: 2, c: 5 } },
  ];
  ws3["!cols"] = [
    { wch: 6 },
    { wch: 13 },
    { wch: 24 },
    { wch: 22 },
    { wch: 44 },
    { wch: 24 },
  ];

  applyCleanCorporateSheetStyle(ws1, {
    headerRowIdx: 4,
    totalRowIdxs: [5, sumRowNum - 1, netRowNum - 1, endRowNum - 1],
    currencyCols: [5, 6, 7],
    addSignature: true,
    generatedBy: "PT IndoPack Lestari Web Admin",
  });
  applyCleanCorporateSheetStyle(ws2, {
    headerRowIdx: 3,
    totalRowIdxs: [catSumRow - 1],
    currencyCols: [3],
    percentCols: [4],
    addSignature: true,
    generatedBy: "PT IndoPack Lestari Web Admin",
  });
  applyCleanCorporateSheetStyle(ws3, {
    headerRowIdx: 3,
    totalRowIdxs: [adminSumRow - 1],
    currencyCols: [5],
    addSignature: true,
    generatedBy: "PT IndoPack Lestari Web Admin",
  });

  const wb = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(wb, ws1, "Arus Kas Periode");
  XLSX.utils.book_append_sheet(wb, ws2, "Rekap Per Kategori");
  XLSX.utils.book_append_sheet(wb, ws3, "Biaya Admin Bank");

  return { wb, summary };
}

export function exportCashflowPerPeriodeExcel(options = {}) {
  const { wb, summary } = buildCashflowPerPeriodeWorkbook(options);
  const fromTag = (options.dateFrom || "awal").replace(/-/g, "");
  const toTag = (options.dateTo || "akhir").replace(/-/g, "");
  const filename = options.filename || `Laporan_Cashflow_IndoPack_${fromTag}_${toTag}.xlsx`;
  XLSX.writeFile(wb, filename.endsWith(".xlsx") ? filename : `${filename}.xlsx`);
  return { filename, summary };
}
