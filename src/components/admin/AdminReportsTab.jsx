import { useState, useEffect, useMemo } from "react";
import {
  Download,
  FileSpreadsheet,
  TrendingUp,
  DollarSign,
  Percent,
  Lock,
  AlertTriangle,
  CheckCircle2,
  Plus,
  X,
  RotateCcw,
  BookOpen,
  Scale,
} from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import { subscribeVpsSync } from "../../utils/vpsRealtime";
import { exportPembukuanIndopack, exportEmployeePerformanceExcel } from "../../utils/excelExport";
import DateRangePopover from "../shared/DateRangePopover";
import IndoDateInput from "../shared/IndoDateInput";
import CashflowExportModal from "./CashflowExportModal";

const fmtRp = (v) => `Rp ${Math.round(Number(v || 0)).toLocaleString("id-ID")}`;

export default function AdminReportsTab({ userRole = "Owner" }) {
  const [subTab, setSubTab] = useState("LABA_RUGI"); // LABA_RUGI | NERACA | NERACA_SALDO | BUKU_BESAR | JURNAL | PPN_CORETAX | HPP_HARGA | KUNCI_PERIODE
  const [invoices, setInvoices] = useState([]);
  const [products, setProducts] = useState([]);
  const [transactions, setTransactions] = useState([]);
  const [hutang, setHutang] = useState([]);
  const [coaList, setCoaList] = useState([]);
  const [journalEntries, setJournalEntries] = useState([]);
  const [trialBalance, setTrialBalance] = useState(null);
  const [profitLoss, setProfitLoss] = useState(null);
  const [balanceSheet, setBalanceSheet] = useState(null);
  const [selectedGlAccount, setSelectedGlAccount] = useState("1100");
  const [generalLedger, setGeneralLedger] = useState(null);
  const [ppnSummary, setPpnSummary] = useState(null);
  const [gajiList, setGajiList] = useState([]);
  const [resepHpp, setResepHpp] = useState([]);
  const [locks, setLocks] = useState([]);
  const [lockedDate, setLockedDate] = useState(() => localStorage.getItem("indopack_kunci_periode") || "");
  const [closeRange, setCloseRange] = useState(() => {
    const now = new Date();
    const ym = now.toISOString().slice(0, 7);
    return { dari: `${ym}-01`, sampai: now.toISOString().slice(0, 10), label: `Tutup Buku ${ym}` };
  });
  const [dateFrom, setDateFrom] = useState("");
  const [dateTo, setDateTo] = useState("");
  const [datePreset, setDatePreset] = useState("ALL");
  const [lockMsg, setLockMsg] = useState("");
  const [isBomOpen, setIsBomOpen] = useState(false);
  const [bomForm, setBomForm] = useState({
    namaProduk: "Cup 16oz PP Sablon",
    sku: "",
    hargaCupPolos: 300,
    hargaTutup: 170,
    biayaTinta: 40,
    jasaSablon: 35,
    overhead: 15,
    hargaJual: 850,
  });

  // Modal + Buat Jurnal Multi-Baris
  const [isEntryModalOpen, setIsEntryModalOpen] = useState(false);
  const [entryForm, setEntryForm] = useState({
    tanggal: new Date().toISOString().slice(0, 10),
    keterangan: "",
    refId: "",
    lines: [
      { accountCode: "1100", debit: "", kredit: "", pesanan: "" },
      { accountCode: "4100", debit: "", kredit: "", pesanan: "" },
    ],
  });
  const [entryErr, setEntryErr] = useState("");
  const [actionBanner, setActionBanner] = useState("");
  const [isCashflowExportOpen, setIsCashflowExportOpen] = useState(false);
  const [bankAccounts, setBankAccounts] = useState(() => {
    try {
      const raw = localStorage.getItem("indopack_bank_accounts");
      if (raw) {
        const parsed = JSON.parse(raw);
        if (Array.isArray(parsed)) return parsed.filter((b) => b && b.aktif !== false);
      }
    } catch {}
    return [];
  });

  const buildQs = () => {
    const p = new URLSearchParams();
    if (dateFrom) p.set("from", dateFrom);
    if (dateTo) p.set("to", dateTo);
    const s = p.toString();
    return s ? `?${s}` : "";
  };

  const load = async () => {
    const qs = buildQs();
    const asOfQs = dateTo ? `?asOf=${encodeURIComponent(dateTo)}` : "";
    const glParams = new URLSearchParams({ accountCode: selectedGlAccount || "1100" });
    if (dateFrom) glParams.set("from", dateFrom);
    if (dateTo) glParams.set("to", dateTo);

    const [
      iRes,
      pRes,
      tRes,
      hpRes,
      kRes,
      rRes,
      coaRes,
      jeRes,
      tbRes,
      plRes,
      bsRes,
      glRes,
      ppnRes,
      gRes,
      bankRes,
    ] = await Promise.all([
      fetchStoreApi("/invoices"),
      fetchStoreApi("/products"),
      fetchStoreApi("/transactions"),
      fetchStoreApi("/hutang-piutang"),
      fetchStoreApi("/kunci-periode"),
      fetchStoreApi("/resep-hpp"),
      fetchStoreApi("/jurnal/coa"),
      fetchStoreApi(`/jurnal/entries${qs}`),
      fetchStoreApi(`/reports/trial-balance${qs}`),
      fetchStoreApi(`/reports/profit-loss${qs}`),
      fetchStoreApi(`/reports/balance-sheet${asOfQs}`),
      fetchStoreApi(`/reports/general-ledger?${glParams.toString()}`),
      fetchStoreApi("/rekonsiliasi/ppn-summary"),
      fetchStoreApi("/gaji"),
      fetchStoreApi("/app-settings/bank_accounts"),
    ]);

    if (iRes?.success) setInvoices(iRes.data || []);
    if (pRes?.success) setProducts(pRes.data || []);
    if (tRes?.success) setTransactions(tRes.data || []);
    if (hpRes?.success) setHutang(hpRes.data?.hutang || []);
    if (kRes?.success) {
      setLocks(kRes.data || []);
      if (kRes.data?.[0]?.sampai) setLockedDate(kRes.data[0].sampai);
    }
    if (rRes?.success) setResepHpp(rRes.data || []);
    if (coaRes?.success) setCoaList(coaRes.data || []);
    if (jeRes?.success) setJournalEntries(jeRes.data || []);
    if (tbRes?.success) setTrialBalance(tbRes.data || null);
    if (plRes?.success) setProfitLoss(plRes.data || null);
    if (bsRes?.success) setBalanceSheet(bsRes.data || null);
    if (glRes?.success) setGeneralLedger(glRes.data || null);
    if (ppnRes?.success) setPpnSummary(ppnRes.data || null);
    if (gRes?.success) setGajiList(gRes.data || []);
    if (bankRes?.success && Array.isArray(bankRes.data)) {
      setBankAccounts(bankRes.data.filter((b) => b && b.aktif !== false));
    }
  };

  useEffect(() => {
    load();
    return subscribeVpsSync(["jurnal", "journalEntries", "journalLines", "invoices", "transactions"], () => load());
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [dateFrom, dateTo, selectedGlAccount]);

  const totalPiutangInv = useMemo(
    () => invoices.reduce((s, i) => s + (Number(i.sisaTagihan) || 0), 0),
    [invoices]
  );
  const nilaiStokFifo = useMemo(
    () => products.reduce((s, p) => s + Number(p.stock || 0) * Number(p.costPrice || 0), 0),
    [products]
  );

  const ledgerPendapatan = Number(profitLoss?.pendapatan ?? 0);
  const ledgerHpp = Number(profitLoss?.hpp ?? 0);
  const ledgerBeban = Number(profitLoss?.beban ?? 0);
  const ledgerLabaBersih = Number(profitLoss?.labaBersih ?? 0);

  const lowMarginProducts = products.filter((p) => {
    const jual = Number(p.price || 0);
    const hpp = Number(p.costPrice || Math.round(jual * 0.68));
    if (jual <= 0) return false;
    return ((jual - hpp) / jual) * 100 < 15;
  });

  const exportFullWorkbook = () => {
    exportPembukuanIndopack(`PEMBUKUAN-INDOPACK-${new Date().toISOString().slice(0, 10)}.xlsx`, {
      products,
      invoices,
      transactions,
      hutang,
      gaji: gajiList,
      noteExtras: { modalAwal: Number(balanceSheet?.ekuitas?.modalAwal || 0) },
    });
  };

  const exportCoretaxCsv = () => {
    const csvCell = (val) => `"${String(val ?? "").replaceAll('"', '""')}"`;
    const headers = ["NPWP_NIK", "Nama_Pembeli", "No_Faktur", "Tanggal", "DPP", "PPN_11_Pct", "PPh_1_5_Pct", "Total"];
    const rows = (invoices || []).map((inv) => {
      const total = Number(inv.totalAmount || inv.grandTotal) || 0;
      const ppnPct = Number(inv.ppnPct || 0);
      const pphPct = Number(inv.pphPct || 0);
      const dpp = ppnPct > 0 ? Math.round(total / (1 + ppnPct / 100)) : total;
      const ppn = ppnPct > 0 ? total - dpp : 0;
      const pph = pphPct > 0 ? Math.round(dpp * (pphPct / 100)) : 0;
      return [
        inv.npwp || inv.nik || "0000000000000000",
        inv.customerName || inv.customer || inv.pelanggan || "Pembeli Umum",
        inv.invoiceNumber || inv.nomorInvoice || inv.id || "-",
        (inv.tanggal || inv.createdAt || "").slice(0, 10),
        dpp,
        ppn,
        pph,
        total,
      ]
        .map(csvCell)
        .join(",");
    });
    const csvContent = "\uFEFF" + [headers.join(","), ...rows].join("\n");
    const blob = new Blob([csvContent], { type: "text/csv;charset=utf-8;" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = `CORETAX-EFAKTUR-INDOPACK-${new Date().toISOString().slice(0, 10)}.csv`;
    a.click();
    URL.revokeObjectURL(url);
  };

  const handleSaveBom = async (e) => {
    e.preventDefault();
    await fetchStoreApi("/resep-hpp", {
      method: "POST",
      body: JSON.stringify({
        ...bomForm,
        hargaCupPolos: Number(bomForm.hargaCupPolos),
        hargaTutup: Number(bomForm.hargaTutup),
        biayaTinta: Number(bomForm.biayaTinta),
        jasaSablon: Number(bomForm.jasaSablon),
        overhead: Number(bomForm.overhead),
        hargaJual: Number(bomForm.hargaJual),
      }),
    });
    setIsBomOpen(false);
    load();
  };

  const handleSaveLock = async () => {
    if (!lockedDate) return;
    localStorage.setItem("indopack_kunci_periode", lockedDate);
    const res = await fetchStoreApi("/kunci-periode", {
      method: "POST",
      body: JSON.stringify({
        dari: `${lockedDate.slice(0, 7)}-01`,
        sampai: lockedDate,
        label: `Kunci Tanggal ${lockedDate}`,
        locked: true,
      }),
    });
    setLockMsg(res?.success ? `Periode terkunci s/d ${lockedDate}` : res?.error || "Gagal mengunci (hanya Owner).");
    load();
  };

  const handleClosePeriodAuto = async (e) => {
    e.preventDefault();
    setLockMsg("");
    const res = await fetchStoreApi("/kunci-periode/close", {
      method: "POST",
      body: JSON.stringify(closeRange),
    });
    if (res?.success) {
      const ci = res.closingEntry?.entryNumber ? ` • Jurnal Penutup: ${res.closingEntry.entryNumber}` : " • Saldo laba/rugi bersih 0";
      setLockMsg(`Tutup Buku berhasil (${closeRange.dari} s/d ${closeRange.sampai}) -> Laba Ditahan (3400): ${fmtRp(res.closedNetIncome)}${ci}`);
      load();
    } else {
      setLockMsg(res?.error || "Gagal menutup buku (khusus Owner).");
    }
  };

  const entryTotals = useMemo(() => {
    let deb = 0;
    let kre = 0;
    for (const ln of entryForm.lines) {
      deb += Number(ln.debit || 0);
      kre += Number(ln.kredit || 0);
    }
    return {
      debit: deb,
      kredit: kre,
      balanced: deb > 0 && Math.round(deb * 100) === Math.round(kre * 100),
    };
  }, [entryForm.lines]);

  const handleSubmitMultiEntry = async (e) => {
    e.preventDefault();
    setEntryErr("");
    if (!entryTotals.balanced) {
      setEntryErr("Total Debit dan Kredit wajib seimbang (> 0) sebelum posting.");
      return;
    }
    const lines = entryForm.lines
      .filter((l) => Number(l.debit || 0) > 0 || Number(l.kredit || 0) > 0)
      .map((l) => ({
        accountCode: l.accountCode,
        debit: Number(l.debit || 0),
        kredit: Number(l.kredit || 0),
        pesanan: l.pesanan || entryForm.refId || "",
      }));
    const res = await fetchStoreApi("/jurnal/entries", {
      method: "POST",
      body: JSON.stringify({
        tanggal: entryForm.tanggal,
        keterangan: entryForm.keterangan,
        refType: "MANUAL",
        refId: entryForm.refId,
        lines,
      }),
    });
    if (!res?.success) {
      setEntryErr(res?.error || "Gagal memposting entri jurnal.");
      return;
    }
    setIsEntryModalOpen(false);
    setActionBanner(`Berhasil memposting jurnal ${res.data?.entryNumber || "baru"} ke General Ledger.`);
    setEntryForm({
      tanggal: new Date().toISOString().slice(0, 10),
      keterangan: "",
      refId: "",
      lines: [
        { accountCode: "1100", debit: "", kredit: "", pesanan: "" },
        { accountCode: "4100", debit: "", kredit: "", pesanan: "" },
      ],
    });
    load();
  };

  const handleReverseEntry = async (entry) => {
    if (!window.confirm(`Buat Jurnal Pembalik (Reversal) untuk ${entry.entryNumber || entry.id}?`)) return;
    const res = await fetchStoreApi(`/jurnal/entries/${encodeURIComponent(entry.id)}/reverse`, {
      method: "POST",
      body: JSON.stringify({}),
    });
    if (res?.success) {
      setActionBanner(`Jurnal Pembalik ${res.data?.reversal?.entryNumber || ""} berhasil dibuat.`);
      load();
    } else {
      setActionBanner(res?.error || "Gagal membalik jurnal.");
    }
  };

  return (
    <div className="space-y-5">
      {/* KPI Overview */}
      <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
        <div className="bento-card p-5">
          <div className="text-[11px] font-bold text-[#6B7280] uppercase flex items-center gap-1">
            <TrendingUp size={13} className="text-[#8E0E24]" /> Pendapatan (Ledger 4xxx)
          </div>
          <div className="text-xl font-bold tabular-nums mt-1">{fmtRp(ledgerPendapatan)}</div>
        </div>
        <div className="bento-card p-5">
          <div className="text-[11px] font-bold text-[#6B7280] uppercase flex items-center gap-1">
            <DollarSign size={13} className="text-emerald-500" /> Laba Bersih (Ledger)
          </div>
          <div className={`text-xl font-bold tabular-nums mt-1 ${ledgerLabaBersih < 0 ? "text-[#8E0E24]" : "text-emerald-600"}`}>
            {fmtRp(ledgerLabaBersih)}
          </div>
        </div>
        <div className="bento-card p-5">
          <div className="text-[11px] font-bold text-[#6B7280] uppercase flex items-center gap-1">
            <Percent size={13} className="text-blue-500" /> Persediaan (Ledger 1300)
          </div>
          <div className="text-xl font-bold tabular-nums mt-1">{fmtRp(balanceSheet?.aset?.persediaanFifo ?? nilaiStokFifo)}</div>
        </div>
        <div className="bento-card p-5">
          <div className="text-[11px] font-bold text-[#6B7280] uppercase">Piutang (Ledger 1200)</div>
          <div className="text-xl font-bold tabular-nums mt-1 text-[#8E0E24]">{fmtRp(balanceSheet?.aset?.piutangUsaha ?? totalPiutangInv)}</div>
        </div>
      </div>

      {actionBanner && (
        <div className="rounded-[12px] border border-[#BBF7D0] bg-[#ECFDF3] px-4 py-2.5 text-xs font-semibold text-[#0C844B] flex items-center justify-between gap-2">
          <span>{actionBanner}</span>
          <button type="button" onClick={() => setActionBanner("")} className="cursor-pointer"><X size={14} /></button>
        </div>
      )}

      {/* 3-Col Directory + Export Sidebar & 9-Col Main Report Workspace */}
      <div className="grid grid-cols-1 xl:grid-cols-12 items-start gap-4">
        <aside className="xl:col-span-3 space-y-4">
          <div className="bento-card p-4 space-y-2">
            <h2 className="px-2 pb-2 text-[15px] font-bold text-[#111827]">Pusat Laporan Ledger</h2>
            <nav aria-label="Daftar Laporan Keuangan" className="flex flex-col gap-1">
              {[
                { id: "LABA_RUGI", label: "Laba Rugi (Ledger 4-6xxx)" },
                { id: "NERACA", label: "Neraca Keuangan (Zero-Plug)" },
                { id: "NERACA_SALDO", label: "Neraca Saldo (Trial Balance)" },
                { id: "BUKU_BESAR", label: "Buku Besar (General Ledger)" },
                { id: "JURNAL", label: `Jurnal Umum Multi-Baris (${journalEntries.length})` },
                { id: "PPN_CORETAX", label: "Pajak PPN & CoreTax" },
                { id: "HPP_HARGA", label: `Audit HPP & Resep BoM (${resepHpp.length})` },
                { id: "KUNCI_PERIODE", label: "Tutup Buku Otomatis (3400)" },
              ].map((t) => (
                <button
                  key={t.id}
                  type="button"
                  onClick={() => setSubTab(t.id)}
                  className={`flex w-full items-center justify-between rounded-[12px] px-3 py-2.5 text-left text-[13px] transition-colors cursor-pointer ${
                    subTab === t.id
                      ? "border border-[#F5C2C7] bg-[#FDF2F4] font-bold text-[#8E0E24]"
                      : "border border-transparent font-medium text-[#4B5563] hover:bg-[#F2F4F7] hover:text-[#111827]"
                  }`}
                >
                  <span className="truncate">{t.label}</span>
                </button>
              ))}
            </nav>
          </div>

          <div className="bento-card p-4 space-y-4">
            <div>
              <h2 className="text-[15px] font-bold text-[#111827]">Periode &amp; Ekspor</h2>
              <p className="text-[11px] text-[#6B7280] mt-0.5">Filter ledger dan unduh workbook Excel standar korporat</p>
            </div>
            <DateRangePopover
              dateFrom={dateFrom}
              dateTo={dateTo}
              preset={datePreset}
              align="left"
              onChange={({ from, to, preset }) => {
                setDateFrom(from);
                setDateTo(to);
                setDatePreset(preset);
              }}
            />
            <div className="rounded-[12px] border border-[#E5E7EB] bg-[#F5F6F8] p-3 space-y-1.5 text-xs">
              <div className="flex justify-between">
                <span className="text-[#6B7280]">Entri Ledger</span>
                <span className="font-bold tabular-nums">{journalEntries.length} JE</span>
              </div>
              <div className="flex justify-between">
                <span className="text-[#6B7280]">Trial Balance</span>
                <span className={`font-bold ${trialBalance?.isBalanced ? "text-[#0C844B]" : "text-[#8E0E24]"}`}>
                  {trialBalance ? (trialBalance.isBalanced ? "SEIMBANG" : `Selisih ${fmtRp(trialBalance.selisih)}`) : "-"}
                </span>
              </div>
              <div className="flex justify-between">
                <span className="text-[#6B7280]">Periode Kunci</span>
                <span className="font-bold tabular-nums text-[#8E0E24]">{lockedDate || "Terbuka"}</span>
              </div>
            </div>
            <div className="space-y-2">
              <button type="button" onClick={() => setIsCashflowExportOpen(true)} className="btn-brand w-full text-xs">
                <FileSpreadsheet size={14} /> Unduh Cashflow Per Periode (.xlsx / PDF)
              </button>
              <button type="button" onClick={exportFullWorkbook} className="btn-secondary w-full text-xs">
                <Download size={14} /> Download Pembukuan Lengkap (.xlsx)
              </button>
              <button type="button" onClick={exportCoretaxCsv} className="btn-secondary w-full text-xs">
                <FileSpreadsheet size={14} /> Export CSV e-Faktur CoreTax
              </button>
              <button type="button" onClick={() => exportEmployeePerformanceExcel()} className="btn-secondary w-full text-xs">
                <FileSpreadsheet size={14} className="text-[#8E0E24]" /> Ekspor Performa Karyawan (.xlsx)
              </button>
            </div>
          </div>
        </aside>

        {/* MAIN CONTENT (9-Col) */}
        <section className="xl:col-span-9 space-y-4">
          {subTab === "LABA_RUGI" && (
            <article className="bento-card overflow-hidden">
              <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[#E5E7EB] px-5 py-4">
                <div>
                  <h2 className="text-[15px] font-bold text-[#111827]">Laporan Laba Rugi (100% General Ledger)</h2>
                  <p className="text-[11px] text-[#6B7280]">Dihitung langsung dari baris jurnal Pendapatan (4xxx), HPP (5xxx), dan Beban (6xxx)</p>
                </div>
                <span className="rounded-full bg-[#FDF2F4] px-2.5 py-0.5 text-[11px] font-semibold text-[#8E0E24]">
                  {dateFrom || "Semua Periode"}{dateTo ? ` s/d ${dateTo}` : ""}
                </span>
              </div>
              <div className="overflow-x-auto">
                <table className="w-full border-collapse text-left text-xs">
                  <thead>
                    <tr className="border-b border-[#E5E7EB] bg-[#F5F6F8] text-[#4B5563] text-[11px] font-semibold">
                      <th className="px-5 py-2.5">Kode</th>
                      <th className="px-5 py-2.5">Akun Pembukuan (CoA)</th>
                      <th className="px-5 py-2.5 text-right">Saldo (IDR)</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-[#E5E7EB]">
                    <tr className="bg-[#F8F9FA]"><td colSpan={3} className="px-5 py-2 text-[11px] font-bold uppercase text-[#6B7280]">A. Pendapatan (4xxx)</td></tr>
                    {(profitLoss?.breakdown?.pendapatan || []).length === 0 ? (
                      <tr><td colSpan={3} className="px-5 py-2.5 text-[#6B7280]">Belum ada posting pendapatan.</td></tr>
                    ) : (
                      profitLoss.breakdown.pendapatan.map((r) => (
                        <tr key={r.code}>
                          <td className="px-5 py-2.5 num-mono font-bold text-[#8E0E24]">{r.code}</td>
                          <td className="px-5 py-2.5 font-medium text-[#111827]">{r.name}</td>
                          <td className="px-5 py-2.5 text-right num-mono font-semibold">{fmtRp(r.net)}</td>
                        </tr>
                      ))
                    )}
                    <tr className="bg-[#F8F9FA]"><td colSpan={3} className="px-5 py-2 text-[11px] font-bold uppercase text-[#6B7280]">B. Harga Pokok Penjualan &amp; Produksi (5xxx)</td></tr>
                    {(profitLoss?.breakdown?.hpp || []).length === 0 ? (
                      <tr><td colSpan={3} className="px-5 py-2.5 text-[#6B7280]">Belum ada posting HPP / Sablon.</td></tr>
                    ) : (
                      profitLoss.breakdown.hpp.map((r) => (
                        <tr key={r.code}>
                          <td className="px-5 py-2.5 num-mono font-bold text-[#8E0E24]">{r.code}</td>
                          <td className="px-5 py-2.5 font-medium text-[#111827]">{r.name}</td>
                          <td className="px-5 py-2.5 text-right num-mono font-semibold text-[#8E0E24]">- {fmtRp(r.net)}</td>
                        </tr>
                      ))
                    )}
                    <tr className="bg-[#F9FAFB] font-bold">
                      <td colSpan={2} className="px-5 py-3 text-[#111827]">Laba Kotor (Gross Profit)</td>
                      <td className="px-5 py-3 text-right num-mono text-[#111827]">{fmtRp(profitLoss?.labaKotor ?? 0)}</td>
                    </tr>
                    <tr className="bg-[#F8F9FA]"><td colSpan={3} className="px-5 py-2 text-[11px] font-bold uppercase text-[#6B7280]">C. Beban Operasional &amp; Penjualan (6xxx)</td></tr>
                    {(profitLoss?.breakdown?.beban || []).length === 0 ? (
                      <tr><td colSpan={3} className="px-5 py-2.5 text-[#6B7280]">Belum ada posting beban operasional.</td></tr>
                    ) : (
                      profitLoss.breakdown.beban.map((r) => (
                        <tr key={r.code}>
                          <td className="px-5 py-2.5 num-mono font-bold text-[#8E0E24]">{r.code}</td>
                          <td className="px-5 py-2.5 font-medium text-[#111827]">{r.name}</td>
                          <td className="px-5 py-2.5 text-right num-mono font-semibold text-[#8E0E24]">- {fmtRp(r.net)}</td>
                        </tr>
                      ))
                    )}
                    <tr className="bg-[#ECFDF3]/70">
                      <td colSpan={2} className="px-5 py-3.5 font-bold text-[#0C844B]">Laba / Rugi Bersih (Net Income)</td>
                      <td className="px-5 py-3.5 text-right num-mono font-extrabold text-[#0C844B]">{fmtRp(ledgerLabaBersih)}</td>
                    </tr>
                  </tbody>
                </table>
              </div>
            </article>
          )}

          {subTab === "NERACA" && (() => {
            const seimbang = Boolean(balanceSheet?.isBalanced ?? true);
            const selisihNeraca = Number(balanceSheet?.selisih ?? 0);
            return (
              <article className="bento-card overflow-hidden">
                <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[#E5E7EB] px-5 py-4">
                  <div>
                    <h2 className="text-[15px] font-bold text-[#111827]">Neraca Keuangan Ledger (Aset = Kewajiban + Ekuitas)</h2>
                    <p className="text-[11px] text-[#6B7280]">100% diturunkan dari Trial Balance tanpa angka paksaan (Zero-Plug Verification)</p>
                  </div>
                  <span className={`rounded-full px-2.5 py-0.5 text-[11px] font-bold ${seimbang ? "bg-[#ECFDF3] text-[#0D8A4E]" : "bg-[#FDF2F4] text-[#8E0E24]"}`}>
                    {seimbang ? "SEIMBANG (Selisih Rp 0)" : `TIDAK SEIMBANG (Selisih ${fmtRp(selisihNeraca)})`}
                  </span>
                </div>
                <div className="overflow-x-auto">
                  <table className="w-full border-collapse text-left text-xs">
                    <thead>
                      <tr className="border-b border-[#E5E7EB] bg-[#F5F6F8] text-[#4B5563] text-[11px] font-semibold">
                        <th className="px-5 py-2.5">Kode</th>
                        <th className="px-5 py-2.5">Pos Akun Neraca (CoA)</th>
                        <th className="px-5 py-2.5 text-right">Saldo (IDR)</th>
                      </tr>
                    </thead>
                    <tbody className="divide-y divide-[#E5E7EB]">
                      <tr className="bg-[#F8F9FA]"><td colSpan={3} className="px-5 py-2 text-[11px] font-extrabold uppercase text-[#6B7280]">A. Aset (1xxx)</td></tr>
                      {(balanceSheet?.aset?.accounts || []).length === 0 ? (
                        <tr><td colSpan={3} className="px-5 py-3 text-[#6B7280]">Belum ada saldo aset tercatat di ledger.</td></tr>
                      ) : (
                        balanceSheet.aset.accounts.map((a) => (
                          <tr key={a.code}>
                            <td className="px-5 py-2.5 num-mono font-bold text-[#8E0E24]">{a.code}</td>
                            <td className="px-5 py-2.5 font-medium text-[#111827]">{a.name}</td>
                            <td className="px-5 py-2.5 text-right num-mono font-semibold">{fmtRp(a.balance)}</td>
                          </tr>
                        ))
                      )}
                      <tr className="bg-[#FDF2F4]/70">
                        <td colSpan={2} className="px-5 py-3 font-bold text-[#8E0E24]">Total Aset</td>
                        <td className="px-5 py-3 text-right num-mono font-bold text-[#8E0E24]">{fmtRp(balanceSheet?.totalAset ?? 0)}</td>
                      </tr>

                      <tr className="bg-[#F8F9FA]"><td colSpan={3} className="px-5 py-2 text-[11px] font-extrabold uppercase text-[#6B7280]">B. Kewajiban (2xxx)</td></tr>
                      {(balanceSheet?.kewajiban?.accounts || []).length === 0 ? (
                        <tr><td colSpan={3} className="px-5 py-3 text-[#6B7280]">Belum ada saldo kewajiban.</td></tr>
                      ) : (
                        balanceSheet.kewajiban.accounts.map((k) => (
                          <tr key={k.code}>
                            <td className="px-5 py-2.5 num-mono font-bold text-[#8E0E24]">{k.code}</td>
                            <td className="px-5 py-2.5 font-medium text-[#111827]">{k.name}</td>
                            <td className="px-5 py-2.5 text-right num-mono font-semibold">{fmtRp(k.balance)}</td>
                          </tr>
                        ))
                      )}
                      <tr className="bg-[#F9FAFB] font-bold">
                        <td colSpan={2} className="px-5 py-2.5 text-[#111827]">Total Kewajiban</td>
                        <td className="px-5 py-2.5 text-right num-mono">{fmtRp(balanceSheet?.kewajiban?.totalKewajiban ?? 0)}</td>
                      </tr>

                      <tr className="bg-[#F8F9FA]"><td colSpan={3} className="px-5 py-2 text-[11px] font-extrabold uppercase text-[#6B7280]">C. Ekuitas (3xxx &amp; Laba Periode Berjalan)</td></tr>
                      {(balanceSheet?.ekuitas?.accounts || []).map((eq) => (
                        <tr key={eq.code}>
                          <td className="px-5 py-2.5 num-mono font-bold text-[#8E0E24]">{eq.code}</td>
                          <td className="px-5 py-2.5 font-medium text-[#111827]">{eq.name}</td>
                          <td className="px-5 py-2.5 text-right num-mono font-semibold">{fmtRp(eq.balance)}</td>
                        </tr>
                      ))}
                      <tr>
                        <td className="px-5 py-2.5 num-mono font-bold text-[#0C844B]">4-6xxx</td>
                        <td className="px-5 py-2.5 font-medium text-[#111827]">Laba / (Rugi) Periode Berjalan (Belum Ditutup Buku)</td>
                        <td className="px-5 py-2.5 text-right num-mono font-semibold text-[#0C844B]">{fmtRp(balanceSheet?.ekuitas?.labaPeriodeBerjalan ?? 0)}</td>
                      </tr>
                      <tr className="bg-[#ECFDF3]/70">
                        <td colSpan={2} className="px-5 py-3 font-bold text-[#0C844B]">Total Kewajiban + Ekuitas</td>
                        <td className="px-5 py-3 text-right num-mono font-bold text-[#0C844B]">{fmtRp(balanceSheet?.totalKewajibanDanEkuitas ?? 0)}</td>
                      </tr>
                    </tbody>
                  </table>
                </div>
              </article>
            );
          })()}

          {subTab === "NERACA_SALDO" && (
            <article className="bento-card overflow-hidden">
              <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[#E5E7EB] px-5 py-4">
                <div>
                  <h2 className="text-[15px] font-bold text-[#111827] flex items-center gap-1.5">
                    <Scale size={16} className="text-[#8E0E24]" /> Neraca Saldo (Trial Balance — 28 Akun CoA)
                  </h2>
                  <p className="text-[11px] text-[#6B7280]">Memverifikasi keseimbangan mutlak Total Debit vs Total Kredit seluruh akun buku besar</p>
                </div>
                <span className={`rounded-full px-2.5 py-0.5 text-[11px] font-bold ${trialBalance?.isBalanced ? "bg-[#ECFDF3] text-[#0D8A4E]" : "bg-[#FDF2F4] text-[#8E0E24]"}`}>
                  {trialBalance?.isBalanced ? "TRIAL BALANCE SEIMBANG" : `SELISIH ${fmtRp(trialBalance?.selisih || 0)}`}
                </span>
              </div>
              <div className="overflow-x-auto">
                <table className="w-full border-collapse text-left text-xs">
                  <thead>
                    <tr className="border-b border-[#E5E7EB] bg-[#F5F6F8] text-[#4B5563] text-[11px] font-semibold">
                      <th className="px-4 py-2.5">Kode</th>
                      <th className="px-4 py-2.5">Nama Akun CoA</th>
                      <th className="px-4 py-2.5">Kelompok</th>
                      <th className="px-4 py-2.5 text-right">Mutasi Debit</th>
                      <th className="px-4 py-2.5 text-right">Mutasi Kredit</th>
                      <th className="px-4 py-2.5 text-right">Saldo Akhir Debit</th>
                      <th className="px-4 py-2.5 text-right">Saldo Akhir Kredit</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-[#E5E7EB]">
                    {(trialBalance?.rows || []).map((r) => (
                      <tr key={r.code} className={r.hasActivity ? "hover:bg-[#F9FAFB]" : "opacity-55"}>
                        <td className="px-4 py-2 num-mono font-bold text-[#8E0E24]">{r.code}</td>
                        <td className="px-4 py-2 font-medium text-[#111827]">{r.name}</td>
                        <td className="px-4 py-2 text-[11px] text-[#6B7280]">{r.accountType}</td>
                        <td className="px-4 py-2 text-right num-mono">{fmtRp(r.debit)}</td>
                        <td className="px-4 py-2 text-right num-mono">{fmtRp(r.kredit)}</td>
                        <td className="px-4 py-2 text-right num-mono font-semibold">{r.endingDebit > 0 ? fmtRp(r.endingDebit) : "-"}</td>
                        <td className="px-4 py-2 text-right num-mono font-semibold">{r.endingKredit > 0 ? fmtRp(r.endingKredit) : "-"}</td>
                      </tr>
                    ))}
                    <tr className="bg-[#FDF2F4]/80 font-extrabold">
                      <td colSpan={3} className="px-4 py-3 text-[#8E0E24]">TOTAL NERACA SALDO</td>
                      <td className="px-4 py-3 text-right num-mono">{fmtRp(trialBalance?.totalDebit ?? 0)}</td>
                      <td className="px-4 py-3 text-right num-mono">{fmtRp(trialBalance?.totalKredit ?? 0)}</td>
                      <td className="px-4 py-3 text-right num-mono text-[#0C844B]">{fmtRp(trialBalance?.totalEndingDebit ?? 0)}</td>
                      <td className="px-4 py-3 text-right num-mono text-[#0C844B]">{fmtRp(trialBalance?.totalEndingKredit ?? 0)}</td>
                    </tr>
                  </tbody>
                </table>
              </div>
            </article>
          )}

          {subTab === "BUKU_BESAR" && (
            <article className="bento-card p-5 space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div>
                  <h2 className="text-[15px] font-bold text-[#111827] flex items-center gap-1.5">
                    <BookOpen size={16} className="text-[#8E0E24]" /> Buku Besar per Akun (General Ledger)
                  </h2>
                  <p className="text-[11px] text-[#6B7280]">Riwayat debit, kredit &amp; saldo berjalan real-time per akun CoA</p>
                </div>
                <select
                  className="bento-input w-full sm:w-72 text-xs font-semibold"
                  value={selectedGlAccount}
                  onChange={(e) => setSelectedGlAccount(e.target.value)}
                >
                  {(coaList.length ? coaList : [{ code: "1100", name: "Kas & Bank" }]).map((a) => (
                    <option key={a.code} value={a.code}>
                      {a.code} — {a.name} ({a.accountType})
                    </option>
                  ))}
                </select>
              </div>

              <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 text-xs">
                <div className="p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB]">
                  <div className="text-[10px] font-bold uppercase text-[#6B7280]">Saldo Awal</div>
                  <div className="font-bold num-mono mt-0.5">{fmtRp(generalLedger?.openingBalance ?? 0)}</div>
                </div>
                <div className="p-3 rounded-xl bg-[#ECFDF3] border border-[#BBF7D0]">
                  <div className="text-[10px] font-bold uppercase text-[#0C844B]">Total Debit</div>
                  <div className="font-bold num-mono text-[#0C844B] mt-0.5">{fmtRp(generalLedger?.totalDebit ?? 0)}</div>
                </div>
                <div className="p-3 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7]">
                  <div className="text-[10px] font-bold uppercase text-[#8E0E24]">Total Kredit</div>
                  <div className="font-bold num-mono text-[#8E0E24] mt-0.5">{fmtRp(generalLedger?.totalKredit ?? 0)}</div>
                </div>
                <div className="p-3 rounded-xl bg-[#F8F9FA] border border-[#111827]/15">
                  <div className="text-[10px] font-bold uppercase text-[#6B7280]">Saldo Akhir</div>
                  <div className="font-extrabold num-mono text-[#111827] mt-0.5">{fmtRp(generalLedger?.closingBalance ?? 0)}</div>
                </div>
              </div>

              <div className="overflow-x-auto">
                <table className="w-full text-left text-xs">
                  <thead>
                    <tr className="border-b border-[#E5E7EB] bg-[#F5F6F8] text-[#6B7280] uppercase text-[10.5px]">
                      <th className="py-2.5 px-3">Tanggal</th>
                      <th className="py-2.5 px-3">No. Jurnal</th>
                      <th className="py-2.5 px-3">Keterangan</th>
                      <th className="py-2.5 px-3">Memo / Pesanan</th>
                      <th className="py-2.5 px-3 text-right">Debit</th>
                      <th className="py-2.5 px-3 text-right">Kredit</th>
                      <th className="py-2.5 px-3 text-right">Saldo Berjalan</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-[#E5E7EB]">
                    {(generalLedger?.entries || []).length === 0 ? (
                      <tr><td colSpan={7} className="py-8 text-center text-[#6B7280]">Belum ada mutasi pada akun {selectedGlAccount}.</td></tr>
                    ) : (
                      generalLedger.entries.map((row) => (
                        <tr key={row.id} className="hover:bg-[#F9FAFB]">
                          <td className="py-2 px-3 num-mono text-[#6B7280] whitespace-nowrap">{row.tanggal}</td>
                          <td className="py-2 px-3 num-mono font-bold text-[#8E0E24] whitespace-nowrap">{row.entryNumber}</td>
                          <td className="py-2 px-3 text-[#111827]">{row.keterangan}</td>
                          <td className="py-2 px-3 text-[#6B7280] text-[11px]">{row.memo || row.pesanan || "-"}</td>
                          <td className="py-2 px-3 text-right num-mono text-[#0C844B] font-semibold">{row.debit > 0 ? fmtRp(row.debit) : "-"}</td>
                          <td className="py-2 px-3 text-right num-mono text-[#8E0E24] font-semibold">{row.kredit > 0 ? fmtRp(row.kredit) : "-"}</td>
                          <td className="py-2 px-3 text-right num-mono font-bold text-[#111827]">{fmtRp(row.runningBalance)}</td>
                        </tr>
                      ))
                    )}
                  </tbody>
                </table>
              </div>
            </article>
          )}

          {subTab === "JURNAL" && (
            <div className="bento-card p-5 space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div>
                  <h3 className="text-sm font-bold text-[#111827]">Jurnal Umum Multi-Baris (Immutable Ledger)</h3>
                  <p className="text-[11px] text-[#6B7280]">Setiap transaksi harus seimbang (SUM Debit = SUM Kredit); koreksi memakai Jurnal Pembalik.</p>
                </div>
                <button type="button" onClick={() => { setEntryErr(""); setIsEntryModalOpen(true); }} className="btn-brand text-xs py-1.5 px-3.5">
                  <Plus size={14} /> + Buat Jurnal Multi-Baris
                </button>
              </div>

              {journalEntries.length === 0 ? (
                <div className="py-8 text-center text-xs text-[#6B7280]">Belum ada entri jurnal di ledger terpusat.</div>
              ) : (
                <div className="space-y-3">
                  {journalEntries.slice(0, 40).map((je) => (
                    <div key={je.id} className="rounded-xl border border-[#E5E7EB] bg-white overflow-hidden text-xs">
                      <div className="px-4 py-2.5 bg-[#F8F9FA] border-b border-[#E5E7EB] flex flex-wrap items-center justify-between gap-2">
                        <div className="flex flex-wrap items-center gap-2">
                          <span className="num-mono font-bold text-[#8E0E24]">{je.entryNumber}</span>
                          <span className="num-mono text-[#6B7280]">{je.tanggal}</span>
                          <span className="font-semibold text-[#111827]">{je.keterangan}</span>
                          <span className={`px-2 py-0.5 rounded-full text-[10px] font-bold ${
                            je.status === "REVERSED" ? "bg-[#FEF3C7] text-[#B45309]" : "bg-[#ECFDF3] text-[#0C844B]"
                          }`}>
                            {je.status}
                          </span>
                        </div>
                        <div className="flex items-center gap-2">
                          <span className="num-mono font-bold text-[#111827]">{fmtRp(je.totalDebit)}</span>
                          {je.status === "POSTED" && je.refType !== "REVERSAL" && (
                            <button
                              type="button"
                              onClick={() => handleReverseEntry(je)}
                              className="inline-flex items-center gap-1 px-2.5 py-1 rounded-lg bg-[#FDF2F4] border border-[#F5C2C7] text-[#8E0E24] text-[11px] font-bold cursor-pointer hover:bg-[#FCE7EB]"
                            >
                              <RotateCcw size={11} /> Balikkan Jurnal
                            </button>
                          )}
                        </div>
                      </div>
                      <table className="w-full text-left text-xs">
                        <tbody className="divide-y divide-[#F3F4F6]">
                          {(je.lines || []).map((ln) => (
                            <tr key={ln.id}>
                              <td className="py-1.5 px-4 num-mono font-bold text-[#6B7280] w-20">{ln.accountCode}</td>
                              <td className={`py-1.5 px-2 font-medium ${ln.kredit > 0 ? "pl-8 text-[#4B5563]" : "text-[#111827]"}`}>
                                {ln.accountName}
                                {ln.memo ? <span className="text-[10.5px] text-[#6B7280] ml-2">({ln.memo})</span> : null}
                              </td>
                              <td className="py-1.5 px-4 text-right num-mono text-[#0C844B] w-36">{ln.debit > 0 ? fmtRp(ln.debit) : "-"}</td>
                              <td className="py-1.5 px-4 text-right num-mono text-[#8E0E24] w-36">{ln.kredit > 0 ? fmtRp(ln.kredit) : "-"}</td>
                            </tr>
                          ))}
                        </tbody>
                      </table>
                    </div>
                  ))}
                </div>
              )}
            </div>
          )}

          {subTab === "PPN_CORETAX" && (
            <div className="space-y-4">
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                <div className="bento-card p-4">
                  <div className="text-[11px] font-semibold text-[#6B7280] uppercase">PPN Keluaran</div>
                  <div className="text-base font-bold num-mono text-[#111827] mt-1">{fmtRp(ppnSummary?.totalPpnKeluaran || 0)}</div>
                  <div className="text-[11px] text-[#6B7280] mt-0.5 num-mono">DPP {fmtRp(ppnSummary?.totalDppKeluaran || 0)}</div>
                </div>
                <div className="bento-card p-4">
                  <div className="text-[11px] font-semibold text-[#6B7280] uppercase">PPN Masukan</div>
                  <div className="text-base font-bold num-mono text-[#0C844B] mt-1">{fmtRp(ppnSummary?.totalPpnMasukan || 0)}</div>
                  <div className="text-[11px] text-[#6B7280] mt-0.5 num-mono">DPP {fmtRp(ppnSummary?.totalDppMasukan || 0)}</div>
                </div>
                <div className="bento-card p-4">
                  <div className="text-[11px] font-semibold text-[#6B7280] uppercase">Selisih ({ppnSummary?.statusSpt || "NIHIL"})</div>
                  <div className="text-base font-bold num-mono text-[#8E0E24] mt-1">{fmtRp(ppnSummary?.ppnKurangLebihBayar || 0)}</div>
                  <div className="text-[11px] text-[#6B7280] mt-0.5">Keluaran - Masukan</div>
                </div>
              </div>

              <div className="bento-card p-5 overflow-x-auto space-y-3">
                <div className="flex items-center justify-between gap-2">
                  <h3 className="text-sm font-bold text-[#111827]">Daftar Faktur Pajak Masukan &amp; Keluaran</h3>
                  <button type="button" onClick={exportCoretaxCsv} className="btn-secondary text-xs py-1.5 px-3">
                    <FileSpreadsheet size={13} /> Unduh CSV CoreTax
                  </button>
                </div>
                <table className="w-full text-left text-xs">
                  <thead>
                    <tr className="border-b border-[#E5E7EB] text-[#6B7280] text-[11px] uppercase font-semibold">
                      <th className="py-2 px-2">Jenis</th>
                      <th className="py-2 px-2">Tanggal</th>
                      <th className="py-2 px-2">No. Dokumen</th>
                      <th className="py-2 px-2">Lawan Transaksi</th>
                      <th className="py-2 px-2 text-right">DPP</th>
                      <th className="py-2 px-2 text-right">PPN 11%</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-[#E5E7EB]">
                    {(ppnSummary?.rows || []).length === 0 ? (
                      <tr><td colSpan={6} className="py-6 text-center text-[#6B7280]">Belum ada transaksi pajak tercatat.</td></tr>
                    ) : (
                      (ppnSummary?.rows || []).slice(0, 40).map((r, idx) => (
                        <tr key={`${r.nomorDokumen}-${idx}`}>
                          <td className="py-2.5 px-2">
                            <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-semibold whitespace-nowrap ${r.jenis === "PPN KELUARAN" ? "bg-[#FDF2F4] text-[#8E0E24]" : "bg-[#ECFDF3] text-[#0D8A4E]"}`}>
                              {r.jenis}
                            </span>
                          </td>
                          <td className="py-2.5 px-2 num-mono text-[#6B7280]">{r.tanggal}</td>
                          <td className="py-2.5 px-2 num-mono font-bold text-[#111827]">{r.nomorDokumen}</td>
                          <td className="py-2.5 px-2 font-semibold">{r.lawanTransaksi} <span className="text-[10.5px] text-[#6B7280]">({r.statusPajak})</span></td>
                          <td className="py-2.5 px-2 text-right num-mono">{fmtRp(r.dpp || 0)}</td>
                          <td className="py-2.5 px-2 text-right num-mono font-bold">{fmtRp(r.ppn || 0)}</td>
                        </tr>
                      ))
                    )}
                  </tbody>
                </table>
              </div>
            </div>
          )}

          {subTab === "HPP_HARGA" && (
            <div className="bento-card p-5 space-y-3">
              <div className="flex justify-between items-center gap-2">
                <h3 className="text-sm font-bold text-[#111827]">Audit HPP &amp; Resep BoM Sablon (Target Margin ≥ 15%)</h3>
                <button type="button" onClick={() => setIsBomOpen(true)} className="btn-brand text-xs py-1.5 px-3">
                  <Plus size={14} /> Tambah Resep BoM
                </button>
              </div>
              {lowMarginProducts.length === 0 ? (
                <div className="p-4 rounded-[12px] bg-[#ECFDF3] border border-[#BBF7D0] text-[#0C844B] text-xs font-semibold flex items-center gap-2">
                  <CheckCircle2 size={16} /> Seluruh {products.length} SKU memenuhi batas minimal margin ≥ 15%.
                </div>
              ) : (
                <div className="space-y-2">
                  {lowMarginProducts.map((p) => (
                    <div key={p.id} className="flex justify-between items-center p-3 rounded-[12px] bg-[#FDF2F4] border border-[#F5C2C7] text-xs">
                      <span className="font-bold flex items-center gap-1.5 text-[#111827]"><AlertTriangle size={14} className="text-[#8E0E24]" /> {p.name}</span>
                      <span className="tabular-nums font-bold text-[#8E0E24]">Jual: {fmtRp(p.price || 0)}</span>
                    </div>
                  ))}
                </div>
              )}
              {resepHpp.length > 0 && (
                <div className="overflow-x-auto pt-2">
                  <table className="w-full text-left text-xs">
                    <thead>
                      <tr className="border-b border-[#E5E7EB] text-[#6B7280] text-[10px] uppercase">
                        <th className="py-2 px-2">Produk BoM</th>
                        <th className="py-2 px-2 text-right">Total HPP</th>
                        <th className="py-2 px-2 text-right">Harga Jual</th>
                        <th className="py-2 px-2 text-right">Margin</th>
                      </tr>
                    </thead>
                    <tbody className="divide-y divide-[#E5E7EB]">
                      {resepHpp.map((b) => (
                        <tr key={b.id}>
                          <td className="py-2 px-2 font-bold">{b.namaProduk}</td>
                          <td className="py-2 px-2 text-right tabular-nums">{fmtRp(b.totalHpp || 0)}</td>
                          <td className="py-2 px-2 text-right tabular-nums">{fmtRp(b.hargaJual || 0)}</td>
                          <td className="py-2 px-2 text-right tabular-nums font-bold text-[#0C844B]">{b.marginPct}%</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              )}
            </div>
          )}

          {subTab === "KUNCI_PERIODE" && (
            <div className="space-y-4">
              <form onSubmit={handleClosePeriodAuto} className="bento-card p-5 space-y-3">
                <h3 className="text-sm font-bold flex items-center gap-1.5 text-[#111827]">
                  <Lock size={15} className="text-[#8E0E24]" /> Tutup Buku Otomatis (Closing Entry ke 3400 Laba Ditahan)
                </h3>
                <p className="text-xs text-[#6B7280]">
                  Menutup saldo akun Pendapatan (4xxx), HPP (5xxx), dan Beban (6xxx) pada rentang tanggal ini secara otomatis ke akun 3400 Laba Ditahan dan mengunci periode (khusus Owner).
                </p>
                <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
                  <input className="bento-input text-xs" placeholder="Label Periode" value={closeRange.label} onChange={(e) => setCloseRange({ ...closeRange, label: e.target.value })} required />
                  <IndoDateInput size="sm" value={closeRange.dari} onChange={(iso) => setCloseRange({ ...closeRange, dari: iso })} required ariaLabel="Periode Dari" />
                  <IndoDateInput size="sm" value={closeRange.sampai} onChange={(iso) => setCloseRange({ ...closeRange, sampai: iso })} required ariaLabel="Periode Sampai" />
                </div>
                <div className="flex flex-wrap items-center gap-2">
                  <button type="submit" disabled={userRole !== "Owner"} className="btn-brand text-xs disabled:opacity-50">
                    Tutup Buku &amp; Posting Jurnal Penutup
                  </button>
                  <div className="flex items-center gap-1.5 ml-auto">
                    <IndoDateInput size="sm" className="w-[140px]" value={lockedDate} onChange={(iso) => setLockedDate(iso)} ariaLabel="Tanggal Kunci" />
                    <button type="button" onClick={handleSaveLock} className="btn-secondary text-xs shrink-0">Kunci Tanggal Saja</button>
                  </div>
                </div>
                {lockMsg && <div className="text-xs font-bold text-[#0C844B]">{lockMsg}</div>}
                {locks.length > 0 && (
                  <div className="text-[11px] text-[#6B7280]">
                    Tercatat {locks.length} periode kunci aktif • Entri Ledger: {journalEntries.length} JE • Resep BoM: {resepHpp.length} item
                  </div>
                )}
              </form>
            </div>
          )}
        </section>
      </div>

      {/* MODAL: BUAT JURNAL UMUM MULTI-BARIS */}
      {isEntryModalOpen && (
        <div className="fixed inset-0 z-50 bg-black/55 flex items-center justify-center p-4">
          <form onSubmit={handleSubmitMultiEntry} className="bento-card w-full max-w-2xl p-6 space-y-4 max-h-[90vh] overflow-y-auto">
            <div className="flex justify-between items-center">
              <div>
                <h3 className="font-bold text-base text-[#111827]">Posting Jurnal Umum Multi-Baris</h3>
                <p className="text-[11px] text-[#6B7280]">Total Debit dan Total Kredit wajib seimbang (Odoo Double-Entry)</p>
              </div>
              <button type="button" onClick={() => setIsEntryModalOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            {entryErr && <div className="p-2.5 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] text-xs font-bold text-[#8E0E24]">{entryErr}</div>}

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
              <IndoDateInput size="sm" value={entryForm.tanggal} onChange={(iso) => setEntryForm({ ...entryForm, tanggal: iso })} required ariaLabel="Tanggal Jurnal" />
              <input className="bento-input text-xs sm:col-span-2" placeholder="Keterangan Jurnal *" value={entryForm.keterangan} onChange={(e) => setEntryForm({ ...entryForm, keterangan: e.target.value })} required />
            </div>

            <div className="space-y-2">
              {entryForm.lines.map((ln, idx) => (
                <div key={idx} className="grid grid-cols-12 gap-2 items-center">
                  <select
                    className="bento-input text-xs col-span-5"
                    value={ln.accountCode}
                    onChange={(e) => {
                      const next = [...entryForm.lines];
                      next[idx] = { ...next[idx], accountCode: e.target.value };
                      setEntryForm({ ...entryForm, lines: next });
                    }}
                  >
                    {(coaList.length ? coaList : [{ code: "1100", name: "Kas & Bank" }, { code: "4100", name: "Penjualan" }]).map((a) => (
                      <option key={a.code} value={a.code}>{a.code} {a.name}</option>
                    ))}
                  </select>
                  <input
                    type="number"
                    min={0}
                    placeholder="Debit (Rp)"
                    className="bento-input num-mono text-xs col-span-3"
                    value={ln.debit}
                    onChange={(e) => {
                      const next = [...entryForm.lines];
                      next[idx] = { ...next[idx], debit: e.target.value, kredit: e.target.value ? "" : next[idx].kredit };
                      setEntryForm({ ...entryForm, lines: next });
                    }}
                  />
                  <input
                    type="number"
                    min={0}
                    placeholder="Kredit (Rp)"
                    className="bento-input num-mono text-xs col-span-3"
                    value={ln.kredit}
                    onChange={(e) => {
                      const next = [...entryForm.lines];
                      next[idx] = { ...next[idx], kredit: e.target.value, debit: e.target.value ? "" : next[idx].debit };
                      setEntryForm({ ...entryForm, lines: next });
                    }}
                  />
                  <button
                    type="button"
                    disabled={entryForm.lines.length <= 2}
                    onClick={() => setEntryForm({ ...entryForm, lines: entryForm.lines.filter((_, i) => i !== idx) })}
                    className="col-span-1 text-xs font-bold text-[#6B7280] hover:text-[#8E0E24] disabled:opacity-30 cursor-pointer"
                  >
                    <X size={14} />
                  </button>
                </div>
              ))}
              <button
                type="button"
                onClick={() => setEntryForm({ ...entryForm, lines: [...entryForm.lines, { accountCode: "1100", debit: "", kredit: "", pesanan: "" }] })}
                className="text-xs font-bold text-[#8E0E24] hover:underline cursor-pointer"
              >
                + Tambah Baris Split
              </button>
            </div>

            <div className="rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] p-3 flex flex-wrap items-center justify-between gap-2 text-xs">
              <div>Debit: <b className="num-mono text-[#0C844B]">{fmtRp(entryTotals.debit)}</b> · Kredit: <b className="num-mono text-[#8E0E24]">{fmtRp(entryTotals.kredit)}</b></div>
              <span className={`px-2.5 py-0.5 rounded-full font-bold ${entryTotals.balanced ? "bg-[#ECFDF3] text-[#0C844B]" : "bg-[#FDF2F4] text-[#8E0E24]"}`}>
                {entryTotals.balanced ? "SEIMBANG" : "BELUM SEIMBANG"}
              </span>
            </div>

            <button type="submit" disabled={!entryTotals.balanced} className="btn-brand w-full py-2.5 text-xs disabled:opacity-40">
              Posting Jurnal ke General Ledger
            </button>
          </form>
        </div>
      )}

      {isBomOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
          <form onSubmit={handleSaveBom} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-bold text-base">Tambah Resep BoM &amp; HPP Sablon</h3>
              <button type="button" onClick={() => setIsBomOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <input className="bento-input" placeholder="Nama Produk *" value={bomForm.namaProduk} onChange={(e) => setBomForm({ ...bomForm, namaProduk: e.target.value })} required />
            <div className="grid grid-cols-2 gap-2">
              <div><label className="text-[10px] font-bold text-[#6B7280]">Cup Polos</label><input type="number" className="bento-input tabular-nums" value={bomForm.hargaCupPolos} onChange={(e) => setBomForm({ ...bomForm, hargaCupPolos: e.target.value })} /></div>
              <div><label className="text-[10px] font-bold text-[#6B7280]">Tutup / Lid</label><input type="number" className="bento-input tabular-nums" value={bomForm.hargaTutup} onChange={(e) => setBomForm({ ...bomForm, hargaTutup: e.target.value })} /></div>
              <div><label className="text-[10px] font-bold text-[#6B7280]">Tinta</label><input type="number" className="bento-input tabular-nums" value={bomForm.biayaTinta} onChange={(e) => setBomForm({ ...bomForm, biayaTinta: e.target.value })} /></div>
              <div><label className="text-[10px] font-bold text-[#6B7280]">Jasa Sablon</label><input type="number" className="bento-input tabular-nums" value={bomForm.jasaSablon} onChange={(e) => setBomForm({ ...bomForm, jasaSablon: e.target.value })} /></div>
              <div><label className="text-[10px] font-bold text-[#6B7280]">Overhead</label><input type="number" className="bento-input tabular-nums" value={bomForm.overhead} onChange={(e) => setBomForm({ ...bomForm, overhead: e.target.value })} /></div>
              <div><label className="text-[10px] font-bold text-[#6B7280]">Harga Jual</label><input type="number" className="bento-input tabular-nums" value={bomForm.hargaJual} onChange={(e) => setBomForm({ ...bomForm, hargaJual: e.target.value })} required /></div>
            </div>
            <button type="submit" className="w-full py-2.5 rounded-xl bg-[#8E0E24] text-white text-xs font-bold cursor-pointer">Simpan Resep BoM</button>
          </form>
        </div>
      )}
      <CashflowExportModal
        open={isCashflowExportOpen}
        onClose={() => setIsCashflowExportOpen(false)}
        transactions={transactions}
        bankAccounts={bankAccounts}
      />
    </div>
  );
}
