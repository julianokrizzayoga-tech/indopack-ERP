import test from 'node:test';
import assert from 'node:assert/strict';
import { findTransactionDuplicate } from './transactions.js';

const existing = [{ id: 'CSH-1', requestId: 'CSH-1', amount: 1000 }];

test('cashflow retry dengan ID dan requestId sama dideduplikasi', () => {
  const result = findTransactionDuplicate(existing, 'CSH-1', 'CSH-1');
  assert.equal(result.conflict, false);
  assert.equal(result.duplicate, existing[0]);
});

test('ID yang sama dengan requestId berbeda ditolak sebagai konflik', () => {
  const result = findTransactionDuplicate(existing, 'CSH-1', 'REQUEST-2');
  assert.equal(result.conflict, true);
});

test('requestId yang dipakai ID transaksi lain ditolak sebagai konflik', () => {
  const result = findTransactionDuplicate(existing, 'CSH-2', 'CSH-1');
  assert.equal(result.conflict, true);
});
