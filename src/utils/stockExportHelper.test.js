import test from "node:test";
import assert from "node:assert/strict";
import { buildStockMasterRows, buildStockPerDayExportSheets } from "./stockExportHelper.js";

const SAMPLE_PRODUCTS = [
  {
    id: "P1",
    sku: "CUP-PP-16OZ",
    name: "CUP PP - 16 oz",
    category: "CUP PP",
    size: "16 oz",
    stock: 2500,
    costPrice: 310,
    price: 450,
    isiPerDus: 1000,
  },
  {
    id: "P2",
    sku: "LID-PET-98",
    name: "LID - PET 98",
    category: "LID",
    size: "98mm",
    stock: 4000,
    costPrice: 120,
    price: 200,
    isiPerDus: 2000,
  },
];

const SAMPLE_LOGS = [
  {
    id: "L1",
    productId: "P1",
    sku: "CUP-PP-16OZ",
    action: "IN",
    qtyChange: 1000,
    reason: "Terima PO-01",
    timestamp: "2026-11-26T09:00:00.000Z",
  },
  {
    id: "L2",
    productId: "P1",
    sku: "CUP-PP-16OZ",
    action: "OUT",
    qtyChange: -300,
    reason: "Surat Jalan SJ-01",
    timestamp: "2026-11-26T15:30:00.000Z",
  },
  {
    id: "L3",
    productId: "P1",
    sku: "CUP-PP-16OZ",
    action: "IN",
    qtyChange: 500,
    reason: "Retur Masuk Hari Ini",
    timestamp: "2026-11-27T08:15:00.000Z",
  },
];

test("buildStockMasterRows menyertakan HPP & Nilai Stok untuk Owner/Admin dan menyembunyikannya untuk Operator", () => {
  const adminRows = buildStockMasterRows(SAMPLE_PRODUCTS, { includeCost: true });
  assert.equal(adminRows[0]["Harga Beli / HPP FIFO"], 310);
  assert.equal(adminRows[0]["Total Nilai Stok (HPP)"], 2500 * 310);
  assert.equal(adminRows[0]["Harga Jual"], 450);
  assert.equal(adminRows[0]["Potensi Nilai Jual"], 2500 * 450);
  assert.equal(adminRows[1]["Stok (Dus)"], 2);

  const opRows = buildStockMasterRows(SAMPLE_PRODUCTS, { includeCost: false });
  assert.equal("Harga Beli / HPP FIFO" in opRows[0], false);
  assert.equal("Total Nilai Stok (HPP)" in opRows[0], false);
  assert.equal("Harga Jual" in opRows[0], false);
  assert.equal(opRows[0]["Stok (Pcs)"], 2500);
});

test("buildStockPerDayExportSheets menghitung rollback saldo akhir, mutasi harian, dan menyembunyikan HPP untuk Operator", () => {
  const sheets = buildStockPerDayExportSheets(SAMPLE_PRODUCTS, SAMPLE_LOGS, "2026-11-26", { includeCost: true });
  assert.equal(sheets.length, 2);
  assert.equal(sheets[0].name, "Stok Per 26-11-2026");
  assert.equal(sheets[1].name, "Mutasi 26-11-2026");

  // P1 current=2500, after 2026-11-26 ada +500 -> saldoAkhir 26-11 = 2000
  // Pada 26-11 ada +1000 masuk dan 300 keluar -> saldoAwal 26-11 = 2000 - 1000 + 300 = 1300
  const p1 = sheets[0].rows[0];
  assert.equal(p1["Saldo Awal (Pcs)"], 1300);
  assert.equal(p1["Masuk (Pcs)"], 1000);
  assert.equal(p1["Keluar (Pcs)"], 300);
  assert.equal(p1["Saldo Akhir (Pcs)"], 2000);
  assert.equal(p1["Saldo Akhir (Dus)"], 2);
  assert.equal(p1["Harga Beli / HPP FIFO"], 310);
  assert.equal(p1["Total Nilai Stok (HPP)"], 2000 * 310);

  // Sheet Mutasi 26-11-2026 berisi L1 dan L2 urut waktu
  assert.equal(sheets[1].rows.length, 2);
  assert.equal(sheets[1].rows[0]["Masuk (Pcs)"], 1000);
  assert.equal(sheets[1].rows[1]["Keluar (Pcs)"], 300);

  const opSheets = buildStockPerDayExportSheets(SAMPLE_PRODUCTS, SAMPLE_LOGS, "2026-11-26", { includeCost: false });
  assert.equal("Harga Beli / HPP FIFO" in opSheets[0].rows[0], false);
  assert.equal("Total Nilai Stok (HPP)" in opSheets[0].rows[0], false);
});
