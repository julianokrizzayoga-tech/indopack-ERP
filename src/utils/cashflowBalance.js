/**
 * Shared Cashflow Balance, Operational Summary & Discrepancy Audit Utilities.
 *
 * Ensures:
 * 1. Voided transactions are always excluded from balance & operational sums.
 * 2. SALDO_AWAL / opening balance rows are never counted as operational Pemasukan
 *    and never double-counted with bankAccounts[].saldoAwal.
 * 3. Each bank account's real-time running balance is computed dynamically:
 *    Saldo Aktual = Saldo Awal Efektif + Total Mutasi Masuk Operasional - Total Mutasi Keluar Operasional.
 */

const SALDO_AWAL_RE = /saldo\s*awal|opening\s*balance|saldo_awal/i;
const ADMIN_FEE_RE = /admin|biaya\s*bank|biaya\s*transfer|fee|meterai|bunga|pajak\s*bunga|bi-?fast/i;

export function isVoidTx(tx) {
  if (!tx) return true;
  if (tx.isVoid === true) return true;
  return String(tx.status || "").trim().toLowerCase() === "void";
}

export function isSaldoAwalTx(tx) {
  if (!tx) return false;
  if (String(tx.refType || "").trim().toUpperCase() === "SALDO_AWAL") return true;
  const hay = `${tx.kategori || ""} ${tx.category || ""} ${tx.keterangan || ""} ${tx.description || ""} ${tx.refType || ""}`;
  return SALDO_AWAL_RE.test(hay);
}

export function getTxAmount(tx) {
  return Math.abs(Number(tx?.nominal ?? tx?.amount ?? 0) || 0);
}

export function getTxDate(tx) {
  return String(tx?.tanggal || tx?.date || "").slice(0, 10);
}

export function getTxDirection(tx) {
  const raw = String(tx?.tipe || tx?.jenis || tx?.arah || "").trim().toUpperCase();
  const type = String(tx?.type || "").trim().toLowerCase();
  if (raw === "TRANSFER" || type === "transfer") return "TRANSFER";
  if (["MASUK", "PEMASUKAN", "INCOME", "IN", "CR", "CREDIT", "KREDIT_BANK"].includes(raw) || type === "in") {
    return "MASUK";
  }
  if (["KELUAR", "PENGELUARAN", "EXPENSE", "OUT", "DB", "DEBIT_BANK"].includes(raw) || type === "out") {
    return "KELUAR";
  }
  return "KELUAR";
}

export function isMasukTx(tx) {
  return getTxDirection(tx) === "MASUK";
}

export function isKeluarTx(tx) {
  return getTxDirection(tx) === "KELUAR";
}

export function isTransferTx(tx) {
  return getTxDirection(tx) === "TRANSFER";
}

function norm(s) {
  return String(s || "").trim().toLowerCase().replace(/\s+/g, " ");
}

/**
 * Match a transaction's `rekening` string against a configured bank account object.
 * Handles mismatches like tx.rekening="1102 Bank BCA" vs account={ bank:"BCA", nama:"Bank Operasional IndoPack", kodeAkun:"1102" }.
 */
export function txMatchesAccount(tx, account, totalAccountCount = 1) {
  if (!account) return false;
  const txRek = norm(tx?.rekening || tx?.akunKas || "");
  const label = norm(account.label || account.nama || "");
  const bank = norm(account.bank || "");
  const kode = norm(account.kodeAkun || "");
  const id = norm(account.id || "");
  const noRek = norm(account.nomorRekening || "");

  if (!txRek) {
    return totalAccountCount === 1 || Boolean(account.isPrimary);
  }
  if (label && (txRek === label || txRek.includes(label) || label.includes(txRek))) return true;
  if (kode && txRek.includes(kode)) return true;
  if (noRek && noRek.length >= 4 && txRek.includes(noRek)) return true;
  if (id && txRek === id) return true;
  if (bank && bank.length >= 2) {
    const bankToken = new RegExp(`\\b${bank.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}\\b`, "i");
    if (bankToken.test(txRek)) return true;
  }
  return false;
}

/**
 * Compute real-time running balances for all bank accounts and overall totals.
 */
export function computeAccountBalances(transactions = [], bankAccounts = []) {
  const activeTxs = (transactions || []).filter((t) => !isVoidTx(t));
  const safeAccounts = Array.isArray(bankAccounts) ? bankAccounts : [];

  const matchedTxIds = new Set();
  const accounts = safeAccounts.map((acc) => {
    const accTxs = activeTxs.filter((t) => txMatchesAccount(t, acc, safeAccounts.length));
    accTxs.forEach((t, idx) => matchedTxIds.add(t.id || `${getTxDate(t)}-${idx}-${getTxAmount(t)}`));

    const saldoAwalTxs = accTxs.filter(isSaldoAwalTx);
    const opTxs = accTxs.filter((t) => !isSaldoAwalTx(t));

    const openingFromSettings = Number(acc.saldoAwal ?? acc.initial_balance ?? 0) || 0;
    const openingFromTx = saldoAwalTxs.reduce((s, t) => s + getTxAmount(t), 0);
    // Avoid double-counting: use settings saldoAwal if present (> 0), else opening tx sum
    const effectiveOpening = openingFromSettings > 0 ? openingFromSettings : openingFromTx;

    let opMasuk = 0;
    let opKeluar = 0;
    for (const t of opTxs) {
      const amt = getTxAmount(t);
      if (isMasukTx(t)) opMasuk += amt;
      else if (isKeluarTx(t)) opKeluar += amt;
    }

    const saldoAktual = effectiveOpening + opMasuk - opKeluar;
    return {
      ...acc,
      label: acc.label || acc.nama || acc.bank || "Rekening",
      effectiveOpening,
      openingFromSettings,
      openingFromTx,
      opMasuk,
      opKeluar,
      netOp: opMasuk - opKeluar,
      saldoAktual,
      txCount: opTxs.length,
    };
  });

  // Include any active operational transactions that didn't match a registered bank account
  let unmatchedOpening = 0;
  let unmatchedMasuk = 0;
  let unmatchedKeluar = 0;
  activeTxs.forEach((t, idx) => {
    const key = t.id || `${getTxDate(t)}-${idx}-${getTxAmount(t)}`;
    if (matchedTxIds.has(key)) return;
    const amt = getTxAmount(t);
    if (isSaldoAwalTx(t)) {
      unmatchedOpening += amt;
    } else if (isMasukTx(t)) {
      unmatchedMasuk += amt;
    } else if (isKeluarTx(t)) {
      unmatchedKeluar += amt;
    }
  });

  const totalOpening = accounts.reduce((s, a) => s + a.effectiveOpening, 0) + unmatchedOpening;
  const totalOpMasuk = accounts.reduce((s, a) => s + a.opMasuk, 0) + unmatchedMasuk;
  const totalOpKeluar = accounts.reduce((s, a) => s + a.opKeluar, 0) + unmatchedKeluar;
  const totalNetOp = totalOpMasuk - totalOpKeluar;
  const totalPemasukan = totalOpening + totalOpMasuk;
  const totalPengeluaran = totalOpKeluar;
  const arusKasBersih = totalPemasukan - totalPengeluaran;
  const totalSaldoAktual = totalOpening + totalNetOp;

  const byId = {};
  const byLabel = {};
  for (const a of accounts) {
    if (a.id) byId[a.id] = a;
    if (a.label) byLabel[a.label] = a;
    if (a.nama) byLabel[a.nama] = a;
    if (a.bank) byLabel[a.bank] = a;
  }

  return {
    accounts,
    byId,
    byLabel,
    totalOpening,
    totalOpMasuk,
    totalOpKeluar,
    totalNetOp,
    totalPemasukan,
    totalPengeluaran,
    arusKasBersih,
    totalSaldoAktual,
  };
}

/**
 * Compute per-period cashflow summary with exact Saldo Awal Periode,
 * chronological running balance per row, and category breakdown.
 */
export function computeCashflowPeriodSummary(
  transactions = [],
  bankAccounts = [],
  { dateFrom = "", dateTo = "", rekening = "ALL", arah = "ALL" } = {}
) {
  const safeAccounts = Array.isArray(bankAccounts) ? bankAccounts : [];
  const activeTxs = (transactions || []).filter((t) => !isVoidTx(t));

  // Filter target accounts
  const selectedAccounts =
    !rekening || rekening === "ALL"
      ? safeAccounts
      : safeAccounts.filter(
          (a) =>
            norm(a.id) === norm(rekening) ||
            norm(a.label || a.nama) === norm(rekening) ||
            norm(a.bank) === norm(rekening) ||
            txMatchesAccount({ rekening }, a, safeAccounts.length)
        );

  const matchesRekFilter = (t) => {
    if (!rekening || rekening === "ALL") return true;
    if (selectedAccounts.length > 0) {
      return selectedAccounts.some((a) => txMatchesAccount(t, a, safeAccounts.length));
    }
    return norm(t.rekening).includes(norm(rekening)) || norm(rekening).includes(norm(t.rekening));
  };

  const rekTxs = activeTxs.filter(matchesRekFilter);

  // Base opening balance (counted once)
  const settingsOpening = selectedAccounts.reduce((s, a) => s + (Number(a.saldoAwal ?? a.initial_balance ?? 0) || 0), 0);
  const saTxOpening = rekTxs.filter(isSaldoAwalTx).reduce((s, t) => s + getTxAmount(t), 0);
  const baseOpening = settingsOpening > 0 ? settingsOpening : saTxOpening;

  // Operational txs strictly before dateFrom contribute to Saldo Awal Periode
  const opTxsAll = rekTxs.filter((t) => !isSaldoAwalTx(t));
  let preMasuk = 0;
  let preKeluar = 0;
  const inRangeRaw = [];

  for (const t of opTxsAll) {
    const d = getTxDate(t);
    const amt = getTxAmount(t);
    if (dateFrom && d && d < dateFrom) {
      if (isMasukTx(t)) preMasuk += amt;
      else if (isKeluarTx(t)) preKeluar += amt;
      continue;
    }
    if (dateTo && d && d > dateTo) continue;
    inRangeRaw.push(t);
  }

  const saldoAwalPeriode = baseOpening + preMasuk - preKeluar;

  // Sort chronologically for running balance
  const sortedPeriodAll = [...inRangeRaw].sort((a, b) => {
    const da = getTxDate(a);
    const db = getTxDate(b);
    if (da !== db) return da.localeCompare(db);
    return String(a.createdAt || a.id || "").localeCompare(String(b.createdAt || b.id || ""));
  });

  // Compute running balance across all operational mutations in range
  let running = saldoAwalPeriode;
  const rowsWithBalanceAll = sortedPeriodAll.map((t) => {
    const dir = getTxDirection(t);
    const amt = getTxAmount(t);
    const masuk = dir === "MASUK" ? amt : 0;
    const keluar = dir === "KELUAR" ? amt : 0;
    running = running + masuk - keluar;
    return {
      ...t,
      _tanggal: getTxDate(t),
      _arah: dir,
      _masuk: masuk,
      _keluar: keluar,
      _nominal: amt,
      _kategori: String(t.kategori || t.category || "LAIN-LAIN").trim().replace(/\s+/g, " ").toUpperCase() || "LAIN-LAIN",
      _keterangan: String(t.keterangan || t.description || "-").trim(),
      _rekening: String(t.rekening || "Kas / Bank").trim(),
      _saldoBerjalan: running,
    };
  });

  // Apply optional direction filter (MASUK / KELUAR)
  const rows =
    !arah || arah === "ALL"
      ? rowsWithBalanceAll
      : rowsWithBalanceAll.filter((r) => r._arah === String(arah).toUpperCase());

  const includeOpeningInMasuk = !arah || arah === "ALL" || String(arah).toUpperCase() === "MASUK";
  const totalMasukOp = rows.reduce((s, r) => s + r._masuk, 0);
  const totalMasuk = totalMasukOp + (includeOpeningInMasuk ? saldoAwalPeriode : 0);
  const totalKeluar = rows.reduce((s, r) => s + r._keluar, 0);
  const arusKasBersih = totalMasuk - totalKeluar;
  const saldoAkhirPeriode =
    !arah || arah === "ALL" ? arusKasBersih : running;

  // Category breakdown for Sheet 2
  const catMap = new Map();
  if (includeOpeningInMasuk && saldoAwalPeriode > 0) {
    catMap.set("MASUK||SALDO AWAL PERIODE", {
      arah: "MASUK",
      kategori: "SALDO AWAL PERIODE",
      count: 1,
      total: saldoAwalPeriode,
    });
  }
  for (const r of rows) {
    const key = `${r._arah}||${r._kategori}`;
    if (!catMap.has(key)) {
      catMap.set(key, { arah: r._arah, kategori: r._kategori, count: 0, total: 0 });
    }
    const entry = catMap.get(key);
    entry.count += 1;
    entry.total += r._nominal;
  }
  const categoryBreakdown = Array.from(catMap.values()).sort((a, b) => {
    if (a.arah !== b.arah) return a.arah === "MASUK" ? -1 : 1;
    return b.total - a.total;
  });

  return {
    saldoAwalPeriode,
    totalMasukOp,
    totalMasuk,
    totalKeluar,
    arusKasBersih,
    saldoAkhirPeriode,
    rows,
    categoryBreakdown,
    txCount: rows.length,
  };
}

/**
 * Audit discrepancy between Real Bank Statement Balance and System Book Balance.
 * Detects exact/near-match transactions, cut-off SALDO_AWAL mismatches (e.g. Rp 27.500),
 * BI-FAST/admin fee multiples, duplicate rows, and unverified transactions.
 */
export function findDiscrepancyCandidates(
  transactions = [],
  bankAccounts = [],
  { realBankBalance = 0, rekening = "ALL" } = {}
) {
  const balances = computeAccountBalances(transactions, bankAccounts);
  let systemBalance = balances.totalSaldoAktual;
  let targetAccount = null;

  if (rekening && rekening !== "ALL") {
    targetAccount = balances.accounts.find(
      (a) =>
        norm(a.id) === norm(rekening) ||
        norm(a.label) === norm(rekening) ||
        norm(a.bank) === norm(rekening)
    );
    if (targetAccount) systemBalance = targetAccount.saldoAktual;
  }

  const realBal = Number(realBankBalance || 0);
  const selisih = realBal - systemBalance; // negative => bank is LOWER than system (missing expense / admin fee)
  const absDiff = Math.abs(Math.round(selisih));

  const allTxs = transactions || [];
  const activeTxs = allTxs.filter((t) => !isVoidTx(t));
  const scopedActive = targetAccount
    ? activeTxs.filter((t) => txMatchesAccount(t, targetAccount, balances.accounts.length))
    : activeTxs;
  const scopedAll = targetAccount
    ? allTxs.filter((t) => txMatchesAccount(t, targetAccount, balances.accounts.length))
    : allTxs;

  // 1. Exact or near-match nominal transactions
  const exactMatches =
    absDiff > 0
      ? scopedActive
          .filter((t) => !isSaldoAwalTx(t) && Math.abs(getTxAmount(t) - absDiff) <= 500)
          .slice(0, 15)
          .map((t) => ({
            id: t.id,
            tanggal: getTxDate(t),
            arah: getTxDirection(t),
            nominal: getTxAmount(t),
            kategori: t.kategori || t.category || "-",
            keterangan: t.keterangan || t.description || "-",
          }))
      : [];

  // 2. Cut-off SALDO_AWAL mismatch check (including voided rollover SALDO_AWAL rows!)
  const cutOffMismatches = [];
  const baseOpening = targetAccount ? targetAccount.effectiveOpening : balances.totalOpening;
  const rolloverSaRows = scopedAll.filter((t) => isSaldoAwalTx(t));
  // Sort by date ascending; skip the earliest opening row (base opening)
  const sortedSa = [...rolloverSaRows].sort((a, b) => getTxDate(a).localeCompare(getTxDate(b)));
  for (let i = 1; i < sortedSa.length; i++) {
    const sa = sortedSa[i];
    const saDate = getTxDate(sa);
    const saAmt = getTxAmount(sa);
    let mBefore = 0;
    let kBefore = 0;
    for (const t of scopedActive) {
      if (isSaldoAwalTx(t)) continue;
      if (getTxDate(t) < saDate) {
        if (isMasukTx(t)) mBefore += getTxAmount(t);
        else if (isKeluarTx(t)) kBefore += getTxAmount(t);
      }
    }
    const systemBeforeCutOff = baseOpening + mBefore - kBefore;
    const cutOffDiff = saAmt - systemBeforeCutOff;
    if (cutOffDiff !== 0) {
      cutOffMismatches.push({
        tanggalCutOff: saDate,
        saldoSistemSebelumCutOff: systemBeforeCutOff,
        saldoAwalTercatat: saAmt,
        selisihCutOff: cutOffDiff,
        matchesCurrentDiscrepancy: Math.abs(cutOffDiff) === absDiff,
        isVoidedRow: isVoidTx(sa),
      });
    }
  }

  // 3. Admin fee / BI-FAST multiple check (Rp 2.500 or Rp 6.500)
  const adminFeeHints = [];
  if (absDiff > 0 && absDiff % 2500 === 0 && absDiff <= 250000) {
    adminFeeHints.push({
      unitFee: 2500,
      count: absDiff / 2500,
      label: `Kelipatan persis ${absDiff / 2500}× biaya transfer BI-FAST / admin Rp 2.500`,
    });
  }
  if (absDiff > 0 && absDiff % 6500 === 0 && absDiff <= 260000) {
    adminFeeHints.push({
      unitFee: 6500,
      count: absDiff / 6500,
      label: `Kelipatan persis ${absDiff / 6500}× biaya transfer antar-bank Rp 6.500`,
    });
  }

  const adminTxs = scopedActive.filter(
    (t) => !isSaldoAwalTx(t) && ADMIN_FEE_RE.test(`${t.kategori || ""} ${t.keterangan || ""}`)
  );

  // 4. Potential duplicate active transactions
  const seen = new Map();
  const duplicates = [];
  for (const t of scopedActive) {
    if (isSaldoAwalTx(t)) continue;
    const key = `${getTxDate(t)}|${getTxDirection(t)}|${getTxAmount(t)}|${norm(t.keterangan || t.description)}`;
    if (seen.has(key)) {
      duplicates.push({
        id: t.id,
        tanggal: getTxDate(t),
        arah: getTxDirection(t),
        nominal: getTxAmount(t),
        keterangan: t.keterangan || t.description || "-",
      });
    } else {
      seen.set(key, t);
    }
  }

  const unverifiedCount = scopedActive.filter((t) => !isSaldoAwalTx(t) && !t.isVerified).length;

  return {
    systemBalance,
    realBankBalance: realBal,
    selisih,
    absDiff,
    isBalanced: absDiff === 0,
    recommendedAdjustmentDirection: selisih < 0 ? "KELUAR" : "MASUK",
    exactMatches,
    cutOffMismatches,
    adminFeeHints,
    adminTxCount: adminTxs.length,
    duplicates: duplicates.slice(0, 15),
    unverifiedCount,
    accountLabel: targetAccount ? targetAccount.label : "Semua Rekening Kas & Bank",
  };
}
