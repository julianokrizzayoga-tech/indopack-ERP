import { dbAll, dbGet, dbUpsert } from '../db/sqlite.js';
import {
  isPostgresActive,
  pgMarkJournalReversed,
  pgPostJournalEntry,
  pgSeedCoaAccounts,
  pgSimpanKunciPeriode,
} from '../db/postgres.js';
import { isDateInLockedPeriod } from '../middleware/security.js';
import { COA_BY_CODE, COA_SEED, getCoaMeta, resolveAccountCode } from './coa.js';

function errWithStatus(status, code, message) {
  return Object.assign(new Error(message), { status, code });
}

function roundMoney(v) {
  const n = Number(v || 0);
  if (!Number.isFinite(n)) return NaN;
  return Math.round(n * 100) / 100;
}

function toCents(v) {
  return Math.round(Number(v || 0) * 100);
}

function fromCents(c) {
  return Math.round(Number(c || 0)) / 100;
}

export function createDoubleEntryEngine(deps = {}) {
  const _dbAll = deps.dbAllFn || dbAll;
  const _dbGet = deps.dbGetFn || dbGet;
  const _dbUpsert = deps.dbUpsertFn || dbUpsert;
  const _isLocked = deps.isDateInLockedPeriodFn || isDateInLockedPeriod;
  const _isPgActive = deps.isPostgresActiveFn || isPostgresActive;
  const _pgSeedCoa = deps.pgSeedCoaFn || pgSeedCoaAccounts;
  const _pgPostJournal = deps.pgPostJournalFn || pgPostJournalEntry;
  const _pgMarkReversed = deps.pgMarkReversedFn || pgMarkJournalReversed;
  const _pgSimpanKunci = deps.pgSimpanKunciFn || pgSimpanKunciPeriode;
  const _now = deps.nowFn || (() => new Date());

  let seqNonce = 0;

  async function seedCoaAccounts() {
    const existing = _dbAll('coaAccounts') || [];
    const existingCodes = new Set(existing.map((a) => String(a.code || a.id)));
    for (const acc of COA_SEED) {
      if (!existingCodes.has(acc.code)) {
        _dbUpsert('coaAccounts', acc.code, { id: acc.code, ...acc, isActive: true });
      }
    }
    if (_isPgActive()) {
      await _pgSeedCoa(COA_SEED);
    }
    return listCoaAccounts();
  }

  function ensureLocalCoaMap() {
    let list = _dbAll('coaAccounts') || [];
    if (list.length === 0) {
      for (const acc of COA_SEED) {
        _dbUpsert('coaAccounts', acc.code, { id: acc.code, ...acc, isActive: true });
      }
      list = _dbAll('coaAccounts') || COA_SEED.map((a) => ({ id: a.code, ...a, isActive: true }));
    }
    return new Map(list.filter((a) => a.isActive !== false).map((a) => [String(a.code || a.id), a]));
  }

  function listCoaAccounts() {
    const map = ensureLocalCoaMap();
    return Array.from(map.values()).sort((a, b) => String(a.code).localeCompare(String(b.code)));
  }

  function nextEntryNumber(tgl) {
    const ym = String(tgl || '').slice(0, 7).replace('-', '') || _now().toISOString().slice(0, 7).replace('-', '');
    const entries = _dbAll('journalEntries') || [];
    let maxSeq = 0;
    const prefix = `JE-${ym}-`;
    for (const e of entries) {
      const num = String(e.entryNumber || '');
      if (num.startsWith(prefix)) {
        const tail = parseInt(num.slice(prefix.length), 10);
        if (Number.isFinite(tail) && tail > maxSeq) maxSeq = tail;
      }
    }
    seqNonce = (seqNonce + 1) % 1000;
    return `${prefix}${String(maxSeq + 1).padStart(4, '0')}`;
  }

  function buildValidatedEntry({
    tanggal,
    keterangan = '-',
    refType = 'MANUAL',
    refId = '',
    lines = [],
    user = 'System',
    bypassLock = false,
    reversalOf = '',
  } = {}) {
    const tgl = String(tanggal || _now().toISOString()).slice(0, 10);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(tgl)) {
      throw errWithStatus(400, 'INVALID_DATE', `Format tanggal jurnal tidak valid: ${tanggal}`);
    }

    const locked = _isLocked(tgl);
    if (locked && !bypassLock) {
      throw errWithStatus(409, 'PERIOD_LOCKED', `Periode ${locked.label || locked.dari} sudah dikunci.`);
    }

    if (!Array.isArray(lines) || lines.length < 2) {
      throw errWithStatus(400, 'MIN_2_LINES', 'Jurnal double-entry minimal membutuhkan 2 baris (Debit dan Kredit).');
    }

    const coaMap = ensureLocalCoaMap();
    const validCodes = new Set(coaMap.keys());
    const idSeed = `${Date.now()}-${Math.floor(Math.random() * 10000)}-${++seqNonce}`;
    const entryId = `JRN-E-${idSeed}`;

    let sumDebitCents = 0;
    let sumKreditCents = 0;
    const normalizedLines = [];

    for (let i = 0; i < lines.length; i++) {
      const raw = lines[i] || {};
      const rawAcc = raw.accountCode ?? raw.akun ?? raw.account ?? '';
      const code = resolveAccountCode(rawAcc, validCodes);
      if (!code || !coaMap.has(code)) {
        throw errWithStatus(400, 'UNKNOWN_COA_ACCOUNT', `Akun CoA tidak dikenali: "${rawAcc}".`);
      }

      const debit = roundMoney(raw.debit ?? 0);
      const kredit = roundMoney(raw.kredit ?? 0);
      if (!Number.isFinite(debit) || !Number.isFinite(kredit) || debit < 0 || kredit < 0) {
        throw errWithStatus(400, 'NEGATIVE_AMOUNT', `Nominal debit/kredit pada baris ${i + 1} tidak valid.`);
      }
      if (debit > 0 && kredit > 0) {
        throw errWithStatus(400, 'BOTH_SIDES_NONZERO', `Baris ${i + 1} tidak boleh mengisi Debit dan Kredit sekaligus.`);
      }
      if (debit === 0 && kredit === 0) {
        throw errWithStatus(400, 'ZERO_LINE', `Baris ${i + 1} harus memiliki nominal Debit > 0 atau Kredit > 0.`);
      }

      sumDebitCents += toCents(debit);
      sumKreditCents += toCents(kredit);

      const meta = coaMap.get(code) || getCoaMeta(code);
      normalizedLines.push({
        id: `${entryId}-L${i + 1}`,
        entryId,
        lineNo: i + 1,
        accountCode: code,
        accountName: meta?.name || code,
        debit,
        kredit,
        pesanan: String(raw.pesanan || refId || ''),
        memo: String(raw.memo || (rawAcc && rawAcc !== code && !rawAcc.startsWith(code) ? rawAcc : '') || ''),
        tanggal: tgl,
      });
    }

    if (sumDebitCents <= 0 || sumDebitCents !== sumKreditCents) {
      throw errWithStatus(
        400,
        'UNBALANCED_JOURNAL',
        `Jurnal tidak seimbang: Total Debit Rp ${fromCents(sumDebitCents).toLocaleString('id-ID')} != Total Kredit Rp ${fromCents(sumKreditCents).toLocaleString('id-ID')}.`
      );
    }

    const totalNominal = fromCents(sumDebitCents);
    const entry = {
      id: entryId,
      entryNumber: nextEntryNumber(tgl),
      tanggal: tgl,
      keterangan: String(keterangan || '-').trim() || '-',
      refType: String(refType || 'MANUAL').toUpperCase(),
      refId: String(refId || ''),
      status: 'POSTED',
      reversalOf: String(reversalOf || ''),
      reversedBy: '',
      totalDebit: totalNominal,
      totalKredit: totalNominal,
      createdBy: String(user || 'System'),
      createdAt: _now().toISOString(),
    };

    const debitLegs = normalizedLines.filter((l) => l.debit > 0);
    const kreditLegs = normalizedLines.filter((l) => l.kredit > 0);
    const firstD = debitLegs[0];
    const firstK = kreditLegs[0];
    const legacySummary = {
      id: `JRN-${idSeed}`,
      journalEntryId: entry.id,
      entryNumber: entry.entryNumber,
      tanggal: entry.tanggal,
      keterangan: entry.keterangan,
      debitAkun: debitLegs.length > 1
        ? `${firstD.accountCode} ${firstD.accountName} (+${debitLegs.length - 1})`
        : (firstD.memo || `${firstD.accountCode} ${firstD.accountName}`),
      kreditAkun: kreditLegs.length > 1
        ? `${firstK.accountCode} ${firstK.accountName} (+${kreditLegs.length - 1})`
        : (firstK.memo || `${firstK.accountCode} ${firstK.accountName}`),
      nominal: totalNominal,
      isSplit: normalizedLines.length > 2,
      lineCount: normalizedLines.length,
      refId: entry.refId,
      refType: entry.refType,
      user: entry.createdBy,
      createdAt: entry.createdAt,
    };

    return { entry, lines: normalizedLines, legacySummary };
  }

  function persistLocal({ entry, lines, legacySummary, syncLegacy = true }) {
    _dbUpsert('journalEntries', entry.id, entry);
    for (const ln of lines) {
      _dbUpsert('journalLines', ln.id, ln);
    }
    if (syncLegacy && legacySummary) {
      _dbUpsert('jurnal', legacySummary.id, legacySummary);
    }
  }

  async function postJournalEntry(input = {}) {
    const syncLegacy = input.syncLegacy !== false;
    const built = buildValidatedEntry(input);
    if (_isPgActive()) {
      const persistedEntry = await _pgPostJournal(built.entry, built.lines, syncLegacy ? built.legacySummary : null);
      if (persistedEntry) built.entry = persistedEntry;
    } else {
      persistLocal({ ...built, syncLegacy });
    }
    return built;
  }

  /**
   * Synchronous-return convenience wrapper for legacy callers while keeping
   * validation & relational journal_entries/journal_lines atomic in Postgres queue.
   */
  function postJournalEntrySync(input = {}) {
    const syncLegacy = input.syncLegacy !== false;
    const built = buildValidatedEntry(input);
    if (_isPgActive()) {
      // Optimistically update local collections immediately AND persist atomically in Postgres
      persistLocal({ ...built, syncLegacy });
      Promise.resolve(_pgPostJournal(built.entry, built.lines, syncLegacy ? built.legacySummary : null))
        .catch((err) => console.error('[DoubleEntry] Async Postgres post failed:', err.message));
    } else {
      persistLocal({ ...built, syncLegacy });
    }
    return built;
  }

  async function reverseJournalEntry(entryId, { tanggal, keterangan, user = 'System', bypassLock = false } = {}) {
    const orig = _dbGet('journalEntries', entryId);
    if (!orig) {
      throw errWithStatus(404, 'ENTRY_NOT_FOUND', `Entri jurnal ${entryId} tidak ditemukan.`);
    }
    if (orig.status === 'REVERSED' || orig.reversedBy) {
      throw errWithStatus(409, 'ALREADY_REVERSED', `Entri jurnal ${orig.entryNumber || entryId} sudah pernah dibalik.`);
    }

    const origLines = (_dbAll('journalLines') || [])
      .filter((l) => l.entryId === entryId)
      .sort((a, b) => Number(a.lineNo || 0) - Number(b.lineNo || 0));

    if (origLines.length < 2) {
      throw errWithStatus(404, 'LINES_NOT_FOUND', `Baris detail jurnal ${entryId} tidak ditemukan.`);
    }

    const reversedLines = origLines.map((l) => ({
      accountCode: l.accountCode,
      debit: Number(l.kredit || 0),
      kredit: Number(l.debit || 0),
      pesanan: l.pesanan || '',
      memo: l.memo ? `[Pembalik] ${l.memo}` : `[Pembalik ${orig.entryNumber || orig.id}]`,
    }));

    const revBuilt = await postJournalEntry({
      tanggal: tanggal || orig.tanggal,
      keterangan: keterangan || `Jurnal Pembalik (${orig.entryNumber || orig.id}): ${orig.keterangan}`,
      refType: 'REVERSAL',
      refId: orig.refId || orig.id,
      reversalOf: orig.id,
      lines: reversedLines,
      user,
      bypassLock,
    });

    const updatedOrig = {
      ...orig,
      status: 'REVERSED',
      reversedBy: revBuilt.entry.id,
      reversedAt: _now().toISOString(),
      reversedByUser: String(user || 'System'),
    };
    if (_isPgActive()) {
      await _pgMarkReversed(orig.id, revBuilt.entry.id);
    } else {
      _dbUpsert('journalEntries', orig.id, updatedOrig);
    }

    return {
      original: updatedOrig,
      reversal: revBuilt.entry,
      lines: revBuilt.lines,
    };
  }

  async function reverseEntriesByRef(refId, { tanggal, keterangan, user = 'System', bypassLock = false } = {}) {
    if (!refId) return [];
    const targetRef = String(refId).trim();
    const candidates = (_dbAll('journalEntries') || []).filter(
      (e) => e.refId === targetRef && e.status === 'POSTED' && e.refType !== 'REVERSAL'
    );
    const results = [];
    for (const entry of candidates) {
      const rev = await reverseJournalEntry(entry.id, {
        tanggal: tanggal || entry.tanggal,
        keterangan: keterangan || `Void/Batal Dokumen ${targetRef}: ${entry.keterangan}`,
        user,
        bypassLock,
      });
      results.push(rev);
    }
    return results;
  }

  function buildJoinedLines({ from, to, asOf, excludeClosing = false } = {}) {
    const entries = _dbAll('journalEntries') || [];
    const lines = _dbAll('journalLines') || [];
    const entryMap = new Map();
    for (const e of entries) {
      const tgl = String(e.tanggal || '').slice(0, 10);
      if (from && tgl < from) continue;
      if (to && tgl > to) continue;
      if (asOf && tgl > asOf) continue;
      if (excludeClosing && e.refType === 'TUTUP_BUKU') continue;
      entryMap.set(e.id, e);
    }
    const validLines = [];
    for (const ln of lines) {
      const parent = entryMap.get(ln.entryId);
      if (parent) validLines.push({ ...ln, entry: parent });
    }
    return { entries: Array.from(entryMap.values()), lines: validLines };
  }

  function listJournalEntries({ from, to, accountCode, refType, status } = {}) {
    const entries = _dbAll('journalEntries') || [];
    const lines = _dbAll('journalLines') || [];
    const linesByEntry = new Map();
    for (const ln of lines) {
      if (!linesByEntry.has(ln.entryId)) linesByEntry.set(ln.entryId, []);
      linesByEntry.get(ln.entryId).push(ln);
    }

    return entries
      .filter((e) => {
        const tgl = String(e.tanggal || '').slice(0, 10);
        if (from && tgl < from) return false;
        if (to && tgl > to) return false;
        if (refType && e.refType !== refType) return false;
        if (status && e.status !== status) return false;
        if (accountCode) {
          const eLines = linesByEntry.get(e.id) || [];
          if (!eLines.some((l) => l.accountCode === accountCode)) return false;
        }
        return true;
      })
      .map((e) => ({
        ...e,
        lines: (linesByEntry.get(e.id) || []).slice().sort((a, b) => Number(a.lineNo || 0) - Number(b.lineNo || 0)),
      }))
      .sort((a, b) => `${b.tanggal}T${b.entryNumber}`.localeCompare(`${a.tanggal}T${a.entryNumber}`));
  }

  function getTrialBalance({ from, to, asOf, excludeClosing = false } = {}) {
    const coaList = listCoaAccounts();
    const { lines } = buildJoinedLines({ from, to, asOf, excludeClosing });
    const agg = new Map(
      coaList.map((a) => [
        a.code,
        {
          code: a.code,
          name: a.name,
          accountType: a.accountType,
          normalBalance: a.normalBalance,
          debitCents: 0,
          kreditCents: 0,
        },
      ])
    );

    for (const ln of lines) {
      const slot = agg.get(ln.accountCode) || {
        code: ln.accountCode,
        name: ln.accountName || ln.accountCode,
        accountType: getCoaMeta(ln.accountCode)?.accountType || 'BEBAN',
        normalBalance: getCoaMeta(ln.accountCode)?.normalBalance || 'DEBIT',
        debitCents: 0,
        kreditCents: 0,
      };
      slot.debitCents += toCents(ln.debit);
      slot.kreditCents += toCents(ln.kredit);
      agg.set(ln.accountCode, slot);
    }

    let totalDebitCents = 0;
    let totalKreditCents = 0;
    let totalEndingDebitCents = 0;
    let totalEndingKreditCents = 0;

    const rows = Array.from(agg.values())
      .map((s) => {
        totalDebitCents += s.debitCents;
        totalKreditCents += s.kreditCents;
        const diff = s.debitCents - s.kreditCents;
        const endingDebitCents = diff > 0 ? diff : 0;
        const endingKreditCents = diff < 0 ? -diff : 0;
        totalEndingDebitCents += endingDebitCents;
        totalEndingKreditCents += endingKreditCents;
        const naturalCents = s.normalBalance === 'DEBIT' ? s.debitCents - s.kreditCents : s.kreditCents - s.debitCents;
        return {
          code: s.code,
          name: s.name,
          accountType: s.accountType,
          normalBalance: s.normalBalance,
          debit: fromCents(s.debitCents),
          kredit: fromCents(s.kreditCents),
          endingDebit: fromCents(endingDebitCents),
          endingKredit: fromCents(endingKreditCents),
          netBalance: fromCents(naturalCents),
          hasActivity: s.debitCents > 0 || s.kreditCents > 0,
        };
      })
      .sort((a, b) => a.code.localeCompare(b.code));

    const selisihCents = totalDebitCents - totalKreditCents;
    return {
      rows,
      totalDebit: fromCents(totalDebitCents),
      totalKredit: fromCents(totalKreditCents),
      totalEndingDebit: fromCents(totalEndingDebitCents),
      totalEndingKredit: fromCents(totalEndingKreditCents),
      selisih: fromCents(selisihCents),
      isBalanced: selisihCents === 0 && totalEndingDebitCents === totalEndingKreditCents,
    };
  }

  function getGeneralLedger({ accountCode, from, to } = {}) {
    const coaMap = ensureLocalCoaMap();
    const targetCode = accountCode ? resolveAccountCode(accountCode, new Set(coaMap.keys())) : null;
    if (accountCode && !targetCode) {
      throw errWithStatus(400, 'UNKNOWN_COA_ACCOUNT', `Akun CoA tidak dikenali: ${accountCode}`);
    }

    const entries = _dbAll('journalEntries') || [];
    const lines = _dbAll('journalLines') || [];
    const entryMap = new Map(entries.map((e) => [e.id, e]));

    const relevant = lines
      .map((l) => ({ ...l, entry: entryMap.get(l.entryId) }))
      .filter((l) => l.entry && (!targetCode || l.accountCode === targetCode))
      .sort((a, b) => {
        const cmpTgl = `${a.entry.tanggal}T${a.entry.entryNumber}`.localeCompare(`${b.entry.tanggal}T${b.entry.entryNumber}`);
        return cmpTgl !== 0 ? cmpTgl : Number(a.lineNo || 0) - Number(b.lineNo || 0);
      });

    const accountsOut = [];
    const grouped = new Map();
    for (const item of relevant) {
      if (!grouped.has(item.accountCode)) grouped.set(item.accountCode, []);
      grouped.get(item.accountCode).push(item);
    }

    const codes = targetCode ? [targetCode] : Array.from(grouped.keys()).sort();
    for (const code of codes) {
      const meta = coaMap.get(code) || getCoaMeta(code) || { code, name: code, accountType: 'ASET', normalBalance: 'DEBIT' };
      const accLines = grouped.get(code) || [];
      let openingCents = 0;
      let periodDebitCents = 0;
      let periodKreditCents = 0;
      const periodEntries = [];

      const signDelta = (ln) =>
        meta.normalBalance === 'DEBIT'
          ? toCents(ln.debit) - toCents(ln.kredit)
          : toCents(ln.kredit) - toCents(ln.debit);

      let runningCents = 0;
      for (const ln of accLines) {
        const tgl = String(ln.entry.tanggal || '').slice(0, 10);
        if (from && tgl < from) {
          openingCents += signDelta(ln);
          runningCents = openingCents;
          continue;
        }
        if (to && tgl > to) continue;

        runningCents += signDelta(ln);
        periodDebitCents += toCents(ln.debit);
        periodKreditCents += toCents(ln.kredit);
        periodEntries.push({
          id: ln.id,
          entryId: ln.entry.id,
          entryNumber: ln.entry.entryNumber,
          tanggal: tgl,
          keterangan: ln.entry.keterangan,
          refType: ln.entry.refType,
          refId: ln.entry.refId,
          status: ln.entry.status,
          debit: Number(ln.debit || 0),
          kredit: Number(ln.kredit || 0),
          runningBalance: fromCents(runningCents),
          pesanan: ln.pesanan || '',
          memo: ln.memo || '',
        });
      }

      accountsOut.push({
        code: meta.code,
        name: meta.name,
        accountType: meta.accountType,
        normalBalance: meta.normalBalance,
        openingBalance: fromCents(openingCents),
        totalDebit: fromCents(periodDebitCents),
        totalKredit: fromCents(periodKreditCents),
        closingBalance: fromCents(periodEntries.length ? periodEntries[periodEntries.length - 1].runningBalance * 100 : openingCents),
        entries: periodEntries,
      });
    }

    return targetCode ? (accountsOut[0] || null) : { accounts: accountsOut };
  }

  function getProfitLoss({ from, to } = {}) {
    // Period P&L excludes TUTUP_BUKU closing entries so closed periods still report true revenue/expense
    const tb = getTrialBalance({ from, to, excludeClosing: true });
    let pendapatanCents = 0;
    let hppCents = 0;
    let bebanCents = 0;

    const pendapatanRows = [];
    const hppRows = [];
    const bebanRows = [];

    for (const row of tb.rows) {
      if (row.accountType === 'PENDAPATAN') {
        const net = toCents(row.kredit) - toCents(row.debit);
        pendapatanCents += net;
        if (row.hasActivity) pendapatanRows.push({ ...row, net: fromCents(net) });
      } else if (row.accountType === 'HPP') {
        const net = toCents(row.debit) - toCents(row.kredit);
        hppCents += net;
        if (row.hasActivity) hppRows.push({ ...row, net: fromCents(net) });
      } else if (row.accountType === 'BEBAN') {
        const net = toCents(row.debit) - toCents(row.kredit);
        bebanCents += net;
        if (row.hasActivity) bebanRows.push({ ...row, net: fromCents(net) });
      }
    }

    const labaKotorCents = pendapatanCents - hppCents;
    const labaBersihCents = labaKotorCents - bebanCents;

    return {
      source: 'LEDGER',
      from: from || null,
      to: to || null,
      pendapatan: fromCents(pendapatanCents),
      hpp: fromCents(hppCents),
      labaKotor: fromCents(labaKotorCents),
      beban: fromCents(bebanCents),
      labaBersih: fromCents(labaBersihCents),
      breakdown: {
        pendapatan: pendapatanRows,
        hpp: hppRows,
        beban: bebanRows,
      },
    };
  }

  function getBalanceSheet({ asOf } = {}) {
    // Balance sheet uses ALL posted+reversed lines up to asOf (NO fake plug!)
    const tb = getTrialBalance({ asOf, excludeClosing: false });
    const byCode = new Map(tb.rows.map((r) => [r.code, r]));

    let totalAsetCents = 0;
    let totalKewajibanCents = 0;
    let totalEkuitasAkunCents = 0;
    let labaPeriodeBerjalanCents = 0;

    const asetAccounts = [];
    const kewajibanAccounts = [];
    const ekuitasAccounts = [];

    for (const row of tb.rows) {
      if (row.accountType === 'ASET') {
        const netCents = toCents(row.debit) - toCents(row.kredit);
        totalAsetCents += netCents;
        if (row.hasActivity) asetAccounts.push({ ...row, balance: fromCents(netCents) });
      } else if (row.accountType === 'KEWAJIBAN') {
        const netCents = toCents(row.kredit) - toCents(row.debit);
        totalKewajibanCents += netCents;
        if (row.hasActivity) kewajibanAccounts.push({ ...row, balance: fromCents(netCents) });
      } else if (row.accountType === 'EKUITAS') {
        const netCents = toCents(row.kredit) - toCents(row.debit);
        totalEkuitasAkunCents += netCents;
        if (row.hasActivity) ekuitasAccounts.push({ ...row, balance: fromCents(netCents) });
      } else {
        // 4xxx, 5xxx, 6xxx not yet closed into 3400
        labaPeriodeBerjalanCents += toCents(row.kredit) - toCents(row.debit);
      }
    }

    const totalEkuitasCents = totalEkuitasAkunCents + labaPeriodeBerjalanCents;
    const totalKewajibanDanEkuitasCents = totalKewajibanCents + totalEkuitasCents;
    const selisihCents = totalAsetCents - totalKewajibanDanEkuitasCents;

    const balOf = (code, kreditNormal = false) => {
      const r = byCode.get(code);
      if (!r) return 0;
      return kreditNormal ? roundMoney(r.kredit - r.debit) : roundMoney(r.debit - r.kredit);
    };

    const kasBank = balOf('1100');
    const piutangUsaha = roundMoney(balOf('1200') + balOf('1210'));
    const persediaanFifo = balOf('1300');
    const asetTetapBersih = roundMoney(balOf('1400') + balOf('1410'));
    const ppnMasukan = balOf('1500');

    const utangUsaha = balOf('2100', true);
    const grniKliring = balOf('2150', true);
    const titipanCustomer = balOf('2200', true);
    const ppnKeluaran = balOf('2300', true);

    const modalAwal = roundMoney(balOf('3100', true) + balOf('3300', true));
    const prive = roundMoney(-balOf('3200', true));
    const labaDitahanTutupBuku = balOf('3400', true);
    const labaPeriodeBerjalan = fromCents(labaPeriodeBerjalanCents);

    return {
      source: 'LEDGER',
      asOf: asOf || null,
      aset: {
        kasBank,
        piutangUsaha,
        persediaanFifo,
        asetTetapBersih,
        ppnMasukan,
        totalAset: fromCents(totalAsetCents),
        accounts: asetAccounts,
      },
      kewajiban: {
        utangUsaha,
        grniKliring,
        titipanCustomer,
        ppnKeluaran,
        hutangUsaha: roundMoney(utangUsaha + grniKliring),
        hutangGaji: 0,
        totalKewajiban: fromCents(totalKewajibanCents),
        accounts: kewajibanAccounts,
      },
      ekuitas: {
        modalAwal,
        prive,
        labaDitahan: roundMoney(labaDitahanTutupBuku + labaPeriodeBerjalan),
        labaDitahanTutupBuku,
        labaPeriodeBerjalan,
        totalEkuitas: fromCents(totalEkuitasCents),
        accounts: ekuitasAccounts,
      },
      totalAset: fromCents(totalAsetCents),
      totalKewajibanDanEkuitas: fromCents(totalKewajibanDanEkuitasCents),
      selisih: fromCents(selisihCents),
      isBalanced: selisihCents === 0 && tb.isBalanced,
    };
  }

  async function closeAccountingPeriod({ dari, sampai, label, user = 'Owner' } = {}) {
    const nextDari = String(dari || '').slice(0, 10);
    const nextSampai = String(sampai || '').slice(0, 10);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(nextDari) || !/^\d{4}-\d{2}-\d{2}$/.test(nextSampai) || nextDari > nextSampai) {
      throw errWithStatus(400, 'INVALID_PERIOD', 'Rentang tanggal dari & sampai tidak valid.');
    }

    // Sum ALL P&L accounts inside [dari, sampai] INCLUDING previous TUTUP_BUKU -> 100% idempotent
    const tb = getTrialBalance({ from: nextDari, to: nextSampai, excludeClosing: false });
    const closingLines = [];
    let netProfitCents = 0; // Credit side increases Equity (3400)

    for (const row of tb.rows) {
      if (!['PENDAPATAN', 'HPP', 'BEBAN'].includes(row.accountType)) continue;
      // Current balance = credit - debit
      const credMinusDeb = toCents(row.kredit) - toCents(row.debit);
      if (credMinusDeb === 0) continue;
      netProfitCents += credMinusDeb;
      if (credMinusDeb > 0) {
        // Normally credit (Revenue) -> debit to zero out
        closingLines.push({
          accountCode: row.code,
          debit: fromCents(credMinusDeb),
          kredit: 0,
          memo: `Penutupan akun ${row.code} ${row.name}`,
        });
      } else {
        // Normally debit (COGS/Expense) -> credit to zero out
        closingLines.push({
          accountCode: row.code,
          debit: 0,
          kredit: fromCents(-credMinusDeb),
          memo: `Penutupan akun ${row.code} ${row.name}`,
        });
      }
    }

    let closingEntry = null;
    if (closingLines.length > 0) {
      if (netProfitCents > 0) {
        closingLines.push({
          accountCode: '3400',
          debit: 0,
          kredit: fromCents(netProfitCents),
          memo: `Laba Bersih Periode ${nextDari} s/d ${nextSampai}`,
        });
      } else if (netProfitCents < 0) {
        closingLines.push({
          accountCode: '3400',
          debit: fromCents(-netProfitCents),
          kredit: 0,
          memo: `Rugi Bersih Periode ${nextDari} s/d ${nextSampai}`,
        });
      }

      if (closingLines.length >= 2) {
        const posted = await postJournalEntry({
          tanggal: nextSampai,
          keterangan: `Jurnal Penutup Periode (${label || `${nextDari} s/d ${nextSampai}`})`,
          refType: 'TUTUP_BUKU',
          refId: `TUTUP-BUKU-${nextSampai}`,
          lines: closingLines,
          user,
          bypassLock: true,
        });
        closingEntry = posted.entry;
      }
    }

    const finalKey = `LOCK-${nextDari}-${nextSampai}`;
    const existingLock = _dbGet('kunciPeriode', finalKey) || {};
    const lockRecord = {
      ...existingLock,
      id: finalKey,
      label: label || existingLock.label || `Tutup Buku ${nextDari} s/d ${nextSampai}`,
      dari: nextDari,
      sampai: nextSampai,
      locked: true,
      closingEntryId: closingEntry?.id || existingLock.closingEntryId || '',
      closedNetIncome: fromCents(netProfitCents),
      updatedBy: user,
      updatedAt: _now().toISOString(),
    };

    if (_isPgActive()) {
      await _pgSimpanKunci(lockRecord);
    } else {
      _dbUpsert('kunciPeriode', finalKey, lockRecord);
    }

    return {
      lock: lockRecord,
      closingEntry,
      closedNetIncome: fromCents(netProfitCents),
    };
  }

  return {
    COA_SEED,
    COA_BY_CODE,
    seedCoaAccounts,
    listCoaAccounts,
    listJournalEntries,
    postJournalEntry,
    postJournalEntrySync,
    reverseJournalEntry,
    reverseEntriesByRef,
    closeAccountingPeriod,
    getTrialBalance,
    getGeneralLedger,
    getProfitLoss,
    getBalanceSheet,
  };
}

const defaultEngine = createDoubleEntryEngine();

export const seedCoaAccounts = defaultEngine.seedCoaAccounts;
export const listCoaAccounts = defaultEngine.listCoaAccounts;
export const listJournalEntries = defaultEngine.listJournalEntries;
export const postJournalEntry = defaultEngine.postJournalEntry;
export const postJournalEntrySync = defaultEngine.postJournalEntrySync;
export const reverseJournalEntry = defaultEngine.reverseJournalEntry;
export const reverseEntriesByRef = defaultEngine.reverseEntriesByRef;
export const closeAccountingPeriod = defaultEngine.closeAccountingPeriod;
export const getTrialBalance = defaultEngine.getTrialBalance;
export const getGeneralLedger = defaultEngine.getGeneralLedger;
export const getProfitLoss = defaultEngine.getProfitLoss;
export const getBalanceSheet = defaultEngine.getBalanceSheet;
