import { useState, useMemo } from "react";
import { X, Scale, AlertTriangle, CheckCircle2, Sparkles, Loader2, ShieldCheck } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import { findDiscrepancyCandidates } from "../../utils/cashflowBalance";
import { BankLogoBadge } from "../shared/BrandBadges";
import IndoDateInput from "../shared/IndoDateInput";

const fmtRp = (v) => {
  const n = Math.round(Number(v || 0));
  return `${n < 0 ? "-" : ""}Rp ${Math.abs(n).toLocaleString("id-ID")}`;
};

export default function BalanceDiscrepancyModal({
  open,
  onClose,
  transactions = [],
  bankAccounts = [],
  onAdjusted,
}) {
  const defaultAccountId = bankAccounts[0]?.id || "ALL";
  const [selectedRek, setSelectedRek] = useState(defaultAccountId);
  const [realBalanceRaw, setRealBalanceRaw] = useState("");
  const [adjNote, setAdjNote] = useState("Penyesuaian selisih rekonsiliasi saldo rekening koran (biaya admin/transfer)");
  const [adjKategori, setAdjKategori] = useState("Administrasi Bank");
  const [adjDate, setAdjDate] = useState(() => new Date().toISOString().slice(0, 10));
  const [saving, setSaving] = useState(false);
  const [errorMsg, setErrorMsg] = useState("");
  const [successMsg, setSuccessMsg] = useState("");

  const realBalanceNum = useMemo(() => {
    const cleaned = String(realBalanceRaw || "").replace(/[^\d-]/g, "");
    return cleaned ? Number(cleaned) : 0;
  }, [realBalanceRaw]);

  const hasInput = String(realBalanceRaw || "").trim() !== "";

  const audit = useMemo(
    () =>
      findDiscrepancyCandidates(transactions, bankAccounts, {
        realBankBalance: hasInput ? realBalanceNum : 0,
        rekening: selectedRek,
      }),
    [transactions, bankAccounts, realBalanceNum, hasInput, selectedRek]
  );

  const selectedAccountObj = useMemo(
    () => bankAccounts.find((b) => b.id === selectedRek) || bankAccounts[0] || null,
    [bankAccounts, selectedRek]
  );

  if (!open) return null;

  const handleRecordAdjustment = async () => {
    if (!hasInput || audit.absDiff <= 0) return;
    setSaving(true);
    setErrorMsg("");
    setSuccessMsg("");
    try {
      const rekLabel = selectedAccountObj
        ? `${selectedAccountObj.kodeAkun ? `${selectedAccountObj.kodeAkun} ` : ""}Bank ${selectedAccountObj.bank || selectedAccountObj.nama}`.trim()
        : "1102 Bank BCA";
      const isOut = audit.recommendedAdjustmentDirection === "KELUAR";
      const res = await fetchStoreApi("/transactions", {
        method: "POST",
        body: JSON.stringify({
          tanggal: adjDate,
          date: adjDate,
          tipe: isOut ? "KELUAR" : "MASUK",
          type: isOut ? "out" : "in",
          nominal: audit.absDiff,
          amount: audit.absDiff,
          kategori: adjKategori || "Administrasi Bank",
          category: adjKategori || "Administrasi Bank",
          rekening: rekLabel,
          keterangan: adjNote.trim() || "Penyesuaian selisih saldo rekening koran",
          description: adjNote.trim() || "Penyesuaian selisih saldo rekening koran",
          source: "Audit Rekonsiliasi Selisih",
        }),
      });
      if (!res?.success) {
        throw new Error(res?.error || "Gagal mencatat jurnal penyesuaian selisih.");
      }
      setSuccessMsg(`Jurnal penyesuaian ${fmtRp(audit.absDiff)} (${isOut ? "Pengeluaran" : "Pemasukan"}) berhasil dicatat!`);
      if (typeof onAdjusted === "function") await onAdjusted();
    } catch (err) {
      setErrorMsg(err?.message || "Gagal menyimpan penyesuaian.");
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/45 p-4 backdrop-blur-[2px]">
      <div className="w-full max-w-2xl max-h-[90vh] overflow-y-auto rounded-2xl bg-white shadow-2xl border border-[#E5E7EB]">
        <div className="sticky top-0 z-10 flex items-center justify-between gap-3 border-b border-[#E5E7EB] bg-white px-6 py-4">
          <div className="flex items-center gap-2.5">
            <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-[#FDF2F4] text-[#8E0E24]">
              <Scale className="h-5 w-5" />
            </div>
            <div>
              <h3 className="text-base font-bold text-[#111827]">Cek Selisih Saldo & Audit Rekonsiliasi</h3>
              <p className="text-xs text-[#6B7280]">
                Bandingkan saldo buku sistem dengan saldo riil rekening koran bank & lacak sumber selisih otomatis.
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="rounded-lg p-1.5 text-[#6B7280] hover:bg-[#F3F4F6] hover:text-[#111827] cursor-pointer"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        <div className="space-y-5 p-6">
          {/* Input Rekening & Saldo Riil */}
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1.5">Pilih Rekening Bank</label>
              <div className="flex items-center gap-2">
                {selectedAccountObj && <BankLogoBadge bank={selectedAccountObj.bank || "Bank"} size={32} />}
                <select
                  value={selectedRek}
                  onChange={(e) => setSelectedRek(e.target.value)}
                  className="w-full h-10 rounded-xl border border-[#D1D5DB] bg-white px-3 text-sm font-medium text-[#111827] focus:border-[#8E0E24] focus:outline-none"
                >
                  {bankAccounts.map((b) => (
                    <option key={b.id} value={b.id}>
                      {b.bank} — {b.nama || b.bank}
                    </option>
                  ))}
                  <option value="ALL">Semua Rekening Kas &amp; Bank</option>
                </select>
              </div>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1.5">
                Saldo Riil Rekening Koran Saat Ini (Rp)
              </label>
              <input
                type="text"
                inputMode="numeric"
                value={realBalanceRaw}
                onChange={(e) => {
                  const digits = e.target.value.replace(/[^\d]/g, "");
                  setRealBalanceRaw(digits ? Number(digits).toLocaleString("id-ID") : "");
                  setSuccessMsg("");
                }}
                placeholder="Contoh: 19.543.622"
                className="w-full h-10 rounded-xl border border-[#D1D5DB] bg-white px-3.5 text-sm font-bold tabular-nums text-[#111827] focus:border-[#8E0E24] focus:outline-none"
              />
            </div>
          </div>

          {/* 3 Summary Cards */}
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
            <div className="rounded-xl border border-[#E5E7EB] bg-[#F9FAFB] p-3.5">
              <div className="text-[11px] font-semibold uppercase tracking-wide text-[#6B7280]">Saldo Buku Sistem</div>
              <div className="mt-1 text-base font-bold tabular-nums text-[#111827]">{fmtRp(audit.systemBalance)}</div>
              <div className="mt-0.5 text-[11px] text-[#6B7280] truncate">{audit.accountLabel}</div>
            </div>

            <div className="rounded-xl border border-[#E5E7EB] bg-[#F9FAFB] p-3.5">
              <div className="text-[11px] font-semibold uppercase tracking-wide text-[#6B7280]">Saldo Bank Riil</div>
              <div className="mt-1 text-base font-bold tabular-nums text-[#111827]">
                {hasInput ? fmtRp(audit.realBankBalance) : "—"}
              </div>
              <div className="mt-0.5 text-[11px] text-[#6B7280]">Sesuai mutasi m-Banking / e-Statement</div>
            </div>

            <div
              className={`rounded-xl border p-3.5 ${
                !hasInput
                  ? "border-[#E5E7EB] bg-[#F9FAFB]"
                  : audit.isBalanced
                  ? "border-emerald-200 bg-emerald-50"
                  : "border-[#F5C2C7] bg-[#FDF2F4]"
              }`}
            >
              <div className="text-[11px] font-semibold uppercase tracking-wide text-[#6B7280]">Selisih (Bank − Sistem)</div>
              <div
                className={`mt-1 text-base font-bold tabular-nums ${
                  !hasInput ? "text-[#9CA3AF]" : audit.isBalanced ? "text-[#0D8A4E]" : "text-[#8E0E24]"
                }`}
              >
                {!hasInput ? "—" : audit.isBalanced ? "Rp 0 (KLOP)" : `${audit.selisih > 0 ? "+" : ""}${fmtRp(audit.selisih)}`}
              </div>
              <div className="mt-0.5 text-[11px] text-[#6B7280]">
                {!hasInput
                  ? "Masukkan saldo bank riil"
                  : audit.isBalanced
                  ? "Pembukuan 100% cocok dengan bank"
                  : audit.selisih < 0
                  ? "Bank lebih kecil (ada biaya/keluar belum tercatat)"
                  : "Bank lebih besar (ada masuk/bunga belum tercatat)"}
              </div>
            </div>
          </div>

          {/* Diagnostic Findings */}
          {(hasInput || audit.cutOffMismatches.length > 0) && (
            <div className="space-y-3">
              <div className="flex items-center gap-2 text-xs font-bold uppercase tracking-wide text-[#374151]">
                <Sparkles className="h-3.5 w-3.5 text-[#8E0E24]" />
                Hasil Pelacakan Sumber Selisih Otomatis
              </div>

              {hasInput && audit.isBalanced && (
                <div className="flex items-center gap-2.5 rounded-xl border border-emerald-200 bg-emerald-50 p-3.5 text-xs font-medium text-emerald-800">
                  <CheckCircle2 className="h-4 w-4 shrink-0 text-emerald-600" />
                  Saldo Buku Sistem dan Rekening Koran Bank sudah 100% cocok (selisih Rp 0). Tidak diperlukan jurnal penyesuaian.
                </div>
              )}

              {/* Cut-off SALDO_AWAL Mismatches */}
              {audit.cutOffMismatches.map((m, idx) => (
                <div
                  key={idx}
                  className="rounded-xl border border-amber-200 bg-amber-50/80 p-3.5 text-xs text-amber-950 space-y-1"
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="font-bold flex items-center gap-1.5">
                      <AlertTriangle className="h-4 w-4 text-amber-600 shrink-0" />
                      Selisih Cut-Off Tutup Buku ({m.tanggalCutOff})
                    </span>
                    {m.matchesCurrentDiscrepancy && hasInput && (
                      <span className="rounded-full bg-[#8E0E24] px-2 py-0.5 text-[10px] font-bold text-white">
                        COCOK 100% DENGAN SELISIH
                      </span>
                    )}
                  </div>
                  <p className="leading-relaxed">
                    Saldo hitungan sistem sebelum <strong>{m.tanggalCutOff}</strong> adalah{" "}
                    <strong className="tabular-nums">{fmtRp(m.saldoSistemSebelumCutOff)}</strong>, sedangkan baris{" "}
                    <em>Saldo Awal</em> di tanggal tersebut tercatat{" "}
                    <strong className="tabular-nums">{fmtRp(m.saldoAwalTercatat)}</strong> — selisih tepat{" "}
                    <strong className="tabular-nums text-[#8E0E24]">{fmtRp(m.selisihCutOff)}</strong>.
                  </p>
                </div>
              ))}

              {/* BI-FAST / Admin Fee Multiples */}
              {hasInput && !audit.isBalanced && audit.adminFeeHints.length > 0 && (
                <div className="rounded-xl border border-[#E5E7EB] bg-[#F8F9FA] p-3.5 text-xs text-[#374151] space-y-1">
                  <div className="font-bold text-[#111827]">Indikasi Biaya Admin / Transfer Bank:</div>
                  <ul className="list-disc pl-4 space-y-0.5">
                    {audit.adminFeeHints.map((h, i) => (
                      <li key={i}>{h.label}</li>
                    ))}
                  </ul>
                  <p className="text-[11px] text-[#6B7280]">
                    Total transaksi kategori biaya admin bank yang sudah tercatat: {audit.adminTxCount} baris.
                  </p>
                </div>
              )}

              {/* Exact nominal matches */}
              {hasInput && audit.exactMatches.length > 0 && (
                <div className="rounded-xl border border-[#E5E7EB] bg-white p-3.5 space-y-2">
                  <div className="text-xs font-bold text-[#111827]">
                    Transaksi dengan Nominal Sama / Mendekati {fmtRp(audit.absDiff)} ({audit.exactMatches.length})
                  </div>
                  <div className="max-h-36 overflow-y-auto divide-y divide-[#F3F4F6]">
                    {audit.exactMatches.map((tx) => (
                      <div key={tx.id} className="flex items-center justify-between py-1.5 text-xs">
                        <div className="min-w-0 pr-2">
                          <span className="font-semibold text-[#111827]">{tx.tanggal}</span>
                          <span className="mx-1.5 text-[#9CA3AF]">•</span>
                          <span className="text-[#4B5563] truncate">{tx.keterangan}</span>
                        </div>
                        <span className="font-bold tabular-nums text-[#8E0E24] whitespace-nowrap">{fmtRp(tx.nominal)}</span>
                      </div>
                    ))}
                  </div>
                </div>
              )}

              {/* Duplicates */}
              {audit.duplicates.length > 0 && (
                <div className="rounded-xl border border-amber-200 bg-amber-50/50 p-3.5 space-y-1.5">
                  <div className="text-xs font-bold text-amber-900">
                    Potensi Mutasi Duplikat Terdeteksi ({audit.duplicates.length} baris)
                  </div>
                  <div className="max-h-28 overflow-y-auto divide-y divide-amber-200/50 text-xs">
                    {audit.duplicates.map((d) => (
                      <div key={d.id} className="flex items-center justify-between py-1">
                        <span className="truncate pr-2">
                          {d.tanggal} — {d.keterangan}
                        </span>
                        <span className="font-semibold tabular-nums">{fmtRp(d.nominal)}</span>
                      </div>
                    ))}
                  </div>
                </div>
              )}
            </div>
          )}

          {/* 1-Click Jurnal Penyesuaian */}
          {hasInput && !audit.isBalanced && (
            <div className="rounded-xl border border-[#E5E7EB] bg-[#FAFAFA] p-4 space-y-3">
              <div className="flex items-center justify-between gap-2">
                <div className="text-xs font-bold text-[#111827] flex items-center gap-1.5">
                  <ShieldCheck className="h-4 w-4 text-[#8E0E24]" />
                  Catat Jurnal Penyesuaian Selisih (1-Klik)
                </div>
                <span className="rounded-full bg-[#FDF2F4] px-2.5 py-0.5 text-[11px] font-bold text-[#8E0E24] tabular-nums">
                  {audit.recommendedAdjustmentDirection === "KELUAR" ? "Pengeluaran" : "Pemasukan"} {fmtRp(audit.absDiff)}
                </span>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block text-[11px] font-semibold text-[#4B5563] mb-1">Tanggal Penyesuaian</label>
                  <IndoDateInput
                    size="sm"
                    value={adjDate}
                    onChange={(iso) => setAdjDate(iso)}
                    ariaLabel="Tanggal Penyesuaian"
                  />
                </div>
                <div>
                  <label className="block text-[11px] font-semibold text-[#4B5563] mb-1">Kategori Akun</label>
                  <input
                    type="text"
                    value={adjKategori}
                    onChange={(e) => setAdjKategori(e.target.value)}
                    className="w-full h-9 rounded-lg border border-[#D1D5DB] bg-white px-2.5 text-xs text-[#111827]"
                  />
                </div>
              </div>

              <div>
                <label className="block text-[11px] font-semibold text-[#4B5563] mb-1">Keterangan Jurnal Penyesuaian</label>
                <input
                  type="text"
                  value={adjNote}
                  onChange={(e) => setAdjNote(e.target.value)}
                  className="w-full h-9 rounded-lg border border-[#D1D5DB] bg-white px-3 text-xs text-[#111827]"
                />
              </div>

              {errorMsg && <div className="text-xs font-medium text-red-600">{errorMsg}</div>}
              {successMsg && <div className="text-xs font-medium text-emerald-700">{successMsg}</div>}

              <div className="flex justify-end gap-2 pt-1">
                <button
                  type="button"
                  onClick={onClose}
                  className="h-9 rounded-xl border border-[#D1D5DB] bg-white px-4 text-xs font-semibold text-[#374151] hover:bg-[#F3F4F6] cursor-pointer"
                >
                  Tutup
                </button>
                <button
                  type="button"
                  disabled={saving}
                  onClick={handleRecordAdjustment}
                  className="inline-flex h-9 items-center gap-1.5 rounded-xl bg-[#8E0E24] px-4 text-xs font-semibold text-white hover:bg-[#740B1D] disabled:opacity-60 cursor-pointer"
                >
                  {saving && <Loader2 className="h-3.5 w-3.5 animate-spin" />}
                  Catat Jurnal Penyesuaian Selisih ({fmtRp(audit.absDiff)})
                </button>
              </div>
            </div>
          )}

          {(!hasInput || audit.isBalanced) && (
            <div className="flex justify-end pt-1">
              <button
                type="button"
                onClick={onClose}
                className="h-9 rounded-xl border border-[#D1D5DB] bg-white px-4 text-xs font-semibold text-[#374151] hover:bg-[#F3F4F6] cursor-pointer"
              >
                Tutup
              </button>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
