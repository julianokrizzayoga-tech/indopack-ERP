import test from "node:test";
import assert from "node:assert/strict";
import { buildEmployeePerformanceWorkbook, buildCanvaBulkCreateCsv } from "./excelExport.js";
import { buildIndopackWorkbook } from "./indopackExcelTemplate.js";

test("buildEmployeePerformanceWorkbook menghasilkan 2 sheet dengan rumus Excel asli, gridlines & row height >= 50pt", () => {
  const wb = buildEmployeePerformanceWorkbook([
    {
      tanggal: "2026-11-20",
      noWo: "WO-1",
      karyawan: "Operator 1",
      jabatan: "Operator Rotary #1",
      customerItem: "Cup PP 16oz",
      jamRencanaMulai: "08:00",
      jamRencanaSelesai: "12:00",
      durasiRencanaMin: 240,
      jamAktualMulai: "08:00",
      jamAktualSelesai: "12:00",
      durasiAktualMin: 240,
      qtyTarget: 5000,
      qtyJadi: 4950,
      qtyReject: 50,
      status: "Tepat Waktu",
      catatan: "",
    },
    {
      tanggal: "2026-11-20",
      noWo: "WO-2",
      karyawan: "Operator 2",
      jabatan: "Operator Rotary #1",
      customerItem: "Cup PET 14oz",
      jamRencanaMulai: "13:00",
      jamRencanaSelesai: "16:00",
      durasiRencanaMin: 180,
      jamAktualMulai: "13:00",
      jamAktualSelesai: "16:15",
      durasiAktualMin: 195,
      qtyTarget: 4000,
      qtyJadi: 3960,
      qtyReject: 40,
      status: "Telat",
      catatan: "",
    },
    {
      tanggal: "2026-11-21",
      noWo: "WO-3",
      karyawan: "Operator 3",
      jabatan: "Operator Rotary #1",
      customerItem: "Paper Cup 12oz",
      jamRencanaMulai: "08:00",
      jamRencanaSelesai: "12:00",
      durasiRencanaMin: 240,
      jamAktualMulai: "08:00",
      jamAktualSelesai: "11:50",
      durasiAktualMin: 230,
      qtyTarget: 6000,
      qtyJadi: 5980,
      qtyReject: 20,
      status: "Tepat Waktu",
      catatan: "",
    },
  ]);
  assert.deepEqual(wb.SheetNames, ["Rekap Performa Karyawan", "Log Detail Jam Produksi"]);

  const ws1 = wb.Sheets["Rekap Performa Karyawan"];
  assert.equal(ws1["!views"]?.[0]?.showGridLines, true);
  assert.ok((ws1["!rows"]?.[0]?.hpt || 0) >= 50);
  assert.equal(ws1["!pageSetup"]?.fitToWidth, 1);

  // Pastikan baris karyawan pertama memakai rumus dinamis terhubung Sheet 2
  assert.match(ws1.D5.f, /^COUNTIF\('Log Detail Jam Produksi'!/);
  assert.match(ws1.H5.f, /^SUMIF\('Log Detail Jam Produksi'!/);
  assert.match(ws1.J5.f, /^IFERROR\(MIN\(1,E5\/F5\),1\)$/);
  assert.match(ws1.M5.f, /^IFERROR\(J5\*0\.4\+K5\*0\.35\+L5\*0\.25,0\)$/);

  // Pastikan baris rata-rata/total memakai SUM dan AVERAGE
  assert.match(ws1.D8.f, /^SUM\(D5:D7\)$/);
  assert.match(ws1.M8.f, /^IFERROR\(AVERAGE\(M5:M7\),0\)$/);

  // Pastikan empty state (0 data) berjalan aman tanpa crash / divide by zero
  const wbEmpty = buildEmployeePerformanceWorkbook([]);
  assert.equal(wbEmpty.Sheets["Rekap Performa Karyawan"].D6.f, "SUM(D5:D5)");
});

test("buildCanvaBulkCreateCsv menghasilkan CSV UTF-8 BOM lengkap 8 kolom untuk Canva Bulk Create", () => {
  const csv = buildCanvaBulkCreateCsv([
    { sku: "PP-16OZ", name: "Cup PP 16oz Oval", size: "16 oz", category: "PP Bening", price: 750, stock: 12000, stokReservasi: 2000 },
  ]);
  assert.ok(csv.startsWith("\uFEFF"));
  assert.match(csv, /"SKU","Nama Produk","Ukuran","Kategori","Harga Satuan","Harga 1000 Pcs","Stok Tersedia","Catatan"/);
  assert.match(csv, /"PP-16OZ","Cup PP 16oz Oval","16 oz","PP Bening","Rp 750","Rp 750\.000","10\.000 pcs"/);
});

test("buildIndopackWorkbook menghasilkan rumus Excel dinamis, gridlines aktif & Neraca seimbang", () => {
  const wb = buildIndopackWorkbook({
    periodeDari: "2026-11-05",
    periodeSampai: "2026-12-04",
    products: [
      { id: "P1", sku: "CUP-16", name: "Cup 16oz", stock: 5000, isiPerDus: 1000, costPrice: 350, price: 700 }
    ],
    invoices: [
      {
        id: "INV-1",
        nomorInvoice: "INV-2026-0001",
        tanggal: "2026-11-10",
        customerName: "Kopi Ruang Rasa",
        totalTagihan: 3500000,
        jumlahBayar: 1750000,
        items: [{ sku: "CUP-16", name: "Cup 16oz", qty: 5000, price: 700 }]
      }
    ],
    transactions: [
      { id: "TX-1", tanggal: "2026-11-10", tipe: "MASUK", kategori: "DP Invoice", keterangan: "DP INV-1", nominal: 1750000 },
      { id: "TX-2", tanggal: "2026-11-12", tipe: "KELUAR", kategori: "Operasional", keterangan: "Listrik", nominal: 250000 }
    ],
    hutang: [{ tanggal: "2026-11-06", pihak: "Supplier Cup", total: 1000000, sudahBayar: 400000 }],
    gaji: [{ nama: "Budi", totalBersih: 3000000, status: "Belum Dibayar" }]
  });

  assert.ok(wb.SheetNames.includes("NERACA & LABA RUGI"));
  assert.ok(wb.SheetNames.includes("CASHFLOW"));
  assert.ok(wb.SheetNames.includes("DASHBOARD STOK CUP"));

  const wsNeraca = wb.Sheets["NERACA & LABA RUGI"];
  assert.equal(wsNeraca["!views"]?.[0]?.showGridLines, true);
  assert.equal(wsNeraca.B9.f, "SUM(B5:B8)");
  assert.equal(wsNeraca.B16.f, "SUM(B12:B15)");
  assert.equal(wsNeraca.B17.f, "B9-B16");
  assert.equal(wsNeraca.B17.v, 0);
  assert.equal(wsNeraca.B23.f, "SUM(B20:B22)");

  const wsCf = wb.Sheets["CASHFLOW"];
  assert.equal(wsCf["!views"]?.[0]?.showGridLines, true);
  assert.equal(wsCf["!views"]?.[0]?.state, "frozen");
  assert.ok(wsCf["!autofilter"]?.ref);
  assert.match(wsCf.F5.f, /^F4\+D5-E5$/);
  assert.match(wsCf.D7.f, /^SUM\(D4:D6\)$/);

  const wsSummary = wb.Sheets["SUMMARY CF"];
  assert.match(wsSummary.B2.f, /^SUMIF\(CASHFLOW!/);

  const wsStok = wb.Sheets["DASHBOARD STOK CUP"];
  assert.equal(wsStok.I4.f, "G4*H4");
  assert.equal(wsStok.I5.f, "SUM(I4:I4)");
});
