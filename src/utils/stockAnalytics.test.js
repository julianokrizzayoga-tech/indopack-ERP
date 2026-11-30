import { test } from "node:test";
import assert from "node:assert/strict";
import {
  getEffectiveReorderPoint,
  computeReorderPoint,
  classifyAbcInventory,
  extractBatchIdFromScan,
} from "./stockAnalytics.js";

test("getEffectiveReorderPoint prefers reorderPoint over minStock and falls back to 1000", () => {
  assert.equal(getEffectiveReorderPoint({ reorderPoint: 3500, minStock: 1000 }), 3500);
  assert.equal(getEffectiveReorderPoint({ minStock: 2500 }), 2500);
  assert.equal(getEffectiveReorderPoint({ minStock: 0 }), 0);
  assert.equal(getEffectiveReorderPoint({}), 1000);
});

test("computeReorderPoint calculates demand*leadTime+safetyStock or uses fallback", () => {
  assert.equal(
    computeReorderPoint({ avgDailyOut: 1000, leadTimeDays: 5, safetyStock: 2000, fallbackMinStock: 1000 }),
    7000
  );
  assert.equal(
    computeReorderPoint({ avgDailyOut: 0, leadTimeDays: 5, safetyStock: 500, fallbackMinStock: 1500 }),
    1500
  );
  assert.equal(
    computeReorderPoint({ avgDailyOut: 200, leadTimeDays: 0, fallbackMinStock: 800 }),
    800
  );
});

test("classifyAbcInventory assigns A/B/C classes and computes opname due status", () => {
  const now = new Date("2026-11-26T10:00:00Z").getTime();
  const products = [
    { id: "p1", sku: "SKU-A", stock: 5000, costPrice: 100, lastOpnameAt: "2026-11-10T10:00:00Z" }, // 16 days ago -> due for A
    { id: "p2", sku: "SKU-B", stock: 2000, costPrice: 100, lastOpnameAt: "2026-11-20T10:00:00Z" }, // 6 days ago -> ok for B
    { id: "p3", sku: "SKU-C", stock: 1000, costPrice: 100 }, // never opnamed -> due
  ];
  const logs = [
    { productId: "p1", action: "STOCK_OUT", qtyChange: -8000, timestamp: "2026-11-20T10:00:00Z" },
    { productId: "p2", action: "STOCK_OUT", qtyChange: -1500, timestamp: "2026-11-21T10:00:00Z" },
    { productId: "p3", action: "STOCK_OUT", qtyChange: -500, timestamp: "2026-11-22T10:00:00Z" },
  ];

  const map = classifyAbcInventory(products, logs, now);
  assert.equal(map.p1.abcClass, "A");
  assert.equal(map.p1.cycleDays, 7);
  assert.equal(map.p1.daysSinceOpname, 16);
  assert.equal(map.p1.isDue, true);
  assert.ok(map.p1.avgDailyOut > 260);

  assert.equal(map.p2.abcClass, "B");
  assert.equal(map.p2.cycleDays, 14);
  assert.equal(map.p2.daysSinceOpname, 6);
  assert.equal(map.p2.isDue, false);

  assert.equal(map.p3.abcClass, "C");
  assert.equal(map.p3.cycleDays, 30);
  assert.equal(map.p3.daysSinceOpname, null);
  assert.equal(map.p3.isDue, true);
});

test("extractBatchIdFromScan parses JSON QR payload or returns plain batch string", () => {
  const payload = JSON.stringify({
    sku: "CUP-16-OVAL",
    nama: "Cup 16 oz Oval",
    isi: 1000,
    batch: "BATCH-2026-11-26",
    tgl: "2026-11-26",
  });
  assert.equal(extractBatchIdFromScan(payload), "BATCH-2026-11-26");
  assert.equal(extractBatchIdFromScan("  WO-2026-019  "), "WO-2026-019");
  assert.equal(extractBatchIdFromScan(""), "");
});
