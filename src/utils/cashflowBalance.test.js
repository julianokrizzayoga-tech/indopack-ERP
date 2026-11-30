import test from "node:test";
import assert from "node:assert/strict";
import {
  isSaldoAwalTx,
  computeAccountBalances,
  computeCashflowPeriodSummary,
  findDiscrepancyCandidates,
} from "./cashflowBalance.js";
import { buildCashflowPerPeriodeWorkbook } from "./excelExport.js";

const bankAccounts = [
  {
    id: "rek_bca_operasional_ipl",
    bank: "BCA",
    nama: "Bank Operasional IndoPack",
    kodeAkun: "1102",
    saldoAwal: 20884501,
    isPrimary: true,
  },
];

const sampleTxs = [
  {
    id: "tx-sa-oct",
    tanggal: "2026-10-05",
    tipe: "MASUK",
    nominal: 20884501,
    kategori: "SALDO AWAL TGL 05",
    keterangan: "SALDO AWAL TUTUP BUKU",
    rekening: "1102 Bank BCA",
  },
  {
    id: "tx-oct-in",
    tanggal: "2026-10-15",
    tipe: "MASUK",
    nominal: 187843045,
    kategori: "PEMASUKAN USAHA",
    keterangan: "Pembayaran Customer Oktober",
    rekening: "1102 Bank BCA",
  },
  {
    id: "tx-oct-out",
    tanggal: "2026-10-28",
    tipe: "KELUAR",
    nominal: 201254894,
    kategori: "OPERASIONAL",
    keterangan: "Pengeluaran Oktober",
    rekening: "1102 Bank BCA",
  },
  {
    id: "tx-sa-nov-void",
    tanggal: "2026-11-06",
    tipe: "MASUK",
    nominal: 7445152,
    kategori: "SALDO AWAL TGL 05",
    keterangan: "Saldo Awal",
    rekening: "1102 Bank BCA",
    isVoid: true,
    status: "Void",
  },
  {
    id: "tx-nov-in",
    tanggal: "2026-11-10",
    tipe: "MASUK",
    nominal: 91815000,
    kategori: "PEMASUKAN USAHA",
    keterangan: "Pembayaran Customer Nov",
    rekening: "1102 Bank BCA",
  },
  {
    id: "tx-nov-out",
    tanggal: "2026-11-20",
    tipe: "KELUAR",
    nominal: 79716530,
    kategori: "OPERASIONAL",
    keterangan: "Pengeluaran Nov",
    rekening: "1102 Bank BCA",
  },
];

test("isSaldoAwalTx detects SALDO_AWAL rows accurately", () => {
  assert.equal(isSaldoAwalTx(sampleTxs[0]), true);
  assert.equal(isSaldoAwalTx(sampleTxs[1]), false);
});

test("computeAccountBalances computes real-time BCA balance without double-counting SALDO_AWAL", () => {
  const res = computeAccountBalances(sampleTxs, bankAccounts);
  assert.equal(res.accounts[0].effectiveOpening, 20884501);
  assert.equal(res.totalOpMasuk, 279658045);
  assert.equal(res.totalPemasukan, 300542546);
  assert.equal(res.totalOpKeluar, 280971424);
  assert.equal(res.arusKasBersih, 19571122);
  assert.equal(res.totalNetOp, -1313379);
  assert.equal(res.accounts[0].saldoAktual, 19571122);
  assert.equal(res.totalSaldoAktual, 19571122);
});

test("computeCashflowPeriodSummary includes Saldo Awal Periode in Total Pemasukan and chronological running balance", () => {
  const nov = computeCashflowPeriodSummary(sampleTxs, bankAccounts, {
    dateFrom: "2026-11-01",
    dateTo: "2026-11-25",
  });
  assert.equal(nov.saldoAwalPeriode, 7472652);
  assert.equal(nov.totalMasukOp, 91815000);
  assert.equal(nov.totalMasuk, 7472652 + 91815000);
  assert.equal(nov.totalKeluar, 79716530);
  assert.equal(nov.arusKasBersih, 19571122);
  assert.equal(nov.saldoAkhirPeriode, 19571122);
  assert.equal(nov.rows[nov.rows.length - 1]._saldoBerjalan, 19571122);
});

test("findDiscrepancyCandidates detects exact Rp 27.500 cut-off discrepancy and BI-FAST multiple", () => {
  const audit = findDiscrepancyCandidates(sampleTxs, bankAccounts, {
    realBankBalance: 19543622,
    rekening: "rek_bca_operasional_ipl",
  });
  assert.equal(audit.systemBalance, 19571122);
  assert.equal(audit.selisih, -27500);
  assert.equal(audit.recommendedAdjustmentDirection, "KELUAR");
  assert.equal(audit.cutOffMismatches.length, 1);
  assert.equal(audit.cutOffMismatches[0].selisihCutOff, -27500);
  assert.equal(audit.cutOffMismatches[0].matchesCurrentDiscrepancy, true);
  assert.equal(
    audit.adminFeeHints.some((h) => h.unitFee === 2500 && h.count === 11),
    true
  );
});

test("buildCashflowPerPeriodeWorkbook creates 3 sheets including separate Biaya Admin Bank table with live formulas", () => {
  const { wb, summary } = buildCashflowPerPeriodeWorkbook({
    transactions: [
      ...sampleTxs,
      {
        id: "tx-nov-adm",
        tanggal: "2026-11-21",
        tipe: "KELUAR",
        nominal: 2500,
        kategori: "Administrasi Bank",
        keterangan: "Biaya Admin BI-FAST",
        rekening: "1102 Bank BCA",
      },
    ],
    bankAccounts,
    dateFrom: "2026-11-01",
    dateTo: "2026-11-25",
  });
  assert.deepEqual(wb.SheetNames, ["Arus Kas Periode", "Rekap Per Kategori", "Biaya Admin Bank"]);
  assert.equal(summary.saldoAwalPeriode, 7472652);
  assert.equal(summary.saldoAkhirPeriode, 19568622);
  const ws1 = wb.Sheets["Arus Kas Periode"];
  assert.equal(ws1.H7.f, "H6+F7-G7");
  const ws2 = wb.Sheets["Rekap Per Kategori"];
  assert.ok(String(ws2.D5.f || "").startsWith("SUMIFS("));
  const ws3 = wb.Sheets["Biaya Admin Bank"];
  assert.equal(ws3.F5.v, 2500);
  assert.equal(ws3.F7.f, "SUM(F5:F5)");
});
