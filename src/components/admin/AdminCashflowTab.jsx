import { useState, useEffect, useMemo, useRef } from "react";
import * as XLSX from "xlsx";
import {
  ArrowDownLeft,
  ArrowUpRight,
  ArrowLeftRight,
  Plus,
  X,
  Download,
  FileSpreadsheet,
  Upload,
  Image as ImageIcon,
  Trash2,
  Lock,
  Unlock,
  Users,
  Printer,
  BookOpen,
  Search,
  ScanLine,
  Loader2,
  Eye,
  Sparkles,
  ChevronDown,
  Pencil,
  Scale,
  Paperclip,
  Calendar,
  CheckCircle2,
  History,
  ShieldAlert,
} from "lucide-react";
import { fetchStoreApi, ensureCleanLocalCache, getAdminIdToken, getApiBaseUrl, openAuthenticatedPdf } from "../../utils/api";
import { subscribeVpsSync } from "../../utils/vpsRealtime";
import { exportPembukuanIndopack } from "../../utils/excelExport";
import { computeAccountBalances, computeCashflowPeriodSummary, isVoidTx } from "../../utils/cashflowBalance";
import { parseCashflowOrMutasiWorkbook } from "../../utils/excelImportParser";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import SearchInput from "../shared/SearchInput";
import DateRangePopover from "../shared/DateRangePopover";
import IndoDateInput from "../shared/IndoDateInput";
import { fmtDateIndo } from "../../utils/dateIndo";
import CategoryDonutChart from "../shared/CategoryDonutChart";
import CashflowBarChart, { fmtCompactRp } from "../shared/CashflowBarChart";
import ScrollableCategoryPicker from "../shared/ScrollableCategoryPicker";
import { BankLogoBadge } from "../shared/BrandBadges";
import DocAttachmentsModal, { uploadBuktiKasBinary } from "../shared/DocAttachmentsModal";
import MutationRulesDrawer from "./MutationRulesDrawer";
import BalanceDiscrepancyModal from "./BalanceDiscrepancyModal";
import CashflowExportModal from "./CashflowExportModal";

const LEGACY_DUMMY_BANK_IDS = new Set(["bca_default", "mandiri_default", "gmei_default", "tunai_default", "cimb_staging"]);
function filterCleanBankAccounts(list) {
  if (!Array.isArray(list)) return [];
  return list.filter(
    (b) =>
      b &&
      !LEGACY_DUMMY_BANK_IDS.has(String(b.id || "").trim()) &&
      !/BCA Andriansyah|Mandiri Yudha|BNI GMEI/i.test(String(b.nama || ""))
  );
}
function loadBankAccountsFromStorage() {
  ensureCleanLocalCache();
  try {
    const raw = localStorage.getItem("indopack_bank_accounts");
    if (raw) return filterCleanBankAccounts(JSON.parse(raw));
  } catch {}
  return [];
}

const DEFAULT_CASHFLOW_CATEGORIES = [
  "Pelunasan / DP Invoice",
  "Pelunasan B2B",
  "Settlement QRIS",
  "Pemasukan Usaha",
  "Bahan Baku & PO",
  "Bahan Baku Cup Polos",
  "Tinta & Kimia Sablon",
  "Ongkir & Armada",
  "Gaji Karyawan",
  "Administrasi Bank",
  "Listrik & Air Pabrik",
  "Maintenance & Sparepart Mesin",
  "Biaya Operasional",
  "Kasbon Karyawan",
  "Prive / Pinjaman Owner",
  "Lain-lain",
];

function loadStringArray(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed)) return parsed;
    }
  } catch {
    // ignore storage error
  }
  return fallback;
}

function loadCashflowCategories() {
  const list = loadStringArray("indopack_cashflow_categories", null);
  return list && list.length > 0 ? list : DEFAULT_CASHFLOW_CATEGORIES;
}

const fmtRp = (v) => `Rp ${Math.round(Number(v || 0)).toLocaleString("id-ID")}`;

export default function AdminCashflowTab({
  userRole = "Owner",
  onOpenImportWizard = null,
  initialSubTab = "ARUS_KAS",
  standaloneMode = false,
  onOpenRekening = null,
  onOpenInvoice = null,
}) {
  const [cashflowCategories, setCashflowCategories] = useState(loadCashflowCategories);
  const [deletedCategories, setDeletedCategories] = useState(() =>
    loadStringArray("indopack_deleted_cashflow_categories", [])
  );
  const [savedNotes, setSavedNotes] = useState(() => loadStringArray("indopack_cashflow_notes", []));
  const [deletedNotes, setDeletedNotes] = useState(() =>
    loadStringArray("indopack_deleted_cashflow_notes", [])
  );
  const [mutasiBanner, setMutasiBanner] = useState("");
  const [subTab, setSubTab] = useState(initialSubTab); // ARUS_KAS | REKON_2SISI | PIUTANG | HUTANG
  useEffect(() => {
    if (initialSubTab) setSubTab(initialSubTab);
  }, [initialSubTab]);
  const [txs, setTxs] = useState([]);
  const [invoices, setInvoices] = useState([]);
  const [hutangList, setHutangList] = useState([]);
  const [piutangList, setPiutangList] = useState([]);
  const [products, setProducts] = useState([]);

  // Filter Piutang (Invoice Customer & Piutang Awal / Luar)
  const [piutangSourceFilter, setPiutangSourceFilter] = useState("SEMUA"); // SEMUA | INVOICE | MANUAL
  const [piutangStatusFilter, setPiutangStatusFilter] = useState("AKTIF"); // SEMUA | AKTIF | JATUH_TEMPO | LUNAS
  const [piutangPeriodFilter, setPiutangPeriodFilter] = useState("ALL"); // ALL | TODAY | WEEK | MONTH | CUSTOM
  const [piutangDateFrom, setPiutangDateFrom] = useState("");
  const [piutangDateTo, setPiutangDateTo] = useState("");
  const [piutangSearch, setPiutangSearch] = useState("");
  // Filter Hutang Supplier
  const [hutangStatusFilter, setHutangStatusFilter] = useState("AKTIF"); // AKTIF | JATUH_TEMPO | LUNAS | SEMUA
  const [hutangSearch, setHutangSearch] = useState("");
  const [payPiutangOpen, setPayPiutangOpen] = useState(false);
  const [payPiutangForm, setPayPiutangForm] = useState({
    itemId: "",
    nominal: "",
    tanggal: new Date().toISOString().slice(0, 10),
    rekening: "",
    keterangan: "",
  });
  const [payPiutangSaving, setPayPiutangSaving] = useState(false);
  const [payPiutangErr, setPayPiutangErr] = useState("");
  const [detailHpItem, setDetailHpItem] = useState(null);
  const [notaNoFakturInput, setNotaNoFakturInput] = useState("");
  const [notaLabelInput, setNotaLabelInput] = useState("Nota / Faktur Supplier");
  const [notaUploading, setNotaUploading] = useState(false);
  const [notaUploadErr, setNotaUploadErr] = useState("");
  const [jurnalList, setJurnalList] = useState([]);
  const [kunciList, setKunciList] = useState([]);
  const [gajiList, setGajiList] = useState([]);
  const [bankAccounts, setBankAccounts] = useState(loadBankAccountsFromStorage);
  const [saldoRekening, setSaldoRekening] = useState({});
  const [rekonKandidat, setRekonKandidat] = useState({ mutasiBelumCocok: [], riwayatRekonsiliasi: [] });
  const [rekonRefInput, setRekonRefInput] = useState({});
  const [rekonErr, setRekonErr] = useState("");
  const [loading, setLoading] = useState(true);

  // Filter Arus Kas
  const [searchTx, setSearchTx] = useState("");
  const [filterArah, setFilterArah] = useState("SEMUA"); // SEMUA | MASUK | KELUAR | TRANSFER
  const [filterRek, setFilterRek] = useState("SEMUA");
  const [filterKat, setFilterKat] = useState("SEMUA");
  const [dateFrom, setDateFrom] = useState("");
  const [dateTo, setDateTo] = useState("");
  const [datePreset, setDatePreset] = useState("ALL");

  // Modals & Drawers
  const [isKasOpen, setIsKasOpen] = useState(false);
  const [editingTx, setEditingTx] = useState(null);
  const [kasErr, setKasErr] = useState("");
  const [kasSaving, setKasSaving] = useState(false);
  const [isTransferOpen, setIsTransferOpen] = useState(false);
  const [isRekonOpen, setIsRekonOpen] = useState(false);
  const [isMutationRulesOpen, setIsMutationRulesOpen] = useState(false);
  const [isDiscrepancyOpen, setIsDiscrepancyOpen] = useState(false);
  const [isCashflowExportOpen, setIsCashflowExportOpen] = useState(false);
  const [isManualHpOpen, setIsManualHpOpen] = useState(false);
  const [manualHpForm, setManualHpForm] = useState({
    tipe: "HUTANG",
    pihak: "",
    nomorRef: "",
    total: "",
    tanggal: new Date().toISOString().slice(0, 10),
    jatuhTempo: "",
    keterangan: "",
  });
  const [manualHpSaving, setManualHpSaving] = useState(false);
  const [actionsMenuOpen, setActionsMenuOpen] = useState(false);
  const actionsMenuRef = useRef(null);
  const [rekFilterOpen, setRekFilterOpen] = useState(false);
  const rekFilterRef = useRef(null);
  const [katFilterOpen, setKatFilterOpen] = useState(false);
  const [katFilterSearch, setKatFilterSearch] = useState("");
  const katFilterRef = useRef(null);
  const [donutMode, setDonutMode] = useState("KELUAR"); // KELUAR | MASUK
  const [isAllCategoriesModalOpen, setIsAllCategoriesModalOpen] = useState(false);
  const [allCatModalSearch, setAllCatModalSearch] = useState("");

  useEffect(() => {
    const onOutside = (e) => {
      if (actionsMenuRef.current && !actionsMenuRef.current.contains(e.target)) {
        setActionsMenuOpen(false);
      }
      if (rekFilterRef.current && !rekFilterRef.current.contains(e.target)) {
        setRekFilterOpen(false);
      }
      if (katFilterRef.current && !katFilterRef.current.contains(e.target)) {
        setKatFilterOpen(false);
      }
    };
    const onKey = (e) => {
      if (e.key === "Escape") {
        setActionsMenuOpen(false);
        setRekFilterOpen(false);
        setKatFilterOpen(false);
      }
    };
    window.addEventListener("mousedown", onOutside);
    window.addEventListener("keydown", onKey);
    return () => {
      window.removeEventListener("mousedown", onOutside);
      window.removeEventListener("keydown", onKey);
    };
  }, []);
  const [isGrniOpen, setIsGrniOpen] = useState(false);
  const [matchTarget, setMatchTarget] = useState(null);
  const [isJurnalOpen, setIsJurnalOpen] = useState(false);
  const [isKunciOpen, setIsKunciOpen] = useState(false);
  const [isGajiOpen, setIsGajiOpen] = useState(false);
  const [woPayrollRows, setWoPayrollRows] = useState([]);
  const [woPayrollLoading, setWoPayrollLoading] = useState(false);

  const handleTarikRekapWo = async () => {
    setWoPayrollLoading(true);
    try {
      const periode = new Date().toISOString().slice(0, 7);
      const res = await fetchStoreApi(`/gaji/rekap-wo?periode=${encodeURIComponent(periode)}`);
      if (res?.success) setWoPayrollRows(Array.isArray(res.data) ? res.data : []);
    } finally {
      setWoPayrollLoading(false);
    }
  };
  const [slipTarget, setSlipTarget] = useState(null);

  // Forms
  const [kasForm, setKasForm] = useState({
    type: "in",
    category: "Pelunasan B2B",
    amount: "",
    description: "",
    rekening: "",
    date: new Date().toISOString().slice(0, 10),
    buktiKasId: "",
    buktiTransferUrl: "",
    buktiTransferName: "",
    biayaAdmin: 0,
    biayaAdminMode: "0", // "0" | "2500" | "6500" | "CUSTOM"
  });
  const [kasOcrLoading, setKasOcrLoading] = useState(false);
  const [kasOcrResult, setKasOcrResult] = useState(null);
  const [previewTxBukti, setPreviewTxBukti] = useState(null);
  const [previewBlobUrl, setPreviewBlobUrl] = useState("");
  const [attModalTx, setAttModalTx] = useState(null);
  const [attList, setAttList] = useState([]);
  const [attLoading, setAttLoading] = useState(false);
  const [transferForm, setTransferForm] = useState({
    rekeningAsal: "",
    rekeningTujuan: "",
    nominal: "",
    tanggal: new Date().toISOString().slice(0, 10),
    keterangan: "Pemindahan saldo operasional",
    biayaAdmin: 0,
    biayaAdminMode: "0",
  });
  const [transferErr, setTransferErr] = useState("");

  // Rekonsiliasi Bank (CSV + Multi Struk)
  const [mutasiMode, setMutasiMode] = useState("CSV");
  const [mutasiRekening, setMutasiRekening] = useState("");
  const [stagedMutasi, setStagedMutasi] = useState([]);
  const [stagedStruk, setStagedStruk] = useState([]);
  const [mutasiMsg, setMutasiMsg] = useState("");
  const [savingStruk, setSavingStruk] = useState(false);
  const [bulkCategory, setBulkCategory] = useState("Biaya Operasional");

  // GRNI & Matching
  const [grniForm, setGrniForm] = useState({
    pihak: "",
    poId: "",
    sku: "",
    qtyTerima: 5000,
    hargaPerPcs: 350,
  });
  const [matchForm, setMatchForm] = useState({
    nomorInvoiceSupplier: "",
    totalTagihan: 0,
    qtyTagihan: 0,
  });

  // Jurnal Manual & Kunci Periode
  const [jurnalForm, setJurnalForm] = useState({
    tanggal: new Date().toISOString().slice(0, 10),
    debitAkun: "6300 Biaya Operasional",
    kreditAkun: "",
    nominal: "",
    keterangan: "",
  });
  const [kunciForm, setKunciForm] = useState({
    label: `Tutup Buku ${new Date().toISOString().slice(0, 7)}`,
    dari: `${new Date().toISOString().slice(0, 7)}-01`,
    sampai: new Date().toISOString().slice(0, 10),
  });

  // Gaji Karyawan (Tanpa BPJS)
  const [gajiForm, setGajiForm] = useState({
    nama: "",
    jabatan: "Operator Sablon",
    periode: new Date().toISOString().slice(0, 7),
    gajiPokok: "",
    tunjangan: "0",
    lembur: "0",
    potonganKasbon: "0",
  });

  const load = async () => {
    setLoading(true);
    try {
      const [tRes, sRes, iRes, hpRes, pRes, jRes, kRes, gRes, rekRes, bRes] = await Promise.all([
        fetchStoreApi("/transactions"),
        fetchStoreApi("/transactions/saldo-rekening"),
        fetchStoreApi("/invoices"),
        fetchStoreApi("/hutang-piutang"),
        fetchStoreApi("/products"),
        fetchStoreApi("/jurnal"),
        fetchStoreApi("/kunci-periode"),
        fetchStoreApi("/gaji"),
        fetchStoreApi("/rekonsiliasi/kandidat"),
        fetchStoreApi("/app-settings/bank_accounts"),
      ]);
      if (tRes?.success) setTxs(tRes.data || []);
      if (sRes?.success && sRes.data) setSaldoRekening(sRes.data);
      if (iRes?.success) setInvoices(iRes.data || []);
      if (hpRes?.success) {
        setHutangList(hpRes.data?.hutang || []);
        setPiutangList(hpRes.data?.piutang || []);
      }
      if (pRes?.success) setProducts(pRes.data || []);
      if (jRes?.success) setJurnalList(jRes.data || []);
      if (kRes?.success) setKunciList(kRes.data || []);
      if (gRes?.success) setGajiList(gRes.data || []);
      if (rekRes?.success && rekRes.data) setRekonKandidat(rekRes.data);
      if (bRes?.success) {
        const clean = Array.isArray(bRes.data) ? filterCleanBankAccounts(bRes.data) : [];
        setBankAccounts(clean);
        try {
          localStorage.setItem("indopack_bank_accounts", JSON.stringify(clean));
          const pri = clean.find((b) => b?.isPrimary) || clean[0];
          if (pri) localStorage.setItem("indopack_primary_bank", JSON.stringify(pri));
          else localStorage.removeItem("indopack_primary_bank");
        } catch {}
      }
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
    return subscribeVpsSync(
      ["transactions", "invoices", "hutangPiutang", "jurnal", "gaji", "balance"],
      () => load()
    );
  }, []);

  const activeRekeningList = useMemo(
    () =>
      bankAccounts.map((b) => ({
        id: b.id || b.kodeAkun || b.bank,
        label: b.nama || `${b.kodeAkun ? b.kodeAkun + " " : ""}${b.bank}${b.nomorRekening ? " - " + b.nomorRekening : ""}`,
        short: b.bank || b.nama || "Bank",
        bank: b.bank || b.nama || "Bank",
        nomorRekening: b.nomorRekening || "",
        atasNama: b.atasNama || "",
        saldoAwal: Number(b.saldoAwal || 0),
      })),
    [bankAccounts]
  );

  useEffect(() => {
    if (activeRekeningList.length === 0) return;
    const first = activeRekeningList[0].label;
    const second = activeRekeningList[1]?.label || "";
    setKasForm((prev) => (prev.rekening ? prev : { ...prev, rekening: first }));
    setTransferForm((prev) => ({
      ...prev,
      rekeningAsal: prev.rekeningAsal || first,
      rekeningTujuan: prev.rekeningTujuan || second,
    }));
    setMutasiRekening((prev) => prev || first);
    setJurnalForm((prev) => (prev.kreditAkun ? prev : { ...prev, kreditAkun: first }));
  }, [activeRekeningList]);

  // Hitung saldo aktual real-time per rekening (Saldo Awal + Mutasi Masuk Operasional - Mutasi Keluar)
  const accountBalances = useMemo(
    () => computeAccountBalances(txs, bankAccounts),
    [txs, bankAccounts]
  );

  const saldoKartu = useMemo(() => {
    const out = {};
    for (const r of activeRekeningList) {
      const matched =
        accountBalances.byId[r.id] ||
        accountBalances.byLabel[r.label] ||
        accountBalances.byLabel[r.bank];
      out[r.label] = matched ? matched.saldoAktual : Number(saldoRekening[r.label] ?? r.saldoAwal ?? 0);
    }
    return out;
  }, [activeRekeningList, accountBalances, saldoRekening]);

  const frequentCategories = useMemo(() => {
    const counts = new Map();
    const deletedSet = new Set(deletedCategories.map((x) => x.toLowerCase()));
    for (const t of txs) {
      const k = String(t.kategori || t.category || "").trim();
      if (!k || k === "-" || deletedSet.has(k.toLowerCase())) continue;
      counts.set(k, (counts.get(k) || 0) + 1);
    }
    const top = Array.from(counts.entries())
      .sort((a, b) => b[1] - a[1])
      .slice(0, 6)
      .map(([k]) => k);
    return top.length > 0
      ? top
      : ["Pelunasan B2B", "Biaya Operasional", "Bahan Baku Cup Polos", "Tinta & Kimia Sablon", "Ongkir & Armada"];
  }, [txs, deletedCategories]);

  const frequentNotes = useMemo(() => {
    const counts = new Map();
    const deletedSet = new Set(deletedNotes.map((x) => x.toLowerCase()));
    for (const t of txs) {
      const note = String(t.description || t.keterangan || "").trim();
      if (note.length < 3 || note === "-" || deletedSet.has(note.toLowerCase())) continue;
      counts.set(note, (counts.get(note) || 0) + 1);
    }
    return Array.from(counts.entries())
      .filter(([, count]) => count >= 2)
      .sort((a, b) => b[1] - a[1])
      .slice(0, 6)
      .map(([note]) => note);
  }, [txs, deletedNotes]);

  // Auto-learn kategori yang sering berulang (>= 2x di riwayat transaksi)
  useEffect(() => {
    if (!txs.length) return;
    const counts = new Map();
    for (const t of txs) {
      const k = String(t.kategori || t.category || "").trim();
      if (k && k !== "-") counts.set(k, (counts.get(k) || 0) + 1);
    }
    const deletedSet = new Set(deletedCategories.map((x) => x.toLowerCase()));
    const learned = Array.from(counts.entries())
      .filter(([k, cnt]) => cnt >= 2 && !deletedSet.has(k.toLowerCase()))
      .map(([k]) => k);
    if (!learned.length) return;
    setCashflowCategories((prev) => {
      const existingLower = new Set(prev.map((x) => x.toLowerCase()));
      const additions = learned.filter((k) => !existingLower.has(k.toLowerCase()));
      if (!additions.length) return prev;
      const next = [...additions, ...prev];
      try {
        localStorage.setItem("indopack_cashflow_categories", JSON.stringify(next));
      } catch {}
      return next;
    });
  }, [txs, deletedCategories]);

  // Auto-learn keterangan yang sering berulang (>= 2x di riwayat transaksi)
  useEffect(() => {
    if (!txs.length) return;
    const counts = new Map();
    for (const t of txs) {
      const n = String(t.description || t.keterangan || "").trim();
      if (n.length >= 3 && n !== "-") counts.set(n, (counts.get(n) || 0) + 1);
    }
    const deletedSet = new Set(deletedNotes.map((x) => x.toLowerCase()));
    const learned = Array.from(counts.entries())
      .filter(([n, cnt]) => cnt >= 2 && !deletedSet.has(n.toLowerCase()))
      .sort((a, b) => b[1] - a[1])
      .map(([n]) => n);
    if (!learned.length) return;
    setSavedNotes((prev) => {
      const existingLower = new Set(prev.map((x) => x.toLowerCase()));
      const additions = learned.filter((n) => !existingLower.has(n.toLowerCase()));
      if (!additions.length) return prev;
      const next = [...additions, ...prev];
      try {
        localStorage.setItem("indopack_cashflow_notes", JSON.stringify(next));
      } catch {}
      return next;
    });
  }, [txs, deletedNotes]);

  const kategoriUnik = useMemo(() => {
    const set = new Set();
    for (const t of txs) {
      const k = String(t.kategori || t.category || "").trim().replace(/\s+/g, " ").toUpperCase();
      if (k) set.add(k);
    }
    return Array.from(set).sort();
  }, [txs]);

  const dateFilteredTxs = useMemo(() => {
    if (!dateFrom && !dateTo) return txs;
    return txs.filter((t) => {
      const tgl = String(t.tanggal || t.date || t.createdAt || "").slice(0, 10);
      if (dateFrom && tgl && tgl < dateFrom) return false;
      if (dateTo && tgl && tgl > dateTo) return false;
      return true;
    });
  }, [txs, dateFrom, dateTo]);

  const { expenseCompositionData, incomeCompositionData } = useMemo(() => {
    const expMap = {};
    const incMap = {};
    for (const t of dateFilteredTxs) {
      if (isVoidTx(t)) continue;
      const rawDir = String(t.type || t.tipe || "").trim().toLowerCase();
      const isIn = ["in", "income", "masuk", "kredit", "cr"].includes(rawDir);
      const katRaw = String(t.kategori || t.category || (isIn ? "PEMASUKAN USAHA" : "OPERASIONAL"))
        .trim()
        .replace(/\s+/g, " ");
      const katNorm = (katRaw || (isIn ? "PEMASUKAN USAHA" : "OPERASIONAL")).toUpperCase();
      const katLower = katNorm.toLowerCase();
      const isTransfer =
        t.jenisTransaksi === "TRANSFER_ANTAR_REKENING" ||
        katLower.includes("transfer antar");
      if (isTransfer) continue;
      const nom = Math.max(0, Number(t.nominal ?? t.amount ?? 0));
      if (nom <= 0) continue;

      if (isIn) {
        incMap[katNorm] = (incMap[katNorm] || 0) + nom;
      } else {
        // Pastikan kategori pemasukan tidak tercampur ke Total Beban
        if (/^(pemasukan|penjualan|pelunasan\s+b2b|dp\s+customer|saldo\s+awal)/i.test(katLower)) continue;
        expMap[katNorm] = (expMap[katNorm] || 0) + nom;
      }
    }
    const expColors = ["#8E0E24", "#B45309", "#1D4ED8", "#9333EA", "#0284C7", "#DC2626", "#4B5563"];
    const incColors = ["#0D8A4E", "#059669", "#0891B2", "#2563EB", "#4F46E5", "#16A34A", "#0D9488"];
    const build = (mapObj, palette) =>
      Object.entries(mapObj)
        .sort((a, b) => b[1] - a[1])
        .map(([label, value], idx) => ({
          label,
          value,
          color: palette[idx % palette.length],
        }));
    return {
      expenseCompositionData: build(expMap, expColors),
      incomeCompositionData: build(incMap, incColors),
    };
  }, [dateFilteredTxs]);

  const activeDonutData = donutMode === "MASUK" ? incomeCompositionData : expenseCompositionData;
  const activeDonutTotal = useMemo(
    () => activeDonutData.reduce((s, d) => s + d.value, 0),
    [activeDonutData]
  );

  const filteredTxs = useMemo(() => {
    const q = searchTx.trim().toLowerCase();
    return txs.filter((t) => {
      const kat = String(t.kategori || t.category || "");
      const isTransfer =
        t.jenisTransaksi === "TRANSFER_ANTAR_REKENING" ||
        kat.toLowerCase().includes("transfer antar");
      const isIn = t.type === "in" || t.type === "income" || t.tipe === "MASUK";
      if (filterArah === "MASUK" && (!isIn || isTransfer)) return false;
      if (filterArah === "KELUAR" && (isIn || isTransfer)) return false;
      if (filterArah === "TRANSFER" && !isTransfer) return false;
      if (filterRek !== "SEMUA" && String(t.rekening || "") !== filterRek) return false;
      if (filterKat !== "SEMUA" && kat.trim().replace(/\s+/g, " ").toUpperCase() !== filterKat.trim().replace(/\s+/g, " ").toUpperCase()) return false;
      const tgl = String(t.tanggal || t.date || t.createdAt || "").slice(0, 10);
      if (dateFrom && tgl && tgl < dateFrom) return false;
      if (dateTo && tgl && tgl > dateTo) return false;
      if (q) {
        const hay = `${t.description || t.keterangan || ""} ${kat} ${t.rekening || ""} ${t.id || ""}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [txs, searchTx, filterArah, filterRek, filterKat, dateFrom, dateTo]);

  const cashflowSummary = useMemo(() => {
    let biayaAdminTotal = 0;
    let biayaAdminCount = 0;
    for (const t of dateFilteredTxs) {
      if (isVoidTx(t)) continue;
      const kat = String(t.kategori || t.category || "").toLowerCase();
      const ket = String(t.keterangan || t.description || "").toLowerCase();
      if (t.jenisTransaksi === "TRANSFER_ANTAR_REKENING" || kat.includes("transfer antar")) continue;
      const nom = Number(t.nominal ?? t.amount ?? 0);
      const isIn = t.type === "in" || t.type === "income" || t.tipe === "MASUK";
      if (!isIn && /administrasi\s*bank|biaya\s*adm|admin\s*bank|bi-?fast/i.test(`${kat} ${ket}`)) {
        biayaAdminTotal += nom;
        biayaAdminCount += 1;
      }
    }
    const usePeriod = Boolean(dateFrom || dateTo);
    if (usePeriod) {
      const period = computeCashflowPeriodSummary(txs, bankAccounts, { dateFrom, dateTo });
      return {
        totalSaldo: accountBalances.totalSaldoAktual,
        saldoAwal: period.saldoAwalPeriode,
        masuk: period.totalMasuk,
        keluar: period.totalKeluar,
        net: period.arusKasBersih,
        biayaAdminTotal,
        biayaAdminCount,
      };
    }
    return {
      totalSaldo: accountBalances.totalSaldoAktual,
      saldoAwal: accountBalances.totalOpening,
      masuk: accountBalances.totalPemasukan,
      keluar: accountBalances.totalPengeluaran,
      net: accountBalances.arusKasBersih,
      biayaAdminTotal,
      biayaAdminCount,
    };
  }, [txs, bankAccounts, dateFilteredTxs, accountBalances, dateFrom, dateTo]);

  // Grafik 1: Pemasukan vs Pengeluaran (6 hari/periode terakhir yang ada data)
  const chartBarData = useMemo(() => {
    const byPeriod = new Map();
    for (const t of txs) {
      if (isVoidTx(t)) continue;
      const kat = String(t.kategori || t.category || "");
      if (kat.toLowerCase().includes("transfer antar")) continue;
      const period = String(t.tanggal || t.date || "").slice(0, 7) || "Lainnya";
      const cur = byPeriod.get(period) || { period, masuk: 0, keluar: 0 };
      const nom = Number(t.nominal ?? t.amount ?? 0);
      const isIn = t.type === "in" || t.type === "income" || t.tipe === "MASUK";
      if (isIn) cur.masuk += nom;
      else cur.keluar += nom;
      byPeriod.set(period, cur);
    }
    return Array.from(byPeriod.values()).sort((a, b) => a.period.localeCompare(b.period)).slice(-6);
  }, [txs]);

  // Grafik 2: Donut Alokasi Pengeluaran
  const donutData = useMemo(() => {
    const map = new Map();
    let total = 0;
    for (const t of txs) {
      const isIn = t.type === "in" || t.type === "income" || t.tipe === "MASUK";
      const kat = String(t.kategori || t.category || "Operasional");
      if (isIn || kat.toLowerCase().includes("transfer antar")) continue;
      const nom = Number(t.nominal ?? t.amount ?? 0);
      map.set(kat, (map.get(kat) || 0) + nom);
      total += nom;
    }
    const palette = ["#8E0E24", "#111827", "#4B5563", "#9CA3AF", "#D1D5DB"];
    const items = Array.from(map.entries())
      .sort((a, b) => b[1] - a[1])
      .slice(0, 5)
      .map(([label, value], i) => ({
        label,
        value,
        pct: total > 0 ? Math.round((value / total) * 100) : 0,
        color: palette[i % palette.length],
      }));
    return { items, total };
  }, [txs]);

  // Handlers
  const handleAddKas = async (e) => {
    e.preventDefault();
    if (kasSaving) return;
    setKasErr("");
    setKasSaving(true);
    const wasEditing = Boolean(editingTx);
    const endpoint = editingTx ? `/transactions/${encodeURIComponent(editingTx.id)}` : "/transactions";
    const method = editingTx ? "PUT" : "POST";
    const { biayaAdmin, biayaAdminMode, ...kasPayload } = kasForm;
    const feeAdmin = !wasEditing && kasForm.type === "out" ? Math.max(0, Math.round(Number(biayaAdmin) || 0)) : 0;
    try {
      const res = await fetchStoreApi(endpoint, {
        method,
        body: JSON.stringify({
          ...kasPayload,
          description: String(kasForm.description || "").trim(),
          amount: Math.round(Number(kasForm.amount) || 0),
        }),
      });
      if (res?.success) {
        if (feeAdmin > 0) {
          const parentId = res.data?.id || res.id || "";
          await fetchStoreApi("/transactions", {
            method: "POST",
            body: JSON.stringify({
              type: "out",
              category: "Administrasi Bank",
              amount: feeAdmin,
              rekening: kasForm.rekening,
              date: kasForm.date,
              description: `Biaya Admin Bank - ${String(kasForm.description || kasForm.category || "Transfer").trim()}`,
              parentTxId: parentId,
            }),
          });
        }
        setIsKasOpen(false);
        setEditingTx(null);
        setKasOcrResult(null);
        setKasForm((prev) => ({
          ...prev,
          amount: "",
          description: "",
          buktiKasId: "",
          buktiTransferUrl: "",
          buktiTransferName: "",
          biayaAdmin: 0,
          biayaAdminMode: "0",
        }));
        if (wasEditing) {
          setMutasiBanner("Perubahan transaksi kas berhasil disimpan & jurnal diperbarui.");
        } else if (feeAdmin > 0) {
          setMutasiBanner(`Transaksi pokok + Biaya Admin Bank (${fmtRp(feeAdmin)}) tersimpan otomatis.`);
        }
        load();
      } else {
        setKasErr(res?.error || "Gagal menyimpan transaksi kas.");
      }
    } catch (err) {
      setKasErr(err?.message || "Gagal terhubung ke server saat menyimpan transaksi.");
    } finally {
      setKasSaving(false);
    }
  };

  const handleUploadKasBuktiOcr = async (e) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    setKasOcrLoading(true);
    try {
      const token = await getAdminIdToken();
      const buf = await file.arrayBuffer();
      const upRes = await fetch(`${getApiBaseUrl()}/bukti-kas`, {
        method: "POST",
        headers: {
          "Content-Type": "application/octet-stream",
          ...(token ? { Authorization: `Bearer ${token}` } : {}),
        },
        body: buf,
      });
      const upJson = await upRes.json().catch(() => ({}));
      const buktiId = upJson?.id || "";

      let imageBase64 = "";
      if (file.type.startsWith("image/") && file.size <= 1_800_000) {
        imageBase64 = await new Promise((resolve) => {
          const reader = new FileReader();
          reader.onload = () => resolve(String(reader.result || ""));
          reader.onerror = () => resolve("");
          reader.readAsDataURL(file);
        });
      }

      setKasForm((prev) => ({
        ...prev,
        buktiKasId: buktiId,
        buktiTransferUrl: imageBase64 || prev.buktiTransferUrl,
        buktiTransferName: file.name,
      }));

      const ocrRes = await fetchStoreApi("/bukti-kas/ocr", {
        method: "POST",
        body: JSON.stringify({
          buktiId: buktiId || undefined,
          imageBase64: imageBase64 || undefined,
          mimeType: file.type,
          docType: "TRANSFER",
          fileName: file.name,
          hintText: `${file.name} ${kasForm.description || ""}`,
        }),
      });
      if (ocrRes?.success && ocrRes.data) {
        setKasOcrResult(ocrRes.data);
        const feeOcr = Number(ocrRes.data.biayaAdmin || 0);
        if (feeOcr > 0) {
          setKasForm((prev) => ({
            ...prev,
            biayaAdmin: feeOcr,
            biayaAdminMode: feeOcr === 2500 ? "2500" : feeOcr === 6500 ? "6500" : "CUSTOM",
          }));
        }
      }
    } finally {
      setKasOcrLoading(false);
    }
  };

  const handleOpenPreviewBukti = async (tx) => {
    setPreviewTxBukti(tx);
    setPreviewBlobUrl("");
    if (tx.buktiKasId) {
      try {
        const token = await getAdminIdToken();
        const r = await fetch(`${getApiBaseUrl()}/bukti-kas/${encodeURIComponent(tx.buktiKasId)}`, {
          headers: token ? { Authorization: `Bearer ${token}` } : {},
        });
        if (r.ok) {
          const blob = await r.blob();
          setPreviewBlobUrl(URL.createObjectURL(blob));
          return;
        }
      } catch {}
    }
    if (tx.buktiTransferUrl) setPreviewBlobUrl(tx.buktiTransferUrl);
  };

  const openAttachmentsModal = async (tx) => {
    setAttModalTx(tx);
    setAttLoading(true);
    setAttList([]);
    try {
      const res = await fetchStoreApi(`/transactions/${encodeURIComponent(tx.id)}/attachments`);
      if (res?.success && Array.isArray(res.data)) {
        setAttList(res.data);
      }
    } finally {
      setAttLoading(false);
    }
  };

  const handleUploadTxAttachment = async (file, docType, label) => {
    if (!attModalTx) return;
    const up = await uploadBuktiKasBinary(file);
    const res = await fetchStoreApi(`/transactions/${encodeURIComponent(attModalTx.id)}/attachments`, {
      method: "POST",
      body: JSON.stringify({
        docType,
        label,
        buktiKasId: up.buktiKasId,
        fileName: up.fileName,
        mimeType: up.mimeType,
      }),
    });
    if (!res?.success) {
      throw new Error(res?.error || "Gagal menyimpan lampiran transaksi.");
    }
    setAttList(res.data || []);
    load();
  };

  const openDetailHpModal = (item) => {
    setDetailHpItem(item);
    setNotaNoFakturInput(String(item?.noFakturSupplier || "").trim());
    setNotaLabelInput("Nota / Faktur Supplier");
    setNotaUploadErr("");
  };

  const handleUploadHutangNota = async (e) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file || !detailHpItem?.id) return;
    setNotaUploading(true);
    setNotaUploadErr("");
    try {
      const up = await uploadBuktiKasBinary(file);
      const res = await fetchStoreApi(`/hutang-piutang/${encodeURIComponent(detailHpItem.id)}/attach-nota`, {
        method: "POST",
        body: JSON.stringify({
          buktiKasId: up.buktiKasId,
          fileName: up.fileName,
          mimeType: up.mimeType,
          label: notaLabelInput.trim() || "Nota / Faktur Supplier",
          noFakturSupplier: notaNoFakturInput.trim() || undefined,
        }),
      });
      if (!res?.success) {
        throw new Error(res?.error || "Gagal menyimpan lampiran nota supplier.");
      }
      const updated = res.data || {};
      const newAtt = {
        id: `ATT-${up.buktiKasId}`,
        buktiKasId: up.buktiKasId,
        fileName: up.fileName,
        mimeType: up.mimeType,
        label: notaLabelInput.trim() || "Nota / Faktur Supplier",
        source: "bukti-kas",
        url: `/bukti-kas/${encodeURIComponent(up.buktiKasId)}`,
        uploadedAt: new Date().toISOString(),
      };
      setDetailHpItem((prev) => {
        if (!prev) return prev;
        const prevAtts = Array.isArray(prev.notaAttachments) ? prev.notaAttachments : [];
        const seen = new Set(prevAtts.map((a) => a.url));
        const mergedAtts = seen.has(newAtt.url) ? prevAtts : [newAtt, ...prevAtts];
        return {
          ...prev,
          noFakturSupplier: updated.noFakturSupplier || notaNoFakturInput.trim() || prev.noFakturSupplier,
          nomorRef: updated.nomorRef || prev.nomorRef,
          notaAttachments: mergedAtts,
        };
      });
      load();
    } catch (err) {
      setNotaUploadErr(err?.message || "Gagal mengunggah foto/PDF nota supplier.");
    } finally {
      setNotaUploading(false);
    }
  };

  const handleDeleteTxAttachment = async (att) => {
    if (!attModalTx || !att?.id) return;
    const res = await fetchStoreApi(
      `/transactions/${encodeURIComponent(attModalTx.id)}/attachments/${encodeURIComponent(att.id)}`,
      { method: "DELETE" }
    );
    if (!res?.success) {
      throw new Error(res?.error || "Gagal menghapus lampiran transaksi.");
    }
    setAttList(res.data || []);
    load();
  };

  const handleTransfer = async (e) => {
    e.preventDefault();
    setTransferErr("");
    if (transferForm.rekeningAsal === transferForm.rekeningTujuan) {
      setTransferErr("Rekening asal dan rekening tujuan tidak boleh sama.");
      return;
    }
    const nom = Number(transferForm.nominal || 0);
    if (nom <= 0) {
      setTransferErr("Nominal transfer harus lebih dari 0.");
      return;
    }
    const feeAdmin = Math.max(0, Math.round(Number(transferForm.biayaAdmin || 0)));
    // Catat sepasang mutasi keluar & masuk antarrekening (tanpa dampak laba rugi)
    await fetchStoreApi("/transactions", {
      method: "POST",
      body: JSON.stringify({
        type: "out",
        category: "Transfer Antarrekening",
        amount: nom,
        rekening: transferForm.rekeningAsal,
        date: transferForm.tanggal,
        description: `${transferForm.keterangan} (Ke ${transferForm.rekeningTujuan})`,
      }),
    });
    await fetchStoreApi("/transactions", {
      method: "POST",
      body: JSON.stringify({
        type: "in",
        category: "Transfer Antarrekening",
        amount: nom,
        rekening: transferForm.rekeningTujuan,
        date: transferForm.tanggal,
        description: `${transferForm.keterangan} (Dari ${transferForm.rekeningAsal})`,
      }),
    });
    if (feeAdmin > 0) {
      await fetchStoreApi("/transactions", {
        method: "POST",
        body: JSON.stringify({
          type: "out",
          category: "Administrasi Bank",
          amount: feeAdmin,
          rekening: transferForm.rekeningAsal,
          date: transferForm.tanggal,
          description: `Biaya Admin Bank - Transfer ke ${transferForm.rekeningTujuan}`,
        }),
      });
    }
    setIsTransferOpen(false);
    setTransferForm({ ...transferForm, nominal: "", biayaAdmin: 0, biayaAdminMode: "0" });
    if (feeAdmin > 0) {
      setMutasiBanner(`Transfer antarrekening + Biaya Admin Bank (${fmtRp(feeAdmin)}) berhasil dicatat.`);
    }
    load();
  };

  const handleParseMutasi = async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setMutasiMsg("Membaca file pembukuan / mutasi...");
    try {
      const buf = await file.arrayBuffer();
      const wb = XLSX.read(buf, { type: "array" });
      const parsed = parseCashflowOrMutasiWorkbook(XLSX, wb);
      if (!parsed.rows.length) {
        setMutasiMsg("Tidak ditemukan kolom Tanggal, Keterangan, dan Debet/Kredit yang valid.");
        return;
      }
      const res = await fetchStoreApi("/transactions/preview-mutasi", {
        method: "POST",
        body: JSON.stringify({ rows: parsed.rows, rekening: mutasiRekening }),
      });
      if (res?.success) {
        const merged = (res.data || []).map((row, idx) => {
          const src = parsed.rows[idx];
          if (src?.kategori) {
            return { ...row, kategori: src.kategori, categorySource: "EXCEL" };
          }
          const desc = `${row.keterangan || row.description || ""} ${src?.keterangan || ""}`;
          if (/biaya\s*adm|bi-?fast|biaya\s*transfer|admin\s*bank|pajak\s*bunga/i.test(desc)) {
            return { ...row, kategori: "Administrasi Bank", categorySource: "AUTO_RULE", skip: row.isDuplicate ? true : false };
          }
          return row;
        });
        setStagedMutasi(merged);
        setMutasiMsg(
          `Sheet "${parsed.sheetName}" (${parsed.mode === "BUKU_KAS" ? "Pembukuan Kas" : "Rekening Koran"}): ${merged.length} baris siap ditinjau (Masuk ${fmtRp(parsed.totalMasuk)} · Keluar ${fmtRp(parsed.totalKeluar)}).`
        );
      } else {
        setMutasiMsg(res?.error || "Gagal membaca mutasi.");
      }
    } catch {
      setMutasiMsg("Format file tidak dikenali. Gunakan CSV atau Excel (.xlsx).");
    }
  };

  const handleAddCashflowCategory = (newCat) => {
    const clean = String(newCat || "").trim();
    if (!clean) return;
    setDeletedCategories((prev) => {
      const next = prev.filter((x) => x.toLowerCase() !== clean.toLowerCase());
      try { localStorage.setItem("indopack_deleted_cashflow_categories", JSON.stringify(next)); } catch {}
      return next;
    });
    setCashflowCategories((prev) => {
      const next = prev.includes(clean) ? prev : [clean, ...prev];
      try {
        localStorage.setItem("indopack_cashflow_categories", JSON.stringify(next));
      } catch {
        // ignore
      }
      return next;
    });
  };

  const handleDeleteCashflowCategory = (cat) => {
    setDeletedCategories((prev) => {
      const next = prev.includes(cat) ? prev : [...prev, cat];
      try { localStorage.setItem("indopack_deleted_cashflow_categories", JSON.stringify(next)); } catch {}
      return next;
    });
    setCashflowCategories((prev) => {
      const next = prev.filter((x) => x !== cat);
      try {
        localStorage.setItem("indopack_cashflow_categories", JSON.stringify(next));
      } catch {
        // ignore
      }
      return next;
    });
  };

  const handleAddNote = (newNote) => {
    const clean = String(newNote || "").trim();
    if (!clean) return;
    setDeletedNotes((prev) => {
      const next = prev.filter((x) => x.toLowerCase() !== clean.toLowerCase());
      try { localStorage.setItem("indopack_deleted_cashflow_notes", JSON.stringify(next)); } catch {}
      return next;
    });
    setSavedNotes((prev) => {
      const next = prev.includes(clean) ? prev : [clean, ...prev];
      try { localStorage.setItem("indopack_cashflow_notes", JSON.stringify(next)); } catch {}
      return next;
    });
  };

  const handleDeleteNote = (note) => {
    setDeletedNotes((prev) => {
      const next = prev.includes(note) ? prev : [...prev, note];
      try { localStorage.setItem("indopack_deleted_cashflow_notes", JSON.stringify(next)); } catch {}
      return next;
    });
    setSavedNotes((prev) => {
      const next = prev.filter((x) => x !== note);
      try { localStorage.setItem("indopack_cashflow_notes", JSON.stringify(next)); } catch {}
      return next;
    });
  };

  const openKasModal = (type = "in") => {
    setEditingTx(null);
    setKasErr("");
    setKasOcrResult(null);
    const defaultKat =
      type === "in"
        ? "Pelunasan B2B"
        : cashflowCategories.find((c) => !/pelunasan|penjualan|dp/i.test(c)) || "Operasional Pabrik";
    setKasForm((prev) => ({
      ...prev,
      type,
      category: defaultKat,
      amount: "",
      description: "",
      rekening: prev.rekening || activeRekeningList[0]?.label || "",
      date: new Date().toISOString().slice(0, 10),
      buktiKasId: "",
      buktiTransferUrl: "",
      buktiTransferName: "",
      biayaAdmin: 0,
      biayaAdminMode: "0",
    }));
    setIsKasOpen(true);
  };

  const openEditKasModal = (tx) => {
    const isIn = tx.type === "in" || tx.type === "income" || String(tx.tipe || "").toUpperCase() === "MASUK";
    setEditingTx(tx);
    setKasErr("");
    setKasOcrResult(null);
    setKasForm({
      type: isIn ? "in" : "out",
      category: tx.category || tx.kategori || (isIn ? "Pelunasan B2B" : "Biaya Operasional"),
      amount: String(Math.round(Number(tx.nominal ?? tx.amount ?? 0))),
      description: tx.description || tx.keterangan || "",
      rekening: tx.rekening || activeRekeningList[0]?.label || "",
      date: String(tx.tanggal || tx.date || new Date().toISOString().slice(0, 10)).slice(0, 10),
      buktiKasId: tx.buktiKasId || "",
      buktiTransferUrl: tx.buktiTransferUrl || "",
      buktiTransferName: tx.buktiTransferName || "",
      biayaAdmin: 0,
      biayaAdminMode: "0",
    });
    setIsKasOpen(true);
  };

  const handleCommitMutasi = async () => {
    const toCommit = stagedMutasi.filter((x) => !x.skip);
    if (toCommit.length === 0) {
      setMutasiMsg("Tidak ada baris valid terpilih untuk disimpan.");
      return;
    }
    const res = await fetchStoreApi("/transactions/commit-mutasi", {
      method: "POST",
      body: JSON.stringify({ items: toCommit, rekening: mutasiRekening }),
    });
    if (res?.success) {
      setIsRekonOpen(false);
      setStagedMutasi([]);
      setMutasiMsg("");
      setMutasiBanner(
        `Berhasil menyimpan ${res.savedCount || 0} mutasi ke Arus Kas & Jurnal` +
          (res.skippedDuplicatesCount ? ` (${res.skippedDuplicatesCount} duplikat diblokir).` : ".")
      );
      load();
    } else {
      setMutasiMsg(res?.error || "Gagal menyimpan mutasi.");
    }
  };

  const handleDeleteTx = async (tx) => {
    if (!window.confirm(`Hapus transaksi "${tx.description || tx.keterangan}" (${fmtRp(tx.nominal ?? tx.amount)})?`)) return;
    const res = await fetchStoreApi(`/transactions/${encodeURIComponent(tx.id)}`, { method: "DELETE" });
    if (res?.success) {
      setMutasiBanner("Transaksi kas berhasil dihapus.");
      load();
    }
  };

  const handleUploadBatchStruk = async (e) => {
    const files = Array.from(e.target.files || []);
    if (files.length === 0) return;
    const today = new Date().toISOString().slice(0, 10);
    const items = await Promise.all(
      files.map(
        (file, idx) =>
          new Promise((resolve) => {
            const nameNoExt = file.name.replace(/\.[^.]+$/, "");
            const dateMatch = nameNoExt.match(/(20\d{2}[-_]\d{2}[-_]\d{2})/);
            const tanggal = dateMatch ? dateMatch[1].replace(/_/g, "-") : today;
            const numMatch = nameNoExt.replace(/20\d{2}[-_]\d{2}[-_]\d{2}/g, "").match(/(\d{4,9})/);
            const nominalHint = numMatch ? numMatch[1] : "";
            const isKeluar = /beli|bayar|supplier|ongkir|bensin|listrik|gaji|nota|struk/i.test(nameNoExt);
            const cleanDesc = nameNoExt.replace(/[_-]+/g, " ").trim() || `Bukti transaksi #${idx + 1}`;
            const isPdf = file.type === "application/pdf" || file.name.toLowerCase().endsWith(".pdf");
            const base = {
              id: `STRUK-${Date.now()}-${idx}`,
              fileName: file.name,
              isPdf,
              tanggal,
              tipe: isKeluar ? "KELUAR" : "MASUK",
              kategori: isKeluar ? "Biaya Operasional" : "Pelunasan B2B",
              keterangan: cleanDesc,
              nominal: nominalHint,
              referensi: "",
            };
            if (isPdf) return resolve({ ...base, previewUrl: "" });
            const reader = new FileReader();
            reader.onload = () => resolve({ ...base, previewUrl: String(reader.result || "") });
            reader.onerror = () => resolve({ ...base, previewUrl: "" });
            reader.readAsDataURL(file);
          })
      )
    );
    setStagedStruk((prev) => [...prev, ...items]);
    setMutasiMsg(`${items.length} struk siap ditinjau. Pastikan nominal & kategori sesuai sebelum disimpan.`);
    e.target.value = "";
  };

  const handleCommitStruk = async () => {
    if (stagedStruk.length === 0 || savingStruk) return;
    const seenRef = new Set();
    for (let i = 0; i < stagedStruk.length; i++) {
      const row = stagedStruk[i];
      const nom = Number(row.nominal || 0);
      if (!Number.isFinite(nom) || nom <= 0) {
        setMutasiMsg(`Baris #${i + 1} (${row.fileName}): nominal wajib lebih dari 0.`);
        return;
      }
      const ref = String(row.referensi || "").trim().toLowerCase();
      if (ref) {
        if (seenRef.has(ref)) {
          setMutasiMsg(`Nomor referensi "${row.referensi}" duplikat di dalam daftar struk.`);
          return;
        }
        seenRef.add(ref);
      }
    }
    setSavingStruk(true);
    try {
      for (const row of stagedStruk) {
        const isIn = row.tipe === "MASUK";
        const refTag = row.referensi?.trim() ? ` [Ref: ${row.referensi.trim()}]` : "";
        const res = await fetchStoreApi("/transactions", {
          method: "POST",
          body: JSON.stringify({
            type: isIn ? "in" : "out",
            category: row.kategori || (isIn ? "Pelunasan B2B" : "Biaya Operasional"),
            amount: Number(row.nominal),
            description: `${row.keterangan || row.fileName}${refTag} (Bukti: ${row.fileName})`,
            rekening: mutasiRekening,
            date: row.tanggal,
          }),
        });
        if (!res?.success) throw new Error(res?.error || `Gagal menyimpan ${row.fileName}`);
      }
      setIsRekonOpen(false);
      setStagedStruk([]);
      setMutasiMsg("");
      load();
    } catch (err) {
      setMutasiMsg(err?.message || "Gagal menyimpan struk.");
    } finally {
      setSavingStruk(false);
    }
  };

  const handleCreateGrni = async (e) => {
    e.preventDefault();
    await fetchStoreApi("/hutang-piutang/terima-barang", {
      method: "POST",
      body: JSON.stringify({
        ...grniForm,
        qtyTerima: Number(grniForm.qtyTerima),
        hargaPerPcs: Number(grniForm.hargaPerPcs),
      }),
    });
    setIsGrniOpen(false);
    load();
  };

  const handleMatchTagihan = async (e) => {
    e.preventDefault();
    if (!matchTarget) return;
    await fetchStoreApi(`/hutang-piutang/${matchTarget.id}/match-tagihan`, {
      method: "POST",
      body: JSON.stringify({
        nomorInvoiceSupplier: matchForm.nomorInvoiceSupplier,
        totalTagihan: Number(matchForm.totalTagihan),
        qtyTagihan: Number(matchForm.qtyTagihan),
      }),
    });
    setMatchTarget(null);
    load();
  };

  const handleSaveManualHp = async (e) => {
    e.preventDefault();
    const totalNum = Number(String(manualHpForm.total || "").replace(/[^\d]/g, "")) || 0;
    if (!manualHpForm.pihak.trim() || totalNum <= 0) return;
    setManualHpSaving(true);
    try {
      const res = await fetchStoreApi("/hutang-piutang", {
        method: "POST",
        body: JSON.stringify({
          tipe: manualHpForm.tipe,
          isSaldoAwal: true,
          pihak: manualHpForm.pihak.trim(),
          nomorRef: manualHpForm.nomorRef.trim() || undefined,
          total: totalNum,
          tanggal: manualHpForm.tanggal,
          jatuhTempo: manualHpForm.jatuhTempo,
          keterangan: manualHpForm.keterangan.trim(),
        }),
      });
      if (res?.success) {
        setIsManualHpOpen(false);
        setManualHpForm({
          tipe: "HUTANG",
          pihak: "",
          nomorRef: "",
          total: "",
          tanggal: new Date().toISOString().slice(0, 10),
          jatuhTempo: "",
          keterangan: "",
        });
        await load();
      }
    } finally {
      setManualHpSaving(false);
    }
  };

  const handleBayarHutang = async (h) => {
    const defaultRek = activeRekeningList[0]?.label || "1102 Bank BCA";
    await fetchStoreApi(`/hutang-piutang/${h.id}/bayar`, {
      method: "POST",
      body: JSON.stringify({
        nominal: Number(h.sisa ?? (Number(h.total || 0) - Number(h.sudahBayar || 0))),
        rekening: defaultRek,
      }),
    });
    load();
  };

  const todayIso = new Date().toISOString().slice(0, 10);

  const normalizedPiutang = useMemo(() => {
    return (Array.isArray(piutangList) ? piutangList : []).map((p) => {
      const total = Math.max(0, Number(p.total ?? p.nominal ?? 0));
      const sudahBayar = Math.max(0, Number(p.sudahBayar || 0));
      const sisa = Math.max(0, Number(p.sisa ?? (total - sudahBayar)));
      const jatuhTempo = String(p.jatuhTempo || "").slice(0, 10);
      const tanggal = String(p.tanggal || "").slice(0, 10);
      const tglDibayar = String(p.tglDibayar || "").slice(0, 10);
      const isLunas = sisa <= 0;
      const isOverdue = !isLunas && Boolean(jatuhTempo) && jatuhTempo < todayIso;
      return {
        ...p,
        total,
        sudahBayar,
        sisa,
        tanggal,
        jatuhTempo,
        tglDibayar,
        isLunas,
        isOverdue,
        statusLabel: isLunas ? "Lunas" : isOverdue ? "Jatuh Tempo" : "Aktif",
      };
    });
  }, [piutangList, todayIso]);

  const piutangPeriodBounds = useMemo(() => {
    if (piutangPeriodFilter === "ALL") return { from: "", to: "" };
    if (piutangPeriodFilter === "TODAY") return { from: todayIso, to: todayIso };
    if (piutangPeriodFilter === "WEEK") {
      const d = new Date();
      const day = d.getDay();
      const diff = day === 0 ? -6 : 1 - day;
      d.setDate(d.getDate() + diff);
      const y = d.getFullYear();
      const m = String(d.getMonth() + 1).padStart(2, "0");
      const dayStr = String(d.getDate()).padStart(2, "0");
      return { from: `${y}-${m}-${dayStr}`, to: todayIso };
    }
    if (piutangPeriodFilter === "MONTH") {
      return { from: `${todayIso.slice(0, 7)}-01`, to: todayIso };
    }
    return { from: piutangDateFrom, to: piutangDateTo };
  }, [piutangPeriodFilter, piutangDateFrom, piutangDateTo, todayIso]);

  const periodSearchFilteredPiutang = useMemo(() => {
    const q = piutangSearch.trim().toLowerCase();
    const { from, to } = piutangPeriodBounds;
    return normalizedPiutang.filter((p) => {
      const isInvSrc = p.source === "invoice";
      if (piutangSourceFilter === "INVOICE" && !isInvSrc) return false;
      if (piutangSourceFilter === "MANUAL" && isInvSrc) return false;
      const effDate = p.isLunas ? (p.tglDibayar || p.tanggal) : (p.tanggal || p.jatuhTempo);
      if (from && (!effDate || effDate < from)) return false;
      if (to && (!effDate || effDate > to)) return false;
      if (q) {
        const hay = `${p.pihak || ""} ${p.nomorRef || ""} ${p.keterangan || ""} ${p.skemaBayar || ""}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [normalizedPiutang, piutangSourceFilter, piutangPeriodBounds, piutangSearch]);

  const piutangKpis = useMemo(() => {
    const aktifRows = periodSearchFilteredPiutang.filter((p) => !p.isLunas);
    const jatuhTempoRows = periodSearchFilteredPiutang.filter((p) => p.isOverdue);
    const lunasRows = periodSearchFilteredPiutang.filter((p) => p.isLunas);
    return {
      totalAktif: aktifRows.reduce((s, p) => s + p.sisa, 0),
      aktifCount: aktifRows.length,
      totalJatuhTempo: jatuhTempoRows.reduce((s, p) => s + p.sisa, 0),
      jatuhTempoCount: jatuhTempoRows.length,
      totalLunas: lunasRows.reduce((s, p) => s + (p.sudahBayar || p.total), 0),
      lunasCount: lunasRows.length,
    };
  }, [periodSearchFilteredPiutang]);

  const filteredPiutangRows = useMemo(() => {
    return periodSearchFilteredPiutang
      .filter((p) => {
        if (piutangStatusFilter === "AKTIF") return !p.isLunas;
        if (piutangStatusFilter === "JATUH_TEMPO") return p.isOverdue;
        if (piutangStatusFilter === "LUNAS") return p.isLunas;
        return true;
      })
      .sort((a, b) => {
        if (a.isLunas !== b.isLunas) return a.isLunas ? 1 : -1;
        if (a.isOverdue !== b.isOverdue) return a.isOverdue ? -1 : 1;
        return String(a.jatuhTempo || "9999").localeCompare(String(b.jatuhTempo || "9999"));
      });
  }, [periodSearchFilteredPiutang, piutangStatusFilter]);

  const activePiutangItems = useMemo(
    () => normalizedPiutang.filter((p) => !p.isLunas),
    [normalizedPiutang]
  );

  const normalizedHutang = useMemo(() => {
    return (Array.isArray(hutangList) ? hutangList : []).map((h) => {
      const total = Math.max(0, Number(h.total ?? h.nominal ?? 0));
      const sudahBayar = Math.max(0, Number(h.sudahBayar || 0));
      const sisa = Math.max(0, Number(h.sisa ?? (total - sudahBayar)));
      const stLow = String(h.status || "").toLowerCase();
      const isLunas = sisa <= 0 || stLow.startsWith("lunas") || stLow.startsWith("done");
      const jatuhTempo = String(h.jatuhTempo || "").slice(0, 10);
      const isOverdue = !isLunas && Boolean(jatuhTempo) && jatuhTempo < todayIso;
      return {
        ...h,
        total,
        sudahBayar,
        sisa,
        jatuhTempo,
        isLunas,
        isOverdue,
      };
    });
  }, [hutangList, todayIso]);

  const activeHutangCount = useMemo(
    () => normalizedHutang.filter((h) => !h.isLunas).length,
    [normalizedHutang]
  );

  const hutangKpis = useMemo(() => {
    const aktifRows = normalizedHutang.filter((h) => !h.isLunas);
    const jatuhTempoRows = normalizedHutang.filter((h) => h.isOverdue);
    const lunasRows = normalizedHutang.filter((h) => h.isLunas);
    return {
      totalAktif: aktifRows.reduce((s, h) => s + h.sisa, 0),
      aktifCount: aktifRows.length,
      totalJatuhTempo: jatuhTempoRows.reduce((s, h) => s + h.sisa, 0),
      jatuhTempoCount: jatuhTempoRows.length,
      totalLunas: lunasRows.reduce((s, h) => s + (h.total || h.sudahBayar || 0), 0),
      lunasCount: lunasRows.length,
    };
  }, [normalizedHutang]);

  const filteredHutangRows = useMemo(() => {
    const q = hutangSearch.trim().toLowerCase();
    return normalizedHutang.filter((h) => {
      if (hutangStatusFilter === "AKTIF" && h.isLunas) return false;
      if (hutangStatusFilter === "JATUH_TEMPO" && !h.isOverdue) return false;
      if (hutangStatusFilter === "LUNAS" && !h.isLunas) return false;
      if (q) {
        const hay = `${h.pihak || h.supplier || ""} ${h.nomorRef || ""} ${h.noPo || ""} ${h.status || ""} ${h.keterangan || ""}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [normalizedHutang, hutangStatusFilter, hutangSearch]);

  const openPayPiutangModal = (targetItem = null) => {
    const firstActive = targetItem || activePiutangItems[0] || null;
    setPayPiutangErr("");
    setPayPiutangForm({
      itemId: firstActive?.id || "",
      nominal: firstActive ? String(Math.round(firstActive.sisa)) : "",
      tanggal: todayIso,
      rekening: activeRekeningList[0]?.label || "1102 Bank BCA",
      keterangan: firstActive ? `Pelunasan ${firstActive.nomorRef || firstActive.pihak}` : "",
    });
    setPayPiutangOpen(true);
  };

  const handleSubmitPayPiutang = async (e) => {
    e.preventDefault();
    setPayPiutangErr("");
    const target = activePiutangItems.find((p) => p.id === payPiutangForm.itemId);
    if (!target) {
      setPayPiutangErr("Pilih tagihan piutang customer yang masih aktif.");
      return;
    }
    const nominal = Math.round(Number(String(payPiutangForm.nominal || "").replace(/[^\d]/g, "")));
    if (!Number.isFinite(nominal) || nominal <= 0) {
      setPayPiutangErr("Nominal pelunasan harus lebih dari Rp 0.");
      return;
    }
    if (nominal > target.sisa) {
      setPayPiutangErr(`Nominal melebihi sisa piutang (${fmtRp(target.sisa)}).`);
      return;
    }
    const rekening = String(payPiutangForm.rekening || activeRekeningList[0]?.label || "1102 Bank BCA").trim();
    const tanggal = String(payPiutangForm.tanggal || todayIso).slice(0, 10);
    setPayPiutangSaving(true);
    try {
      let res;
      if (target.source === "invoice") {
        res = await fetchStoreApi(`/invoices/${encodeURIComponent(target.id)}/pembayaran-atomik`, {
          method: "POST",
          body: JSON.stringify({
            nominal,
            tanggal,
            rekening,
            requestId: `PTG-WEB-${target.id}-${Date.now()}`,
          }),
        });
      } else {
        res = await fetchStoreApi(`/hutang-piutang/${encodeURIComponent(target.id)}/bayar`, {
          method: "POST",
          body: JSON.stringify({
            nominal,
            tanggal,
            rekening,
            keterangan: payPiutangForm.keterangan.trim() || undefined,
          }),
        });
      }
      if (!res?.success) {
        setPayPiutangErr(res?.error || "Gagal mencatat pelunasan piutang.");
        return;
      }
      setPayPiutangOpen(false);
      setMutasiBanner(
        `Pelunasan piutang ${target.pihak} (${fmtRp(nominal)}) masuk ke ${rekening} dan Buku Kas Cashflow.`
      );
      await load();
    } finally {
      setPayPiutangSaving(false);
    }
  };

  const isOperatorRole = String(userRole || "").toLowerCase() === "operator";

  const handleAddJurnal = async (e) => {
    e.preventDefault();
    const res = await fetchStoreApi("/jurnal", {
      method: "POST",
      body: JSON.stringify({ ...jurnalForm, nominal: Number(jurnalForm.nominal) || 0 }),
    });
    if (res?.success) {
      setIsJurnalOpen(false);
      setJurnalForm({ ...jurnalForm, nominal: "", keterangan: "" });
      load();
    }
  };

  const handleKunciPeriode = async (e) => {
    e.preventDefault();
    const res = await fetchStoreApi("/kunci-periode/close", {
      method: "POST",
      body: JSON.stringify(kunciForm),
    });
    if (res?.success) {
      setMutasiBanner(
        `Tutup Buku ${kunciForm.dari} s/d ${kunciForm.sampai} berhasil -> Laba Ditahan (3400): ${fmtRp(res.closedNetIncome || 0)}`
      );
    }
    setIsKunciOpen(false);
    load();
  };

  const handleToggleKunci = async (k) => {
    await fetchStoreApi(`/kunci-periode/${k.id}`, {
      method: "PUT",
      body: JSON.stringify({ locked: k.locked === false }),
    });
    load();
  };

  const handleAddGaji = async (e) => {
    e.preventDefault();
    const pokok = Number(gajiForm.gajiPokok || 0);
    const tunj = Number(gajiForm.tunjangan || 0);
    const lembur = Number(gajiForm.lembur || 0);
    const kasbon = Number(gajiForm.potonganKasbon || 0);
    const totalBersih = Math.max(0, pokok + tunj + lembur - kasbon);
    await fetchStoreApi("/gaji", {
      method: "POST",
      body: JSON.stringify({
        ...gajiForm,
        gajiPokok: pokok,
        tunjangan: tunj,
        lembur,
        potonganKasbon: kasbon,
        potonganBpjs: 0,
        totalBersih,
        status: "Belum Dibayar",
      }),
    });
    setIsGajiOpen(false);
    setGajiForm({ ...gajiForm, nama: "", gajiPokok: "", lembur: "0", potonganKasbon: "0" });
    load();
  };

  const handleBayarGaji = async (g) => {
    await fetchStoreApi(`/gaji/${g.id}`, {
      method: "PUT",
      body: JSON.stringify({ status: "Lunas" }),
    });
    load();
  };

  const handleExport = () => {
    exportPembukuanIndopack(`PEMBUKUAN-INDOPACK-${new Date().toISOString().slice(0, 10)}.xlsx`, {
      products,
      invoices,
      transactions: txs,
      hutang: hutangList,
    });
  };

  const maxBarVal = Math.max(
    1,
    ...chartBarData.map((d) => Math.max(d.masuk, d.keluar))
  );

  if (isOperatorRole) {
    return (
      <div className="bento-card p-8 text-center space-y-3 border border-[#FECDD3] bg-[#FDF2F4]/40">
        <div className="w-12 h-12 rounded-full bg-[#FDF2F4] text-[#8E0E24] mx-auto flex items-center justify-center border border-[#F5C2C7]">
          <ShieldAlert size={22} />
        </div>
        <h3 className="text-base font-extrabold text-[#111827]">Akses Zona B — Khusus Owner &amp; Admin</h3>
        <p className="text-xs text-[#6B7280] max-w-md mx-auto">
          Modul Cashflow, Multi-Bank, Piutang Customer, dan Hutang Supplier terisolasi penuh dari akun Operator (Zona A).
        </p>
      </div>
    );
  }

  return (
    <div className="space-y-5">
      {/* Sub-tab Navigation (4 Sub-tab Simetris Keuangan) */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        {!standaloneMode ? (
          <div className="flex flex-wrap items-center gap-1.5 bg-white p-1.5 rounded-full border border-[#E5E7EB]">
            {[
              { id: "ARUS_KAS", label: "Arus Kas & Multi-Bank" },
              { id: "REKON_2SISI", label: `Rekonsiliasi 2-Sisi (${(rekonKandidat.mutasiBelumCocok || []).length})` },
              { id: "PIUTANG", label: `Piutang (${activePiutangItems.length})` },
              { id: "HUTANG", label: `Hutang Supplier (${activeHutangCount})` },
            ].map((tab) => (
              <button
                key={tab.id}
                type="button"
                onClick={() => setSubTab(tab.id)}
                className={`px-3.5 py-1.5 rounded-full text-[13px] font-semibold whitespace-nowrap transition-colors cursor-pointer ${
                  subTab === tab.id
                    ? "bg-[#8E0E24] text-white"
                    : "text-[#6B7280] hover:text-[#111827] hover:bg-[#F3F4F6]"
                }`}
              >
                {tab.label}
              </button>
            ))}
          </div>
        ) : (
          <div />
        )}

        <div className="flex flex-wrap items-center gap-2">
          {subTab === "ARUS_KAS" && (
            <>
              <button type="button" onClick={() => openKasModal("in")} className="btn-brand text-xs">
                <ArrowDownLeft size={14} /> + Pemasukan
              </button>
              <button
                type="button"
                onClick={() => openKasModal("out")}
                className="px-3.5 py-2 rounded-full bg-[#FDF2F4] text-[#8E0E24] border border-[#FECDD3] hover:bg-[#FCE7EB] text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer transition-colors"
              >
                <ArrowUpRight size={14} /> + Pengeluaran
              </button>
            </>
          )}
          <button
            type="button"
            onClick={() => setIsDiscrepancyOpen(true)}
            className="px-3.5 py-2 rounded-full bg-white text-[#111827] border border-[#E5E7EB] hover:bg-[#F9FAFB] text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer transition-colors"
            title="Cek selisih saldo buku sistem vs rekening koran bank"
          >
            <Scale size={14} className="text-[#8E0E24]" /> Cek Selisih Saldo
          </button>
          <button
            type="button"
            onClick={() => setIsCashflowExportOpen(true)}
            className="px-3.5 py-2 rounded-full bg-white text-[#111827] border border-[#E5E7EB] hover:bg-[#F9FAFB] text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer transition-colors"
            title="Unduh laporan cashflow per periode (Excel & PDF)"
          >
            <FileSpreadsheet size={14} className="text-[#0D8A4E]" /> Ekspor Periode
          </button>
          <div ref={actionsMenuRef} className="relative">
            <button
              type="button"
              aria-haspopup="menu"
              aria-expanded={actionsMenuOpen}
              onClick={() => setActionsMenuOpen((v) => !v)}
              className="btn-secondary text-xs"
            >
              <span>Aksi Lainnya</span>
              <ChevronDown size={14} className={`transition-transform ${actionsMenuOpen ? "rotate-180" : ""}`} />
            </button>
            {actionsMenuOpen && (
              <div
                role="menu"
                className="absolute right-0 mt-2 w-56 rounded-2xl bg-white border border-[#E5E7EB] shadow-xl p-1.5 z-40 space-y-0.5"
              >
                {subTab === "ARUS_KAS" && (
                  <>
                    <button
                      type="button"
                      role="menuitem"
                      onClick={() => { setActionsMenuOpen(false); setTransferErr(""); setIsTransferOpen(true); }}
                      className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] hover:bg-[#F3F4F6] flex items-center gap-2 cursor-pointer"
                    >
                      <ArrowLeftRight size={14} className="text-[#6B7280]" /> Transfer Antar Rekening
                    </button>
                    {onOpenRekening && (
                      <button
                        type="button"
                        role="menuitem"
                        onClick={() => { setActionsMenuOpen(false); onOpenRekening(); }}
                        className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] hover:bg-[#F3F4F6] flex items-center gap-2 cursor-pointer"
                      >
                        <Plus size={14} className="text-[#6B7280]" /> Kelola / Tambah Rekening
                      </button>
                    )}
                    <div className="my-1 border-t border-[#E5E7EB]" />
                  </>
                )}
                <button
                  type="button"
                  role="menuitem"
                  onClick={() => { setActionsMenuOpen(false); setMutasiMode("CSV"); setMutasiMsg(""); setIsRekonOpen(true); }}
                  className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] hover:bg-[#F3F4F6] flex items-center gap-2 cursor-pointer"
                >
                  <FileSpreadsheet size={14} className="text-[#6B7280]" /> Impor Mutasi Bank
                </button>
                <button
                  type="button"
                  role="menuitem"
                  onClick={() => { setActionsMenuOpen(false); setMutasiMode("STRUK"); setMutasiMsg(""); setIsRekonOpen(true); }}
                  className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] hover:bg-[#F3F4F6] flex items-center gap-2 cursor-pointer"
                >
                  <ImageIcon size={14} className="text-[#6B7280]" /> Batch Struk Massal (OCR)
                </button>
                <button
                  type="button"
                  role="menuitem"
                  onClick={() => { setActionsMenuOpen(false); setIsMutationRulesOpen(true); }}
                  className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] hover:bg-[#F3F4F6] flex items-center gap-2 cursor-pointer"
                >
                  <Sparkles size={14} className="text-[#8E0E24]" /> Aturan Auto-Kategori Mutasi
                </button>
                <div className="my-1 border-t border-[#E5E7EB]" />
                <button
                  type="button"
                  role="menuitem"
                  onClick={() => { setActionsMenuOpen(false); setIsDiscrepancyOpen(true); }}
                  className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] hover:bg-[#F3F4F6] flex items-center gap-2 cursor-pointer"
                >
                  <Scale size={14} className="text-[#8E0E24]" /> Cek Selisih Saldo / Audit
                </button>
                <button
                  type="button"
                  role="menuitem"
                  onClick={() => { setActionsMenuOpen(false); setIsCashflowExportOpen(true); }}
                  className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] hover:bg-[#F3F4F6] flex items-center gap-2 cursor-pointer"
                >
                  <FileSpreadsheet size={14} className="text-[#0D8A4E]" /> Unduh Cashflow Per Periode
                </button>
                <button
                  type="button"
                  role="menuitem"
                  onClick={() => { setActionsMenuOpen(false); handleExport(); }}
                  className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] hover:bg-[#F3F4F6] flex items-center gap-2 cursor-pointer"
                >
                  <Download size={14} className="text-[#6B7280]" /> Ekspor Excel Pembukuan Lengkap
                </button>
              </div>
            )}
          </div>
        </div>
      </div>

      {!loading && txs.length === 0 && activeRekeningList.length === 0 && onOpenImportWizard && (
        <div className="bento-card p-4 border border-dashed border-[#8E0E24]/30 bg-[#FDF2F4]/60 flex flex-wrap items-center justify-between gap-3">
          <div className="text-xs text-[#111827]">
            <div className="font-bold text-[#8E0E24]">Rekening &amp; Transaksi Kas Masih Kosong</div>
            <div className="text-[#4B5563] mt-0.5">
              Unggah <code>PEMBUKUAN INDOPACK LESTARI.xlsx</code> melalui Wizard Impor Pembukaan (#31) untuk mengisi saldo rekening, mutasi kas, piutang, dan utang secara otomatis ke Web &amp; APK.
            </div>
          </div>
          <button type="button" onClick={onOpenImportWizard} className="btn-brand text-xs py-1.5 px-3.5 whitespace-nowrap">
            <Upload size={13} /> Buka Wizard Impor #31
          </button>
        </div>
      )}

      {mutasiBanner && (
        <div className="rounded-[12px] border border-[#BBF7D0] bg-[#ECFDF3] px-4 py-2.5 text-xs font-semibold text-[#0C844B] flex items-center justify-between gap-2">
          <span>{mutasiBanner}</span>
          <button type="button" onClick={() => setMutasiBanner("")} className="cursor-pointer"><X size={14} /></button>
        </div>
      )}

      {/* SUB-TAB 1B: REKONSILIASI BANK 2-SISI & ANTI-DUPLIKASI (Stitch #10) */}
      {subTab === "REKON_2SISI" && (
        <div className="bento-card p-5 space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div>
              <h3 className="text-base font-extrabold text-[#111827]">Rekonsiliasi Bank 2-Sisi (Mutasi Bank vs Invoice / Hutang)</h3>
              <p className="text-xs text-[#6B7280]">Sistem otomatis menandai referensi bank yang sudah pernah dipakai (Anti-Duplikasi 409)</p>
            </div>
            <button type="button" onClick={() => { setMutasiMode("CSV"); setIsRekonOpen(true); }} className="btn-brand text-xs">
              <Upload size={14} /> Upload CSV Rekening Koran
            </button>
          </div>
          {rekonErr && <div className="p-3 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] text-[#8E0E24] text-xs font-bold">{rekonErr}</div>}
          {(rekonKandidat.mutasiBelumCocok || []).length === 0 ? (
            <div className="py-8 text-center text-xs text-[#6B7280]">Semua transaksi bank telah direkonsiliasi atau belum ada mutasi baru.</div>
          ) : (
            <div className="space-y-3">
              {(rekonKandidat.mutasiBelumCocok || []).slice(0, 20).map((m) => {
                const topK = m.kandidat?.[0];
                return (
                  <div key={m.id} className="p-4 rounded-[16px] bg-[#F5F6F8] border border-[#E5E7EB] flex flex-col lg:flex-row lg:items-center justify-between gap-3">
                    <div className="space-y-1">
                      <div className="flex items-center gap-2 text-xs">
                        <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-bold ${m.tipe === "MASUK" ? "bg-[#ECFDF3] text-[#0D8A4E]" : "bg-[#FDF2F4] text-[#8E0E24]"}`}>
                          {m.tipe}
                        </span>
                        <span className="num-mono text-[#6B7280]">{m.tanggal}</span>
                        <span className="font-bold text-[#111827]">{m.rekening}</span>
                      </div>
                      <div className="text-xs font-bold text-[#111827]">{m.keterangan}</div>
                      <div className="text-sm font-extrabold num-mono text-[#8E0E24]">{fmtRp(m.nominal)}</div>
                    </div>
                    <div className="flex flex-wrap items-center gap-2">
                      {topK ? (
                        <>
                          <div className="px-3 py-1.5 rounded-xl bg-white border border-[#E5E7EB] text-xs">
                            <span className="text-[10px] text-[#6B7280] block">Kandidat Cocok (Skor {topK.matchScore})</span>
                            <span className="font-bold text-[#111827]">{topK.nomor} · {topK.pihak}</span>
                          </div>
                          <input
                            className="bento-input py-1.5 px-2.5 text-xs w-44 num-mono"
                            placeholder="Ref Bank (mis. BCA-001)"
                            value={rekonRefInput[m.id] ?? m.referensiTransaksi ?? `REF-${m.id}`}
                            onChange={(e) => setRekonRefInput((p) => ({ ...p, [m.id]: e.target.value }))}
                          />
                          <button
                            type="button"
                            onClick={async () => {
                              setRekonErr("");
                              const refVal = rekonRefInput[m.id] || m.referensiTransaksi || `REF-${m.id}`;
                              const res = await fetchStoreApi("/rekonsiliasi/cocokkan", {
                                method: "POST",
                                body: JSON.stringify({
                                  transactionId: m.id,
                                  targetType: topK.tipeDoc,
                                  targetId: topK.id,
                                  referensiBank: refVal,
                                  nominal: m.nominal,
                                }),
                              });
                              if (!res?.success) {
                                setRekonErr(res?.error || "Gagal mencocokkan mutasi.");
                                return;
                              }
                              load();
                            }}
                            className="btn-brand py-1.5 px-3 text-xs"
                          >
                            Cocokkan 1-Klik
                          </button>
                        </>
                      ) : (
                        <span className="text-xs text-[#6B7280]">Tidak ada tagihan/hutang terbuka yang cocok.</span>
                      )}
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      )}

      {/* SUB-TAB 1: ARUS KAS & MULTI-BANK */}
      {subTab === "ARUS_KAS" && (
        <div className="space-y-5">
          {/* Strip Summary Cards Clickable untuk Drilldown Grafik & Ledger */}
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3">
            {[
              { id: "SEMUA", title: "Total Saldo Kas & Bank", val: cashflowSummary.totalSaldo, hint: "Klik untuk lihat semua transaksi & grafik", color: "text-[#111827]" },
              { id: "MASUK", title: "Total Pemasukan", val: cashflowSummary.masuk, hint: "Klik untuk filter Pemasukan + detail", color: "text-emerald-600" },
              { id: "KELUAR", title: "Total Pengeluaran", val: cashflowSummary.keluar, hint: "Klik untuk filter Pengeluaran + alokasi", color: "text-[#8E0E24]" },
              { id: "NET", title: "Arus Kas Bersih", val: cashflowSummary.net, hint: "Klik untuk fokus grafik perbandingan", color: cashflowSummary.net >= 0 ? "text-emerald-700" : "text-[#8E0E24]" },
            ].map((card) => {
              const active = (card.id === "NET" && filterArah === "SEMUA") || filterArah === card.id;
              return (
                <button
                  key={card.id}
                  type="button"
                  onClick={() => {
                    setFilterArah(card.id === "NET" ? "SEMUA" : card.id);
                    const el = document.getElementById(card.id === "NET" ? "cashflow-charts" : "cashflow-ledger");
                    el?.scrollIntoView({ behavior: "smooth", block: "start" });
                  }}
                  className={`text-left bento-card p-4 transition-all cursor-pointer ${
                    active && card.id !== "NET" ? "border-[#8E0E24] ring-1 ring-[#8E0E24]/25 bg-[#FDF2F4]/35" : "hover:border-[#F5C2C7]"
                  }`}
                >
                  <div className="text-[11px] font-bold uppercase text-[#6B7280]">{card.title}</div>
                  <div className={`text-lg font-extrabold num-mono mt-1 ${card.color}`}>{fmtRp(card.val)}</div>
                  <div className="text-[10.5px] text-[#6B7280] mt-0.5">{card.hint}</div>
                </button>
              );
            })}
          </div>

          {/* Kartu Saldo Bank Berlogo Resmi (#03) — Clickable filterRek */}
          {activeRekeningList.length === 0 ? (
            <div className="bento-card p-6 text-center space-y-3 border border-dashed border-[#D1D5DB]">
              <div className="flex items-center justify-center">
                <BankLogoBadge bank="Kas Tunai" size={40} />
              </div>
              <div className="space-y-1">
                <p className="text-sm font-bold text-[#111827]">Belum Ada Rekening Kas / Bank Terdaftar (0 Rekening)</p>
                <p className="text-xs text-[#6B7280]">
                  Sistem dalam kondisi instalasi bersih. Silakan daftarkan rekening bank resmi (BCA/Mandiri/BNI/BRI/QRIS/Tunai) dan saldo awal di menu Pengaturan &gt; Rekening.
                </p>
              </div>
            </div>
          ) : (
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
              {activeRekeningList.map((r) => (
                <button
                  key={r.id}
                  type="button"
                  onClick={() => setFilterRek((cur) => (cur === r.label ? "SEMUA" : r.label))}
                  className={`text-left bento-card p-5 transition-all cursor-pointer ${
                    filterRek === r.label ? "border-[#8E0E24] ring-1 ring-[#8E0E24]/30 bg-[#FDF2F4]/35" : "hover:border-[#F5C2C7]"
                  }`}
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-xs font-semibold text-[#6B7280] whitespace-nowrap">
                      {r.short}
                    </span>
                    <BankLogoBadge bank={r.bank || r.short} size={36} />
                  </div>
                  <div className="text-xl font-extrabold text-[#111827] num-mono mt-3">
                    {fmtRp(saldoKartu[r.label] ?? (r.saldoAwal || 0))}
                  </div>
                  <div className="flex items-center justify-between gap-2 mt-1">
                    <span className="text-[11px] font-medium text-[#6B7280] truncate">
                      {r.nomorRekening ? `${r.nomorRekening} · ${r.atasNama || ""}` : r.label}
                    </span>
                    {onOpenRekening && (
                      <span
                        role="button"
                        tabIndex={0}
                        onClick={(ev) => {
                          ev.stopPropagation();
                          onOpenRekening();
                        }}
                        onKeyDown={(ev) => {
                          if (ev.key === "Enter" || ev.key === " ") {
                            ev.stopPropagation();
                            onOpenRekening();
                          }
                        }}
                        className="text-[10.5px] font-bold text-[#8E0E24] hover:underline shrink-0"
                      >
                        Edit
                      </span>
                    )}
                  </div>
                </button>
              ))}
            </div>
          )}

          {/* Grid 2 Kolom Seimbang (7:5): Grafik Batang Pemasukan vs Pengeluaran + Donut Komposisi Kategori */}
          <div id="cashflow-charts" className="grid grid-cols-1 lg:grid-cols-12 gap-4 items-stretch">
            <div className="lg:col-span-7">
              <CashflowBarChart
                transactions={dateFilteredTxs}
                saldoAwal={cashflowSummary.saldoAwal}
                summaryOverride={{
                  masuk: cashflowSummary.masuk,
                  keluar: cashflowSummary.keluar,
                  net: cashflowSummary.net,
                  saldoAwal: cashflowSummary.saldoAwal,
                }}
                dateFilterSlot={
                  <DateRangePopover
                    dateFrom={dateFrom}
                    dateTo={dateTo}
                    preset={datePreset}
                    align="right"
                    onChange={({ from, to, preset }) => {
                      setDateFrom(from);
                      setDateTo(to);
                      setDatePreset(preset || "CUSTOM");
                    }}
                  />
                }
              />
            </div>

            <div className="bento-card p-5 lg:col-span-5 flex flex-col h-full justify-start">
              <div className="space-y-2.5 shrink-0">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="min-w-0">
                    <h3 className="text-sm font-extrabold text-[#111827]">Komposisi Kategori</h3>
                    <p className="text-xs text-[#6B7280]">
                      {donutMode === "MASUK"
                        ? "Sumber pemasukan operasional per kategori"
                        : "Alokasi pengeluaran operasional per kategori"}
                    </p>
                  </div>
                  {activeDonutData.length > 0 && (
                    <button
                      type="button"
                      onClick={() => {
                        setAllCatModalSearch("");
                        setIsAllCategoriesModalOpen(true);
                      }}
                      className="text-[11px] font-bold text-[#8E0E24] hover:underline whitespace-nowrap cursor-pointer shrink-0"
                    >
                      Lihat Semua ({activeDonutData.length})
                    </button>
                  )}
                </div>

                <div className="inline-flex items-center rounded-full bg-[#F3F4F6] p-0.5 text-[11px] font-bold">
                  <button
                    type="button"
                    onClick={() => setDonutMode("KELUAR")}
                    className={`px-3 py-1 rounded-full cursor-pointer transition-colors ${
                      donutMode === "KELUAR"
                        ? "bg-white text-[#8E0E24] shadow-xs"
                        : "text-[#6B7280] hover:text-[#111827]"
                    }`}
                  >
                    Pengeluaran
                  </button>
                  <button
                    type="button"
                    onClick={() => setDonutMode("MASUK")}
                    className={`px-3 py-1 rounded-full cursor-pointer transition-colors ${
                      donutMode === "MASUK"
                        ? "bg-white text-[#0D8A4E] shadow-xs"
                        : "text-[#6B7280] hover:text-[#111827]"
                    }`}
                  >
                    Pemasukan
                  </button>
                </div>
              </div>

              {activeDonutData.length === 0 ? (
                <div className="mt-3 flex-1 min-h-[220px] flex items-center justify-center text-xs text-[#6B7280] border border-dashed border-[#E5E7EB] rounded-xl">
                  {donutMode === "MASUK" ? "Belum ada data pemasukan." : "Belum ada data pengeluaran."}
                </div>
              ) : (
                <CategoryDonutChart
                  className="mt-3"
                  fillHeight
                  data={activeDonutData}
                  centerLabel={donutMode === "MASUK" ? "Total Masuk" : "Total Beban"}
                  size={172}
                  strokeWidth={22}
                  formatValue={(v) => fmtRp(v)}
                  formatCenterValue={(v) => fmtCompactRp(v, { fixedDecimalMillion: true })}
                  selectedLabel={filterKat !== "SEMUA" ? filterKat : ""}
                  onSelectItem={(label) => {
                    setFilterArah(donutMode);
                    setFilterKat((cur) =>
                      cur.trim().toUpperCase() === label.trim().toUpperCase() ? "SEMUA" : label
                    );
                  }}
                />
              )}
            </div>
          </div>

          {/* Kartu Tabel Arus Kas — Header 2 Baris */}
          <div id="cashflow-ledger" className="bento-card p-5 space-y-4">
            {/* Baris 1: Judul, Search, & Tombol Aksi */}
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="flex items-center gap-2.5">
                <h3 className="text-base font-extrabold text-[#111827] whitespace-nowrap">
                  Riwayat Arus Kas
                </h3>
                <span className="px-2.5 py-0.5 rounded-full bg-[#F3F4F6] text-xs font-bold text-[#6B7280] num-mono">
                  {filteredTxs.length} baris
                </span>
              </div>

              <div className="flex flex-wrap items-center gap-2">
                <DateRangePopover
                  dateFrom={dateFrom}
                  dateTo={dateTo}
                  preset={datePreset}
                  onChange={({ from, to, preset }) => {
                    setDateFrom(from);
                    setDateTo(to);
                    setDatePreset(preset);
                  }}
                />
                <SearchInput
                  value={searchTx}
                  onChange={(e) => setSearchTx(e.target.value)}
                  placeholder="Cari keterangan..."
                  className="w-full sm:w-64"
                />
              </div>
            </div>

            {/* Baris 2: 1 Baris Ringkas Filter Arah (Kiri) + 2 Custom Popover Picker (Kanan) */}
            <div className="flex flex-wrap items-center justify-between gap-3 pt-2.5 border-t border-[#E5E7EB]">
              <div className="flex flex-wrap items-center gap-1.5">
                {[
                  { id: "SEMUA", label: "Semua" },
                  { id: "MASUK", label: "Pemasukan" },
                  { id: "KELUAR", label: "Pengeluaran" },
                  { id: "TRANSFER", label: "Transfer" },
                ].map((f) => (
                  <button
                    key={f.id}
                    type="button"
                    onClick={() => setFilterArah(f.id)}
                    className={`px-3.5 py-1.5 rounded-full text-xs font-bold whitespace-nowrap cursor-pointer transition-colors ${
                      filterArah === f.id
                        ? "bg-[#8E0E24] text-white shadow-xs"
                        : "bg-[#F3F4F6] text-[#6B7280] hover:text-[#111827] hover:bg-[#E5E7EB]"
                    }`}
                  >
                    {f.label}
                  </button>
                ))}
              </div>

              <div className="flex flex-wrap items-center gap-2.5">
                {/* 1. Custom Popover: Semua Rekening berlogo bank */}
                <div ref={rekFilterRef} className="relative">
                  <button
                    type="button"
                    aria-haspopup="listbox"
                    aria-expanded={rekFilterOpen}
                    onClick={() => {
                      setRekFilterOpen((v) => !v);
                      setKatFilterOpen(false);
                    }}
                    className={`h-10 w-[225px] sm:w-[235px] px-3 rounded-xl border bg-white text-xs font-semibold flex items-center justify-between gap-2 cursor-pointer transition-colors ${
                      rekFilterOpen || filterRek !== "SEMUA"
                        ? "border-[#8E0E24] text-[#111827] ring-1 ring-[#8E0E24]/15"
                        : "border-[#E5E7EB] text-[#374151] hover:border-[#D1D5DB]"
                    }`}
                  >
                    <span className="flex items-center gap-2 min-w-0">
                      <BankLogoBadge
                        bank={
                          filterRek === "SEMUA"
                            ? "Kas Tunai"
                            : activeRekeningList.find((r) => r.label === filterRek)?.bank || filterRek
                        }
                        size={20}
                      />
                      <span className="truncate">
                        {filterRek === "SEMUA" ? "Semua Rekening" : filterRek}
                      </span>
                    </span>
                    <ChevronDown size={14} className={`text-[#6B7280] shrink-0 transition-transform ${rekFilterOpen ? "rotate-180" : ""}`} />
                  </button>

                  {rekFilterOpen && (
                    <div
                      role="listbox"
                      className="absolute right-0 mt-1.5 w-[260px] rounded-2xl bg-white border border-[#E5E7EB] shadow-xl p-1.5 z-40 max-h-[260px] overflow-y-auto space-y-0.5"
                    >
                      <button
                        type="button"
                        role="option"
                        aria-selected={filterRek === "SEMUA"}
                        onClick={() => {
                          setFilterRek("SEMUA");
                          setRekFilterOpen(false);
                        }}
                        className={`w-full text-left px-2.5 py-2 rounded-xl text-xs font-semibold flex items-center justify-between gap-2 cursor-pointer ${
                          filterRek === "SEMUA" ? "bg-[#FDF2F4] text-[#8E0E24]" : "text-[#111827] hover:bg-[#F3F4F6]"
                        }`}
                      >
                        <span className="flex items-center gap-2">
                          <span className="w-5 h-5 rounded-md bg-[#F3F4F6] text-[#6B7280] flex items-center justify-center text-[10px] font-extrabold">
                            ALL
                          </span>
                          <span>Semua Rekening</span>
                        </span>
                      </button>
                      {activeRekeningList.map((r) => {
                        const isSel = filterRek === r.label;
                        return (
                          <button
                            key={r.id}
                            type="button"
                            role="option"
                            aria-selected={isSel}
                            onClick={() => {
                              setFilterRek(r.label);
                              setRekFilterOpen(false);
                            }}
                            className={`w-full text-left px-2.5 py-2 rounded-xl text-xs font-semibold flex items-center gap-2.5 cursor-pointer ${
                              isSel ? "bg-[#FDF2F4] text-[#8E0E24]" : "text-[#111827] hover:bg-[#F3F4F6]"
                            }`}
                          >
                            <BankLogoBadge bank={r.bank || r.short || r.label} size={22} />
                            <div className="min-w-0 flex-1">
                              <div className="truncate">{r.short || r.label}</div>
                              {r.nomorRekening && (
                                <div className="text-[10px] text-[#6B7280] font-mono truncate">{r.nomorRekening}</div>
                              )}
                            </div>
                          </button>
                        );
                      })}
                    </div>
                  )}
                </div>

                {/* 2. Custom Popover: Semua Kategori (scrollable + titik warna + search + Kelola Kategori) */}
                <div ref={katFilterRef} className="relative">
                  <button
                    type="button"
                    aria-haspopup="listbox"
                    aria-expanded={katFilterOpen}
                    onClick={() => {
                      setKatFilterOpen((v) => !v);
                      setRekFilterOpen(false);
                    }}
                    className={`h-10 w-[225px] sm:w-[240px] px-3 rounded-xl border bg-white text-xs font-semibold flex items-center justify-between gap-2 cursor-pointer transition-colors ${
                      katFilterOpen || filterKat !== "SEMUA"
                        ? "border-[#8E0E24] text-[#111827] ring-1 ring-[#8E0E24]/15"
                        : "border-[#E5E7EB] text-[#374151] hover:border-[#D1D5DB]"
                    }`}
                  >
                    <span className="flex items-center gap-2 min-w-0">
                      <span
                        className="w-2.5 h-2.5 rounded-full shrink-0"
                        style={{ backgroundColor: filterKat === "SEMUA" ? "#9CA3AF" : "#8E0E24" }}
                      />
                      <span className="truncate">
                        {filterKat === "SEMUA" ? "Semua Kategori" : filterKat}
                      </span>
                    </span>
                    <ChevronDown size={14} className={`text-[#6B7280] shrink-0 transition-transform ${katFilterOpen ? "rotate-180" : ""}`} />
                  </button>

                  {katFilterOpen && (
                    <div
                      role="listbox"
                      className="absolute right-0 mt-1.5 w-[270px] rounded-2xl bg-white border border-[#E5E7EB] shadow-xl overflow-hidden z-40"
                    >
                      <div className="p-2 border-b border-[#E5E7EB]">
                        <div className="relative">
                          <Search size={13} className="absolute left-2.5 top-1/2 -translate-y-1/2 text-[#9CA3AF]" />
                          <input
                            type="text"
                            value={katFilterSearch}
                            onChange={(e) => setKatFilterSearch(e.target.value)}
                            placeholder="Cari kategori..."
                            className="w-full pl-8 pr-2.5 py-1.5 rounded-xl bg-[#F5F6F8] border border-[#E5E7EB] text-xs text-[#111827] focus:outline-none focus:border-[#8E0E24]"
                          />
                        </div>
                      </div>
                      <div className="max-h-[240px] overflow-y-auto p-1.5 space-y-0.5">
                        {!katFilterSearch.trim() && (
                          <button
                            type="button"
                            role="option"
                            aria-selected={filterKat === "SEMUA"}
                            onClick={() => {
                              setFilterKat("SEMUA");
                              setKatFilterOpen(false);
                              setKatFilterSearch("");
                            }}
                            className={`w-full text-left px-2.5 py-2 rounded-xl text-xs font-semibold flex items-center gap-2 cursor-pointer ${
                              filterKat === "SEMUA" ? "bg-[#FDF2F4] text-[#8E0E24]" : "text-[#111827] hover:bg-[#F3F4F6]"
                            }`}
                          >
                            <span className="w-2.5 h-2.5 rounded-full bg-[#9CA3AF] shrink-0" />
                            <span>Semua Kategori</span>
                          </button>
                        )}
                        {kategoriUnik
                          .filter((k) => !katFilterSearch.trim() || k.toLowerCase().includes(katFilterSearch.trim().toLowerCase()))
                          .map((k, idx) => {
                            const dotColors = ["#8E0E24", "#0D8A4E", "#2563EB", "#D97706", "#7C3AED", "#0891B2"];
                            const isSel = filterKat === k;
                            return (
                              <button
                                key={k}
                                type="button"
                                role="option"
                                aria-selected={isSel}
                                onClick={() => {
                                  setFilterKat(k);
                                  setKatFilterOpen(false);
                                  setKatFilterSearch("");
                                }}
                                className={`w-full text-left px-2.5 py-2 rounded-xl text-xs font-semibold flex items-center gap-2 cursor-pointer ${
                                  isSel ? "bg-[#FDF2F4] text-[#8E0E24]" : "text-[#111827] hover:bg-[#F3F4F6]"
                                }`}
                              >
                                <span
                                  className="w-2.5 h-2.5 rounded-full shrink-0"
                                  style={{ backgroundColor: dotColors[idx % dotColors.length] }}
                                />
                                <span className="truncate">{k}</span>
                              </button>
                            );
                          })}
                      </div>
                      <div className="p-1.5 border-t border-[#E5E7EB] bg-[#F8F9FA]">
                        <button
                          type="button"
                          onClick={() => {
                            setKatFilterOpen(false);
                            setKatFilterSearch("");
                            setIsMutationRulesOpen(true);
                          }}
                          className="w-full px-2.5 py-1.5 rounded-xl text-xs font-bold text-[#8E0E24] hover:bg-[#FDF2F4] flex items-center justify-center gap-1.5 cursor-pointer"
                        >
                          <Plus size={13} /> + Kelola Kategori &amp; Aturan
                        </button>
                      </div>
                    </div>
                  )}
                </div>
              </div>
            </div>

            {/* Tabel Arus Kas */}
            <div className="overflow-x-auto">
              <table className="w-full text-left text-[13px]">
                <thead>
                  <tr className="bg-[#F3F4F6] text-[#6B7280] text-[11px] uppercase tracking-wider">
                    <th className="py-2.5 px-3 rounded-l-xl">Tanggal</th>
                    <th className="py-2.5 px-3">Rekening</th>
                    <th className="py-2.5 px-3">Kategori</th>
                    <th className="py-2.5 px-3">Keterangan / Uraian Mutasi</th>
                    <th className="py-2.5 px-3 text-right">Nominal</th>
                    <th className="py-2.5 px-3 text-right rounded-r-xl">Aksi</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB]">
                  {loading ? (
                    <tr>
                      <td colSpan={6} className="py-8 text-center text-xs text-[#6B7280]">
                        Memuat transaksi kas...
                      </td>
                    </tr>
                  ) : filteredTxs.length === 0 ? (
                    <tr>
                      <td colSpan={6} className="py-8 text-center text-xs text-[#6B7280]">
                        Tidak ada transaksi yang cocok dengan filter.
                      </td>
                    </tr>
                  ) : (
                    filteredTxs.slice(0, 60).map((t) => {
                      const isIn = t.type === "in" || t.type === "income" || t.tipe === "MASUK";
                      return (
                        <tr key={t.id} className="hover:bg-[#F8F9FA]">
                          <td className="py-3 px-3 num-mono text-xs text-[#6B7280] dark:text-slate-400">
                            {fmtDateIndo(t.tanggal || t.date || "-")}
                          </td>
                          <td className="py-3 px-3 whitespace-nowrap text-xs font-semibold text-[#111827]">
                            <div className="flex items-center gap-2">
                              <BankLogoBadge bank={t.rekening || "Kas Tunai"} size={32} />
                              <span>{t.rekening || "-"}</span>
                            </div>
                          </td>
                          <td className="py-3 px-3">
                            <span className="px-2.5 py-0.5 rounded-full bg-[#F3F4F6] text-[#111827] text-[11px] font-semibold whitespace-nowrap">
                              {t.kategori || t.category || "-"}
                            </span>
                          </td>
                          <td className="py-3 px-3 text-[#111827] max-w-md break-words">
                            {t.description || t.keterangan || "-"}
                          </td>
                          <td
                            className={`py-3 px-3 text-right num-mono font-bold whitespace-nowrap ${
                              isIn ? "text-emerald-600" : "text-[#8E0E24]"
                            }`}
                          >
                            <span className="inline-flex items-center gap-1">
                              {isIn ? <ArrowDownLeft size={13} /> : <ArrowUpRight size={13} />}
                              {isIn ? "+" : "-"} {fmtRp(t.nominal ?? t.amount ?? 0)}
                            </span>
                          </td>
                          <td className="py-3 px-3 text-right whitespace-nowrap">
                            {(() => {
                              const baseCount = Array.isArray(t.attachments) ? t.attachments.length : 0;
                              const legacyExtra = (t.buktiKasId || t.buktiTransferUrl) && !(Array.isArray(t.attachments) && t.attachments.some((a) => a.buktiKasId === t.buktiKasId)) ? 1 : 0;
                              const docCount = baseCount + legacyExtra;
                              return (
                                <button
                                  type="button"
                                  onClick={() => openAttachmentsModal(t)}
                                  title="Lihat / Upload Dokumen & Bukti"
                                  className={`inline-flex items-center gap-1 px-2 py-1 rounded-lg text-[11px] font-bold cursor-pointer mr-1 ${
                                    docCount > 0
                                      ? "bg-[#ECFDF3] text-[#0C844B] hover:bg-[#D1FAE5]"
                                      : "bg-[#F3F4F6] text-[#6B7280] hover:text-[#111827] hover:bg-[#E5E7EB]"
                                  }`}
                                >
                                  <Paperclip size={12} />
                                  <span>{docCount > 0 ? docCount : "+"}</span>
                                </button>
                              );
                            })()}
                            <button
                              type="button"
                              onClick={() => openEditKasModal(t)}
                              title="Edit transaksi kas"
                              className="p-1.5 rounded-lg text-[#6B7280] hover:text-[#111827] hover:bg-[#F3F4F6] cursor-pointer mr-1"
                            >
                              <Pencil size={13} />
                            </button>
                            <button
                              type="button"
                              onClick={() => handleDeleteTx(t)}
                              title="Void / Balikkan transaksi kas"
                              className="p-1.5 rounded-lg text-[#6B7280] hover:text-[#8E0E24] hover:bg-[#FDF2F4] cursor-pointer"
                            >
                              <Trash2 size={13} />
                            </button>
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* SUB-TAB 2: PIUTANG CUSTOMER TERPADU */}
      {subTab === "PIUTANG" && (
        <div className="space-y-4">
          {/* 3 Kartu KPI Ringkasan Piutang */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
            <div className="bento-card p-4 border-l-4 border-l-[#8E0E24]">
              <div className="text-[11px] font-bold uppercase tracking-wider text-[#6B7280]">
                Total Piutang Aktif (Belum Lunas)
              </div>
              <div className="text-2xl font-extrabold text-[#111827] num-mono mt-1">
                {fmtRp(piutangKpis.totalAktif)}
              </div>
              <div className="text-xs text-[#6B7280] mt-1">
                {piutangKpis.aktifCount} tagihan menunggu pelunasan
              </div>
            </div>
            <div className="bento-card p-4 border-l-4 border-l-rose-600 bg-rose-50/30 dark:bg-rose-950/30 dark:border-white/10 dark:border-l-rose-500">
              <div className="text-[11px] font-bold uppercase tracking-wider text-rose-700 dark:text-rose-300">
                Piutang Jatuh Tempo
              </div>
              <div className="text-2xl font-extrabold text-rose-700 dark:text-rose-300 num-mono mt-1">
                {fmtRp(piutangKpis.totalJatuhTempo)}
              </div>
              <div className="text-xs text-rose-700/80 dark:text-rose-200/80 mt-1">
                {piutangKpis.jatuhTempoCount} tagihan melewati jatuh tempo
              </div>
            </div>
            <div className="bento-card p-4 border-l-4 border-l-emerald-600 bg-emerald-50/30 dark:bg-emerald-950/30 dark:border-white/10 dark:border-l-emerald-500">
              <div className="text-[11px] font-bold uppercase tracking-wider text-emerald-700 dark:text-emerald-300">
                Total Piutang Lunas (Sesuai Periode Filter)
              </div>
              <div className="text-2xl font-extrabold text-emerald-700 dark:text-emerald-300 num-mono mt-1">
                {fmtRp(piutangKpis.totalLunas)}
              </div>
              <div className="text-xs text-emerald-700/80 dark:text-emerald-200/80 mt-1">
                {piutangKpis.lunasCount} tagihan selesai dibayar
              </div>
            </div>
          </div>

          <div className="bento-card p-5 space-y-4">
            {/* Header Sejajar Kiri-Kanan (Anti-Terpotong) */}
            <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-3">
              <div className="min-w-0 flex-1">
                <h3 className="text-base font-extrabold text-[#111827] dark:text-slate-100">Piutang &amp; Tagihan</h3>
                <p className="text-xs text-[#6B7280] dark:text-slate-400 mt-0.5 whitespace-normal break-words">
                  Rekap otomatis piutang invoice customer &amp; piutang awal/lainnya
                </p>
              </div>
              <div className="flex flex-wrap sm:flex-nowrap items-center gap-2 shrink-0 max-sm:w-full">
                <button
                  type="button"
                  onClick={() => {
                    setManualHpForm({
                      tipe: "PIUTANG",
                      pihak: "",
                      nomorRef: "",
                      total: "",
                      tanggal: new Date().toISOString().slice(0, 10),
                      jatuhTempo: "",
                      keterangan: "Piutang saldo awal / luar tanpa potong stok",
                    });
                    setIsManualHpOpen(true);
                  }}
                  className="btn-secondary text-xs max-sm:flex-1 justify-center"
                >
                  <Plus size={14} /> Input Piutang Awal
                </button>
                <button
                  type="button"
                  disabled={activePiutangItems.length === 0}
                  onClick={() => openPayPiutangModal(null)}
                  className="btn-brand text-xs disabled:opacity-50 max-sm:flex-1 justify-center"
                >
                  <Plus size={14} /> Catat Pelunasan
                </button>
              </div>
            </div>

            {/* 1 Baris Toolbar Filter Terpadu (Kiri Status Pill #8E0E24, Kanan Sumber + Periode + Cari) */}
            <div className="space-y-2.5 pt-3 border-t border-[#E5E7EB] dark:border-white/10">
              <div className="flex flex-col xl:flex-row xl:items-center justify-between gap-2.5">
                <div className="flex flex-wrap items-center gap-1.5 min-w-0">
                  {[
                    { id: "AKTIF", label: "Masih Aktif" },
                    { id: "JATUH_TEMPO", label: "Jatuh Tempo" },
                    { id: "LUNAS", label: "Sudah Lunas" },
                    { id: "SEMUA", label: "Semua" },
                  ].map((st) => (
                    <button
                      key={st.id}
                      type="button"
                      onClick={() => setPiutangStatusFilter(st.id)}
                      className={`px-3 py-1.5 rounded-full text-xs font-bold whitespace-nowrap cursor-pointer transition-colors ${
                        piutangStatusFilter === st.id
                          ? "bg-[#8E0E24] text-white shadow-xs"
                          : "bg-[#F3F4F6] text-[#4B5563] hover:bg-[#E5E7EB] hover:text-[#111827] dark:bg-[#1A202E] dark:text-slate-300 dark:hover:bg-[#1E2536] dark:hover:text-white"
                      }`}
                    >
                      {st.label}
                    </button>
                  ))}
                </div>

                <div className="flex flex-wrap sm:flex-nowrap items-center gap-2 min-w-0">
                  <select
                    aria-label="Filter Sumber Piutang"
                    value={piutangSourceFilter}
                    onChange={(e) => setPiutangSourceFilter(e.target.value)}
                    className="h-10 rounded-xl bg-white dark:bg-[#131722] border border-gray-200 dark:border-white/10 px-3 text-xs font-medium text-gray-900 dark:text-slate-100 focus:border-[#8E0E24] focus:outline-none w-full sm:w-auto sm:min-w-[168px] cursor-pointer transition-colors"
                  >
                    <option value="SEMUA" className="bg-white text-gray-900 dark:bg-[#131722] dark:text-slate-100">Sumber: Semua</option>
                    <option value="INVOICE" className="bg-white text-gray-900 dark:bg-[#131722] dark:text-slate-100">Invoice Customer</option>
                    <option value="MANUAL" className="bg-white text-gray-900 dark:bg-[#131722] dark:text-slate-100">Piutang Awal / Luar</option>
                  </select>
                  <select
                    aria-label="Filter Periode Piutang"
                    value={piutangPeriodFilter}
                    onChange={(e) => setPiutangPeriodFilter(e.target.value)}
                    className="h-10 rounded-xl bg-white dark:bg-[#131722] border border-gray-200 dark:border-white/10 px-3 text-xs font-medium text-gray-900 dark:text-slate-100 focus:border-[#8E0E24] focus:outline-none w-full sm:w-auto sm:min-w-[155px] cursor-pointer transition-colors"
                  >
                    <option value="ALL" className="bg-white text-gray-900 dark:bg-[#131722] dark:text-slate-100">Periode: Semua</option>
                    <option value="TODAY" className="bg-white text-gray-900 dark:bg-[#131722] dark:text-slate-100">Hari Ini</option>
                    <option value="WEEK" className="bg-white text-gray-900 dark:bg-[#131722] dark:text-slate-100">Minggu Ini</option>
                    <option value="MONTH" className="bg-white text-gray-900 dark:bg-[#131722] dark:text-slate-100">Bulan Ini</option>
                    <option value="CUSTOM" className="bg-white text-gray-900 dark:bg-[#131722] dark:text-slate-100">Pilih Tanggal</option>
                  </select>
                  <SearchInput
                    value={piutangSearch}
                    onChange={(e) => setPiutangSearch(e.target.value)}
                    placeholder="Cari customer / no. invoice..."
                    className="w-full sm:w-56 xl:w-64"
                  />
                </div>
              </div>

              {piutangPeriodFilter === "CUSTOM" && (
                <div className="flex flex-wrap items-center justify-end gap-2 pt-1">
                  <IndoDateInput
                    className="w-[156px]"
                    value={piutangDateFrom}
                    onChange={(iso) => setPiutangDateFrom(iso)}
                    ariaLabel="Dari Tanggal"
                  />
                  <span className="text-xs text-[#6B7280] dark:text-slate-400">s/d</span>
                  <IndoDateInput
                    align="right"
                    className="w-[156px]"
                    value={piutangDateTo}
                    onChange={(iso) => setPiutangDateTo(iso)}
                    ariaLabel="Sampai Tanggal"
                  />
                </div>
              )}
            </div>

            <div className="overflow-x-auto">
              <table className="w-full text-left text-[13px]">
                <thead>
                  <tr className="bg-[#F3F4F6] text-[#6B7280] text-[11px] uppercase tracking-wider">
                    <th className="py-2.5 px-3 rounded-l-xl">Nama Customer / Debitur</th>
                    <th className="py-2.5 px-3">Sumber &amp; No. Referensi</th>
                    <th className="py-2.5 px-3">Tanggal &amp; Jatuh Tempo</th>
                    <th className="py-2.5 px-3 text-right">Total Tagihan</th>
                    <th className="py-2.5 px-3 text-right">Sudah Dibayar</th>
                    <th className="py-2.5 px-3 text-right">Sisa Piutang</th>
                    <th className="py-2.5 px-3">Status</th>
                    <th className="py-2.5 px-3 text-right rounded-r-xl">Aksi</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB]">
                  {filteredPiutangRows.length === 0 ? (
                    <tr>
                      <td colSpan={8} className="py-8 text-center text-xs text-[#6B7280]">
                        Tidak ada data piutang untuk filter sumber, status &amp; periode terpilih.
                      </td>
                    </tr>
                  ) : (
                    filteredPiutangRows.map((p) => (
                      <tr key={`${p.source}-${p.id}`} className="hover:bg-[#F8F9FA]">
                        <td className="py-3 px-3">
                          <div className="font-bold text-[#111827]">{p.pihak || "-"}</div>
                          <div className="flex flex-wrap items-center gap-1.5 mt-0.5">
                            <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold bg-[#F3F4F6] text-[#374151]">
                              {p.skemaBayar || (p.source === "invoice" ? "Invoice Customer" : "Piutang Awal / Luar")}
                            </span>
                            {p.keterangan && (
                              <span className="text-[11px] text-[#6B7280] truncate max-w-[200px]" title={p.keterangan}>
                                {p.keterangan}
                              </span>
                            )}
                          </div>
                        </td>
                        <td className="py-3 px-3 text-xs">
                          <div className="text-[10px] font-bold uppercase tracking-wider text-[#6B7280]">
                            {p.source === "invoice" ? "Invoice Customer" : "Piutang Awal / Luar"}
                          </div>
                          {p.source === "invoice" && onOpenInvoice ? (
                            <button
                              type="button"
                              onClick={() => onOpenInvoice(p)}
                              title="Buka Detail Invoice di Penjualan"
                              className="inline-flex items-center gap-1 num-mono font-bold text-[#8E0E24] hover:underline cursor-pointer mt-0.5"
                            >
                              <span>{p.nomorRef || p.id}</span>
                              <ArrowUpRight size={12} />
                            </button>
                          ) : (
                            <div className="num-mono font-semibold text-[#111827] mt-0.5">
                              {p.nomorRef || p.id}
                            </div>
                          )}
                        </td>
                        <td className="py-3 px-3 text-xs num-mono">
                          <div className="text-[#111827] dark:text-slate-100">{p.tanggal ? fmtDateIndo(p.tanggal) : "-"}</div>
                          <div className={`text-[11px] ${p.isOverdue ? "text-rose-700 dark:text-rose-300 font-bold" : "text-[#6B7280] dark:text-slate-400"}`}>
                            JT: {p.jatuhTempo ? fmtDateIndo(p.jatuhTempo) : "-"}
                          </div>
                        </td>
                        <td className="py-3 px-3 text-right num-mono">{fmtRp(p.total)}</td>
                        <td className="py-3 px-3 text-right num-mono text-emerald-700">{fmtRp(p.sudahBayar)}</td>
                        <td className={`py-3 px-3 text-right num-mono font-bold ${p.isLunas ? "text-emerald-700" : "text-[#8E0E24]"}`}>
                          {fmtRp(p.sisa)}
                        </td>
                        <td className="py-3 px-3">
                          <span
                            className={`px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap ${
                              p.isLunas
                                ? "bg-emerald-50 text-emerald-700 border border-emerald-200"
                                : p.isOverdue
                                  ? "bg-rose-50 text-rose-700 border border-rose-200"
                                  : "bg-amber-50 text-amber-700 border border-amber-200"
                            }`}
                          >
                            {p.statusLabel}
                          </span>
                        </td>
                        <td className="py-3 px-3 text-right whitespace-nowrap space-x-1.5">
                          {p.isLunas ? (
                            <div className="inline-flex items-center gap-1.5">
                              <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-emerald-50 text-emerald-700 border border-emerald-200 text-xs font-bold">
                                <CheckCircle2 size={12} /> Lunas
                              </span>
                              <button
                                type="button"
                                onClick={() => setDetailHpItem(p)}
                                className="btn-secondary py-1 px-2.5 text-xs"
                              >
                                <History size={12} /> Detail Riwayat
                              </button>
                            </div>
                          ) : (
                            <div className="inline-flex items-center gap-1.5">
                              <button
                                type="button"
                                onClick={() => openPayPiutangModal(p)}
                                className="btn-brand py-1 px-3 text-xs"
                              >
                                Catat Bayar / Pelunasan
                              </button>
                              <button
                                type="button"
                                onClick={() => setDetailHpItem(p)}
                                title="Lihat detail riwayat"
                                className="p-1.5 rounded-lg border border-[#E5E7EB] text-[#6B7280] hover:text-[#111827] hover:bg-[#F3F4F6] cursor-pointer"
                              >
                                <Eye size={13} />
                              </button>
                            </div>
                          )}
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* SUB-TAB 3: HUTANG SUPPLIER */}
      {subTab === "HUTANG" && (
        <div className="space-y-4">
          {/* 3 Kartu KPI Ringkasan Hutang Supplier */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
            <div className="bento-card p-4 border-l-4 border-l-[#8E0E24]">
              <div className="text-[11px] font-bold uppercase tracking-wider text-[#6B7280]">
                Total Hutang Aktif (Belum Lunas)
              </div>
              <div className="text-2xl font-extrabold text-[#111827] num-mono mt-1">
                {fmtRp(hutangKpis.totalAktif)}
              </div>
              <div className="text-xs text-[#6B7280] mt-1">
                {hutangKpis.aktifCount} tagihan menunggu pelunasan / faktur
              </div>
            </div>
            <div className="bento-card p-4 border-l-4 border-l-rose-600 bg-rose-50/30">
              <div className="text-[11px] font-bold uppercase tracking-wider text-rose-700">
                Hutang Jatuh Tempo
              </div>
              <div className="text-2xl font-extrabold text-rose-700 num-mono mt-1">
                {fmtRp(hutangKpis.totalJatuhTempo)}
              </div>
              <div className="text-xs text-rose-700/80 mt-1">
                {hutangKpis.jatuhTempoCount} tagihan melewati jatuh tempo
              </div>
            </div>
            <div className="bento-card p-4 border-l-4 border-l-emerald-600 bg-emerald-50/30">
              <div className="text-[11px] font-bold uppercase tracking-wider text-emerald-700">
                Riwayat Pembelian Lunas
              </div>
              <div className="text-2xl font-extrabold text-emerald-700 num-mono mt-1">
                {fmtRp(hutangKpis.totalLunas)}
              </div>
              <div className="text-xs text-emerald-700/80 mt-1">
                {hutangKpis.lunasCount} transaksi selesai dibayar (Sisa Rp 0)
              </div>
            </div>
          </div>

          <div className="bento-card p-5 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <h3 className="text-base font-extrabold text-[#111827]">Hutang Supplier &amp; 3-Way Matching</h3>
                <p className="text-xs text-[#6B7280]">
                  Pencocokan penerimaan barang (2150 GRNI) dengan tagihan resmi supplier (2100 Hutang Usaha). Pembelian Cash/Prepaid otomatis masuk Riwayat Lunas.
                </p>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={() => {
                    setManualHpForm({
                      tipe: "HUTANG",
                      pihak: "",
                      nomorRef: "",
                      total: "",
                      tanggal: new Date().toISOString().slice(0, 10),
                      jatuhTempo: "",
                      keterangan: "",
                    });
                    setIsManualHpOpen(true);
                  }}
                  className="btn-brand"
                >
                  <Plus size={14} /> Input Hutang
                </button>
                <button type="button" onClick={() => setIsGrniOpen(true)} className="btn-secondary">
                  <Plus size={14} /> Terima Barang (GRNI)
                </button>
              </div>
            </div>

            {/* Filter Status & Pencarian Hutang Supplier */}
            <div className="flex flex-wrap items-center justify-between gap-2.5 pt-2 border-t border-[#E5E7EB]">
              <div className="flex flex-wrap items-center gap-1.5">
                {[
                  { id: "AKTIF", label: `Hutang Aktif (Sisa > Rp 0) (${hutangKpis.aktifCount})` },
                  { id: "JATUH_TEMPO", label: `Jatuh Tempo (${hutangKpis.jatuhTempoCount})` },
                  { id: "LUNAS", label: `Riwayat Lunas (Sisa = Rp 0) (${hutangKpis.lunasCount})` },
                  { id: "SEMUA", label: `Semua (${normalizedHutang.length})` },
                ].map((st) => (
                  <button
                    key={st.id}
                    type="button"
                    onClick={() => setHutangStatusFilter(st.id)}
                    className={`px-3 py-1.5 rounded-full text-xs font-bold whitespace-nowrap cursor-pointer transition-colors ${
                      hutangStatusFilter === st.id
                        ? "bg-[#8E0E24] text-white"
                        : "bg-[#F3F4F6] text-[#6B7280] hover:text-[#111827]"
                    }`}
                  >
                    {st.label}
                  </button>
                ))}
              </div>
              <SearchInput
                value={hutangSearch}
                onChange={(e) => setHutangSearch(e.target.value)}
                placeholder="Cari supplier, no. PO, atau ref tagihan..."
                className="w-full sm:w-72"
              />
            </div>

            <div className="overflow-x-auto">
              <table className="w-full text-left text-[13px]">
                <thead>
                  <tr className="bg-[#F3F4F6] text-[#6B7280] text-[11px] uppercase tracking-wider">
                    <th className="py-2.5 px-3 rounded-l-xl">Supplier</th>
                    <th className="py-2.5 px-3">Status</th>
                    <th className="py-2.5 px-3 text-right">Total</th>
                    <th className="py-2.5 px-3 text-right">Sisa</th>
                    <th className="py-2.5 px-3 text-right rounded-r-xl">Aksi</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB]">
                  {filteredHutangRows.length === 0 ? (
                    <tr>
                      <td colSpan={5} className="py-8 text-center text-xs text-[#6B7280]">
                        <div className="space-y-2">
                          <p>
                            {hutangStatusFilter === "AKTIF" && normalizedHutang.length > 0
                              ? "Tidak ada hutang supplier yang masih aktif (Sisa > Rp 0)."
                              : hutangStatusFilter === "JATUH_TEMPO"
                                ? "Tidak ada hutang supplier yang melewati jatuh tempo."
                                : hutangStatusFilter === "LUNAS"
                                  ? "Belum ada riwayat pembelian supplier lunas."
                                  : "Belum ada data hutang supplier."}
                          </p>
                          {hutangStatusFilter === "AKTIF" && hutangKpis.lunasCount > 0 && (
                            <button
                              type="button"
                              onClick={() => setHutangStatusFilter("LUNAS")}
                              className="btn-secondary py-1 px-3 text-xs"
                            >
                              Lihat {hutangKpis.lunasCount} Riwayat Lunas
                            </button>
                          )}
                        </div>
                      </td>
                    </tr>
                  ) : (
                    filteredHutangRows.map((h) => {
                      const sisaH = h.sisa;
                      const isHutangLunas = h.isLunas;
                      return (
                        <tr key={h.id} className="hover:bg-[#F8F9FA]">
                          <td className="py-3 px-3">
                            <div className="font-bold text-[#111827]">{h.pihak || h.supplier || "-"}</div>
                            {(h.nomorRef || h.noPo || h.jatuhTempo) && (
                              <div className="text-[11px] text-[#6B7280] mt-0.5">
                                {[h.nomorRef || h.noPo, h.jatuhTempo ? `JT ${fmtDateIndo(h.jatuhTempo)}` : ""].filter(Boolean).join(" · ")}
                              </div>
                            )}
                          </td>
                          <td className="py-3 px-3">
                            <span
                              className={`px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap ${
                                isHutangLunas
                                  ? "bg-emerald-50 text-emerald-700 border border-emerald-200"
                                  : h.isOverdue
                                    ? "bg-rose-50 text-rose-700 border border-rose-200"
                                    : "bg-[#F3F4F6] text-[#374151]"
                              }`}
                            >
                              {isHutangLunas ? (String(h.status || "").startsWith("Done") ? h.status : "Lunas") : h.status || "Belum Lunas"}
                            </span>
                          </td>
                          <td className="py-3 px-3 text-right num-mono">{fmtRp(h.total || h.nominal || 0)}</td>
                          <td className={`py-3 px-3 text-right num-mono font-bold ${isHutangLunas ? "text-emerald-700" : "text-[#8E0E24]"}`}>
                            {fmtRp(sisaH)}
                          </td>
                          <td className="py-3 px-3 text-right whitespace-nowrap space-x-1.5">
                            {isHutangLunas ? (
                              <div className="inline-flex items-center gap-1.5">
                                <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-emerald-50 text-emerald-700 border border-emerald-200 text-xs font-bold">
                                  <CheckCircle2 size={12} /> Lunas
                                </span>
                                <button
                                  type="button"
                                  onClick={() => openDetailHpModal({ ...h, tipe: "HUTANG", isLunas: true, sisa: sisaH, total: Number(h.total || h.nominal || 0), sudahBayar: Number(h.sudahBayar || 0) })}
                                  className="btn-secondary py-1 px-2.5 text-xs"
                                >
                                  <Eye size={12} /> Detail &amp; Nota
                                </button>
                              </div>
                            ) : (
                              <div className="inline-flex items-center gap-1.5">
                                <button
                                  type="button"
                                  onClick={() => openDetailHpModal({ ...h, tipe: "HUTANG", isLunas: false, sisa: sisaH, total: Number(h.total || h.nominal || 0), sudahBayar: Number(h.sudahBayar || 0) })}
                                  className="btn-secondary py-1 px-2.5 text-xs"
                                >
                                  <Eye size={12} /> Detail &amp; Nota
                                </button>
                                <button
                                  type="button"
                                  onClick={() => {
                                    setMatchTarget(h);
                                    setMatchForm({
                                      nomorInvoiceSupplier: h.noFakturSupplier || "",
                                      totalTagihan: Number(sisaH || h.total || 0),
                                      qtyTagihan: Number(h.qtyTerima || 0),
                                    });
                                  }}
                                  className="btn-secondary py-1 px-3 text-xs"
                                >
                                  Cocokkan Tagihan
                                </button>
                                <button
                                  type="button"
                                  onClick={() => handleBayarHutang(h)}
                                  className="btn-brand py-1 px-3 text-xs"
                                >
                                  Bayar Lunas
                                </button>
                              </div>
                            )}
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* SUB-TAB 3: JURNAL & TUTUP BUKU */}
      {subTab === "JURNAL" && (
        <div className="space-y-4">
          <div className="bento-card p-5 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <h3 className="text-base font-extrabold text-[#111827] flex items-center gap-2">
                  <Lock size={16} className="text-[#8E0E24]" /> Kunci Periode Akuntansi
                </h3>
                <p className="text-xs text-[#6B7280]">
                  Mencegah perubahan transaksi atau pembayaran pada periode yang sudah tutup buku (khusus Owner)
                </p>
              </div>
              {userRole === "Owner" && (
                <button type="button" onClick={() => setIsKunciOpen(true)} className="btn-brand">
                  <Lock size={14} /> Kunci Periode Baru
                </button>
              )}
            </div>
            <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
              {kunciList.length === 0 ? (
                <div className="text-xs text-[#6B7280] col-span-3">Belum ada periode terkunci.</div>
              ) : (
                kunciList.map((k) => (
                  <div
                    key={k.id}
                    className="p-3.5 rounded-[16px] bg-[#F8F9FA] border border-[#E5E7EB] flex items-center justify-between gap-2"
                  >
                    <div>
                      <div className="text-xs font-bold text-[#111827]">{k.label || "Periode"}</div>
                      <div className="text-[11px] num-mono text-[#6B7280]">
                        {k.dari} s/d {k.sampai}
                      </div>
                    </div>
                    {userRole === "Owner" && (
                      <button
                        type="button"
                        onClick={() => handleToggleKunci(k)}
                        className="btn-secondary py-1 px-2.5 text-xs"
                      >
                        {k.locked === false ? <Lock size={12} /> : <Unlock size={12} />}
                        {k.locked === false ? "Kunci" : "Buka"}
                      </button>
                    )}
                  </div>
                ))
              )}
            </div>
          </div>

          <div className="bento-card p-5 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <h3 className="text-base font-extrabold text-[#111827] flex items-center gap-2">
                <BookOpen size={16} /> Buku Jurnal Umum
              </h3>
              <button type="button" onClick={() => setIsJurnalOpen(true)} className="btn-secondary">
                <Plus size={14} /> Jurnal Penyesuaian Manual
              </button>
            </div>
            <div className="overflow-x-auto">
              <table className="w-full text-left text-[13px]">
                <thead>
                  <tr className="bg-[#F3F4F6] text-[#6B7280] text-[11px] uppercase tracking-wider">
                    <th className="py-2.5 px-3 rounded-l-xl">Tanggal</th>
                    <th className="py-2.5 px-3">Keterangan</th>
                    <th className="py-2.5 px-3">Akun Debit</th>
                    <th className="py-2.5 px-3">Akun Kredit</th>
                    <th className="py-2.5 px-3 text-right rounded-r-xl">Nominal</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB]">
                  {jurnalList.slice(0, 60).map((j) => (
                    <tr key={j.id} className="hover:bg-[#F8F9FA]">
                      <td className="py-2.5 px-3 num-mono text-xs text-[#6B7280]">
                        {String(j.tanggal || "-").slice(0, 10)}
                      </td>
                      <td className="py-2.5 px-3 text-[#111827]">{j.keterangan || "-"}</td>
                      <td className="py-2.5 px-3 whitespace-nowrap font-semibold text-emerald-700 text-xs">
                        {j.debitAkun || j.debit_akun || "-"}
                      </td>
                      <td className="py-2.5 px-3 whitespace-nowrap font-semibold text-[#8E0E24] text-xs">
                        {j.kreditAkun || j.kredit_akun || "-"}
                      </td>
                      <td className="py-2.5 px-3 text-right num-mono font-bold text-[#111827]">
                        {fmtRp(j.nominal || 0)}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* SUB-TAB 4: GAJI KARYAWAN (TANPA BPJS) */}
      {subTab === "GAJI" && (
        <div className="bento-card p-5 space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h3 className="text-base font-extrabold text-[#111827] flex items-center gap-2">
                <Users size={16} /> Gaji Karyawan
              </h3>
              <p className="text-xs text-[#6B7280]">
                Master data karyawan, perhitungan gaji bersih + lembur, dan cetak slip gaji
              </p>
            </div>
            <div className="flex items-center gap-2 flex-wrap">
              <button
                type="button"
                disabled={woPayrollLoading}
                onClick={handleTarikRekapWo}
                className="btn-secondary text-xs"
              >
                {woPayrollLoading ? "Menarik WO..." : "Tarik Rekap WO"}
              </button>
              <button type="button" onClick={() => setIsGajiOpen(true)} className="btn-brand">
                <Plus size={14} /> Tambah Slip Gaji
              </button>
            </div>
          </div>

          {woPayrollRows.length > 0 && (
            <div className="mb-4 p-3.5 rounded-xl bg-[#F5F6F8] border border-[#E5E7EB] space-y-2">
              <div className="flex items-center justify-between gap-2">
                <span className="text-xs font-extrabold text-[#111827]">
                  Rekap Output Produksi WO Bulan Ini ({woPayrollRows.length} operator)
                </span>
                <button type="button" onClick={() => setWoPayrollRows([])} className="text-[11px] font-semibold text-[#6B7280] hover:text-[#111827] cursor-pointer">
                  Tutup
                </button>
              </div>
              <div className="divide-y divide-[#E5E7EB]">
                {woPayrollRows.map((op) => (
                  <div key={op.nama} className="py-2 flex items-center justify-between gap-2 text-xs">
                    <div>
                      <span className="font-bold text-[#111827]">{op.nama}</span>
                      <span className="ml-2 text-[11px] text-[#6B7280] tabular-nums">
                        {op.batchCount} batch · Jadi {Number(op.qtyJadi || 0).toLocaleString("id-ID")} pcs · Reject {op.rejectPct}%
                      </span>
                    </div>
                    <div className="flex items-center gap-2">
                      <span className="font-extrabold text-[#0C844B] tabular-nums">
                        Est. Borongan Rp {Number(op.estimasiUpahBorongan || 0).toLocaleString("id-ID")}
                      </span>
                      <button
                        type="button"
                        onClick={() => {
                          setGajiForm((prev) => ({
                            ...prev,
                            nama: op.nama,
                            jabatan: op.jabatan || "Operator Sablon",
                            lembur: String(op.estimasiUpahBorongan || 0),
                          }));
                          setIsGajiOpen(true);
                        }}
                        className="px-2.5 py-1 rounded-lg bg-[#8E0E24] text-white text-[10.5px] font-bold cursor-pointer"
                      >
                        Isi ke Slip
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          )}

          <div className="overflow-x-auto">
            <table className="w-full text-left text-[13px]">
              <thead>
                <tr className="bg-[#F3F4F6] text-[#6B7280] text-[11px] uppercase tracking-wider">
                  <th className="py-2.5 px-3 rounded-l-xl">Nama Karyawan</th>
                  <th className="py-2.5 px-3">Jabatan</th>
                  <th className="py-2.5 px-3">Periode</th>
                  <th className="py-2.5 px-3 text-right">Gaji Bersih</th>
                  <th className="py-2.5 px-3">Status</th>
                  <th className="py-2.5 px-3 text-right rounded-r-xl">Aksi</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#E5E7EB]">
                {gajiList.length === 0 ? (
                  <tr>
                    <td colSpan={6} className="py-8 text-center text-xs text-[#6B7280]">
                      Belum ada data slip gaji karyawan.
                    </td>
                  </tr>
                ) : (
                  gajiList.map((g) => (
                    <tr key={g.id} className="hover:bg-[#F8F9FA]">
                      <td className="py-3 px-3 font-bold text-[#111827]">{g.nama}</td>
                      <td className="py-3 px-3 text-xs text-[#6B7280]">{g.jabatan || "Operator Sablon"}</td>
                      <td className="py-3 px-3 num-mono text-xs">{g.periode}</td>
                      <td className="py-3 px-3 text-right num-mono font-bold text-[#111827]">
                        {fmtRp(g.totalBersih || g.total_bersih || 0)}
                      </td>
                      <td className="py-3 px-3">
                        <span
                          className={`px-2.5 py-0.5 rounded-full text-xs font-semibold whitespace-nowrap ${
                            g.status === "Lunas"
                              ? "bg-emerald-50 text-emerald-700"
                              : "bg-amber-50 text-amber-700"
                          }`}
                        >
                          {g.status || "Belum Dibayar"}
                        </span>
                      </td>
                      <td className="py-3 px-3 text-right whitespace-nowrap space-x-1.5">
                        <button
                          type="button"
                          onClick={() => setSlipTarget(g)}
                          className="btn-secondary py-1 px-2.5 text-xs"
                        >
                          <Printer size={12} /> Cetak Slip
                        </button>
                        {g.status !== "Lunas" && (
                          <button
                            type="button"
                            onClick={() => handleBayarGaji(g)}
                            className="btn-brand py-1 px-2.5 text-xs"
                          >
                            Tandai Lunas
                          </button>
                        )}
                      </td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {/* SLIDE-OVER DRAWER: REKONSILIASI BANK (CSV + UPLOAD BANYAK STRUK) */}
      <SlideOverDrawer
        open={isRekonOpen}
        onClose={() => setIsRekonOpen(false)}
        title="Rekonsiliasi Bank & Upload Banyak Struk"
        subtitle="Pilih impor CSV/Excel mutasi bank atau upload banyak foto/PDF bukti transfer sekaligus."
        widthClass="max-w-5xl"
      >
        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            onClick={() => { setMutasiMode("CSV"); setMutasiMsg(""); }}
            className={`px-3.5 py-2 rounded-full text-xs font-semibold inline-flex items-center gap-1.5 cursor-pointer ${
              mutasiMode === "CSV" ? "bg-[#111827] text-white" : "bg-[#F3F4F6] text-[#6B7280]"
            }`}
          >
            <FileSpreadsheet size={14} /> Impor CSV / Excel
          </button>
          <button
            type="button"
            onClick={() => { setMutasiMode("STRUK"); setMutasiMsg(""); }}
            className={`px-3.5 py-2 rounded-full text-xs font-semibold inline-flex items-center gap-1.5 cursor-pointer ${
              mutasiMode === "STRUK" ? "bg-[#8E0E24] text-white" : "bg-[#F3F4F6] text-[#6B7280]"
            }`}
          >
            <ImageIcon size={14} /> Upload Banyak Struk / Bukti ({stagedStruk.length})
          </button>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
          <select
            className="bento-input"
            value={mutasiRekening}
            onChange={(e) => setMutasiRekening(e.target.value)}
          >
            {activeRekeningList.length === 0 ? (
              <option value="">Belum ada rekening (tambah di Pengaturan)</option>
            ) : (
              activeRekeningList.map((r) => (
                <option key={r.id} value={r.label}>{r.label}</option>
              ))
            )}
          </select>

          {mutasiMode === "CSV" ? (
            <div className="flex flex-wrap items-center gap-2">
              <input type="file" accept=".csv,.xlsx,.xls" onChange={handleParseMutasi} className="bento-input flex-1 min-w-[200px]" />
            </div>
          ) : (
            <label className="bento-input flex items-center justify-between gap-2 cursor-pointer border-dashed">
              <span className="inline-flex items-center gap-2 text-xs font-semibold text-[#111827]">
                <Upload size={14} className="text-[#8E0E24]" /> Pilih banyak foto struk / PDF sekaligus
              </span>
              <input
                type="file"
                multiple
                accept="image/*,application/pdf"
                onChange={handleUploadBatchStruk}
                className="hidden"
              />
            </label>
          )}
        </div>

        {mutasiMsg && (
          <div className="text-xs font-semibold bg-[#ECFDF3] text-[#0C844B] border border-[#A7F3D0] px-3 py-2 rounded-xl">
            {mutasiMsg}
          </div>
        )}

        {mutasiMode === "CSV" && stagedMutasi.length > 0 && (
          <div className="space-y-4">
            <div className="flex flex-wrap items-center gap-2">
              <span className="px-3 py-1 rounded-full text-xs font-bold bg-[#ECFDF3] text-[#0C844B]">
                Valid Siap Simpan: {stagedMutasi.filter((x) => !x.skip).length}
              </span>
              <span className="px-3 py-1 rounded-full text-xs font-bold bg-[#FDF2F4] text-[#8E0E24] border border-[#F5C2C7]">
                Potensi Dobel: {stagedMutasi.filter((x) => x.isDuplicate).length}
              </span>
              <span className="px-3 py-1 rounded-full text-xs font-bold bg-[#FEF3C7] text-[#B45309]">
                Cocok Invoice: {stagedMutasi.filter((x) => x.matchedInvoiceId).length}
              </span>
            </div>

            <div className="flex flex-wrap items-center justify-between gap-2 p-2.5 bg-[#F9FAFB] rounded-xl border border-[#E5E7EB]">
              <div className="flex flex-wrap items-center gap-2">
                <span className="text-xs font-semibold text-[#374151]">Terapkan Kategori Cepat:</span>
                <select
                  value={bulkCategory}
                  onChange={(e) => setBulkCategory(e.target.value)}
                  className="bento-input py-1 text-xs w-52"
                >
                  {cashflowCategories.map((c) => (
                    <option key={c} value={c}>{c}</option>
                  ))}
                </select>
                <button
                  type="button"
                  onClick={() => setStagedMutasi((p) => p.map((x) => ({ ...x, kategori: bulkCategory, categorySource: "MANUAL" })))}
                  className="btn-secondary py-1 px-3 text-xs cursor-pointer"
                >
                  Terapkan ke Semua Baris
                </button>
              </div>
              <span className="text-xs text-[#6B7280] font-medium">{stagedMutasi.length} baris mutasi</span>
            </div>

            <div className="overflow-x-auto pb-56">
              <table className="w-full text-left text-xs">
                <thead>
                  <tr className="bg-[#F3F4F6] text-[#6B7280] text-[10px] uppercase">
                    <th className="py-2 px-2">Pilih</th>
                    <th className="py-2 px-2">Tanggal &amp; Rekening</th>
                    <th className="py-2 px-2">Kategori</th>
                    <th className="py-2 px-2">Keterangan / Uraian Mutasi</th>
                    <th className="py-2 px-2">Cocok Invoice / Status</th>
                    <th className="py-2 px-2 text-right">Nominal</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB]">
                  {stagedMutasi.map((row, idx) => (
                    <tr key={idx} className={row.skip ? "opacity-60 bg-[#F9FAFB]" : ""}>
                      <td className="py-2 px-2 align-top">
                        <input
                          type="checkbox"
                          checked={!row.skip}
                          onChange={(e) => {
                            const checked = e.target.checked;
                            setStagedMutasi((p) =>
                              p.map((x, j) =>
                                j === idx
                                  ? { ...x, skip: !checked, forceDuplicate: checked ? x.forceDuplicate : false }
                                  : x
                              )
                            );
                          }}
                          className="mt-1.5 accent-[#8E0E24] cursor-pointer"
                        />
                      </td>
                      <td className="py-2 px-2 align-top space-y-1">
                        <div className="num-mono font-semibold text-[#111827] dark:text-slate-100">{row.tanggal ? fmtDateIndo(row.tanggal) : "-"}</div>
                        <select
                          className="bento-input py-1 px-1.5 text-[11px] w-36"
                          value={row.rekening || mutasiRekening}
                          onChange={(e) =>
                            setStagedMutasi((p) =>
                              p.map((x, j) => (j === idx ? { ...x, rekening: e.target.value } : x))
                            )
                          }
                        >
                          {activeRekeningList.length === 0 ? (
                            <option value="">Belum ada rekening</option>
                          ) : (
                            activeRekeningList.map((r) => (
                              <option key={r.id} value={r.label}>{r.label}</option>
                            ))
                          )}
                        </select>
                      </td>
                      <td className="py-2 px-2 align-top space-y-1">
                        <ScrollableCategoryPicker
                          label=""
                          className="w-52"
                          categories={cashflowCategories}
                          suggestedCategories={frequentCategories}
                          selected={row.kategori}
                          onSelect={(cat) =>
                            setStagedMutasi((p) =>
                              p.map((x, j) => (j === idx ? { ...x, kategori: cat, categorySource: "MANUAL" } : x))
                            )
                          }
                          onAddCategory={handleAddCashflowCategory}
                          onDeleteCategory={handleDeleteCashflowCategory}
                          allowManage
                        />
                        <span
                          className={`inline-block px-2 py-0.5 rounded-full text-[10px] font-bold ${
                            row.categorySource === "HABIT"
                              ? "bg-[#FDF2F4] text-[#8E0E24]"
                              : row.categorySource === "MANUAL"
                              ? "bg-[#F3F4F6] text-[#374151]"
                              : "bg-[#ECFDF3] text-[#0C844B]"
                          }`}
                        >
                          {row.categorySource === "HABIT"
                            ? "Kebiasaan"
                            : row.categorySource === "MANUAL"
                            ? "Manual"
                            : row.categorySource === "EXCEL"
                            ? "Excel"
                            : "Auto"}
                        </span>
                      </td>
                      <td className="py-2 px-2 align-top space-y-1">
                        <input
                          className="bento-input py-1.5 px-2.5 text-xs min-w-[240px] w-full"
                          value={row.keterangan}
                          onChange={(e) =>
                            setStagedMutasi((p) => p.map((x, j) => (j === idx ? { ...x, keterangan: e.target.value } : x)))
                          }
                        />
                        <ScrollableCategoryPicker
                          label=""
                          placeholder="Pilih/simpan keterangan berulang..."
                          className="min-w-[240px] w-full"
                          categories={savedNotes}
                          suggestedCategories={frequentNotes}
                          selected={row.keterangan}
                          onSelect={(desc) =>
                            setStagedMutasi((p) => p.map((x, j) => (j === idx ? { ...x, keterangan: desc } : x)))
                          }
                          onAddCategory={handleAddNote}
                          onDeleteCategory={handleDeleteNote}
                          allowManage
                        />
                      </td>
                      <td className="py-2 px-2 align-top space-y-1">
                        {row.isDuplicate ? (
                          <div className="space-y-1">
                            <span className="inline-block px-2 py-0.5 rounded-full text-[10px] font-bold bg-[#FDF2F4] text-[#8E0E24] border border-[#F5C2C7]">
                              Potensi Dobel
                            </span>
                            {row.duplicateReason && (
                              <div className="text-[11px] text-[#6B7280]">{row.duplicateReason}</div>
                            )}
                            <button
                              type="button"
                              onClick={() =>
                                setStagedMutasi((p) =>
                                  p.map((x, j) =>
                                    j === idx
                                      ? { ...x, forceDuplicate: !x.forceDuplicate, skip: Boolean(x.forceDuplicate) }
                                      : x
                                  )
                                )
                              }
                              className={`px-2 py-0.5 rounded-lg text-[10px] font-bold border cursor-pointer ${
                                row.forceDuplicate
                                  ? "bg-[#FEF3C7] text-[#B45309] border-[#F5C2C7]"
                                  : "bg-[#F3F4F6] text-[#374151] border-[#E5E7EB]"
                              }`}
                            >
                              {row.forceDuplicate ? "Paksa Simpan" : "Diblokir"}
                            </button>
                          </div>
                        ) : row.matchedInvoiceLabel ? (
                          <span className="inline-block px-2 py-0.5 rounded-full text-[10px] font-bold bg-[#ECFDF3] text-[#0C844B]">
                            {row.matchedInvoiceLabel}
                          </span>
                        ) : (
                          <span className="text-[#6B7280]">-</span>
                        )}
                      </td>
                      <td className={`py-2 px-2 align-top text-right whitespace-nowrap num-mono font-bold ${row.tipe === "MASUK" ? "text-[#0C844B]" : "text-[#8E0E24]"}`}>
                        {row.tipe === "MASUK" ? "+" : "-"} {fmtRp(row.nominal)}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <button
              type="button"
              onClick={handleCommitMutasi}
              disabled={stagedMutasi.filter((x) => !x.skip).length === 0}
              className="btn-brand w-full py-2.5 disabled:opacity-50"
            >
              Simpan Semua Mutasi Tervalidasi ({stagedMutasi.filter((x) => !x.skip).length} baris)
            </button>
          </div>
        )}

        {mutasiMode === "STRUK" && stagedStruk.length > 0 && (
          <div className="space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-2 p-2.5 bg-[#F9FAFB] rounded-xl border border-[#E5E7EB]">
              <div className="flex flex-wrap items-center gap-2">
                <span className="text-xs font-semibold text-[#374151]">Terapkan Kategori ke Semua:</span>
                <select
                  value={bulkCategory}
                  onChange={(e) => setBulkCategory(e.target.value)}
                  className="bento-input py-1 text-xs w-52"
                >
                  {cashflowCategories.map((c) => (
                    <option key={c} value={c}>{c}</option>
                  ))}
                </select>
                <button
                  type="button"
                  onClick={() => setStagedStruk((p) => p.map((x) => ({ ...x, kategori: bulkCategory })))}
                  className="btn-secondary py-1 px-3 text-xs cursor-pointer"
                >
                  Terapkan ke Semua Struk
                </button>
              </div>
              <span className="text-xs text-[#6B7280] font-medium">{stagedStruk.length} bukti struk</span>
            </div>

            <div className="overflow-x-auto pb-52">
              <table className="w-full text-left text-xs">
                <thead>
                  <tr className="bg-[#F3F4F6] text-[#6B7280] text-[10px] uppercase">
                    <th className="py-2 px-2">Bukti</th>
                    <th className="py-2 px-2">Tanggal</th>
                    <th className="py-2 px-2">Arah</th>
                    <th className="py-2 px-2">Kategori</th>
                    <th className="py-2 px-2">Keterangan &amp; Ref</th>
                    <th className="py-2 px-2 text-right">Nominal</th>
                    <th className="py-2 px-2"></th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB]">
                  {stagedStruk.map((row, idx) => (
                    <tr key={row.id}>
                      <td className="py-2 px-2">
                        {row.previewUrl ? (
                          <img src={row.previewUrl} alt={row.fileName} className="w-10 h-10 rounded-lg object-cover border border-[#E5E7EB]" />
                        ) : (
                          <div className="w-10 h-10 rounded-lg bg-[#F3F4F6] border border-[#E5E7EB] flex items-center justify-center text-[10px] font-bold text-[#6B7280]">
                            {row.isPdf ? "PDF" : "IMG"}
                          </div>
                        )}
                      </td>
                      <td className="py-2 px-2">
                        <IndoDateInput
                          size="sm"
                          value={row.tanggal}
                          onChange={(iso) => setStagedStruk((p) => p.map((x, j) => (j === idx ? { ...x, tanggal: iso } : x)))}
                          ariaLabel="Tanggal Struk"
                        />
                      </td>
                      <td className="py-2 px-2">
                        <select
                          className="bento-input py-1 px-2 text-xs"
                          value={row.tipe}
                          onChange={(e) => setStagedStruk((p) => p.map((x, j) => (j === idx ? { ...x, tipe: e.target.value } : x)))}
                        >
                          <option value="MASUK">MASUK</option>
                          <option value="KELUAR">KELUAR</option>
                        </select>
                      </td>
                      <td className="py-2 px-2">
                        <ScrollableCategoryPicker
                          label=""
                          className="w-48"
                          categories={cashflowCategories}
                          selected={row.kategori}
                          onSelect={(cat) => setStagedStruk((p) => p.map((x, j) => (j === idx ? { ...x, kategori: cat } : x)))}
                          onAddCategory={handleAddCashflowCategory}
                          onDeleteCategory={handleDeleteCashflowCategory}
                          allowManage
                        />
                      </td>
                      <td className="py-2 px-2 space-y-1">
                        <input
                          className="bento-input py-1 px-2 text-xs"
                          value={row.keterangan}
                          onChange={(e) => setStagedStruk((p) => p.map((x, j) => (j === idx ? { ...x, keterangan: e.target.value } : x)))}
                        />
                        <input
                          className="bento-input py-1 px-2 text-[11px] num-mono"
                          placeholder="No. Referensi (opsional)"
                          value={row.referensi}
                          onChange={(e) => setStagedStruk((p) => p.map((x, j) => (j === idx ? { ...x, referensi: e.target.value } : x)))}
                        />
                      </td>
                      <td className="py-2 px-2">
                        <input
                          type="number"
                          min="1"
                          className="bento-input py-1 px-2 text-xs num-mono text-right"
                          value={row.nominal}
                          onChange={(e) => setStagedStruk((p) => p.map((x, j) => (j === idx ? { ...x, nominal: e.target.value } : x)))}
                        />
                      </td>
                      <td className="py-2 px-2 text-right">
                        <button
                          type="button"
                          onClick={() => setStagedStruk((p) => p.filter((_, j) => j !== idx))}
                          className="p-1.5 rounded-lg text-[#6B7280] hover:text-[#8E0E24] cursor-pointer"
                        >
                          <Trash2 size={14} />
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <button type="button" disabled={savingStruk} onClick={handleCommitStruk} className="btn-brand w-full py-2.5">
              {savingStruk ? "Menyimpan..." : `Simpan ${stagedStruk.length} Struk / Bukti ke Arus Kas + Jurnal`}
            </button>
          </div>
        )}
      </SlideOverDrawer>

      {/* MODAL: CATAT PEMASUKAN / PENGELUARAN KAS */}
      {isKasOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
          <form onSubmit={handleAddKas} className="bento-card w-full max-w-xl mx-auto rounded-2xl p-6 space-y-4 my-auto">
            <div className="flex justify-between items-center pb-2 border-b border-[#E5E7EB]">
              <h3 className="font-extrabold text-base text-[#111827]">
                {editingTx
                  ? "Edit Transaksi Kas"
                  : kasForm.type === "out"
                    ? "Catat Pengeluaran Kas"
                    : "Catat Pemasukan Kas"}
              </h3>
              <button
                type="button"
                onClick={() => {
                  setIsKasOpen(false);
                  setEditingTx(null);
                  setKasErr("");
                }}
                className="p-1 rounded-lg hover:bg-[#F3F4F6] text-[#6B7280] cursor-pointer"
                aria-label="Tutup modal"
              >
                <X size={18} />
              </button>
            </div>
            {kasErr && (
              <div className="p-2.5 rounded-xl bg-[#FDF2F4] border border-[#FECDD3] text-[#8E0E24] text-xs font-semibold">
                {kasErr}
              </div>
            )}

            {/* Baris 1 — Switcher Tipe 50% : 50% */}
            <div className="grid grid-cols-2 gap-3">
              <button
                type="button"
                onClick={() => setKasForm((prev) => ({ ...prev, type: "in" }))}
                className={`h-11 px-3 rounded-xl text-xs font-bold border flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
                  kasForm.type === "in"
                    ? "bg-[#ECFDF3] text-[#0D8A4E] border-[#0D8A4E] dark:bg-[#0D281E] dark:text-[#34D399] dark:border-[#34D399]"
                    : "bg-white text-[#6B7280] border-[#E5E7EB]"
                }`}
              >
                <ArrowDownLeft size={15} /> Pemasukan
              </button>
              <button
                type="button"
                onClick={() => setKasForm((prev) => ({ ...prev, type: "out" }))}
                className={`h-11 px-3 rounded-xl text-xs font-bold border flex items-center justify-center gap-1.5 cursor-pointer transition-colors ${
                  kasForm.type === "out"
                    ? "bg-[#FDF2F4] text-[#8E0E24] border-[#8E0E24]"
                    : "bg-white text-[#6B7280] border-[#E5E7EB]"
                }`}
              >
                <ArrowUpRight size={15} /> Pengeluaran
              </button>
            </div>

            {/* Baris 2 — Tanggal & Rekening Bank Berlogo */}
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div className="w-full">
                <label className="block text-[11px] font-semibold text-[#4B5563] mb-1">Tanggal Transaksi</label>
                <IndoDateInput
                  value={kasForm.date}
                  onChange={(iso) => setKasForm({ ...kasForm, date: iso })}
                  required
                  ariaLabel="Tanggal Transaksi"
                />
              </div>
              <div className="w-full">
                <label className="block text-[11px] font-semibold text-[#4B5563] mb-1">Rekening Bank / Kas</label>
                <div className="flex items-center gap-2 w-full">
                  <BankLogoBadge bank={kasForm.rekening || "Kas Tunai"} size={40} />
                  <select
                    className="bento-input flex-1 min-w-0 h-11"
                    value={kasForm.rekening}
                    onChange={(e) => setKasForm({ ...kasForm, rekening: e.target.value })}
                  >
                    {activeRekeningList.length === 0 ? (
                      <option value="">Belum ada rekening (tambah di Rekening Bank)</option>
                    ) : (
                      activeRekeningList.map((r) => <option key={r.id} value={r.label}>{r.label}</option>)
                    )}
                  </select>
                </div>
              </div>
            </div>

            {/* Baris 3 — Kategori Transaksi & Nominal (Rp) */}
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 items-end">
              <div className="w-full">
                <ScrollableCategoryPicker
                  className="w-full"
                  label="Kategori Transaksi"
                  selected={kasForm.category}
                  onSelect={(cat) => setKasForm({ ...kasForm, category: cat })}
                  categories={cashflowCategories}
                  suggestedCategories={frequentCategories}
                  onAddCategory={(newCat) => {
                    handleAddCashflowCategory(newCat);
                    setKasForm((prev) => ({ ...prev, category: newCat }));
                  }}
                  onDeleteCategory={handleDeleteCashflowCategory}
                  allowManage
                />
              </div>
              <div className="w-full">
                <label className="block text-[11px] font-semibold text-[#4B5563] mb-1">Nominal (Rp)</label>
                <input
                  type="number"
                  className="bento-input w-full h-11 num-mono font-bold"
                  placeholder="Contoh: 250000"
                  value={kasForm.amount}
                  onChange={(e) => setKasForm({ ...kasForm, amount: e.target.value })}
                  required
                />
              </div>
            </div>

            {/* Opsi Otomatis Biaya Admin Bank (khusus Pengeluaran Baru) */}
            {kasForm.type === "out" && !editingTx && (
              <div className="rounded-xl border border-[#E5E7EB] bg-[#F8F9FA] p-3 space-y-2">
                <div className="flex items-center justify-between gap-2 flex-wrap">
                  <span className="text-[11px] font-bold text-[#111827]">
                    Biaya Admin Bank (Opsional — otomatis buat baris terpisah COA 6210)
                  </span>
                  {Number(kasForm.biayaAdmin || 0) > 0 && (
                    <span className="text-[11px] font-extrabold text-[#8E0E24] num-mono">
                      +{fmtRp(kasForm.biayaAdmin)}
                    </span>
                  )}
                </div>
                <div className="flex flex-wrap items-center gap-1.5">
                  {[
                    { mode: "0", label: "Rp 0", val: 0 },
                    { mode: "2500", label: "Rp 2.500 (BI-FAST)", val: 2500 },
                    { mode: "6500", label: "Rp 6.500 (Online)", val: 6500 },
                    { mode: "CUSTOM", label: "Lainnya", val: kasForm.biayaAdminMode === "CUSTOM" ? kasForm.biayaAdmin : 2500 },
                  ].map((opt) => (
                    <button
                      key={opt.mode}
                      type="button"
                      onClick={() =>
                        setKasForm((prev) => ({
                          ...prev,
                          biayaAdminMode: opt.mode,
                          biayaAdmin: opt.val,
                        }))
                      }
                      className={`px-2.5 py-1 rounded-full text-[11px] font-semibold cursor-pointer transition-colors ${
                        kasForm.biayaAdminMode === opt.mode
                          ? "bg-[#8E0E24] text-white"
                          : "bg-white border border-[#E5E7EB] text-[#4B5563] hover:border-[#8E0E24]"
                      }`}
                    >
                      {opt.label}
                    </button>
                  ))}
                  {kasForm.biayaAdminMode === "CUSTOM" && (
                    <input
                      type="number"
                      min={0}
                      placeholder="Nominal admin..."
                      className="bento-input w-28 py-1 px-2 text-xs num-mono font-bold"
                      value={kasForm.biayaAdmin}
                      onChange={(e) => setKasForm((prev) => ({ ...prev, biayaAdmin: e.target.value }))}
                    />
                  )}
                </div>
              </div>
            )}

            {/* Baris 4 — Keterangan Cepat & Keterangan Transaksi */}
            <div className="space-y-3">
              <ScrollableCategoryPicker
                className="w-full"
                label="Keterangan Cepat (Riwayat & Kebiasaan)"
                placeholder="Pilih dari riwayat / tambah keterangan tetap..."
                categories={savedNotes}
                suggestedCategories={frequentNotes}
                selected={kasForm.description}
                onSelect={(desc) => setKasForm((prev) => ({ ...prev, description: desc }))}
                onAddCategory={(newNote) => {
                  handleAddNote(newNote);
                  setKasForm((prev) => ({ ...prev, description: newNote }));
                }}
                onDeleteCategory={handleDeleteNote}
                allowManage
              />
              <div className="w-full">
                <label className="block text-[11px] font-semibold text-[#4B5563] mb-1">Keterangan Transaksi</label>
                <input
                  className="bento-input w-full h-11"
                  placeholder="Tulis rincian transaksi..."
                  value={kasForm.description}
                  onChange={(e) => setKasForm({ ...kasForm, description: e.target.value })}
                  required
                />
              </div>
            </div>

            {/* Baris 5 — Upload Bukti Transfer + Validasi OCR & Tombol Simpan */}
            <div className="w-full rounded-xl border border-[#E5E7EB] bg-[#F8F9FA] p-3.5 space-y-2 text-xs">
              <div className="flex items-center justify-between gap-2 flex-wrap">
                <span className="font-bold text-[#111827] flex items-center gap-1.5">
                  <ScanLine size={14} className="text-[#8E0E24]" /> Bukti Transfer / Struk &amp; Validasi OCR
                </span>
                <label className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full bg-white border border-[#E5E7EB] hover:border-[#8E0E24] text-[11px] font-bold text-[#8E0E24] cursor-pointer">
                  {kasOcrLoading ? <Loader2 size={12} className="animate-spin" /> : <Upload size={12} />}
                  <span>{kasOcrLoading ? "Membaca..." : "Unggah & Scan"}</span>
                  <input type="file" accept="image/jpeg,image/png,image/webp,application/pdf" className="hidden" onChange={handleUploadKasBuktiOcr} />
                </label>
              </div>
              {kasForm.buktiTransferName && (
                <div className="text-[11px] text-[#0C844B] font-semibold truncate">
                  Terlampir: {kasForm.buktiTransferName}
                </div>
              )}
              {kasOcrResult && (
                <div className="rounded-lg bg-white border border-[#E5E7EB] p-2.5 space-y-1.5">
                  <div className="flex items-center justify-between gap-2 flex-wrap">
                    <span className="text-[11px] text-[#4B5563]">
                      OCR: <b className="num-mono text-[#111827]">{fmtRp(kasOcrResult.nominal)}</b>
                      {Number(kasOcrResult.biayaAdmin || 0) > 0 && (
                        <> · Admin <b className="num-mono text-[#8E0E24]">{fmtRp(kasOcrResult.biayaAdmin)}</b></>
                      )} · {kasOcrResult.tanggal}
                      {kasOcrResult.bank ? ` · ${kasOcrResult.bank}` : ""}
                    </span>
                    <button
                      type="button"
                      onClick={() =>
                        setKasForm((prev) => {
                          const feeOcr = Number(kasOcrResult.biayaAdmin || 0);
                          return {
                            ...prev,
                            amount: kasOcrResult.nominal > 0 ? String(kasOcrResult.nominal) : prev.amount,
                            date: kasOcrResult.tanggal || prev.date,
                            description: prev.description || kasOcrResult.keterangan || prev.description,
                            ...(feeOcr > 0
                              ? {
                                  biayaAdmin: feeOcr,
                                  biayaAdminMode: feeOcr === 2500 ? "2500" : feeOcr === 6500 ? "6500" : "CUSTOM",
                                }
                              : {}),
                          };
                        })
                      }
                      className="px-2.5 py-1 rounded-full bg-[#FDF2F4] border border-[#F5C2C7] text-[10.5px] font-bold text-[#8E0E24] cursor-pointer"
                    >
                      Terapkan Hasil OCR
                    </button>
                  </div>
                  {kasOcrResult.nominal > 0 && Number(kasForm.amount || 0) > 0 && Number(kasForm.amount) !== Number(kasOcrResult.nominal) && (
                    <div className="text-[11px] font-bold text-[#8E0E24]">
                      Peringatan OCR: Nominal manual ({fmtRp(kasForm.amount)}) berbeda dengan angka di bukti ({fmtRp(kasOcrResult.nominal)}).
                    </div>
                  )}
                </div>
              )}
            </div>
            <button type="submit" disabled={kasSaving} className="btn-brand w-full h-12 text-sm disabled:opacity-60">
              {kasSaving ? "Menyimpan..." : "Simpan Transaksi"}
            </button>
          </form>
        </div>
      )}

      {/* MODAL PREVIEW BUKTI TRANSFER KAS */}
      {previewTxBukti && (
        <div
          className="fixed inset-0 z-50 bg-[#111827]/70 flex items-center justify-center p-4"
          onClick={() => {
            if (previewBlobUrl && previewBlobUrl.startsWith("blob:")) URL.revokeObjectURL(previewBlobUrl);
            setPreviewTxBukti(null);
            setPreviewBlobUrl("");
          }}
        >
          <div className="bento-card w-full max-w-lg p-5 space-y-3" onClick={(e) => e.stopPropagation()}>
            <div className="flex justify-between items-center">
              <div className="text-sm font-bold text-[#111827] truncate">
                Bukti Kas: {previewTxBukti.description || previewTxBukti.keterangan}
              </div>
              <button
                type="button"
                onClick={() => {
                  if (previewBlobUrl && previewBlobUrl.startsWith("blob:")) URL.revokeObjectURL(previewBlobUrl);
                  setPreviewTxBukti(null);
                  setPreviewBlobUrl("");
                }}
                className="cursor-pointer"
              >
                <X size={16} />
              </button>
            </div>
            <div className="bg-[#F8F9FA] rounded-xl p-3 flex items-center justify-center min-h-[220px]">
              {previewBlobUrl ? (
                <img src={previewBlobUrl} alt="Bukti Transfer Kas" className="max-h-[65vh] rounded-lg object-contain" />
              ) : (
                <span className="text-xs text-[#6B7280]">Memuat bukti transfer...</span>
              )}
            </div>
          </div>
        </div>
      )}

      {/* MODAL: TRANSFER ANTARREKENING */}
      {isTransferOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
          <form onSubmit={handleTransfer} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Transfer Antarrekening</h3>
              <button type="button" onClick={() => setIsTransferOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            {transferErr && <div className="text-xs font-semibold text-[#8E0E24] bg-[#FDF2F4] px-3 py-2 rounded-xl">{transferErr}</div>}
            <IndoDateInput value={transferForm.tanggal} onChange={(iso) => setTransferForm({ ...transferForm, tanggal: iso })} required ariaLabel="Tanggal Transfer" />
            <div>
              <label className="text-xs font-semibold text-[#6B7280]">Dari Rekening Asal</label>
              <select className="bento-input mt-1" value={transferForm.rekeningAsal} onChange={(e) => setTransferForm({ ...transferForm, rekeningAsal: e.target.value })}>
                {activeRekeningList.length === 0 ? (
                  <option value="">Belum ada rekening (tambah di Pengaturan)</option>
                ) : (
                  activeRekeningList.map((r) => <option key={r.id} value={r.label}>{r.label}</option>)
                )}
              </select>
            </div>
            <div>
              <label className="text-xs font-semibold text-[#6B7280]">Ke Rekening Tujuan</label>
              <select className="bento-input mt-1" value={transferForm.rekeningTujuan} onChange={(e) => setTransferForm({ ...transferForm, rekeningTujuan: e.target.value })}>
                {activeRekeningList.length === 0 ? (
                  <option value="">Belum ada rekening (tambah di Pengaturan)</option>
                ) : (
                  activeRekeningList.map((r) => <option key={r.id} value={r.label}>{r.label}</option>)
                )}
              </select>
            </div>
            <input type="number" className="bento-input num-mono" placeholder="Nominal Transfer (Rp)" value={transferForm.nominal} onChange={(e) => setTransferForm({ ...transferForm, nominal: e.target.value })} required />
            <input className="bento-input" placeholder="Keterangan" value={transferForm.keterangan} onChange={(e) => setTransferForm({ ...transferForm, keterangan: e.target.value })} required />
            <div className="rounded-xl border border-[#E5E7EB] bg-[#F8F9FA] p-3 space-y-2">
              <div className="flex items-center justify-between gap-2">
                <span className="text-[11px] font-bold text-[#111827]">Biaya Admin Bank (Opsional)</span>
                {Number(transferForm.biayaAdmin || 0) > 0 && (
                  <span className="text-[11px] font-extrabold text-[#8E0E24] num-mono">+{fmtRp(transferForm.biayaAdmin)}</span>
                )}
              </div>
              <div className="flex flex-wrap items-center gap-1.5">
                {[
                  { mode: "0", label: "Rp 0", val: 0 },
                  { mode: "2500", label: "Rp 2.500 (BI-FAST)", val: 2500 },
                  { mode: "6500", label: "Rp 6.500 (Online)", val: 6500 },
                  { mode: "CUSTOM", label: "Lainnya", val: transferForm.biayaAdminMode === "CUSTOM" ? transferForm.biayaAdmin : 2500 },
                ].map((opt) => (
                  <button
                    key={opt.mode}
                    type="button"
                    onClick={() =>
                      setTransferForm((prev) => ({
                        ...prev,
                        biayaAdminMode: opt.mode,
                        biayaAdmin: opt.val,
                      }))
                    }
                    className={`px-2.5 py-1 rounded-full text-[11px] font-semibold cursor-pointer ${
                      transferForm.biayaAdminMode === opt.mode
                        ? "bg-[#8E0E24] text-white"
                        : "bg-white border border-[#E5E7EB] text-[#4B5563]"
                    }`}
                  >
                    {opt.label}
                  </button>
                ))}
                {transferForm.biayaAdminMode === "CUSTOM" && (
                  <input
                    type="number"
                    min={0}
                    placeholder="Nominal..."
                    className="bento-input w-24 py-1 px-2 text-xs num-mono font-bold"
                    value={transferForm.biayaAdmin}
                    onChange={(e) => setTransferForm((prev) => ({ ...prev, biayaAdmin: e.target.value }))}
                  />
                )}
              </div>
            </div>
            <button type="submit" className="btn-brand w-full py-2.5">Catat Perpindahan Saldo</button>
          </form>
        </div>
      )}

      {/* MODAL: TERIMA BARANG SUPPLIER (GRNI) */}
      {isGrniOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
          <form onSubmit={handleCreateGrni} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Terima Barang Supplier</h3>
              <button type="button" onClick={() => setIsGrniOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <input className="bento-input" placeholder="Nama Supplier *" value={grniForm.pihak} onChange={(e) => setGrniForm({ ...grniForm, pihak: e.target.value })} required />
            <input className="bento-input" placeholder="No. PO / Surat Jalan Supplier" value={grniForm.poId} onChange={(e) => setGrniForm({ ...grniForm, poId: e.target.value })} />
            <div className="grid grid-cols-2 gap-2">
              <input type="number" className="bento-input num-mono" placeholder="Qty Terima (pcs)" value={grniForm.qtyTerima} onChange={(e) => setGrniForm({ ...grniForm, qtyTerima: e.target.value })} required />
              <input type="number" className="bento-input num-mono" placeholder="Harga/pcs (Rp)" value={grniForm.hargaPerPcs} onChange={(e) => setGrniForm({ ...grniForm, hargaPerPcs: e.target.value })} required />
            </div>
            <button type="submit" className="btn-brand w-full py-2.5">Simpan Penerimaan</button>
          </form>
        </div>
      )}

      {/* MODAL: 3-WAY MATCHING */}
      {matchTarget && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
          <form onSubmit={handleMatchTagihan} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Cocokkan Tagihan ({matchTarget.pihak})</h3>
              <button type="button" onClick={() => setMatchTarget(null)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <input className="bento-input" placeholder="No. Invoice Resmi Supplier *" value={matchForm.nomorInvoiceSupplier} onChange={(e) => setMatchForm({ ...matchForm, nomorInvoiceSupplier: e.target.value })} required />
            <div className="grid grid-cols-2 gap-2">
              <input type="number" className="bento-input num-mono" placeholder="Qty Tagihan" value={matchForm.qtyTagihan} onChange={(e) => setMatchForm({ ...matchForm, qtyTagihan: e.target.value })} required />
              <input type="number" className="bento-input num-mono" placeholder="Total Tagihan (Rp)" value={matchForm.totalTagihan} onChange={(e) => setMatchForm({ ...matchForm, totalTagihan: e.target.value })} required />
            </div>
            <button type="submit" className="btn-brand w-full py-2.5">Cocokkan ke Hutang Usaha</button>
          </form>
        </div>
      )}

      {/* MODAL: JURNAL PENYESUAIAN MANUAL */}
      {isJurnalOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
          <form onSubmit={handleAddJurnal} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Jurnal Penyesuaian Manual</h3>
              <button type="button" onClick={() => setIsJurnalOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <IndoDateInput value={jurnalForm.tanggal} onChange={(iso) => setJurnalForm({ ...jurnalForm, tanggal: iso })} required ariaLabel="Tanggal Jurnal" />
            <input className="bento-input" placeholder="Akun Debit (mis. 6300 Biaya Operasional)" value={jurnalForm.debitAkun} onChange={(e) => setJurnalForm({ ...jurnalForm, debitAkun: e.target.value })} required />
            <input className="bento-input" placeholder="Akun Kredit (mis. 1102 Bank BCA)" value={jurnalForm.kreditAkun} onChange={(e) => setJurnalForm({ ...jurnalForm, kreditAkun: e.target.value })} required />
            <input type="number" className="bento-input num-mono" placeholder="Nominal (Rp)" value={jurnalForm.nominal} onChange={(e) => setJurnalForm({ ...jurnalForm, nominal: e.target.value })} required />
            <input className="bento-input" placeholder="Keterangan penyesuaian" value={jurnalForm.keterangan} onChange={(e) => setJurnalForm({ ...jurnalForm, keterangan: e.target.value })} required />
            <button type="submit" className="btn-brand w-full py-2.5">Posting Jurnal</button>
          </form>
        </div>
      )}

      {/* MODAL: KUNCI PERIODE OWNER */}
      {isKunciOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
          <form onSubmit={handleKunciPeriode} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Kunci Periode Akuntansi</h3>
              <button type="button" onClick={() => setIsKunciOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <input className="bento-input" placeholder="Label Periode" value={kunciForm.label} onChange={(e) => setKunciForm({ ...kunciForm, label: e.target.value })} required />
            <div className="grid grid-cols-2 gap-2">
              <IndoDateInput value={kunciForm.dari} onChange={(iso) => setKunciForm({ ...kunciForm, dari: iso })} required ariaLabel="Kunci Dari" />
              <IndoDateInput align="right" value={kunciForm.sampai} onChange={(iso) => setKunciForm({ ...kunciForm, sampai: iso })} required ariaLabel="Kunci Sampai" />
            </div>
            <button type="submit" className="btn-brand w-full py-2.5">Kunci Periode</button>
          </form>
        </div>
      )}

      {/* MODAL: TAMBAH SLIP GAJI (TANPA BPJS) */}
      {isGajiOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
          <form onSubmit={handleAddGaji} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Slip Gaji Karyawan</h3>
              <button type="button" onClick={() => setIsGajiOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <input className="bento-input" placeholder="Nama Karyawan *" value={gajiForm.nama} onChange={(e) => setGajiForm({ ...gajiForm, nama: e.target.value })} required />
            <div className="grid grid-cols-2 gap-2">
              <input className="bento-input" placeholder="Jabatan" value={gajiForm.jabatan} onChange={(e) => setGajiForm({ ...gajiForm, jabatan: e.target.value })} />
              <input type="month" className="bento-input num-mono" value={gajiForm.periode} onChange={(e) => setGajiForm({ ...gajiForm, periode: e.target.value })} required />
            </div>
            <div className="grid grid-cols-2 gap-2">
              <input type="number" className="bento-input num-mono" placeholder="Gaji Pokok (Rp)" value={gajiForm.gajiPokok} onChange={(e) => setGajiForm({ ...gajiForm, gajiPokok: e.target.value })} required />
              <input type="number" className="bento-input num-mono" placeholder="Tunjangan / Makan" value={gajiForm.tunjangan} onChange={(e) => setGajiForm({ ...gajiForm, tunjangan: e.target.value })} />
            </div>
            <div className="grid grid-cols-2 gap-2">
              <input type="number" className="bento-input num-mono" placeholder="Lembur (Rp)" value={gajiForm.lembur} onChange={(e) => setGajiForm({ ...gajiForm, lembur: e.target.value })} />
              <input type="number" className="bento-input num-mono" placeholder="Potongan Kasbon" value={gajiForm.potonganKasbon} onChange={(e) => setGajiForm({ ...gajiForm, potonganKasbon: e.target.value })} />
            </div>
            <button type="submit" className="btn-brand w-full py-2.5">Simpan Slip Gaji</button>
          </form>
        </div>
      )}

      {/* MODAL: CETAK SLIP GAJI */}
      {slipTarget && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
          <div className="bento-card w-full max-w-md p-6 space-y-4">
            <div className="flex justify-between items-center border-b border-[#E5E7EB] pb-3">
              <div>
                <h3 className="font-extrabold text-base text-[#111827]">Slip Gaji · PT IndoPack Lestari</h3>
                <p className="text-xs text-[#6B7280]">Periode {slipTarget.periode}</p>
              </div>
              <button type="button" onClick={() => setSlipTarget(null)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <div className="space-y-2 text-xs">
              <div className="flex justify-between"><span className="text-[#6B7280]">Nama</span><span className="font-bold text-[#111827]">{slipTarget.nama}</span></div>
              <div className="flex justify-between"><span className="text-[#6B7280]">Jabatan</span><span className="font-semibold">{slipTarget.jabatan || "Operator Sablon"}</span></div>
              <div className="flex justify-between"><span className="text-[#6B7280]">Gaji Pokok</span><span className="num-mono">{fmtRp(slipTarget.gajiPokok || 0)}</span></div>
              <div className="flex justify-between"><span className="text-[#6B7280]">Tunjangan &amp; Lembur</span><span className="num-mono">{fmtRp(Number(slipTarget.tunjangan || 0) + Number(slipTarget.lembur || 0))}</span></div>
              <div className="flex justify-between"><span className="text-[#6B7280]">Potongan Kasbon</span><span className="num-mono text-[#8E0E24]">- {fmtRp(slipTarget.potonganKasbon || 0)}</span></div>
              <div className="flex justify-between border-t border-[#E5E7EB] pt-2 text-sm font-extrabold">
                <span>Total Diterima</span>
                <span className="num-mono text-emerald-700">{fmtRp(slipTarget.totalBersih || slipTarget.total_bersih || 0)}</span>
              </div>
            </div>
            <button type="button" onClick={() => window.print()} className="btn-brand w-full py-2.5">
              <Printer size={14} /> Cetak Slip Gaji
            </button>
          </div>
        </div>
      )}

      <MutationRulesDrawer
        open={isMutationRulesOpen}
        onClose={() => setIsMutationRulesOpen(false)}
      />

      <BalanceDiscrepancyModal
        open={isDiscrepancyOpen}
        onClose={() => setIsDiscrepancyOpen(false)}
        transactions={txs}
        bankAccounts={bankAccounts}
        onAdjusted={load}
      />

      <CashflowExportModal
        open={isCashflowExportOpen}
        onClose={() => setIsCashflowExportOpen(false)}
        transactions={txs}
        bankAccounts={bankAccounts}
      />

      {/* MODAL: + INPUT HUTANG SUPPLIER / PIUTANG AWAL (NON-PO, TANPA POTONG STOK) */}
      {isManualHpOpen && (
        <div className="fixed inset-0 z-50 bg-[#111827]/45 flex items-center justify-center p-4">
          <form onSubmit={handleSaveManualHp} className="bento-card w-full max-w-md p-6 space-y-3.5">
            <div className="flex items-center justify-between gap-2 border-b border-[#E5E7EB] pb-3">
              <div>
                <h3 className="font-extrabold text-base text-[#111827]">
                  {manualHpForm.tipe === "PIUTANG" ? "Input Piutang Awal (Customer)" : "Input Hutang (Non-PO / Saldo Awal)"}
                </h3>
                <p className="text-[11px] text-[#6B7280] mt-0.5">
                  {manualHpForm.tipe === "PIUTANG"
                    ? "Mencatat tagihan piutang lama langsung ke KPI Piutang tanpa memotong stok gudang."
                    : "Mencatat hutang usaha, jasa luar, operasional, atau saldo awal hutang langsung ke KPI Hutang."}
                </p>
              </div>
              <button type="button" onClick={() => setIsManualHpOpen(false)} className="p-1.5 rounded-lg hover:bg-[#F3F4F6] cursor-pointer">
                <X size={16} />
              </button>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1">
                {manualHpForm.tipe === "PIUTANG" ? "Nama Customer *" : "Nama Pihak / Pemberi Hutang *"}
              </label>
              <input
                required
                className="bento-input"
                placeholder={manualHpForm.tipe === "PIUTANG" ? "Contoh: Kopi Kenangan Senja" : "Contoh: Supplier Cup / Jasa Ekspedisi / Pihak Lain"}
                value={manualHpForm.pihak}
                onChange={(e) => setManualHpForm((p) => ({ ...p, pihak: e.target.value }))}
              />
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs font-semibold text-[#374151] mb-1">No. Faktur / Nota</label>
                <input
                  className="bento-input"
                  placeholder="Opsional (otomatis jika kosong)"
                  value={manualHpForm.nomorRef}
                  onChange={(e) => setManualHpForm((p) => ({ ...p, nomorRef: e.target.value }))}
                />
              </div>
              <div>
                <label className="block text-xs font-semibold text-[#374151] mb-1">Nominal (Rp) *</label>
                <input
                  required
                  inputMode="numeric"
                  className="bento-input tabular-nums font-bold"
                  placeholder="Contoh: 5000000"
                  value={manualHpForm.total}
                  onChange={(e) => setManualHpForm((p) => ({ ...p, total: e.target.value.replace(/[^\d]/g, "") }))}
                />
              </div>
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs font-semibold text-[#374151] dark:text-slate-300 mb-1">Tanggal Transaksi</label>
                <IndoDateInput
                  value={manualHpForm.tanggal}
                  onChange={(iso) => setManualHpForm((p) => ({ ...p, tanggal: iso }))}
                  ariaLabel="Tanggal Transaksi"
                />
              </div>
              <div>
                <label className="block text-xs font-semibold text-[#374151] dark:text-slate-300 mb-1">Jatuh Tempo</label>
                <IndoDateInput
                  align="right"
                  value={manualHpForm.jatuhTempo}
                  onChange={(iso) => setManualHpForm((p) => ({ ...p, jatuhTempo: iso }))}
                  ariaLabel="Jatuh Tempo"
                />
              </div>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1">Keterangan</label>
              <input
                className="bento-input"
                placeholder="Catatan tagihan / termin pembayaran"
                value={manualHpForm.keterangan}
                onChange={(e) => setManualHpForm((p) => ({ ...p, keterangan: e.target.value }))}
              />
            </div>

            <div className="flex justify-end gap-2 pt-2">
              <button type="button" onClick={() => setIsManualHpOpen(false)} className="btn-secondary">
                Batal
              </button>
              <button type="submit" disabled={manualHpSaving} className="btn-brand">
                {manualHpSaving ? "Menyimpan..." : manualHpForm.tipe === "PIUTANG" ? "Simpan Piutang Awal" : "Simpan Hutang"}
              </button>
            </div>
          </form>
        </div>
      )}

      {/* MODAL: LIHAT SEMUA KATEGORI KOMPOSISI */}
      {isAllCategoriesModalOpen && (
        <div className="fixed inset-0 z-50 bg-[#111827]/45 flex items-center justify-center p-4">
          <div className="bento-card w-full max-w-2xl p-5 space-y-4 max-h-[85vh] flex flex-col">
            <div className="flex items-center justify-between gap-3 border-b border-[#E5E7EB] pb-3 shrink-0">
              <div>
                <h3 className="font-extrabold text-base text-[#111827]">
                  Semua Kategori {donutMode === "MASUK" ? "Pemasukan" : "Pengeluaran"} ({activeDonutData.length})
                </h3>
                <p className="text-xs text-[#6B7280] tabular-nums">
                  Total keseluruhan: <strong className="text-[#111827]">{fmtRp(activeDonutTotal)}</strong>
                </p>
              </div>
              <button
                type="button"
                onClick={() => setIsAllCategoriesModalOpen(false)}
                className="w-8 h-8 rounded-full bg-[#F3F4F6] hover:bg-[#E5E7EB] flex items-center justify-center cursor-pointer"
              >
                <X size={16} />
              </button>
            </div>

            <div className="relative shrink-0">
              <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-[#9CA3AF]" />
              <input
                type="text"
                value={allCatModalSearch}
                onChange={(e) => setAllCatModalSearch(e.target.value)}
                placeholder="Cari nama kategori..."
                className="bento-input pl-9 text-xs w-full"
              />
            </div>

            <div className="overflow-y-auto flex-1 border border-[#E5E7EB] rounded-xl">
              <table className="w-full text-left text-xs">
                <thead className="sticky top-0 bg-[#F3F4F6] text-[#6B7280] text-[11px] uppercase">
                  <tr>
                    <th className="py-2.5 px-3">Kategori</th>
                    <th className="py-2.5 px-3 text-right">Nominal Penuh</th>
                    <th className="py-2.5 px-3 text-right">Porsi</th>
                    <th className="py-2.5 px-3 text-right">Aksi</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB] bg-white">
                  {activeDonutData
                    .filter((item) => !allCatModalSearch.trim() || item.label.toLowerCase().includes(allCatModalSearch.trim().toLowerCase()))
                    .map((item, idx) => {
                      const pct = activeDonutTotal > 0 ? ((item.value / activeDonutTotal) * 100).toFixed(1) : "0.0";
                      return (
                        <tr key={`${item.label}-${idx}`} className="hover:bg-[#F9FAFB]">
                          <td className="py-2.5 px-3 font-semibold text-[#111827]">
                            <span className="inline-flex items-center gap-2">
                              <span className="w-2.5 h-2.5 rounded-full shrink-0" style={{ backgroundColor: item.color }} />
                              <span>{item.label}</span>
                            </span>
                          </td>
                          <td className="py-2.5 px-3 text-right font-bold tabular-nums text-[#111827]">
                            {fmtRp(item.value)}
                          </td>
                          <td className="py-2.5 px-3 text-right tabular-nums text-[#6B7280]">{pct}%</td>
                          <td className="py-2.5 px-3 text-right">
                            <button
                              type="button"
                              onClick={() => {
                                setFilterArah(donutMode);
                                setFilterKat(item.label);
                                setIsAllCategoriesModalOpen(false);
                                document.getElementById("cashflow-ledger")?.scrollIntoView({ behavior: "smooth", block: "start" });
                              }}
                              className="px-2.5 py-1 rounded-full bg-[#FDF2F4] text-[#8E0E24] font-bold text-[11px] hover:bg-[#FCE7EB] cursor-pointer"
                            >
                              Filter
                            </button>
                          </td>
                        </tr>
                      );
                    })}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* MODAL: CATAT BAYAR / PELUNASAN PIUTANG CUSTOMER */}
      {payPiutangOpen && (
        <div className="fixed inset-0 z-50 bg-[#111827]/45 flex items-center justify-center p-4">
          <form onSubmit={handleSubmitPayPiutang} className="bento-card w-full max-w-md p-6 space-y-3.5">
            <div className="flex items-center justify-between gap-2 border-b border-[#E5E7EB] pb-3">
              <div>
                <h3 className="font-extrabold text-base text-[#111827]">Catat Pelunasan Piutang Customer</h3>
                <p className="text-[11px] text-[#6B7280] mt-0.5">
                  Otomatis mencatat pemasukan ke Buku Kas Cashflow &amp; memperbarui saldo rekening.
                </p>
              </div>
              <button type="button" onClick={() => setPayPiutangOpen(false)} className="p-1.5 rounded-lg hover:bg-[#F3F4F6] cursor-pointer">
                <X size={16} />
              </button>
            </div>

            {payPiutangErr && (
              <div className="p-2.5 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] text-xs font-bold text-[#8E0E24]">
                {payPiutangErr}
              </div>
            )}

            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1">Pilih Tagihan Customer *</label>
              <select
                required
                className="bento-input text-xs"
                value={payPiutangForm.itemId}
                onChange={(e) => {
                  const chosen = activePiutangItems.find((p) => p.id === e.target.value);
                  setPayPiutangForm((prev) => ({
                    ...prev,
                    itemId: e.target.value,
                    nominal: chosen ? String(Math.round(chosen.sisa)) : "",
                    keterangan: chosen ? `Pelunasan ${chosen.nomorRef || chosen.pihak}` : prev.keterangan,
                  }));
                }}
              >
                {activePiutangItems.length === 0 ? (
                  <option value="">Tidak ada piutang aktif</option>
                ) : (
                  activePiutangItems.map((p) => (
                    <option key={p.id} value={p.id}>
                      {p.pihak} — {p.nomorRef || p.id} (Sisa {fmtRp(p.sisa)})
                    </option>
                  ))
                )}
              </select>
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs font-semibold text-[#374151] mb-1">Nominal Bayar (Rp) *</label>
                <input
                  required
                  inputMode="numeric"
                  className="bento-input tabular-nums font-bold"
                  value={payPiutangForm.nominal}
                  onChange={(e) =>
                    setPayPiutangForm((prev) => ({ ...prev, nominal: e.target.value.replace(/[^\d]/g, "") }))
                  }
                />
              </div>
              <div>
                <label className="block text-xs font-semibold text-[#374151] dark:text-slate-300 mb-1">Tanggal Bayar *</label>
                <IndoDateInput
                  align="right"
                  required
                  value={payPiutangForm.tanggal}
                  onChange={(iso) => setPayPiutangForm((prev) => ({ ...prev, tanggal: iso }))}
                  ariaLabel="Tanggal Bayar"
                />
              </div>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1">Masuk ke Rekening Bank / Kas *</label>
              <div className="grid grid-cols-1 gap-1.5 max-h-40 overflow-y-auto pr-1">
                {activeRekeningList.map((r) => {
                  const sel = payPiutangForm.rekening === r.label;
                  return (
                    <button
                      key={r.id}
                      type="button"
                      onClick={() => setPayPiutangForm((prev) => ({ ...prev, rekening: r.label }))}
                      className={`p-2 rounded-xl border text-left text-xs flex items-center justify-between gap-2 cursor-pointer transition-colors ${
                        sel
                          ? "border-[#8E0E24] bg-[#FDF2F4] text-[#111827] font-bold"
                          : "border-[#E5E7EB] bg-white hover:bg-[#F9FAFB]"
                      }`}
                    >
                      <span className="flex items-center gap-2 min-w-0">
                        <BankLogoBadge bank={r.bank || r.short || r.label} size={22} />
                        <span className="truncate">{r.label}</span>
                      </span>
                      <span className="num-mono text-[11px] font-bold text-[#0D8A4E] shrink-0">
                        {fmtRp(saldoKartu[r.label] ?? r.saldoAwal ?? 0)}
                      </span>
                    </button>
                  );
                })}
              </div>
            </div>

            <div>
              <label className="block text-xs font-semibold text-[#374151] mb-1">Keterangan (Opsional)</label>
              <input
                className="bento-input text-xs"
                placeholder="Mis. Transfer pelunasan tahap akhir"
                value={payPiutangForm.keterangan}
                onChange={(e) => setPayPiutangForm((prev) => ({ ...prev, keterangan: e.target.value }))}
              />
            </div>

            <div className="flex justify-end gap-2 pt-2">
              <button type="button" onClick={() => setPayPiutangOpen(false)} className="btn-secondary">
                Batal
              </button>
              <button type="submit" disabled={payPiutangSaving || !payPiutangForm.itemId} className="btn-brand">
                {payPiutangSaving ? "Menyimpan..." : "Simpan Pelunasan"}
              </button>
            </div>
          </form>
        </div>
      )}

      {/* MODAL: DETAIL RIWAYAT PIUTANG / HUTANG & RINCIAN BARANG PO / NOTA */}
      {detailHpItem && (
        <div className="fixed inset-0 z-50 bg-[#111827]/45 flex items-center justify-center p-4">
          <div className="bento-card w-full max-w-2xl max-h-[90vh] overflow-y-auto p-6 space-y-4">
            <div className="flex items-center justify-between gap-2 border-b border-[#E5E7EB] pb-3">
              <div>
                <h3 className="font-extrabold text-base text-[#111827]">
                  Detail {String(detailHpItem.tipe || "").toUpperCase() === "HUTANG" ? "Hutang Supplier & Rincian PO" : "Riwayat Piutang Customer"}
                </h3>
                <p className="text-xs text-[#6B7280]">
                  {detailHpItem.pihak} · {detailHpItem.nomorRef || detailHpItem.noPo || detailHpItem.id}
                </p>
              </div>
              <button type="button" onClick={() => setDetailHpItem(null)} className="p-1.5 rounded-lg hover:bg-[#F3F4F6] cursor-pointer">
                <X size={16} />
              </button>
            </div>

            <div className="grid grid-cols-3 gap-2.5 text-xs">
              <div className="p-3 rounded-xl bg-[#F9FAFB] border border-[#E5E7EB]">
                <div className="text-[#6B7280]">Total Tagihan</div>
                <div className="font-extrabold num-mono text-[#111827] mt-0.5">{fmtRp(detailHpItem.total || 0)}</div>
              </div>
              <div className="p-3 rounded-xl bg-emerald-50/50 border border-emerald-200">
                <div className="text-emerald-700">Sudah Dibayar</div>
                <div className="font-extrabold num-mono text-emerald-700 mt-0.5">{fmtRp(detailHpItem.sudahBayar || 0)}</div>
              </div>
              <div className="p-3 rounded-xl bg-[#FDF2F4]/60 border border-[#F5C2C7]">
                <div className="text-[#8E0E24]">Sisa</div>
                <div className="font-extrabold num-mono text-[#8E0E24] mt-0.5">{fmtRp(detailHpItem.sisa || 0)}</div>
              </div>
            </div>

            {String(detailHpItem.tipe || "").toUpperCase() === "HUTANG" && (
              <>
                {(detailHpItem.noPo || detailHpItem.noSuratJalan || detailHpItem.noFakturSupplier || detailHpItem.tanggalTerima || detailHpItem.metodeBayar) && (
                  <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 text-xs p-3 rounded-xl bg-[#F9FAFB] border border-[#E5E7EB]">
                    <div>
                      <div className="text-[10px] text-[#6B7280]">No. PO</div>
                      <div className="font-bold text-[#111827] num-mono">{detailHpItem.noPo || "-"}</div>
                    </div>
                    <div>
                      <div className="text-[10px] text-[#6B7280]">No. Faktur Supplier</div>
                      <div className="font-bold text-[#111827] num-mono">{detailHpItem.noFakturSupplier || detailHpItem.nomorRef || "-"}</div>
                    </div>
                    <div>
                      <div className="text-[10px] text-[#6B7280]">Tanggal Terima</div>
                      <div className="font-bold text-[#111827]">
                        {detailHpItem.tanggalTerima ? fmtDateIndo(detailHpItem.tanggalTerima) : "-"}
                      </div>
                    </div>
                    <div>
                      <div className="text-[10px] text-[#6B7280]">Metode / Surat Jalan</div>
                      <div className="font-bold text-[#111827] truncate">
                        {[detailHpItem.metodeBayar, detailHpItem.noSuratJalan].filter(Boolean).join(" · ") || "-"}
                      </div>
                    </div>
                  </div>
                )}

                <div className="space-y-1.5">
                  <div className="text-xs font-bold text-[#111827]">Rincian Barang PO yang Dibeli</div>
                  {Array.isArray(detailHpItem.poItems) && detailHpItem.poItems.length > 0 ? (
                    <div className="border border-[#E5E7EB] rounded-xl divide-y divide-[#E5E7EB] max-h-48 overflow-y-auto">
                      {detailHpItem.poItems.map((it, idx) => (
                        <div key={`${it.sku || idx}`} className="p-2.5 flex items-center justify-between gap-2 text-xs">
                          <div className="min-w-0">
                            <div className="font-bold text-[#111827] truncate">{it.name || "-"}</div>
                            <div className="text-[11px] text-[#6B7280] num-mono">
                              {it.sku ? `${it.sku} · ` : ""}
                              Bagus {Number(it.qtyBagus || 0).toLocaleString("id-ID")} pcs
                              {Number(it.qtyReject || 0) > 0 ? ` · Reject ${Number(it.qtyReject).toLocaleString("id-ID")} pcs` : ""}
                              {Number(it.hargaBeli || 0) > 0 ? ` @ ${fmtRp(it.hargaBeli)}` : ""}
                            </div>
                          </div>
                          <div className="font-extrabold num-mono text-[#111827] shrink-0">
                            {fmtRp(it.subtotal || 0)}
                          </div>
                        </div>
                      ))}
                      {Number(detailHpItem.ongkirTotal || 0) > 0 && (
                        <div className="p-2.5 flex items-center justify-between gap-2 text-xs bg-[#F9FAFB]">
                          <span className="font-semibold text-[#6B7280]">Biaya Ongkir PO</span>
                          <span className="font-bold num-mono text-[#111827]">{fmtRp(detailHpItem.ongkirTotal)}</span>
                        </div>
                      )}
                    </div>
                  ) : (
                    <div className="p-3 rounded-xl bg-[#F9FAFB] border border-[#E5E7EB] text-xs text-[#6B7280]">
                      Hutang non-PO / input manual — tidak ada rincian item barang PO.
                    </div>
                  )}
                </div>

                <div className="space-y-2">
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold text-[#111827] flex items-center gap-1.5">
                      <Paperclip size={13} className="text-[#8E0E24]" /> Nota / Faktur &amp; Surat Jalan Supplier
                    </span>
                  </div>
                  {Array.isArray(detailHpItem.notaAttachments) && detailHpItem.notaAttachments.length > 0 ? (
                    <div className="border border-[#E5E7EB] rounded-xl divide-y divide-[#E5E7EB] max-h-40 overflow-y-auto">
                      {detailHpItem.notaAttachments.map((att, idx) => (
                        <div key={att.id || idx} className="p-2.5 flex items-center justify-between gap-2 text-xs">
                          <div className="min-w-0">
                            <div className="font-bold text-[#111827] truncate">{att.label || "Nota Supplier"}</div>
                            <div className="text-[11px] text-[#6B7280] truncate">{att.fileName || "Lampiran"}</div>
                          </div>
                          <button
                            type="button"
                            onClick={async () => {
                              setNotaUploadErr("");
                              try {
                                await openAuthenticatedPdf(att.url);
                              } catch (err) {
                                setNotaUploadErr(err?.message || "Gagal membuka file lampiran.");
                              }
                            }}
                            className="btn-secondary py-1 px-2.5 text-[11px] shrink-0"
                          >
                            <Eye size={12} /> Lihat / Unduh
                          </button>
                        </div>
                      ))}
                    </div>
                  ) : (
                    <div className="p-3 rounded-xl bg-[#F9FAFB] border border-dashed border-[#D1D5DB] text-xs text-[#6B7280]">
                      Belum ada foto nota/faktur yang dilampirkan. Unggah di bawah agar tim keuangan bisa verifikasi sebelum pelunasan.
                    </div>
                  )}

                  <div className="p-3 rounded-xl bg-[#F9FAFB] border border-[#E5E7EB] space-y-2">
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                      <input
                        className="bento-input text-xs py-1.5"
                        placeholder="No. Faktur Supplier (opsional)"
                        value={notaNoFakturInput}
                        onChange={(e) => setNotaNoFakturInput(e.target.value)}
                      />
                      <input
                        className="bento-input text-xs py-1.5"
                        placeholder="Label Dokumen (mis. Nota Resmi)"
                        value={notaLabelInput}
                        onChange={(e) => setNotaLabelInput(e.target.value)}
                      />
                    </div>
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <label className={`btn-brand py-1.5 px-3 text-xs cursor-pointer ${notaUploading ? "opacity-60 pointer-events-none" : ""}`}>
                        {notaUploading ? <Loader2 size={13} className="animate-spin" /> : <Upload size={13} />}
                        <span>{notaUploading ? "Mengunggah..." : "+ Upload Foto Nota / Faktur"}</span>
                        <input
                          type="file"
                          accept="image/*,application/pdf"
                          className="hidden"
                          onChange={handleUploadHutangNota}
                          disabled={notaUploading}
                        />
                      </label>
                      <span className="text-[11px] text-[#6B7280]">Format foto JPG/PNG atau PDF (maks. 5 MB)</span>
                    </div>
                    {notaUploadErr && (
                      <div className="text-xs text-[#8E0E24] font-semibold">{notaUploadErr}</div>
                    )}
                  </div>
                </div>
              </>
            )}

            <div className="space-y-1.5">
              <div className="text-xs font-bold text-[#111827]">Riwayat Pembayaran</div>
              {Array.isArray(detailHpItem.riwayatPembayaran) && detailHpItem.riwayatPembayaran.length > 0 ? (
                <div className="divide-y divide-[#E5E7EB] border border-[#E5E7EB] rounded-xl max-h-52 overflow-y-auto">
                  {detailHpItem.riwayatPembayaran.map((rw, idx) => (
                    <div key={rw.id || idx} className="p-2.5 flex items-center justify-between gap-2 text-xs">
                      <div>
                        <div className="font-bold text-[#111827]">{rw.rekening || "Bank / Kas"}</div>
                        <div className="text-[11px] text-[#6B7280]">
                          {rw.tanggal ? fmtDateIndo(rw.tanggal) : "-"} · {rw.keterangan || "Pembayaran"}
                        </div>
                      </div>
                      <div className="font-extrabold num-mono text-emerald-700">
                        {fmtRp(rw.nominal || 0)}
                      </div>
                    </div>
                  ))}
                </div>
              ) : (
                <div className="p-3 rounded-xl bg-[#F9FAFB] border border-[#E5E7EB] text-xs text-[#6B7280]">
                  {detailHpItem.isLunas
                    ? `Tagihan telah lunas${detailHpItem.tglDibayar ? ` pada ${fmtDateIndo(detailHpItem.tglDibayar)}` : ""}.`
                    : "Belum ada cicilan/pembayaran tercatat."}
                </div>
              )}
            </div>

            <div className="flex justify-end">
              <button type="button" onClick={() => setDetailHpItem(null)} className="btn-secondary">
                Tutup
              </button>
            </div>
          </div>
        </div>
      )}

      <DocAttachmentsModal
        open={Boolean(attModalTx)}
        onClose={() => {
          setAttModalTx(null);
          setAttList([]);
        }}
        title={attModalTx ? `Dokumen Kas: ${attModalTx.description || attModalTx.keterangan || attModalTx.id}` : "Dokumen & Lampiran"}
        subtitle={
          attModalTx
            ? `${String(attModalTx.tanggal || attModalTx.date || "").slice(0, 10)} · ${attModalTx.rekening || ""} · ${fmtRp(attModalTx.nominal ?? attModalTx.amount ?? 0)}${attModalTx.noPo ? ` · Terhubung ke ${attModalTx.noPo}` : ""}`
            : ""
        }
        attachments={attList}
        loading={attLoading}
        canEdit
        onUploadFile={handleUploadTxAttachment}
        onDeleteAttachment={handleDeleteTxAttachment}
      />
    </div>
  );
}
