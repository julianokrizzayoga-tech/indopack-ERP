import test from 'node:test';
import assert from 'node:assert/strict';
import express from 'express';
import { createDoubleEntryEngine } from './doubleEntry.js';
import { resolveAccountCode } from './coa.js';
import buktiKasRouter from '../routes/buktiKas.js';

function makeMemStore() {
  const cols = new Map();
  const getCol = (c) => {
    if (!cols.has(c)) cols.set(c, new Map());
    return cols.get(c);
  };
  return {
    cols,
    dbAllFn: (c) => Array.from(getCol(c).values()),
    dbGetFn: (c, id) => getCol(c).get(String(id)) || null,
    dbUpsertFn: (c, id, obj) => {
      getCol(c).set(String(id), { ...obj });
      return obj;
    },
    isDateInLockedPeriodFn: (tgl) => {
      const locks = Array.from(getCol('kunciPeriode').values());
      const t = String(tgl || '').slice(0, 10);
      return locks.find((l) => l.locked !== false && t >= l.dari && t <= l.sampai) || null;
    },
    isPostgresActiveFn: () => false,
  };
}

test('Centralized Double-Entry: 28 CoA seeded, resolves legacy strings, rejects unknown CoA & unbalanced splits', async () => {
  const mem = makeMemStore();
  const engine = createDoubleEntryEngine(mem);

  const coa = await engine.seedCoaAccounts();
  assert.equal(coa.length, 28);
  assert.equal(resolveAccountCode('Kas / Bank BCA'), '1100');
  assert.equal(resolveAccountCode('1102 Bank BCA'), '1100');
  assert.equal(resolveAccountCode('Hutang Usaha'), '2100');
  assert.equal(resolveAccountCode('Beban Gaji & Jasa Sablon'), '5200');
  assert.equal(resolveAccountCode('9999 Akun Fiktif'), null);

  await assert.rejects(
    engine.postJournalEntry({
      tanggal: '2026-11-10',
      keterangan: 'Bad CoA test',
      lines: [
        { accountCode: '9999', debit: 100000, kredit: 0 },
        { accountCode: '1100', debit: 0, kredit: 100000 },
      ],
    }),
    { status: 400, code: 'UNKNOWN_COA_ACCOUNT' }
  );

  await assert.rejects(
    engine.postJournalEntry({
      tanggal: '2026-11-10',
      keterangan: 'Unbalanced split test',
      lines: [
        { accountCode: '1200', debit: 1110000, kredit: 0 },
        { accountCode: '4100', debit: 0, kredit: 1000000 },
      ],
    }),
    { status: 400, code: 'UNBALANCED_JOURNAL' }
  );
});

test('Centralized Double-Entry: 3-line PPN invoice split, period lock, reversal, idempotent closing entry, & zero-plug balance sheet', async () => {
  const mem = makeMemStore();
  const engine = createDoubleEntryEngine(mem);
  await engine.seedCoaAccounts();

  // 1. Setoran Modal Awal: Debit 1100 Kas 50jt, Kredit 3100 Modal 50jt
  await engine.postJournalEntry({
    tanggal: '2026-11-01',
    keterangan: 'Setoran Modal Awal Owner',
    refType: 'MODAL',
    refId: 'MOD-01',
    lines: [
      { accountCode: '1100', debit: 50000000, kredit: 0, memo: '1102 Bank BCA' },
      { accountCode: '3100', debit: 0, kredit: 50000000 },
    ],
  });

  // 2. Invoice PKP 3-line split: Piutang 11.1jt = Penjualan 10jt + PPN Keluaran 1.1jt
  const invRes = await engine.postJournalEntry({
    tanggal: '2026-11-10',
    keterangan: 'Pengakuan Invoice INV-001',
    refType: 'INVOICE',
    refId: 'INV-001',
    lines: [
      { accountCode: '1200', debit: 11100000, kredit: 0, pesanan: 'INV-001' },
      { accountCode: '4100', debit: 0, kredit: 10000000, pesanan: 'INV-001' },
      { accountCode: '2300', debit: 0, kredit: 1100000, pesanan: 'INV-001' },
    ],
  });
  assert.equal(invRes.lines.length, 3);
  assert.equal(invRes.entry.entryNumber, 'JE-202611-0002');

  // 3. COGS 6jt & Biaya Operasional 1jt
  await engine.postJournalEntry({
    tanggal: '2026-11-12',
    keterangan: 'HPP Terjual INV-001',
    refType: 'HPP',
    refId: 'HPP-001',
    lines: [
      { accountCode: '5100', debit: 6000000, kredit: 0, pesanan: 'INV-001' },
      { accountCode: '1300', debit: 0, kredit: 6000000, pesanan: 'INV-001' },
    ],
  });
  const opsRes = await engine.postJournalEntry({
    tanggal: '2026-11-15',
    keterangan: 'Beban Listrik & Operasional',
    refType: 'EXPENSE',
    refId: 'TRX-EXP-1',
    lines: [
      { accountCode: '6300', debit: 1000000, kredit: 0 },
      { accountCode: '1100', debit: 0, kredit: 1000000, memo: '1102 Bank BCA' },
    ],
  });

  // 4. Reversal test: Post erroneous 500k expense then reverse -> nets out cleanly & blocks double reversal
  const wrongExp = await engine.postJournalEntry({
    tanggal: '2026-11-16',
    keterangan: 'Salah input beban 500rb',
    refType: 'EXPENSE',
    refId: 'TRX-WRONG',
    lines: [
      { accountCode: '6900', debit: 500000, kredit: 0 },
      { accountCode: '1100', debit: 0, kredit: 500000 },
    ],
  });
  const rev = await engine.reverseJournalEntry(wrongExp.entry.id, { user: 'owner@indopack.test' });
  assert.equal(rev.original.status, 'REVERSED');
  assert.equal(rev.reversal.reversalOf, wrongExp.entry.id);
  await assert.rejects(engine.reverseJournalEntry(wrongExp.entry.id), { status: 409, code: 'ALREADY_REVERSED' });

  // 5. Verify Profit & Loss & Trial Balance BEFORE closing
  const plBefore = engine.getProfitLoss({ from: '2026-11-01', to: '2026-11-30' });
  assert.equal(plBefore.pendapatan, 10000000);
  assert.equal(plBefore.hpp, 6000000);
  assert.equal(plBefore.labaKotor, 4000000);
  assert.equal(plBefore.beban, 1000000); // wrong 500k netted to 0!
  assert.equal(plBefore.labaBersih, 3000000);

  const tb = engine.getTrialBalance({});
  assert.equal(tb.isBalanced, true);
  assert.equal(tb.selisih, 0);

  const bsBefore = engine.getBalanceSheet({ asOf: '2026-11-30' });
  assert.equal(bsBefore.isBalanced, true);
  assert.equal(bsBefore.selisih, 0);
  assert.equal(bsBefore.ekuitas.labaPeriodeBerjalan, 3000000);
  assert.equal(bsBefore.ekuitas.labaDitahanTutupBuku, 0);

  // 6. General Ledger running balance for 1100 Kas & Bank
  const glKas = engine.getGeneralLedger({ accountCode: '1100' });
  assert.equal(glKas.closingBalance, 49000000); // 50jt - 1jt ops - 500k + 500k rev

  // 7. Close Accounting Period -> transfers 3jt Net Profit into 3400 Laba Ditahan & locks period
  const closed1 = await engine.closeAccountingPeriod({
    dari: '2026-11-01',
    sampai: '2026-11-30',
    label: 'Closing Nov 2026',
    user: 'owner@indopack.test',
  });
  assert.equal(closed1.closedNetIncome, 3000000);
  assert.ok(closed1.closingEntry.id);

  // Idempotent second close produces no duplicate closing entry (0 net profit left)
  const closed2 = await engine.closeAccountingPeriod({
    dari: '2026-11-01',
    sampai: '2026-11-30',
    label: 'Closing Nov 2026',
    user: 'owner@indopack.test',
  });
  assert.equal(closed2.closedNetIncome, 0);
  assert.equal(closed2.closingEntry, null);

  // Balance Sheet AFTER closing: Profit moved to 3400 Laba Ditahan & unclosed = 0, still perfectly balanced!
  const bsAfter = engine.getBalanceSheet({ asOf: '2026-11-30' });
  assert.equal(bsAfter.isBalanced, true);
  assert.equal(bsAfter.selisih, 0);
  assert.equal(bsAfter.ekuitas.labaDitahanTutupBuku, 3000000);
  assert.equal(bsAfter.ekuitas.labaPeriodeBerjalan, 0);

  // P&L still reports Nov revenue & profit cleanly despite closing entry
  const plAfter = engine.getProfitLoss({ from: '2026-11-01', to: '2026-11-30' });
  assert.equal(plAfter.labaBersih, 3000000);

  // Period lock rejects posting inside closed period
  await assert.rejects(
    engine.postJournalEntry({
      tanggal: '2026-11-20',
      keterangan: 'Post into closed period',
      lines: [
        { accountCode: '6300', debit: 100000, kredit: 0 },
        { accountCode: '1100', debit: 0, kredit: 100000 },
      ],
    }),
    { status: 409, code: 'PERIOD_LOCKED' }
  );

  // 8. Soft-delete / ref-reversal simulation on an open-period expense (Dec 2026)
  const decExp = await engine.postJournalEntry({
    tanggal: '2026-12-05',
    keterangan: 'Beban Pengiriman Paket',
    refType: 'EXPENSE',
    refId: 'TRX-DEC-1',
    lines: [
      { accountCode: '6100', debit: 350000, kredit: 0 },
      { accountCode: '1100', debit: 0, kredit: 350000 },
    ],
  });
  const refRev = await engine.reverseEntriesByRef('TRX-DEC-1', { user: 'owner' });
  assert.equal(refRev.length, 1);
  assert.equal(engine.getGeneralLedger({ accountCode: '6100' }).closingBalance, 0);
  assert.equal(decExp.entry.refId, 'TRX-DEC-1');
  assert.equal(opsRes.entry.refId, 'TRX-EXP-1');

  // 9. Prove NO fake plug on Balance Sheet: corrupt one line directly -> detects selisih != 0!
  const anyLine = Array.from(mem.cols.get('journalLines').values())[0];
  anyLine.debit += 777;
  const corruptBs = engine.getBalanceSheet({});
  assert.equal(corruptBs.isBalanced, false);
  assert.notEqual(corruptBs.selisih, 0);
});

test('Bukti Kas OCR endpoint: extracts nominal, bank, tanggal & noFaktur cleanly with deterministic fallback', async () => {
  const app = express();
  app.use(express.json());
  app.use('/api/bukti-kas', buktiKasRouter);
  const srv = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  try {
    const url = `http://127.0.0.1:${srv.address().port}/api/bukti-kas/ocr`;
    const r = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        docType: 'FAKTUR_SUPPLIER',
        hintText: 'PT PLASTIK ABADI JAYA\nNo. Faktur: FAK-2026-881\nTanggal: 24/11/2026\nTransfer BCA Rp 4.850.000',
      }),
    });
    assert.equal(r.status, 200);
    const json = await r.json();
    assert.equal(json.success, true);
    assert.equal(json.data.nominal, 4850000);
    assert.equal(json.data.tanggal, '2026-11-24');
    assert.equal(json.data.bank, '1102 Bank BCA');
    assert.equal(json.data.noFaktur, 'FAK-2026-881');
    assert.match(json.data.supplier, /PT PLASTIK ABADI JAYA/);
  } finally {
    await new Promise((r) => srv.close(r));
  }
});
