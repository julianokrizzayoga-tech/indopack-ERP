import { useState, useEffect, useRef, useMemo } from "react";
import { createPortal } from "react-dom";
import * as XLSX from "xlsx";
import { Package, AlertTriangle, CheckCircle2, Plus, RefreshCw, Download, Upload, X, QrCode, Printer, History, Truck, Trash2, Calculator, ChevronLeft, ChevronRight, ChevronDown, Eye, FileText, Building2, TrendingUp, TrendingDown, Pencil, Droplets, Layers, Search, Paperclip, Sparkles, Loader2, Camera, Calendar } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import { subscribeVpsSync } from "../../utils/vpsRealtime";
import { exportToExcel, exportCanvaBulkCreateCsv } from "../../utils/excelExport";
import { buildStockMasterRows, buildStockPerDayExportSheets } from "../../utils/stockExportHelper";
import { fmtDateDmy } from "../../utils/dateIndo";
import { buildQrLabelData, generateQrDataUrl, downloadSingleQrPng, openBulkQrPrintWindow } from "../../utils/qrLabelExport";
import { getEffectiveReorderPoint, classifyAbcInventory, extractBatchIdFromScan } from "../../utils/stockAnalytics";
import { parseStockWorkbook } from "../../utils/excelImportParser";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import SearchInput from "../shared/SearchInput";
import IndoDateInput from "../shared/IndoDateInput";
import ScrollableCategoryPicker from "../shared/ScrollableCategoryPicker";
import AdminBomManager from "./AdminBomManager";
import CategoryDonutChart from "../shared/CategoryDonutChart";
import { DocLightboxModal } from "../shared/DocLightboxModal";
import DocAttachmentsModal, { uploadPoDocumentBinary } from "../shared/DocAttachmentsModal";
import ReceivePoDrawer from "./ReceivePoDrawer";
import BatchStockOutDrawer from "./BatchStockOutDrawer";
import SupplierProfileDrawer, { SUPPLIER_CATEGORIES, normalizeSupplyCategories } from "./SupplierProfileDrawer";
import PeriodFilterBar from "../shared/PeriodFilterBar";
import { getPeriodLabel, isTodayDate, matchPeriodDate } from "../../utils/periodFilter";

function classifyMacroCategory(p) {
  const hay = `${p?.category || ""} ${p?.kategori || ""} ${p?.name || p?.nama || ""}`;
  if (/tutup|\blid\b|\bcap\b/i.test(hay)) return "TUTUP";
  if (/tinta|lakban|kardus|\bdus\b|plastik|bahan|sedotan|straw|sleeve/i.test(hay)) return "BAHAN";
  return "BODY";
}

const CORE_MATERIAL_FILTERS = ["PP", "PET", "PP Inject", "Paper", "Tutup / Lid"];

function detectSkuMaterial(p) {
  const rawMat = String(p?.material || "").trim();
  const macro = classifyMacroCategory(p);
  const hay = `${rawMat} ${p?.category || ""} ${p?.kategori || ""} ${p?.name || p?.nama || ""} ${p?.sku || p?.kodeBarang || ""}`;
  if (macro === "TUTUP" || /\blid\b|tutup|\bcap\b/i.test(rawMat)) return "Tutup / Lid";
  if (/pp[\s_-]*inj|inject|injeksi/i.test(hay)) return "PP Inject";
  if (/\bpet\b|cup\s*pet/i.test(hay)) return "PET";
  if (/paper|kertas|kraft|hot\s*cup/i.test(hay)) return "Paper";
  if (/\bpp\b|cup\s*pp|polypropylene/i.test(hay)) return "PP";
  if (rawMat && !["-", "umum", "lainnya", "other"].includes(rawMat.toLowerCase())) return rawMat;
  return macro === "BAHAN" ? "Bahan" : "Lainnya";
}

function materialBadgeClass(mat) {
  switch (mat) {
    case "PP":
      return "bg-[#FDF2F4] text-[#8E0E24] border border-[#F5C2C7] dark:bg-[#8E0E24]/20 dark:text-[#FCA5A5] dark:border-[#8E0E24]/40";
    case "PET":
      return "bg-[#EFF6FF] text-[#1D4ED8] border border-[#BFDBFE] dark:bg-[#1E3A8A]/30 dark:text-[#93C5FD] dark:border-[#1D4ED8]/40";
    case "PP Inject":
      return "bg-[#F5F3FF] text-[#6D28D9] border border-[#DDD6FE] dark:bg-[#4C1D95]/30 dark:text-[#C4B5FD] dark:border-[#6D28D9]/40";
    case "Paper":
      return "bg-[#FFFBEB] text-[#B45309] border border-[#FDE68A] dark:bg-[#78350F]/30 dark:text-[#FCD34D] dark:border-[#B45309]/40";
    case "Tutup / Lid":
      return "bg-[#ECFDF3] text-[#0C844B] border border-[#BBF7D0] dark:bg-[#064E3B]/30 dark:text-[#6EE7B7] dark:border-[#0C844B]/40";
    default:
      return "bg-[#F2F4F7] text-[#4B5563] border border-[#E5E7EB] dark:bg-[#1F2937] dark:text-[#D1D5DB] dark:border-[#374151]";
  }
}

function materialShortLabel(mat) {
  return mat === "Tutup / Lid" ? "Lid" : mat;
}

function findCompatibleCounterparts(sku, allProducts) {
  if (!sku || !Array.isArray(allProducts)) return [];
  const cat = classifyMacroCategory(sku);
  if (cat === "BAHAN") return [];
  const targetCat = cat === "BODY" ? "TUTUP" : "BODY";
  const hay = `${sku.size || ""} ${sku.name || sku.nama || ""}`.toLowerCase();
  const sizeTokens = hay.match(/\d+(?:\.\d+)?\s*(?:oz|ml|mm)|pet|pp|oval|datar|dome/gi) || [];
  const pool = allProducts.filter((p) => p.id !== sku.id && classifyMacroCategory(p) === targetCat);
  return pool
    .map((p) => {
      const pHay = `${p.size || ""} ${p.name || p.nama || ""}`.toLowerCase();
      const score = sizeTokens.reduce((acc, tok) => (pHay.includes(tok.trim()) ? acc + 1 : acc), 0);
      return { p, score };
    })
    .sort((a, b) => b.score - a.score)
    .slice(0, 4)
    .map((x) => x.p);
}

function loadHppRecipes() {
  try {
    const raw = localStorage.getItem("indopack_hpp_recipes");
    if (raw) {
      const parsed = JSON.parse(raw);
      if (parsed && typeof parsed === "object") return parsed;
    }
  } catch {
    // ignore
  }
  return {};
}

const DEFAULT_SUPPLIERS = [];

function loadSuppliers() {
  try {
    const raw = localStorage.getItem("indopack_suppliers");
    if (raw) {
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed)) return parsed;
    }
  } catch {
    // ignore storage error
  }
  return DEFAULT_SUPPLIERS;
}

function parseDusQrInput(raw) {
  const txt = String(raw || "").trim();
  if (!txt) return { sku: "", isi: 1000 };
  try {
    const obj = JSON.parse(txt);
    if (obj && typeof obj === "object") {
      return { sku: String(obj.sku || obj.id || "").trim(), isi: Number(obj.isi) || 1000 };
    }
  } catch {
    // Plain barcode / SKU string
  }
  return { sku: txt, isi: 1000 };
}

const DEFAULT_SKU_SPEC_OPTIONS = {
  category: ["Body", "Tutup", "Tinta & Bahan", "CUP PP", "CUP PET", "CUP PAPER", "LID"],
  material: ["PP", "PET", "Paper", "PE", "PP Injection"],
  brand: ["Starindo", "PLP", "ASB", "STR", "BEST", "WNG", "VCT"],
  model: ["Datar", "Oval", "Shoufle", "Bowl", "Flat Lid", "Dome Lid", "Strawless Lid"],
  size: ["8 oz", "12 oz", "14 oz", "16 oz", "18 oz", "22 oz", "500 ml", "92 mm"],
  color: ["Bening", "Putih", "Hitam", "Kraft", "Frosted"],
};

function loadSkuSpecStore(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (parsed && typeof parsed === "object") return { ...fallback, ...parsed };
    }
  } catch {}
  return fallback;
}

export default function AdminStockTab({
  userRole = "Owner",
  onOpenImportWizard = null,
  initialSubTab = "MASTER",
  standaloneMode = false,
}) {
  const normRole = String(userRole || "").trim().toLowerCase();
  const isOperator = ["operator", "warehouse staff", "staff", "kasir", "gudang"].includes(normRole);
  const [search, setSearch] = useState("");
  const [stockFilter, setStockFilter] = useState("SEMUA"); // SEMUA | BODY | TUTUP | BAHAN | KRITIS
  const [materialFilter, setMaterialFilter] = useState("SEMUA"); // SEMUA | PP | PET | PP Inject | Paper | Tutup / Lid | custom
  const [dimFilter, setDimFilter] = useState("SEMUA"); // SEMUA | BELUM | BODY | TUTUP
  const [dimSearch, setDimSearch] = useState("");
  const [dimDrafts, setDimDrafts] = useState({});
  const [dimSavingId, setDimSavingId] = useState(null);
  const [dimSavedId, setDimSavedId] = useState(null);
  const [ioMenuOpen, setIoMenuOpen] = useState(false);
  const ioMenuRef = useRef(null);
  const [headerSlotEl, setHeaderSlotEl] = useState(null);
  useEffect(() => {
    setHeaderSlotEl(document.getElementById("gudang-header-actions"));
  }, []);
  useEffect(() => {
    if (!ioMenuOpen) return undefined;
    const onDocClick = (e) => {
      if (ioMenuRef.current && !ioMenuRef.current.contains(e.target)) setIoMenuOpen(false);
    };
    document.addEventListener("mousedown", onDocClick);
    return () => document.removeEventListener("mousedown", onDocClick);
  }, [ioMenuOpen]);

  // Goods Issue (Pemakaian Tinta & Bahan) + Master Aset Screen Sablon Customer
  const [isGoodsIssueOpen, setIsGoodsIssueOpen] = useState(false);
  const [goodsIssueForm, setGoodsIssueForm] = useState({
    productId: "",
    qty: 1,
    unitLabel: "Kaleng",
    woRef: "",
    notes: "",
  });
  const [goodsIssueBusy, setGoodsIssueBusy] = useState(false);
  const [goodsIssueMsg, setGoodsIssueMsg] = useState("");

  const [isScreensOpen, setIsScreensOpen] = useState(false);
  const [customerScreens, setCustomerScreens] = useState([]);
  const [screensCustomers, setScreensCustomers] = useState([]);
  const [screensLoading, setScreensLoading] = useState(false);
  const [screenSearch, setScreenSearch] = useState("");
  const [showNewScreenForm, setShowNewScreenForm] = useState(false);
  const [screenMsg, setScreenMsg] = useState("");
  const [newScreenForm, setNewScreenForm] = useState({
    customerId: "",
    customerName: "",
    namaLogo: "",
    ukuranCup: "16 oz Oval",
    lokasiRak: "",
    statusKondisi: "SIAP_PAKAI",
    blankScreenProductId: "",
    catatan: "",
  });

  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(25);
  const normalizeSubTab = (t) => (t === "LOKASI_SUPPLIER" ? "SUPPLIER_PO" : (t || "MASTER"));
  const [tab, setTab] = useState(() => normalizeSubTab(initialSubTab)); // MASTER | HPP | OPNAME | DIMENSI_DUS | SUPPLIER_PO
  useEffect(() => {
    if (initialSubTab) setTab(normalizeSubTab(initialSubTab));
  }, [initialSubTab]);
  const [hppRecipes, setHppRecipes] = useState(loadHppRecipes);
  const [selectedHppCustomer, setSelectedHppCustomer] = useState("STANDAR");
  const [editHppTarget, setEditHppTarget] = useState(null);
  const [hppForm, setHppForm] = useState({
    modalCup: 0,
    biayaTutup: 0,
    biayaSablon: 35,
    biayaOngkir: 15,
    biayaTambahan: 0,
    targetMargin: 25,
    hargaJual: 0
  });
  const [products, setProducts] = useState([]);
  const [loading, setLoading] = useState(true);
  const [opnameInput, setOpnameInput] = useState({});
  const [scanCode, setScanCode] = useState("");
  const [scanStatus, setScanStatus] = useState("");
  const [qrProduct, setQrProduct] = useState(null);
  const [qrDataUrl, setQrDataUrl] = useState("");
  const [qrBulkBusy, setQrBulkBusy] = useState(false);
  const [isDailyStockExportOpen, setIsDailyStockExportOpen] = useState(false);
  const [exportDailyDate, setExportDailyDate] = useState(() => new Date().toISOString().slice(0, 10));
  const [workOrders, setWorkOrders] = useState([]);
  const [selectedBatchWo, setSelectedBatchWo] = useState("");

  useEffect(() => {
    let cancelled = false;
    if (!qrProduct) {
      setQrDataUrl("");
      return;
    }
    const { qrPayload } = buildQrLabelData(qrProduct, selectedBatchWo, workOrders[0]?.id);
    generateQrDataUrl(qrPayload, 260)
      .then((url) => {
        if (!cancelled) setQrDataUrl(url);
      })
      .catch(() => {
        if (!cancelled) setQrDataUrl("");
      });
    return () => {
      cancelled = true;
    };
  }, [qrProduct, selectedBatchWo, workOrders]);
  const [invoices, setInvoices] = useState([]);
  const [logs, setLogs] = useState([]);
  const [selectedSkuId, setSelectedSkuId] = useState(null);
  const [stockCardProduct, setStockCardProduct] = useState(null);
  const [stockCardTab, setStockCardTab] = useState("MASUK_PO"); // MASUK_PO | HARGA_BELI | MUTASI_SEMUA
  const [skuHistory, setSkuHistory] = useState({ receipts: [], priceHistory: [] });
  const [skuHistoryLoading, setSkuHistoryLoading] = useState(false);
  const [stockAdj, setStockAdj] = useState({ type: "in", qty: 500, reason: "Penyesuaian Kartu Stok FIFO", reasonCode: "GAGAL_SABLON" });
  const [stockAdjBusy, setStockAdjBusy] = useState(false);
  const [abcFilter, setAbcFilter] = useState("ALL"); // ALL | DUE | A | B | C
  const [batchTraceOpen, setBatchTraceOpen] = useState(false);
  const [batchTraceQuery, setBatchTraceQuery] = useState("");
  const [batchTraceResult, setBatchTraceResult] = useState(null);
  const [batchTraceLoading, setBatchTraceLoading] = useState(false);
  const [batchTraceError, setBatchTraceError] = useState("");
  const [purchaseOrders, setPurchaseOrders] = useState([]);
  const poSectionRef = useRef(null);
  const [poTab, setPoTab] = useState("AKTIF"); // AKTIF | RIWAYAT
  const [poSearch, setPoSearch] = useState("");
  const [poPayFilter, setPoPayFilter] = useState("ALL"); // ALL | PREPAID | TEMPO
  const [poRiwayatPeriod, setPoRiwayatPeriod] = useState("today");
  const [poRiwayatCustom, setPoRiwayatCustom] = useState({ start: "", end: "" });
  const [isBatchOutOpen, setIsBatchOutOpen] = useState(false);
  const [supplierDirectory, setSupplierDirectory] = useState([]);
  const [suppliers, setSuppliers] = useState(loadSuppliers);
  const [inlineSupOpen, setInlineSupOpen] = useState(false);
  const [inlineSupForm, setInlineSupForm] = useState({
    name: "",
    supplyCategories: ["Cup PP"],
    kategoriPemasok: "Cup PP",
    picName: "",
    picRole: "Sales",
    phone: "",
    email: "",
    address: "",
    city: "",
    npwp: "",
    statusPkp: "PKP",
    terminDefault: "tempo14",
    bankName: "BCA",
    bankAcc: "",
    nameAcc: "",
  });
  const [poDrawerState, setPoDrawerState] = useState({ open: false, mode: "TERIMA_PO", po: null, receiptId: null, matchData: null });
  const [poMatchModal, setPoMatchModal] = useState({ open: false, busy: false, error: "", result: null, uploadedDoc: null });
  const [poAttModal, setPoAttModal] = useState({ po: null, list: [], loading: false });
  const [supplierProfileName, setSupplierProfileName] = useState("");
  const [previewDoc, setPreviewDoc] = useState(null);
  const [isReorderOpen, setIsReorderOpen] = useState(false);
  const [reorderList, setReorderList] = useState([]);
  const [reorderMsg, setReorderMsg] = useState("");
  const [lokasiStok, setLokasiStok] = useState(null);
  const [isNewSkuOpen, setIsNewSkuOpen] = useState(false);
  const [editingSkuId, setEditingSkuId] = useState(null);
  const [newSkuForm, setNewSkuForm] = useState({
    sku: "", name: "", size: "16 oz", category: "Body", material: "PP", brand: "ASB", model: "Oval", color: "Bening",
    price: 750, costPrice: 480, stock: 5000, minStock: 1000, leadTimeDays: 7, isiPerDus: 1000, isiPerSlop: 50, panjangCm: 42, lebarCm: 36, tinggiCm: 48, gramasiPcs: 8, beratDusKg: 8.6
  });
  const [supplierCompareQ, setSupplierCompareQ] = useState("");
  const [supplierCompareRows, setSupplierCompareRows] = useState([]);
  const [supplierCompareLoading, setSupplierCompareLoading] = useState(false);

  const handleCompareSuppliers = async (e) => {
    e?.preventDefault?.();
    setSupplierCompareLoading(true);
    try {
      const q = encodeURIComponent(supplierCompareQ.trim());
      const res = await fetchStoreApi(`/purchase-orders/compare-suppliers${q ? `?sku=${q}` : ""}`);
      if (res?.success) setSupplierCompareRows(Array.isArray(res.data) ? res.data : []);
    } finally {
      setSupplierCompareLoading(false);
    }
  };
  const [skuSpecOptions, setSkuSpecOptions] = useState(() =>
    loadSkuSpecStore("indopack_sku_spec_options", DEFAULT_SKU_SPEC_OPTIONS)
  );
  const [skuSpecDeleted, setSkuSpecDeleted] = useState(() =>
    loadSkuSpecStore("indopack_sku_spec_deleted", { category: [], material: [], brand: [], model: [], size: [], color: [] })
  );

  // Auto-learn spesifikasi SKU yang sering berulang dari katalog products
  useEffect(() => {
    if (!products.length) return;
    const keys = ["category", "material", "brand", "model", "size", "color"];
    const deletedSets = Object.fromEntries(
      keys.map((k) => [k, new Set((skuSpecDeleted[k] || []).map((x) => x.toLowerCase()))])
    );
    setSkuSpecOptions((prev) => {
      let changed = false;
      const next = { ...prev };
      for (const k of keys) {
        const counts = new Map();
        for (const p of products) {
          const val = String(p?.[k] || "").trim();
          if (val && val !== "-") counts.set(val, (counts.get(val) || 0) + 1);
        }
        const existingLower = new Set((prev[k] || []).map((x) => x.toLowerCase()));
        const additions = Array.from(counts.entries())
          .filter(([v, c]) => c >= 2 && !deletedSets[k].has(v.toLowerCase()) && !existingLower.has(v.toLowerCase()))
          .map(([v]) => v);
        if (additions.length > 0) {
          next[k] = [...additions, ...(prev[k] || [])];
          changed = true;
        }
      }
      if (!changed) return prev;
      try { localStorage.setItem("indopack_sku_spec_options", JSON.stringify(next)); } catch {}
      return next;
    });
  }, [products, skuSpecDeleted]);

  const addSkuSpecOption = (field, val) => {
    const clean = String(val || "").trim();
    if (!clean) return;
    setSkuSpecDeleted((prev) => {
      const next = { ...prev, [field]: (prev[field] || []).filter((x) => x.toLowerCase() !== clean.toLowerCase()) };
      try { localStorage.setItem("indopack_sku_spec_deleted", JSON.stringify(next)); } catch {}
      return next;
    });
    setSkuSpecOptions((prev) => {
      const list = prev[field] || [];
      if (list.some((x) => x.toLowerCase() === clean.toLowerCase())) return prev;
      const next = { ...prev, [field]: [clean, ...list] };
      try { localStorage.setItem("indopack_sku_spec_options", JSON.stringify(next)); } catch {}
      return next;
    });
  };

  const deleteSkuSpecOption = (field, val) => {
    setSkuSpecDeleted((prev) => {
      const cur = prev[field] || [];
      const next = { ...prev, [field]: cur.includes(val) ? cur : [...cur, val] };
      try { localStorage.setItem("indopack_sku_spec_deleted", JSON.stringify(next)); } catch {}
      return next;
    });
    setSkuSpecOptions((prev) => {
      const next = { ...prev, [field]: (prev[field] || []).filter((x) => x !== val) };
      try { localStorage.setItem("indopack_sku_spec_options", JSON.stringify(next)); } catch {}
      return next;
    });
  };
  const [isImportExcelOpen, setIsImportExcelOpen] = useState(false);
  const [importPreviewRows, setImportPreviewRows] = useState([]);
  const [importSheetName, setImportSheetName] = useState("");
  const [importBusy, setImportBusy] = useState(false);
  const [importMsg, setImportMsg] = useState("");

  const handleParseStockExcel = async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setImportMsg("Membaca file Excel stok...");
    try {
      const buf = await file.arrayBuffer();
      const wb = XLSX.read(buf, { type: "array" });
      const parsed = parseStockWorkbook(XLSX, wb);
      if (!parsed.items.length) {
        setImportPreviewRows([]);
        setImportSheetName("");
        setImportMsg("Tidak ditemukan tabel stok yang dikenali (butuh kolom Item/Nama & Stok/Kategori).");
        return;
      }
      setImportSheetName(parsed.sheetName);
      setImportPreviewRows(parsed.items);
      setImportMsg(
        `Sheet "${parsed.sheetName}": ${parsed.items.length} SKU terbaca (${parsed.totalPcs.toLocaleString("id-ID")} pcs · Nilai Rp ${parsed.totalValue.toLocaleString("id-ID")}).`
      );
    } catch {
      setImportMsg("Gagal membaca file Excel. Pastikan berformat .xlsx atau .xls yang valid.");
    }
  };

  const handleCommitStockExcel = async () => {
    if (!importPreviewRows.length || importBusy) return;
    setImportBusy(true);
    let created = 0;
    let updated = 0;
    try {
      for (const item of importPreviewRows) {
        const existing = products.find(
          (p) =>
            String(p.sku || "").trim().toLowerCase() === item.sku.toLowerCase() ||
            String(p.name || "").trim().toLowerCase() === item.name.toLowerCase()
        );
        if (existing) {
          const res = await fetchStoreApi(`/products/${encodeURIComponent(existing.id)}`, {
            method: "PUT",
            body: JSON.stringify({ ...existing, ...item }),
          });
          if (res?.success) updated += 1;
        } else {
          const res = await fetchStoreApi("/products", {
            method: "POST",
            body: JSON.stringify(item),
          });
          if (res?.success) created += 1;
        }
      }
      setImportMsg(`Impor selesai: ${created} SKU baru ditambahkan, ${updated} SKU diperbarui.`);
      await load();
      setIsImportExcelOpen(false);
      setImportPreviewRows([]);
    } finally {
      setImportBusy(false);
    }
  };

  const load = async () => {
    setLoading(true);
    try {
      const [res, poRes, wRes, lokRes, rRes, iRes, lRes, hppRes, supDirRes] = await Promise.all([
        fetchStoreApi("/products"),
        fetchStoreApi("/purchase-orders"),
        fetchStoreApi("/work-orders"),
        fetchStoreApi("/work-orders/lokasi-stok"),
        isOperator ? Promise.resolve(null) : fetchStoreApi("/reordering-rules"),
        isOperator ? Promise.resolve(null) : fetchStoreApi("/invoices"),
        isOperator ? Promise.resolve(null) : fetchStoreApi("/logs"),
        isOperator ? Promise.resolve(null) : fetchStoreApi("/resep-hpp"),
        isOperator ? Promise.resolve(null) : fetchStoreApi("/purchase-orders/suppliers")
      ]);
      if (res?.success) setProducts(res.data || []);
      if (poRes?.success) setPurchaseOrders(poRes.data || []);
      if (rRes?.success) setReorderList(rRes.data || []);
      if (wRes?.success) setWorkOrders(wRes.data || []);
      if (iRes?.success) setInvoices(iRes.data || []);
      if (lRes?.success) setLogs(lRes.data || []);
      if (lokRes?.success) setLokasiStok(lokRes.data || null);
      if (hppRes?.success && Array.isArray(hppRes.data)) {
        const mapped = {};
        hppRes.data.forEach((row) => {
          const ck = String(row.customerKey || "STANDAR");
          const sku = String(row.sku || "");
          if (!sku) return;
          if (!mapped[ck]) mapped[ck] = {};
          mapped[ck][sku] = {
            modalCup: Number(row.modalCup ?? row.hargaCupPolos ?? 0),
            biayaTutup: Number(row.biayaTutup ?? row.hargaTutup ?? 0),
            biayaSablon: Number(row.biayaSablon ?? row.jasaSablon ?? 35),
            biayaOngkir: Number(row.biayaOngkir ?? row.overhead ?? 15),
            biayaTambahan: Number(row.biayaTambahan ?? row.biayaTinta ?? 0),
            targetMargin: Number(row.targetMargin ?? 25),
            hargaJual: Number(row.hargaJual ?? 0)
          };
        });
        if (Object.keys(mapped).length > 0) {
          setHppRecipes(mapped);
          try {
            localStorage.setItem("indopack_hpp_recipes", JSON.stringify(mapped));
          } catch {
            // ignore
          }
        }
      }
      if (supDirRes?.success && Array.isArray(supDirRes.data)) {
        setSupplierDirectory(supDirRes.data);
        const names = supDirRes.data.map((s) => s.name).filter(Boolean);
        setSuppliers(names);
        try {
          localStorage.setItem("indopack_suppliers", JSON.stringify(names));
        } catch {
          // ignore
        }
      }
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    if (!stockCardProduct) {
      setSkuHistory({ receipts: [], priceHistory: [] });
      return;
    }
    let active = true;
    const skuRef = stockCardProduct.id || stockCardProduct.sku || stockCardProduct.kodeBarang;
    setStockCardTab("MASUK_PO");
    setSkuHistoryLoading(true);
    fetchStoreApi(`/purchase-orders/sku-history/${encodeURIComponent(skuRef)}`)
      .then((res) => {
        if (!active) return;
        if (res?.success && res.data) {
          setSkuHistory({
            receipts: res.data.receipts || [],
            priceHistory: res.data.priceHistory || []
          });
        } else {
          setSkuHistory({ receipts: [], priceHistory: [] });
        }
      })
      .finally(() => {
        if (active) setSkuHistoryLoading(false);
      });
    return () => {
      active = false;
    };
  }, [stockCardProduct]);

  const handleGenerateDraftPo = async () => {
    const res = await fetchStoreApi("/reordering-rules/generate-po", { method: "POST", body: JSON.stringify({}) });
    if (res?.success) {
      setReorderMsg(`Berhasil membuat ${(res.data || []).length} Draft PO otomatis.`);
      load();
    } else {
      setReorderMsg(res?.error || "Gagal membuat Draft PO.");
    }
  };

  useEffect(() => {
    load();
    return subscribeVpsSync(["products", "purchaseOrders", "workOrders", "customers", "invoices"], () => load());
  }, []);

  useEffect(() => {
    setPage(1);
  }, [search, stockFilter, materialFilter, abcFilter, pageSize]);

  const baseFiltered = products.filter((p) => {
    if (stockFilter === "KRITIS" && (Number(p.stock) || 0) > getEffectiveReorderPoint(p)) return false;
    if ((stockFilter === "BODY" || stockFilter === "TUTUP" || stockFilter === "BAHAN") && classifyMacroCategory(p) !== stockFilter) {
      return false;
    }
    if (!search.trim()) return true;
    const q = search.toLowerCase();
    return (
      (p.name || p.nama || "").toLowerCase().includes(q) ||
      (p.sku || p.kodeBarang || "").toLowerCase().includes(q) ||
      (p.category || p.material || "").toLowerCase().includes(q) ||
      detectSkuMaterial(p).toLowerCase().includes(q) ||
      (p.size || "").toLowerCase().includes(q)
    );
  });

  const customMaterials = Array.from(
    new Set(
      products
        .map((p) => detectSkuMaterial(p))
        .filter((m) => m && !CORE_MATERIAL_FILTERS.includes(m) && m !== "Lainnya" && m !== "Bahan")
    )
  ).sort();
  const materialFilterOptions = [...CORE_MATERIAL_FILTERS, ...customMaterials];

  const filtered = baseFiltered.filter((p) => {
    if (materialFilter === "SEMUA") return true;
    return detectSkuMaterial(p) === materialFilter;
  });

  const handleSaveInlineDimension = async (p) => {
    const draft = dimDrafts[p.id] || {};
    const isiPerDus = Math.max(1, Number(draft.isiPerDus ?? p.isiPerDus ?? 1000) || 1000);
    const panjangCm = Math.max(0, Number(draft.panjangCm ?? p.panjangCm ?? p.lengthCm ?? 0) || 0);
    const lebarCm = Math.max(0, Number(draft.lebarCm ?? p.lebarCm ?? p.widthCm ?? 0) || 0);
    const tinggiCm = Math.max(0, Number(draft.tinggiCm ?? p.tinggiCm ?? p.heightCm ?? 0) || 0);
    setDimSavingId(p.id);
    try {
      const res = await fetchStoreApi(`/products/${p.id}`, {
        method: "PUT",
        body: JSON.stringify({
          isiPerDus,
          panjangCm,
          lebarCm,
          tinggiCm,
          lengthCm: panjangCm,
          widthCm: lebarCm,
          heightCm: tinggiCm,
        }),
      });
      if (res?.success) {
        setDimSavedId(p.id);
        setDimDrafts((prev) => {
          const next = { ...prev };
          delete next[p.id];
          return next;
        });
        await load();
        setTimeout(() => {
          setDimSavedId((cur) => (cur === p.id ? null : cur));
        }, 2000);
      }
    } finally {
      setDimSavingId(null);
    }
  };

  const totalPages = Math.max(1, Math.ceil(filtered.length / pageSize));
  const safePage = Math.min(page, totalPages);
  const paginatedRows = filtered.slice((safePage - 1) * pageSize, safePage * pageSize);

  const handleOpname = async (p) => {
    const rawVal = opnameInput[p.id];
    const target = rawVal !== undefined && rawVal !== "" ? parseInt(rawVal, 10) : Number(p.stock) || 0;
    if (Number.isNaN(target)) return;
    const diff = target - (Number(p.stock) || 0);
    await fetchStoreApi(`/products/${p.id}/stock`, {
      method: "POST",
      body: JSON.stringify({
        quantityChange: diff,
        type: diff >= 0 ? "in" : "out",
        movementType: "OPNAME",
        reason: diff === 0 ? "Stok Opname Fisik Web (Sesuai)" : "Stok Opname Fisik Web",
      })
    });
    setOpnameInput((prev) => ({ ...prev, [p.id]: "" }));
    load();
  };

  const handleTraceBatch = async (rawVal) => {
    const cleanBatch = extractBatchIdFromScan(rawVal ?? batchTraceQuery);
    if (!cleanBatch) {
      setBatchTraceError("Masukkan atau scan kode Batch / WO / QR terlebih dahulu.");
      setBatchTraceResult(null);
      return;
    }
    setBatchTraceQuery(cleanBatch);
    setBatchTraceLoading(true);
    setBatchTraceError("");
    try {
      const res = await fetchStoreApi(`/products/trace-batch/${encodeURIComponent(cleanBatch)}`);
      if (res?.success) {
        setBatchTraceResult(res.data || null);
      } else {
        setBatchTraceError(res?.message || "Gagal melacak batch.");
        setBatchTraceResult(null);
      }
    } catch (err) {
      setBatchTraceError(err?.message || "Gagal melacak batch.");
      setBatchTraceResult(null);
    } finally {
      setBatchTraceLoading(false);
    }
  };

  const openPoDrawer = (mode = "TERIMA_PO", po = null, receiptId = null, matchData = null) => {
    setPoDrawerState({ open: true, mode, po, receiptId, matchData });
  };

  const handleMatchDoFile = async (e) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    if (file.size > 5 * 1024 * 1024) {
      setPoMatchModal((prev) => ({ ...prev, error: "Ukuran berkas maksimal 5 MB." }));
      return;
    }
    setPoMatchModal((prev) => ({ ...prev, busy: true, error: "", result: null, uploadedDoc: null }));
    try {
      const dataUrl = await new Promise((resolve, reject) => {
        const r = new FileReader();
        r.onload = () => resolve(String(r.result || ""));
        r.onerror = () => reject(new Error("Gagal membaca file dokumen."));
        r.readAsDataURL(file);
      });
      const [matchRes, upRes] = await Promise.all([
        fetchStoreApi("/purchase-orders/match-document", {
          method: "POST",
          body: JSON.stringify({ imageBase64: dataUrl, mimeType: file.type || "image/jpeg", fileName: file.name }),
        }),
        uploadPoDocumentBinary(file, "surat_jalan").catch(() => null),
      ]);
      if (!matchRes?.success || !matchRes.data) {
        throw new Error(matchRes?.error || "AI gagal menganalisa Surat Jalan.");
      }
      setPoMatchModal((prev) => ({
        ...prev,
        busy: false,
        result: matchRes.data,
        uploadedDoc: upRes?.meta || null,
      }));
    } catch (err) {
      setPoMatchModal((prev) => ({ ...prev, busy: false, error: err.message || "Gagal mencocokkan Surat Jalan." }));
    }
  };

  const openPoAttachmentsModal = async (po) => {
    setPoAttModal({ po, list: [], loading: true });
    try {
      const res = await fetchStoreApi(`/purchase-orders/${encodeURIComponent(po.id)}/attachments`);
      setPoAttModal({ po, list: res?.success ? (res.data || []) : [], loading: false });
    } catch {
      setPoAttModal({ po, list: [], loading: false });
    }
  };

  const handleUploadPoAttachment = async (file, docType, label) => {
    if (!poAttModal.po) return;
    const catMap = {
      SURAT_JALAN: "surat_jalan",
      FAKTUR_RESMI: "faktur_supplier",
      PI_INVOICE: "pi_invoice",
      BUKTI_TRANSFER: "bukti_transfer",
      NOTA_ONGKIR: "nota_ongkir",
    };
    const up = await uploadPoDocumentBinary(file, catMap[docType] || "dokumen_lain");
    const res = await fetchStoreApi(`/purchase-orders/${encodeURIComponent(poAttModal.po.id)}/attachments`, {
      method: "POST",
      body: JSON.stringify({
        docType,
        label,
        poDocId: up.poDocId,
        fileName: up.fileName,
        mimeType: up.mimeType,
      }),
    });
    if (!res?.success) throw new Error(res?.error || "Gagal menyimpan lampiran PO.");
    setPoAttModal((prev) => ({ ...prev, list: res.data || [] }));
    load();
  };

  const handleDeletePoAttachment = async (att) => {
    if (!poAttModal.po || !att?.id) return;
    const res = await fetchStoreApi(
      `/purchase-orders/${encodeURIComponent(poAttModal.po.id)}/attachments/${encodeURIComponent(att.id)}`,
      { method: "DELETE" }
    );
    if (!res?.success) throw new Error(res?.error || "Gagal menghapus lampiran PO.");
    setPoAttModal((prev) => ({ ...prev, list: res.data || [] }));
    load();
  };

  const handleDeletePo = async (po) => {
    if (!po?.id) return;
    const isPrepaidPaid = String(po.paymentMode || "").toUpperCase() === "PREPAID_CBD" && Boolean(po.prepaidTransactionId);
    const msg = isPrepaidPaid
      ? `Hapus PO ${po.noPo || po.id}? Transaksi Cashflow Prepaid (${po.rekeningBayar || "Bank"}) juga akan otomatis di-Void dan jurnalnya dibalik.`
      : `Hapus PO ${po.noPo || po.id} (${po.supplier || "Supplier"}) secara permanen?`;
    if (!window.confirm(msg)) return;
    const res = await fetchStoreApi(`/purchase-orders/${encodeURIComponent(po.id)}`, {
      method: "DELETE",
    });
    if (!res?.success) {
      window.alert(res?.error || "Gagal menghapus PO.");
      return;
    }
    load();
  };

  const handleSaveInlineSupplier = async (e) => {
    e.preventDefault();
    const clean = inlineSupForm.name.trim();
    if (!clean) return;
    const supplyCategories =
      Array.isArray(inlineSupForm.supplyCategories) && inlineSupForm.supplyCategories.length > 0
        ? inlineSupForm.supplyCategories
        : ["Cup PP"];
    const payloadMeta = {
      ...inlineSupForm,
      name: clean,
      supplyCategories,
      kategoriPemasok: supplyCategories.join(", "),
    };
    try {
      const raw = localStorage.getItem("indopack_supplier_master_meta");
      const map = raw ? JSON.parse(raw) : {};
      map[clean.toLowerCase()] = payloadMeta;
      localStorage.setItem("indopack_supplier_master_meta", JSON.stringify(map));
    } catch {
      // ignore
    }
    const res = await fetchStoreApi("/purchase-orders/suppliers", {
      method: "POST",
      body: JSON.stringify(payloadMeta),
    });
    if (res?.success) {
      setInlineSupForm({
        name: "",
        supplyCategories: ["Cup PP"],
        kategoriPemasok: "Cup PP",
        picName: "",
        picRole: "Sales",
        phone: "",
        email: "",
        address: "",
        city: "",
        npwp: "",
        statusPkp: "PKP",
        terminDefault: "tempo14",
        bankName: "BCA",
        bankAcc: "",
        nameAcc: "",
      });
      setInlineSupOpen(false);
      load();
    }
  };

  const handleExport = () => {
    const todayDmy = fmtDateDmy(new Date().toISOString().slice(0, 10));
    exportToExcel(`stok-gudang-indopack-${todayDmy}.xlsx`, [
      {
        name: "Master Stok",
        rows: buildStockMasterRows(products, { includeCost: !isOperator })
      }
    ]);
  };

  const handleExportPerDay = () => {
    const targetIso = exportDailyDate || new Date().toISOString().slice(0, 10);
    const dmy = fmtDateDmy(targetIso) || targetIso;
    const sheets = buildStockPerDayExportSheets(products, logs, targetIso, { includeCost: !isOperator });
    exportToExcel(`stok-per-hari-indopack-${dmy}.xlsx`, sheets);
    setIsDailyStockExportOpen(false);
  };

  const hppCustomers = Array.from(
    new Set(invoices.map((i) => String(i.customerName || "").trim()).filter(Boolean))
  ).sort();

  const getHppForProduct = (p, custKey = selectedHppCustomer) => {
    const skuKey = String(p.sku || p.kodeBarang || p.id);
    const custMap = hppRecipes[custKey] || {};
    const stdMap = hppRecipes.STANDAR || {};
    const saved = custMap[skuKey] || stdMap[skuKey];
    const defaultModal = Number(p.costPrice || Math.round((Number(p.price) || 0) * 0.68));
    const modalCup = Number(saved?.modalCup ?? defaultModal);
    const biayaTutup = Number(saved?.biayaTutup ?? 0);
    const biayaSablon = Number(saved?.biayaSablon ?? 35);
    const biayaOngkir = Number(saved?.biayaOngkir ?? 15);
    const biayaTambahan = Number(saved?.biayaTambahan ?? 0);
    const targetMargin = Number(saved?.targetMargin ?? 25);
    const hargaJual = Number(saved?.hargaJual ?? p.price ?? 0);
    const totalHpp = modalCup + biayaTutup + biayaSablon + biayaOngkir + biayaTambahan;
    const laba = hargaJual - totalHpp;
    const marginPersen = hargaJual > 0 ? Math.round((laba / hargaJual) * 100) : 0;
    const hargaSaran = targetMargin < 100 ? Math.ceil(totalHpp / (1 - targetMargin / 100)) : totalHpp;
    return {
      skuKey,
      modalCup,
      biayaTutup,
      biayaSablon,
      biayaOngkir,
      biayaTambahan,
      targetMargin,
      hargaJual,
      totalHpp,
      laba,
      marginPersen,
      hargaSaran,
      isCustom: Boolean(custMap[skuKey])
    };
  };

  const openEditHpp = (p) => {
    const h = getHppForProduct(p);
    setEditHppTarget(p);
    setHppForm({
      modalCup: h.modalCup,
      biayaTutup: h.biayaTutup,
      biayaSablon: h.biayaSablon,
      biayaOngkir: h.biayaOngkir,
      biayaTambahan: h.biayaTambahan,
      targetMargin: h.targetMargin,
      hargaJual: h.hargaJual
    });
  };

  const handleSaveHpp = async (e) => {
    e.preventDefault();
    if (!editHppTarget) return;
    const skuKey = String(editHppTarget.sku || editHppTarget.kodeBarang || editHppTarget.id);
    const entry = {
      modalCup: Number(hppForm.modalCup) || 0,
      biayaTutup: Number(hppForm.biayaTutup) || 0,
      biayaSablon: Number(hppForm.biayaSablon) || 0,
      biayaOngkir: Number(hppForm.biayaOngkir) || 0,
      biayaTambahan: Number(hppForm.biayaTambahan) || 0,
      targetMargin: Number(hppForm.targetMargin) || 25,
      hargaJual: Number(hppForm.hargaJual) || 0
    };
    const next = {
      ...hppRecipes,
      [selectedHppCustomer]: {
        ...(hppRecipes[selectedHppCustomer] || {}),
        [skuKey]: entry
      }
    };
    setHppRecipes(next);
    try {
      localStorage.setItem("indopack_hpp_recipes", JSON.stringify(next));
    } catch {
      // ignore
    }
    await fetchStoreApi("/resep-hpp", {
      method: "POST",
      body: JSON.stringify({
        customerKey: selectedHppCustomer,
        sku: skuKey,
        namaProduk: editHppTarget.name || editHppTarget.nama || skuKey,
        ...entry
      })
    });
    setEditHppTarget(null);
  };

  const fifoCostOf = (p) => Number(p.costPrice || Math.round((Number(p.price) || 0) * 0.68));
  const criticalCount = products.filter((p) => (Number(p.stock) || 0) <= getEffectiveReorderPoint(p)).length;
  const abcMap = useMemo(() => classifyAbcInventory(products, logs), [products, logs]);
  const bodyProducts = products.filter((p) => classifyMacroCategory(p) === "BODY");
  const tutupProducts = products.filter((p) => classifyMacroCategory(p) === "TUTUP");
  const bahanProducts = products.filter((p) => classifyMacroCategory(p) === "BAHAN");
  const sumStats = (list) => ({
    count: list.length,
    pcs: list.reduce((s, p) => s + Math.max(0, Number(p.stock) || 0), 0),
    value: list.reduce((s, p) => s + Math.max(0, Number(p.stock) || 0) * fifoCostOf(p), 0),
  });
  const bodyStats = sumStats(bodyProducts);
  const tutupStats = sumStats(tutupProducts);
  const bahanStats = sumStats(bahanProducts);
  const filteredStats = sumStats(filtered);
  const isAnyStockFilterActive = stockFilter !== "SEMUA" || materialFilter !== "SEMUA" || Boolean(search.trim());
  const totalFifoValue = bodyStats.value + tutupStats.value + bahanStats.value;
  const totalStockPcs = bodyStats.pcs + tutupStats.pcs + bahanStats.pcs;
  const macroSummary = [
    { key: "BODY", label: "Body (Cup & Bowl)", value: isOperator ? bodyStats.pcs : bodyStats.value, count: bodyStats.count, color: "#8E0E24" },
    { key: "TUTUP", label: "Tutup (Flat & Dome Lid)", value: isOperator ? tutupStats.pcs : tutupStats.value, count: tutupStats.count, color: "#0D8A4E" },
    { key: "BAHAN", label: "Tinta & Bahan Sablon", value: isOperator ? bahanStats.pcs : bahanStats.value, count: bahanStats.count, color: "#64748B" },
  ];

  const handleScanOpname = (e) => {
    if (e.key !== "Enter") return;
    e.preventDefault();
    const { sku, isi } = parseDusQrInput(scanCode);
    if (!sku) return;
    const key = sku.toLowerCase();
    const matched = products.find(
      (p) =>
        String(p.sku || "").toLowerCase() === key ||
        String(p.kodeBarang || "").toLowerCase() === key ||
        String(p.id || "").toLowerCase() === key
    );
    if (!matched) {
      setScanStatus(`SKU/QR "${sku}" tidak ditemukan di master produk.`);
      setScanCode("");
      return;
    }
    const prevVal = opnameInput[matched.id];
    const current = prevVal !== undefined && prevVal !== "" ? Number(prevVal) || 0 : 0;
    const added = Number(matched.isiPerDus || isi || 1000);
    const nextVal = current + added;
    setOpnameInput((prev) => ({ ...prev, [matched.id]: String(nextVal) }));
    setScanStatus(`+1 Dus (${added.toLocaleString("id-ID")} pcs) ${matched.name || matched.nama} -> Fisik: ${nextVal.toLocaleString("id-ID")} pcs`);
    setScanCode("");
  };

  const loadCustomerScreens = async () => {
    setScreensLoading(true);
    try {
      const [sRes, cRes] = await Promise.all([
        fetchStoreApi("/screens"),
        screensCustomers.length === 0 ? fetchStoreApi("/customers") : Promise.resolve(null),
      ]);
      if (sRes?.success) setCustomerScreens(sRes.data || []);
      if (cRes?.success) setScreensCustomers(cRes.data || []);
    } finally {
      setScreensLoading(false);
    }
  };

  const openGoodsIssueModal = () => {
    const pool = bahanProducts.length > 0 ? bahanProducts : products;
    setGoodsIssueForm({
      productId: pool[0]?.id || "",
      qty: 1,
      unitLabel: "Kaleng",
      woRef: "",
      notes: "",
    });
    setGoodsIssueMsg("");
    setIsGoodsIssueOpen(true);
  };

  const handleSaveGoodsIssue = async (e) => {
    e.preventDefault();
    const target = products.find((p) => String(p.id) === String(goodsIssueForm.productId));
    const qty = Math.max(1, Math.round(Number(goodsIssueForm.qty) || 0));
    if (!target || qty <= 0) return;
    setGoodsIssueBusy(true);
    setGoodsIssueMsg("");
    try {
      const reasonParts = [
        `Pemakaian Bahan (${qty} ${goodsIssueForm.unitLabel || "unit"})`,
        goodsIssueForm.woRef ? `WO: ${goodsIssueForm.woRef}` : "",
        goodsIssueForm.notes ? goodsIssueForm.notes : "",
      ].filter(Boolean);
      const res = await fetchStoreApi(`/products/${encodeURIComponent(target.id)}/stock`, {
        method: "POST",
        body: JSON.stringify({
          quantityChange: -qty,
          type: "out",
          reason: reasonParts.join(" · "),
        }),
      });
      if (res?.success) {
        setGoodsIssueMsg(`Berhasil mencatat pemakaian ${qty} ${goodsIssueForm.unitLabel} ${target.name || target.nama}.`);
        await load();
        setTimeout(() => setIsGoodsIssueOpen(false), 900);
      } else {
        setGoodsIssueMsg(res?.message || res?.error || "Gagal mencatat pemakaian bahan.");
      }
    } finally {
      setGoodsIssueBusy(false);
    }
  };

  const handleCreateCustomerScreen = async (e) => {
    e.preventDefault();
    if (!newScreenForm.customerName.trim() || !newScreenForm.namaLogo.trim()) {
      setScreenMsg("Nama customer dan nama logo/desain screen wajib diisi.");
      return;
    }
    setScreenMsg("");
    const res = await fetchStoreApi("/screens", {
      method: "POST",
      body: JSON.stringify(newScreenForm),
    });
    if (res?.success) {
      setShowNewScreenForm(false);
      setNewScreenForm({
        customerId: "",
        customerName: "",
        namaLogo: "",
        ukuranCup: "16 oz Oval",
        lokasiRak: "",
        statusKondisi: "SIAP_PAKAI",
        blankScreenProductId: "",
        catatan: "",
      });
      setScreenMsg(
        res.blankDeducted
          ? `Screen ${res.data?.kodeScreen} tersimpan · 1 pcs ${res.blankDeducted.name} otomatis terpotong.`
          : `Screen ${res.data?.kodeScreen} berhasil disimpan.`
      );
      loadCustomerScreens();
      if (res.blankDeducted) load();
    } else {
      setScreenMsg(res?.error || "Gagal menyimpan aset screen customer.");
    }
  };

  const handleUpdateScreenField = async (scr, patch) => {
    const res = await fetchStoreApi(`/screens/${encodeURIComponent(scr.id)}`, {
      method: "PUT",
      body: JSON.stringify(patch),
    });
    if (res?.success) {
      loadCustomerScreens();
    }
  };

  const headerActionsUi = (
    <>
      <div ref={ioMenuRef} className="relative">
        <button
          type="button"
          onClick={() => setIoMenuOpen((v) => !v)}
          className="btn-secondary text-xs"
          aria-haspopup="menu"
          aria-expanded={ioMenuOpen}
        >
          <Upload size={13} />
          <span>Impor / Ekspor</span>
          <ChevronDown size={13} className={`transition-transform ${ioMenuOpen ? "rotate-180" : ""}`} />
        </button>
        {ioMenuOpen && (
          <div
            role="menu"
            className="absolute right-0 mt-1.5 w-56 rounded-2xl bg-white dark:bg-[#141821] border border-[#E5E7EB] dark:border-[#262D3D] shadow-xl p-1.5 z-50 space-y-0.5"
          >
            {!isOperator && (
              <button
                type="button"
                role="menuitem"
                onClick={() => {
                  setIoMenuOpen(false);
                  setImportPreviewRows([]);
                  setImportSheetName("");
                  setImportMsg("");
                  setIsImportExcelOpen(true);
                }}
                className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] dark:text-[#F3F4F6] hover:bg-[#F3F4F6] dark:hover:bg-[#1F2937] flex items-center gap-2 cursor-pointer"
              >
                <Upload size={13} className="text-[#8E0E24]" /> Impor Excel Stok (.xlsx)
              </button>
            )}
            <button
              type="button"
              role="menuitem"
              onClick={() => {
                setIoMenuOpen(false);
                handleExport();
              }}
              className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] dark:text-[#F3F4F6] hover:bg-[#F3F4F6] dark:hover:bg-[#1F2937] flex items-center gap-2 cursor-pointer"
            >
              <Download size={13} className="text-[#0C844B]" /> Ekspor Excel Stok (.xlsx)
            </button>
            <button
              type="button"
              role="menuitem"
              onClick={() => {
                setIoMenuOpen(false);
                setExportDailyDate(new Date().toISOString().slice(0, 10));
                setIsDailyStockExportOpen(true);
              }}
              className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] dark:text-[#F3F4F6] hover:bg-[#F3F4F6] dark:hover:bg-[#1F2937] flex items-center gap-2 cursor-pointer"
            >
              <Calendar size={13} className="text-[#8E0E24]" /> Ekspor Stok Per Hari (.xlsx)
            </button>
            {!isOperator && (
              <button
                type="button"
                role="menuitem"
                onClick={() => {
                  setIoMenuOpen(false);
                  exportCanvaBulkCreateCsv(filtered);
                }}
                className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] dark:text-[#F3F4F6] hover:bg-[#F3F4F6] dark:hover:bg-[#1F2937] flex items-center gap-2 cursor-pointer"
              >
                <Download size={13} className="text-[#1D4ED8]" /> Ekspor CSV Canva
              </button>
            )}
            <button
              type="button"
              role="menuitem"
              disabled={qrBulkBusy || filtered.length === 0}
              onClick={async () => {
                setIoMenuOpen(false);
                setQrBulkBusy(true);
                try {
                  await openBulkQrPrintWindow(filtered, {
                    customBatch: selectedBatchWo,
                    defaultBatchFallback: workOrders[0]?.id,
                    title: "Label QR Dus Gudang (Semua SKU Terfilter)",
                  });
                } finally {
                  setQrBulkBusy(false);
                }
              }}
              className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] dark:text-[#F3F4F6] hover:bg-[#F3F4F6] dark:hover:bg-[#1F2937] flex items-center gap-2 cursor-pointer disabled:opacity-50"
            >
              <QrCode size={13} className="text-[#8E0E24]" /> Cetak / Ekspor Semua QR ({filtered.length} SKU)
            </button>
            <button
              type="button"
              role="menuitem"
              onClick={() => {
                setIoMenuOpen(false);
                setBatchTraceError("");
                setBatchTraceOpen(true);
              }}
              className="w-full text-left px-3 py-2 rounded-xl text-xs font-semibold text-[#111827] dark:text-[#F3F4F6] hover:bg-[#F3F4F6] dark:hover:bg-[#1F2937] flex items-center gap-2 cursor-pointer"
            >
              <Search size={13} className="text-[#8E0E24]" /> Lacak Batch / QR Dus
            </button>
          </div>
        )}
      </div>
      <button
        type="button"
        onClick={() => setIsBatchOutOpen(true)}
        className="btn-secondary text-xs"
      >
        <TrendingDown size={13} /> Barang Keluar Harian
      </button>
      <button type="button" onClick={() => openPoDrawer("TERIMA_PO")} className="btn-secondary text-xs">
        <Plus size={13} /> {isOperator ? "Terima Barang PO" : "PO / Terima Barang"}
      </button>
      <button
        type="button"
        onClick={() => {
          setTab("SUPPLIER_PO");
          setTimeout(() => poSectionRef.current?.scrollIntoView({ behavior: "smooth", block: "start" }), 80);
        }}
        className="btn-secondary text-xs"
      >
        <History size={13} /> PO Supplier &amp; Riwayat Kedatangan
      </button>
      {!isOperator && (
        <button
          type="button"
          onClick={() => {
            setEditingSkuId(null);
            setNewSkuForm({
              sku: "", name: "", size: "16 oz", category: "Body", material: "PP", brand: "ASB", model: "Oval", color: "Bening",
              price: 750, costPrice: 480, stock: 5000, minStock: 1000, leadTimeDays: 7, isiPerDus: 1000, isiPerSlop: 50, panjangCm: 42, lebarCm: 36, tinggiCm: 48, gramasiPcs: 8, beratDusKg: 8.6
            });
            setIsNewSkuOpen(true);
          }}
          className="btn-brand text-xs"
        >
          <Plus size={13} /> Tambah SKU Baru
        </button>
      )}
    </>
  );

  return (
    <div className="space-y-4">
      {headerSlotEl ? createPortal(headerActionsUi, headerSlotEl) : null}
      {/* Row 1: 4 Compact Clickable Single-Row KPI Cards (max-height ~84px) */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-3">
        <button
          type="button"
          onClick={() => { setTab("MASTER"); setStockFilter("SEMUA"); }}
          className={`text-left bento-card px-4 py-3 h-[84px] flex flex-col justify-between transition-colors cursor-pointer ${
            stockFilter === "SEMUA" ? "border-[#8E0E24] ring-1 ring-[#8E0E24]/20" : "hover:border-[#F5C2C7]"
          }`}
        >
          <span className="text-[11.5px] font-medium text-[#6B7280] whitespace-nowrap">
            {isOperator ? "Total Stok Gudang (Fisik)" : "Total Nilai Stok (FIFO)"}
          </span>
          <div className="flex items-baseline justify-between gap-2">
            <span className="text-[18px] font-bold tabular-nums text-[#0C844B] whitespace-nowrap">
              {isOperator
                ? `${totalStockPcs.toLocaleString("id-ID")} pcs`
                : `Rp ${totalFifoValue.toLocaleString("id-ID")}`}
            </span>
            <span className="text-[11px] font-semibold tabular-nums text-[#4B5563] whitespace-nowrap">{products.length} SKU aktif</span>
          </div>
        </button>

        <button
          type="button"
          onClick={() => { setTab("MASTER"); setStockFilter((f) => (f === "BODY" ? "SEMUA" : "BODY")); }}
          className={`text-left bento-card px-4 py-3 h-[84px] flex flex-col justify-between transition-colors cursor-pointer ${
            stockFilter === "BODY" ? "border-[#8E0E24] ring-1 ring-[#8E0E24]/20 bg-[#FDF2F4]/30" : "hover:border-[#F5C2C7]"
          }`}
        >
          <span className="text-[11.5px] font-medium text-[#6B7280] whitespace-nowrap">Stok Body (Cup &amp; Bowl)</span>
          <div className="flex items-baseline justify-between gap-2">
            <span className="text-[18px] font-bold tabular-nums text-[#111827] whitespace-nowrap">
              {bodyStats.pcs.toLocaleString("id-ID")} pcs
            </span>
            <span className="text-[11px] font-semibold tabular-nums text-[#4B5563] whitespace-nowrap">{bodyStats.count} SKU Body</span>
          </div>
        </button>

        <button
          type="button"
          onClick={() => { setTab("MASTER"); setStockFilter((f) => (f === "TUTUP" ? "SEMUA" : "TUTUP")); }}
          className={`text-left bento-card px-4 py-3 h-[84px] flex flex-col justify-between transition-colors cursor-pointer ${
            stockFilter === "TUTUP" ? "border-[#8E0E24] ring-1 ring-[#8E0E24]/20 bg-[#FDF2F4]/30" : "hover:border-[#F5C2C7]"
          }`}
        >
          <span className="text-[11.5px] font-medium text-[#6B7280] whitespace-nowrap">Stok Tutup (Flat &amp; Dome Lid)</span>
          <div className="flex items-baseline justify-between gap-2">
            <span className="text-[18px] font-bold tabular-nums text-[#111827] whitespace-nowrap">
              {tutupStats.pcs.toLocaleString("id-ID")} pcs
            </span>
            <span className="text-[11px] font-semibold tabular-nums text-[#4B5563] whitespace-nowrap">{tutupStats.count} SKU Tutup</span>
          </div>
        </button>

        <button
          type="button"
          onClick={() => { setTab("MASTER"); setStockFilter((f) => (f === "KRITIS" ? "SEMUA" : "KRITIS")); }}
          className={`text-left bento-card px-4 py-3 h-[84px] flex flex-col justify-between transition-colors cursor-pointer ${
            stockFilter === "KRITIS" ? "border-[#8E0E24] ring-1 ring-[#8E0E24]/25 bg-[#FDF2F4]/40" : "hover:border-[#F5C2C7]"
          }`}
        >
          <span className="text-[11.5px] font-medium text-[#6B7280] whitespace-nowrap">Stok Kritis / Habis</span>
          <div className="flex items-center justify-between gap-2">
            <span className="text-[18px] font-bold tabular-nums text-[#8E0E24] whitespace-nowrap">{criticalCount} SKU</span>
            <span className="rounded-full bg-[#FDF2F4] border border-[#F5C2C7] px-2.5 py-0.5 text-[11px] font-semibold text-[#8E0E24] whitespace-nowrap">
              {stockFilter === "KRITIS" ? "Filter Aktif ×" : "Filter Kritis"}
            </span>
          </div>
        </button>
      </div>

      {/* Compact 2-Row Unified Toolbar */}
      {!loading && products.length === 0 && !isOperator && onOpenImportWizard && (
        <div className="bento-card p-4 border border-dashed border-[#8E0E24]/30 bg-[#FDF2F4]/60 flex flex-wrap items-center justify-between gap-3">
          <div className="text-xs text-[#111827]">
            <div className="font-bold text-[#8E0E24]">Data Stok Masih Kosong (0 SKU)</div>
            <div className="text-[#4B5563] mt-0.5">
              Unggah file <code>STOCK_CUP_INDOPACK_LESTARI_NOVEMBER_2.xlsx</code> lewat Wizard Impor Pembukaan (#31) untuk mengisi semua SKU, saldo awal, dan layer FIFO otomatis ke Web &amp; APK.
            </div>
          </div>
          <button type="button" onClick={onOpenImportWizard} className="btn-brand text-xs py-1.5 px-3.5 whitespace-nowrap">
            <Upload size={13} /> Buka Wizard Impor #31
          </button>
        </div>
      )}
      <div className="bento-card p-3.5 space-y-2.5">
        {/* Baris 1: 5 Tab Navigasi Modul Gudang + Page Size */}
        <div className="flex flex-wrap items-center justify-between gap-2">
          {!standaloneMode ? (
            <div className="flex items-center gap-1.5 flex-wrap">
              <button type="button" onClick={() => setTab("MASTER")} className={`px-3 py-1.5 rounded-full text-xs font-semibold cursor-pointer whitespace-nowrap ${tab === "MASTER" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"}`}>
                Master Stok &amp; FIFO
              </button>
              {!isOperator && (
                <button type="button" onClick={() => setTab("HPP")} className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full text-xs font-semibold cursor-pointer whitespace-nowrap ${tab === "HPP" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"}`}>
                  <Calculator size={13} /> Master List &amp; HPP
                </button>
              )}
              <button type="button" onClick={() => setTab("OPNAME")} className={`px-3 py-1.5 rounded-full text-xs font-semibold cursor-pointer whitespace-nowrap ${tab === "OPNAME" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"}`}>
                Stok Opname Fisik
              </button>
              <button type="button" onClick={() => setTab("DIMENSI_DUS")} className={`px-3 py-1.5 rounded-full text-xs font-semibold cursor-pointer whitespace-nowrap ${tab === "DIMENSI_DUS" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"}`}>
                Dimensi Dus &amp; Kubikasi
              </button>
              <button type="button" onClick={() => setTab("SUPPLIER_PO")} className={`px-3 py-1.5 rounded-full text-xs font-semibold cursor-pointer whitespace-nowrap ${tab === "SUPPLIER_PO" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"}`}>
                {isOperator ? "Antrean PO Masuk" : "Supplier & PO"}
              </button>
            </div>
          ) : (
            <div className="text-sm font-extrabold text-[#111827]">
              {tab === "SUPPLIER_PO" ? "Direktori Pemasok / Supplier & PO" : tab === "DIMENSI_DUS" ? "Dimensi Dus & Kubikasi Kargo" : tab === "OPNAME" ? "Stok Opname Fisik & Scan Barcode" : "Master Stok & Layer HPP FIFO"}
            </div>
          )}

          <div className="flex items-center gap-2 flex-wrap shrink-0">
            {!headerSlotEl && headerActionsUi}
            {(tab === "MASTER" || tab === "OPNAME") && (
              <div className="flex items-center gap-1 text-[11px] text-[#6B7280] shrink-0">
                <span>Tampil:</span>
                {[25, 50, 100].map((sz) => (
                  <button
                    key={sz}
                    type="button"
                    onClick={() => setPageSize(sz)}
                    className={`px-2 py-0.5 rounded-[8px] font-semibold tabular-nums cursor-pointer ${
                      pageSize === sz ? "bg-[#111827] text-white" : "bg-[#F2F4F7] text-[#4B5563] hover:bg-[#E5E7EB]"
                    }`}
                  >
                    {sz}
                  </button>
                ))}
              </div>
            )}
          </div>
        </div>

        {/* Baris 2: Pencarian + Refresh + Goods Issue/Screen + Dropdown Tipe & Material dalam 1 Baris */}
        {(tab === "MASTER" || tab === "OPNAME") && (
          <div className="flex flex-wrap items-center justify-between gap-3 border-t border-[#E5E7EB] pt-2.5">
            <div className="flex items-center gap-2 flex-wrap flex-1 min-w-[240px]">
              <SearchInput
                value={search}
                onChange={(e) => setSearch(e.target.value)}
                placeholder="Cari kode SKU, nama cup, ukuran..."
                className="w-60 sm:w-64"
              />
              <button type="button" onClick={load} className="btn-secondary py-1.5 px-2.5 text-xs shrink-0" title="Segarkan data stok">
                <RefreshCw size={13} className={loading ? "animate-spin" : ""} />
              </button>
              {!isOperator && (
                <button
                  type="button"
                  onClick={openGoodsIssueModal}
                  className="btn-secondary py-1.5 px-2.5 text-xs shrink-0"
                  title="Catat pemakaian tinta, thinner, lakban, atau bahan produksi"
                >
                  <Droplets size={13} className="text-[#8E0E24]" /> Pemakaian Bahan
                </button>
              )}
              <button
                type="button"
                onClick={() => {
                  setIsScreensOpen(true);
                  loadCustomerScreens();
                }}
                className="btn-secondary py-1.5 px-2.5 text-xs shrink-0"
                title="Kelola master aset screen sablon per customer & lokasi rak"
              >
                <Layers size={13} className="text-[#0C844B]" /> Screen Customer
              </button>
            </div>

            <div className="flex items-center gap-2 flex-wrap">
              <div className="flex items-center gap-1.5">
                <label htmlFor="stock-type-select" className="text-[11px] font-bold text-[#6B7280] whitespace-nowrap">
                  Tipe:
                </label>
                <select
                  id="stock-type-select"
                  value={stockFilter}
                  onChange={(e) => setStockFilter(e.target.value)}
                  className="bento-input py-1.5 px-2.5 text-xs font-semibold w-auto min-w-[140px]"
                >
                  <option value="SEMUA">Semua ({products.length})</option>
                  <option value="BODY">Body ({bodyStats.count})</option>
                  <option value="TUTUP">Tutup ({tutupStats.count})</option>
                  <option value="BAHAN">Tinta &amp; Bahan ({bahanStats.count})</option>
                  <option value="KRITIS">Kritis ({criticalCount})</option>
                </select>
              </div>

              <div className="flex items-center gap-1.5">
                <label htmlFor="stock-material-select" className="text-[11px] font-bold text-[#6B7280] whitespace-nowrap">
                  Material:
                </label>
                <select
                  id="stock-material-select"
                  value={materialFilter}
                  onChange={(e) => setMaterialFilter(e.target.value)}
                  className="bento-input py-1.5 px-2.5 text-xs font-semibold w-auto min-w-[155px]"
                >
                  <option value="SEMUA">Semua Material ({baseFiltered.length})</option>
                  {materialFilterOptions.map((mat) => {
                    const cnt = baseFiltered.filter((p) => detectSkuMaterial(p) === mat).length;
                    return (
                      <option key={mat} value={mat}>
                        {mat} ({cnt})
                      </option>
                    );
                  })}
                </select>
              </div>

              {isAnyStockFilterActive && (
                <div className="flex items-center gap-1.5 text-[11px] tabular-nums">
                  <span className="rounded-full bg-[#FDF2F4] border border-[#F5C2C7] px-2.5 py-1 font-semibold text-[#8E0E24] whitespace-nowrap">
                    {filteredStats.count} SKU · {filteredStats.pcs.toLocaleString("id-ID")} pcs
                    {!isOperator && ` · Rp ${filteredStats.value.toLocaleString("id-ID")}`}
                  </span>
                  <button
                    type="button"
                    onClick={() => {
                      setStockFilter("SEMUA");
                      setMaterialFilter("SEMUA");
                      setSearch("");
                    }}
                    className="px-2 py-1 rounded-full bg-[#F2F4F7] hover:bg-[#E5E7EB] text-[11px] font-bold text-[#111827] cursor-pointer whitespace-nowrap"
                  >
                    Reset Filter
                  </button>
                </div>
              )}
            </div>
          </div>
        )}
      </div>

      {tab === "OPNAME" && (() => {
        const dueCount = filtered.filter((p) => abcMap[String(p.id || p.sku)]?.isDue).length;
        const countA = filtered.filter((p) => abcMap[String(p.id || p.sku)]?.abcClass === "A").length;
        const countB = filtered.filter((p) => abcMap[String(p.id || p.sku)]?.abcClass === "B").length;
        const countC = filtered.filter((p) => abcMap[String(p.id || p.sku)]?.abcClass === "C").length;
        return (
          <div className="bento-card p-4 space-y-3 border border-[#8E0E24]/30">
            <div className="flex flex-col md:flex-row md:items-center justify-between gap-3">
              <div className="flex items-center gap-2 text-xs font-bold">
                <QrCode size={16} className="text-[#8E0E24] shrink-0" />
                <span>Scan QR / Barcode Dus (+1 Dus per scan):</span>
              </div>
              <div className="flex-1 flex flex-col sm:flex-row sm:items-center gap-2">
                <input
                  className="bento-input tabular-nums flex-1"
                  placeholder='Scan barcode atau tempel {"sku":"...","isi":1000} lalu Enter'
                  value={scanCode}
                  onChange={(e) => setScanCode(e.target.value)}
                  onKeyDown={handleScanOpname}
                />
                {scanStatus && <span className="text-[11px] font-bold text-emerald-600">{scanStatus}</span>}
                <button
                  type="button"
                  onClick={() => { setBatchTraceError(""); setBatchTraceOpen(true); }}
                  className="btn-secondary text-xs shrink-0"
                >
                  <Search size={13} /> Lacak Batch / QR
                </button>
              </div>
            </div>
            <div className="flex flex-wrap items-center gap-1.5 pt-2 border-t border-[#E5E7EB]">
              <span className="text-[11px] font-bold uppercase text-[#6B7280] mr-1">Cycle Counting ABC:</span>
              {[
                { key: "ALL", label: `Semua (${filtered.length})` },
                { key: "DUE", label: `Perlu Opname (${dueCount})` },
                { key: "A", label: `Kelas A · Mingguan (${countA})` },
                { key: "B", label: `Kelas B · 2 Mingguan (${countB})` },
                { key: "C", label: `Kelas C · Bulanan (${countC})` },
              ].map((opt) => (
                <button
                  key={opt.key}
                  type="button"
                  onClick={() => setAbcFilter(opt.key)}
                  className={`px-2.5 py-1 rounded-full text-[11px] font-semibold transition-colors cursor-pointer ${
                    abcFilter === opt.key
                      ? "bg-[#8E0E24] text-white"
                      : "bg-[#F2F4F7] dark:bg-[#1E2536] text-[#4B5563] dark:text-[#D1D5DB] hover:bg-[#E5E7EB] dark:hover:bg-[#283146]"
                  }`}
                >
                  {opt.label}
                </button>
              ))}
            </div>
          </div>
        );
      })()}

      {tab === "HPP" && !isOperator ? (
        <AdminBomManager products={products} onRefreshProducts={load} />
      ) : tab === "DIMENSI_DUS" ? (() => {
        const getDimVals = (p) => {
          const d = dimDrafts[p.id] || {};
          const isi = Number(d.isiPerDus ?? p.isiPerDus ?? 1000) || 1000;
          const pCm = Number(d.panjangCm ?? p.panjangCm ?? p.lengthCm ?? 0) || 0;
          const lCm = Number(d.lebarCm ?? p.lebarCm ?? p.widthCm ?? 0) || 0;
          const tCm = Number(d.tinggiCm ?? p.tinggiCm ?? p.heightCm ?? 0) || 0;
          const volCm3 = pCm > 0 && lCm > 0 && tCm > 0 ? pCm * lCm * tCm : 0;
          return {
            isi,
            pCm,
            lCm,
            tCm,
            lengkap: volCm3 > 0,
            kubikasi: volCm3 / 1000000,
            volDarat: volCm3 / 4000,
            volLaut: volCm3 / 6000,
          };
        };
        const lengkapList = products.filter((p) => {
          const pCm = Number(p.panjangCm || p.lengthCm || 0);
          const lCm = Number(p.lebarCm || p.widthCm || 0);
          const tCm = Number(p.tinggiCm || p.heightCm || 0);
          return pCm > 0 && lCm > 0 && tCm > 0;
        });
        const belumCount = products.length - lengkapList.length;
        const avgKubikasi =
          lengkapList.length > 0
            ? lengkapList.reduce((acc, p) => {
                const pCm = Number(p.panjangCm || p.lengthCm || 0);
                const lCm = Number(p.lebarCm || p.widthCm || 0);
                const tCm = Number(p.tinggiCm || p.heightCm || 0);
                return acc + (pCm * lCm * tCm) / 1000000;
              }, 0) / lengkapList.length
            : 0;
        const dimRows = products.filter((p) => {
          const pCm = Number(p.panjangCm || p.lengthCm || 0);
          const lCm = Number(p.lebarCm || p.widthCm || 0);
          const tCm = Number(p.tinggiCm || p.heightCm || 0);
          const lengkap = pCm > 0 && lCm > 0 && tCm > 0;
          if (dimFilter === "BELUM" && lengkap) return false;
          if (dimFilter === "BODY" && classifyMacroCategory(p) !== "BODY") return false;
          if (dimFilter === "TUTUP" && classifyMacroCategory(p) !== "TUTUP") return false;
          if (!dimSearch.trim()) return true;
          const q = dimSearch.toLowerCase();
          return (
            (p.name || p.nama || "").toLowerCase().includes(q) ||
            (p.sku || p.kodeBarang || "").toLowerCase().includes(q) ||
            detectSkuMaterial(p).toLowerCase().includes(q)
          );
        });
        const setDraftField = (id, field, val) => {
          setDimDrafts((prev) => ({
            ...prev,
            [id]: { ...(prev[id] || {}), [field]: val },
          }));
        };
        return (
          <div className="space-y-4">
            {/* 3 KPI Cards Khusus Dimensi & Kubikasi */}
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
              <button
                type="button"
                onClick={() => setDimFilter("SEMUA")}
                className={`text-left bento-card px-4 py-3.5 flex flex-col justify-between cursor-pointer transition-colors ${
                  dimFilter === "SEMUA" ? "border-[#0C844B] ring-1 ring-[#0C844B]/20" : "hover:border-[#BBF7D0]"
                }`}
              >
                <span className="text-[11.5px] font-medium text-[#6B7280]">SKU Lengkap Dimensi</span>
                <div className="flex items-baseline justify-between gap-2 mt-1">
                  <span className="text-xl font-extrabold tabular-nums text-[#0C844B]">{lengkapList.length} SKU</span>
                  <span className="text-[11px] font-semibold text-[#4B5563] tabular-nums">
                    dari {products.length} total SKU
                  </span>
                </div>
              </button>

              <button
                type="button"
                onClick={() => setDimFilter((cur) => (cur === "BELUM" ? "SEMUA" : "BELUM"))}
                className={`text-left bento-card px-4 py-3.5 flex flex-col justify-between cursor-pointer transition-colors ${
                  dimFilter === "BELUM" ? "border-[#8E0E24] ring-1 ring-[#8E0E24]/25" : "hover:border-[#F5C2C7]"
                }`}
              >
                <span className="text-[11.5px] font-medium text-[#6B7280]">SKU Belum Ada Dimensi</span>
                <div className="flex items-baseline justify-between gap-2 mt-1">
                  <span className="text-xl font-extrabold tabular-nums text-[#8E0E24]">{belumCount} SKU</span>
                  <span className="rounded-full bg-[#FDF2F4] border border-[#F5C2C7] px-2 py-0.5 text-[10.5px] font-semibold text-[#8E0E24]">
                    {dimFilter === "BELUM" ? "Filter Aktif ×" : "Filter Belum Diisi"}
                  </span>
                </div>
              </button>

              <div className="bento-card px-4 py-3.5 flex flex-col justify-between">
                <span className="text-[11.5px] font-medium text-[#6B7280]">Rata-Rata Kubikasi / Dus</span>
                <div className="flex items-baseline justify-between gap-2 mt-1">
                  <span className="text-xl font-extrabold tabular-nums text-[#111827]">{avgKubikasi.toFixed(4)} m³</span>
                  <span className="text-[11px] font-semibold text-[#6B7280]">Siap hitung ongkir kargo</span>
                </div>
              </div>
            </div>

            {/* Tabel Inline Editor Dimensi Dus & Kubikasi */}
            <div className="bento-card overflow-hidden">
              <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[#E5E7EB] px-4 py-3">
                <div className="flex items-center gap-2 flex-wrap">
                  <SearchInput
                    value={dimSearch}
                    onChange={(e) => setDimSearch(e.target.value)}
                    placeholder="Cari SKU, nama produk, material..."
                    className="w-60"
                  />
                  <div className="flex items-center gap-1 flex-wrap">
                    {[
                      { id: "SEMUA", label: `Semua SKU (${products.length})` },
                      { id: "BELUM", label: `Belum Lengkap Dimensi (${belumCount})` },
                      { id: "BODY", label: `Body (${bodyStats.count})` },
                      { id: "TUTUP", label: `Tutup (${tutupStats.count})` },
                    ].map((f) => (
                      <button
                        key={f.id}
                        type="button"
                        onClick={() => setDimFilter(f.id)}
                        className={`px-2.5 py-1 rounded-full text-[11px] font-semibold cursor-pointer whitespace-nowrap transition-colors ${
                          dimFilter === f.id
                            ? "bg-[#8E0E24] text-white"
                            : "bg-[#F5F6F8] border border-[#E5E7EB] text-[#4B5563] hover:bg-[#E5E7EB]"
                        }`}
                      >
                        {f.label}
                      </button>
                    ))}
                  </div>
                </div>
                <span className="text-[11px] text-[#6B7280] tabular-nums">{dimRows.length} SKU ditampilkan</span>
              </div>

              <div className="overflow-x-auto">
                <table className="w-full text-left text-xs">
                  <thead>
                    <tr className="border-b border-[#E5E7EB] bg-[#F5F6F8] text-[#6B7280] uppercase text-[10.5px] font-bold">
                      <th className="py-2.5 px-4">Produk &amp; Material</th>
                      <th className="py-2.5 px-2 text-right">Isi / Dus (pcs)</th>
                      <th className="py-2.5 px-2 text-right">Panjang (cm)</th>
                      <th className="py-2.5 px-2 text-right">Lebar (cm)</th>
                      <th className="py-2.5 px-2 text-right">Tinggi (cm)</th>
                      <th className="py-2.5 px-2 text-right">Kubikasi (m³)</th>
                      <th className="py-2.5 px-2 text-right">Vol. Darat (/4.000)</th>
                      <th className="py-2.5 px-2 text-right">Vol. Laut (/6.000)</th>
                      <th className="py-2.5 px-4 text-right">Aksi Simpan</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-[#E5E7EB]">
                    {dimRows.length === 0 ? (
                      <tr>
                        <td colSpan={9} className="py-8 text-center text-[#6B7280]">
                          Tidak ada SKU yang cocok dengan filter dimensi.
                        </td>
                      </tr>
                    ) : (
                      dimRows.map((p) => {
                        const v = getDimVals(p);
                        const draft = dimDrafts[p.id] || {};
                        const mat = detectSkuMaterial(p);
                        const isDirty = Boolean(dimDrafts[p.id]);
                        const isSaving = dimSavingId === p.id;
                        const isSaved = dimSavedId === p.id;
                        return (
                          <tr key={p.id} className="hover:bg-[#F5F6F8]/60 dark:hover:bg-[#1E2536] transition-colors">
                            <td className="py-2.5 px-4">
                              <div className="flex items-center gap-2 flex-wrap">
                                <span className="font-bold text-[#111827]">{p.name || p.nama}</span>
                                <span className={`inline-flex rounded-full px-2 py-0.5 text-[10px] font-bold ${materialBadgeClass(mat)}`}>
                                  {materialShortLabel(mat)}
                                </span>
                              </div>
                              <div className="text-[10.5px] text-[#6B7280] tabular-nums mt-0.5">
                                {p.sku || p.kodeBarang || p.id}
                              </div>
                            </td>
                            <td className="py-2 px-2 text-right">
                              <input
                                type="number"
                                min="1"
                                disabled={isOperator}
                                value={draft.isiPerDus ?? p.isiPerDus ?? 1000}
                                onChange={(e) => setDraftField(p.id, "isiPerDus", e.target.value)}
                                className="bento-input w-20 py-1 px-2 text-right tabular-nums text-xs"
                              />
                            </td>
                            <td className="py-2 px-2 text-right">
                              <input
                                type="number"
                                min="0"
                                step="0.5"
                                disabled={isOperator}
                                placeholder="0"
                                value={draft.panjangCm ?? (p.panjangCm || p.lengthCm || "")}
                                onChange={(e) => setDraftField(p.id, "panjangCm", e.target.value)}
                                className="bento-input w-18 py-1 px-2 text-right tabular-nums text-xs"
                              />
                            </td>
                            <td className="py-2 px-2 text-right">
                              <input
                                type="number"
                                min="0"
                                step="0.5"
                                disabled={isOperator}
                                placeholder="0"
                                value={draft.lebarCm ?? (p.lebarCm || p.widthCm || "")}
                                onChange={(e) => setDraftField(p.id, "lebarCm", e.target.value)}
                                className="bento-input w-18 py-1 px-2 text-right tabular-nums text-xs"
                              />
                            </td>
                            <td className="py-2 px-2 text-right">
                              <input
                                type="number"
                                min="0"
                                step="0.5"
                                disabled={isOperator}
                                placeholder="0"
                                value={draft.tinggiCm ?? (p.tinggiCm || p.heightCm || "")}
                                onChange={(e) => setDraftField(p.id, "tinggiCm", e.target.value)}
                                className="bento-input w-18 py-1 px-2 text-right tabular-nums text-xs"
                              />
                            </td>
                            <td className="py-2 px-2 text-right tabular-nums font-bold text-[#111827] whitespace-nowrap">
                              {v.lengkap ? `${v.kubikasi.toFixed(4)}` : <span className="text-[#9CA3AF]">-</span>}
                            </td>
                            <td className="py-2 px-2 text-right tabular-nums text-[#4B5563] whitespace-nowrap">
                              {v.lengkap ? `${v.volDarat.toFixed(1)} kg` : <span className="text-[#9CA3AF]">-</span>}
                            </td>
                            <td className="py-2 px-2 text-right tabular-nums text-[#4B5563] whitespace-nowrap">
                              {v.lengkap ? `${v.volLaut.toFixed(1)} kg` : <span className="text-[#9CA3AF]">-</span>}
                            </td>
                            <td className="py-2 px-4 text-right whitespace-nowrap">
                              {!isOperator ? (
                                <button
                                  type="button"
                                  disabled={isSaving}
                                  onClick={() => handleSaveInlineDimension(p)}
                                  className={`px-3 py-1.5 rounded-[8px] text-[11px] font-bold cursor-pointer transition-colors ${
                                    isSaved
                                      ? "bg-[#ECFDF3] text-[#0C844B] border border-[#BBF7D0]"
                                      : isDirty
                                      ? "bg-[#8E0E24] text-white hover:bg-[#740B1D]"
                                      : "bg-[#F2F4F7] text-[#374151] hover:bg-[#E5E7EB]"
                                  }`}
                                >
                                  {isSaving ? "Menyimpan..." : isSaved ? "Tersimpan ✓" : "Simpan"}
                                </button>
                              ) : (
                                <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-bold ${v.lengkap ? "bg-[#ECFDF3] text-[#0C844B]" : "bg-[#FEF3C7] text-[#B45309]"}`}>
                                  {v.lengkap ? "Lengkap" : "Belum Diisi"}
                                </span>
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
        );
      })() : tab === "SUPPLIER_PO" ? (
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-5 items-start">
          {/* Kolom Kiri (lg:col-span-5): Daftar Mitra Supplier di atas, Antrean PO & Kedatangan di bawah */}
          <div className={`${isOperator ? "lg:col-span-12" : "lg:col-span-5"} space-y-4`}>
            {!isOperator && (
              <div className="bento-card p-5 space-y-3">
                <div className="flex items-center justify-between gap-2">
                  <h3 className="text-sm font-extrabold text-[#111827] flex items-center gap-1.5">
                    <Building2 size={15} className="text-[#8E0E24]" /> Daftar Mitra Supplier ({supplierDirectory.length})
                  </h3>
                  <button
                    type="button"
                    onClick={() => setInlineSupOpen((v) => !v)}
                    className="px-2.5 py-1 rounded-full bg-[#FDF2F4] border border-[#F5C2C7] text-[11px] font-bold text-[#8E0E24] hover:bg-[#FCE7EB] cursor-pointer"
                  >
                    {inlineSupOpen ? "Tutup Form" : "+ Tambah Supplier"}
                  </button>
                </div>

                {inlineSupOpen && (
                  <form onSubmit={handleSaveInlineSupplier} className="p-3 rounded-xl bg-[#F8F9FA] dark:bg-[#161B22] border border-[#E5E7EB] dark:border-[#30363D] space-y-2.5 text-xs">
                    <input
                      className="bento-input text-xs"
                      placeholder="Nama Perusahaan / Supplier *"
                      value={inlineSupForm.name}
                      onChange={(e) => setInlineSupForm({ ...inlineSupForm, name: e.target.value })}
                      required
                    />
                    <div>
                      <div className="text-[10.5px] font-bold text-[#6B7280] dark:text-[#9CA3AF] mb-1">
                        Kategori Suplai (Bisa pilih &gt;1)
                      </div>
                      <div className="flex flex-wrap gap-1.5">
                        {SUPPLIER_CATEGORIES.map((cat) => {
                          const current = Array.isArray(inlineSupForm.supplyCategories) ? inlineSupForm.supplyCategories : ["Cup PP"];
                          const active = current.includes(cat);
                          return (
                            <button
                              key={cat}
                              type="button"
                              onClick={() => {
                                const nextCats = active
                                  ? (current.length > 1 ? current.filter((c) => c !== cat) : current)
                                  : [...current, cat];
                                setInlineSupForm({
                                  ...inlineSupForm,
                                  supplyCategories: nextCats,
                                  kategoriPemasok: nextCats.join(", "),
                                });
                              }}
                              className={`px-2 py-0.5 rounded-full text-[10.5px] font-semibold border transition-colors cursor-pointer ${
                                active
                                  ? "bg-[#8E0E24] text-white border-[#8E0E24]"
                                  : "bg-white text-[#374151] border-[#E5E7EB] hover:border-[#8E0E24]/50 dark:bg-[#1F2937] dark:text-[#D1D5DB] dark:border-[#374151]"
                              }`}
                            >
                              {active ? "✓ " : ""}{cat}
                            </button>
                          );
                        })}
                      </div>
                    </div>
                    <div>
                      <select
                        className="bento-input text-xs"
                        value={inlineSupForm.terminDefault}
                        onChange={(e) => setInlineSupForm({ ...inlineSupForm, terminDefault: e.target.value })}
                      >
                        <option value="cod">COD / Bayar di Tempat</option>
                        <option value="tempo7">Tempo 7 Hari</option>
                        <option value="tempo14">Tempo 14 Hari</option>
                        <option value="tempo30">Tempo 30 Hari</option>
                      </select>
                    </div>
                    <div className="grid grid-cols-2 gap-1.5">
                      <input
                        className="bento-input text-xs"
                        placeholder="Nama Sales / PIC"
                        value={inlineSupForm.picName}
                        onChange={(e) => setInlineSupForm({ ...inlineSupForm, picName: e.target.value })}
                      />
                      <input
                        className="bento-input text-xs"
                        placeholder="No. HP / WhatsApp PIC"
                        value={inlineSupForm.phone}
                        onChange={(e) => setInlineSupForm({ ...inlineSupForm, phone: e.target.value })}
                      />
                    </div>
                    <div className="grid grid-cols-2 gap-1.5">
                      <input
                        className="bento-input text-xs"
                        placeholder="Kota Gudang"
                        value={inlineSupForm.city}
                        onChange={(e) => setInlineSupForm({ ...inlineSupForm, city: e.target.value })}
                      />
                      <input
                        className="bento-input text-xs"
                        placeholder="NPWP / Status PKP"
                        value={inlineSupForm.npwp}
                        onChange={(e) => setInlineSupForm({ ...inlineSupForm, npwp: e.target.value })}
                      />
                    </div>
                    <div className="grid grid-cols-3 gap-1.5">
                      <select
                        className="bento-input text-xs"
                        value={inlineSupForm.bankName}
                        onChange={(e) => setInlineSupForm({ ...inlineSupForm, bankName: e.target.value })}
                      >
                        <option value="BCA">BCA</option>
                        <option value="Mandiri">Mandiri</option>
                        <option value="BNI">BNI</option>
                        <option value="BRI">BRI</option>
                        <option value="CIMB">CIMB</option>
                      </select>
                      <input
                        className="bento-input text-xs"
                        placeholder="No. Rekening"
                        value={inlineSupForm.bankAcc}
                        onChange={(e) => setInlineSupForm({ ...inlineSupForm, bankAcc: e.target.value })}
                      />
                      <input
                        className="bento-input text-xs"
                        placeholder="Atas Nama"
                        value={inlineSupForm.nameAcc}
                        onChange={(e) => setInlineSupForm({ ...inlineSupForm, nameAcc: e.target.value })}
                      />
                    </div>
                    <button type="submit" className="btn-brand w-full py-1.5 text-xs">Simpan Master Supplier</button>
                  </form>
                )}

                {supplierDirectory.length === 0 ? (
                  <p className="text-xs text-[#6B7280]">Belum ada supplier. Tambah supplier di atas atau saat membuat PO.</p>
                ) : (
                  <div className="divide-y divide-[#E5E7EB]">
                    {supplierDirectory.map((sup) => (
                      <button
                        key={sup.id || sup.name}
                        type="button"
                        onClick={() => setSupplierProfileName(sup.name)}
                        className="w-full py-2.5 text-left flex items-center justify-between gap-2 hover:bg-[#FDF2F4]/50 px-1.5 rounded-lg transition-colors cursor-pointer"
                      >
                        <div className="min-w-0">
                          <div className="text-xs font-bold text-[#111827] dark:text-[#F3F4F6] truncate">{sup.name}</div>
                          <div className="flex flex-wrap gap-1 mt-1">
                            {normalizeSupplyCategories(sup).slice(0, 4).map((cat) => (
                              <span
                                key={cat}
                                className="px-1.5 py-0.5 rounded-md bg-[#F2F4F7] dark:bg-[#1F2937] text-[#4B5563] dark:text-[#D1D5DB] text-[9.5px] font-semibold"
                              >
                                {cat}
                              </span>
                            ))}
                            {normalizeSupplyCategories(sup).length > 4 && (
                              <span className="text-[9.5px] font-semibold text-[#6B7280] dark:text-[#9CA3AF]">
                                +{normalizeSupplyCategories(sup).length - 4}
                              </span>
                            )}
                          </div>
                          <div className="text-[10.5px] text-[#6B7280] dark:text-[#9CA3AF] num-mono mt-0.5">
                            {sup.poCount || 0} PO · {sup.skuCount || 0} SKU
                            {Number(sup.sisaHutang || 0) > 0 && (
                              <span className="text-[#8E0E24] font-semibold"> · Hutang Rp {Number(sup.sisaHutang).toLocaleString("id-ID")}</span>
                            )}
                          </div>
                        </div>
                        <span className="px-2 py-0.5 rounded-full bg-[#FDF2F4] border border-[#F5C2C7] text-[#8E0E24] text-[10.5px] font-bold shrink-0">
                          Profil →
                        </span>
                      </button>
                    ))}
                  </div>
                )}
              </div>
            )}

            <div ref={poSectionRef} className="bento-card p-5 space-y-3">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <h3 className="text-sm font-extrabold text-[#111827]">Antrean PO &amp; Kedatangan</h3>
                <div className="flex flex-wrap items-center gap-1.5">
                  <button
                    type="button"
                    onClick={() => setPoMatchModal({ open: true, busy: false, error: "", result: null, uploadedDoc: null })}
                    className="btn-secondary py-1 px-2.5 text-[11px] whitespace-nowrap border-[#F5C2C7] text-[#8E0E24] bg-[#FDF2F4]/60 hover:bg-[#FDF2F4]"
                  >
                    <Sparkles size={12} /> Scan Surat Jalan (AI Match PO)
                  </button>
                  {!isOperator && (
                    <button
                      type="button"
                      onClick={() => openPoDrawer("BUAT_PO")}
                      className="btn-brand py-1 px-2.5 text-[11px] whitespace-nowrap"
                    >
                      + Buat PO Supplier
                    </button>
                  )}
                  <button
                    type="button"
                    onClick={() => openPoDrawer("TERIMA_PO")}
                    className="btn-secondary py-1 px-2.5 text-[11px] whitespace-nowrap"
                  >
                    Terima Barang (Blind QC)
                  </button>
                </div>
              </div>
              {(() => {
                const isPoDone = (po) => ["DITERIMA", "SELESAI", "BATAL"].includes(String(po.status || "").toUpperCase());
                const poDoneDate = (po) => po.diterimaTanggal || po.updatedAt || po.tanggal || po.createdAt;
                const matchPoQuery = (po) => {
                  const q = poSearch.trim().toLowerCase();
                  if (!q) return true;
                  if (String(po.noPo || po.id || "").toLowerCase().includes(q)) return true;
                  if (!isOperator && String(po.supplier || "").toLowerCase().includes(q)) return true;
                  const items = Array.isArray(po.items) ? po.items : [];
                  return items.some((it) => String(it.name || it.nama || it.sku || it.kodeBarang || "").toLowerCase().includes(q));
                };
                const matchPoPay = (po) => {
                  if (isOperator || poPayFilter === "ALL") return true;
                  const isPre = String(po.paymentMode || "").toUpperCase() === "PREPAID_CBD";
                  return poPayFilter === "PREPAID" ? isPre : !isPre;
                };
                const poAktifList = purchaseOrders.filter((po) => (!isPoDone(po) || isTodayDate(poDoneDate(po))) && matchPoQuery(po) && matchPoPay(po));
                const poRiwayatList = purchaseOrders.filter(
                  (po) => isPoDone(po) && matchPeriodDate(poDoneDate(po), poRiwayatPeriod, poRiwayatCustom.start, poRiwayatCustom.end) && matchPoQuery(po) && matchPoPay(po)
                );
                const poDisplayed = poTab === "AKTIF" ? poAktifList : poRiwayatList;
                const poTotalRp = poRiwayatList.reduce((s, po) => s + Number(po.totalHarga || po.total || 0), 0);
                return (
                  <>
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <div className="inline-flex items-center gap-1 bg-[#F5F6F8] dark:bg-[#111827] p-1 rounded-full border border-[#E5E7EB] dark:border-[#374151]">
                        <button
                          type="button"
                          onClick={() => setPoTab("AKTIF")}
                          className={`px-3 py-1 rounded-full text-[11px] font-bold cursor-pointer whitespace-nowrap ${
                            poTab === "AKTIF" ? "bg-[#8E0E24] text-white" : "text-[#6B7280] dark:text-[#D1D5DB]"
                          }`}
                        >
                          PO Aktif &amp; Menunggu ({poAktifList.length})
                        </button>
                        <button
                          type="button"
                          onClick={() => setPoTab("RIWAYAT")}
                          className={`px-3 py-1 rounded-full text-[11px] font-bold cursor-pointer whitespace-nowrap ${
                            poTab === "RIWAYAT" ? "bg-[#8E0E24] text-white" : "text-[#6B7280] dark:text-[#D1D5DB]"
                          }`}
                        >
                          Riwayat PO Selesai ({poRiwayatList.length})
                        </button>
                      </div>
                      <input
                        type="text"
                        value={poSearch}
                        onChange={(e) => setPoSearch(e.target.value)}
                        placeholder={isOperator ? "Cari No. PO / SKU..." : "Cari No. PO, supplier, atau SKU..."}
                        className="bento-input py-1 px-2.5 text-xs w-full sm:w-56"
                      />
                    </div>
                    {!isOperator && (
                      <div className="flex flex-wrap items-center gap-1.5">
                        {[
                          { id: "ALL", label: "Semua Status Bayar" },
                          { id: "PREPAID", label: "Sudah Dibayar (Prepaid)" },
                          { id: "TEMPO", label: "Belum Bayar (Tempo)" },
                        ].map((chip) => (
                          <button
                            key={chip.id}
                            type="button"
                            onClick={() => setPoPayFilter(chip.id)}
                            className={`px-2.5 py-1 rounded-full text-[10.5px] font-bold border cursor-pointer whitespace-nowrap ${
                              poPayFilter === chip.id
                                ? "bg-[#111827] text-white border-[#111827] dark:bg-[#8E0E24] dark:border-[#8E0E24]"
                                : "bg-white text-[#4B5563] border-[#E5E7EB] hover:bg-[#F8F9FA] dark:bg-[#111827] dark:text-[#D1D5DB] dark:border-[#374151]"
                            }`}
                          >
                            {chip.label}
                          </button>
                        ))}
                      </div>
                    )}
                    {poTab === "RIWAYAT" && (
                      <div className="p-2.5 rounded-[12px] bg-[#F5F6F8] dark:bg-[#111827] border border-[#E5E7EB] dark:border-[#374151] space-y-2">
                        <PeriodFilterBar
                          period={poRiwayatPeriod}
                          onPeriodChange={setPoRiwayatPeriod}
                          customStart={poRiwayatCustom.start}
                          customEnd={poRiwayatCustom.end}
                          onCustomChange={setPoRiwayatCustom}
                        />
                        <div className="text-[11px] font-bold text-[#0C844B] dark:text-[#6EE7B7] tabular-nums">
                          PO Selesai {getPeriodLabel(poRiwayatPeriod, poRiwayatCustom.start, poRiwayatCustom.end)}: {poRiwayatList.length} PO
                          {!isOperator && poTotalRp > 0 ? ` · Rp ${poTotalRp.toLocaleString("id-ID")}` : ""}
                        </div>
                      </div>
                    )}
                    {poDisplayed.length === 0 ? (
                      <p className="text-xs text-[#6B7280]">
                        {poTab === "AKTIF" ? "Tidak ada PO aktif atau menunggu penerimaan." : "Belum ada riwayat PO selesai pada periode ini."}
                      </p>
                    ) : (
                      <div className="divide-y divide-[#E5E7EB] max-h-[420px] overflow-y-auto pr-1">
                        {poDisplayed.map((po) => {
                          const done = isPoDone(po);
                          const statusUp = String(po.status || "").toUpperCase();
                          const doneToday = done && isTodayDate(poDoneDate(po));
                          const isPrepaidPo = String(po.paymentMode || "").toUpperCase() === "PREPAID_CBD";
                          const docCount = Array.isArray(po.attachments) ? po.attachments.length : 0;
                          const hasReceived =
                            (Array.isArray(po.receipts) && po.receipts.length > 0) ||
                            (Array.isArray(po.items) && po.items.some((it) => Number(it.qtyDiterima || 0) > 0 || Number(it.qtyReject || 0) > 0)) ||
                            ["DITERIMA", "PARSIAL", "SELESAI"].includes(statusUp);
                          return (
                            <div key={po.id} className="py-2.5 flex items-center justify-between gap-2 text-xs">
                              <div className="min-w-0">
                                <div className="flex flex-wrap items-center gap-1.5">
                                  <span className="font-bold num-mono text-[#111827] truncate">{po.noPo || po.id}</span>
                                  {!isOperator && (
                                    <span
                                      className={`px-1.5 py-0.2 rounded-full text-[9.5px] font-bold border ${
                                        isPrepaidPo
                                          ? "bg-[#ECFDF3] text-[#0C844B] border-[#BBF7D0]"
                                          : "bg-[#EFF6FF] text-[#1D4ED8] border-[#BFDBFE]"
                                      }`}
                                    >
                                      {isPrepaidPo ? (po.prepaidTransactionId ? "Prepaid · Lunas Kas" : "Prepaid (CBD)") : "Tempo / Hutang"}
                                    </span>
                                  )}
                                </div>
                                <div className="text-[10.5px] text-[#6B7280] truncate">
                                  {isOperator ? "Supplier PO" : po.supplier} · {po.status} · {String(po.tanggal || po.createdAt || "").slice(0, 10)}
                                </div>
                              </div>
                              <div className="flex items-center gap-1.5 shrink-0">
                                <button
                                  type="button"
                                  onClick={() => openPoAttachmentsModal(po)}
                                  title="Lihat / Upload Dokumen PO"
                                  className={`inline-flex items-center gap-1 px-2 py-1 rounded-lg text-[10.5px] font-bold cursor-pointer ${
                                    docCount > 0
                                      ? "bg-[#ECFDF3] text-[#0C844B] hover:bg-[#D1FAE5]"
                                      : "bg-[#F3F4F6] text-[#6B7280] hover:text-[#111827]"
                                  }`}
                                >
                                  <Paperclip size={11} />
                                  <span>{docCount > 0 ? docCount : "+"}</span>
                                </button>
                                {!done ? (
                                  <button type="button" onClick={() => openPoDrawer("TERIMA_PO", po)} className="btn-secondary py-1 px-2.5 text-[11px] shrink-0">
                                    Terima (QC)
                                  </button>
                                ) : (
                                  <span
                                    className={`px-2 py-0.5 rounded-full text-[10.5px] font-bold shrink-0 ${
                                      statusUp === "BATAL"
                                        ? "bg-[#F3F4F6] text-[#6B7280]"
                                        : "bg-[#ECFDF3] dark:bg-[#064E3B]/40 text-[#0C844B] dark:text-[#6EE7B7]"
                                    }`}
                                  >
                                    {statusUp === "BATAL" ? "Dibatalkan" : doneToday ? "Selesai Hari Ini" : "Selesai"}
                                  </span>
                                )}
                                {!isOperator && !hasReceived && (
                                  <button
                                    type="button"
                                    onClick={() => handleDeletePo(po)}
                                    title="Hapus PO (belum masuk stok)"
                                    className="p-1.5 rounded-lg text-[#6B7280] hover:text-[#8E0E24] hover:bg-[#FDF2F4] cursor-pointer"
                                  >
                                    <Trash2 size={12} />
                                  </button>
                                )}
                              </div>
                            </div>
                          );
                        })}
                      </div>
                    )}
                  </>
                );
              })()}
            </div>
          </div>

          {/* Kolom Kanan (lg:col-span-7): Perbandingan Harga Lintas Supplier (Simetris, Tanpa Box Kosong) */}
          {!isOperator && (
            <div className="lg:col-span-7 space-y-4">
              <div className="bento-card p-5 space-y-4">
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2.5">
                  <div>
                    <h3 className="text-sm font-extrabold text-[#111827]">Perbandingan Harga Lintas Supplier</h3>
                    <p className="text-[11px] text-[#6B7280] mt-0.5">
                      Cari jenis atau ukuran cup (mis. <span className="font-semibold text-[#111827]">PP 12 oz</span>, <span className="font-semibold text-[#111827]">Oval</span>, <span className="font-semibold text-[#111827]">Tutup Dome</span>) untuk mengurutkan harga bersih terbaik setelah diskon, ongkir &amp; % reject QC.
                    </p>
                  </div>
                  <form onSubmit={handleCompareSuppliers} className="flex items-center gap-2 w-full sm:w-auto shrink-0">
                    <input
                      type="text"
                      value={supplierCompareQ}
                      onChange={(e) => setSupplierCompareQ(e.target.value)}
                      placeholder="Cari SKU / jenis cup..."
                      className="bento-input text-xs flex-1 sm:w-48 py-1.5"
                    />
                    <button type="submit" disabled={supplierCompareLoading} className="btn-brand py-1.5 px-3 text-xs whitespace-nowrap">
                      {supplierCompareLoading ? "Mencari..." : "Bandingkan"}
                    </button>
                  </form>
                </div>

                {supplierCompareRows.length > 0 && (
                  <div className="overflow-x-auto rounded-xl border border-[#E5E7EB]">
                    <table className="w-full text-left text-xs">
                      <thead>
                        <tr className="border-b border-[#E5E7EB] bg-[#F5F6F8] text-[#6B7280] uppercase text-[10.5px] font-bold">
                          <th className="py-2 px-3">Supplier</th>
                          <th className="py-2 px-2">SKU / Produk</th>
                          <th className="py-2 px-2 text-right">Harga Beli</th>
                          <th className="py-2 px-2 text-right">Reject QC</th>
                          <th className="py-2 px-2 text-right">Harga Bersih / pcs</th>
                          <th className="py-2 px-3 text-right">MOQ &amp; Lead Time</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-[#E5E7EB]">
                        {supplierCompareRows.slice(0, 10).map((row, idx) => (
                          <tr key={`${row.supplier}-${row.sku}-${idx}`} className={idx === 0 ? "bg-[#ECFDF3]/70" : ""}>
                            <td className="py-2 px-3 font-bold text-[#111827]">
                              {row.supplier}
                              {idx === 0 && (
                                <span className="ml-1.5 px-1.5 py-0.5 rounded-full bg-[#0C844B] text-white text-[9.5px] font-bold">Terbaik</span>
                              )}
                            </td>
                            <td className="py-2 px-2 text-[#4B5563]">{row.namaBarang} ({row.sku})</td>
                            <td className="py-2 px-2 text-right num-mono">Rp {Number(row.hargaBeli || 0).toLocaleString("id-ID")}</td>
                            <td className="py-2 px-2 text-right num-mono text-[#6B7280]">{row.rejectPct}%</td>
                            <td className="py-2 px-2 text-right num-mono font-extrabold text-[#0C844B]">Rp {Number(row.hargaBersihPerPcs || 0).toLocaleString("id-ID")}</td>
                            <td className="py-2 px-3 text-right text-[11px] text-[#6B7280]">{Number(row.moq || 0).toLocaleString("id-ID")} pcs · {row.leadTimeHari} hr</td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                )}

                {(() => {
                  const skuVendorMap = new Map();
                  for (const po of purchaseOrders) {
                    const supName = String(po.supplier || "").trim();
                    if (!supName) continue;
                    const rows = [
                      ...(Array.isArray(po.items) ? po.items : []),
                      ...((po.receipts || []).flatMap((r) => r.items || [])),
                    ];
                    for (const it of rows) {
                      const sku = String(it.sku || it.productId || it.nama || "").trim();
                      const price = Number(it.hargaFakturAktual ?? it.hargaPo ?? it.hargaBeli ?? 0);
                      if (!sku || !(price > 0)) continue;
                      if (!skuVendorMap.has(sku)) skuVendorMap.set(sku, new Map());
                      const vMap = skuVendorMap.get(sku);
                      const cur = vMap.get(supName);
                      const dt = String(po.tanggal || po.createdAt || "").slice(0, 10);
                      if (!cur || dt >= cur.tanggal) {
                        vMap.set(supName, {
                          sku,
                          nama: it.nama || sku,
                          supplier: supName,
                          harga: price,
                          tanggal: dt,
                          count: (cur?.count || 0) + 1,
                        });
                      } else {
                        cur.count += 1;
                      }
                    }
                  }
                  const compRows = [];
                  for (const [sku, vMap] of skuVendorMap.entries()) {
                    const vendors = Array.from(vMap.values()).sort((a, b) => a.harga - b.harga);
                    const bestPrice = vendors[0]?.harga || 0;
                    vendors.forEach((v, idx) => compRows.push({ ...v, isBest: idx === 0 && v.harga === bestPrice, sku }));
                  }
                  return (
                    <div className="pt-3 border-t border-[#E5E7EB] space-y-2.5">
                      <div className="flex items-center justify-between gap-2">
                        <h4 className="text-xs font-extrabold uppercase tracking-wide text-[#4B5563]">
                          Histori Harga Pembelian per Supplier
                        </h4>
                        <span className="text-[11px] font-semibold text-[#6B7280] tabular-nums">{compRows.length} Penawaran PO</span>
                      </div>
                      {compRows.length === 0 ? (
                        <div className="p-4 rounded-xl bg-[#F8F9FA] border border-dashed border-[#E5E7EB] text-xs text-[#6B7280]">
                          Belum ada histori harga PO supplier untuk dibandingkan. Klik <span className="font-bold text-[#111827]">+ Buat PO Supplier</span> atau <span className="font-bold text-[#111827]">Terima Barang (Blind QC)</span> untuk mulai merekam harga beli lintas supplier.
                        </div>
                      ) : (
                        <div className="overflow-x-auto">
                          <table className="w-full text-left text-xs">
                            <thead>
                              <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[10.5px]">
                                <th className="py-2 px-2">SKU / Bahan</th>
                                <th className="py-2 px-2">Supplier</th>
                                <th className="py-2 px-2 text-right">Harga Terakhir /pcs</th>
                                <th className="py-2 px-2 text-right">Riwayat</th>
                                <th className="py-2 px-2 text-center">Rekomendasi</th>
                              </tr>
                            </thead>
                            <tbody className="divide-y divide-[#E5E7EB]">
                              {compRows.slice(0, 30).map((r, idx) => (
                                <tr key={`${r.sku}-${r.supplier}-${idx}`}>
                                  <td className="py-2 px-2 font-bold text-[#111827]">{r.nama} <span className="text-[10.5px] font-normal text-[#6B7280]">({r.sku})</span></td>
                                  <td className="py-2 px-2 font-semibold">{r.supplier}</td>
                                  <td className="py-2 px-2 text-right num-mono font-bold">Rp {r.harga.toLocaleString("id-ID")}</td>
                                  <td className="py-2 px-2 text-right num-mono text-[#6B7280]">{r.count}x ({r.tanggal || "-"})</td>
                                  <td className="py-2 px-2 text-center">
                                    {r.isBest ? (
                                      <span className="px-2 py-0.5 rounded-full bg-[#ECFDF3] border border-[#BBF7D0] text-[#0C844B] text-[10.5px] font-bold">
                                        Harga Terbaik
                                      </span>
                                    ) : (
                                      <span className="text-[11px] text-[#6B7280]">Alternatif</span>
                                    )}
                                  </td>
                                </tr>
                              ))}
                            </tbody>
                          </table>
                        </div>
                      )}
                    </div>
                  );
                })()}
              </div>
            </div>
          )}
        </div>
      ) : tab === "OPNAME" ? (() => {
        const opnameFiltered = filtered.filter((p) => {
          const info = abcMap[String(p.id || p.sku)];
          if (abcFilter === "DUE") return info ? info.isDue : true;
          if (abcFilter === "A" || abcFilter === "B" || abcFilter === "C") return info?.abcClass === abcFilter;
          return true;
        });
        const opnameTotalPages = Math.max(1, Math.ceil(opnameFiltered.length / pageSize));
        const opnameSafePage = Math.min(page, opnameTotalPages);
        const opnameRows = opnameFiltered.slice((opnameSafePage - 1) * pageSize, opnameSafePage * pageSize);
        return (
      <div className="bento-card overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead>
              <tr className="border-b border-[#E5E7EB] bg-[#F5F6F8] text-[#6B7280] uppercase text-[11px] font-semibold">
                <th className="py-2.5 px-4">SKU / Produk</th>
                <th className="py-2.5 px-3">Kelas ABC &amp; Siklus</th>
                <th className="py-2.5 px-3 text-right">Stok (Pcs)</th>
                {!isOperator && <th className="py-2.5 px-3 text-right">Harga Jual</th>}
                <th className="py-2.5 px-3 text-center">Input Fisik</th>
                <th className="py-2.5 px-4 text-right">Label QR</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-[#E5E7EB]">
              {loading ? (
                <tr><td colSpan={isOperator ? 5 : 6} className="py-8 text-center text-[#6B7280]">Memuat stok dari server...</td></tr>
              ) : opnameRows.length === 0 ? (
                <tr><td colSpan={isOperator ? 5 : 6} className="py-8 text-center text-[#6B7280]">Tidak ada SKU cocok dengan filter Cycle Counting.</td></tr>
              ) : (
                opnameRows.map((p) => {
                  const stk = Number(p.stock) || 0;
                  const abcInfo = abcMap[String(p.id || p.sku)] || { abcClass: "C", cycleDays: 30, daysSinceOpname: null, isDue: true };
                  const abcCls =
                    abcInfo.abcClass === "A"
                      ? "bg-[#FDF2F4] text-[#8E0E24] dark:bg-[#8E0E24]/25 dark:text-[#FCA5A5]"
                      : abcInfo.abcClass === "B"
                        ? "bg-[#FEF3C7] text-[#B45309] dark:bg-amber-950/40 dark:text-amber-300"
                        : "bg-[#F2F4F7] text-[#4B5563] dark:bg-[#1E2536] dark:text-[#D1D5DB]";
                  return (
                    <tr key={p.id}>
                      <td className="py-2.5 px-4">
                        <div className="flex items-center gap-1.5 flex-wrap">
                          <span className="font-bold text-[#111827]">{p.name || p.nama}</span>
                          <span className={`inline-flex rounded-full px-1.5 py-0.5 text-[10px] font-bold ${materialBadgeClass(detectSkuMaterial(p))}`}>
                            {materialShortLabel(detectSkuMaterial(p))}
                          </span>
                        </div>
                        <div className="tabular-nums text-[10.5px] text-[#6B7280]">{p.sku || p.kodeBarang || p.id} {p.size ? `· ${p.size}` : ""}</div>
                      </td>
                      <td className="py-2.5 px-3">
                        <div className="flex items-center gap-1.5 flex-wrap">
                          <span className={`inline-flex rounded-full px-2 py-0.5 text-[10px] font-bold ${abcCls}`}>
                            Kelas {abcInfo.abcClass} ({abcInfo.cycleDays}h)
                          </span>
                          {abcInfo.isDue ? (
                            <span className="inline-flex rounded-full px-2 py-0.5 text-[10px] font-bold bg-[#FEF3C7] text-[#B45309] dark:bg-amber-950/40 dark:text-amber-300">
                              {abcInfo.daysSinceOpname === null ? "Belum opname" : `Jatuh tempo (${abcInfo.daysSinceOpname}h)`}
                            </span>
                          ) : (
                            <span className="text-[10px] text-[#0C844B] dark:text-emerald-400 font-semibold">
                              Dicek {abcInfo.daysSinceOpname}h lalu
                            </span>
                          )}
                        </div>
                      </td>
                      <td className="py-2.5 px-3 text-right tabular-nums font-bold">
                        {stk.toLocaleString("id-ID")} <span className="text-[10px] text-[#6B7280] font-normal">({Math.floor(stk / (Number(p.isiPerDus) || 1000))} Dus)</span>
                      </td>
                      {!isOperator && <td className="py-2.5 px-3 text-right tabular-nums">Rp {Number(p.price || 0).toLocaleString("id-ID")}</td>}
                      <td className="py-2.5 px-3 text-center">
                        <div className="inline-flex items-center gap-1.5">
                          <input type="number" className="bento-input w-24 tabular-nums text-right py-1" placeholder={String(stk)} value={opnameInput[p.id] ?? ""} onChange={(e) => setOpnameInput({ ...opnameInput, [p.id]: e.target.value })} />
                          <button type="button" onClick={() => handleOpname(p)} className="px-2.5 py-1.5 rounded-[8px] bg-[#8E0E24] text-white text-[11px] font-semibold cursor-pointer">Simpan</button>
                        </div>
                      </td>
                      <td className="py-2.5 px-4 text-right">
                        <button type="button" onClick={() => setQrProduct(p)} className="inline-flex items-center gap-1 px-2.5 py-1 rounded-[8px] bg-[#F5F6F8] border border-[#E5E7EB] text-[11px] font-semibold cursor-pointer" title="Cetak Label QR Dus">
                          <QrCode size={12} /> QR
                        </button>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
        {opnameFiltered.length > 0 && (
          <div className="flex flex-wrap items-center justify-between gap-2 border-t border-[#E5E7EB] bg-[#F5F6F8]/60 dark:bg-[#1E2536]/60 px-4 py-2.5 text-xs text-[#6B7280]">
            <span className="tabular-nums">
              Menampilkan {(opnameSafePage - 1) * pageSize + 1}–{Math.min(opnameSafePage * pageSize, opnameFiltered.length)} dari {opnameFiltered.length} SKU
            </span>
            <div className="flex items-center gap-1.5">
              <button type="button" disabled={opnameSafePage <= 1} onClick={() => setPage((x) => Math.max(1, x - 1))} className="btn-secondary py-1 px-2.5 text-xs disabled:opacity-40">
                <ChevronLeft size={13} /> Sebelumnya
              </button>
              <span className="px-2 font-semibold tabular-nums text-[#111827]">Hal {opnameSafePage} / {opnameTotalPages}</span>
              <button type="button" disabled={opnameSafePage >= opnameTotalPages} onClick={() => setPage((x) => Math.min(opnameTotalPages, x + 1))} className="btn-secondary py-1 px-2.5 text-xs disabled:opacity-40">
                Berikutnya <ChevronRight size={13} />
              </button>
            </div>
          </div>
        )}
      </div>
        );
      })() : (() => {
        const activeSku = filtered.find((p) => p.id === selectedSkuId) || paginatedRows[0] || filtered[0] || null;
        return (
          <div className="grid grid-cols-1 xl:grid-cols-12 gap-4 items-start">
            {/* Left 8 cols: Matriks Stok & Master SKU (Above the fold + Pagination) */}
            <section className="xl:col-span-8 bento-card overflow-hidden">
              <header className="flex flex-wrap items-center justify-between gap-2 border-b border-[#E5E7EB] px-4 py-3">
                <div className="flex items-center gap-2 flex-wrap">
                  <h2 className="text-[15px] font-bold text-[#111827] whitespace-nowrap">Daftar SKU Gudang &amp; FIFO</h2>
                  <span className="rounded-full bg-[#F2F4F7] px-2 py-0.5 text-[11px] font-semibold tabular-nums text-[#4B5563]">
                    {filteredStats.count} SKU · {filteredStats.pcs.toLocaleString("id-ID")} pcs
                    {!isOperator && ` · Rp ${filteredStats.value.toLocaleString("id-ID")}`}
                  </span>
                </div>
                <span className="text-[11px] text-[#6B7280] whitespace-nowrap">Klik baris untuk inspeksi di kanan</span>
              </header>
              <div className="overflow-x-auto">
                <table className="w-full text-left text-xs">
                  <thead>
                    <tr className="border-b border-[#E5E7EB] bg-[#F5F6F8] text-[#6B7280] uppercase text-[11px] font-semibold">
                      <th className="py-2.5 px-4">Produk &amp; Kode SKU</th>
                      <th className="py-2.5 px-3">Kategori</th>
                      <th className="py-2.5 px-3 text-right">Stok FIFO</th>
                      {!isOperator && <th className="py-2.5 px-3 text-right">HPP / Jual</th>}
                      <th className="py-2.5 px-3 text-center">Status</th>
                      <th className="py-2.5 px-4 text-right">Aksi</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-[#E5E7EB]">
                    {loading ? (
                      <tr><td colSpan={isOperator ? 5 : 6} className="py-8 text-center text-[#6B7280]">Memuat stok dari server...</td></tr>
                    ) : paginatedRows.length === 0 ? (
                      <tr><td colSpan={isOperator ? 5 : 6} className="py-8 text-center text-[#6B7280]">Tidak ada SKU cocok dengan filter atau pencarian.</td></tr>
                    ) : (
                      paginatedRows.map((p) => {
                        const stk = Number(p.stock) || 0;
                        const rop = getEffectiveReorderPoint(p);
                        const ltDays = Number(p.leadTimeDays ?? 7);
                        const isCrit = stk <= rop;
                        const isSelected = activeSku?.id === p.id;
                        const macro = classifyMacroCategory(p);
                        const macroLabel = macro === "TUTUP" ? "Tutup" : macro === "BAHAN" ? "Bahan" : "Body";
                        const mat = detectSkuMaterial(p);
                        const thumbUrl = p.image || p.imageUrl || p.foto || p.gambar || "";
                        const hppUnit = fifoCostOf(p);
                        return (
                          <tr
                            key={p.id}
                            onClick={() => setSelectedSkuId(p.id)}
                            className={`cursor-pointer transition-colors ${isSelected ? "bg-[#FDF2F4]/60 dark:bg-[#8E0E24]/25" : "hover:bg-[#F5F6F8]/70 dark:hover:bg-[#1E2536]"}`}
                          >
                            <td className="py-2.5 px-4">
                              <div className="flex items-center gap-2.5">
                                <div className="h-9 w-9 shrink-0 overflow-hidden rounded-[8px] border border-[#E5E7EB] bg-[#F5F6F8] flex items-center justify-center text-[#6B7280]">
                                  {thumbUrl ? (
                                    <img src={thumbUrl} alt={p.name || p.nama || "SKU"} className="h-full w-full object-cover" />
                                  ) : (
                                    <Package size={15} />
                                  )}
                                </div>
                                <div className="min-w-0">
                                  <div className={`font-bold truncate max-w-[230px] ${isSelected ? "text-[#8E0E24]" : "text-[#111827]"}`}>
                                    {p.name || p.nama}
                                  </div>
                                  <div className="tabular-nums text-[10.5px] text-[#6B7280]">
                                    {p.sku || p.kodeBarang || p.id} {p.size ? `· ${p.size}` : ""}
                                  </div>
                                </div>
                              </div>
                            </td>
                            <td className="py-2.5 px-3">
                              <div className="flex items-center gap-1 flex-wrap">
                                <span className={`inline-flex rounded-full px-2 py-0.5 text-[11px] font-semibold ${
                                  macro === "TUTUP" ? "bg-[#EFF6FF] text-[#1D4ED8]" : macro === "BAHAN" ? "bg-[#FEF3C7] text-[#B45309]" : "bg-[#F2F4F7] text-[#4B5563]"
                                }`}>
                                  {macroLabel}
                                </span>
                                <span className={`inline-flex rounded-full px-2 py-0.5 text-[10.5px] font-bold ${materialBadgeClass(mat)}`}>
                                  {materialShortLabel(mat)}
                                </span>
                              </div>
                            </td>
                            <td className="py-2.5 px-3 text-right tabular-nums font-bold text-[#111827] whitespace-nowrap">
                              <div>
                                {stk.toLocaleString("id-ID")} <span className="text-[10px] text-[#6B7280] font-normal">({Math.floor(stk / (Number(p.isiPerDus) || 1000))} Dus)</span>
                              </div>
                              <div className="text-[10px] font-medium text-[#6B7280]">
                                Min {rop.toLocaleString("id-ID")} · LT {ltDays} hr
                              </div>
                              {Number(p.stokReservasi || 0) > 0 && (
                                <div className="text-[10px] font-semibold text-[#B45309]">
                                  Terpesan {Number(p.stokReservasi).toLocaleString("id-ID")} · ATP {Math.max(0, stk - Number(p.stokReservasi)).toLocaleString("id-ID")}
                                </div>
                              )}
                            </td>
                            {!isOperator && (
                              <td className="py-2.5 px-3 text-right tabular-nums whitespace-nowrap">
                                <div className="font-semibold text-[#111827]">Rp {Number(p.price || 0).toLocaleString("id-ID")}</div>
                                <div className="text-[10.5px] text-[#6B7280]">HPP Rp {hppUnit.toLocaleString("id-ID")}</div>
                              </td>
                            )}
                            <td className="py-2.5 px-3 text-center">
                              <span className={`inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-semibold ${isCrit ? "bg-[#FDF2F4] text-[#8E0E24]" : "bg-[#ECFDF3] text-[#0C844B]"}`}>
                                {isCrit ? <AlertTriangle size={11} /> : <CheckCircle2 size={11} />}
                                {isCrit ? "Kritis" : "Aman"}
                              </span>
                            </td>
                            <td className="py-2.5 px-4 text-right whitespace-nowrap">
                              <div className="inline-flex items-center gap-1">
                                <button type="button" onClick={(e) => { e.stopPropagation(); setSelectedSkuId(p.id); setStockCardProduct(p); }} className="inline-flex items-center gap-1 px-2 py-1 rounded-[8px] bg-white border border-[#E5E7EB] hover:bg-[#F2F4F7] text-[11px] font-semibold cursor-pointer" title="Lihat Kartu Stok / Riwayat Mutasi">
                                  <History size={12} /> FIFO
                                </button>
                                <button type="button" onClick={(e) => { e.stopPropagation(); setSelectedSkuId(p.id); setQrProduct(p); }} className="inline-flex items-center gap-1 px-2 py-1 rounded-[8px] bg-white border border-[#E5E7EB] hover:bg-[#F2F4F7] text-[11px] font-semibold cursor-pointer" title="Cetak Label QR Dus">
                                  <QrCode size={12} /> QR
                                </button>
                              </div>
                            </td>
                          </tr>
                        );
                      })
                    )}
                  </tbody>
                </table>
              </div>

              {/* Pagination Footer */}
              {filtered.length > 0 && (
                <div className="flex flex-wrap items-center justify-between gap-2 border-t border-[#E5E7EB] bg-[#F5F6F8]/60 px-4 py-2.5 text-xs text-[#6B7280]">
                  <span className="tabular-nums">
                    Menampilkan {(safePage - 1) * pageSize + 1}–{Math.min(safePage * pageSize, filtered.length)} dari {filtered.length} SKU
                  </span>
                  <div className="flex items-center gap-1.5">
                    <button type="button" disabled={safePage <= 1} onClick={() => setPage((x) => Math.max(1, x - 1))} className="btn-secondary py-1 px-2.5 text-xs disabled:opacity-40">
                      <ChevronLeft size={13} /> Sebelumnya
                    </button>
                    <span className="px-2 font-semibold tabular-nums text-[#111827]">Hal {safePage} / {totalPages}</span>
                    <button type="button" disabled={safePage >= totalPages} onClick={() => setPage((x) => Math.min(totalPages, x + 1))} className="btn-secondary py-1 px-2.5 text-xs disabled:opacity-40">
                      Berikutnya <ChevronRight size={13} />
                    </button>
                  </div>
                </div>
              )}
            </section>

            {/* Right 4 cols: Sticky Sidebar — Diagram Donut 3 Kategori Makro di atas + Inspector SKU di bawah */}
            <aside className="xl:col-span-4 space-y-4 xl:sticky xl:top-20">
              {/* Card A: Diagram Donut Komposisi Nilai Stok (3 Kategori Makro, bukan per-SKU) */}
              <div className="bento-card p-5 space-y-3">
                <div className="flex items-center justify-between gap-2">
                  <div>
                    <h3 className="text-[15px] font-bold text-[#111827]">
                      {isOperator ? "Distribusi Unit Stok Gudang" : "Komposisi Nilai Stok FIFO"}
                    </h3>
                    <p className="text-[11px] text-[#6B7280]">
                      {isOperator ? "Ringkasan 3 kategori makro kuantitas fisik" : "Ringkasan 3 kategori makro aset gudang"}
                    </p>
                  </div>
                  <span className="rounded-full bg-[#F2F4F7] px-2 py-0.5 text-[11px] font-semibold text-[#4B5563]">
                    {isOperator ? "PCS" : "FIFO"}
                  </span>
                </div>
                <CategoryDonutChart
                  data={macroSummary}
                  centerLabel={`${products.length} SKU Aktif`}
                  centerValue={
                    isOperator
                      ? `${totalStockPcs.toLocaleString("id-ID")} pcs`
                      : totalFifoValue >= 1_000_000
                        ? `Rp ${(totalFifoValue / 1_000_000).toFixed(1).replace(".", ",")} jt`
                        : `Rp ${totalFifoValue.toLocaleString("id-ID")}`
                  }
                  size={160}
                  strokeWidth={20}
                  formatValue={(v) =>
                    isOperator
                      ? `${Math.round(v).toLocaleString("id-ID")} pcs`
                      : v >= 1_000_000
                        ? `Rp ${(v / 1_000_000).toFixed(1).replace(".", ",")} jt`
                        : `Rp ${Math.round(v).toLocaleString("id-ID")}`
                  }
                  className="!flex-col !gap-4"
                />
                <div className="flex flex-wrap gap-1.5 border-t border-[#E5E7EB] pt-2.5">
                  {macroSummary.map((m) => (
                    <button
                      key={m.key}
                      type="button"
                      onClick={() => setStockFilter((f) => (f === m.key ? "SEMUA" : m.key))}
                      className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-[11px] font-semibold cursor-pointer transition-colors ${
                        stockFilter === m.key
                          ? "bg-[#8E0E24] text-white"
                          : "bg-[#F5F6F8] border border-[#E5E7EB] text-[#4B5563] hover:bg-[#E5E7EB]"
                      }`}
                    >
                      <span className="h-2 w-2 rounded-full shrink-0" style={{ backgroundColor: stockFilter === m.key ? "#FFFFFF" : m.color }} />
                      <span>{m.key === "BODY" ? "Body" : m.key === "TUTUP" ? "Tutup" : "Tinta & Bahan"} ({m.count})</span>
                    </button>
                  ))}
                </div>
              </div>

              {/* Card B: Inspector SKU, Pasangan Body/Tutup & Batch FIFO */}
              <div className="bento-card p-5 space-y-4">
                {!activeSku ? (
                  <div className="py-10 text-center text-xs text-[#6B7280]">
                    Pilih salah satu SKU pada tabel untuk melihat detail foto, pasangan Body/Tutup, batch FIFO &amp; dimensi dus.
                  </div>
                ) : (() => {
                  const stk = Number(activeSku.stock) || 0;
                  const skuCode = String(activeSku.sku || activeSku.kodeBarang || activeSku.id || "").toLowerCase();
                  const nameLower = String(activeSku.name || activeSku.nama || "").toLowerCase();
                  const reservedQty = workOrders
                    .filter((w) => w.status !== "SELESAI")
                    .filter((w) => {
                      const bSku = String(w.skuBahan || "").toLowerCase();
                      const bName = String(w.namaBahan || w.namaHasil || "").toLowerCase();
                      return (skuCode && bSku === skuCode) || (nameLower && bName.includes(nameLower.slice(0, 12)));
                    })
                    .reduce((s, w) => s + Number(w.qtyRencana || 0), 0);
                  const availQty = Math.max(0, stk - reservedQty);
                  const hppVal = fifoCostOf(activeSku);
                  const sellVal = Number(activeSku.price || 0);
                  const marginPct = sellVal > 0 ? Math.round(((sellVal - hppVal) / sellVal) * 100) : 0;
                  const isiDus = Number(activeSku.isiPerDus) || 1000;
                  const pCm = Number(activeSku.panjangCm || activeSku.lengthCm || 0);
                  const lCm = Number(activeSku.lebarCm || activeSku.widthCm || 0);
                  const tCm = Number(activeSku.tinggiCm || activeSku.heightCm || 0);
                  const imgUrl = activeSku.image || activeSku.imageUrl || activeSku.foto || activeSku.gambar || "";
                  const counterparts = findCompatibleCounterparts(activeSku, products);
                  const skuLogs = logs
                    .filter((l) => {
                      const txt = `${l.detail || ""} ${l.message || ""} ${l.action || ""}`.toLowerCase();
                      return (skuCode && txt.includes(skuCode)) || (nameLower && txt.includes(nameLower.slice(0, 10)));
                    })
                    .slice(0, 2);
                  return (
                    <>
                      <header className="flex items-start gap-3 border-b border-[#E5E7EB] pb-3">
                        <div className="h-16 w-16 shrink-0 overflow-hidden rounded-[12px] border border-[#E5E7EB] bg-[#F5F6F8] flex items-center justify-center text-[#6B7280]">
                          {imgUrl ? (
                            <img src={imgUrl} alt={activeSku.name || activeSku.nama || "Produk"} className="h-full w-full object-cover" />
                          ) : (
                            <Package size={24} />
                          )}
                        </div>
                        <div className="min-w-0 flex-1">
                          <div className="text-[10.5px] font-semibold uppercase tracking-[0.4px] text-[#6B7280]">Inspector SKU &amp; Kartu FIFO</div>
                          <h3 className="text-[15px] font-bold text-[#111827] leading-snug mt-0.5 truncate">{activeSku.name || activeSku.nama}</h3>
                          <div className="flex flex-wrap items-center gap-1.5 text-[11px] text-[#6B7280] mt-1">
                            <span className="tabular-nums font-semibold text-[#8E0E24]">{activeSku.sku || activeSku.kodeBarang || activeSku.id}</span>
                            <span>·</span>
                            <span>{activeSku.size || "-"}</span>
                            <span>·</span>
                            <span>{activeSku.category || activeSku.material || classifyMacroCategory(activeSku)}</span>
                          </div>
                        </div>
                      </header>

                      <div className="grid grid-cols-3 gap-2 text-center">
                        <div className="rounded-[12px] border border-[#E5E7EB] bg-[#F5F6F8] p-2">
                          <div className="text-[10.5px] text-[#6B7280]">Stok Fisik</div>
                          <div className="text-sm font-bold tabular-nums text-[#111827] mt-0.5">{stk.toLocaleString("id-ID")}</div>
                        </div>
                        <div className="rounded-[12px] border border-[#E5E7EB] bg-[#FEF3C7]/60 dark:bg-amber-950/35 dark:border-amber-800/60 p-2">
                          <div className="text-[10.5px] text-[#B45309]">Reservasi WO</div>
                          <div className="text-sm font-bold tabular-nums text-[#B45309] mt-0.5">{reservedQty.toLocaleString("id-ID")}</div>
                        </div>
                        <div className="rounded-[12px] border border-[#BBF7D0] bg-[#ECFDF3]/70 dark:bg-[#0D281E] dark:border-[#164E38] p-2">
                          <div className="text-[10.5px] text-[#0C844B]">Tersedia</div>
                          <div className="text-sm font-bold tabular-nums text-[#0C844B] mt-0.5">{availQty.toLocaleString("id-ID")}</div>
                        </div>
                      </div>

                      {counterparts.length > 0 && (
                        <div className="space-y-1.5">
                          <div className="text-[11px] font-semibold uppercase tracking-wide text-[#6B7280]">
                            Pasangan {classifyMacroCategory(activeSku) === "BODY" ? "Tutup / Lid" : "Body Cup"} Kompatibel
                          </div>
                          <div className="flex flex-wrap gap-1.5">
                            {counterparts.map((cp) => (
                              <button
                                key={cp.id}
                                type="button"
                                onClick={() => setSelectedSkuId(cp.id)}
                                className="inline-flex items-center gap-1 rounded-[8px] border border-[#E5E7EB] bg-[#F5F6F8] hover:border-[#F5C2C7] hover:bg-[#FDF2F4] px-2.5 py-1 text-[11px] font-semibold text-[#111827] cursor-pointer transition-colors"
                              >
                                <span className="truncate max-w-[150px]">{cp.name || cp.nama}</span>
                                <span className="tabular-nums text-[#0C844B]">({Number(cp.stock || 0).toLocaleString("id-ID")})</span>
                              </button>
                            ))}
                          </div>
                        </div>
                      )}

                      <div className="rounded-[12px] border border-[#E5E7EB] bg-[#F5F6F8] p-3 space-y-1.5 text-xs">
                        {!isOperator && (
                          <>
                            <div className="flex justify-between"><span className="text-[#6B7280]">HPP Batch (FIFO)</span><span className="font-semibold tabular-nums">Rp {hppVal.toLocaleString("id-ID")}</span></div>
                            <div className="flex justify-between"><span className="text-[#6B7280]">Harga Jual</span><span className="font-bold tabular-nums text-[#111827]">Rp {sellVal.toLocaleString("id-ID")}</span></div>
                            <div className="flex justify-between"><span className="text-[#6B7280]">Estimasi Margin</span><span className="font-bold tabular-nums text-[#0C844B]">{marginPct}%</span></div>
                          </>
                        )}
                        <div className="flex justify-between border-t border-[#E5E7EB] pt-1.5">
                          <span className="text-[#6B7280]">Dimensi &amp; Isi Dus</span>
                          <span className="font-semibold tabular-nums text-[#111827]">
                            {isiDus.toLocaleString("id-ID")} pcs {pCm > 0 && lCm > 0 && tCm > 0 ? `(${pCm}×${lCm}×${tCm}cm)` : "· Dimensi belum diisi"}
                          </span>
                        </div>
                        {!isOperator && skuLogs.length > 0 && (
                          <div className="border-t border-[#E5E7EB] pt-1.5 space-y-0.5 text-[11px] text-[#4B5563]">
                            <div className="font-semibold text-[#6B7280]">Mutasi FIFO Terakhir:</div>
                            {skuLogs.map((l, idx) => (
                              <div key={l.id || idx} className="truncate tabular-nums">
                                • {String(l.timestamp || l.createdAt || "").slice(0, 10)} — {l.action || l.detail || "Mutasi stok"}
                              </div>
                            ))}
                          </div>
                        )}
                      </div>

                      <div className="grid grid-cols-2 gap-2">
                        <button type="button" onClick={() => setStockCardProduct(activeSku)} className="col-span-2 btn-brand w-full text-xs py-2">
                          <History size={14} /> Buka Kartu Stok FIFO &amp; Penyesuaian
                        </button>
                        {!isOperator && (
                          <button type="button" onClick={() => openEditHpp(activeSku)} className="btn-secondary text-xs py-2">
                            <Calculator size={13} /> Atur HPP
                          </button>
                        )}
                        <button type="button" onClick={() => setQrProduct(activeSku)} className={`btn-secondary text-xs py-2 ${isOperator ? "col-span-2" : ""}`}>
                          <QrCode size={13} /> Cetak QR Dus
                        </button>
                        {!isOperator && (
                          <>
                            <button
                              type="button"
                              onClick={() => {
                                setEditingSkuId(activeSku.id);
                                setNewSkuForm({
                                  sku: activeSku.sku || activeSku.kodeBarang || "",
                                  name: activeSku.name || activeSku.nama || "",
                                  size: activeSku.size || "16 oz",
                                  category: activeSku.category || "PP Bening",
                                  price: Number(activeSku.price || 0),
                                  costPrice: Number(activeSku.costPrice || 0),
                                  stock: Number(activeSku.stock || 0),
                                  minStock: getEffectiveReorderPoint(activeSku),
                                  leadTimeDays: Number(activeSku.leadTimeDays ?? 7),
                                  isiPerDus: Number(activeSku.isiPerDus || 1000),
                                  panjangCm: Number(activeSku.panjangCm || activeSku.lengthCm || 42),
                                  lebarCm: Number(activeSku.lebarCm || activeSku.widthCm || 36),
                                  tinggiCm: Number(activeSku.tinggiCm || activeSku.heightCm || 48)
                                });
                                setIsNewSkuOpen(true);
                              }}
                              className="btn-secondary text-xs py-2"
                            >
                              <Pencil size={13} /> Edit SKU
                            </button>
                            <button
                              type="button"
                              onClick={async () => {
                                if (!window.confirm(`Hapus SKU "${activeSku.name || activeSku.nama}" dari master produk?`)) return;
                                await fetchStoreApi(`/products/${encodeURIComponent(activeSku.id)}`, { method: "DELETE" });
                                setSelectedSkuId(null);
                                load();
                              }}
                              className="inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-full bg-[#FDF2F4] hover:bg-[#FCE7EB] border border-[#F5C2C7] text-[#8E0E24] text-xs font-semibold cursor-pointer"
                            >
                              <Trash2 size={13} /> Hapus SKU
                            </button>
                          </>
                        )}
                      </div>
                    </>
                  );
                })()}
              </div>
            </aside>
          </div>
        );
      })()}

      {editHppTarget && (() => {
        const totalHppPreview =
          (Number(hppForm.modalCup) || 0) +
          (Number(hppForm.biayaTutup) || 0) +
          (Number(hppForm.biayaSablon) || 0) +
          (Number(hppForm.biayaOngkir) || 0) +
          (Number(hppForm.biayaTambahan) || 0);
        const jualPreview = Number(hppForm.hargaJual) || 0;
        const marginPreview = jualPreview > 0 ? Math.round(((jualPreview - totalHppPreview) / jualPreview) * 100) : 0;
        const tgt = Number(hppForm.targetMargin) || 25;
        const saranPreview = tgt < 100 ? Math.ceil(totalHppPreview / (1 - tgt / 100)) : totalHppPreview;
        return (
          <div className="fixed inset-0 z-50 bg-black/50 backdrop-blur-[1px] flex items-center justify-center p-4">
            <form onSubmit={handleSaveHpp} className="bento-card w-full max-w-lg p-6 space-y-4">
              <div className="flex justify-between items-center">
                <div>
                  <h3 className="font-bold text-base text-[#111827]">Atur Resep HPP &amp; Harga Jual</h3>
                  <p className="text-xs text-[#6B7280]">
                    {editHppTarget.name || editHppTarget.nama} •{" "}
                    <b>{selectedHppCustomer === "STANDAR" ? "Standar Semua Customer" : selectedHppCustomer}</b>
                  </p>
                </div>
                <button type="button" onClick={() => setEditHppTarget(null)} className="p-1.5 rounded-lg hover:bg-[#F3F4F6] cursor-pointer">
                  <X size={16} />
                </button>
              </div>

              <div className="grid grid-cols-2 sm:grid-cols-3 gap-2.5">
                <label className="text-[11px] font-bold text-[#6B7280]">
                  Modal Cup (Rp)
                  <input type="number" className="bento-input num-mono mt-1" value={hppForm.modalCup} onChange={(e) => setHppForm({ ...hppForm, modalCup: e.target.value })} />
                </label>
                <label className="text-[11px] font-bold text-[#6B7280]">
                  Biaya Tutup (Rp)
                  <input type="number" className="bento-input num-mono mt-1" value={hppForm.biayaTutup} onChange={(e) => setHppForm({ ...hppForm, biayaTutup: e.target.value })} />
                </label>
                <label className="text-[11px] font-bold text-[#6B7280]">
                  Sablon / Pcs (Rp)
                  <input type="number" className="bento-input num-mono mt-1" value={hppForm.biayaSablon} onChange={(e) => setHppForm({ ...hppForm, biayaSablon: e.target.value })} />
                </label>
                <label className="text-[11px] font-bold text-[#6B7280]">
                  Ongkir / Pcs (Rp)
                  <input type="number" className="bento-input num-mono mt-1" value={hppForm.biayaOngkir} onChange={(e) => setHppForm({ ...hppForm, biayaOngkir: e.target.value })} />
                </label>
                <label className="text-[11px] font-bold text-[#6B7280]">
                  Fee / Tambahan (Rp)
                  <input type="number" className="bento-input num-mono mt-1" value={hppForm.biayaTambahan} onChange={(e) => setHppForm({ ...hppForm, biayaTambahan: e.target.value })} />
                </label>
                <label className="text-[11px] font-bold text-[#6B7280]">
                  Target Margin (%)
                  <input type="number" className="bento-input num-mono mt-1" value={hppForm.targetMargin} onChange={(e) => setHppForm({ ...hppForm, targetMargin: e.target.value })} />
                </label>
              </div>

              <label className="block text-[11px] font-bold text-[#6B7280]">
                Harga Jual ke Customer (Rp / Pcs)
                <input type="number" className="bento-input num-mono mt-1 font-bold" value={hppForm.hargaJual} onChange={(e) => setHppForm({ ...hppForm, hargaJual: e.target.value })} required />
              </label>

              <div className="rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] p-3.5 grid grid-cols-3 gap-2 text-xs">
                <div>
                  <div className="text-[10px] font-bold uppercase text-[#6B7280]">Total HPP</div>
                  <div className="num-mono font-bold text-[#111827] mt-0.5">Rp {totalHppPreview.toLocaleString("id-ID")}</div>
                </div>
                <div>
                  <div className="text-[10px] font-bold uppercase text-[#6B7280]">Margin Aktual</div>
                  <div className={`num-mono font-bold mt-0.5 ${marginPreview < tgt ? "text-[#8E0E24]" : "text-emerald-700"}`}>
                    {marginPreview}% ({marginPreview < tgt ? "Di bawah target" : "Sehat"})
                  </div>
                </div>
                <div>
                  <div className="text-[10px] font-bold uppercase text-[#6B7280]">Harga Saran</div>
                  <div className="num-mono font-bold text-[#8E0E24] mt-0.5">Rp {saranPreview.toLocaleString("id-ID")}</div>
                </div>
              </div>

              <div className="flex justify-end gap-2">
                <button type="button" onClick={() => setEditHppTarget(null)} className="btn-secondary text-xs cursor-pointer">Batal</button>
                <button type="submit" className="btn-brand text-xs cursor-pointer">Simpan Resep HPP</button>
              </div>
            </form>
          </div>
        );
      })()}

      {isReorderOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
          <div className="bento-card w-full max-w-2xl p-6 space-y-4 max-h-[85vh] overflow-y-auto">
            <div className="flex justify-between items-center">
              <div>
                <h3 className="font-bold text-base">Automated Reordering Rules (Min-Max Stok)</h3>
                <p className="text-xs text-[#6B7280]">Daftar SKU kritis di bawah stok minimum dengan saran order kelipatan dus.</p>
              </div>
              <button type="button" onClick={() => setIsReorderOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            {reorderMsg && <div className="text-xs font-bold text-emerald-600">{reorderMsg}</div>}
            <div className="overflow-x-auto">
              <table className="w-full text-left text-xs">
                <thead>
                  <tr className="border-b border-[#E5E7EB] text-[#6B7280] text-[10px] uppercase">
                    <th className="py-2 px-2">SKU / Item</th>
                    <th className="py-2 px-2 text-right">Stok</th>
                    <th className="py-2 px-2 text-right">Saran Order</th>
                    <th className="py-2 px-2 text-right">Estimasi</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB]">
                  {reorderList.length === 0 ? (
                    <tr><td colSpan={4} className="py-6 text-center text-emerald-600 font-bold">Semua stok di atas batas minimum.</td></tr>
                  ) : (
                    reorderList.map((r) => (
                      <tr key={r.sku}>
                        <td className="py-2 px-2">
                          <div className="font-bold">{r.nama}</div>
                          <div className="text-[10px] text-[#6B7280]">
                            {r.sku} • {r.prioritas} • Min {(r.reorderPoint ?? r.minStock ?? 1000).toLocaleString("id-ID")}
                            {r.leadTimeDays ? ` • LT ${r.leadTimeDays} hr (${r.leadTimeSource === "PO_AKTUAL" ? "PO Aktual" : "Estimasi"})` : ""}
                          </div>
                        </td>
                        <td className="py-2 px-2 text-right tabular-nums text-[#8E0E24] font-bold">{r.stock.toLocaleString("id-ID")}</td>
                        <td className="py-2 px-2 text-right tabular-nums font-bold">{r.saranDus} Dus ({r.saranPcs.toLocaleString("id-ID")} pcs)</td>
                        <td className="py-2 px-2 text-right tabular-nums">Rp {r.estimasiTotal.toLocaleString("id-ID")}</td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
            {reorderList.length > 0 && (
              <button onClick={handleGenerateDraftPo} className="w-full py-2.5 rounded-xl bg-[#8E0E24] text-white text-xs font-bold cursor-pointer">
                Buat Draft PO Otomatis untuk {reorderList.length} SKU Kritis
              </button>
            )}
          </div>
        </div>
      )}

      {/* #16: KARTU STOK FIFO, RIWAYAT BARANG MASUK PO & RIWAYAT HARGA BELI */}
      {stockCardProduct && (() => {
        const skuVal = String(stockCardProduct.sku || stockCardProduct.kodeBarang || stockCardProduct.id || "");
        const skuKey = skuVal.toLowerCase();
        const prodName = String(stockCardProduct.name || stockCardProduct.nama || "Produk");
        const nameKey = prodName.toLowerCase();
        const stk = Number(stockCardProduct.stock) || 0;
        const moves = [];

        workOrders.forEach((w) => {
          const tgl = String(w.completedAt || w.tanggal || w.createdAt || "-").slice(0, 10);
          if (String(w.skuBahan || "").toLowerCase() === skuKey || String(w.namaBahan || "").toLowerCase() === nameKey) {
            const used = Number(w.qtyJadi || 0) + Number(w.qtyScrap || 0) || Number(w.qtyRencana || 0);
            moves.push({ tgl, tipe: "Keluar Bahan WO", ref: w.id, qty: -used, note: `Untuk ${w.namaHasil || "Sablon"} (${w.status})` });
          }
          if (String(w.skuHasil || "").toLowerCase() === skuKey || String(w.namaHasil || "").toLowerCase() === nameKey) {
            const out = Number(w.qtyJadi || 0);
            if (out > 0) moves.push({ tgl, tipe: "Hasil Jadi WO", ref: w.id, qty: out, note: `Scrap: ${Number(w.qtyScrap || 0)} pcs` });
          }
        });

        invoices.forEach((inv) => {
          const tgl = String(inv.tanggal || inv.createdAt || "-").slice(0, 10);
          (inv.items || []).forEach((it) => {
            const itSku = String(it.sku || it.productId || it.id || "").toLowerCase();
            const itName = String(it.name || it.nama || "").toLowerCase();
            if ((skuKey && itSku === skuKey) || (nameKey && itName && (itName.includes(nameKey) || nameKey.includes(itName)))) {
              const q = Number(it.quantity || it.qty || 0);
              if (q > 0) moves.push({ tgl, tipe: "Penjualan Invoice", ref: inv.nomorInvoice || inv.id, qty: -q, note: inv.customerName || "-" });
            }
          });
        });

        logs.forEach((l) => {
          const det = String(l.details || "");
          const logSku = String(l.sku || "").toLowerCase();
          const matchByProduct =
            (l.productId && l.productId === stockCardProduct.id) ||
            (skuKey && logSku === skuKey) ||
            (skuVal && det.toLowerCase().includes(skuKey)) ||
            (prodName && det.toLowerCase().includes(nameKey));
          if (matchByProduct) {
            moves.push({
              tgl: String(l.timestamp || "-").slice(0, 10),
              tipe: l.action === "SCRAP_REJECT" ? "Scrap / Reject" : l.action === "STOCK_OPNAME" ? "Stok Opname" : (l.action || "Mutasi Log"),
              action: l.action || "",
              ref: l.reasonCode || l.id || "-",
              qty: typeof l.qtyChange === "number" ? l.qtyChange : null,
              note: l.reason || det,
            });
          }
        });

        skuHistory.receipts.forEach((r) => {
          (r.matchedItems || r.items || []).forEach((it) => {
            const qtyIn = Number(it.qtyBagus || 0);
            if (qtyIn > 0) {
              moves.push({
                tgl: r.tanggalTerima || "-",
                tipe: "Barang Masuk PO",
                ref: r.noPo || r.id,
                qty: qtyIn,
                note: isOperator
                  ? `Reject: ${Number(it.qtyReject || 0)} pcs · Saldo: ${Number(it.saldoSesudah || 0).toLocaleString("id-ID")}`
                  : `${r.supplierName || "-"} · HPP Rp ${Number(it.hppEfektif || it.hargaBeli || 0).toLocaleString("id-ID")}`
              });
            }
          });
        });

        moves.sort((a, b) => String(b.tgl).localeCompare(String(a.tgl)));

        return (
          <SlideOverDrawer
            open={Boolean(stockCardProduct)}
            onClose={() => setStockCardProduct(null)}
            title={prodName}
            subtitle={`Kartu Stok FIFO & Reservasi Produksi · ${skuVal}`}
            widthClass="max-w-3xl"
          >
            {(() => {
              const reservasi = Number(stockCardProduct.stokReservasi || 0) || workOrders
                .filter((w) => w.status !== "SELESAI" && (String(w.skuBahan || "").toLowerCase() === skuKey || String(w.namaBahan || "").toLowerCase() === nameKey))
                .reduce((s, w) => s + Number(w.qtyRencana || 0), 0);
              const tersedia = Math.max(0, stk - reservasi);
              const receiptsList = skuHistory.receipts || [];
              const priceHistList = [...(skuHistory.priceHistory || [])].reverse();
              return (
                <div className="space-y-4">
                  <div className={`grid grid-cols-2 ${isOperator ? "sm:grid-cols-3" : "sm:grid-cols-4"} gap-3 text-xs`}>
                    <div className="p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB]">
                      <div className="text-[10px] text-[#6B7280] uppercase font-bold">Stok Fisik</div>
                      <div className="tabular-nums font-bold text-sm text-[#111827] mt-0.5">{stk.toLocaleString("id-ID")} pcs</div>
                    </div>
                    <div className="p-3 rounded-xl bg-[#FEF3C7]/40 border border-[#FCD34D]">
                      <div className="text-[10px] text-[#B45309] uppercase font-bold">Reservasi WO</div>
                      <div className="tabular-nums font-bold text-sm text-[#B45309] mt-0.5">{reservasi.toLocaleString("id-ID")} pcs</div>
                    </div>
                    <div className="p-3 rounded-xl bg-[#ECFDF3] border border-[#A7F3D0]">
                      <div className="text-[10px] text-[#0D8A4E] uppercase font-bold">Stok Tersedia</div>
                      <div className="tabular-nums font-bold text-sm text-[#0D8A4E] mt-0.5">{tersedia.toLocaleString("id-ID")} pcs</div>
                    </div>
                    {!isOperator && (
                      <div className="p-3 rounded-xl bg-[#FDF2F4] border border-[#8E0E24]/20">
                        <div className="text-[10px] text-[#8E0E24] uppercase font-bold">HPP FIFO Terakhir</div>
                        <div className="tabular-nums font-bold text-sm text-[#8E0E24] mt-0.5">
                          Rp {Number(stockCardProduct.costPrice || Math.round((stockCardProduct.price || 0) * 0.68)).toLocaleString("id-ID")}
                        </div>
                      </div>
                    )}
                  </div>

                  {/* Tabs Kartu Stok #16 */}
                  <div className="flex flex-wrap items-center gap-1.5 border-b border-[#E5E7EB] pb-2">
                    <button
                      type="button"
                      onClick={() => setStockCardTab("MASUK_PO")}
                      className={`px-3 py-1.5 rounded-full text-xs font-semibold cursor-pointer ${
                        stockCardTab === "MASUK_PO" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"
                      }`}
                    >
                      Riwayat Barang Masuk PO ({receiptsList.length})
                    </button>
                    {!isOperator && (
                      <button
                        type="button"
                        onClick={() => setStockCardTab("HARGA_BELI")}
                        className={`px-3 py-1.5 rounded-full text-xs font-semibold cursor-pointer ${
                          stockCardTab === "HARGA_BELI" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"
                        }`}
                      >
                        Riwayat Harga Beli ({priceHistList.length})
                      </button>
                    )}
                    <button
                      type="button"
                      onClick={() => setStockCardTab("MUTASI_SEMUA")}
                      className={`px-3 py-1.5 rounded-full text-xs font-semibold cursor-pointer ${
                        stockCardTab === "MUTASI_SEMUA" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"
                      }`}
                    >
                      Semua Mutasi &amp; Penyesuaian ({moves.length})
                    </button>
                  </div>

                  {stockCardTab === "MASUK_PO" ? (
                    <div className="space-y-2.5">
                      {skuHistoryLoading ? (
                        <div className="p-6 text-center text-xs text-[#6B7280]">Memuat riwayat barang masuk PO...</div>
                      ) : receiptsList.length === 0 ? (
                        <div className="bento-card p-6 text-center space-y-2">
                          <div className="text-xs text-[#6B7280]">Belum ada transaksi Barang Masuk PO yang tercatat untuk SKU ini.</div>
                          <button type="button" onClick={() => openPoDrawer("TERIMA_PO")} className="btn-secondary text-xs py-1.5 px-3">
                            <Plus size={12} /> Catat Terima Barang PO
                          </button>
                        </div>
                      ) : (
                        receiptsList.map((r) => {
                          const it = (r.matchedItems || r.items || [])[0] || {};
                          const sjDoc = r.docs?.suratJalan;
                          const fkDoc = r.docs?.fakturSupplier;
                          const qcDoc = r.docs?.fisikQc;
                          return (
                            <div key={r.id} className="bento-card p-3.5 space-y-2.5 text-xs">
                              <div className="flex flex-wrap items-start justify-between gap-2">
                                <div>
                                  <div className="flex flex-wrap items-center gap-2">
                                    <span className="num-mono font-bold text-[#8E0E24]">{r.noPo}</span>
                                    <span className="num-mono text-[#6B7280]">{r.tanggalTerima}</span>
                                    {!isOperator && r.noFakturSupplier && (
                                      <span className="px-2 py-0.5 rounded-full bg-[#F2F4F7] text-[#111827] text-[10.5px] font-semibold num-mono">
                                        Faktur: {r.noFakturSupplier}
                                      </span>
                                    )}
                                  </div>
                                  <div className="mt-0.5 text-[11px] text-[#6B7280]">
                                    Supplier:{" "}
                                    {isOperator ? (
                                      <span className="font-semibold text-[#111827]">Supplier PO</span>
                                    ) : (
                                      <button
                                        type="button"
                                        onClick={() => setSupplierProfileName(r.supplierName)}
                                        className="font-bold text-[#8E0E24] hover:underline cursor-pointer"
                                      >
                                        {r.supplierName || "-"} →
                                      </button>
                                    )}
                                  </div>
                                </div>

                                <div className="text-right num-mono">
                                  <div className="font-bold text-[#0C844B]">+{Number(it.qtyBagus || 0).toLocaleString("id-ID")} pcs</div>
                                  <div className="text-[10.5px] text-[#6B7280]">
                                    Reject: <b className={Number(it.qtyReject || 0) > 0 ? "text-[#8E0E24]" : ""}>{Number(it.qtyReject || 0).toLocaleString("id-ID")}</b>
                                    {" · "}Saldo: {Number(it.saldoSebelum || 0).toLocaleString("id-ID")} → <b>{Number(it.saldoSesudah || 0).toLocaleString("id-ID")}</b>
                                  </div>
                                </div>
                              </div>

                              {!isOperator && (
                                <div className="grid grid-cols-3 gap-2 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] px-3 py-2 text-[11px]">
                                  <div>
                                    <span className="text-[#6B7280] block">Harga Beli</span>
                                    <b className="num-mono text-[#111827]">Rp {Number(it.hargaBeli || 0).toLocaleString("id-ID")}/pcs</b>
                                  </div>
                                  <div>
                                    <span className="text-[#6B7280] block">Alokasi Ongkir</span>
                                    <b className="num-mono text-[#111827]">Rp {Number(it.alokasiOngkir || 0).toLocaleString("id-ID")}</b>
                                  </div>
                                  <div>
                                    <span className="text-[#6B7280] block">HPP FIFO Efektif</span>
                                    <b className="num-mono text-[#8E0E24]">Rp {Number(it.hppEfektif || 0).toLocaleString("id-ID")}/pcs</b>
                                  </div>
                                </div>
                              )}

                              <div className="flex flex-wrap items-center justify-between gap-2 pt-1">
                                <div className="flex flex-wrap items-center gap-1.5">
                                  {sjDoc?.id ? (
                                    <button
                                      type="button"
                                      onClick={() => setPreviewDoc({ ...sjDoc, category: "surat_jalan" })}
                                      className="inline-flex items-center gap-1 px-2.5 py-1 rounded-[8px] bg-[#ECFDF3] border border-[#BBF7D0] text-[#0C844B] text-[11px] font-semibold cursor-pointer"
                                    >
                                      <Eye size={12} /> Foto Surat Jalan
                                    </button>
                                  ) : (
                                    <span className="text-[11px] text-[#6B7280] px-2 py-1 rounded-[8px] bg-[#F2F4F7]">Tanpa Surat Jalan</span>
                                  )}

                                  {!isOperator && (fkDoc?.id ? (
                                    <button
                                      type="button"
                                      onClick={() => setPreviewDoc({ ...fkDoc, category: "faktur_supplier" })}
                                      className="inline-flex items-center gap-1 px-2.5 py-1 rounded-[8px] bg-[#FDF2F4] border border-[#F5C2C7] text-[#8E0E24] text-[11px] font-semibold cursor-pointer"
                                    >
                                      <FileText size={12} /> Foto Faktur Supplier
                                    </button>
                                  ) : (
                                    <span className="text-[11px] text-[#B45309] px-2 py-1 rounded-[8px] bg-[#FEF3C7]">Faktur Menyusul</span>
                                  ))}

                                  {qcDoc?.id && (
                                    <button
                                      type="button"
                                      onClick={() => setPreviewDoc({ ...qcDoc, category: "fisik_qc" })}
                                      className="inline-flex items-center gap-1 px-2.5 py-1 rounded-[8px] bg-[#F2F4F7] border border-[#E5E7EB] text-[#111827] text-[11px] font-semibold cursor-pointer"
                                    >
                                      <Eye size={12} /> Foto Fisik/QC
                                    </button>
                                  )}
                                </div>

                                {!isOperator && (!r.noFakturSupplier || !fkDoc?.id || r.matchingStatus === "MENUNGGU_FAKTUR") && (
                                  <button
                                    type="button"
                                    onClick={() => openPoDrawer("SUSUL_FAKTUR", null, r.id)}
                                    className="btn-brand py-1 px-3 text-[11px]"
                                  >
                                    <FileText size={12} /> Susulkan Faktur
                                  </button>
                                )}
                              </div>
                            </div>
                          );
                        })
                      )}
                    </div>
                  ) : stockCardTab === "HARGA_BELI" && !isOperator ? (
                    <div className="bento-card overflow-hidden">
                      <div className="overflow-x-auto">
                        <table className="w-full text-left text-xs">
                          <thead>
                            <tr className="border-b border-[#E5E7EB] bg-[#F8F9FA] text-[#6B7280] text-[10px] uppercase font-bold">
                              <th className="py-2.5 px-3">Tanggal</th>
                              <th className="py-2.5 px-2">No. PO / Faktur</th>
                              <th className="py-2.5 px-2">Supplier</th>
                              <th className="py-2.5 px-2 text-right">Qty</th>
                              <th className="py-2.5 px-2 text-right">Harga Beli</th>
                              <th className="py-2.5 px-2 text-right">HPP FIFO</th>
                              <th className="py-2.5 px-3 text-right">Perubahan %</th>
                            </tr>
                          </thead>
                          <tbody className="divide-y divide-[#E5E7EB]">
                            {priceHistList.length === 0 ? (
                              <tr><td colSpan={7} className="py-6 text-center text-[#6B7280]">Belum ada riwayat harga beli PO untuk SKU ini.</td></tr>
                            ) : (
                              priceHistList.map((ev, idx) => {
                                const pct = Number(ev.deltaPct || 0);
                                const hasPrev = ev.prevHargaBeli !== null && ev.prevHargaBeli !== undefined;
                                return (
                                  <tr key={`${ev.receiptId}-${idx}`}>
                                    <td className="py-2 px-3 num-mono text-[#6B7280] whitespace-nowrap">{ev.tanggal || "-"}</td>
                                    <td className="py-2 px-2">
                                      <div className="font-semibold text-[#8E0E24] num-mono">{ev.noPo}</div>
                                      <div className="text-[10px] text-[#6B7280] num-mono">{ev.noFakturSupplier || "-"}</div>
                                    </td>
                                    <td className="py-2 px-2">
                                      <button
                                        type="button"
                                        onClick={() => setSupplierProfileName(ev.supplierName)}
                                        className="font-semibold text-[#111827] hover:text-[#8E0E24] hover:underline cursor-pointer text-left"
                                      >
                                        {ev.supplierName || "-"}
                                      </button>
                                    </td>
                                    <td className="py-2 px-2 text-right num-mono">{Number(ev.qtyBagus || 0).toLocaleString("id-ID")}</td>
                                    <td className="py-2 px-2 text-right num-mono font-bold text-[#111827]">
                                      Rp {Number(ev.hargaBeli || 0).toLocaleString("id-ID")}
                                    </td>
                                    <td className="py-2 px-2 text-right num-mono text-[#4B5563]">
                                      Rp {Number(ev.hppEfektif || 0).toLocaleString("id-ID")}
                                    </td>
                                    <td className="py-2 px-3 text-right whitespace-nowrap">
                                      {!hasPrev ? (
                                        <span className="px-2 py-0.5 rounded-full bg-[#F2F4F7] text-[#4B5563] text-[10.5px] font-semibold">Harga Awal</span>
                                      ) : pct > 0 ? (
                                        <span className="inline-flex items-center gap-0.5 px-2 py-0.5 rounded-full bg-[#FDF2F4] text-[#8E0E24] text-[10.5px] font-bold num-mono">
                                          <TrendingUp size={11} /> +{pct}%
                                        </span>
                                      ) : pct < 0 ? (
                                        <span className="inline-flex items-center gap-0.5 px-2 py-0.5 rounded-full bg-[#ECFDF3] text-[#0C844B] text-[10.5px] font-bold num-mono">
                                          <TrendingDown size={11} /> {pct}%
                                        </span>
                                      ) : (
                                        <span className="px-2 py-0.5 rounded-full bg-[#F2F4F7] text-[#4B5563] text-[10.5px] font-semibold num-mono">0%</span>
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
                  ) : (
                    <>
                      {/* Quick Penyesuaian Stok */}
                      <form
                        onSubmit={async (e) => {
                          e.preventDefault();
                          const qtyVal = Math.abs(Number(stockAdj.qty) || 0);
                          if (!qtyVal) return;
                          setStockAdjBusy(true);
                          try {
                            const signed = stockAdj.type === "in" ? qtyVal : -qtyVal;
                            const isScrap = stockAdj.type === "scrap";
                            await fetchStoreApi(`/products/${stockCardProduct.id}/stock`, {
                              method: "POST",
                              body: JSON.stringify({
                                quantityChange: signed,
                                type: stockAdj.type,
                                movementType: isScrap ? "SCRAP_REJECT" : "ADJUSTMENT",
                                reasonCode: isScrap ? (stockAdj.reasonCode || "GAGAL_SABLON") : undefined,
                                reason: stockAdj.reason || (isScrap ? "Scrap / Reject Produksi" : "Penyesuaian Kartu Stok FIFO"),
                              }),
                            });
                            setStockCardProduct(null);
                            load();
                          } finally {
                            setStockAdjBusy(false);
                          }
                        }}
                        className="p-3.5 rounded-[16px] bg-[#F8F9FA] dark:bg-[#1E2536] border border-[#E5E7EB] space-y-2.5"
                      >
                        <div className="text-[11px] font-bold uppercase text-[#6B7280]">Penyesuaian Stok &amp; Catat Scrap / Reject</div>
                        <div className="grid grid-cols-1 sm:grid-cols-4 gap-2">
                          <select className="bento-input text-xs" value={stockAdj.type} onChange={(e) => setStockAdj({ ...stockAdj, type: e.target.value })}>
                            <option value="in">+ Masuk</option>
                            <option value="out">− Keluar</option>
                            <option value="scrap">⚠ Scrap / Reject Produksi</option>
                          </select>
                          <input
                            type="number"
                            min={1}
                            className="bento-input num-mono text-xs"
                            placeholder="Qty (pcs)"
                            value={stockAdj.qty}
                            onChange={(e) => setStockAdj({ ...stockAdj, qty: Number(e.target.value) })}
                            required
                          />
                          {stockAdj.type === "scrap" ? (
                            <select
                              className="bento-input text-xs sm:col-span-2"
                              value={stockAdj.reasonCode || "GAGAL_SABLON"}
                              onChange={(e) => setStockAdj({ ...stockAdj, reasonCode: e.target.value })}
                            >
                              <option value="GAGAL_SABLON">Gagal Sablon / Tinta Meluber</option>
                              <option value="PENYOK_RUSAK">Cup Penyok / Retak / Rusak</option>
                              <option value="SAMPLE">Sample QC / Sales</option>
                              <option value="KADALUARSA">Tinta Kering / Kedaluwarsa</option>
                              <option value="LAINNYA">Alasan Reject Lainnya</option>
                            </select>
                          ) : (
                            <input
                              className="bento-input text-xs sm:col-span-2"
                              placeholder="Alasan penyesuaian..."
                              value={stockAdj.reason}
                              onChange={(e) => setStockAdj({ ...stockAdj, reason: e.target.value })}
                            />
                          )}
                        </div>
                        {stockAdj.type === "scrap" && (
                          <input
                            className="bento-input text-xs"
                            placeholder="Catatan detail (mis. WO / Operator / Shift)..."
                            value={stockAdj.reason}
                            onChange={(e) => setStockAdj({ ...stockAdj, reason: e.target.value })}
                          />
                        )}
                        <div className="flex justify-end">
                          <button type="submit" disabled={stockAdjBusy} className="btn-brand text-xs py-1.5 px-4">
                            {stockAdjBusy ? "Menyimpan..." : "Simpan Penyesuaian"}
                          </button>
                        </div>
                      </form>

                      <div className="overflow-x-auto border border-[#E5E7EB] rounded-[16px]">
                        <table className="w-full text-left text-xs">
                          <thead>
                            <tr className="border-b border-[#E5E7EB] bg-[#F8F9FA] text-[#6B7280] text-[10px] uppercase">
                              <th className="py-2.5 px-3">Tanggal</th>
                              <th className="py-2.5 px-3">Sumber / Mutasi</th>
                              <th className="py-2.5 px-3">Referensi</th>
                              <th className="py-2.5 px-3 text-right">Perubahan (Pcs)</th>
                              <th className="py-2.5 px-3">Catatan</th>
                            </tr>
                          </thead>
                          <tbody className="divide-y divide-[#E5E7EB]">
                            {moves.length === 0 ? (
                              <tr><td colSpan={5} className="py-6 text-center text-[#6B7280]">Belum ada riwayat mutasi tercatat untuk SKU ini.</td></tr>
                            ) : (
                              moves.map((m, idx) => {
                                const isScrapMove = m.action === "SCRAP_REJECT" || /scrap|reject/i.test(String(m.tipe || ""));
                                return (
                                <tr key={`${m.ref}-${idx}`}>
                                  <td className="py-2 px-3 tabular-nums text-[#6B7280] whitespace-nowrap">{m.tgl}</td>
                                  <td className="py-2 px-3 font-bold text-[#111827]">
                                    {isScrapMove ? (
                                      <span className="inline-flex items-center gap-1 rounded-full bg-[#FDF2F4] dark:bg-[#8E0E24]/25 px-2 py-0.5 text-[10.5px] font-bold text-[#8E0E24] dark:text-[#FCA5A5]">
                                        Scrap / Reject
                                      </span>
                                    ) : m.tipe}
                                  </td>
                                  <td className="py-2 px-3 tabular-nums text-[#8E0E24] font-semibold whitespace-nowrap">{m.ref}</td>
                                  <td className={`py-2 px-3 text-right tabular-nums font-bold whitespace-nowrap ${m.qty > 0 ? "text-[#0D8A4E]" : m.qty < 0 ? "text-[#8E0E24]" : "text-[#6B7280]"}`}>
                                    {m.qty === null ? "Audit Log" : `${m.qty > 0 ? "+" : ""}${m.qty.toLocaleString("id-ID")}`}
                                  </td>
                                  <td className="py-2 px-3 text-[#6B7280]">{m.note}</td>
                                </tr>
                                );
                              })
                            )}
                          </tbody>
                        </table>
                      </div>
                    </>
                  )}
                </div>
              );
            })()}
          </SlideOverDrawer>
        );
      })()}

      {qrProduct && (() => {
        const { skuVal, namaVal, isiVal, tglVal, batchVal, qrPayload } = buildQrLabelData(
          qrProduct,
          selectedBatchWo,
          workOrders[0]?.id
        );
        const defaultBatch = workOrders[0]?.id || `BATCH-${tglVal}`;
        return (
          <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
            <div className="bento-card w-full max-w-sm p-6 space-y-4 text-center">
              <div className="flex justify-between items-center text-left">
                <div>
                  <h3 className="font-bold text-base">Label QR Dus Gudang</h3>
                  <p className="text-[11px] text-[#6B7280]">Traceable Batch/WO • Opname &amp; Surat Jalan</p>
                </div>
                <button type="button" onClick={() => setQrProduct(null)} className="cursor-pointer"><X size={16} /></button>
              </div>
              <div className="text-left space-y-1.5">
                <label className="block text-[10px] font-bold uppercase text-[#6B7280]">Batch / No. Work Order (SPK)</label>
                {workOrders.length > 0 && (
                  <select
                    className="bento-input tabular-nums text-xs"
                    value={batchVal}
                    onChange={(e) => setSelectedBatchWo(e.target.value)}
                  >
                    <option value={`BATCH-${tglVal}`}>Batch Harian ({`BATCH-${tglVal}`})</option>
                    {workOrders.map((w) => (
                      <option key={w.id} value={w.id}>{w.id} • {w.namaHasil || w.skuHasil || "WO"} ({w.status})</option>
                    ))}
                  </select>
                )}
                <input
                  className="bento-input tabular-nums text-xs"
                  placeholder={`atau ketik manual, misal ${defaultBatch}`}
                  value={selectedBatchWo}
                  onChange={(e) => setSelectedBatchWo(e.target.value)}
                />
              </div>
              <div
                className="p-4 rounded-[16px] border border-[#E5E7EB] inline-block mx-auto"
                style={{ backgroundColor: "#FFFFFF" }}
              >
                {qrDataUrl ? (
                  <img src={qrDataUrl} alt={`QR ${skuVal}`} className="w-44 h-44 mx-auto block" />
                ) : (
                  <div className="w-44 h-44 flex items-center justify-center text-xs text-[#6B7280]">Membuat QR...</div>
                )}
              </div>
              <div className="space-y-1">
                <div className="font-bold text-sm">{namaVal}</div>
                <div className="tabular-nums text-xs text-[#8E0E24] font-bold">{skuVal} • Isi {isiVal.toLocaleString("id-ID")} Pcs / Dus</div>
                <div className="tabular-nums text-[11px] font-bold text-[#6B7280]">Batch/WO: {batchVal} • Tgl: {tglVal}</div>
                <div className="tabular-nums text-[10px] text-[#6B7280] break-all">{qrPayload}</div>
              </div>
              <div className="grid grid-cols-2 gap-2">
                <button
                  type="button"
                  onClick={() => downloadSingleQrPng(qrProduct, selectedBatchWo, workOrders[0]?.id)}
                  className="inline-flex items-center justify-center gap-1.5 py-2.5 rounded-xl border border-[#E5E7EB] bg-white text-[#111827] text-xs font-bold cursor-pointer hover:bg-[#F5F6F8]"
                >
                  <Download size={14} /> Unduh PNG
                </button>
                <button
                  type="button"
                  onClick={() => openBulkQrPrintWindow([qrProduct], {
                    customBatch: selectedBatchWo,
                    defaultBatchFallback: workOrders[0]?.id,
                    title: `Label QR ${skuVal}`,
                  })}
                  className="inline-flex items-center justify-center gap-1.5 py-2.5 rounded-xl bg-[#111827] text-white text-xs font-bold cursor-pointer"
                >
                  <Printer size={14} /> Cetak Label Ini
                </button>
              </div>
              <button
                type="button"
                disabled={qrBulkBusy || filtered.length === 0}
                onClick={async () => {
                  setQrBulkBusy(true);
                  try {
                    await openBulkQrPrintWindow(filtered, {
                      customBatch: selectedBatchWo,
                      defaultBatchFallback: workOrders[0]?.id,
                      title: "Label QR Dus Gudang (Semua SKU Terfilter)",
                    });
                  } finally {
                    setQrBulkBusy(false);
                  }
                }}
                className="w-full inline-flex items-center justify-center gap-1.5 py-2.5 rounded-xl bg-[#8E0E24] text-white text-xs font-bold cursor-pointer disabled:opacity-50"
              >
                <QrCode size={14} /> {qrBulkBusy ? "Menyiapkan Semua QR..." : `Cetak / Ekspor Semua QR (${filtered.length} SKU)`}
              </button>
            </div>
          </div>
        );
      })()}
      {/* MODAL LACAK BATCH / LOT QR DUS */}
      {batchTraceOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
          <div className="bento-card w-full max-w-2xl p-6 space-y-4 max-h-[88vh] overflow-y-auto">
            <div className="flex justify-between items-center">
              <div>
                <h3 className="font-bold text-base">Lacak Batch / Lot QR Dus</h3>
                <p className="text-[11px] text-[#6B7280]">Scan QR Dus atau ketik kode Batch / No. WO / No. PO untuk melacak asal &amp; distribusi</p>
              </div>
              <button type="button" onClick={() => setBatchTraceOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <form
              onSubmit={(e) => {
                e.preventDefault();
                handleTraceBatch(batchTraceQuery);
              }}
              className="flex flex-col sm:flex-row gap-2"
            >
              <input
                className="bento-input tabular-nums flex-1 text-xs"
                placeholder='Tempel JSON hasil scan QR atau ketik BATCH-2026-11-26 / WO-...'
                value={batchTraceQuery}
                onChange={(e) => setBatchTraceQuery(e.target.value)}
              />
              <button type="submit" disabled={batchTraceLoading} className="btn-brand text-xs px-4 py-2 shrink-0">
                <Search size={13} /> {batchTraceLoading ? "Melacak..." : "Lacak Batch"}
              </button>
            </form>
            {batchTraceError && (
              <div className="rounded-xl border border-[#F5C2C7] bg-[#FDF2F4] dark:bg-[#8E0E24]/25 dark:border-[#8E0E24]/40 p-3 text-xs font-semibold text-[#8E0E24] dark:text-[#FCA5A5]">
                {batchTraceError}
              </div>
            )}
            {batchTraceResult && (() => {
              const { batchId, matchedProducts = [], purchaseOrders: trPo = [], workOrders: trWo = [], logs: trLogs = [], shipments: trSj = [] } = batchTraceResult;
              const emptyAll = matchedProducts.length === 0 && trPo.length === 0 && trWo.length === 0 && trLogs.length === 0 && trSj.length === 0;
              return (
                <div className="space-y-3 text-xs">
                  <div className="rounded-xl border border-[#E5E7EB] bg-[#F8F9FA] dark:bg-[#1E2536] px-3 py-2 flex items-center justify-between">
                    <span className="text-[#6B7280]">Kata Kunci Batch:</span>
                    <span className="font-bold tabular-nums text-[#8E0E24] dark:text-[#FCA5A5]">{batchId}</span>
                  </div>
                  {emptyAll ? (
                    <div className="py-6 text-center text-[#6B7280] border border-dashed border-[#E5E7EB] rounded-xl">
                      Belum ditemukan catatan produk FIFO, PO, WO, maupun Surat Jalan untuk kode batch ini.
                    </div>
                  ) : (
                    <>
                      {matchedProducts.length > 0 && (
                        <div className="space-y-1.5">
                          <div className="text-[11px] font-bold uppercase text-[#6B7280]">Batch Stok FIFO ({matchedProducts.length} SKU)</div>
                          {matchedProducts.map((mp) => (
                            <div key={mp.productId} className="rounded-xl border border-[#E5E7EB] p-3 space-y-1">
                              <div className="flex justify-between font-bold">
                                <span>{mp.nama} ({mp.sku})</span>
                                <span className="tabular-nums text-[#0C844B] dark:text-emerald-400">Stok: {Number(mp.stock || 0).toLocaleString("id-ID")} pcs</span>
                              </div>
                              {(mp.batches || []).map((b, i) => (
                                <div key={`${b.id}-${i}`} className="text-[11px] text-[#6B7280] flex justify-between">
                                  <span>{b.id} · {b.tanggal || "-"} · {b.keterangan || "Batch"}</span>
                                  <span className="tabular-nums font-semibold">Sisa {Number(b.sisaQty ?? b.qty ?? 0).toLocaleString("id-ID")} pcs</span>
                                </div>
                              ))}
                            </div>
                          ))}
                        </div>
                      )}
                      {trPo.length > 0 && (
                        <div className="space-y-1.5">
                          <div className="text-[11px] font-bold uppercase text-[#6B7280]">Asal PO Supplier ({trPo.length})</div>
                          <div className="rounded-xl border border-[#E5E7EB] divide-y divide-[#E5E7EB]">
                            {trPo.map((po) => (
                              <div key={po.id} className="p-2.5 flex justify-between">
                                <span className="font-semibold">{po.noPo} · {po.supplier}</span>
                                <span className="text-[#6B7280] tabular-nums">{po.tanggal} ({po.status})</span>
                              </div>
                            ))}
                          </div>
                        </div>
                      )}
                      {trWo.length > 0 && (
                        <div className="space-y-1.5">
                          <div className="text-[11px] font-bold uppercase text-[#6B7280]">Produksi / Work Order ({trWo.length})</div>
                          <div className="rounded-xl border border-[#E5E7EB] divide-y divide-[#E5E7EB]">
                            {trWo.map((wo) => (
                              <div key={wo.id} className="p-2.5 flex justify-between">
                                <span className="font-semibold">{wo.id} · {wo.namaHasil || wo.skuHasil} (Op: {wo.operator})</span>
                                <span className="text-[#6B7280] tabular-nums">{wo.tanggal} ({wo.status})</span>
                              </div>
                            ))}
                          </div>
                        </div>
                      )}
                      {trSj.length > 0 && (
                        <div className="space-y-1.5">
                          <div className="text-[11px] font-bold uppercase text-[#6B7280]">Pengiriman / Surat Jalan ({trSj.length})</div>
                          <div className="rounded-xl border border-[#E5E7EB] divide-y divide-[#E5E7EB]">
                            {trSj.map((sj) => (
                              <div key={sj.id} className="p-2.5 flex justify-between">
                                <span className="font-semibold">{sj.nomorSuratJalan} · {sj.customerName}</span>
                                <span className="text-[#6B7280] tabular-nums">{sj.tanggal} ({sj.status})</span>
                              </div>
                            ))}
                          </div>
                        </div>
                      )}
                      {trLogs.length > 0 && (
                        <div className="space-y-1.5">
                          <div className="text-[11px] font-bold uppercase text-[#6B7280]">Audit &amp; Mutasi Log ({trLogs.length})</div>
                          <div className="rounded-xl border border-[#E5E7EB] divide-y divide-[#E5E7EB] max-h-40 overflow-y-auto">
                            {trLogs.map((l, i) => (
                              <div key={`${l.id || i}`} className="p-2 text-[11px] flex justify-between gap-2">
                                <span>{l.details || l.reason || l.action}</span>
                                <span className="text-[#6B7280] tabular-nums shrink-0">{String(l.timestamp || "").slice(0, 10)}</span>
                              </div>
                            ))}
                          </div>
                        </div>
                      )}
                    </>
                  )}
                </div>
              );
            })()}
          </div>
        </div>
      )}

      {/* SLIDE-OVER DRAWER #21: TAMBAH / EDIT SKU */}
      <SlideOverDrawer
        open={isNewSkuOpen}
        onClose={() => { setIsNewSkuOpen(false); setEditingSkuId(null); }}
        title={editingSkuId ? "Edit Master SKU Produk Cup" : "Tambah SKU Master Produk Cup"}
        subtitle="Kelola cup polos, cup sablon, tutup lid, atau bahan baku lengkap dengan dimensi dus"
        widthClass="max-w-lg"
      >
        <form
          onSubmit={async (e) => {
            e.preventDefault();
            const endpoint = editingSkuId ? `/products/${encodeURIComponent(editingSkuId)}` : "/products";
            const payload = {
              ...newSkuForm,
              minStock: Math.max(0, Number(newSkuForm.minStock ?? 1000)),
              reorderPoint: Math.max(0, Number(newSkuForm.minStock ?? 1000)),
              leadTimeDays: Math.max(1, Number(newSkuForm.leadTimeDays ?? 7)),
            };
            await fetchStoreApi(endpoint, { method: editingSkuId ? "PUT" : "POST", body: JSON.stringify(payload) });
            setIsNewSkuOpen(false);
            setEditingSkuId(null);
            load();
          }}
          className="space-y-3"
        >
          <input className="bento-input" placeholder="Kode SKU (mis. CUP-16-PP-OVAL) *" value={newSkuForm.sku} onChange={(e) => setNewSkuForm({ ...newSkuForm, sku: e.target.value })} required />
          <input className="bento-input" placeholder="Nama Produk *" value={newSkuForm.name} onChange={(e) => setNewSkuForm({ ...newSkuForm, name: e.target.value })} required />
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
            {[
              { field: "category", label: "Kategori Produk" },
              { field: "material", label: "Material" },
              { field: "brand", label: "Merk" },
              { field: "model", label: "Model" },
              { field: "size", label: "Ukuran" },
              { field: "color", label: "Warna" },
            ].map((spec) => (
              <ScrollableCategoryPicker
                key={spec.field}
                label={spec.label}
                categories={skuSpecOptions[spec.field] || []}
                suggestedCategories={(skuSpecOptions[spec.field] || []).slice(0, 4)}
                selected={newSkuForm[spec.field] || ""}
                onSelect={(val) => setNewSkuForm((prev) => ({ ...prev, [spec.field]: val }))}
                onAddCategory={(val) => {
                  addSkuSpecOption(spec.field, val);
                  setNewSkuForm((prev) => ({ ...prev, [spec.field]: val }));
                }}
                onDeleteCategory={(val) => deleteSkuSpecOption(spec.field, val)}
                allowManage
              />
            ))}
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
            <input type="number" className="bento-input num-mono" placeholder="Harga Jual" value={newSkuForm.price} onChange={(e) => setNewSkuForm({ ...newSkuForm, price: Number(e.target.value) })} required />
            <input type="number" className="bento-input num-mono" placeholder="HPP Modal" value={newSkuForm.costPrice} onChange={(e) => setNewSkuForm({ ...newSkuForm, costPrice: Number(e.target.value) })} />
            <input type="number" className="bento-input num-mono" placeholder="Stok Awal (pcs)" value={newSkuForm.stock} onChange={(e) => setNewSkuForm({ ...newSkuForm, stock: Number(e.target.value) })} />
          </div>
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
            <input type="number" className="bento-input num-mono" placeholder="Isi/Dus" value={newSkuForm.isiPerDus} onChange={(e) => setNewSkuForm({ ...newSkuForm, isiPerDus: Number(e.target.value) })} />
            <input type="number" className="bento-input num-mono" placeholder="P (cm)" value={newSkuForm.panjangCm} onChange={(e) => setNewSkuForm({ ...newSkuForm, panjangCm: Number(e.target.value) })} />
            <input type="number" className="bento-input num-mono" placeholder="L (cm)" value={newSkuForm.lebarCm} onChange={(e) => setNewSkuForm({ ...newSkuForm, lebarCm: Number(e.target.value) })} />
            <input type="number" className="bento-input num-mono" placeholder="T (cm)" value={newSkuForm.tinggiCm} onChange={(e) => setNewSkuForm({ ...newSkuForm, tinggiCm: Number(e.target.value) })} />
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
            <div>
              <label className="block text-[10.5px] font-semibold text-[#6B7280] mb-0.5">Gramasi / pcs (gr)</label>
              <input type="number" step="0.1" className="bento-input num-mono" placeholder="8" value={newSkuForm.gramasiPcs ?? 8} onChange={(e) => setNewSkuForm({ ...newSkuForm, gramasiPcs: Number(e.target.value) })} />
            </div>
            <div>
              <label className="block text-[10.5px] font-semibold text-[#6B7280] mb-0.5">Isi / Slop (pcs)</label>
              <input type="number" className="bento-input num-mono" placeholder="50" value={newSkuForm.isiPerSlop ?? 50} onChange={(e) => setNewSkuForm({ ...newSkuForm, isiPerSlop: Number(e.target.value) })} />
            </div>
            <div>
              <label className="block text-[10.5px] font-semibold text-[#6B7280] mb-0.5">Berat Dus (kg)</label>
              <input type="number" step="0.1" className="bento-input num-mono" placeholder="8.6" value={newSkuForm.beratDusKg ?? 0} onChange={(e) => setNewSkuForm({ ...newSkuForm, beratDusKg: Number(e.target.value) })} />
            </div>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
            <div>
              <label className="block text-[10.5px] font-semibold text-[#6B7280] mb-0.5">Min. Stok / Reorder Point (pcs)</label>
              <input type="number" min={0} className="bento-input num-mono" placeholder="1000" value={newSkuForm.minStock ?? 1000} onChange={(e) => setNewSkuForm({ ...newSkuForm, minStock: Number(e.target.value) })} />
            </div>
            <div>
              <label className="block text-[10.5px] font-semibold text-[#6B7280] mb-0.5">Lead Time Supplier (hari)</label>
              <input type="number" min={1} className="bento-input num-mono" placeholder="7" value={newSkuForm.leadTimeDays ?? 7} onChange={(e) => setNewSkuForm({ ...newSkuForm, leadTimeDays: Number(e.target.value) })} />
            </div>
          </div>
          <button type="submit" className="btn-brand w-full py-2.5">Simpan SKU Baru</button>
        </form>
      </SlideOverDrawer>

      {/* #20: DRAWER TERIMA BARANG PO / BUAT PO / SUSUL FAKTUR */}
      <ReceivePoDrawer
        open={poDrawerState.open}
        onClose={() => setPoDrawerState((s) => ({ ...s, open: false, matchData: null }))}
        products={products}
        suppliers={supplierDirectory.length > 0 ? supplierDirectory : suppliers}
        purchaseOrders={purchaseOrders}
        initialMode={poDrawerState.mode}
        initialPo={poDrawerState.po}
        initialReceiptId={poDrawerState.receiptId}
        initialMatchData={poDrawerState.matchData || null}
        isOperator={isOperator}
        onPreviewDoc={(doc) => setPreviewDoc(doc)}
        onSuccess={() => {
          load();
          if (stockCardProduct) {
            fetchStoreApi(`/purchase-orders/sku-history/${encodeURIComponent(stockCardProduct.id || stockCardProduct.sku || stockCardProduct.kodeBarang)}`)
              .then((res) => {
                if (res?.success && res.data) {
                  setSkuHistory({ receipts: res.data.receipts || [], priceHistory: res.data.priceHistory || [] });
                }
              });
          }
        }}
      />

      {/* OPSI 1 + OPSI 2: BARANG KELUAR HARIAN MASSAL (PASTE WA + PAIRING CUP-LID) */}
      <BatchStockOutDrawer
        open={isBatchOutOpen}
        onClose={() => setIsBatchOutOpen(false)}
        products={products}
        isOperator={isOperator}
        onSuccess={() => load()}
      />

      {/* #28: DRAWER PROFIL SUPPLIER (RIWAYAT PO & RIWAYAT HARGA BELI) */}
      {!isOperator && (
        <SupplierProfileDrawer
          open={Boolean(supplierProfileName)}
          onClose={() => setSupplierProfileName("")}
          supplierName={supplierProfileName}
          products={products}
          onPreviewDoc={(doc) => setPreviewDoc(doc)}
          onAttachFaktur={(receiptId) => openPoDrawer("SUSUL_FAKTUR", null, receiptId)}
          onOpenReceiveForPo={(po) => openPoDrawer("TERIMA_PO", po, null)}
          onUpdated={load}
        />
      )}

      {/* LIGHTBOX PRATINJAU FOTO SURAT JALAN / FAKTUR / FISIK QC */}
      <DocLightboxModal
        doc={previewDoc}
        onClose={() => setPreviewDoc(null)}
      />

      {/* DRAWER IMPOR EXCEL STOK HARIAN INDOPACK */}
      <SlideOverDrawer
        open={isImportExcelOpen}
        onClose={() => !importBusy && setIsImportExcelOpen(false)}
        title="Impor Excel Master & Stok Gudang"
        subtitle="Mendukung file Excel Stok IndoPack (STOCK HARIAN / DASHBOARD STOK CUP) ataupun tabel standar"
        widthClass="max-w-2xl"
      >
        <div className="space-y-4">
          <div className="p-4 rounded-xl border border-dashed border-[#D1D5DB] bg-[#F9FAFB] space-y-2">
            <label className="block text-xs font-bold text-[#111827]">Pilih File Excel Stok (.xlsx / .xls)</label>
            <input type="file" accept=".xlsx,.xls,.csv" onChange={handleParseStockExcel} className="bento-input text-xs" />
          </div>
          {importMsg && (
            <div className="text-xs font-semibold px-3 py-2 rounded-xl bg-[#ECFDF3] text-[#0C844B] border border-[#A7F3D0]">
              {importMsg}
            </div>
          )}
          {importPreviewRows.length > 0 && (
            <>
              <div className="text-xs text-[#6B7280] font-medium">
                Sheet sumber: <strong className="text-[#111827]">{importSheetName}</strong> · Total {importPreviewRows.length} SKU siap diimpor
              </div>
              <div className="max-h-80 overflow-y-auto border border-[#E5E7EB] rounded-xl">
                <table className="w-full text-left text-xs">
                  <thead className="bg-[#F3F4F6] text-[#6B7280] text-[10.5px] uppercase sticky top-0">
                    <tr>
                      <th className="py-2 px-2.5">SKU</th>
                      <th className="py-2 px-2.5">Nama Item</th>
                      <th className="py-2 px-2.5">Kategori</th>
                      <th className="py-2 px-2.5 text-right">Stok (Pcs)</th>
                      <th className="py-2 px-2.5 text-right">HPP/Pcs</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-[#F3F4F6]">
                    {importPreviewRows.map((row) => (
                      <tr key={row.sku}>
                        <td className="py-2 px-2.5 num-mono text-[11px] font-semibold text-[#8E0E24]">{row.sku}</td>
                        <td className="py-2 px-2.5 text-[#111827]">{row.name}</td>
                        <td className="py-2 px-2.5 text-[#6B7280]">{row.category}</td>
                        <td className="py-2 px-2.5 text-right num-mono font-bold">{row.stock.toLocaleString("id-ID")}</td>
                        <td className="py-2 px-2.5 text-right num-mono">Rp {row.costPrice.toLocaleString("id-ID")}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
              <button
                type="button"
                disabled={importBusy}
                onClick={handleCommitStockExcel}
                className="btn-brand w-full py-2.5"
              >
                {importBusy ? "Menyimpan ke Gudang..." : `Simpan ${importPreviewRows.length} SKU ke Master Stok`}
              </button>
            </>
          )}
        </div>
      </SlideOverDrawer>

      {/* MODAL GOODS ISSUE: CATAT PEMAKAIAN TINTA & BAHAN */}
      {isGoodsIssueOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 backdrop-blur-xs flex items-center justify-center p-4 overflow-y-auto">
          <form onSubmit={handleSaveGoodsIssue} className="bento-card w-full max-w-md mx-auto rounded-2xl p-6 space-y-4 my-auto">
            <div className="flex items-center justify-between pb-2 border-b border-[#E5E7EB]">
              <h3 className="text-base font-extrabold text-[#111827] flex items-center gap-1.5">
                <Droplets size={16} className="text-[#8E0E24]" /> Catat Pemakaian Tinta &amp; Bahan
              </h3>
              <button type="button" onClick={() => setIsGoodsIssueOpen(false)} className="p-1 rounded-lg hover:bg-[#F3F4F6] text-[#6B7280] cursor-pointer">
                <X size={16} />
              </button>
            </div>
            {goodsIssueMsg && (
              <div className="p-2.5 rounded-xl bg-[#ECFDF3] border border-[#BBF7D0] text-xs font-semibold text-[#0C844B]">
                {goodsIssueMsg}
              </div>
            )}
            <div>
              <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Pilih Bahan / Tinta / Perlengkapan *</label>
              <select
                className="bento-input text-xs w-full h-11"
                value={goodsIssueForm.productId}
                onChange={(e) => setGoodsIssueForm({ ...goodsIssueForm, productId: e.target.value })}
                required
              >
                {(bahanProducts.length > 0 ? bahanProducts : products).map((p) => (
                  <option key={p.id} value={p.id}>
                    {p.name || p.nama} ({p.sku || p.id}) — Sisa: {Number(p.stock || 0).toLocaleString("id-ID")}
                  </option>
                ))}
              </select>
            </div>
            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Jumlah Pakai *</label>
                <input
                  type="number"
                  min={1}
                  className="bento-input w-full h-11 num-mono font-bold"
                  value={goodsIssueForm.qty}
                  onChange={(e) => setGoodsIssueForm({ ...goodsIssueForm, qty: e.target.value })}
                  required
                />
              </div>
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Satuan Pemakaian</label>
                <select
                  className="bento-input w-full h-11 text-xs"
                  value={goodsIssueForm.unitLabel}
                  onChange={(e) => setGoodsIssueForm({ ...goodsIssueForm, unitLabel: e.target.value })}
                >
                  <option value="Kaleng">Kaleng</option>
                  <option value="Liter">Liter</option>
                  <option value="Roll">Roll</option>
                  <option value="Pack">Pack / Bal</option>
                  <option value="Pcs">Pcs</option>
                </select>
              </div>
            </div>
            <div>
              <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">No. WO / Catatan Pemakaian (Opsional)</label>
              <input
                className="bento-input w-full h-11 text-xs"
                placeholder="Mis. WO-014 · Buka 1 kaleng tinta hitam mesin 2"
                value={goodsIssueForm.notes}
                onChange={(e) => setGoodsIssueForm({ ...goodsIssueForm, notes: e.target.value })}
              />
            </div>
            <div className="flex items-center justify-end gap-2 pt-1">
              <button type="button" onClick={() => setIsGoodsIssueOpen(false)} className="btn-secondary text-xs">
                Batal
              </button>
              <button type="submit" disabled={goodsIssueBusy} className="btn-brand text-xs">
                {goodsIssueBusy ? "Menyimpan..." : "Potong Stok Bahan"}
              </button>
            </div>
          </form>
        </div>
      )}

      {/* DRAWER MASTER ASET SCREEN SABLON CUSTOMER */}
      <SlideOverDrawer
        open={isScreensOpen}
        onClose={() => setIsScreensOpen(false)}
        title="Master Aset Screen Sablon Customer"
        subtitle="Kelola kode screen logo customer, lokasi rak, kondisi siap pakai / re-afdruk, dan histori pemakaian WO"
        widthClass="max-w-3xl"
      >
        <div className="space-y-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <SearchInput
              value={screenSearch}
              onChange={(e) => setScreenSearch(e.target.value)}
              placeholder="Cari kode screen, customer, logo, lokasi rak..."
              className="w-64"
            />
            <button
              type="button"
              onClick={() => setShowNewScreenForm((v) => !v)}
              className="btn-brand text-xs"
            >
              <Plus size={13} /> {showNewScreenForm ? "Tutup Form" : "+ Tambah Screen Customer"}
            </button>
          </div>

          {screenMsg && (
            <div className="p-3 rounded-xl bg-[#ECFDF3] border border-[#BBF7D0] text-xs font-semibold text-[#0C844B]">
              {screenMsg}
            </div>
          )}

          {showNewScreenForm && (
            <form onSubmit={handleCreateCustomerScreen} className="rounded-[16px] border border-[#E5E7EB] bg-[#F8F9FA] p-4 space-y-3 text-xs">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Nama Customer *</label>
                  <input
                    list="screen-cust-datalist"
                    className="bento-input w-full text-xs"
                    placeholder="Ketik / pilih nama customer..."
                    value={newScreenForm.customerName}
                    onChange={(e) => {
                      const val = e.target.value;
                      const matched = screensCustomers.find((c) => String(c.name || "").toLowerCase() === val.trim().toLowerCase());
                      setNewScreenForm((prev) => ({
                        ...prev,
                        customerName: val,
                        customerId: matched?.id || prev.customerId,
                      }));
                    }}
                    required
                  />
                  <datalist id="screen-cust-datalist">
                    {screensCustomers.map((c) => (
                      <option key={c.id} value={c.name} />
                    ))}
                  </datalist>
                </div>
                <div>
                  <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Nama Logo / Desain *</label>
                  <input
                    className="bento-input w-full text-xs"
                    placeholder="Mis. Kopi Kenangan 16oz Oval"
                    value={newScreenForm.namaLogo}
                    onChange={(e) => setNewScreenForm({ ...newScreenForm, namaLogo: e.target.value })}
                    required
                  />
                </div>
                <div>
                  <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Ukuran Cup</label>
                  <input
                    className="bento-input w-full text-xs"
                    placeholder="Mis. 16 oz Oval / 12 oz Datar"
                    value={newScreenForm.ukuranCup}
                    onChange={(e) => setNewScreenForm({ ...newScreenForm, ukuranCup: e.target.value })}
                  />
                </div>
                <div>
                  <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Lokasi Rak Penyimpanan</label>
                  <input
                    className="bento-input w-full text-xs"
                    placeholder="Mis. Rak B2"
                    value={newScreenForm.lokasiRak}
                    onChange={(e) => setNewScreenForm({ ...newScreenForm, lokasiRak: e.target.value })}
                  />
                </div>
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Potong 1 Stok Blank Screen (Opsional)</label>
                  <select
                    className="bento-input w-full text-xs"
                    value={newScreenForm.blankScreenProductId}
                    onChange={(e) => setNewScreenForm({ ...newScreenForm, blankScreenProductId: e.target.value })}
                  >
                    <option value="">-- Tidak potong stok gudang --</option>
                    {products
                      .filter((p) => /screen|kain|mesh|t120|t150|bahan/i.test(`${p.name || ""} ${p.category || ""}`))
                      .map((p) => (
                        <option key={p.id} value={p.id}>
                          {p.name || p.nama} (Sisa: {Number(p.stock || 0).toLocaleString("id-ID")})
                        </option>
                      ))}
                  </select>
                </div>
                <div>
                  <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Status Awal</label>
                  <select
                    className="bento-input w-full text-xs"
                    value={newScreenForm.statusKondisi}
                    onChange={(e) => setNewScreenForm({ ...newScreenForm, statusKondisi: e.target.value })}
                  >
                    <option value="SIAP_PAKAI">Siap Pakai</option>
                    <option value="PERLU_REAFDRUK">Perlu Re-Afdruk</option>
                    <option value="RUSAK_AFKIR">Rusak / Afkir</option>
                  </select>
                </div>
              </div>
              <div className="flex justify-end gap-2">
                <button type="button" onClick={() => setShowNewScreenForm(false)} className="btn-secondary text-xs">
                  Batal
                </button>
                <button type="submit" className="btn-brand text-xs">
                  Simpan Screen Customer
                </button>
              </div>
            </form>
          )}

          <div className="overflow-x-auto rounded-xl border border-[#E5E7EB]">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b border-[#E5E7EB] bg-[#F5F6F8] text-[#6B7280] uppercase text-[10.5px] font-bold">
                  <th className="py-2.5 px-3">Kode &amp; Customer</th>
                  <th className="py-2.5 px-2">Logo &amp; Ukuran</th>
                  <th className="py-2.5 px-2">Lokasi Rak</th>
                  <th className="py-2.5 px-2">Status Kondisi</th>
                  <th className="py-2.5 px-3 text-right">Pakai</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#E5E7EB]">
                {screensLoading ? (
                  <tr><td colSpan={5} className="py-6 text-center text-[#6B7280]">Memuat aset screen...</td></tr>
                ) : (() => {
                  const q = screenSearch.trim().toLowerCase();
                  const rows = customerScreens.filter((s) =>
                    !q || `${s.kodeScreen || ""} ${s.customerName || ""} ${s.namaLogo || ""} ${s.lokasiRak || ""}`.toLowerCase().includes(q)
                  );
                  if (rows.length === 0) {
                    return (
                      <tr><td colSpan={5} className="py-6 text-center text-[#6B7280]">Belum ada screen sablon customer tercatat.</td></tr>
                    );
                  }
                  return rows.map((scr) => (
                    <tr key={scr.id}>
                      <td className="py-2.5 px-3">
                        <div className="font-bold num-mono text-[#8E0E24]">{scr.kodeScreen}</div>
                        <div className="font-semibold text-[#111827]">{scr.customerName}</div>
                      </td>
                      <td className="py-2.5 px-2">
                        <div className="font-semibold text-[#111827]">{scr.namaLogo}</div>
                        <div className="text-[10.5px] text-[#6B7280]">{scr.ukuranCup || "-"}</div>
                      </td>
                      <td className="py-2.5 px-2">
                        <input
                          defaultValue={scr.lokasiRak || ""}
                          onBlur={(e) => {
                            if (e.target.value !== (scr.lokasiRak || "")) {
                              handleUpdateScreenField(scr, { lokasiRak: e.target.value });
                            }
                          }}
                          placeholder="Rak..."
                          className="bento-input py-1 px-2 text-xs w-24"
                        />
                      </td>
                      <td className="py-2.5 px-2">
                        <select
                          value={scr.statusKondisi || "SIAP_PAKAI"}
                          onChange={(e) => handleUpdateScreenField(scr, { statusKondisi: e.target.value })}
                          className={`bento-input py-1 px-2 text-xs font-bold ${
                            scr.statusKondisi === "SIAP_PAKAI"
                              ? "text-[#0C844B]"
                              : scr.statusKondisi === "PERLU_REAFDRUK"
                              ? "text-[#B45309]"
                              : "text-[#8E0E24]"
                          }`}
                        >
                          <option value="SIAP_PAKAI">Siap Pakai</option>
                          <option value="PERLU_REAFDRUK">Perlu Re-Afdruk</option>
                          <option value="RUSAK_AFKIR">Rusak / Afkir</option>
                        </select>
                      </td>
                      <td className="py-2.5 px-3 text-right num-mono">
                        <button
                          type="button"
                          onClick={() =>
                            handleUpdateScreenField(scr, {
                              jumlahPakai: Number(scr.jumlahPakai || 0) + 1,
                              terakhirDipakai: new Date().toISOString().slice(0, 10),
                            })
                          }
                          className="px-2 py-0.5 rounded-full bg-[#F2F4F7] hover:bg-[#E5E7EB] text-[11px] font-bold text-[#111827] cursor-pointer"
                          title="Klik untuk catat +1x pemakaian"
                        >
                          {Number(scr.jumlahPakai || 0)}x +
                        </button>
                      </td>
                    </tr>
                  ));
                })()}
              </tbody>
            </table>
          </div>
        </div>
      </SlideOverDrawer>

      {/* MODAL: SCAN SURAT JALAN (DO) -> AI AUTO-MATCH PO TERBUKA */}
      {poMatchModal.open && (
        <div
          className="fixed inset-0 z-[70] bg-[#111827]/70 backdrop-blur-[2px] flex items-center justify-center p-4"
          onClick={() => !poMatchModal.busy && setPoMatchModal((prev) => ({ ...prev, open: false }))}
        >
          <div
            role="dialog"
            aria-modal="true"
            className="bg-white dark:bg-[#111827] rounded-[16px] border border-[#E5E7EB] dark:border-[#374151] shadow-xl w-full max-w-3xl max-h-[90vh] flex flex-col overflow-hidden"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="px-5 py-3.5 border-b border-[#E5E7EB] dark:border-[#374151] flex items-center justify-between gap-3">
              <div className="min-w-0">
                <div className="text-sm font-extrabold text-[#111827] dark:text-[#F9FAFB] flex items-center gap-1.5">
                  <Sparkles size={16} className="text-[#8E0E24]" />
                  <span>Scan Surat Jalan (DO) — AI Auto-Match PO</span>
                </div>
                <p className="text-[11px] text-[#6B7280] mt-0.5">
                  Upload foto/PDF Surat Jalan — AI mencari PO aktif yang cocok &amp; membandingkan qty sebelum Anda ACC masuk stok.
                </p>
              </div>
              <button
                type="button"
                disabled={poMatchModal.busy}
                onClick={() => setPoMatchModal((prev) => ({ ...prev, open: false }))}
                className="w-8 h-8 rounded-full bg-[#F2F4F7] hover:bg-[#E5E7EB] flex items-center justify-center cursor-pointer"
              >
                <X size={16} />
              </button>
            </div>

            <div className="p-5 overflow-y-auto space-y-4 text-xs">
              <div className="rounded-xl border border-dashed border-[#F5C2C7] bg-[#FDF2F4]/60 p-4 flex flex-wrap items-center justify-between gap-3">
                <div className="space-y-0.5">
                  <div className="font-bold text-[#8E0E24]">Pilih Foto atau PDF Surat Jalan / DO</div>
                  <div className="text-[11px] text-[#6B7280]">Maks. 5 MB (JPG, PNG, WebP, PDF) — read-only preview sampai Anda klik ACC.</div>
                </div>
                <label className="btn-brand py-2 px-3.5 text-xs cursor-pointer">
                  {poMatchModal.busy ? <Loader2 size={14} className="animate-spin" /> : <Camera size={14} />}
                  <span>{poMatchModal.busy ? "Menganalisa DO..." : "Upload & Analisa AI"}</span>
                  <input
                    type="file"
                    accept="image/jpeg,image/png,image/webp,application/pdf"
                    onChange={handleMatchDoFile}
                    disabled={poMatchModal.busy}
                    className="hidden"
                  />
                </label>
              </div>

              {poMatchModal.error && (
                <div className="rounded-xl border border-[#F5C2C7] bg-[#FDF2F4] p-3 text-[#8E0E24] font-semibold flex items-center gap-2">
                  <AlertTriangle size={15} /> {poMatchModal.error}
                </div>
              )}

              {poMatchModal.result && (() => {
                const { parsed, candidates = [] } = poMatchModal.result;
                return (
                  <div className="space-y-3">
                    <div className="rounded-xl bg-[#F8F9FA] dark:bg-[#1B202C] border border-[#E5E7EB] p-3 flex flex-wrap items-center justify-between gap-2">
                      <div>
                        <div className="font-bold text-[#111827] dark:text-[#F3F4F6]">
                          Hasil Scan: {parsed.docNumber || "DO / Invoice"} {parsed.docDate ? `(${parsed.docDate})` : ""}
                        </div>
                        <div className="text-[11px] text-[#6B7280]">
                          {!isOperator && parsed.supplierName ? `${parsed.supplierName} · ` : ""}{(parsed.items || []).length} item terbaca
                        </div>
                      </div>
                      <button
                        type="button"
                        onClick={() => {
                          const matchData = { parsed, candidate: null, uploadedDoc: poMatchModal.uploadedDoc };
                          setPoMatchModal((prev) => ({ ...prev, open: false }));
                          openPoDrawer("TERIMA_PO", null, null, matchData);
                        }}
                        className="btn-secondary py-1.5 px-3 text-[11px]"
                      >
                        Tidak Ada PO Cocok → Terima Langsung
                      </button>
                    </div>

                    {candidates.length === 0 ? (
                      <div className="rounded-xl border border-[#E5E7EB] p-4 text-center text-[#6B7280]">
                        Tidak ada PO terbuka yang aktif saat ini. Klik <b>Terima Langsung</b> di atas untuk memproses auto-fill.
                      </div>
                    ) : (
                      <div className="space-y-2.5">
                        <div className="text-[11px] font-bold uppercase text-[#6B7280]">Kandidat PO Terbuka Paling Cocok ({candidates.length})</div>
                        {candidates.map((cand) => {
                          const po = cand.po || {};
                          return (
                            <div
                              key={po.id}
                              className={`rounded-xl border p-3.5 space-y-2 ${
                                cand.isExactMatch ? "border-[#BBF7D0] bg-[#ECFDF3]/70" : "border-[#E5E7EB] bg-white dark:bg-[#0D1117]"
                              }`}
                            >
                              <div className="flex flex-wrap items-center justify-between gap-2">
                                <div>
                                  <div className="flex flex-wrap items-center gap-1.5">
                                    <span className="font-extrabold num-mono text-[#111827] dark:text-[#F3F4F6]">{po.noPo || po.id}</span>
                                    <span className="px-2 py-0.5 rounded-full bg-white border border-[#E5E7EB] text-[10.5px] font-bold num-mono">
                                      Cocok {cand.score}%
                                    </span>
                                    <span
                                      className={`px-2 py-0.5 rounded-full text-[10px] font-bold ${
                                        cand.isExactMatch ? "bg-[#0C844B] text-white" : "bg-[#FEF3C7] text-[#B45309]"
                                      }`}
                                    >
                                      {cand.isExactMatch ? "100% Cocok" : "Ada Selisih — Cek Detail"}
                                    </span>
                                  </div>
                                  <div className="text-[11px] text-[#6B7280] mt-0.5">
                                    {!isOperator ? `${po.supplier} · ` : ""}{po.status} · {String(po.tanggal || "").slice(0, 10)}
                                  </div>
                                </div>
                                <button
                                  type="button"
                                  onClick={() => {
                                    const matchData = { parsed, candidate: cand, uploadedDoc: poMatchModal.uploadedDoc };
                                    setPoMatchModal((prev) => ({ ...prev, open: false }));
                                    openPoDrawer("TERIMA_PO", po, null, matchData);
                                  }}
                                  className="btn-brand py-1.5 px-3 text-xs shrink-0"
                                >
                                  Review &amp; ACC PO Ini
                                </button>
                              </div>
                              <div className="space-y-1 pt-1 border-t border-[#E5E7EB]/70">
                                {(cand.itemDiffs || []).map((d, i) => (
                                  <div key={i} className="flex flex-wrap items-center justify-between gap-2 text-[11px]">
                                    <span className="text-[#111827] dark:text-[#E5E7EB] truncate max-w-[250px]">{d.nama || d.sku}</span>
                                    <span className="num-mono text-[#6B7280]">
                                      PO {Number(d.poQty || 0).toLocaleString("id-ID")} vs DO {Number(d.docQty || 0).toLocaleString("id-ID")} pcs ·{" "}
                                      <b className={d.status === "MATCH" ? "text-[#0C844B]" : "text-[#B45309]"}>{d.status}</b>
                                    </span>
                                  </div>
                                ))}
                              </div>
                            </div>
                          );
                        })}
                      </div>
                    )}
                  </div>
                );
              })()}
            </div>
          </div>
        </div>
      )}

      {/* MODAL MULTI-LAMPIRAN PO (PI INVOICE / BUKTI TRANSFER / SURAT JALAN / FAKTUR) */}
      <DocAttachmentsModal
        open={Boolean(poAttModal.po)}
        onClose={() => setPoAttModal({ po: null, list: [], loading: false })}
        title={poAttModal.po ? `Dokumen PO: ${poAttModal.po.noPo || poAttModal.po.id}` : "Dokumen PO"}
        subtitle={
          poAttModal.po
            ? `${isOperator ? "Supplier PO" : poAttModal.po.supplier || ""} · ${poAttModal.po.status || ""} · ${String(poAttModal.po.tanggal || "").slice(0, 10)}`
            : ""
        }
        attachments={poAttModal.list}
        loading={poAttModal.loading}
        canEdit={!isOperator}
        allowedDocTypes={isOperator ? ["SURAT_JALAN", "DOKUMEN_LAIN"] : undefined}
        onUploadFile={handleUploadPoAttachment}
        onDeleteAttachment={handleDeletePoAttachment}
      />

      {isDailyStockExportOpen && (
        <div className="fixed inset-0 z-50 bg-[#111827]/45 flex items-center justify-center p-4">
          <div className="bento-card w-full max-w-md p-6 space-y-4">
            <div className="flex items-center justify-between gap-2 border-b border-[#E5E7EB] pb-3">
              <div>
                <h3 className="font-extrabold text-base text-[#111827]">Ekspor Stok Barang Per Hari (.xlsx)</h3>
                <p className="text-xs text-[#6B7280] mt-0.5">
                  Pilih tanggal untuk mengunduh posisi stok &amp; riwayat mutasi pada hari tersebut.
                </p>
              </div>
              <button
                type="button"
                onClick={() => setIsDailyStockExportOpen(false)}
                className="p-1.5 rounded-lg hover:bg-[#F3F4F6] cursor-pointer"
              >
                <X size={16} />
              </button>
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold text-[#374151]">Tanggal Posisi Stok</label>
              <IndoDateInput
                value={exportDailyDate}
                onChange={(iso) => setExportDailyDate(iso || new Date().toISOString().slice(0, 10))}
                ariaLabel="Tanggal Ekspor Stok"
              />
            </div>

            <div className="p-3 rounded-xl bg-[#F9FAFB] border border-[#E5E7EB] text-xs text-[#4B5563] space-y-1">
              <div className="font-bold text-[#111827]">File Excel berisi 2 sheet otomatis:</div>
              <div>
                1. <b>Stok Per {fmtDateDmy(exportDailyDate)}</b>: Saldo Awal Hari, Masuk, Keluar, Saldo Akhir (Pcs/Dus)
                {!isOperator ? ", Harga Beli / HPP FIFO, Total Nilai Stok (HPP), & Harga Jual." : "."}
              </div>
              <div>
                2. <b>Mutasi {fmtDateDmy(exportDailyDate)}</b>: Rincian semua barang masuk/keluar/opname pada tanggal tersebut.
              </div>
            </div>

            <div className="flex items-center justify-end gap-2">
              <button
                type="button"
                onClick={() => setIsDailyStockExportOpen(false)}
                className="btn-secondary"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={handleExportPerDay}
                className="btn-brand"
              >
                <Download size={14} /> Unduh Excel Stok Per Tanggal
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
