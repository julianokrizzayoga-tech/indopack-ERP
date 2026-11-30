import test from "node:test";
import assert from "node:assert/strict";
import {
  checkCupLidDiameterMismatch,
  getRecommendedLidForCup,
  parseWaDispatchText,
} from "./stockDispatchParser.js";

const SAMPLE_PRODUCTS = [
  { id: "P1", sku: "CUP-PET-PLP-12-OZ-OVAL", name: "CUP PET PLP - 12 oz Oval", stock: 3000 },
  { id: "P2", sku: "CUP-PET-STR-12-OZ-FLAT", name: "CUP PET STR - 12 oz Flat", stock: 5000 },
  { id: "P3", sku: "CUP-PET-STR-14-OZ-OVAL", name: "CUP PET STR - 14 oz Oval", stock: 3000 },
  { id: "P4", sku: "CUP-PET-STR-16-OZ-FLAT", name: "CUP PET STR - 16 oz Flat", stock: 11000 },
  { id: "P5", sku: "CUP-PP-ASB-16-OZ-FLAT", name: "CUP PP ASB - 16 oz Flat", stock: 0 },
  { id: "P6", sku: "CUP-PP-ASB-16-OZ-OVAL", name: "CUP PP ASB - 16 oz Oval", stock: 1000 },
  { id: "P7", sku: "CUP-PP-INJECT-TRG-16-OZ-FLAT-TRANSPARANT", name: "CUP PP Inject TRG - 16 oz Flat Transparant", stock: 1000 },
  { id: "P8", sku: "CUP-PP-ASB-14-OZ-FLAT", name: "CUP PP ASB - 14 oz Flat", stock: 0 },
  { id: "P9", sku: "LID-SIPPY-LID-92-5", name: "LID - SIPPY LID 92,5", stock: 4000 },
  { id: "P10", sku: "LID-SIPPY-LID-93", name: "LID - SIPPY LID 93", stock: 27000 },
];

test("parseWaDispatchText mengikuti kamus baku PP/PET/Oval/Flat/Sippy 92,5 vs 93", () => {
  const waText = `
*25 November*
- Little Maui - PET 12 oz Oval - 1000 pcs
- Ruang Kopi - PP 16 oz - 1000 pcs
- Toko Kopi Abdul - PP 14 oz + Sippy Lid 93 - 1000 pcs
- Two Seven Four - PET 12/14 oz + Sippy Lid - 1000 pcs
*26 November*
- Musi Icon - PET 16 oz + Sippy Lid - 5000 pcs
- Home Yogya PET 12/14 oz + Sippy Lid - 5000 pcs
  `;

  const rows = parseWaDispatchText(waText, SAMPLE_PRODUCTS, "2026-11-26");
  assert.equal(rows.length, 10);

  assert.equal(rows[0].tanggal, "2026-11-25");
  assert.equal(rows[0].customer, "Little Maui");
  assert.equal(rows[0].sku, "CUP-PET-PLP-12-OZ-OVAL");
  assert.equal(rows[0].qty, 1000);

  // PP 16 oz tanpa tulisan Oval dan bukan Inject -> CUP-PP-ASB-16-OZ-FLAT
  assert.equal(rows[1].customer, "Ruang Kopi");
  assert.equal(rows[1].sku, "CUP-PP-ASB-16-OZ-FLAT");

  // Toko Kopi Abdul -> PP 14 oz Flat + Sippy Lid 93
  assert.equal(rows[2].sku, "CUP-PP-ASB-14-OZ-FLAT");
  assert.equal(rows[3].sku, "LID-SIPPY-LID-93");

  // Two Seven Four -> PET 12 oz Flat (tanpa tulisan Oval) + Sippy Lid 92,5 (tanpa tulisan 93)
  assert.equal(rows[4].sku, "CUP-PET-STR-12-OZ-FLAT");
  assert.equal(rows[5].sku, "LID-SIPPY-LID-92-5");

  // Musi Icon (26 Nov) -> PET 16 oz Flat + Sippy Lid 92,5
  assert.equal(rows[6].tanggal, "2026-11-26");
  assert.equal(rows[6].sku, "CUP-PET-STR-16-OZ-FLAT");
  assert.equal(rows[6].qty, 5000);
  assert.equal(rows[7].sku, "LID-SIPPY-LID-92-5");

  // Home Yogya (26 Nov, tanpa dash setelah nama customer) -> PET 12 oz Flat + Sippy Lid 92,5
  assert.equal(rows[8].customer, "Home Yogya");
  assert.equal(rows[8].sku, "CUP-PET-STR-12-OZ-FLAT");
  assert.equal(rows[9].sku, "LID-SIPPY-LID-92-5");
});

test("getRecommendedLidForCup & checkCupLidDiameterMismatch menyarankan dan mengawal diameter", () => {
  const petCup = SAMPLE_PRODUCTS[1]; // CUP-PET-STR-12-OZ-FLAT
  const ppCup = SAMPLE_PRODUCTS[4]; // CUP-PP-ASB-16-OZ-FLAT
  const lid925 = SAMPLE_PRODUCTS[8];
  const lid93 = SAMPLE_PRODUCTS[9];

  const recPet = getRecommendedLidForCup(petCup, SAMPLE_PRODUCTS);
  assert.equal(recPet?.prod.sku, "LID-SIPPY-LID-92-5");
  assert.equal(recPet?.diameterLabel, "92,5mm");

  const recPp = getRecommendedLidForCup(ppCup, SAMPLE_PRODUCTS);
  assert.equal(recPp?.prod.sku, "LID-SIPPY-LID-93");

  assert.equal(checkCupLidDiameterMismatch(petCup, lid925), null);
  assert.ok(checkCupLidDiameterMismatch(petCup, lid93)?.includes("92,5mm"));
  assert.ok(checkCupLidDiameterMismatch(ppCup, lid925)?.includes("93mm"));
});
