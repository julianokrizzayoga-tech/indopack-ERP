import test from 'node:test';
import assert from 'node:assert/strict';
import { calculateInvoiceTotals } from './invoices.js';

const items = [{ qty: 1000, price: 111 }];

test('invoice totals: PPN inclusive preserves gross price and extracts included tax', () => {
  const result = calculateInvoiceTotals(
    items,
    { type: 'nominal', value: 0 },
    0,
    { ppnPct: 11, ppnTermasuk: true },
  );

  assert.equal(result.subTotal, 111000);
  assert.equal(result.ppnNominal, 11000);
  assert.equal(result.total, 111000);
});

test('invoice totals: PPN exclusive retains the existing add-on calculation', () => {
  const result = calculateInvoiceTotals(
    items,
    { type: 'nominal', value: 0 },
    0,
    { ppnPct: 11, ppnTermasuk: false },
  );

  assert.equal(result.subTotal, 111000);
  assert.equal(result.ppnNominal, 12210);
  assert.equal(result.total, 123210);
});
