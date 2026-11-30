import { useState, useEffect } from "react";
import * as XLSX from "xlsx";
import { KeyRound, ShieldCheck, Building, Users, ScrollText, Plus, Download, Upload, X, Pencil, Tag, Star, CheckCircle2, Trash2, Database, FileSpreadsheet, MessageSquare, Factory, Lock, CreditCard } from "lucide-react";
import { fetchStoreApi, ensureCleanLocalCache } from "../../utils/api";
import { exportToExcel } from "../../utils/excelExport";
import { parseStockWorkbook, parsePembukuanFullWorkbook, computeBufferSha256 } from "../../utils/excelImportParser";
import { checkImportHashExists, recordImportHash } from "../../utils/vpsImportHashes";
import { subscribeVpsSync } from "../../utils/vpsRealtime";
import { BankLogoBadge } from "../shared/BrandBadges";
import IndoDateInput from "../shared/IndoDateInput";
import { MachineManagerPanel, DEFAULT_PRODUCTION_MACHINES, summarizeMachines } from "../shared/MachineManagerModal";

const PROTECTED_OWNER_EMAILS = new Set([
  "andrisyah484@gmail.com",
  "julianokrizzayoga@gmail.com",
  "rafkazrul@gmail.com",
  "dinaardiva@gmail.com",
]);

function isProtectedOwnerAccount(u) {
  if (!u) return false;
  const email = String(u.email || "").trim().toLowerCase();
  const role = String(u.role || "").trim().toLowerCase();
  return role === "owner" || role === "super admin" || role === "superadmin" || PROTECTED_OWNER_EMAILS.has(email);
}

const DEFAULT_WA_TEMPLATES = {
  tagihan: "Halo {{CUSTOMER}}, berikut ringkasan tagihan {{NO_INVOICE}} PT IndoPack Lestari.\nTotal: {{TOTAL}} · Sisa: {{SISA}}.\nMohon transfer ke Rekening Utama {{BANK}} {{REKENING}} a/n {{ATAS_NAMA}}.",
  penawaran: "Halo {{CUSTOMER}}, berikut penawaran harga cup sablon PT IndoPack Lestari untuk {{PRODUK}} ({{QTY}} pcs @ {{HARGA}}). DP 50% untuk masuk antrean rotary."
};

function loadWaTemplates() {
  try {
    const raw = localStorage.getItem("indopack_wa_templates");
    return raw ? { ...DEFAULT_WA_TEMPLATES, ...JSON.parse(raw) } : DEFAULT_WA_TEMPLATES;
  } catch {
    return DEFAULT_WA_TEMPLATES;
  }
}

const DEFAULT_BANK_ACCOUNTS = [];
const LEGACY_DUMMY_BANK_IDS = new Set(["bca_default", "mandiri_default", "gmei_default", "tunai_default", "cimb_staging"]);
const legacyNumbers = new Set(["1190-281-990", "133-00-2415981-2", "084-219-5501", "6041697223", "0450940534", "000-001-0001", "000-002-0002", "000-003-0003", "000-004-0004"]);

function filterCleanBankAccounts(list) {
  if (!Array.isArray(list)) return [];
  return list.filter(
    (b) =>
      b &&
      !LEGACY_DUMMY_BANK_IDS.has(String(b.id || "").trim()) &&
      !legacyNumbers.has(String(b.nomorRekening || "").trim()) &&
      !/BCA Andriansyah|Mandiri Yudha|BNI GMEI/i.test(String(b.nama || ""))
  );
}

function loadBankAccounts() {
  ensureCleanLocalCache();
  try {
    const raw = localStorage.getItem("indopack_bank_accounts");
    if (raw) {
      const parsed = JSON.parse(raw);
      return filterCleanBankAccounts(parsed);
    }
  } catch {
    // ignore storage error
  }
  return DEFAULT_BANK_ACCOUNTS;
}

function makePermanentBankId(bank, nomorRekening, nama) {
  const digits = String(nomorRekening || "").replace(/[^0-9]/g, "");
  const slugBase = String(bank || nama || "bank")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_|_$/g, "");
  const suffix = digits ? digits.slice(-6) : String(Date.now()).slice(-5);
  return `rek_${slugBase || "bank"}_${suffix}`;
}

function hitungPph21Ter(bruto) {
  if (bruto <= 4500000) return 0;
  if (bruto <= 5650000) return Math.round(bruto * 0.005);
  if (bruto <= 6300000) return Math.round(bruto * 0.01);
  if (bruto <= 7500000) return Math.round(bruto * 0.015);
  return Math.round(bruto * 0.02);
}

export default function AdminSettingsTab({
  onOpenPasswordModal,
  productsCount = 0,
  brandsCount = 0,
  openWizardSignal = 0,
  initialSubTab = "PROFIL",
  standaloneMode = false,
  userRole = "",
}) {
  const [subTab, setSubTab] = useState(initialSubTab); // PROFIL | RBAC | REKENING | GAJI | BACKUP | LOG
  useEffect(() => {
    if (initialSubTab) setSubTab(initialSubTab);
  }, [initialSubTab]);
  const [logs, setLogs] = useState([]);
  const [selectedLog, setSelectedLog] = useState(null);
  const [me, setMe] = useState({ email: "-", role: String(userRole || "").trim().toLowerCase() });
  const [staffUsers, setStaffUsers] = useState([]);
  const [staffForm, setStaffForm] = useState({ name: "", email: "", role: "admin" });
  const [staffMsg, setStaffMsg] = useState("");
  const [staffErr, setStaffErr] = useState("");
  const [waTemplates, setWaTemplates] = useState(loadWaTemplates);
  const [waSavedMsg, setWaSavedMsg] = useState("");
  const [backupBusy, setBackupBusy] = useState(false);
  const [restorePreview, setRestorePreview] = useState(null);
  const [restorePayloadData, setRestorePayloadData] = useState(null);
  const [restoreMsg, setRestoreMsg] = useState("");
  const [resetBusy, setResetBusy] = useState(false);
  const [wizardOpen, setWizardOpen] = useState(false);
  const [wizardStep, setWizardStep] = useState(1);
  const [wizardMode, setWizardMode] = useState("XLSX_2_FILE"); // XLSX_2_FILE | KAS_AWAL | STOK_AWAL
  const [wizardCutOffDate, setWizardCutOffDate] = useState("2026-11-05");
  const [wizardCsv, setWizardCsv] = useState("");
  const [wizardRows, setWizardRows] = useState([]);
  const [wizardMsg, setWizardMsg] = useState("");
  const [stockXlsxPreview, setStockXlsxPreview] = useState(null);
  const [bookXlsxPreview, setBookXlsxPreview] = useState(null);
  const [skipCashflowOnBookImport, setSkipCashflowOnBookImport] = useState(true);
  const [xlsxImportBusy, setXlsxImportBusy] = useState(false);

  useEffect(() => {
    if (openWizardSignal > 0) {
      setSubTab("BACKUP");
      setWizardMode("XLSX_2_FILE");
      setWizardStep(1);
      setWizardMsg("");
      setWizardOpen(true);
    }
  }, [openWizardSignal]);
  const effectiveRole = String(me?.role || userRole || "").trim().toLowerCase();
  const isOwner =
    effectiveRole === "owner" ||
    effectiveRole === "super admin" ||
    effectiveRole === "superadmin" ||
    PROTECTED_OWNER_EMAILS.has(String(me?.email || "").trim().toLowerCase());
  const [employees, setEmployees] = useState([]);
  const [workOrders, setWorkOrders] = useState([]);
  const [productionMachines, setProductionMachines] = useState(DEFAULT_PRODUCTION_MACHINES);
  const [bankAccounts, setBankAccounts] = useState(loadBankAccounts);
  const [isAddBankOpen, setIsAddBankOpen] = useState(false);
  const [bankForm, setBankForm] = useState({
    nama: "",
    bank: "BCA",
    nomorRekening: "",
    atasNama: "",
    aliasInput: ""
  });
  const [editAliasBank, setEditAliasBank] = useState(null);
  const [aliasForm, setAliasForm] = useState({ namaBaru: "", tambahAlias: "" });
  const [isEmpOpen, setIsEmpOpen] = useState(false);
  const [empForm, setEmpForm] = useState({
    nama: "",
    jabatan: "Operator Sablon",
    gajiPokok: 0,
    qtySablon: 0,
    bonusSablon: 0,
    hariKerja: 0,
    uangMakan: 0,
    kasbon: 0
  });

  const loadSettings = async () => {
    const [lRes, mRes, uRes, gRes, woRes, bankRes, mcRes] = await Promise.all([
      fetchStoreApi("/logs"),
      fetchStoreApi("/me"),
      fetchStoreApi("/users"),
      fetchStoreApi("/gaji"),
      fetchStoreApi("/work-orders"),
      fetchStoreApi("/app-settings/bank_accounts"),
      fetchStoreApi("/work-orders/machines")
    ]);
    if (lRes?.success) setLogs(lRes.data || []);
    if (mRes?.success) setMe(mRes.data || { email: "-", role: String(userRole || "").trim().toLowerCase() });
    if (uRes?.success) setStaffUsers(uRes.data || []);
    if (gRes?.success) setEmployees(gRes.data || []);
    if (woRes?.success) setWorkOrders(woRes.data || []);
    if (mcRes?.success && Array.isArray(mcRes.data) && mcRes.data.length > 0) {
      setProductionMachines(mcRes.data);
    }
    if (bankRes?.success) {
      const srvList = Array.isArray(bankRes.data) ? filterCleanBankAccounts(bankRes.data) : [];
      setBankAccounts(srvList);
      try {
        localStorage.setItem("indopack_bank_accounts", JSON.stringify(srvList));
        const pri = srvList.find((b) => b?.isPrimary) || srvList[0];
        if (pri) localStorage.setItem("indopack_primary_bank", JSON.stringify(pri));
        else localStorage.removeItem("indopack_primary_bank");
      } catch {
        // ignore
      }
    }
  };

  useEffect(() => {
    loadSettings();
    return subscribeVpsSync(["users", "gaji", "workOrders", "logs"], () => loadSettings());
  }, []);

  const handleSaveWaTemplates = (e) => {
    e.preventDefault();
    try {
      localStorage.setItem("indopack_wa_templates", JSON.stringify(waTemplates));
      setWaSavedMsg("Template pesan WhatsApp tersimpan dan aktif untuk tombol Tagih WA.");
    } catch {
      setWaSavedMsg("Gagal menyimpan template ke penyimpanan lokal browser.");
    }
  };

  const handleAddStaffUser = async (e) => {
    e.preventDefault();
    setStaffMsg("");
    setStaffErr("");
    if (!isOwner) {
      setStaffErr("Akses ditolak: hanya Owner yang dapat menambah akun staf.");
      return;
    }
    const res = await fetchStoreApi("/users", {
      method: "POST",
      body: JSON.stringify(staffForm),
    });
    if (res?.success) {
      setStaffForm({ name: "", email: "", role: "admin" });
      setStaffMsg("Staf baru berhasil ditambahkan ke VPS RBAC & whitelist akun aktif.");
      loadSettings();
    } else {
      setStaffErr(res?.error || "Gagal menambah pengguna baru.");
    }
  };

  const handleChangeStaffRole = async (id, patchPayload) => {
    setStaffMsg("");
    setStaffErr("");
    const bodyPayload = typeof patchPayload === "string" ? { role: patchPayload } : patchPayload;
    const res = await fetchStoreApi(`/users/${encodeURIComponent(id)}/role`, {
      method: "PATCH",
      body: JSON.stringify(bodyPayload),
    });
    if (res?.success) {
      setStaffMsg("Hak akses / status staf diperbarui & sesi lama otomatis dicabut.");
      loadSettings();
    } else {
      setStaffErr(res?.error || "Gagal mengubah hak akses staf.");
    }
  };

  const handleDeleteStaffUser = async (id) => {
    setStaffMsg("");
    setStaffErr("");
    if (!window.confirm("Cabut akses & hapus akun staf ini?")) return;
    const res = await fetchStoreApi(`/users/${encodeURIComponent(id)}`, { method: "DELETE" });
    if (res?.success) {
      setStaffMsg("Akun staf dihapus dan token sesi aktif telah dicabut.");
      loadSettings();
    } else {
      setStaffErr(res?.error || "Gagal menghapus pengguna.");
    }
  };

  const handleDownloadJsonSnapshot = async () => {
    setBackupBusy(true);
    try {
      const [pRes, iRes, tRes, cRes, wRes, sRes] = await Promise.all([
        fetchStoreApi("/products"),
        fetchStoreApi("/invoices"),
        fetchStoreApi("/transactions"),
        fetchStoreApi("/customers"),
        fetchStoreApi("/work-orders"),
        fetchStoreApi("/surat-jalan"),
      ]);
      const snapshot = {
        exportedAt: new Date().toISOString(),
        app: "PT IndoPack Lestari ERP",
        counts: {
          products: (pRes?.data || []).length,
          invoices: (iRes?.data || []).length,
          transactions: (tRes?.data || []).length,
          customers: (cRes?.data || []).length,
          workOrders: (wRes?.data || []).length,
          suratJalan: (sRes?.data || []).length,
        },
        data: {
          products: pRes?.data || [],
          invoices: iRes?.data || [],
          transactions: tRes?.data || [],
          customers: cRes?.data || [],
          workOrders: wRes?.data || [],
          suratJalan: sRes?.data || [],
          bankAccounts,
        },
      };
      const blob = new Blob([JSON.stringify(snapshot, null, 2)], { type: "application/json" });
      const url = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = `indopack-snapshot-${new Date().toISOString().slice(0, 10)}.json`;
      a.click();
      URL.revokeObjectURL(url);
    } finally {
      setBackupBusy(false);
    }
  };

  const handleInspectRestoreFile = (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setRestoreMsg("");
    const reader = new FileReader();
    reader.onload = () => {
      try {
        const parsed = JSON.parse(String(reader.result || "{}"));
        const d = parsed.data || {};
        setRestorePayloadData(parsed);
        setRestorePreview({
          fileName: file.name,
          exportedAt: parsed.exportedAt || "-",
          products: Array.isArray(d.products) ? d.products.length : 0,
          invoices: Array.isArray(d.invoices) ? d.invoices.length : 0,
          transactions: Array.isArray(d.transactions) ? d.transactions.length : 0,
          customers: Array.isArray(d.customers) ? d.customers.length : 0,
        });
      } catch {
        setRestorePayloadData(null);
        setRestorePreview({ fileName: file.name, error: "Format file JSON tidak valid." });
      }
    };
    reader.readAsText(file);
  };

  const handleRestoreSnapshotToServer = async () => {
    if (!isOwner || !restorePayloadData?.data) return;
    if (!window.confirm(`Pulihkan data dari snapshot "${restorePreview?.fileName || "JSON"}" ke server PostgreSQL? Data yang memiliki ID sama akan di-upsert.`)) {
      return;
    }
    setRestoreMsg("Memulihkan snapshot ke server...");
    const res = await fetchStoreApi("/app-settings/restore-snapshot", {
      method: "POST",
      body: JSON.stringify({ dryRun: false, data: restorePayloadData.data }),
    });
    if (res?.success) {
      const r = res.restored || {};
      setRestoreMsg(`Snapshot dipulihkan (SKU: ${r.products || 0}, Invoice: ${r.invoices || 0}, Transaksi: ${r.transactions || 0}, Customer: ${r.customers || 0}).`);
      loadSettings();
    } else {
      setRestoreMsg(res?.error || "Gagal memulihkan snapshot ke server.");
    }
  };

  const handleBersihkanTotalDataDummy = async () => {
    const konfirmasi = window.confirm(
      "PERINGATAN PEMBERSIHAN TOTAL:\n\nSeluruh riwayat notifikasi, master SKU dummy di stok, saldo ekuitas awal dummy, PO dummy, dan rekening bank dummy akan dibersihkan dari penyimpanan lokal browser dan server.\n\nApakah Anda yakin ingin mengosongkan semua data demo?"
    );
    if (!konfirmasi) return;

    setResetBusy(true);
    try {
      localStorage.removeItem("indopack_custom_products");
      localStorage.removeItem("indopack_custom_brands");
      localStorage.removeItem("indopack_bank_accounts");
      localStorage.removeItem("indopack_primary_bank");
      localStorage.removeItem("indopack_b2b_letters");
      localStorage.removeItem("indopack_suppliers");
      localStorage.removeItem("indopack_invoices");
      localStorage.removeItem("indopack_purchase_orders");

      setBankAccounts([]);
      await fetchStoreApi("/notifications/read-all", { method: "PUT", body: JSON.stringify({}) }).catch(() => {});
      await fetchStoreApi("/app-settings/bank_accounts", {
        method: "PUT",
        body: JSON.stringify({ accounts: [] }),
      }).catch(() => {});

      alert("Semua data dummy berhasil dibersihkan! Halaman akan dimuat ulang.");
      window.location.reload();
    } catch (e) {
      alert("Terjadi kendala saat membersihkan data: " + e.message);
    } finally {
      setResetBusy(false);
    }
  };

  const handleSelectStockXlsx = async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setWizardMsg("");
    try {
      const buf = await file.arrayBuffer();
      const fileHash = await computeBufferSha256(buf);
      const alreadyImported = await checkImportHashExists(fileHash);
      const wb = XLSX.read(buf, { type: "array" });
      const parsed = parseStockWorkbook(XLSX, wb);
      setStockXlsxPreview({
        fileName: file.name,
        fileHash,
        alreadyImported,
        ...parsed,
      });
    } catch (err) {
      setWizardMsg(`Gagal membaca file stok: ${err.message}`);
    }
  };

  const handleSelectBookXlsx = async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setWizardMsg("");
    try {
      const buf = await file.arrayBuffer();
      const fileHash = await computeBufferSha256(buf);
      const alreadyImported = await checkImportHashExists(fileHash);
      const wb = XLSX.read(buf, { type: "array" });
      const parsed = parsePembukuanFullWorkbook(XLSX, wb);
      setBookXlsxPreview({
        fileName: file.name,
        fileHash,
        alreadyImported,
        ...parsed,
      });
    } catch (err) {
      setWizardMsg(`Gagal membaca file pembukuan: ${err.message}`);
    }
  };

  const handleExecuteStockXlsxImport = async () => {
    if (!isOwner || !stockXlsxPreview?.items?.length) return;
    if (stockXlsxPreview.alreadyImported) {
      setWizardMsg("Ditolak Idempotency Guard: File stok identik ini sudah pernah diimpor sebelumnya.");
      return;
    }
    setXlsxImportBusy(true);
    setWizardMsg("Mengimpor Master SKU, Saldo Stok Awal & Layer FIFO ke Single Source of Truth VPS...");
    try {
      const res = await fetchStoreApi("/products/bulk-upsert", {
        method: "POST",
        body: JSON.stringify({
          items: stockXlsxPreview.items,
          postOpeningJournal: true,
          cutOffDate: wizardCutOffDate,
        }),
      });
      if (!res?.success) {
        setWizardMsg(`Gagal mengimpor stok: ${res?.error || res?.message || "Server menolak permintaan."}`);
        return;
      }
      const okCount = res.count ?? stockXlsxPreview.items.length;
      await recordImportHash(stockXlsxPreview.fileHash, { fileName: stockXlsxPreview.fileName, kind: "STOCK_XLSX" });
      setStockXlsxPreview((prev) => (prev ? { ...prev, alreadyImported: true } : prev));
      setWizardMsg(`Slot 1 Sukses: ${okCount} SKU (Nilai Rp ${(res.totalValue ?? stockXlsxPreview.totalValue).toLocaleString("id-ID")}) tersinkron real-time di VPS.`);
      loadSettings();
    } finally {
      setXlsxImportBusy(false);
    }
  };

  const handleExecuteBookXlsxImport = async () => {
    if (!isOwner || !bookXlsxPreview) return;
    if (bookXlsxPreview.alreadyImported) {
      setWizardMsg("Ditolak Idempotency Guard: File pembukuan identik ini sudah pernah diimpor sebelumnya.");
      return;
    }
    setXlsxImportBusy(true);
    setWizardMsg("Mengimpor 5 Modul All-in-One (Rekening, Cashflow, Stok FIFO, Piutang, Hutang, & Schedule Produksi) ke VPS...");
    try {
      const { openingAccounts, cashflow, piutang, hutang, stockBonus, schedule } = bookXlsxPreview;
      if (openingAccounts?.length > 0) {
        const cleanNext = filterCleanBankAccounts([...bankAccounts, ...openingAccounts.filter((oa) => !bankAccounts.some((b) => b.id === oa.id))]);
        setBankAccounts(cleanNext);
        try { localStorage.setItem("indopack_bank_accounts", JSON.stringify(cleanNext)); } catch {}
        await fetchStoreApi("/app-settings/bank_accounts", { method: "PUT", body: JSON.stringify({ value: cleanNext }) });
      }

      const rekLabel = openingAccounts?.[0]?.nama || bankAccounts[0]?.nama || "Bank BCA";
      let importedCfCount = 0;
      if (!skipCashflowOnBookImport && cashflow?.rows?.length > 0) {
        const stagedPayload = cashflow.rows.map((r) => ({
          tanggal: r.tanggal,
          keterangan: r.keterangan,
          tipe: r.debet > 0 ? "MASUK" : "KELUAR",
          nominal: r.debet > 0 ? r.debet : r.kredit,
          rekening: rekLabel,
          kategori: r.kategori || (r.debet > 0 ? "Pemasukan Usaha" : "Biaya Operasional"),
        }));
        const cfRes = await fetchStoreApi("/transactions/commit-mutasi", {
          method: "POST",
          body: JSON.stringify({ items: stagedPayload, rekening: rekLabel }),
        });
        if (!cfRes?.success) {
          setWizardMsg(`Gagal mengimpor cashflow: ${cfRes?.error || "Server menolak mutasi."}`);
          return;
        }
        importedCfCount = cashflow.rows.length;
      }

      if (piutang?.customers?.length > 0) {
        const custRes = await fetchStoreApi("/customers/bulk-upsert", {
          method: "POST",
          body: JSON.stringify({ items: piutang.customers }),
        });
        if (!custRes?.success) {
          setWizardMsg(`Gagal mengimpor customer: ${custRes?.error || "Server menolak batch customer."}`);
          return;
        }
      }
      for (const inv of piutang?.openInvoices || []) {
        await fetchStoreApi("/invoices", { method: "POST", body: JSON.stringify(inv) });
      }
      for (const sup of hutang?.suppliers || []) {
        await fetchStoreApi("/purchase-orders/suppliers", { method: "POST", body: JSON.stringify(sup) });
      }
      for (const h of hutang?.openHutang || []) {
        await fetchStoreApi("/hutang-piutang", { method: "POST", body: JSON.stringify(h) });
      }
      let stockOkCount = 0;
      if (stockBonus?.items?.length > 0) {
        const stRes = await fetchStoreApi("/products/bulk-upsert", {
          method: "POST",
          body: JSON.stringify({
            items: stockBonus.items,
            postOpeningJournal: true,
            cutOffDate: wizardCutOffDate,
          }),
        });
        if (!stRes?.success) {
          setWizardMsg(`Gagal mengimpor stok FIFO: ${stRes?.error || "Server menolak batch stok."}`);
          return;
        }
        stockOkCount = stRes.count ?? stockBonus.items.length;
      }
      let schedOkCount = 0;
      for (const sc of schedule?.rows || []) {
        const scRes = await fetchStoreApi("/work-orders/schedules", {
          method: "POST",
          body: JSON.stringify(sc),
        });
        if (scRes?.success) schedOkCount += 1;
      }

      await recordImportHash(bookXlsxPreview.fileHash, { fileName: bookXlsxPreview.fileName, kind: "PEMBUKUAN_XLSX" });
      setBookXlsxPreview((prev) => (prev ? { ...prev, alreadyImported: true } : prev));
      setWizardMsg(
        `Impor Sukses: ${skipCashflowOnBookImport ? "Cashflow dilewati (aman)" : `${importedCfCount} mutasi kas`}, ${stockOkCount} SKU stok FIFO (Rp ${(stockBonus?.totalValue || 0).toLocaleString("id-ID")}), ${piutang?.openInvoices?.length || 0} piutang (Rp ${(piutang?.totalSisaPiutang || 0).toLocaleString("id-ID")}), ${hutang?.openHutang?.length || 0} hutang (Rp ${(hutang?.totalSisaHutang || 0).toLocaleString("id-ID")}), & ${schedOkCount} jadwal produksi tersinkron ke VPS & APK.`
      );
      loadSettings();
    } finally {
      setXlsxImportBusy(false);
    }
  };

  const handlePreviewWizardCsv = () => {
    const parsed = wizardCsv
      .split(/\r?\n/)
      .map((line) => line.trim())
      .filter(Boolean)
      .map((line, idx) => {
        const parts = line.split(/[;,]/).map((s) => s.trim());
        const nominal = Number(String(parts[2] || "0").replace(/[^0-9-]/g, "")) || 0;
        return {
          id: idx + 1,
          kode: parts[0] || "-",
          label: parts[1] || "Saldo Pembukaan",
          nilai: nominal,
          valid: Boolean(parts[0] && nominal > 0),
        };
      });
    setWizardRows(parsed);
    setWizardStep(2);
    setWizardMsg("");
  };

  const handleCommitWizard = async () => {
    if (!isOwner) {
      setWizardMsg("Akses ditolak: Wizard Impor Pembukaan hanya boleh dijalankan oleh Owner.");
      return;
    }
    const validRows = wizardRows.filter((r) => r.valid);
    if (validRows.length === 0) return;
    setWizardMsg("Memposting data pembukaan...");
    const cutOff = String(wizardCutOffDate || "2026-11-05").slice(0, 10);
    for (const row of validRows) {
      if (wizardMode === "KAS_AWAL") {
        await fetchStoreApi("/transactions", {
          method: "POST",
          body: JSON.stringify({
            requestId: `OPEN-KAS-${cutOff}-${row.kode}-${row.nilai}`,
            type: "in",
            category: "Saldo Awal",
            rekening: row.kode,
            amount: row.nilai,
            date: cutOff,
            description: `Impor Pembukaan (${cutOff}): ${row.label}`,
          }),
        });
      } else {
        await fetchStoreApi("/products", {
          method: "POST",
          body: JSON.stringify({
            sku: row.kode,
            name: row.label,
            stock: row.nilai,
            price: 750,
            category: "PP Bening",
          }),
        });
      }
    }
    await fetchStoreApi("/app-settings/opening_balance", {
      method: "PUT",
      body: JSON.stringify({
        value: {
          cutOffDate: cutOff,
          mode: wizardMode,
          postedRows: validRows.length,
          postedAt: new Date().toISOString(),
        }
      }),
    });
    setWizardStep(3);
    setWizardMsg(`${validRows.length} baris pembukaan (cut-off ${cutOff}) berhasil diposting ke server.`);
    loadSettings();
  };

  const totalWoPcs = workOrders.reduce((s, w) => s + Number(w.qtyJadi ?? w.qty ?? 0), 0);

  const handleTarikBoronganWo = () => {
    const bonus = totalWoPcs * 35;
    setEmpForm((prev) => ({ ...prev, qtySablon: totalWoPcs, bonusSablon: bonus }));
  };

  const handleAddEmp = async (e) => {
    e.preventDefault();
    const res = await fetchStoreApi("/gaji", {
      method: "POST",
      body: JSON.stringify({
        nama: empForm.nama,
        jabatan: empForm.jabatan,
        gajiPokok: Number(empForm.gajiPokok) || 0,
        qtySablon: Number(empForm.qtySablon) || 0,
        tarifSablon: 35,
        bonusSablon: Number(empForm.bonusSablon) || 0,
        hariKerja: Number(empForm.hariKerja) || 0,
        uangMakanHarian: 12000,
        uangMakan: Number(empForm.uangMakan) || 0,
        kasbon: Number(empForm.kasbon) || 0,
        status: "Belum Dibayar"
      })
    });
    if (res?.success) {
      loadSettings();
      setIsEmpOpen(false);
      setEmpForm({
        nama: "",
        jabatan: "Operator Sablon",
        gajiPokok: 3000000,
        qtySablon: 0,
        bonusSablon: 0,
        hariKerja: 25,
        uangMakan: 300000,
        kasbon: 0
      });
    }
  };

  const handleBayarGaji = async (id) => {
    const res = await fetchStoreApi(`/gaji/${id}/bayar`, { method: "PATCH", body: JSON.stringify({}) });
    if (res?.success) loadSettings();
  };

  const exportPayroll = () => {
    exportToExcel(`gaji-karyawan-indopack-${new Date().toISOString().slice(0, 10)}.xlsx`, [
      {
        name: "Slip Gaji Pabrik",
        rows: employees.map((k) => {
          const bonus = Number(k.bonusSablon ?? k.lembur ?? 0);
          const makan = Number(k.uangMakan || 0);
          const pph21 = Number(k.pph21 ?? hitungPph21Ter(Number(k.gajiPokok || 0) + bonus + makan));
          const net = k.totalBersih ?? Math.max(0, Number(k.gajiPokok || 0) + bonus + makan - Number(k.kasbon || 0) - pph21);
          return {
            ID: k.id,
            Nama: k.nama,
            Posisi: k.jabatan || k.posisi || "-",
            "Gaji Pokok": k.gajiPokok || 0,
            "Bonus Sablon (@Rp35)": bonus,
            "Uang Makan (Rp12rb/hr)": makan,
            "BPJS (Nonaktif)": 0,
            "PPh 21 (TER)": pph21,
            "Potongan Kasbon": k.kasbon || 0,
            "Gaji Bersih": net,
            Status: k.status || "Belum Dibayar"
          };
        })
      }
    ]);
  };

  const persistBanks = (next) => {
    setBankAccounts(next);
    try {
      localStorage.setItem("indopack_bank_accounts", JSON.stringify(next));
      const primary = next.find((b) => b.isPrimary);
      if (primary) {
        localStorage.setItem("indopack_primary_bank", JSON.stringify(primary));
      } else {
        localStorage.removeItem("indopack_primary_bank");
      }
    } catch {
      // ignore
    }
    fetchStoreApi("/app-settings/bank_accounts", {
      method: "PUT",
      body: JSON.stringify({ value: next })
    });
  };

  const handleSetPrimaryBank = (targetId) => {
    const next = bankAccounts.map((b) => ({
      ...b,
      isPrimary: b.id === targetId,
    }));
    persistBanks(next);
  };

  const handleAddBank = (e) => {
    e.preventDefault();
    const nama = bankForm.nama.trim();
    if (!nama) return;
    const maxKode = bankAccounts.reduce((m, b) => Math.max(m, parseInt(b.kodeAkun, 10) || 1100), 1104);
    const id = makePermanentBankId(bankForm.bank, bankForm.nomorRekening, nama);
    const aliases = bankForm.aliasInput
      .split(",")
      .map((s) => s.trim())
      .filter(Boolean);
    const created = {
      id: bankAccounts.some((b) => b.id === id) ? `${id}_${bankAccounts.length + 1}` : id,
      kodeAkun: String(maxKode + 1),
      nama,
      bank: bankForm.bank.trim() || "Bank",
      nomorRekening: bankForm.nomorRekening.trim() || "-",
      atasNama: bankForm.atasNama.trim() || "PT IndoPack Lestari",
      alias: aliases,
      isPrimary: bankAccounts.length === 0,
      aktif: true
    };
    persistBanks([...bankAccounts, created]);
    setIsAddBankOpen(false);
    setBankForm({ nama: "", bank: "BCA", nomorRekening: "", atasNama: "PT IndoPack Lestari", aliasInput: "" });
  };

  const openEditAlias = (acc) => {
    setEditAliasBank(acc);
    setAliasForm({ namaBaru: acc.nama, tambahAlias: "" });
  };

  const handleSaveAlias = (e) => {
    e.preventDefault();
    if (!editAliasBank) return;
    const namaBaru = aliasForm.namaBaru.trim() || editAliasBank.nama;
    const extraAliases = aliasForm.tambahAlias
      .split(",")
      .map((s) => s.trim())
      .filter(Boolean);
    const next = bankAccounts.map((acc) => {
      if (acc.id !== editAliasBank.id) return acc;
      const mergedAlias = Array.from(
        new Set([
          ...(acc.alias || []),
          ...(namaBaru !== acc.nama ? [acc.nama] : []),
          ...extraAliases
        ])
      ).filter((a) => a && a !== namaBaru);
      return {
        ...acc,
        // id dan kodeAkun permanen tidak pernah berubah agar riwayat mutasi & jurnal aman
        nama: namaBaru,
        alias: mergedAlias
      };
    });
    persistBanks(next);
    setEditAliasBank(null);
  };

  const handleRemoveAliasTag = (bankId, tag) => {
    const next = bankAccounts.map((acc) =>
      acc.id === bankId ? { ...acc, alias: (acc.alias || []).filter((a) => a !== tag) } : acc
    );
    persistBanks(next);
    if (editAliasBank && editAliasBank.id === bankId) {
      setEditAliasBank((prev) => (prev ? { ...prev, alias: (prev.alias || []).filter((a) => a !== tag) } : prev));
    }
  };

  const renderTwoSlotXlsxImporter = () => (
    <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
      {/* SLOT UPLOAD 1: FILE STOK */}
      <div className="rounded-xl border border-[#E5E7EB] bg-[#F8F9FA] p-4 space-y-3 min-w-0">
        <div className="flex items-center justify-between gap-2 flex-wrap">
          <span className="text-xs font-extrabold text-[#111827]">1. Slot File Stok (.xlsx)</span>
          {stockXlsxPreview?.alreadyImported && (
            <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-[#FDF2F4] text-[#8E0E24] border border-[#F5C2C7]">
              Sudah Diimpor (Guard Aktif)
            </span>
          )}
        </div>
        <p className="text-[11px] text-[#6B7280]">
          Mendukung <code>STOCK_CUP_INDOPACK_LESTARI_NOVEMBER_2.xlsx</code> (membuat Master SKU, stok awal, &amp; layer HPP FIFO).
        </p>
        <input type="file" accept=".xlsx,.xls" onChange={handleSelectStockXlsx} className="bento-input text-xs bg-white" />
        {stockXlsxPreview && (
          <div className="space-y-2 bg-white p-3 rounded-lg border border-[#E5E7EB] text-xs">
            <div className="font-bold text-[#111827] truncate">{stockXlsxPreview.fileName}</div>
            <div className="text-[11px] text-[#6B7280]">Sheet: <b>{stockXlsxPreview.sheetName || "-"}</b></div>
            <div className="grid grid-cols-2 gap-2 pt-1 tabular-nums">
              <div className="p-2 rounded bg-[#F9FAFB]">
                <div className="text-[10px] text-[#6B7280]">Total SKU</div>
                <div className="font-bold text-[#111827]">{stockXlsxPreview.items.length} SKU</div>
              </div>
              <div className="p-2 rounded bg-[#F9FAFB]">
                <div className="text-[10px] text-[#6B7280]">Nilai Stok (FIFO)</div>
                <div className="font-bold text-[#8E0E24]">Rp {stockXlsxPreview.totalValue.toLocaleString("id-ID")}</div>
              </div>
            </div>
            <button
              type="button"
              disabled={xlsxImportBusy || stockXlsxPreview.alreadyImported || !isOwner}
              onClick={handleExecuteStockXlsxImport}
              className="btn-brand w-full py-2 text-xs disabled:opacity-50"
            >
              {stockXlsxPreview.alreadyImported ? "Sudah Diimpor (Terkunci)" : xlsxImportBusy ? "Mengimpor..." : "Eksekusi Impor Stok → VPS & APK"}
            </button>
          </div>
        )}
      </div>

      {/* SLOT UPLOAD 2: FILE PEMBUKUAN */}
      <div className="rounded-xl border border-[#E5E7EB] bg-[#F8F9FA] p-4 space-y-3 min-w-0">
        <div className="flex items-center justify-between gap-2 flex-wrap">
          <span className="text-xs font-extrabold text-[#111827]">2. Slot File Pembukuan (.xlsx)</span>
          {bookXlsxPreview?.alreadyImported && (
            <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-[#FDF2F4] text-[#8E0E24] border border-[#F5C2C7]">
              Sudah Diimpor (Guard Aktif)
            </span>
          )}
        </div>
        <p className="text-[11px] text-[#6B7280]">
          Mendukung <code>PEMBUKUAN INDOPACK LESTARI.xlsx</code> (Rekening, Cashflow, Piutang tanpa potong stok, &amp; Utang Supplier).
        </p>
        <input type="file" accept=".xlsx,.xls" onChange={handleSelectBookXlsx} className="bento-input text-xs bg-white" />
        {bookXlsxPreview && (
          <div className="space-y-2 bg-white p-3 rounded-lg border border-[#E5E7EB] text-xs">
            <div className="font-bold text-[#111827] truncate">{bookXlsxPreview.fileName}</div>
            <div className="grid grid-cols-2 gap-2 pt-1 tabular-nums">
              <div className="p-2 rounded bg-[#F9FAFB]">
                <div className="text-[10px] text-[#6B7280]">Cashflow ({bookXlsxPreview.cashflow.rows.length} baris)</div>
                <div className="font-bold text-[#0D8A4E]">+Rp {bookXlsxPreview.cashflow.totalMasuk.toLocaleString("id-ID")}</div>
                <div className="font-bold text-[#8E0E24]">-Rp {bookXlsxPreview.cashflow.totalKeluar.toLocaleString("id-ID")}</div>
              </div>
              <div className="p-2 rounded bg-[#F9FAFB]">
                <div className="text-[10px] text-[#6B7280]">Piutang ({bookXlsxPreview.piutang.customers.length} Cust)</div>
                <div className="font-bold text-[#B45309]">Rp {bookXlsxPreview.piutang.totalSisaPiutang.toLocaleString("id-ID")}</div>
                <div className="text-[10px] text-[#6B7280]">{bookXlsxPreview.piutang.openInvoices.length} Inv Terbuka</div>
              </div>
              <div className="p-2 rounded bg-[#F9FAFB]">
                <div className="text-[10px] text-[#6B7280]">Hutang ({bookXlsxPreview.hutang.openHutang.length} tagihan)</div>
                <div className="font-bold text-[#111827]">Rp {bookXlsxPreview.hutang.totalSisaHutang.toLocaleString("id-ID")}</div>
              </div>
              <div className="p-2 rounded bg-[#F9FAFB]">
                <div className="text-[10px] text-[#6B7280]">Stok FIFO ({bookXlsxPreview.stockBonus?.items?.length || 0} SKU)</div>
                <div className="font-bold text-[#1D4ED8]">Rp {(bookXlsxPreview.stockBonus?.totalValue || 0).toLocaleString("id-ID")}</div>
                <div className="text-[10px] text-[#6B7280]">{(bookXlsxPreview.stockBonus?.totalPcs || 0).toLocaleString("id-ID")} pcs</div>
              </div>
              <div className="p-2 rounded bg-[#F9FAFB]">
                <div className="text-[10px] text-[#6B7280]">Schedule Produksi</div>
                <div className="font-bold text-[#111827]">{bookXlsxPreview.schedule?.rows?.length || 0} jadwal</div>
                <div className="text-[10px] text-[#6B7280]">
                  {bookXlsxPreview.schedule?.dateRange?.[0] ? `${bookXlsxPreview.schedule.dateRange[0]} s/d ${bookXlsxPreview.schedule.dateRange[1]}` : "-"}
                </div>
              </div>
              <div className="p-2 rounded bg-[#F9FAFB]">
                <div className="text-[10px] text-[#6B7280]">Saldo Awal Rekening</div>
                <div className="font-bold text-[#111827]">Rp {(bookXlsxPreview.openingAccounts[0]?.saldoAwal || 0).toLocaleString("id-ID")}</div>
              </div>
            </div>
            <label className="flex items-center gap-2 p-2.5 rounded-lg bg-[#FEF3C7]/70 border border-[#FCD34D] text-[11px] font-semibold text-[#92400E] cursor-pointer">
              <input
                type="checkbox"
                checked={skipCashflowOnBookImport}
                onChange={(e) => setSkipCashflowOnBookImport(e.target.checked)}
                className="rounded accent-[#8E0E24]"
              />
              <span>Lewati sheet Cashflow (sudah diinput — hanya impor Stok, Piutang, Hutang &amp; Schedule)</span>
            </label>
            <button
              type="button"
              disabled={xlsxImportBusy || bookXlsxPreview.alreadyImported || !isOwner}
              onClick={handleExecuteBookXlsxImport}
              className="btn-brand w-full py-2 text-xs disabled:opacity-50"
            >
              {bookXlsxPreview.alreadyImported
                ? "Sudah Diimpor (Terkunci)"
                : xlsxImportBusy
                  ? "Mengimpor..."
                  : skipCashflowOnBookImport
                    ? "Konfirmasi Impor (Tanpa Cashflow) → VPS & APK"
                    : "Konfirmasi Impor Semua (5 Modul) → VPS & APK"}
            </button>
          </div>
        )}
      </div>
    </div>
  );

  return (
    <div className="space-y-5">
      {(subTab === "PROFIL" || subTab === "PROFIL_WA") && (
        <div className="space-y-5">
          <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
            <div className="bento-card p-6 space-y-4">
              <div className="flex items-center gap-2.5">
                <span className="w-9 h-9 rounded-xl bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center"><Building size={18} /></span>
                <div>
                  <h3 className="text-base font-bold text-[#111827]">Profil Usaha &amp; Pabrik</h3>
                  <p className="text-xs text-[#6B7280]">Identitas faktur resmi &amp; sinkronisasi katalog cloud</p>
                </div>
              </div>
              <div className="space-y-2 text-xs">
                <div className="flex justify-between p-3 rounded-xl bg-[#F5F6F8]"><span className="text-[#6B7280]">Nama Usaha</span><span className="font-bold text-[#111827]">PT IndoPack Lestari</span></div>
                <div className="flex justify-between p-3 rounded-xl bg-[#F5F6F8]"><span className="text-[#6B7280]">Rekening Terdaftar</span><span className="tabular-nums font-bold text-[#111827]">{bankAccounts.length} Akun Kas &amp; Bank</span></div>
                <div className="flex justify-between p-3 rounded-xl bg-[#F5F6F8]"><span className="text-[#6B7280]">Katalog &amp; Brand</span><span className="tabular-nums font-bold text-[#111827]">{productsCount} Produk • {brandsCount} Mitra</span></div>
              </div>
            </div>

            <div className="bento-card p-6 space-y-4">
              <div className="flex items-center gap-2.5">
                <span className="w-9 h-9 rounded-xl bg-[#ECFDF3] text-[#0D8A4E] flex items-center justify-center"><ShieldCheck size={18} /></span>
                <div>
                  <h3 className="text-base font-bold text-[#111827]">Keamanan Akun Staf (Firebase Auth)</h3>
                  <p className="text-xs text-[#6B7280]">Akun staf terhubung 1:1 dengan APK Android</p>
                </div>
              </div>
              <div className="space-y-2 text-xs">
                <div className="flex justify-between p-3 rounded-xl bg-[#F5F6F8]"><span className="text-[#6B7280]">Akun &amp; Role RBAC</span><span className="tabular-nums font-bold uppercase text-[#8E0E24]">{me.email} • {me.role}</span></div>
              </div>
              <button type="button" onClick={onOpenPasswordModal} className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-[#111827] text-white text-xs font-bold cursor-pointer">
                <KeyRound size={14} /> Ganti Password / PIN Akun Staf
              </button>
            </div>
          </div>

          <form onSubmit={handleSaveWaTemplates} className="bento-card p-6 space-y-4">
            <div className="flex items-center gap-2.5">
              <span className="w-9 h-9 rounded-xl bg-[#EFF6FF] text-[#1D4ED8] flex items-center justify-center"><MessageSquare size={18} /></span>
              <div>
                <h3 className="text-base font-bold text-[#111827]">Template Pesan WhatsApp Resmi</h3>
                <p className="text-xs text-[#6B7280]">Otomatis dipakai oleh tombol Tagih WA pada Detail Invoice (placeholder: {"{{CUSTOMER}}, {{NO_INVOICE}}, {{TOTAL}}, {{SISA}}, {{BANK}}, {{REKENING}}, {{ATAS_NAMA}}"})</p>
              </div>
            </div>
            {waSavedMsg && (
              <div className="p-3 rounded-xl bg-[#ECFDF3] border border-[#A7F3D0] text-[#0D8A4E] text-xs font-bold">{waSavedMsg}</div>
            )}
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1.5">Template Tagihan Invoice</label>
                <textarea rows={4} className="bento-input text-xs" value={waTemplates.tagihan} onChange={(e) => setWaTemplates({ ...waTemplates, tagihan: e.target.value })} />
              </div>
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1.5">Template Penawaran B2B</label>
                <textarea rows={4} className="bento-input text-xs" value={waTemplates.penawaran} onChange={(e) => setWaTemplates({ ...waTemplates, penawaran: e.target.value })} />
              </div>
            </div>
            <div className="flex justify-end gap-2">
              <button type="button" onClick={() => setWaTemplates(DEFAULT_WA_TEMPLATES)} className="btn-secondary text-xs">Reset Standar</button>
              <button type="submit" className="btn-brand text-xs">Simpan Template WA</button>
            </div>
          </form>

          <div className="bento-card p-6 space-y-4">
            <div className="flex items-center justify-between flex-wrap gap-2">
              <div>
                <h3 className="text-base font-bold text-[#111827]">
                  Aturan &amp; Mesin Produksi Rotary ({summarizeMachines(productionMachines).activeMachines.length} Aktif)
                </h3>
                <p className="text-xs text-[#6B7280] mt-0.5">
                  Minimal 1 mesin default (Rotary #1) aktif dan dapat ditambah dinamis sesuai kapasitas pabrik.
                </p>
              </div>
            </div>
            <MachineManagerPanel machines={productionMachines} onChanged={loadSettings} />
          </div>
        </div>
      )}

      {subTab === "RBAC" && (
        <div className="space-y-4">
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            <div className="bento-card p-4 space-y-1">
              <span className="px-2.5 py-0.5 rounded-full bg-[#FDF2F4] text-[#8E0E24] text-[11px] font-bold">Zona 1 · Owner</span>
              <div className="text-xs font-bold text-[#111827] pt-1">Akses Penuh &amp; Otorisasi</div>
              <p className="text-[11px] text-[#6B7280]">ACC tanpa DP, margin tipis &lt;15%, override plafon piutang, kunci periode, hapus data, kelola staf &amp; rekening utama.</p>
            </div>
            <div className="bento-card p-4 space-y-1">
              <span className="px-2.5 py-0.5 rounded-full bg-[#EFF6FF] text-[#1D4ED8] text-[11px] font-bold">Zona 2 · Admin</span>
              <div className="text-xs font-bold text-[#111827] pt-1">Operasional, Kas &amp; Asisten AI</div>
              <p className="text-[11px] text-[#6B7280]">Buat invoice, catat kas, impor mutasi bank, rekonsiliasi, Surat Jalan, PO supplier, dan akses Asisten Admin.</p>
            </div>
            <div className="bento-card p-4 space-y-1">
              <span className="px-2.5 py-0.5 rounded-full bg-[#F3F4F6] text-[#111827] text-[11px] font-bold">Zona 3 · Operator</span>
              <div className="text-xs font-bold text-[#111827] pt-1">Produksi &amp; Pengiriman Terisolasi</div>
              <p className="text-[11px] text-[#6B7280]">Hanya akses Jadwal Sablon &amp; Surat Jalan. Harga jual, margin, cashflow, laporan, dan Asisten Admin diblokir (HTTP 403).</p>
            </div>
          </div>

          <div className="bento-card p-5 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <h3 className="text-base font-bold text-[#111827]">Daftar Staf &amp; Kontrol Hak Akses (RBAC 3-Zona)</h3>
                <p className="text-xs text-[#6B7280]">
                  Sinkron dengan endpoint <code>/api/users</code>. Akun Owner dilindungi dan tidak dapat ditambah, dihapus, atau dinonaktifkan lewat aplikasi.
                </p>
              </div>
              {!isOwner && (
                <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-[#F3F4F6] text-[#4B5563] text-[11px] font-bold">
                  <Lock size={12} /> Mode Baca-Saja (Khusus Owner)
                </span>
              )}
            </div>
            {staffMsg && <div className="p-3 rounded-xl bg-[#ECFDF3] text-[#0D8A4E] text-xs font-bold">{staffMsg}</div>}
            {staffErr && <div className="p-3 rounded-xl bg-[#FDF2F4] text-[#8E0E24] text-xs font-bold border border-[#FECDD3]">{staffErr}</div>}

            {isOwner ? (
              <form onSubmit={handleAddStaffUser} className="grid grid-cols-1 md:grid-cols-4 gap-2.5 p-3.5 rounded-[16px] bg-[#F8F9FA] border border-[#E5E7EB]">
                <input className="bento-input text-xs" placeholder="Nama Staf *" value={staffForm.name} onChange={(e) => setStaffForm({ ...staffForm, name: e.target.value })} required />
                <input type="email" className="bento-input text-xs" placeholder="Email Akun Staf *" value={staffForm.email} onChange={(e) => setStaffForm({ ...staffForm, email: e.target.value })} required />
                <select className="bento-input text-xs" value={staffForm.role === "owner" ? "admin" : staffForm.role} onChange={(e) => setStaffForm({ ...staffForm, role: e.target.value })}>
                  <option value="admin">Zona 2 · Admin</option>
                  <option value="operator">Zona 3 · Operator</option>
                </select>
                <button type="submit" className="btn-brand text-xs">
                  <Plus size={14} /> + Tambah Staf / User
                </button>
              </form>
            ) : (
              <div className="p-3.5 rounded-[16px] bg-[#F8F9FA] border border-[#E5E7EB] text-xs text-[#6B7280] flex items-center gap-2">
                <Lock size={14} className="text-[#8E0E24] shrink-0" />
                <span>Hanya role <strong>Owner</strong> yang dapat menambahkan user baru, mengubah role, atau mencabut akses akun staf.</span>
              </div>
            )}

            <div className="overflow-x-auto">
              <table className="w-full text-left text-xs">
                <thead>
                  <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[11px] font-bold">
                    <th className="py-2.5 px-3">Nama</th>
                    <th className="py-2.5 px-3">Email Login</th>
                    <th className="py-2.5 px-3">Zona RBAC</th>
                    <th className="py-2.5 px-3">Status</th>
                    <th className="py-2.5 px-3 text-right">Aksi</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB]">
                  {staffUsers.length === 0 ? (
                    <tr><td colSpan={5} className="py-6 text-center text-[#6B7280]">Belum ada daftar staf tambahan.</td></tr>
                  ) : (
                    staffUsers.map((u) => {
                      const rowIsOwner = isProtectedOwnerAccount(u);
                      const rowIsActive = u.isActive !== false && u.status !== "inactive";
                      return (
                        <tr key={u.id || u.email}>
                          <td className="py-2.5 px-3 font-bold text-[#111827]">{u.name || "-"}</td>
                          <td className="py-2.5 px-3 text-[#6B7280]">{u.email}</td>
                          <td className="py-2.5 px-3">
                            {rowIsOwner ? (
                              <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-[#FDF2F4] text-[#8E0E24] text-[11px] font-bold border border-[#FECDD3]">
                                <Lock size={11} /> Owner · Dilindungi
                              </span>
                            ) : isOwner ? (
                              <select
                                className="bento-input py-1 px-2 text-xs max-w-[160px]"
                                value={String(u.role || "operator").toLowerCase()}
                                onChange={(e) => handleChangeStaffRole(u.id, e.target.value)}
                              >
                                <option value="admin">Admin</option>
                                <option value="operator">Operator</option>
                              </select>
                            ) : (
                              <span className="px-2.5 py-0.5 rounded-full bg-[#F3F4F6] text-[#111827] text-[11px] font-bold capitalize">
                                {u.role || "operator"}
                              </span>
                            )}
                          </td>
                          <td className="py-2.5 px-3">
                            <span
                              className={`inline-flex items-center px-2 py-0.5 rounded-full text-[11px] font-bold ${
                                rowIsActive
                                  ? "bg-[#ECFDF3] text-[#0D8A4E]"
                                  : "bg-[#F3F4F6] text-[#6B7280]"
                              }`}
                            >
                              {rowIsActive ? "Aktif" : "Nonaktif"}
                            </span>
                          </td>
                          <td className="py-2.5 px-3 text-right">
                            {rowIsOwner ? (
                              <span className="text-[11px] text-[#6B7280] font-medium">Kelola via Firebase Console</span>
                            ) : isOwner ? (
                              <div className="inline-flex items-center gap-1.5">
                                <button
                                  type="button"
                                  onClick={() => handleChangeStaffRole(u.id, { isActive: !rowIsActive })}
                                  className="px-2.5 py-1 rounded-lg bg-[#F3F4F6] hover:bg-[#E5E7EB] text-[#111827] text-[11px] font-semibold cursor-pointer"
                                >
                                  {rowIsActive ? "Nonaktifkan" : "Aktifkan"}
                                </button>
                                <button
                                  type="button"
                                  onClick={() => handleDeleteStaffUser(u.id)}
                                  className="p-1.5 rounded-lg bg-[#FDF2F4] text-[#8E0E24] hover:bg-[#FCE7EB] cursor-pointer"
                                  title="Cabut akses & hapus staf"
                                >
                                  <Trash2 size={13} />
                                </button>
                              </div>
                            ) : (
                              <span className="text-[11px] text-[#9CA3AF]">-</span>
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

      {subTab === "BACKUP" && (
        <div className="space-y-4">
          <div className="bento-card p-6 space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="flex items-center gap-2.5">
                <span className="w-9 h-9 rounded-xl bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center"><FileSpreadsheet size={18} /></span>
                <div>
                  <h3 className="text-base font-bold text-[#111827]">Impor Pembukaan Excel IndoPack</h3>
                  <p className="text-xs text-[#6B7280]">Upload langsung file Stok dan Pembukuan asli perusahaan dengan pratinjau &amp; Idempotency Guard.</p>
                </div>
              </div>
              {isOwner && (
                <button type="button" onClick={() => { setWizardMode("KAS_AWAL"); setWizardStep(1); setWizardMsg(""); setWizardOpen(true); }} className="btn-secondary text-xs">
                  <FileSpreadsheet size={14} /> Mode Impor CSV Manual
                </button>
              )}
            </div>
            {wizardMsg && (
              <div className="p-3 rounded-xl bg-[#ECFDF3] border border-[#A7F3D0] text-[#0D8A4E] text-xs font-bold">{wizardMsg}</div>
            )}
            {isOwner ? renderTwoSlotXlsxImporter() : (
              <div className="p-3 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] text-[11px] font-semibold text-[#8E0E24] flex items-center gap-2">
                <ShieldCheck size={14} /> Wizard Impor Pembukaan dikunci khusus untuk role <b>Owner</b>.
              </div>
            )}
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            <div className="bento-card p-6 space-y-4">
              <div className="flex items-center gap-2.5">
                <span className="w-9 h-9 rounded-xl bg-[#ECFDF3] text-[#0D8A4E] flex items-center justify-center"><Database size={18} /></span>
                <div>
                  <h3 className="text-base font-bold text-[#111827]">Backup Otomatis &amp; Snapshot Database</h3>
                  <p className="text-xs text-[#6B7280]">Cron VPS otomatis pukul 02:00 WIB setiap hari (retensi 14 hari terkompresi)</p>
                </div>
              </div>
              <div className="p-3.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] text-xs space-y-1.5">
                <div className="flex justify-between"><span className="text-[#6B7280]">Lokasi Server</span><span className="font-bold text-[#111827]">/var/backups/indopack/*.sql.gz</span></div>
                <div className="flex justify-between"><span className="text-[#6B7280]">Enkripsi / Izin Akses</span><span className="font-bold text-[#0D8A4E]">Root Only (chmod 600)</span></div>
              </div>
              <button type="button" onClick={handleDownloadJsonSnapshot} disabled={backupBusy} className="btn-brand w-full text-xs">
                <Download size={14} /> {backupBusy ? "Menyiapkan Snapshot..." : "Unduh Snapshot JSON Lengkap Sekarang"}
              </button>
            </div>

            <div className="bento-card p-6 space-y-4">
              <div className="flex items-center gap-2.5">
                <span className="w-9 h-9 rounded-xl bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center"><FileSpreadsheet size={18} /></span>
                <div>
                  <h3 className="text-base font-bold text-[#111827]">Pratinjau Restore JSON &amp; Wizard Pembukaan</h3>
                  <p className="text-xs text-[#6B7280]">Periksa isi snapshot cadangan atau impor saldo awal/stok pembukaan</p>
                </div>
              </div>
              <label className="flex items-center justify-center gap-2 p-3 rounded-xl bg-[#F8F9FA] border border-dashed border-[#D1D5DB] hover:border-[#8E0E24] text-xs font-bold text-[#111827] cursor-pointer">
                <Upload size={14} className="text-[#8E0E24]" />
                <span>Pilih File Snapshot (.json) untuk Validasi</span>
                <input type="file" accept=".json,application/json" className="hidden" onChange={handleInspectRestoreFile} />
              </label>
              {restorePreview && (
                <div className={`p-3 rounded-xl text-xs border space-y-2 ${restorePreview.error ? "bg-[#FDF2F4] border-[#8E0E24]/25 text-[#8E0E24]" : "bg-[#ECFDF3] border-[#A7F3D0] text-[#0D8A4E]"}`}>
                  {restorePreview.error ? restorePreview.error : (
                    <div>
                      <div className="font-bold">{restorePreview.fileName} ({String(restorePreview.exportedAt).slice(0, 10)})</div>
                      <div className="tabular-nums mt-0.5">SKU: {restorePreview.products} · Invoice: {restorePreview.invoices} · Transaksi: {restorePreview.transactions} · Customer: {restorePreview.customers}</div>
                    </div>
                  )}
                  {isOwner && !restorePreview.error && restorePayloadData?.data && (
                    <button type="button" onClick={handleRestoreSnapshotToServer} className="btn-brand text-xs py-1.5 px-3 cursor-pointer">
                      Pulihkan Snapshot ke Server (Owner)
                    </button>
                  )}
                </div>
              )}
              {restoreMsg && (
                <div className="p-2.5 rounded-xl bg-[#EFF6FF] border border-[#BFDBFE] text-[11px] font-semibold text-[#1D4ED8]">
                  {restoreMsg}
                </div>
              )}
              {isOwner ? (
                <button type="button" onClick={() => { setWizardMode("XLSX_2_FILE"); setWizardStep(1); setWizardMsg(""); setWizardOpen(true); }} className="btn-secondary w-full text-xs">
                  <FileSpreadsheet size={14} /> Buka Wizard Impor Pembukaan Saldo &amp; Stok (Cut-off {wizardCutOffDate})
                </button>
              ) : (
                <div className="p-3 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] text-[11px] font-semibold text-[#8E0E24] flex items-center gap-2">
                  <ShieldCheck size={14} /> Wizard Impor Pembukaan dikunci khusus untuk role <b>Owner</b>.
                </div>
              )}
            </div>

            {/* Kartu Pembersihan Total Data Dummy & Reset Demo */}
            <div className="bento-card p-6 space-y-4 border border-[#F5C2C7] bg-[#FFF5F6]">
              <div className="flex items-center gap-2.5">
                <span className="w-9 h-9 rounded-xl bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center">
                  <Trash2 size={18} />
                </span>
                <div>
                  <h3 className="text-base font-bold text-[#8E0E24]">Pembersihan Total Data Dummy &amp; Reset Demo</h3>
                  <p className="text-xs text-[#6B7280]">
                    Hapus seluruh riwayat notifikasi, master SKU dummy di stok, saldo ekuitas dummy, PO dummy, dan rekening bank dummy
                  </p>
                </div>
              </div>
              <p className="text-xs text-[#4B5563] leading-relaxed">
                Tindakan ini akan mengosongkan riwayat notifikasi, produk dummy di katalog stok, nomor rekening dummy, dan saldo demonstrasi awal dari browser dan backend. Akun login staf dan pengaturan sistem tetap aman.
              </p>
              {isOwner ? (
                <button
                  type="button"
                  onClick={handleBersihkanTotalDataDummy}
                  disabled={resetBusy}
                  className="btn-danger w-full text-xs font-bold justify-center"
                >
                  <Trash2 size={14} /> {resetBusy ? "Sedang Membersihkan..." : "Bersihkan Semua Data Dummy Sekarang (Owner)"}
                </button>
              ) : (
                <div className="p-3 rounded-xl bg-white border border-[#F5C2C7] text-[11px] font-semibold text-[#8E0E24] flex items-center gap-2">
                  <ShieldCheck size={14} /> Pembersihan data demo hanya dapat dijalankan oleh akun <b>Owner</b>.
                </div>
              )}
            </div>
          </div>
        </div>
      )}

      {subTab === "GAJI" && (
        <div className="bento-card p-5 space-y-4">
          <div className="flex flex-wrap justify-between items-center gap-3">
            <div>
              <div className="flex items-center gap-2 flex-wrap">
                <h3 className="text-base font-bold text-[#111827]">Penggajian Karyawan &amp; Kasbon</h3>

              </div>
              <p className="text-xs text-[#6B7280]">Gaji pokok, borongan sablon @Rp 35/pcs, uang makan Rp 12.000/hari, PPh 21 TER, &amp; potongan kasbon</p>
            </div>
            <div className="flex gap-2">
              <button onClick={exportPayroll} className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-[#111827] text-white text-xs font-bold cursor-pointer">
                <Download size={14} /> Export Excel
              </button>
              <button onClick={() => setIsEmpOpen(true)} className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[#8E0E24] text-white text-xs font-bold cursor-pointer">
                <Plus size={14} /> Tambah Karyawan
              </button>
            </div>
          </div>

          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[11px] font-bold">
                  <th className="py-2.5 px-3">Karyawan</th>
                  <th className="py-2.5 px-3 text-right">Gaji Pokok</th>
                  <th className="py-2.5 px-3 text-right">Borongan + Makan</th>
                  <th className="py-2.5 px-3 text-right">PPh 21</th>
                  <th className="py-2.5 px-3 text-right">Kasbon</th>
                  <th className="py-2.5 px-3 text-right">Gaji Bersih</th>
                  <th className="py-2.5 px-3 text-right">Status</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#E5E7EB]">
                {employees.map((k) => {
                  const bonus = Number(k.bonusSablon ?? k.lembur ?? 0);
                  const makan = Number(k.uangMakan || 0);
                  const bruto = Number(k.gajiPokok || 0) + bonus + makan;
                  const pph21 = Number(k.pph21 ?? hitungPph21Ter(bruto));
                  const net = k.totalBersih ?? Math.max(0, bruto - Number(k.kasbon || 0) - pph21);
                  return (
                    <tr key={k.id}>
                      <td className="py-3 px-3">
                        <div className="font-bold text-[#111827]">{k.nama}</div>
                        <div className="text-[10px] text-[#6B7280]">{k.jabatan || k.posisi}</div>
                      </td>
                      <td className="py-3 px-3 text-right tabular-nums">Rp {Number(k.gajiPokok || 0).toLocaleString("id-ID")}</td>
                      <td className="py-3 px-3 text-right tabular-nums text-[#0D8A4E]">
                        <div>+ Rp {(bonus + makan).toLocaleString("id-ID")}</div>
                        {(bonus > 0 || makan > 0) && (
                          <div className="text-[10px] text-[#6B7280]">Sablon {bonus.toLocaleString("id-ID")} • Makan {makan.toLocaleString("id-ID")}</div>
                        )}
                      </td>
                      <td className="py-3 px-3 text-right tabular-nums text-[#B45309]">{pph21 > 0 ? `- Rp ${pph21.toLocaleString("id-ID")}` : "Rp 0"}</td>
                      <td className="py-3 px-3 text-right tabular-nums text-[#8E0E24]">- Rp {Number(k.kasbon || 0).toLocaleString("id-ID")}</td>
                      <td className="py-3 px-3 text-right tabular-nums font-bold text-[#111827]">Rp {net.toLocaleString("id-ID")}</td>
                      <td className="py-3 px-3 text-right">
                        {k.status === "Dibayar" ? (
                          <span className="px-2 py-0.5 rounded-full bg-[#ECFDF3] text-[#0D8A4E] font-bold text-[10px] whitespace-nowrap">Dibayar</span>
                        ) : (
                          <button onClick={() => handleBayarGaji(k.id)} className="px-2.5 py-1 rounded-lg bg-[#8E0E24] text-white font-bold text-[10px] cursor-pointer">Bayar</button>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {subTab === "LOG" && (
        <div className="bento-card p-5 space-y-2">
          <div className="flex items-center justify-between mb-1">
            <h3 className="text-sm font-extrabold text-[#111827]">Riwayat Audit &amp; Log Aktivitas</h3>
            <span className="text-[11px] text-[#6B7280]">Klik baris untuk melihat detail payload</span>
          </div>
          {logs.length === 0 ? (
            <div className="text-xs text-[#6B7280] text-center py-6">Belum ada log aktivitas.</div>
          ) : (
            logs.slice(0, 40).map((l, idx) => (
              <button
                type="button"
                key={l.id || idx}
                onClick={() => setSelectedLog(l)}
                className="w-full text-left flex justify-between p-3 rounded-xl bg-[#F5F6F8] hover:bg-[#FDF2F4] text-xs gap-4 transition-colors cursor-pointer"
              >
                <div className="min-w-0">
                  <span className="tabular-nums font-bold text-[#8E0E24] mr-2 whitespace-nowrap">{l.action}</span>
                  <span className="text-[#111827]">{l.details}</span>
                </div>
                <span className="text-[10px] tabular-nums text-[#6B7280] shrink-0 whitespace-nowrap">{String(l.timestamp || "").slice(0, 16).replace("T", " ")}</span>
              </button>
            ))
          )}
        </div>
      )}

      {subTab === "MESIN" && (
        <div className="space-y-4">
          <div className="bento-card p-6 space-y-4">
            <div>
              <h3 className="text-base font-bold text-[#111827]">Aturan &amp; Mesin Produksi (Rotary) (#27)</h3>
              <p className="text-xs text-[#6B7280] mt-0.5">
                Daftar mesin aktif otomatis tersinkron ke antrean SPK, kalender jadwal, form buat jadwal manual, laporan OEE, dan kapasitas Dashboard. Minimal 1 mesin aktif selalu dipertahankan.
              </p>
            </div>
            <MachineManagerPanel machines={productionMachines} onChanged={loadSettings} />
          </div>
        </div>
      )}

      {subTab === "REKENING" && (
        <div className="space-y-4">
          <div className="bento-card p-5 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div>
              <h3 className="text-base font-bold text-[#111827]">Rekening Bank &amp; Alias Kas</h3>
              <p className="text-xs text-[#6B7280] mt-0.5">
                ID akun bersifat permanen. Mengubah nama rekening otomatis menyimpan nama lama sebagai alias agar riwayat kas &amp; mutasi tetap cocok.
              </p>
            </div>
            <button
              type="button"
              onClick={() => setIsAddBankOpen(true)}
              className="btn-brand inline-flex items-center gap-1.5 text-xs shrink-0 cursor-pointer"
            >
              <Plus size={14} /> Tambah Rekening Bank
            </button>
          </div>

          {bankAccounts.length === 0 ? (
            <div className="bento-card p-8 text-center space-y-3 border border-dashed border-[#D1D5DB]">
              <div className="flex items-center justify-center gap-2">
                <BankLogoBadge bank="BCA" size={40} />
                <BankLogoBadge bank="Mandiri" size={40} />
                <BankLogoBadge bank="QRIS" size={40} />
                <BankLogoBadge bank="Kas Tunai" size={40} />
              </div>
              <div className="space-y-1">
                <h4 className="text-sm font-extrabold text-[#111827]">Belum Ada Rekening Resmi Terdaftar</h4>
                <p className="text-xs text-[#6B7280] max-w-md mx-auto">
                  Silakan input rekening bank resmi PT IndoPack Lestari di sini. Data rekening akan otomatis tersinkron ke Detail Invoice, PDF Tagihan, WhatsApp, dan APK Flutter.
                </p>
              </div>
              <button
                type="button"
                onClick={() => setIsAddBankOpen(true)}
                className="btn-brand inline-flex items-center gap-1.5 text-xs cursor-pointer"
              >
                <Plus size={14} /> Tambah Rekening Pertama
              </button>
            </div>
          ) : (
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {bankAccounts.map((acc) => (
              <div key={acc.id} className={`bento-card p-5 space-y-3 transition-colors ${acc.isPrimary ? "border-2 border-[#8E0E24] bg-[#FDF2F4]/20" : ""}`}>
                <div className="flex items-start justify-between gap-3">
                  <div className="flex items-center gap-3">
                    <BankLogoBadge bank={acc.bank} size={40} />
                    <div>
                      <div className="flex items-center gap-2">
                        <span className="font-extrabold text-sm text-[#111827]">{acc.nama}</span>
                        {acc.isPrimary && (
                          <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full bg-[#0D8A4E]/10 text-[#0D8A4E] text-[10.5px] font-bold border border-[#0D8A4E]/30 whitespace-nowrap">
                            <Star size={11} className="fill-[#0D8A4E]" /> Rekening Utama
                          </span>
                        )}
                      </div>
                      <div className="text-xs text-[#6B7280] mt-0.5">
                        {acc.bank} • <span className="num-mono font-bold text-[#111827]">{acc.nomorRekening}</span> ({acc.atasNama})
                      </div>
                    </div>
                  </div>
                  <div className="flex items-center gap-1.5 shrink-0">
                    <button
                      type="button"
                      onClick={() => openEditAlias(acc)}
                      className="btn-secondary inline-flex items-center gap-1 text-xs px-2.5 py-1.5 cursor-pointer"
                      title="Ubah Nama & Alias"
                    >
                      <Pencil size={12} />
                    </button>
                    {!acc.isPrimary && (
                      <button
                        type="button"
                        onClick={() => handleSetPrimaryBank(acc.id)}
                        className="px-3 py-1.5 rounded-lg border border-[#8E0E24] hover:bg-[#8E0E24] text-[#8E0E24] hover:text-white text-xs font-bold transition-colors cursor-pointer"
                        title="Jadikan Rekening Utama untuk Invoice & PDF"
                      >
                        Jadikan Utama
                      </button>
                    )}
                  </div>
                </div>

                {acc.isPrimary && (
                  <div className="px-3 py-1.5 rounded-lg bg-white border border-[#F5C2C7] text-[11px] text-[#8E0E24] font-medium flex items-center gap-1.5">
                    <CheckCircle2 size={13} className="shrink-0" />
                    <span>Rekening Utama ini otomatis tampil pada Detail Invoice, Cetak PDF &amp; tagihan WhatsApp.</span>
                  </div>
                )}

                <div className="grid grid-cols-2 gap-2 text-xs">
                  <div className="p-2.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB]">
                    <div className="text-[10px] font-bold uppercase text-[#6B7280]">ID Permanen</div>
                    <div className="num-mono font-bold text-[#111827] mt-0.5 truncate" title={acc.id}>{acc.id}</div>
                  </div>
                  <div className="p-2.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB]">
                    <div className="text-[10px] font-bold uppercase text-[#6B7280]">Kode Akun</div>
                    <div className="num-mono font-bold text-[#111827] mt-0.5">{acc.kodeAkun} • {acc.atasNama}</div>
                  </div>
                </div>

                <div className="flex flex-wrap items-center gap-1.5 pt-1">
                  <span className="text-[11px] font-bold text-[#6B7280] inline-flex items-center gap-1 mr-1">
                    <Tag size={11} /> Alias:
                  </span>
                  {(acc.alias || []).length === 0 ? (
                    <span className="text-[11px] text-[#6B7280]">Belum ada alias tambahan</span>
                  ) : (
                    (acc.alias || []).map((tag) => (
                      <span
                        key={tag}
                        className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full bg-[#F3F4F6] text-[#111827] text-[11px] font-medium"
                      >
                        {tag}
                      </span>
                    ))
                  )}
                </div>
              </div>
            ))}
          </div>
          )}
        </div>
      )}

      {isAddBankOpen && (
        <div className="fixed inset-0 z-50 bg-black/50 backdrop-blur-[1px] flex items-center justify-center p-4">
          <form onSubmit={handleAddBank} className="bento-card w-full max-w-md p-6 space-y-4">
            <div className="flex justify-between items-center">
              <div>
                <h3 className="font-bold text-base text-[#111827]">Tambah Rekening Bank</h3>
                <p className="text-xs text-[#6B7280]">ID permanen otomatis dibuat dan siap dipakai di Arus Kas</p>
              </div>
              <button type="button" onClick={() => setIsAddBankOpen(false)} className="p-1.5 rounded-lg hover:bg-[#F3F4F6] cursor-pointer">
                <X size={16} />
              </button>
            </div>
            <div className="space-y-3">
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Nama Tampilan Rekening *</label>
                <input
                  className="bento-input"
                  placeholder="Mis. BRI Operasional Pabrik"
                  value={bankForm.nama}
                  onChange={(e) => setBankForm({ ...bankForm, nama: e.target.value })}
                  required
                />
              </div>
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1.5">Pilih Bank / E-Wallet Resmi</label>
                <div className="flex flex-wrap gap-1.5">
                  {["BCA", "Mandiri", "BNI", "BRI", "QRIS", "GoPay", "OVO", "DANA", "ShopeePay", "Kas Tunai"].map((bName) => {
                    const active = String(bankForm.bank || "").toLowerCase() === bName.toLowerCase();
                    return (
                      <button
                        key={bName}
                        type="button"
                        onClick={() => setBankForm((prev) => ({ ...prev, bank: bName, nama: prev.nama || `${bName} IndoPack` }))}
                        className={`inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-[11px] font-bold border cursor-pointer transition-colors ${
                          active ? "border-[#8E0E24] bg-[#FDF2F4] text-[#8E0E24]" : "border-[#E5E7EB] bg-white text-[#111827] hover:bg-[#F3F4F6]"
                        }`}
                      >
                        <BankLogoBadge bank={bName} size={18} />
                        <span>{bName}</span>
                      </button>
                    );
                  })}
                </div>
              </div>
              <div className="grid grid-cols-2 gap-2.5">
                <div>
                  <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Nama Bank / Dompet</label>
                  <div className="flex items-center gap-2">
                    <BankLogoBadge bank={bankForm.bank || "BCA"} size={36} />
                    <input
                      className="bento-input flex-1"
                      placeholder="BCA / Mandiri / QRIS / Kas Tunai"
                      value={bankForm.bank}
                      onChange={(e) => setBankForm({ ...bankForm, bank: e.target.value })}
                    />
                  </div>
                </div>
                <div>
                  <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Nomor Rekening</label>
                  <input
                    className="bento-input num-mono"
                    placeholder="0123-4567-89"
                    value={bankForm.nomorRekening}
                    onChange={(e) => setBankForm({ ...bankForm, nomorRekening: e.target.value })}
                  />
                </div>
              </div>
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Atas Nama</label>
                <input
                  className="bento-input"
                  value={bankForm.atasNama}
                  onChange={(e) => setBankForm({ ...bankForm, atasNama: e.target.value })}
                />
              </div>
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Alias Pencocokan Struk (pisahkan koma)</label>
                <input
                  className="bento-input"
                  placeholder="Mis. BRI Pabrik, Rek BRI Lama"
                  value={bankForm.aliasInput}
                  onChange={(e) => setBankForm({ ...bankForm, aliasInput: e.target.value })}
                />
              </div>
              <div className="p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] text-xs flex justify-between items-center">
                <span className="text-[#6B7280]">Pratinjau ID Permanen</span>
                <span className="num-mono font-bold text-[#111827]">
                  {makePermanentBankId(bankForm.bank, bankForm.nomorRekening, bankForm.nama)}
                </span>
              </div>
            </div>
            <div className="flex justify-end gap-2 pt-1">
              <button type="button" onClick={() => setIsAddBankOpen(false)} className="btn-secondary text-xs cursor-pointer">
                Batal
              </button>
              <button type="submit" className="btn-brand text-xs cursor-pointer">
                Simpan Rekening
              </button>
            </div>
          </form>
        </div>
      )}

      {editAliasBank && (
        <div className="fixed inset-0 z-50 bg-black/50 backdrop-blur-[1px] flex items-center justify-center p-4">
          <form onSubmit={handleSaveAlias} className="bento-card w-full max-w-md p-6 space-y-4">
            <div className="flex justify-between items-center">
              <div>
                <h3 className="font-bold text-base text-[#111827]">Ubah Nama &amp; Alias Rekening</h3>
                <p className="text-xs text-[#6B7280]">Nama lama otomatis masuk ke daftar alias; ID permanen tidak berubah</p>
              </div>
              <button type="button" onClick={() => setEditAliasBank(null)} className="p-1.5 rounded-lg hover:bg-[#F3F4F6] cursor-pointer">
                <X size={16} />
              </button>
            </div>

            <div className="grid grid-cols-2 gap-2 text-xs">
              <div className="p-2.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB]">
                <div className="text-[10px] font-bold uppercase text-[#6B7280]">ID Permanen (Terkunci)</div>
                <div className="num-mono font-bold text-[#111827] mt-0.5">{editAliasBank.id}</div>
              </div>
              <div className="p-2.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB]">
                <div className="text-[10px] font-bold uppercase text-[#6B7280]">Kode Akun</div>
                <div className="num-mono font-bold text-[#111827] mt-0.5">{editAliasBank.kodeAkun}</div>
              </div>
            </div>

            <div>
              <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Nama Tampilan Baru</label>
              <input
                className="bento-input"
                value={aliasForm.namaBaru}
                onChange={(e) => setAliasForm({ ...aliasForm, namaBaru: e.target.value })}
                required
              />
            </div>

            <div>
              <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Tambah Alias Baru (pisahkan koma)</label>
              <input
                className="bento-input"
                placeholder="Mis. BCA Baru, BCA Operasional"
                value={aliasForm.tambahAlias}
                onChange={(e) => setAliasForm({ ...aliasForm, tambahAlias: e.target.value })}
              />
            </div>

            <div>
              <div className="text-[11px] font-bold uppercase text-[#6B7280] mb-1.5">Alias Tersimpan Saat Ini</div>
              <div className="flex flex-wrap gap-1.5">
                {(editAliasBank.alias || []).length === 0 ? (
                  <span className="text-xs text-[#6B7280]">Belum ada alias.</span>
                ) : (
                  (editAliasBank.alias || []).map((tag) => (
                    <span
                      key={tag}
                      className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-[#F3F4F6] text-[#111827] text-xs font-medium"
                    >
                      {tag}
                      <button
                        type="button"
                        onClick={() => handleRemoveAliasTag(editAliasBank.id, tag)}
                        className="text-[#6B7280] hover:text-[#8E0E24] cursor-pointer"
                        title="Hapus alias"
                      >
                        <X size={11} />
                      </button>
                    </span>
                  ))
                )}
              </div>
            </div>

            <div className="flex justify-end gap-2 pt-1">
              <button type="button" onClick={() => setEditAliasBank(null)} className="btn-secondary text-xs cursor-pointer">
                Batal
              </button>
              <button type="submit" className="btn-brand text-xs cursor-pointer">
                Simpan Perubahan Alias
              </button>
            </div>
          </form>
        </div>
      )}

      {isEmpOpen && (
        <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
          <form onSubmit={handleAddEmp} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-bold text-base">Tambah Karyawan Pabrik</h3>
              <button type="button" onClick={() => setIsEmpOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <input className="bento-input" placeholder="Nama Karyawan *" value={empForm.nama} onChange={(e) => setEmpForm({ ...empForm, nama: e.target.value })} required />
            <input className="bento-input" placeholder="Posisi / Divisi" value={empForm.jabatan} onChange={(e) => setEmpForm({ ...empForm, jabatan: e.target.value })} />
            <div className="p-2.5 rounded-xl bg-[#F5F6F8] flex items-center justify-between text-[11px]">
              <span className="text-[#6B7280]">Output Work Order: <b>{totalWoPcs.toLocaleString("id-ID")} pcs</b></span>
              <button type="button" onClick={handleTarikBoronganWo} className="px-2.5 py-1 rounded-lg bg-[#111827] text-white font-bold cursor-pointer">
                Tarik Borongan WO (@Rp 35)
              </button>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <label className="text-[10px] font-bold text-[#6B7280]">
                Gaji Pokok
                <input type="number" className="bento-input tabular-nums mt-1" value={empForm.gajiPokok} onChange={(e) => setEmpForm({ ...empForm, gajiPokok: e.target.value })} />
              </label>
              <label className="text-[10px] font-bold text-[#6B7280]">
                Bonus Sablon ({empForm.qtySablon || 0} pcs)
                <input type="number" className="bento-input tabular-nums mt-1" value={empForm.bonusSablon} onChange={(e) => setEmpForm({ ...empForm, bonusSablon: e.target.value })} />
              </label>
              <label className="text-[10px] font-bold text-[#6B7280]">
                Hari Kerja (Uang Makan Rp 12rb/hr)
                <input
                  type="number"
                  className="bento-input tabular-nums mt-1"
                  value={empForm.hariKerja}
                  onChange={(e) => {
                    const hari = Number(e.target.value) || 0;
                    setEmpForm({ ...empForm, hariKerja: hari, uangMakan: hari * 12000 });
                  }}
                />
              </label>
              <label className="text-[10px] font-bold text-[#6B7280]">
                Potongan Kasbon
                <input type="number" className="bento-input tabular-nums mt-1" value={empForm.kasbon} onChange={(e) => setEmpForm({ ...empForm, kasbon: e.target.value })} />
              </label>
            </div>
            {(() => {
              const brutoPreview = (Number(empForm.gajiPokok) || 0) + (Number(empForm.bonusSablon) || 0) + (Number(empForm.uangMakan) || 0);
              const pphPreview = hitungPph21Ter(brutoPreview);
              const netPreview = Math.max(0, brutoPreview - (Number(empForm.kasbon) || 0) - pphPreview);
              return (
                <div className="p-2.5 rounded-xl bg-[#F5F6F8] text-[11px] flex justify-between items-center">
                  <span>PPh 21: <b>Rp {pphPreview.toLocaleString("id-ID")}</b></span>
                  <span className="tabular-nums font-bold text-[#8E0E24]">Bersih: Rp {netPreview.toLocaleString("id-ID")}</span>
                </div>
              );
            })()}
            <button type="submit" className="w-full py-2.5 rounded-xl bg-[#8E0E24] text-white text-xs font-bold cursor-pointer">Simpan Karyawan</button>
          </form>
        </div>
      )}

      {/* MODAL #36: DETAIL LOG AKTIVITAS */}
      {selectedLog && (
        <div className="fixed inset-0 z-50 bg-[#111827]/50 backdrop-blur-[1px] flex items-center justify-center p-4">
          <div className="bg-white rounded-[16px] border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] w-full max-w-lg p-6 space-y-4">
            <div className="flex justify-between items-center pb-3 border-b border-[#E5E7EB]">
              <div>
                <h3 className="font-bold text-base text-[#111827]">Detail Log Aktivitas Sistem</h3>
                <p className="text-xs text-[#6B7280] tabular-nums">{String(selectedLog.timestamp || selectedLog.createdAt || "-").replace("T", " ").slice(0, 19)}</p>
              </div>
              <button type="button" onClick={() => setSelectedLog(null)} className="p-1.5 rounded-lg hover:bg-[#F3F4F6] cursor-pointer">
                <X size={16} />
              </button>
            </div>
            <div className="grid grid-cols-2 gap-3 text-xs">
              <div className="p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB]">
                <div className="text-[10px] font-bold uppercase text-[#6B7280]">Kode Aksi</div>
                <div className="font-extrabold text-[#8E0E24] mt-0.5">{selectedLog.action || "-"}</div>
              </div>
              <div className="p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB]">
                <div className="text-[10px] font-bold uppercase text-[#6B7280]">Pelaku / Akun</div>
                <div className="font-bold text-[#111827] mt-0.5 truncate">{selectedLog.user || selectedLog.pelaku || "Sistem"}</div>
              </div>
            </div>
            <div className="p-3.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] text-xs space-y-1">
              <div className="text-[10px] font-bold uppercase text-[#6B7280]">Rincian Kejadian</div>
              <p className="text-[#111827] leading-relaxed whitespace-pre-wrap">{selectedLog.details || selectedLog.message || "-"}</p>
            </div>
            <div className="flex justify-end">
              <button type="button" onClick={() => setSelectedLog(null)} className="btn-secondary text-xs">Tutup</button>
            </div>
          </div>
        </div>
      )}

      {/* MODAL #31 / #32: WIZARD IMPOR PEMBUKAAN INDOPACK */}
      {wizardOpen && (
        <div className="fixed inset-0 z-50 bg-[#111827]/50 backdrop-blur-[1px] flex items-center justify-center p-4">
          <div className="bg-white rounded-[16px] border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] w-full max-w-3xl max-h-[90vh] overflow-y-auto p-6 space-y-4">
            <div className="flex justify-between items-center pb-3 border-b border-[#E5E7EB]">
              <div>
                <h3 className="font-bold text-base text-[#111827]">Wizard Impor Pembukaan IndoPack (#31)</h3>
                <p className="text-xs text-[#6B7280]">Upload 2 File Excel Asli IndoPack (.xlsx multi-sheet 1-per-1) &rarr; Sync Real-Time ke VPS + Firestore APK</p>
              </div>
              <button type="button" onClick={() => setWizardOpen(false)} className="p-1.5 rounded-lg hover:bg-[#F3F4F6] cursor-pointer">
                <X size={16} />
              </button>
            </div>

            <div className="flex gap-2">
              {[
                { id: "XLSX_2_FILE", label: "Upload 2 File Excel (.xlsx Multi-Sheet)" },
                { id: "KAS_AWAL", label: "Manual CSV Saldo Kas" },
                { id: "STOK_AWAL", label: "Manual CSV Stok" }
              ].map((m) => (
                <button
                  key={m.id}
                  type="button"
                  onClick={() => {
                    setWizardMode(m.id);
                    setWizardStep(1);
                    setWizardMsg("");
                    if (m.id === "KAS_AWAL") {
                      setWizardCsv("1102 Bank BCA,Saldo Awal BCA,125000000\n1101 Kas Tunai,Kas Tunai Pabrik,12500000");
                    } else if (m.id === "STOK_AWAL") {
                      setWizardCsv("CUP-16-PP-OVAL,Cup PP 16oz Oval Polos,15000\nLID-95-FLAT,Flat Lid 95mm Bening,10000");
                    }
                  }}
                  className={`flex-1 py-2 px-3 rounded-xl text-xs font-bold border cursor-pointer ${wizardMode === m.id ? "bg-[#FDF2F4] border-[#8E0E24] text-[#8E0E24]" : "bg-[#F8F9FA] border-[#E5E7EB] text-[#6B7280]"}`}
                >
                  {m.label}
                </button>
              ))}
            </div>

            {wizardMsg && (
              <div className="p-3 rounded-xl bg-[#ECFDF3] border border-[#A7F3D0] text-[#0D8A4E] text-xs font-bold">{wizardMsg}</div>
            )}

            {wizardMode === "XLSX_2_FILE" && renderTwoSlotXlsxImporter()}

            {wizardMode !== "XLSX_2_FILE" && wizardStep === 1 && (
              <div className="space-y-3">
                <div>
                  <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
                    Tanggal Cut-Off Saldo Pembukaan (Default 5 Nov 2026)
                  </label>
                  <IndoDateInput
                    size="sm"
                    value={wizardCutOffDate}
                    onChange={(iso) => setWizardCutOffDate(iso || "2026-11-05")}
                    ariaLabel="Tanggal Cut-Off"
                  />
                </div>
                <div>
                  <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
                    Data CSV (Format: Kode/Rekening, Keterangan/Nama, Nominal/Qty)
                  </label>
                  <textarea rows={5} className="bento-input text-xs tabular-nums" value={wizardCsv} onChange={(e) => setWizardCsv(e.target.value)} />
                </div>
                <div className="flex justify-end gap-2">
                  <button type="button" onClick={() => setWizardOpen(false)} className="btn-secondary text-xs">Batal</button>
                  <button type="button" onClick={handlePreviewWizardCsv} className="btn-brand text-xs">Lanjut Pratinjau Baris</button>
                </div>
              </div>
            )}

            {wizardMode !== "XLSX_2_FILE" && wizardStep === 2 && (
              <div className="space-y-3">
                <div className="max-h-56 overflow-y-auto border border-[#E5E7EB] rounded-xl">
                  <table className="w-full text-left text-xs">
                    <thead>
                      <tr className="bg-[#F8F9FA] border-b border-[#E5E7EB] text-[#6B7280] text-[10px] uppercase">
                        <th className="py-2 px-3">Kode / Akun</th>
                        <th className="py-2 px-3">Keterangan</th>
                        <th className="py-2 px-3 text-right">Nilai</th>
                        <th className="py-2 px-3 text-center">Validasi</th>
                      </tr>
                    </thead>
                    <tbody className="divide-y divide-[#E5E7EB]">
                      {wizardRows.map((r) => (
                        <tr key={r.id}>
                          <td className="py-2 px-3 font-bold text-[#111827]">{r.kode}</td>
                          <td className="py-2 px-3 text-[#6B7280]">{r.label}</td>
                          <td className="py-2 px-3 text-right tabular-nums font-bold">{r.nilai.toLocaleString("id-ID")}</td>
                          <td className="py-2 px-3 text-center">
                            <span className={`px-2 py-0.5 rounded-full text-[10px] font-bold ${r.valid ? "bg-[#ECFDF3] text-[#0D8A4E]" : "bg-[#FDF2F4] text-[#8E0E24]"}`}>
                              {r.valid ? "Valid" : "Skip"}
                            </span>
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
                <div className="flex justify-between gap-2">
                  <button type="button" onClick={() => setWizardStep(1)} className="btn-secondary text-xs">Kembali Edit</button>
                  <button type="button" onClick={handleCommitWizard} className="btn-brand text-xs">Posting Pembukaan ke Server</button>
                </div>
              </div>
            )}

            {wizardMode !== "XLSX_2_FILE" && wizardStep === 3 && (
              <div className="space-y-4 text-center py-4">
                <CheckCircle2 size={36} className="mx-auto text-[#0D8A4E]" />
                <div className="text-sm font-extrabold text-[#111827]">Impor Pembukaan Selesai</div>
                <p className="text-xs text-[#6B7280]">{wizardMsg}</p>
                <button type="button" onClick={() => setWizardOpen(false)} className="btn-brand text-xs px-6">Selesai</button>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
