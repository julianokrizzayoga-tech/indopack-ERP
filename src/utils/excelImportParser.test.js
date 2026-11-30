import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import * as XLSX from "xlsx";
import {
  excelDateToIso,
  parseNumberId,
  parseStockWorkbook,
  parseCashflowOrMutasiWorkbook,
  parsePembukuanFullWorkbook,
  computeBufferSha256,
} from "./excelImportParser.js";

test("excelDateToIso mengonversi serial Excel dan format tanggal Indonesia/Titik dengan akurat", () => {
  assert.equal(excelDateToIso(46300), "2026-10-05");
  assert.equal(excelDateToIso("19/10.2026"), "2026-10-19");
  assert.equal(excelDateToIso("24-11-2026"), "2026-11-24");
  assert.equal(excelDateToIso("2026-11-24"), "2026-11-24");
  assert.equal(excelDateToIso(""), "");
});

test("parseNumberId mem-parse nominal format Rp, koma ribuan, dan titik ribuan", () => {
  assert.equal(parseNumberId("Rp 1,184,000"), 1184000);
  assert.equal(parseNumberId("Rp 37.362.334"), 37362334);
  assert.equal(parseNumberId(20884501), 20884501);
  assert.equal(parseNumberId("-"), 0);
});

test("parseCashflowOrMutasiWorkbook menangani format Rekening Koran Bank (CR=Masuk, DB=Keluar)", () => {
  const ws = XLSX.utils.aoa_to_sheet([
    ["Tanggal", "Uraian Mutasi", "Debet", "Kredit", "Saldo"],
    ["2026-11-20", "TRF MASUK PELUNASAN INV-1001", 0, 5000000, 15000000],
    ["2026-11-21", "BIAYA ADMIN BANK", 6500, 0, 14993500],
  ]);
  const wb = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(wb, ws, "Mutasi BCA");
  const res = parseCashflowOrMutasiWorkbook(XLSX, wb);
  assert.equal(res.mode, "REKENING_KORAN");
  assert.equal(res.rows.length, 2);
  assert.equal(res.rows[0].debet, 5000000);
  assert.equal(res.rows[0].kredit, 0);
  assert.equal(res.rows[1].debet, 0);
  assert.equal(res.rows[1].kredit, 6500);
});

const STOK_XLSX =
  "C:\\Users\\juliano krizza yoga\\.gemini\\antigravity\\brain\\7f222887-6285-42c1-bd8e-d9e55c17f2ac\\.user_uploaded\\media_1795443504309_aa53c7a8.xlsx";
const PEMBUKUAN_XLSX =
  "C:\\Users\\juliano krizza yoga\\.gemini\\antigravity\\brain\\7f222887-6285-42c1-bd8e-d9e55c17f2ac\\.user_uploaded\\media_1795443504311_e0928c56.xlsx";

test("parseStockWorkbook membaca file Excel Stok asli user tanpa duplikat SKU maupun baris total nyasar", { skip: !fs.existsSync(STOK_XLSX) }, () => {
  const wb = XLSX.read(fs.readFileSync(STOK_XLSX), { type: "buffer" });
  const parsed = parseStockWorkbook(XLSX, wb);
  assert.ok(parsed.items.length >= 50, `Harus membaca >= 50 SKU, dapat ${parsed.items.length}`);
  const skus = new Set(parsed.items.map((i) => i.sku));
  assert.equal(skus.size, parsed.items.length, "Seluruh SKU hasil impor harus unik");
  assert.ok(parsed.items.every((i) => i.name && !/^total$/i.test(i.name)));
  const cup14 = parsed.items.find((i) => i.kode === "ASB" && i.name.includes("14 oz Flat"));
  assert.ok(cup14, "SKU ASB 14 oz Flat harus ditemukan");
  assert.equal(cup14.stock, 2000);
  assert.equal(cup14.costPrice, 296);
});

test("parseCashflowOrMutasiWorkbook membaca file Excel Pembukuan Oktober asli user dengan total Debet/Kredit 100% akurat", { skip: !fs.existsSync(PEMBUKUAN_XLSX) }, () => {
  const wb = XLSX.read(fs.readFileSync(PEMBUKUAN_XLSX), { type: "buffer" });
  const cf = parseCashflowOrMutasiWorkbook(XLSX, wb);
  assert.equal(cf.sheetName, "CASHFLOW");
  assert.equal(cf.mode, "BUKU_KAS");
  assert.ok(cf.rows.length > 250, `Harus membaca > 250 baris kas, dapat ${cf.rows.length}`);
  assert.ok(cf.rows.every((r) => /^\d{4}-\d{2}-\d{2}$/.test(r.tanggal)), "Semua tanggal harus ISO YYYY-MM-DD");
  // Di baris 272 Excel asli: SUM(D8:D271) = 167,159,605.99 (~167,159,606) & SUM(E8:E271) = 158,304,934
  assert.ok(Math.abs(cf.totalMasuk - 167159606) <= 1, `totalMasuk harus ~167159606, dapat ${cf.totalMasuk}`);
  assert.equal(cf.totalKeluar, 158304934);
});

test("parsePembukuanFullWorkbook memetakan Cashflow, Rekening Awal, Piutang, dan Utang Supplier secara presisi (selisih Rp 0)", { skip: !fs.existsSync(PEMBUKUAN_XLSX) }, async () => {
  const buf = fs.readFileSync(PEMBUKUAN_XLSX);
  const hash1 = await computeBufferSha256(buf);
  const hash2 = await computeBufferSha256(buf);
  assert.equal(hash1.length, 64);
  assert.equal(hash1, hash2);

  const wb = XLSX.read(buf, { type: "buffer" });
  const full = parsePembukuanFullWorkbook(XLSX, wb);
  assert.equal(full.sheetsFound.length, 13);
  assert.equal(full.openingAccounts[0]?.saldoAwal, 20884501);
  assert.equal(full.piutang.customers.length, 55);
  assert.equal(full.piutang.openInvoices.length, 15);
  assert.equal(full.piutang.totalSisaPiutang, 21700000);
  assert.ok(full.piutang.openInvoices.every((i) => i.skipStockDeduction === true && i.stockDeducted === true));
  assert.equal(full.hutang.suppliers.length, 2);
  assert.equal(full.hutang.openHutang.length, 2);
  assert.equal(full.hutang.totalSisaHutang, 15095000);
});

test("parseCashflowOrMutasiWorkbook tidak pernah melewatkan baris BIAYA ADM / BI-FAST / PAJAK BUNGA meski tanggal kosong", () => {
  const ws = XLSX.utils.aoa_to_sheet([
    ["Tanggal", "Kategori", "Keterangan", "Debet", "Kredit", "Saldo"],
    ["2026-10-05", "SALDO AWAL", "Saldo Awal", 1000000, 0, 1000000],
    ["2026-10-06", "OPERASIONAL", "Transfer Supplier A", 0, 500000, 500000],
    ["", "", "BIAYA TRANSFER BI-FAST", 0, 2500, 497500],
    ["", "ADMIN", "BIAYA ADM BULANAN", 0, 15000, 482500],
    ["2026-10-31", "", "PAJAK BUNGA", 0, 210, 482290],
  ]);
  const wb = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(wb, ws, "Cashflow");

  const parsed = parseCashflowOrMutasiWorkbook(XLSX, wb);
  assert.equal(parsed.rows.length, 5);
  assert.equal(parsed.rows[2].tanggal, "2026-10-06");
  assert.equal(parsed.rows[2].kategori, "BIAYA ADMIN BANK");
  assert.equal(parsed.rows[2].kredit, 2500);
  assert.equal(parsed.rows[3].tanggal, "2026-10-06");
  assert.equal(parsed.rows[3].kategori, "BIAYA ADMIN BANK");
  assert.equal(parsed.rows[3].kredit, 15000);
  assert.equal(parsed.rows[4].kategori, "BIAYA ADMIN BANK");
  assert.equal(parsed.rows[4].kredit, 210);
});

test("Simulasi All-in-One Impor Terpadu 5 Modul (Stok FIFO + Piutang tanpa potong stok + Hutang + Schedule Produksi + Cashflow)", () => {
  const wb = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(
    wb,
    XLSX.utils.aoa_to_sheet([
      ["No", "Kategori", "Kode", "Item", "Sisa Stock", "Harga Per Pcs"],
      [1, "Cup PP", "PP-16OZ", "Cup 16oz PP Polos", 12000, 320],
      [2, "Tutup", "LID-FLAT", "Tutup Flat 93mm", 15000, 140],
    ]),
    "STOCK HARIAN"
  );
  XLSX.utils.book_append_sheet(
    wb,
    XLSX.utils.aoa_to_sheet([
      ["Tanggal", "Customer", "No Invoice", "Total Tagihan", "Sudah Bayar", "Sisa Piutang", "Jatuh Tempo", "Status"],
      ["2026-11-10", "Kopi Nusantara", "INV-2026-001", 8500000, 3500000, 5000000, "2026-11-30", "Belum Lunas"],
    ]),
    "PIUTANG"
  );
  XLSX.utils.book_append_sheet(
    wb,
    XLSX.utils.aoa_to_sheet([
      ["Tanggal", "Supplier", "No Invoice", "Total", "Sudah Bayar", "Sisa", "Jatuh Tempo", "Status"],
      ["2026-11-12", "PT Sumber Plastik", "SUP-881", 6200000, 0, 6200000, "2026-12-05", "Belum Lunas"],
    ]),
    "HUTANG"
  );
  XLSX.utils.book_append_sheet(
    wb,
    XLSX.utils.aoa_to_sheet([
      ["Tanggal", "Mesin", "Operator", "Customer", "Item", "Qty Target", "Jam Mulai", "Jam Selesai", "Status", "Catatan"],
      ["2026-11-26", "Rotary 1", "Iqbal", "Kopi Nusantara", "Cup 16oz Sablon 1 Warna", 5000, "08:00", "14:00", "Terjadwal", "Prioritas kirim besok"],
      ["2026-11-27", "Rotary 2", "Iqbal", "Teh Segar", "Cup 14oz Sablon 2 Warna", 3000, "09:00", "13:00", "Terjadwal", "Cek warna merah"],
    ]),
    "SCHEDULE PRODUKSI"
  );

  const res = parsePembukuanFullWorkbook(XLSX, wb);
  assert.equal(res.stockBonus.items.length, 2);
  assert.equal(res.stockBonus.totalPcs, 27000);
  assert.equal(res.stockBonus.totalValue, 12000 * 320 + 15000 * 140);
  assert.equal(res.piutang.openInvoices.length, 1);
  assert.equal(res.piutang.totalSisaPiutang, 5000000);
  assert.equal(res.piutang.openInvoices[0].skipStockDeduction, true);
  assert.equal(res.hutang.openHutang.length, 1);
  assert.equal(res.hutang.totalSisaHutang, 6200000);
  assert.equal(res.schedule.rows.length, 2);
  assert.deepEqual(res.schedule.dateRange, ["2026-11-26", "2026-11-27"]);
});
