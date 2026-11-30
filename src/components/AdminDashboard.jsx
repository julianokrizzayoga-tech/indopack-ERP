import { unggahDataUrl, urlKecil } from "../utils/gambar";
import { useState, useEffect, useRef } from "react";
import { Link, useLocation, useNavigate } from "react-router-dom";
import {
  Package,
  Plus,
  Trash2,
  Check,
  Upload,
  ArrowLeft,
  Eye,
  CheckCircle2,
  AlertTriangle,
  Layers,
  Sparkles,
  LogOut,
  KeyRound,
  ShieldCheck,
  X,
  LayoutDashboard,
  ShoppingCart,
  Wrench,
  ExternalLink,
  Wallet,
  Truck,
  Building2,
  BarChart3,
  Settings,
  Sun,
  Moon,
  Menu
} from "lucide-react";
import AdminLogin from "./AdminLogin";
import AdminOverviewTab from "./admin/AdminOverviewTab";
import AdminOrdersTab from "./admin/AdminOrdersTab";
import CreateInvoiceDrawer from "./admin/CreateInvoiceDrawer";
import AdminScheduleTab from "./admin/AdminScheduleTab";
import AdminStockTab from "./admin/AdminStockTab";
import AdminCashflowTab from "./admin/AdminCashflowTab";
import AdminSuratJalanTab from "./admin/AdminSuratJalanTab";
import AdminBomManager from "./admin/AdminBomManager";
import AdminApprovalsTab from "./admin/AdminApprovalsTab";
import AdminFollowUpTab from "./admin/AdminFollowUpTab";
import AdminRemnantTab from "./admin/AdminRemnantTab";
import AdminCustomersTab from "./admin/AdminCustomersTab";
import AdminReportsTab from "./admin/AdminReportsTab";
import AdminSettingsTab from "./admin/AdminSettingsTab";
import AdminAssistantDrawer from "./admin/AdminAssistantDrawer";
import TopNavbar, { NAV_MENUS, LAINNYA_GROUPS } from "./shared/TopNavbar";
import { getLiveProducts, saveLiveProduct, syncAllProducts, getLiveBrands, syncAllBrands, saveLiveBrand, deleteLiveProduct, getAdminIdToken, fetchStoreApi, resolveFirestoreUserRole, ensureCleanLocalCache } from "../utils/api";
import { startVpsRealtime } from "../utils/vpsRealtime";

// Preset foto default resmi siap pakai (dari assets IndoPack)
export const presetImages = {
  bening: "/assets/cup1.jpeg",
  paper: "/assets/cup3.jpeg",
  dof: "/assets/cup2.jpeg",
};

// Preset foto produk spesifik per ukuran cup (asli dari dokumentasi IndoPack)
export const sizePresetImages = {
  "8 oz": "/assets/cup_8oz.jpeg",
  "12 oz": "/assets/cup_12oz.jpeg",
  "14 oz": "/assets/cup_14oz.jpeg",
  "16 oz": "/assets/cup_16oz.jpeg",
  "18 oz": "/assets/cup_18oz.jpeg",
  "22 oz": "/assets/cup_22oz.jpeg",
};

// Database barang cup gudang IndoPack (Katalog Bersih - Diisi Mandiri oleh Admin/Owner)
const cupGudangOptions = [];

const availableLids = [
  { id: "lid-dome", name: "Dome Lid 95mm (Cembung)", tag: "Populer" },
  { id: "lid-flat", name: "Flat Lid 95mm (Datar)", tag: "Standar" },
  { id: "lid-strawless", name: "Strawless Lid (Kopi Panas/Cold Foam)", tag: "Premium" },
];

const availableStraws = [
  "Sedotan Plastik Higienis",
  "Sedotan Kertas Eco-Friendly",
  "Tanpa Sedotan",
];

const STORAGE_KEY = "indopack_custom_products";

// Instalasi bersih: 0 produk dummy & 0 brand dummy (diinput langsung oleh Admin/Owner atau disinkron dari server)
export const defaultInitialProducts = [];

const BRANDS_STORAGE_KEY = "indopack_custom_brands";

export const defaultInitialBrands = [];

const ROUTE_CONFIG = {
  "/admin": { tab: "ringkasan", standalone: null, title: "Ringkasan Pabrik & Kesehatan Operasional", desc: "Ringkasan eksekutif penjualan, arus kas, produksi rotary & kesiapan stok pabrik.", showInvoiceCta: true },
  "/login": { tab: "ringkasan", standalone: null, title: "Ringkasan Pabrik & Kesehatan Operasional", desc: "Ringkasan eksekutif penjualan, arus kas, produksi rotary & kesiapan stok pabrik.", showInvoiceCta: true },
  "/penjualan": { tab: "penjualan", ordersSubTab: "INVOICE", standalone: null, title: "Penjualan & Invoice Detail Manager", desc: "Kelola invoice B2B, bundling Body + Tutup, approval tanpa DP, dan pelunasan 3 slot.", showInvoiceCta: true },
  "/produksi": { tab: "produksi", standalone: null, title: "Produksi & Work Order Sablon", desc: "Antrean cetak mesin Rotary, kontrol QC/Reject & stok sisa sablon.", showInvoiceCta: false },
  "/stok": { tab: "gudang", stockSubTab: "MASTER", standalone: null, title: "Gudang & Stok", desc: "Matriks stok multi-gudang, valuasi batch FIFO, dimensi dus & Blind Receiving PO.", showInvoiceCta: false },
  "/gudang": { tab: "gudang", stockSubTab: "MASTER", standalone: null, title: "Gudang & Stok", desc: "Matriks stok multi-gudang, valuasi batch FIFO, dimensi dus & Blind Receiving PO.", showInvoiceCta: false },
  "/surat-jalan": { tab: "surat_jalan", standalone: "surat-jalan", title: "Surat Jalan & Tanda Terima Pengiriman", desc: "Penerbitan Surat Jalan pengiriman, resi ekspedisi & konfirmasi POD.", showInvoiceCta: false },
  "/cashflow": { tab: "keuangan", cashSubTab: "ARUS_KAS", standalone: null, title: "Cashflow & Buku Kas", desc: "Mutasi rekening resmi, pemasukan/pengeluaran, kategori otomatis & rekonsiliasi 2-sisi.", showInvoiceCta: false },
  "/cashflow/piutang": { tab: "keuangan", cashSubTab: "PIUTANG", standalone: null, title: "Rincian Piutang (Customer & Piutang Awal)", desc: "Gabungan Piutang Invoice Customer & Piutang Saldo Awal / Luar dengan filter status dan pelunasan otomatis ke Buku Kas.", showInvoiceCta: false },
  "/cashflow/hutang": { tab: "keuangan", cashSubTab: "HUTANG", standalone: null, title: "Hutang Supplier & 3-Way Matching", desc: "Pencocokan penerimaan barang (2150 GRNI) dengan tagihan resmi supplier dan pelunasan hutang.", showInvoiceCta: false },
  "/laporan": { tab: "pelanggan_laporan", pelangganSubTab: "LAPORAN", standalone: "laporan", title: "Pusat Laporan & Pembukuan", desc: "Laporan laba rugi akrual & FIFO, neraca & coretax.", showInvoiceCta: true },
  "/customer": { tab: "pelanggan_laporan", pelangganSubTab: "PELANGGAN", standalone: "customer", title: "Master Customer & Repeat Order", desc: "Direktori klien B2B, plafon piutang, histori pembelian & repeat order 1-klik.", showInvoiceCta: true },
  "/supplier": { tab: "gudang", stockSubTab: "SUPPLIER_PO", standalone: "supplier", title: "Master Supplier & Vendor", desc: "Direktori supplier bahan baku/cup polos, syarat pembayaran, rekening bank & riwayat PO.", showInvoiceCta: false },
  "/prospek": { tab: "pelanggan_laporan", pelangganSubTab: "PELANGGAN", standalone: "prospek", title: "Prospek & Surat Penawaran Marketing", desc: "Buat penawaran harga resmi PDF/WA & kelola prospek calon mitra PT IndoPack Lestari.", showInvoiceCta: false },
  "/bom-hpp": { tab: "bom_hpp", standalone: "bom-hpp", title: "Master BOM & Kalkulator HPP Cup", desc: "Susunan komposisi biaya bahan baku per 1.000 pcs & kalkulator HPP otomatis.", showInvoiceCta: false },
  "/piutang": { tab: "penjualan", ordersSubTab: "AGING", standalone: "piutang", title: "Umur Piutang & Penagihan", desc: "Pantau aging piutang customer jatuh tempo dan lakukan penagihan cepat.", showInvoiceCta: true },
  "/rekening": { tab: "pengaturan", pengaturanSubTab: "UMUM", settingsSubTab: "REKENING", standalone: "rekening", title: "Rekening Bank & Dompet Kas Resmi", desc: "Kelola rekening bank resmi PT IndoPack Lestari, logo bank & Rekening Utama.", showInvoiceCta: false },
  "/gaji": { tab: "keuangan", cashSubTab: "GAJI", standalone: "gaji", title: "Gaji Karyawan", desc: "Perhitungan gaji pokok, bonus sablon, kasbon & slip gaji langsung ke Arus Kas.", showInvoiceCta: false },
  "/opname": { tab: "gudang", stockSubTab: "OPNAME", standalone: "opname", title: "Stok Opname Fisik Gudang", desc: "Audit stok fisik gudang, rekonsiliasi selisih dus & penyesuaian layer FIFO.", showInvoiceCta: false },
  "/tutup-buku": { tab: "keuangan", cashSubTab: "JURNAL", standalone: "tutup-buku", title: "Jurnal & Tutup Buku Periodik", desc: "Jurnal penutup & penguncian periode pembukuan (khusus Owner).", showInvoiceCta: false, ownerOnly: true },
  "/etalase-mitra": { tab: "pengaturan", pengaturanSubTab: "ETALASE", standalone: "etalase-mitra", title: "Etalase Web & Logo Mitra", desc: "Atur produk cup & logo mitra yang tayang di Storefront publik.", showInvoiceCta: false },
  "/log-aktivitas": { tab: "pengaturan", pengaturanSubTab: "UMUM", settingsSubTab: "LOG", standalone: "log-aktivitas", title: "Log Aktivitas & Jejak Audit", desc: "Riwayat aktivitas pengguna, login, reset password & perubahan sistem.", showInvoiceCta: false },
  "/staf-rbac": { tab: "pengaturan", pengaturanSubTab: "UMUM", settingsSubTab: "RBAC", standalone: "staf-rbac", title: "Staf & Hak Akses (RBAC 3-Zona)", desc: "Manajemen akun Admin & Operator (khusus Owner) serta proteksi antar-Owner.", showInvoiceCta: false },
  "/impor-pembukaan": { tab: "pengaturan", pengaturanSubTab: "UMUM", settingsSubTab: "BACKUP", standalone: "impor-pembukaan", title: "Impor Pembukaan Excel & Backup", desc: "Upload 1-per-1 file Stok & Pembukuan Excel perusahaan (khusus Owner).", showInvoiceCta: false, ownerOnly: true },
  "/profil-wa": { tab: "pengaturan", pengaturanSubTab: "UMUM", settingsSubTab: "PROFIL_WA", standalone: "profil-wa", title: "Profil Usaha, Mesin Rotary & Template WA", desc: "Identitas usaha, mesin produksi Rotary (1 default + dinamis), keamanan akun & template WhatsApp resmi.", showInvoiceCta: false },
  "/persetujuan": { tab: "persetujuan", standalone: "persetujuan", title: "Antrean Persetujuan Owner", desc: "ACC pesanan Tanpa DP, diskon khusus, dan transaksi kas yang menunggu persetujuan Owner.", showInvoiceCta: false, ownerOnly: true },
  "/tindak-lanjut": { tab: "tindak_lanjut", standalone: "tindak-lanjut", title: "Tindak Lanjut & Antrean Tagih", desc: "Prioritas penagihan piutang jatuh tempo dan follow-up WhatsApp 1-klik ke customer.", showInvoiceCta: false },
  "/sisa-sablon": { tab: "sisa_sablon", standalone: "sisa-sablon", title: "Rekap Stok Sisa Sablon", desc: "Pantau surplus cup hasil cetak sablon untuk cadangan repeat order dan pengganti QC.", showInvoiceCta: false },
};

const TAB_TO_DEFAULT_PATH = {
  ringkasan: "/admin",
  penjualan: "/penjualan",
  pesanan: "/penjualan",
  produksi: "/produksi",
  jadwal: "/produksi",
  gudang: "/gudang",
  stok: "/stok",
  surat_jalan: "/surat-jalan",
  bom_hpp: "/bom-hpp",
  persetujuan: "/persetujuan",
  tindak_lanjut: "/tindak-lanjut",
  sisa_sablon: "/sisa-sablon",
  keuangan: "/cashflow",
  cashflow: "/cashflow",
  pelanggan_laporan: "/laporan",
  pelanggan: "/customer",
  laporan: "/laporan",
  pengaturan: "/staf-rbac",
  produk: "/etalase-mitra",
  portofolio: "/etalase-mitra",
};

export default function AdminDashboard() {
  const location = useLocation();
  const navigate = useNavigate();
  const brandFileInputRef = useRef(null);
  const productFileInputRef = useRef(null);
  const productFile2Ref = useRef(null);
  const productFile3Ref = useRef(null);
  const lidFileInputRef = useRef(null);

  const [isAuthenticated, setIsAuthenticated] = useState(() => {
    try {
      const sess = sessionStorage.getItem("indopack_admin_session");
      if (sess) {
        const parsed = JSON.parse(sess);
        if (parsed.loggedIn && parsed.expiresAt > Date.now()) {
          return true;
        }
      }
    } catch (e) {}
    return false;
  });

  const [products, setProducts] = useState(() => {
    ensureCleanLocalCache();
    return defaultInitialProducts;
  });

  // Sinkronisasi otomatis satu arah dari server SSOT ke Admin Dashboard (0 resurrect data dummy lama)
  useEffect(() => {
    ensureCleanLocalCache();
    async function syncAdmin() {
      try {
        const res = await getLiveProducts(true);
        if (res && res.success && Array.isArray(res.data)) {
          const apiReal = res.data.filter(
            (p) => p && p.id !== 1 && p.id !== 2 && p.id !== 3 && p.isDummy !== true &&
              !(typeof p.id === 'string' && (p.id.startsWith('dummy-') || p.id.startsWith('prod-pp-') || p.id.startsWith('prod-pet-') || p.id.startsWith('prod-paper-')))
          );
          setProducts(apiReal);
          try {
            localStorage.setItem(STORAGE_KEY, JSON.stringify(apiReal));
          } catch {}
        }

        const dummyNames = [
          "Kopi Kenangan Senja",
          "Boba Time Official",
          "Roastery Nusantara",
          "Warung Kopi Ojo Lali",
          "Es Teh Nirmala",
          "Kedai Susu Murni",
          "Teman Nongkrong",
          "Daily Matcha Bar"
        ];
        const brandRes = await getLiveBrands(true);
        if (brandRes && brandRes.success && Array.isArray(brandRes.data)) {
          const cleanBrands = brandRes.data.filter(
            (b) => b && !dummyNames.includes(b.name) && !String(b.id).match(/^b[1-8]$/)
          );
          setBrands(cleanBrands);
          try {
            localStorage.setItem(BRANDS_STORAGE_KEY, JSON.stringify(cleanBrands));
          } catch {}
        }
      } catch (err) {
        console.warn("Sync error in admin:", err);
      }
    }
    syncAdmin();

    const handleStorageChange = () => {
      try {
        const saved = localStorage.getItem(STORAGE_KEY);
        if (saved) {
          const parsed = JSON.parse(saved);
          if (Array.isArray(parsed)) {
            const realOnly = parsed.filter(
              (p) => p && p.id !== 1 && p.id !== 2 && p.id !== 3 && p.isDummy !== true &&
                !(typeof p.id === 'string' && (p.id.startsWith('dummy-') || p.id.startsWith('prod-pp-') || p.id.startsWith('prod-pet-') || p.id.startsWith('prod-paper-')))
            );
            setProducts(realOnly);
          }
        }
      } catch (e) {}
    };

    window.addEventListener("storage", handleStorageChange);
    return () => window.removeEventListener("storage", handleStorageChange);
  }, []);

  const [showAddModal, setShowAddModal] = useState(false);
  const [showPasswordModal, setShowPasswordModal] = useState(false);
  const [newPassword, setNewPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [passwordError, setPasswordError] = useState("");
  const [productToDelete, setProductToDelete] = useState(null);
  const [notification, setNotification] = useState("");

  const handleLogout = () => {
    sessionStorage.removeItem("indopack_admin_session");
    localStorage.removeItem("indopack_admin_session");
    setIsAuthenticated(false);
  };

  const handleChangePassword = async (e) => {
    e.preventDefault();
    if (!newPassword || newPassword.length < 6) {
      setPasswordError("Password baru minimal 6 karakter.");
      return;
    }
    if (newPassword !== confirmPassword) {
      setPasswordError("Konfirmasi password tidak cocok.");
      return;
    }

    // Ganti password akun Firebase staf yang sedang masuk (dipakai juga di aplikasi).
    const token = await getAdminIdToken();
    if (!token) {
      setPasswordError("Sesi habis. Keluar lalu masuk lagi.");
      return;
    }
    const res = await fetch("https://identitytoolkit.googleapis.com/v1/accounts:update?key=AIzaSyA5HigEj9SkPh5XFxE133X76Z5y0sWjAD8", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ idToken: token, password: newPassword, returnSecureToken: true }),
    });
    const hasil = await res.json().catch(() => ({}));
    if (!res.ok) {
      setPasswordError(hasil.error?.message === "WEAK_PASSWORD : Password should be at least 6 characters" ? "Password minimal 6 karakter." : "Gagal mengganti password. Keluar lalu masuk lagi, kemudian coba lagi.");
      return;
    }
    try {
      const sess = JSON.parse(sessionStorage.getItem("indopack_admin_session") || "{}");
      const baru = { ...sess, idToken: hasil.idToken, refreshToken: hasil.refreshToken, tokenExpiresAt: Date.now() + 3600 * 1000 };
      sessionStorage.setItem("indopack_admin_session", JSON.stringify(baru));
      localStorage.removeItem("indopack_admin_session");
    } catch (e) {}
    setShowPasswordModal(false);
    setNewPassword("");
    setConfirmPassword("");
    setPasswordError("");
    showToast("Password admin berhasil diperbarui!");
  };

  // Form State untuk Tambah Produk
  const [selectedCupCode, setSelectedCupCode] = useState(cupGudangOptions[0]?.id || "");
  const [productName, setProductName] = useState(cupGudangOptions[0]?.name || "");
  const [productPrice, setProductPrice] = useState(cupGudangOptions[0]?.price || 0);
  const [productMoq, setProductMoq] = useState("MOQ 1.000 pcs");
  const [productTag, setProductTag] = useState("Baru");
  const [productDesc, setProductDesc] = useState("Cup berkualitas tinggi food grade untuk cafe & UMKM.");
  const [selectedLids, setSelectedLids] = useState(cupGudangOptions[0]?.defaultLids || []);
  const [selectedStraws, setSelectedStraws] = useState(["Sedotan Plastik Higienis"]);
  const [photoPreview, setPhotoPreview] = useState("");
  const [photoPreview2, setPhotoPreview2] = useState("");
  const [photoPreview3, setPhotoPreview3] = useState("");
  const [lidPhotoPreview, setLidPhotoPreview] = useState("");
  const [sizeImages, setSizeImages] = useState(() => ({ ...sizePresetImages }));
  const [editingSizeKey, setEditingSizeKey] = useState(cupGudangOptions[0]?.size || "16 oz");
  const sizeFileInputRef = useRef(null);
  const [cupSearchQuery, setCupSearchQuery] = useState("");
  const [cupCategoryFilter, setCupCategoryFilter] = useState("Semua");
  const [activeTab, setActiveTab] = useState("ringkasan");
  const [ordersRefreshKey, setOrdersRefreshKey] = useState(0);
  const [pelangganSubTab, setPelangganSubTab] = useState("PELANGGAN"); // PELANGGAN | LAPORAN
  const [pengaturanSubTab, setPengaturanSubTab] = useState("UMUM"); // UMUM | ETALASE | MITRA | AUDIT
  const [ordersSubTab, setOrdersSubTab] = useState("INVOICE");
  const [stockSubTab, setStockSubTab] = useState("MASTER");
  const [cashSubTab, setCashSubTab] = useState("ARUS_KAS");
  const [settingsSubTab, setSettingsSubTab] = useState("PROFIL");
  const [openWizardTrigger, setOpenWizardTrigger] = useState(0);
  const [showCommandPalette, setShowCommandPalette] = useState(false);
  const [commandQuery, setCommandQuery] = useState("");
  const [isAssistantOpen, setIsAssistantOpen] = useState(false);
  const [auditLogs, setAuditLogs] = useState([]);
  const [userMeta, setUserMeta] = useState(() => {
    try {
      const s = JSON.parse(sessionStorage.getItem("indopack_admin_session") || "{}");
      return { email: s.email || "", role: s.role || "Admin" };
    } catch {
      return { email: "", role: "Admin" };
    }
  });

  const normUserRole = String(userMeta.role || "").trim().toLowerCase();
  const isOwner = normUserRole === "owner" || normUserRole === "super admin" || normUserRole === "superadmin";
  const isOperator = normUserRole === "operator";
  const currentPath = String(location.pathname || "/admin").replace(/\/+$/, "") || "/admin";
  const activeRouteMeta = ROUTE_CONFIG[currentPath] || ROUTE_CONFIG["/admin"];

  useEffect(() => {
    document.documentElement.classList.remove("dark");
    localStorage.setItem("indopack_theme", "light");
  }, []);

  useEffect(() => {
    if (!isAuthenticated) return;
    let active = true;
    (async () => {
      try {
        const s = JSON.parse(sessionStorage.getItem("indopack_admin_session") || "{}");
        const roleInfo = await resolveFirestoreUserRole(s.email, s.idToken);
        if (active && roleInfo?.email) {
          setUserMeta({ email: roleInfo.email, role: roleInfo.role });
          sessionStorage.setItem(
            "indopack_admin_session",
            JSON.stringify({ ...s, email: roleInfo.email, role: roleInfo.role, roleSource: roleInfo.source })
          );
        }
      } catch {
        // ignore
      }
    })();
    return () => {
      active = false;
    };
  }, [isAuthenticated]);

  useEffect(() => {
    if (!isAuthenticated) return undefined;
    return startVpsRealtime();
  }, [isAuthenticated]);

  useEffect(() => {
    const meta = ROUTE_CONFIG[currentPath];
    if (!meta) return;
    if (isOperator && currentPath !== "/produksi" && currentPath !== "/surat-jalan") {
      navigate("/produksi", { replace: true });
      return;
    }
    setActiveTab(meta.tab);
    if (meta.ordersSubTab) setOrdersSubTab(meta.ordersSubTab);
    if (meta.stockSubTab) setStockSubTab(meta.stockSubTab);
    if (meta.cashSubTab) setCashSubTab(meta.cashSubTab);
    if (meta.pelangganSubTab) setPelangganSubTab(meta.pelangganSubTab);
    if (meta.pengaturanSubTab) setPengaturanSubTab(meta.pengaturanSubTab);
    if (meta.settingsSubTab) setSettingsSubTab(meta.settingsSubTab);
  }, [currentPath, isOperator, navigate]);

  useEffect(() => {
    if (activeTab === "pengaturan" && pengaturanSubTab === "AUDIT") {
      fetchStoreApi("/logs").then((res) => {
        if (res?.success) setAuditLogs(res.data || []);
      }).catch(() => {});
    }
  }, [activeTab, pengaturanSubTab]);

  const switchTab = (tabId, explicitPath) => {
    const targetPath =
      explicitPath ||
      (String(tabId || "").startsWith("/") ? tabId : TAB_TO_DEFAULT_PATH[tabId]);
    if (targetPath && ROUTE_CONFIG[targetPath]) {
      if (targetPath !== currentPath) {
        navigate(targetPath);
      } else {
        const meta = ROUTE_CONFIG[targetPath];
        setActiveTab(meta.tab);
      }
      return;
    }
    const map = {
      pesanan: "penjualan",
      jadwal: "produksi",
      cashflow: "keuangan",
      pelanggan: "pelanggan_laporan",
      laporan: "pelanggan_laporan",
      produk: "pengaturan",
      portofolio: "pengaturan",
    };
    const next = map[tabId] || tabId;
    if (tabId === "laporan") setPelangganSubTab("LAPORAN");
    if (tabId === "pelanggan") setPelangganSubTab("PELANGGAN");
    if (tabId === "produk") setPengaturanSubTab("ETALASE");
    if (tabId === "portofolio") setPengaturanSubTab("MITRA");
    setActiveTab(next);
  };
  const [showNewOrderModal, setShowNewOrderModal] = useState(false);

  // State Logo Brand Mitra / Klien (0 dummy bawaan; diisi dari server SSOT)
  const [brands, setBrands] = useState(defaultInitialBrands);

  const [showAddBrandModal, setShowAddBrandModal] = useState(false);
  const [brandToDelete, setBrandToDelete] = useState(null);

  // Form State untuk Tambah Logo Brand Klien
  const [brandName, setBrandName] = useState("");
  const [brandType, setBrandType] = useState("Coffee Shop");
  const [brandCity, setBrandCity] = useState("Jakarta");
  const [brandLogoPreview, setBrandLogoPreview] = useState("");

  const saveBrandsToStorage = (updated) => {
    setBrands(updated);
    try {
      localStorage.setItem(BRANDS_STORAGE_KEY, JSON.stringify(updated));
      window.dispatchEvent(new Event("storage"));
    } catch (e) {
      console.warn("Storage save brands failed:", e);
    }
    // Sinkronkan seluruh list brand ke backend API agar otomatis tayang di HP dan semua pengunjung
    syncAllBrands(updated).catch((err) => {
      console.warn("Backend sync brands error:", err);
    });
  };

  const handleAddBrand = (e) => {
    e.preventDefault();
    const finalName = brandName.trim();
    if (!finalName && !brandLogoPreview) {
      showToast("Silakan masukkan nama brand atau pilih file logo!");
      return;
    }
    const newBrand = {
      id: `b-${Date.now()}`,
      name: finalName || "Mitra Baru",
      type: brandType?.trim() || "Cafe & Beverage",
      city: brandCity?.trim() || "Indonesia",
      logo: brandLogoPreview || "",
      active: true,
    };
    const updated = [newBrand, ...brands];
    saveBrandsToStorage(updated);
    setShowAddBrandModal(false);
    showToast(`Logo brand "${newBrand.name}" berhasil ditambahkan ke web!`);
    setBrandName("");
    setBrandCity("Jakarta");
    setBrandLogoPreview("");
  };

  const toggleBrandActive = (id) => {
    const updated = brands.map((b) => (b.id === id ? { ...b, active: !b.active } : b));
    saveBrandsToStorage(updated);
    showToast("Status tayang logo diperbarui.");
  };

  const handleDeleteBrand = (id) => {
    const updated = brands.filter((b) => b.id !== id);
    saveBrandsToStorage(updated);
    setBrandToDelete(null);
    showToast("Logo brand berhasil dihapus.");
  };

  const compressImage = (file, maxWidth = 350, maxHeight = 350, quality = 0.88) => {
    return new Promise((resolve) => {
      const reader = new FileReader();
      reader.onload = (e) => {
        const img = new Image();
        img.onload = () => {
          let { width, height } = img;
          if (width > height) {
            if (width > maxWidth) {
              height = Math.round((height * maxWidth) / width);
              width = maxWidth;
            }
          } else {
            if (height > maxHeight) {
              width = Math.round((width * maxHeight) / height);
              height = maxHeight;
            }
          }
          const canvas = document.createElement("canvas");
          canvas.width = width;
          canvas.height = height;
          const ctx = canvas.getContext("2d");
          ctx.drawImage(img, 0, 0, width, height);
          try {
            resolve(canvas.toDataURL("image/webp", quality));
          } catch (err) {
            resolve(canvas.toDataURL("image/png"));
          }
        };
        img.onerror = () => resolve(e.target.result);
        img.src = e.target.result;
      };
      reader.onerror = () => resolve("");
      reader.readAsDataURL(file);
    });
  };

  // Pembersih background otomatis & auto-crop agar logo tampil full tanpa bingkai putih
  const cleanAndTrimLogo = (dataUrl) => {
    return new Promise((resolve) => {
      if (!dataUrl) return resolve(dataUrl);
      const img = new Image();
      img.onload = () => {
        try {
          const canvas = document.createElement("canvas");
          const ctx = canvas.getContext("2d");
          canvas.width = img.width;
          canvas.height = img.height;
          ctx.drawImage(img, 0, 0);

          const imgData = ctx.getImageData(0, 0, canvas.width, canvas.height);
          const data = imgData.data;
          let minX = canvas.width, minY = canvas.height, maxX = 0, maxY = 0;
          let hasContent = false;

          for (let y = 0; y < canvas.height; y++) {
            for (let x = 0; x < canvas.width; x++) {
              const idx = (y * canvas.width + x) * 4;
              const r = data[idx];
              const g = data[idx + 1];
              const b = data[idx + 2];
              const a = data[idx + 3];

              // Hapus background putih / abu-abu terang / watermark border
              if (a > 0 && r > 230 && g > 230 && b > 230) {
                data[idx + 3] = 0;
              } else if (a > 20) {
                hasContent = true;
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
                if (y < minY) minY = y;
                if (y > maxY) maxY = y;
              }
            }
          }

          if (hasContent && maxX > minX && maxY > minY) {
            ctx.putImageData(imgData, 0, 0);
            const cropW = maxX - minX + 1;
            const cropH = maxY - minY + 1;
            const cropCanvas = document.createElement("canvas");
            cropCanvas.width = cropW;
            cropCanvas.height = cropH;
            const cropCtx = cropCanvas.getContext("2d");
            cropCtx.drawImage(canvas, minX, minY, cropW, cropH, 0, 0, cropW, cropH);
            resolve(cropCanvas.toDataURL("image/png"));
          } else {
            resolve(dataUrl);
          }
        } catch (e) {
          resolve(dataUrl);
        }
      };
      img.onerror = () => resolve(dataUrl);
      img.src = dataUrl;
    });
  };

  // Foto produk & logo ke Cloudinary. Gagal = tampil pesan, tidak jatuh ke base64 di dokumen Firestore (batas 1 MB).
  const fotoKeCloud = async (file) => {
    showToast("Mengunggah foto...");
    return unggahDataUrl(await compressImage(file, 1200, 1200, 0.8));
  };
  const toastGagalFoto = (err) => showToast(`${err?.message || "Upload foto gagal"}. Cek koneksi lalu coba lagi.`);

  const handleBrandLogoUpload = async (e) => {
    const file = e.target.files?.[0];
    if (file) {
      if (!file.type.startsWith("image/")) {
        showToast("File harus berupa gambar (JPG, PNG, WEBP, SVG)!");
        return;
      }
      try {
        showToast("Mengunggah logo...");
        const compressed = await compressImage(file);
        const cleaned = await cleanAndTrimLogo(compressed);
        setBrandLogoPreview(await unggahDataUrl(cleaned));
        showToast("Logo berhasil dimuat & disesuaikan tanpa bingkai!");
      } catch (err) {
        toastGagalFoto(err);
      }
      e.target.value = "";
    }
  };

  // Simpan perubahan ke LocalStorage dengan proteksi kuota & dispatch event
  const saveToStorage = (updated) => {
    setProducts(updated);
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(updated));
      window.dispatchEvent(new Event("storage"));
    } catch (e) {
      console.warn("Storage save failed, attempting image optimization fallback:", e);
      try {
        const optimized = updated.map((p) => ({
          ...p,
          img: p.img && p.img.length > 250000 ? presetImages.bening : p.img,
        }));
        localStorage.setItem(STORAGE_KEY, JSON.stringify(optimized));
        setProducts(optimized);
        window.dispatchEvent(new Event("storage"));
      } catch (err2) {
        console.error("Storage save fallback also failed:", err2);
      }
    }
    // Sinkronkan seluruh list produk user ke backend Vercel
    syncAllProducts(updated).catch(() => {});
  };

  const showToast = (msg) => {
    setNotification(msg);
    setTimeout(() => setNotification(""), 3500);
  };

  // Saat ganti pilihan cup gudang, otomatis isi pasangan tutup & foto sesuai ukuran yang dipilih (Smart Matching)
  const handleCupChange = (code) => {
    setSelectedCupCode(code);
    const cup = cupGudangOptions.find((c) => c.id === code);
    if (cup) {
      setProductName(cup.name);
      setProductPrice(cup.price);
      setProductMoq(cup.moq);
      setSelectedLids(cup.defaultLids);
      setEditingSizeKey(cup.size);
      const nextPhoto = sizeImages[cup.size] || sizePresetImages[cup.size] || presetImages[cup.preset] || presetImages.bening;
      setPhotoPreview(nextPhoto);
    }
  };

  // Upload Foto Spesifik per Ukuran Cup
  const handleSizePhotoUpload = async (e) => {
    const file = e.target.files?.[0];
    if (file && editingSizeKey) {
      try {
        const compressed = await fotoKeCloud(file);
        setSizeImages((prev) => ({ ...prev, [editingSizeKey]: compressed }));
        const currentCup = cupGudangOptions.find((c) => c.id === selectedCupCode);
        if (currentCup && currentCup.size === editingSizeKey) {
          setPhotoPreview(compressed);
        }
        showToast(`Foto ukuran ${editingSizeKey} berhasil diperbarui!`);
      } catch (err) {
        toastGagalFoto(err);
      }
      e.target.value = "";
    }
  };

  // Upload Foto Auto-Fit
  const handleFileUpload = async (e) => {
    const file = e.target.files?.[0];
    if (file) {
      try {
        const compressed = await fotoKeCloud(file);
        setPhotoPreview(compressed);
        const currentCup = cupGudangOptions.find((c) => c.id === selectedCupCode);
        if (currentCup?.size) {
          setSizeImages((prev) => ({ ...prev, [currentCup.size]: compressed }));
        }
        showToast("Foto berhasil dimuat & otomatis disesuaikan (auto-fit 4:3)!");
      } catch (err) {
        toastGagalFoto(err);
      }
      e.target.value = "";
    }
  };

  const handleFileUpload2 = async (e) => {
    const file = e.target.files?.[0];
    if (file) {
      try {
        const compressed = await fotoKeCloud(file);
        setPhotoPreview2(compressed);
        showToast("Foto 2 berhasil dimuat!");
      } catch (err) {
        toastGagalFoto(err);
      }
      e.target.value = "";
    }
  };

  const handleFileUpload3 = async (e) => {
    const file = e.target.files?.[0];
    if (file) {
      try {
        const compressed = await fotoKeCloud(file);
        setPhotoPreview3(compressed);
        showToast("Foto 3 berhasil dimuat!");
      } catch (err) {
        toastGagalFoto(err);
      }
      e.target.value = "";
    }
  };

  const handleLidUpload = async (e) => {
    const file = e.target.files?.[0];
    if (file) {
      try {
        const compressed = await fotoKeCloud(file);
        setLidPhotoPreview(compressed);
        showToast("Foto tutup berhasil dimuat!");
      } catch (err) {
        toastGagalFoto(err);
      }
      e.target.value = "";
    }
  };

  const toggleLid = (lidName) => {
    setSelectedLids((prev) =>
      prev.includes(lidName) ? prev.filter((l) => l !== lidName) : [...prev, lidName]
    );
  };

  const toggleStraw = (strawName) => {
    setSelectedStraws((prev) =>
      prev.includes(strawName) ? prev.filter((s) => s !== strawName) : [...prev, strawName]
    );
  };

  // Hapus Produk
  const confirmDelete = async () => {
    if (!productToDelete) return;
    const target = productToDelete;
    setProductToDelete(null);
    // Kartu dari master stok app (id STOK-...) dibuat ulang oleh app setiap sinkron, jadi disembunyikan.
    // Untuk menghapusnya permanen, arsipkan/hapus barangnya di app (Stok).
    const dariStok = typeof target.id === "string" && target.id.startsWith("STOK-");
    const updated = dariStok
      ? products.map((p) => (p.id === target.id ? { ...p, active: false, aktif: false } : p))
      : products.filter((p) => p.id !== target.id);
    try {
      const r = dariStok ? await syncAllProducts(updated) : await deleteLiveProduct(target.id);
      if (r && r.success === false) throw new Error(r.error || "gagal");
      saveToStorage(updated);
      showToast(
        dariStok
          ? `"${target.name}" disembunyikan dari toko. Barangnya masih ada di stok app.`
          : `Produk "${target.name}" berhasil dihapus.`
      );
    } catch (e) {
      showToast(`Gagal menghapus "${target.name}": ${e.message || e}. Cek koneksi lalu coba lagi.`);
    }
  };

  // Tambah Produk
  const handleAddProduct = (e) => {
    if (e && e.preventDefault) e.preventDefault();
    const cup = cupGudangOptions.find((c) => c.id === selectedCupCode);
    const primarySize = cup ? cup.size : "16 oz";
    const finalSizeImages = {
      ...sizePresetImages,
      ...sizeImages,
      [primarySize]: photoPreview || sizeImages[primarySize] || sizePresetImages[primarySize] || presetImages.bening,
    };

    const newProd = {
      id: `cup-${Date.now()}`,
      name: productName || (cup ? cup.name : "Cup Minuman Custom"),
      size: primarySize,
      sizes: ["12 oz", "14 oz", "16 oz", "18 oz", "22 oz"],
      material: cup ? cup.material : "PP Bening",
      price: Number(productPrice) || (cup ? cup.price : 750),
      moq: productMoq || "MOQ 1.000 pcs",
      tag: productTag || "Baru",
      desc: productDesc,
      lids: selectedLids.length > 0 ? selectedLids : ["Tanpa Tutup"],
      straws: [],
      img: photoPreview || finalSizeImages[primarySize] || presetImages.bening,
      img2: photoPreview2 || "",
      img3: photoPreview3 || "",
      images: [photoPreview, photoPreview2, photoPreview3].filter(Boolean),
      sizeImages: finalSizeImages,
      lidImg: lidPhotoPreview || "",
      active: true,
      tampilDiEtalase: true,
      tampil_di_etalase: true,
    };

    const updated = [newProd, ...products.filter(p => p.id !== newProd.id)];
    saveToStorage(updated);

    // Sync juga ke backend serverless API Vercel
    try {
      saveLiveProduct(newProd);
    } catch (err) {}

    setShowAddModal(false);
    showToast(`Produk "${newProd.name}" berhasil ditambahkan & langsung tayang di katalog!`);
  };

  const toggleProductActive = (id) => {
    const updated = products.map((p) => {
      if (p.id !== id) return p;
      const nextActive = !(p.active !== false && p.tampilDiEtalase !== false && p.tampil_di_etalase !== false);
      return { ...p, active: nextActive, tampilDiEtalase: nextActive, tampil_di_etalase: nextActive };
    });
    saveToStorage(updated);
    syncAllProducts(updated).catch(() => {});
    showToast("Status tayang produk di Storefront diperbarui.");
  };

  if (!isAuthenticated) {
    return <AdminLogin onLoginSuccess={() => setIsAuthenticated(true)} />;
  }

  return (
    <div className="indopack-admin-shell min-h-screen w-full max-w-full overflow-x-hidden flex flex-col bg-[#F8F9FA] text-[#111827] font-sans">
      {/* Toast Notification */}
      {notification && (
        <div className="fixed top-20 right-6 z-50 bg-[#111827] text-white text-[13px] font-semibold px-4 py-2.5 rounded-full shadow-lg flex items-center gap-2">
          <CheckCircle2 className="w-4 h-4 text-emerald-400 shrink-0" />
          <span>{notification}</span>
        </div>
      )}

      {/* Clean Crisp White Bento TopNavbar (7 Menu Utama + Lainnya Dropdown) */}
      <TopNavbar
        activeTab={activeTab}
        activeRoute={currentPath}
        onSelectTab={switchTab}
        onSelectRoute={(path, id) => switchTab(id, path)}
        onOpenSearch={() => { setCommandQuery(""); setShowCommandPalette(true); }}
        onOpenAssistant={() => setIsAssistantOpen(true)}
        onLogout={handleLogout}
        userEmail={userMeta.email}
        userRole={userMeta.role}
      />

      {/* Command Palette (⌘K) */}
      {showCommandPalette && (
        <div className="fixed inset-0 z-50 bg-[#111827]/40 flex items-start justify-center pt-20 p-4">
          <div className="fixed inset-0" onClick={() => setShowCommandPalette(false)} />
          <div className="relative z-10 bento-card w-full max-w-lg p-4 space-y-3">
            <div className="flex items-center gap-2">
              <input
                autoFocus
                className="bento-input"
                placeholder="Lompat ke modul (Penjualan, Cashflow, Customer, Supplier, Rekening...)"
                value={commandQuery}
                onChange={(e) => setCommandQuery(e.target.value)}
              />
              <button
                type="button"
                onClick={() => setShowCommandPalette(false)}
                className="btn-secondary py-2 px-3 text-xs"
              >
                Esc
              </button>
            </div>
            <div className="divide-y divide-[#E5E7EB] max-h-64 overflow-y-auto">
              {[
                ...NAV_MENUS,
                ...LAINNYA_GROUPS.flatMap((g) =>
                  g.items
                    .filter((item) => !item.ownerOnly || isOwner)
                    .map((item) => ({ id: item.id, path: item.path, label: `${g.group} › ${item.label}` }))
                ),
              ]
                .filter((m) => m.label.toLowerCase().includes(commandQuery.trim().toLowerCase()))
                .map((m) => (
                  <button
                    key={`${m.path || m.id}-${m.label}`}
                    type="button"
                    onClick={() => { switchTab(m.id, m.path); setShowCommandPalette(false); }}
                    className="w-full text-left px-3 py-2.5 text-[13px] font-semibold text-[#111827] hover:bg-[#F3F4F6] focus:bg-[#F3F4F6] dark:text-slate-100 dark:hover:bg-[#1E2536] dark:focus:bg-[#1E2536] dark:hover:text-white rounded-lg cursor-pointer transition-colors"
                  >
                    {m.label}
                  </button>
                ))}
            </div>
          </div>
        </div>
      )}

      {/* Main Content */}
      <main className="flex-1 w-full max-w-[1400px] mx-auto px-4 sm:px-6 py-5 pb-20 space-y-5 min-w-0">
        {/* Frameless Stitch Page Header Strip */}
        <section className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 min-w-0">
          <div className="min-w-0">
            <h1 className="text-[20px] leading-7 tracking-[-0.3px] font-bold text-[#111827] break-words">
              {activeRouteMeta?.title || "ERP PT IndoPack Lestari"}
            </h1>
            <p className="mt-0.5 text-xs text-[#4B5563]">
              {activeRouteMeta?.desc || "Sistem Operasional & Pembukuan PT IndoPack Lestari"}
            </p>
          </div>

          <div className="flex items-center gap-2 flex-wrap shrink-0">
            {activeTab === "gudang" && (
              <div id="gudang-header-actions" className="flex items-center gap-2 flex-wrap" />
            )}
            <Link to="/" className="btn-secondary">
              <ArrowLeft size={14} /> Lihat Storefront
            </Link>

            {activeTab === "pengaturan" && pengaturanSubTab === "ETALASE" ? (
              <button onClick={() => setShowAddModal(true)} className="btn-brand">
                <Plus className="w-4 h-4" /> Tambah Produk Cup
              </button>
            ) : activeTab === "pengaturan" && pengaturanSubTab === "MITRA" ? (
              <button onClick={() => setShowAddBrandModal(true)} className="btn-brand">
                <Plus className="w-4 h-4" /> Tambah Logo Mitra
              </button>
            ) : activeRouteMeta?.showInvoiceCta ? (
              <button onClick={() => setShowNewOrderModal(true)} className="btn-brand">
                <Plus className="w-4 h-4" /> Buat Invoice
              </button>
            ) : null}
          </div>
        </section>

        {activeRouteMeta?.ownerOnly && !isOwner ? (
          <div className="bento-card p-8 text-center space-y-3 border border-[#FECDD3] bg-[#FDF2F4]/50">
            <div className="w-12 h-12 rounded-2xl bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center mx-auto">
              <ShieldCheck size={22} />
            </div>
            <h2 className="text-base font-extrabold text-[#111827]">Akses Dibatasi (Khusus Owner)</h2>
            <p className="text-xs text-[#4B5563] max-w-md mx-auto">
              Halaman <strong>{activeRouteMeta.title}</strong> hanya dapat diakses oleh role <strong>Owner</strong> PT IndoPack Lestari (HTTP 403 Policy).
            </p>
            <button type="button" onClick={() => switchTab("ringkasan", "/admin")} className="btn-secondary text-xs mx-auto">
              Kembali ke Overview
            </button>
          </div>
        ) : (
          <>
        {/* 1. Ringkasan */}
        {activeTab === "ringkasan" && (
          <AdminOverviewTab
            onSwitchTab={switchTab}
            onOpenNewOrder={() => setShowNewOrderModal(true)}
          />
        )}

        {/* 2. Penjualan & Umur Piutang */}
        {activeTab === "penjualan" && (
          <AdminOrdersTab
            userRole={userMeta.role}
            refreshKey={ordersRefreshKey}
            initialSubTab={ordersSubTab}
            standaloneMode={activeRouteMeta?.standalone === "piutang"}
          />
        )}

        {/* 3. Produksi */}
        {activeTab === "produksi" && <AdminScheduleTab userRole={userMeta.role} userEmail={userMeta.email} />}

        {/* 4. Gudang, Master Supplier & Stok Opname */}
        {activeTab === "gudang" && (
          <AdminStockTab
            userRole={userMeta.role}
            initialSubTab={stockSubTab}
            standaloneMode={activeRouteMeta?.standalone === "supplier" || activeRouteMeta?.standalone === "opname"}
            onOpenImportWizard={() => switchTab("pengaturan", "/impor-pembukaan")}
          />
        )}

        {/* 5. Surat Jalan */}
        {activeTab === "surat_jalan" && <AdminSuratJalanTab userRole={userMeta.role} />}

        {/* 6. Cashflow, Gaji & Tutup Buku */}
        {activeTab === "keuangan" && (
          <AdminCashflowTab
            userRole={userMeta.role}
            initialSubTab={cashSubTab}
            standaloneMode={activeRouteMeta?.standalone === "gaji" || activeRouteMeta?.standalone === "tutup-buku"}
            onOpenRekening={() => switchTab("pengaturan", "/rekening")}
            onOpenImportWizard={() => switchTab("pengaturan", "/impor-pembukaan")}
            onOpenInvoice={() => switchTab("penjualan", "/penjualan")}
          />
        )}

        {/* 6B. Master BOM & Kalkulator HPP */}
        {activeTab === "bom_hpp" && <AdminBomManager />}

        {/* 6C. Halaman Mandiri Baru: Persetujuan Owner, Tindak Lanjut & Sisa Sablon */}
        {activeTab === "persetujuan" && <AdminApprovalsTab userRole={userMeta.role} />}
        {activeTab === "tindak_lanjut" && <AdminFollowUpTab onNavigate={(path) => navigate(path)} />}
        {activeTab === "sisa_sablon" && <AdminRemnantTab />}

        {/* 7. Customer, Prospek & Laporan */}
        {activeTab === "pelanggan_laporan" && (
          <div className="space-y-4">
            {!activeRouteMeta?.standalone && (
              <div className="inline-flex items-center gap-1.5 bg-white p-1.5 rounded-full border border-[#E5E7EB]">
                <button
                  type="button"
                  onClick={() => switchTab("customer", "/customer")}
                  className={`px-3.5 py-1.5 rounded-full text-[13px] font-semibold cursor-pointer whitespace-nowrap ${
                    pelangganSubTab === "PELANGGAN" ? "bg-[#8E0E24] text-white" : "text-[#6B7280] hover:text-[#111827]"
                  }`}
                >
                  Master Pelanggan &amp; Harga Khusus
                </button>
                <button
                  type="button"
                  onClick={() => switchTab("laporan", "/laporan")}
                  className={`px-3.5 py-1.5 rounded-full text-[13px] font-semibold cursor-pointer whitespace-nowrap ${
                    pelangganSubTab === "LAPORAN" ? "bg-[#8E0E24] text-white" : "text-[#6B7280] hover:text-[#111827]"
                  }`}
                >
                  Laporan Laba, Margin &amp; Neraca
                </button>
              </div>
            )}
            {activeRouteMeta?.standalone === "prospek" ? (
              <AdminCustomersTab initialProspekMode standaloneMode />
            ) : activeRouteMeta?.standalone === "customer" ? (
              <AdminCustomersTab standaloneMode />
            ) : activeRouteMeta?.standalone === "laporan" || pelangganSubTab === "LAPORAN" ? (
              <AdminReportsTab />
            ) : (
              <AdminCustomersTab />
            )}
          </div>
        )}

        {/* 8. Pengaturan Standalone & Etalase/Logo Mitra */}
        {activeTab === "pengaturan" && (
          <div className="space-y-4">
            {activeRouteMeta?.standalone === "etalase-mitra" && (
              <div className="inline-flex flex-wrap items-center gap-1.5 bg-white p-1.5 rounded-full border border-[#E5E7EB]">
                {[
                  { id: "ETALASE", label: `Etalase Web (${products.length})` },
                  { id: "MITRA", label: `Logo Mitra (${brands.length})` },
                ].map((s) => (
                  <button
                    key={s.id}
                    type="button"
                    onClick={() => setPengaturanSubTab(s.id)}
                    className={`px-3.5 py-1.5 rounded-full text-[13px] font-semibold cursor-pointer whitespace-nowrap ${
                      pengaturanSubTab === s.id ? "bg-[#8E0E24] text-white" : "text-[#6B7280] hover:text-[#111827]"
                    }`}
                  >
                    {s.label}
                  </button>
                ))}
              </div>
            )}

            {pengaturanSubTab === "UMUM" && (
              <AdminSettingsTab
                onOpenPasswordModal={() => setShowPasswordModal(true)}
                productsCount={products.length}
                brandsCount={brands.length}
                openWizardSignal={openWizardTrigger}
                initialSubTab={settingsSubTab}
                standaloneMode={Boolean(activeRouteMeta?.standalone)}
                userRole={userMeta.role}
              />
            )}

            {pengaturanSubTab === "AUDIT" && (
              <div className="bento-card p-5 space-y-4">
                <div>
                  <h3 className="text-base font-extrabold text-[#111827]">Audit Log Aktivitas (Khusus Owner)</h3>
                  <p className="text-xs text-[#6B7280]">Jejak persetujuan tanpa DP, otorisasi pembayaran, kunci periode, dan perubahan data</p>
                </div>
                <div className="overflow-x-auto">
                  <table className="w-full text-left text-[13px]">
                    <thead>
                      <tr className="bg-[#F3F4F6] text-[#6B7280] text-[11px] uppercase tracking-wider">
                        <th className="py-2.5 px-3 rounded-l-xl">Waktu</th>
                        <th className="py-2.5 px-3">Pelaku</th>
                        <th className="py-2.5 px-3">Aksi</th>
                        <th className="py-2.5 px-3 rounded-r-xl">Rincian</th>
                      </tr>
                    </thead>
                    <tbody className="divide-y divide-[#E5E7EB]">
                      {auditLogs.length === 0 ? (
                        <tr><td colSpan={4} className="py-8 text-center text-xs text-[#6B7280]">Belum ada catatan audit log.</td></tr>
                      ) : (
                        auditLogs.slice(0, 80).map((log, idx) => (
                          <tr key={log.id || idx} className="hover:bg-[#F8F9FA]">
                            <td className="py-2.5 px-3 num-mono text-xs text-[#6B7280]">
                              {String(log.timestamp || log.createdAt || "-").slice(0, 19).replace("T", " ")}
                            </td>
                            <td className="py-2.5 px-3 text-xs font-semibold text-[#111827] whitespace-nowrap">{log.user || "Sistem"}</td>
                            <td className="py-2.5 px-3">
                              <span className="px-2.5 py-0.5 rounded-full bg-[#F3F4F6] text-[#111827] text-[11px] font-bold whitespace-nowrap">
                                {log.action || "-"}
                              </span>
                            </td>
                            <td className="py-2.5 px-3 text-xs text-[#111827]">{log.details || log.message || "-"}</td>
                          </tr>
                        ))
                      )}
                    </tbody>
                  </table>
                </div>
              </div>
            )}
          </div>
        )}

        {/* Sub-tab Etalase Web (di dalam Pengaturan) */}
        {activeTab === "pengaturan" && pengaturanSubTab === "ETALASE" && (
          products.length === 0 ? (
            <div className="bento-card p-10 sm:p-14 border-dashed text-center flex flex-col items-center">
              <div className="w-16 h-16 rounded-[16px] bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center mb-4">
                <Package className="w-8 h-8" />
              </div>
              <h3 className="font-bold text-lg text-[#111827]">Belum Ada Produk di Etalase</h3>
              <p className="text-xs sm:text-sm text-[#6B7280] mt-1 max-w-md mb-6">
                Semua data dummy telah dibersihkan. Klik tombol di bawah untuk memasukkan produk cup baru ke etalase online Anda.
              </p>
              <button
                type="button"
                onClick={() => setShowAddModal(true)}
                className="btn-brand px-6 py-3 text-xs sm:text-sm"
              >
                <Plus className="w-4 h-4" /> Tambah Produk Cup Baru
              </button>
            </div>
          ) : (
            <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
              {products.map((p) => {
                const isDisplayed = p.active !== false && p.tampilDiEtalase !== false && p.tampil_di_etalase !== false;
                return (
                <div
                  key={p.id}
                  className={`bento-card overflow-hidden flex flex-col justify-between ${
                    isDisplayed ? "" : "opacity-60 bg-[#F8F9FA]"
                  }`}
                >
                  <div>
                    {/* Photo Preview Auto-fit */}
                    <div className="relative aspect-[4/3] bg-[#F5F6F8] overflow-hidden">
                      <img
                        src={urlKecil(p.img, 600)}
                        alt={p.name}
                        className="w-full h-full object-cover"
                      />
                      {p.tag && (
                        <span className="absolute top-3 left-3 rounded-full bg-[#8E0E24] text-white text-xs font-bold px-3 py-1 shadow">
                          {p.tag}
                        </span>
                      )}
                      <span className="absolute top-3 right-3 rounded-full bg-[#111827]/75 backdrop-blur-sm text-white text-xs font-semibold px-2.5 py-1 whitespace-nowrap">
                        {p.size} · {p.material}
                      </span>
                    </div>

                    {/* Details */}
                    <div className="p-5 sm:p-6">
                      <div className="flex items-baseline justify-between gap-2">
                        <h3 className="font-bold text-lg text-[#111827] leading-snug line-clamp-1">{p.name}</h3>
                      </div>
                      <p className="text-xs text-[#6B7280] mt-1 line-clamp-2">{p.desc}</p>
                      
                      <div className="flex items-center justify-between mt-3 pt-3 border-t border-[#E5E7EB]">
                        <span className="text-xs font-semibold text-[#6B7280] tabular-nums">{p.moq}</span>
                        <span className="text-xs font-bold text-[#8E0E24] bg-[#FDF2F4] border border-[#8E0E24]/20 px-2.5 py-0.5 rounded-full whitespace-nowrap">Katalog Aktif</span>
                      </div>

                      {/* Pasangan Tutup Terhubung */}
                      <div className="mt-3 pt-2">
                        <span className="text-[11px] font-bold text-[#6B7280] uppercase tracking-wider block mb-1.5 flex items-center gap-1">
                          <Layers className="w-3 h-3 text-[#8E0E24]" /> Pasangan Tutup Terpilih:
                        </span>
                        <div className="flex flex-wrap gap-1">
                          {p.lids && p.lids.length > 0 ? (
                            p.lids.map((lid, idx) => (
                              <span
                                key={idx}
                                className="text-[11px] font-semibold px-2 py-0.5 rounded-full bg-[#ECFDF3] text-[#0D8A4E] border border-[#A7F3D0]"
                              >
                                {lid}
                              </span>
                            ))
                          ) : (
                            <span className="text-xs text-[#6B7280] italic">Tanpa tutup</span>
                          )}
                        </div>
                      </div>
                    </div>
                  </div>

                  {/* Action Buttons: Status Toggle & HAPUS PRODUK */}
                  <div className="p-4 sm:px-6 sm:pb-6 pt-0 flex items-center justify-between mt-2">
                    <button
                      type="button"
                      onClick={() => toggleProductActive(p.id)}
                      className={`cursor-pointer inline-flex items-center gap-1 text-xs font-bold px-3 py-1.5 rounded-full border transition-colors whitespace-nowrap ${
                        p.active !== false && p.tampilDiEtalase !== false && p.tampil_di_etalase !== false
                          ? "bg-[#ECFDF3] text-[#0D8A4E] border-[#A7F3D0]"
                          : "bg-[#F3F4F6] text-[#6B7280] border-[#E5E7EB]"
                      }`}
                    >
                      {p.active !== false && p.tampilDiEtalase !== false && p.tampil_di_etalase !== false ? <><Check className="w-3.5 h-3.5" /> Tampil di Web</> : <><X className="w-3.5 h-3.5" /> Disembunyikan</>}
                    </button>

                    {/* Opsi HAPUS PRODUK */}
                    <button
                      type="button"
                      onClick={() => setProductToDelete(p)}
                      className="cursor-pointer text-xs font-bold text-[#8E0E24] hover:text-white hover:bg-[#8E0E24] border border-[#8E0E24]/25 px-3 py-1.5 rounded-full flex items-center gap-1.5 transition-colors whitespace-nowrap"
                      title="Hapus produk ini dari toko"
                    >
                      <Trash2 className="w-3.5 h-3.5" />
                      <span>Hapus</span>
                    </button>
                  </div>
                </div>
                );
              })}
            </div>
          )
        )}

        {/* Sub-tab Logo Brand Mitra (di dalam Pengaturan) */}
        {activeTab === "pengaturan" && pengaturanSubTab === "MITRA" && (
          <div className="space-y-8">
            {/* Header info */}
            <div className="bento-card p-6 sm:p-8">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 mb-6">
                <div>
                  <h3 className="text-xl font-bold text-[#111827]">Logo Brand Mitra &amp; Klien Terpercaya</h3>
                  <p className="text-xs sm:text-sm text-[#6B7280] mt-1">
                    Kelola logo brand cafe dan UMKM yang ditampilkan di deretan logo mitra pada halaman utama (<span className="underline">/#klien</span>).
                  </p>
                </div>
                <div className="flex items-center gap-3">
                  <span className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full bg-[#ECFDF3] text-[#0D8A4E] text-xs font-bold border border-[#A7F3D0] whitespace-nowrap">
                    <CheckCircle2 className="w-3.5 h-3.5" /> {brands.filter((b) => b.active).length} Logo Aktif
                  </span>
                  <button
                    type="button"
                    onClick={() => setShowAddBrandModal(true)}
                    className="btn-brand text-xs"
                  >
                    <Plus className="w-3.5 h-3.5" /> Tambah Logo Klien
                  </button>
                </div>
              </div>

              {/* Grid Logo Brand Mitra */}
              {brands.length === 0 ? (
                <div className="py-12 sm:py-16 text-center flex flex-col items-center bg-[#F8F9FA] rounded-[16px] border border-dashed border-[#E5E7EB]">
                  <div className="w-14 h-14 rounded-full bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center mb-3">
                    <Sparkles className="w-6 h-6" />
                  </div>
                  <h4 className="font-bold text-base text-[#111827]">Belum Ada Logo Mitra Terdaftar</h4>
                  <p className="text-xs text-[#6B7280] mt-1 max-w-sm mb-5">
                    Semua data dummy telah dibersihkan. Unggah logo mitra atau klien cafe Anda sekarang untuk ditampilkan di web.
                  </p>
                  <button
                    type="button"
                    onClick={() => setShowAddBrandModal(true)}
                    className="btn-brand px-5 py-2.5 text-xs"
                  >
                    <Plus className="w-4 h-4" /> Tambah Logo Klien Pertama
                  </button>
                </div>
              ) : (
                <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-4 gap-4 sm:gap-6">
                  {brands.map((b) => (
                    <div
                      key={b.id}
                      className={`bento-card p-5 flex flex-col justify-between transition-all ${
                        b.active ? "" : "opacity-50 bg-[#F8F9FA]"
                      }`}
                    >
                      <div className="flex flex-col items-center text-center">
                        {/* Logo Container - Seamless on Card */}
                        <div className="w-full h-24 sm:h-28 flex items-center justify-center p-2 mb-3">
                          {b.logo ? (
                            <img src={b.logo} alt={b.name} className="max-h-full max-w-full object-contain mix-blend-multiply" />
                          ) : (
                            <div className="w-14 h-14 rounded-full bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center font-bold text-xl">
                              {b.name.charAt(0)}
                            </div>
                          )}
                        </div>
                        <h4 className="font-bold text-sm text-[#111827] line-clamp-1">{b.name}</h4>
                        <p className="text-[11px] text-[#6B7280] mt-0.5">{b.type} · {b.city}</p>
                      </div>

                      <div className="mt-4 pt-3 border-t border-[#E5E7EB] flex items-center justify-between text-xs">
                        <button
                          type="button"
                          onClick={() => toggleBrandActive(b.id)}
                          className={`cursor-pointer inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-[11px] font-bold transition-colors whitespace-nowrap ${
                            b.active
                              ? "bg-[#ECFDF3] text-[#0D8A4E] hover:bg-[#D1FAE5]"
                              : "bg-[#F3F4F6] text-[#6B7280] hover:bg-[#E5E7EB]"
                          }`}
                        >
                          <Check className="w-3 h-3" />
                          <span>{b.active ? "Tayang" : "Sembunyi"}</span>
                        </button>

                        <button
                          type="button"
                          onClick={() => setBrandToDelete(b)}
                          className="cursor-pointer text-[11px] font-bold text-[#8E0E24] hover:text-white hover:bg-[#8E0E24] border border-[#8E0E24]/25 px-2.5 py-1 rounded-full flex items-center gap-1 transition-colors whitespace-nowrap"
                        >
                          <Trash2 className="w-3 h-3" />
                          <span>Hapus</span>
                        </button>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>
        )}
          </>
        )}
      </main>

      {/* MODAL TAMBAH LOGO BRAND KLIEN */}
      {showAddBrandModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[#111827]/50 backdrop-blur-sm animate-fade-in">
          <div className="relative w-full max-w-md bg-white rounded-[16px] border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] p-6 sm:p-8">
            <div className="flex items-center justify-between pb-4 border-b border-[#E5E7EB]">
              <div>
                <h3 className="text-lg font-extrabold text-[#111827]">
                  Tambah Logo Mitra / Klien
                </h3>
                <p className="text-xs text-[#6B7280] mt-0.5">
                  Input logo brand customer yang akan tampil di deretan mitra web.
                </p>
              </div>
              <button
                type="button"
                onClick={() => setShowAddBrandModal(false)}
                className="cursor-pointer p-2 rounded-full hover:bg-[#F3F4F6] text-[#6B7280] hover:text-[#111827] transition-colors"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <form onSubmit={handleAddBrand} className="mt-5 flex flex-col gap-4">
              <div>
                <label className="text-xs font-bold text-[#111827] uppercase tracking-wider block mb-1">
                  Nama Brand Klien *
                </label>
                <input
                  type="text"
                  required
                  value={brandName}
                  onChange={(e) => setBrandName(e.target.value)}
                  placeholder="Contoh: Brand Cafe Nusantara, Kedai Kopi Lokal"
                  className="bento-input"
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="text-xs font-bold text-[#111827] uppercase tracking-wider block mb-1">
                    Jenis Usaha
                  </label>
                  <input
                    type="text"
                    value={brandType}
                    onChange={(e) => setBrandType(e.target.value)}
                    placeholder="Contoh: Coffee Shop"
                    className="bento-input"
                  />
                </div>
                <div>
                  <label className="text-xs font-bold text-[#111827] uppercase tracking-wider block mb-1">
                    Kota Klien
                  </label>
                  <input
                    type="text"
                    value={brandCity}
                    onChange={(e) => setBrandCity(e.target.value)}
                    placeholder="Contoh: Jakarta"
                    className="bento-input"
                  />
                </div>
              </div>

              {/* Upload Logo Preview & Input */}
              <div>
                <label className="text-xs font-bold text-[#111827] uppercase tracking-wider block mb-1.5">
                  Logo Brand Klien
                </label>
                <div className="flex items-center gap-4 p-3 rounded-[16px] bg-[#F8F9FA] border border-[#E5E7EB] mb-2">
                  <div className="w-16 h-16 rounded-xl bg-white border border-[#E5E7EB] flex items-center justify-center p-2 shrink-0 overflow-hidden">
                    {brandLogoPreview ? (
                      <img src={brandLogoPreview} alt="Preview Logo" className="max-h-full max-w-full object-contain" />
                    ) : (
                      <div className="w-10 h-10 rounded-full bg-[#F3F4F6] flex items-center justify-center text-[#6B7280] font-bold text-xs">
                        Logo
                      </div>
                    )}
                  </div>
                  <div className="flex-1 flex flex-col gap-1.5">
                    <button
                      type="button"
                      onClick={() => brandFileInputRef.current?.click()}
                      className="cursor-pointer inline-flex items-center justify-center gap-2 rounded-full border border-[#E5E7EB] hover:border-[#8E0E24] bg-white px-3.5 py-2.5 text-xs font-bold text-[#111827] transition-colors shadow-sm w-full"
                    >
                      <Upload className="w-4 h-4 text-[#8E0E24]" />
                      <span>{brandLogoPreview ? "Ganti File Logo" : "Pilih File Logo (Dari HP / Laptop)"}</span>
                    </button>
                    <input
                      ref={brandFileInputRef}
                      type="file"
                      accept="image/*"
                      onChange={handleBrandLogoUpload}
                      style={{ display: "none" }}
                    />
                    {brandLogoPreview && (
                      <button
                        type="button"
                        onClick={() => setBrandLogoPreview("")}
                        className="text-[11px] text-[#8E0E24] hover:underline font-semibold text-center cursor-pointer"
                      >
                        Hapus Logo Terpilih
                      </button>
                    )}
                  </div>
                </div>
                <div>
                  <input
                    type="text"
                    value={brandLogoPreview.startsWith("data:") ? "" : brandLogoPreview}
                    onChange={(e) => setBrandLogoPreview(e.target.value)}
                    placeholder="Atau tempel Link / URL Gambar Logo (Opsional)"
                    className="bento-input text-xs"
                  />
                </div>
              </div>

              <div className="flex items-center gap-3 pt-3">
                <button
                  type="button"
                  onClick={() => setShowAddBrandModal(false)}
                  className="btn-secondary flex-1 py-2.5 text-xs"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="btn-brand flex-1 py-2.5 text-xs"
                >
                  Simpan &amp; Tayangkan Logo
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* MODAL HAPUS LOGO BRAND */}
      {brandToDelete && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[#111827]/50 backdrop-blur-sm animate-fade-in">
          <div className="relative w-full max-w-sm bg-white rounded-[16px] border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] p-6 text-center flex flex-col items-center">
            <div className="w-12 h-12 rounded-[16px] bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center mb-3">
              <AlertTriangle className="w-6 h-6" />
            </div>
            <h3 className="text-lg font-extrabold text-[#111827] mb-1">Hapus Logo Mitra?</h3>
            <p className="text-[#6B7280] text-xs mb-5">
              Logo brand <span className="font-bold text-[#111827]">"{brandToDelete.name}"</span> akan dihapus dari deretan mitra web.
            </p>
            <div className="flex items-center gap-3 w-full">
              <button
                type="button"
                onClick={() => setBrandToDelete(null)}
                className="btn-secondary flex-1 py-2.5 text-xs"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={() => handleDeleteBrand(brandToDelete.id)}
                className="btn-brand flex-1 py-2.5 text-xs"
              >
                Ya, Hapus
              </button>
            </div>
          </div>
        </div>
      )}

      {/* MODAL HAPUS PRODUK */}
      {productToDelete && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[#111827]/50 backdrop-blur-sm animate-fade-in">
          <div className="relative w-full max-w-md bg-white rounded-[16px] border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] p-6 sm:p-8 text-center flex flex-col items-center">
            <div className="w-14 h-14 rounded-[16px] bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center mb-4">
              <AlertTriangle className="w-8 h-8" />
            </div>
            <h3 className="text-xl font-extrabold text-[#111827] mb-2">Hapus Produk dari Toko?</h3>
            <p className="text-[#6B7280] text-sm mb-6 leading-relaxed">
              Produk <span className="font-bold text-[#111827]">"{productToDelete.name}"</span> akan dihapus dari etalase toko online pembeli.
            </p>
            <div className="flex items-center gap-3 w-full">
              <button
                type="button"
                onClick={() => setProductToDelete(null)}
                className="btn-secondary flex-1 py-3 text-sm"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={confirmDelete}
                className="btn-brand flex-1 py-3 text-sm"
              >
                <Trash2 className="w-4 h-4" /> Ya, Hapus
              </button>
            </div>
          </div>
        </div>
      )}

      {/* SLIDE-OVER DRAWER BUAT INVOICE TUNGGAL (LAYAR #07 / #11) */}
      <CreateInvoiceDrawer
        open={showNewOrderModal}
        initialProducts={products}
        onClose={() => setShowNewOrderModal(false)}
        onCreated={(_inv, isDraft, meta) => {
          setOrdersRefreshKey((k) => k + 1);
          if (meta?.dpWarning) {
            showToast(meta.dpWarning, "error");
          } else {
            showToast(isDraft ? "Draft invoice berhasil disimpan." : "Invoice berhasil dibuat!");
          }
          switchTab("penjualan");
        }}
      />

      {/* SLIDE-OVER DRAWER ASISTEN ADMIN AI (LAYAR #42) */}
      <AdminAssistantDrawer
        isOpen={isAssistantOpen}
        onClose={() => setIsAssistantOpen(false)}
        userRole={userMeta.role}
        userEmail={userMeta.email || ""}
        onNavigateTab={switchTab}
        orders={[]}
        stockItems={products}
      />

      {/* MODAL TAMBAH PRODUK (DENGAN SMART MATCHING & AUTO-FIT) */}
      {showAddModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[#111827]/50 backdrop-blur-sm overflow-y-auto">
          <div className="relative w-full max-w-2xl bg-white rounded-[16px] border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] p-6 sm:p-8 my-8 max-h-[92vh] overflow-y-auto">
            <div className="flex items-center justify-between pb-4 border-b border-[#E5E7EB]">
              <div>
                <h3 className="text-xl sm:text-2xl font-bold text-[#111827]">Tambah Produk Cup Baru</h3>
                <p className="text-xs text-[#6B7280] mt-0.5">Otomatis sinkron dengan pasangan tutup &amp; foto auto-fit</p>
              </div>
              <button
                type="button"
                onClick={() => setShowAddModal(false)}
                className="cursor-pointer p-2 rounded-full hover:bg-[#F3F4F6] text-[#6B7280] hover:text-[#111827]"
                aria-label="Tutup"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <form onSubmit={handleAddProduct} className="mt-6 flex flex-col gap-6">
              {/* 1. Pilih Cup dari Gudang (Mendukung Puluhan SKU dengan Filter & Search) */}
              <div>
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 mb-2">
                  <label className="text-xs font-bold text-[#111827] uppercase tracking-wider block">
                    1. Pilih Jenis Cup dari Gudang
                  </label>
                  <span className="text-[11px] font-semibold text-[#6B7280] tabular-nums">
                    {cupGudangOptions.length} SKU Master Tersedia
                  </span>
                </div>

                {cupGudangOptions.length === 0 ? (
                  <div className="p-4 rounded-[16px] border border-dashed border-[#D1D5DB] bg-[#F9FAFB] text-center text-xs text-[#6B7280]">
                    Katalog master cup kosong. Anda dapat langsung menginput nama cup, ukuran, dan harga secara mandiri di bawah ini.
                  </div>
                ) : (
                  <>
                    {/* Filter Kategori & Search Bar */}
                    <div className="flex flex-col gap-2 mb-3">
                      <div className="flex items-center gap-1.5 overflow-x-auto pb-1 text-xs">
                        {["Semua", "PP Bening", "PP Dof", "PET", "Paper Cup", "Injeksi"].map((kat) => (
                          <button
                            key={kat}
                            type="button"
                            onClick={() => setCupCategoryFilter(kat)}
                            className={`px-3 py-1.5 rounded-full font-bold whitespace-nowrap transition-colors cursor-pointer ${
                              cupCategoryFilter === kat
                                ? "bg-[#8E0E24] text-white shadow-sm"
                                : "bg-[#F3F4F6] text-[#6B7280] hover:bg-[#E5E7EB]"
                            }`}
                          >
                            {kat}
                          </button>
                        ))}
                      </div>
                      <input
                        type="text"
                        value={cupSearchQuery}
                        onChange={(e) => setCupSearchQuery(e.target.value)}
                        placeholder="Cari nama cup, ukuran (mis. 16oz, oval, pet)..."
                        className="bento-input text-xs"
                      />
                    </div>

                    {/* Grid Cup dengan Scrollable Container untuk Skalabilitas */}
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-2 max-h-56 overflow-y-auto pr-1">
                      {cupGudangOptions
                        .filter((cup) => {
                          if (cupCategoryFilter !== "Semua" && cup.category !== cupCategoryFilter) return false;
                          if (cupSearchQuery) {
                            const q = cupSearchQuery.toLowerCase();
                            return (
                              cup.name.toLowerCase().includes(q) ||
                              cup.size.toLowerCase().includes(q) ||
                              cup.material.toLowerCase().includes(q)
                            );
                          }
                          return true;
                        })
                        .map((cup) => (
                          <button
                            key={cup.id}
                            type="button"
                            onClick={() => handleCupChange(cup.id)}
                            className={`cursor-pointer p-3 rounded-[16px] border text-left flex items-start justify-between transition-all ${
                              selectedCupCode === cup.id
                                ? "border-[#8E0E24] bg-[#FDF2F4] ring-2 ring-[#8E0E24]/20"
                                : "border-[#E5E7EB] bg-white hover:border-[#D1D5DB]"
                            }`}
                          >
                            <div>
                              <p className="font-bold text-xs text-[#111827] leading-tight">{cup.name}</p>
                              <p className="text-[11px] text-[#6B7280] mt-0.5">
                                {cup.size} · {cup.material} · {cup.moq}
                              </p>
                            </div>
                            {selectedCupCode === cup.id && (
                              <Check className="w-4 h-4 text-[#8E0E24] shrink-0 mt-0.5" />
                            )}
                          </button>
                        ))}
                    </div>
                  </>
                )}
              </div>

              {/* 2. Upload / Preview Foto Produk (2-3 Foto) & Foto Tutup Cup */}
              <div>
                <div className="flex items-center justify-between mb-2">
                  <label className="text-xs font-bold text-[#111827] uppercase tracking-wider block">
                    2. Foto Produk (Mendukung 2-3 Foto) &amp; Foto Tutup Cup
                  </label>
                  <span className="text-[11px] font-semibold text-[#6B7280]">Auto-Fit 4:3 Sesuai Template</span>
                </div>

                <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 p-4 rounded-[16px] border border-[#E5E7EB] bg-[#F8F9FA]">
                  {/* Slot 1: Foto Utama */}
                  <div className="flex flex-col gap-2">
                    <span className="text-[11px] font-bold text-[#111827]">Foto 1 (Utama) *</span>
                    <div 
                      onClick={() => productFileInputRef.current?.click()}
                      className="relative aspect-[4/3] w-full rounded-xl overflow-hidden bg-white border-2 border-dashed border-[#8E0E24]/40 hover:border-[#8E0E24] cursor-pointer group"
                    >
                      <img src={photoPreview} alt="Foto 1" className="w-full h-full object-cover" />
                      <div className="absolute inset-0 bg-black/30 opacity-0 group-hover:opacity-100 flex items-center justify-center transition-opacity">
                        <span className="text-[10px] font-bold text-white bg-black/60 px-2 py-1 rounded">Ganti</span>
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => productFileInputRef.current?.click()}
                      className="cursor-pointer text-[11px] font-bold text-[#8E0E24] border border-[#8E0E24]/25 bg-white hover:bg-[#FDF2F4] py-1.5 px-2 rounded-lg text-center"
                    >
                      Upload Foto 1
                    </button>
                    <input
                      ref={productFileInputRef}
                      type="file"
                      accept="image/*"
                      onChange={handleFileUpload}
                      style={{ display: "none" }}
                    />
                  </div>

                  {/* Slot 2: Foto 2 */}
                  <div className="flex flex-col gap-2">
                    <span className="text-[11px] font-bold text-[#111827]">Foto 2 (Opsional)</span>
                    <div 
                      onClick={() => productFile2Ref.current?.click()}
                      className="relative aspect-[4/3] w-full rounded-xl overflow-hidden bg-white border-2 border-dashed border-[#E5E7EB] hover:border-[#8E0E24]/60 cursor-pointer group flex items-center justify-center"
                    >
                      {photoPreview2 ? (
                        <>
                          <img src={photoPreview2} alt="Foto 2" className="w-full h-full object-cover" />
                          <div className="absolute inset-0 bg-black/30 opacity-0 group-hover:opacity-100 flex items-center justify-center transition-opacity">
                            <span className="text-[10px] font-bold text-white bg-black/60 px-2 py-1 rounded">Ganti</span>
                          </div>
                        </>
                      ) : (
                        <div className="text-center p-2 text-[#6B7280]">
                          <Plus className="w-5 h-5 mx-auto mb-1 text-[#6B7280]" />
                          <span className="text-[10px] block">Tambah Foto 2</span>
                        </div>
                      )}
                    </div>
                    <button
                      type="button"
                      onClick={() => productFile2Ref.current?.click()}
                      className="cursor-pointer text-[11px] font-bold text-[#111827] border border-[#E5E7EB] bg-white hover:bg-[#F3F4F6] py-1.5 px-2 rounded-lg text-center"
                    >
                      {photoPreview2 ? "Ganti Foto 2" : "Upload Foto 2"}
                    </button>
                    <input
                      ref={productFile2Ref}
                      type="file"
                      accept="image/*"
                      onChange={handleFileUpload2}
                      style={{ display: "none" }}
                    />
                  </div>

                  {/* Slot 3: Foto 3 */}
                  <div className="flex flex-col gap-2">
                    <span className="text-[11px] font-bold text-[#111827]">Foto 3 (Opsional)</span>
                    <div 
                      onClick={() => productFile3Ref.current?.click()}
                      className="relative aspect-[4/3] w-full rounded-xl overflow-hidden bg-white border-2 border-dashed border-[#E5E7EB] hover:border-[#8E0E24]/60 cursor-pointer group flex items-center justify-center"
                    >
                      {photoPreview3 ? (
                        <>
                          <img src={photoPreview3} alt="Foto 3" className="w-full h-full object-cover" />
                          <div className="absolute inset-0 bg-black/30 opacity-0 group-hover:opacity-100 flex items-center justify-center transition-opacity">
                            <span className="text-[10px] font-bold text-white bg-black/60 px-2 py-1 rounded">Ganti</span>
                          </div>
                        </>
                      ) : (
                        <div className="text-center p-2 text-[#6B7280]">
                          <Plus className="w-5 h-5 mx-auto mb-1 text-[#6B7280]" />
                          <span className="text-[10px] block">Tambah Foto 3</span>
                        </div>
                      )}
                    </div>
                    <button
                      type="button"
                      onClick={() => productFile3Ref.current?.click()}
                      className="cursor-pointer text-[11px] font-bold text-[#111827] border border-[#E5E7EB] bg-white hover:bg-[#F3F4F6] py-1.5 px-2 rounded-lg text-center"
                    >
                      {photoPreview3 ? "Ganti Foto 3" : "Upload Foto 3"}
                    </button>
                    <input
                      ref={productFile3Ref}
                      type="file"
                      accept="image/*"
                      onChange={handleFileUpload3}
                      style={{ display: "none" }}
                    />
                  </div>

                  {/* Slot 4: Foto Tutup Cup (Lid) */}
                  <div className="flex flex-col gap-2">
                    <span className="text-[11px] font-bold text-[#8E0E24]">Foto Tutup Cup *</span>
                    <div 
                      onClick={() => lidFileInputRef.current?.click()}
                      className="relative aspect-[4/3] w-full rounded-xl overflow-hidden bg-white border-2 border-dashed border-[#0D8A4E]/40 hover:border-[#0D8A4E] cursor-pointer group flex items-center justify-center"
                    >
                      {lidPhotoPreview ? (
                        <>
                          <img src={lidPhotoPreview} alt="Foto Tutup" className="w-full h-full object-cover" />
                          <div className="absolute inset-0 bg-black/30 opacity-0 group-hover:opacity-100 flex items-center justify-center transition-opacity">
                            <span className="text-[10px] font-bold text-white bg-black/60 px-2 py-1 rounded">Ganti</span>
                          </div>
                        </>
                      ) : (
                        <div className="text-center p-2 text-[#0D8A4E] w-full h-full relative flex items-center justify-center">
                          <img src="/assets/lid_flat.jpeg" alt="Preset Tutup" className="w-full h-full object-cover absolute inset-0 opacity-80" />
                          <div className="relative z-10 bg-white/80 backdrop-blur-xs px-2 py-1 rounded-md text-[10px] font-bold">
                            Default Datar
                          </div>
                        </div>
                      )}
                    </div>
                    <button
                      type="button"
                      onClick={() => lidFileInputRef.current?.click()}
                      className="cursor-pointer text-[11px] font-bold text-[#0D8A4E] border border-[#A7F3D0] bg-[#ECFDF3] hover:bg-[#D1FAE5] py-1.5 px-2 rounded-lg text-center"
                    >
                      {lidPhotoPreview ? "Ganti Foto Tutup" : "Upload Foto Tutup"}
                    </button>
                    <input
                      ref={lidFileInputRef}
                      type="file"
                      accept="image/*"
                      onChange={handleLidUpload}
                      style={{ display: "none" }}
                    />
                  </div>
                </div>

                {/* Slot Foto Spesifik per Ukuran Cup (12 oz - 22 oz) */}
                <div className="mt-3 p-3.5 rounded-[16px] border border-[#E5E7EB] bg-white">
                  <div className="flex flex-wrap items-center justify-between gap-2 mb-2.5">
                    <span className="text-[11px] font-bold text-[#111827] uppercase tracking-wider">
                      Foto per Ukuran Cup (Otomatis Tampil Saat Customer Ganti Ukuran)
                    </span>
                    <span className="text-[10px] font-semibold text-[#8E0E24] bg-[#FDF2F4] px-2 py-0.5 rounded-full border border-[#8E0E24]/20 whitespace-nowrap">
                      Klik Ukuran untuk Ganti Foto
                    </span>
                  </div>
                  <div className="grid grid-cols-5 gap-2">
                    {["12 oz", "14 oz", "16 oz", "18 oz", "22 oz"].map((sz) => {
                      const isCurrentSize = editingSizeKey === sz;
                      const szImg = sizeImages[sz] || sizePresetImages[sz];
                      return (
                        <div
                          key={sz}
                          onClick={() => {
                            setEditingSizeKey(sz);
                            setPhotoPreview(szImg);
                          }}
                          className={`cursor-pointer rounded-xl border p-1.5 flex flex-col items-center gap-1 transition-all ${
                            isCurrentSize
                              ? "border-[#8E0E24] bg-[#FDF2F4] ring-1 ring-[#8E0E24]/30"
                              : "border-[#E5E7EB] hover:border-[#8E0E24]/40"
                          }`}
                        >
                          <div className="relative aspect-[4/3] w-full rounded-lg overflow-hidden bg-[#F5F6F8]">
                            <img src={szImg} alt={`Ukuran ${sz}`} className="w-full h-full object-cover" />
                            <span className="absolute top-1 left-1 bg-[#111827]/75 text-white text-[9px] font-bold px-1.5 py-0.5 rounded">
                              {sz}
                            </span>
                          </div>
                          <button
                            type="button"
                            onClick={(e) => {
                              e.stopPropagation();
                              setEditingSizeKey(sz);
                              sizeFileInputRef.current?.click();
                            }}
                            className="cursor-pointer w-full text-[10px] font-bold text-[#8E0E24] hover:underline text-center py-0.5"
                          >
                            Ganti {sz}
                          </button>
                        </div>
                      );
                    })}
                  </div>
                  <input
                    ref={sizeFileInputRef}
                    type="file"
                    accept="image/*"
                    onChange={handleSizePhotoUpload}
                    style={{ display: "none" }}
                  />
                </div>
              </div>

              {/* 3. Smart Matching: Pasangan Tutup Otomatis */}
              <div>
                <div className="flex items-center justify-between mb-2">
                  <label className="text-xs font-bold text-[#111827] uppercase tracking-wider flex items-center gap-1.5">
                    <Sparkles className="w-3.5 h-3.5 text-[#8E0E24]" />
                    3. Setup Pasangan Tutup yang Cocok
                  </label>
                  <span className="text-[11px] font-semibold text-[#0D8A4E] bg-[#ECFDF3] px-2 py-0.5 rounded-full border border-[#A7F3D0] whitespace-nowrap">
                    Smart Match 95mm
                  </span>
                </div>
                <p className="text-xs text-[#6B7280] mb-3">
                  Pilih tutup yang ingin di-bundling/dijual bareng cup ini. Pembeli bisa memilih di web toko:
                </p>
                <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
                  {availableLids.map((lid) => {
                    const isSelected = selectedLids.includes(lid.name);
                    return (
                      <button
                        key={lid.id}
                        type="button"
                        onClick={() => toggleLid(lid.name)}
                        className={`cursor-pointer p-3 rounded-[16px] border text-left transition-all ${
                          isSelected
                            ? "border-[#0D8A4E] bg-[#ECFDF3] ring-1 ring-[#0D8A4E]/30"
                            : "border-[#E5E7EB] bg-white hover:border-[#D1D5DB] text-[#6B7280]"
                        }`}
                      >
                        <div className="flex items-center justify-between">
                          <span className="text-[10px] font-bold text-[#6B7280]">{lid.tag}</span>
                          {isSelected && <Check className="w-3.5 h-3.5 text-[#0D8A4E]" />}
                        </div>
                        <p className="text-xs font-bold text-[#111827] mt-1 leading-snug">{lid.name}</p>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* 5. Detail Harga, Tag & Deskripsi */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div>
                  <label className="text-xs font-bold text-[#111827] uppercase tracking-wider block mb-1.5">
                    Harga Jual per Pcs (Rp)
                  </label>
                  <input
                    type="number"
                    value={productPrice}
                    onChange={(e) => setProductPrice(e.target.value)}
                    className="bento-input tabular-nums text-sm font-semibold"
                  />
                </div>
                <div>
                  <label className="text-xs font-bold text-[#111827] uppercase tracking-wider block mb-1.5">
                    Minimal Order (MOQ)
                  </label>
                  <input
                    type="text"
                    value={productMoq}
                    onChange={(e) => setProductMoq(e.target.value)}
                    className="bento-input text-sm font-semibold"
                  />
                </div>
              </div>

              {/* Submit Buttons */}
              <div className="pt-4 border-t border-[#E5E7EB] flex items-center justify-end gap-3">
                <button
                  type="button"
                  onClick={() => setShowAddModal(false)}
                  className="btn-secondary px-5 py-2.5 text-sm"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="btn-brand px-7 py-2.5 text-sm"
                >
                  Simpan &amp; Tayangkan di Toko
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* MODAL GANTI PASSWORD ADMIN */}
      {showPasswordModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[#111827]/50 backdrop-blur-sm animate-fade-in">
          <div className="relative w-full max-w-md bg-white rounded-[16px] border border-[#E5E7EB] shadow-[0_8px_24px_rgba(17,24,39,0.08)] p-6 sm:p-8">
            <div className="flex items-center justify-between pb-4 border-b border-[#E5E7EB]">
              <div className="flex items-center gap-2.5">
                <div className="p-2 rounded-xl bg-[#FDF2F4] text-[#8E0E24]">
                  <KeyRound className="w-5 h-5" />
                </div>
                <h3 className="text-lg font-bold text-[#111827]">Ubah Password Admin</h3>
              </div>
              <button
                type="button"
                onClick={() => setShowPasswordModal(false)}
                className="cursor-pointer text-[#6B7280] hover:text-[#111827] p-1"
                aria-label="Tutup"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {passwordError && (
              <div className="mt-4 p-3 rounded-xl bg-[#FDF2F4] border border-[#8E0E24]/25 text-[#8E0E24] text-xs font-medium">
                {passwordError}
              </div>
            )}

            <form onSubmit={handleChangePassword} className="mt-4 space-y-4">
              <div>
                <label className="block text-xs font-bold text-[#111827] uppercase tracking-wider mb-1.5">
                  Password Baru
                </label>
                <input
                  type="password"
                  required
                  value={newPassword}
                  onChange={(e) => setNewPassword(e.target.value)}
                  placeholder="Minimal 6 karakter"
                  className="bento-input text-sm"
                />
              </div>

              <div>
                <label className="block text-xs font-bold text-[#111827] uppercase tracking-wider mb-1.5">
                  Konfirmasi Password Baru
                </label>
                <input
                  type="password"
                  required
                  value={confirmPassword}
                  onChange={(e) => setConfirmPassword(e.target.value)}
                  placeholder="Ulangi password baru"
                  className="bento-input text-sm"
                />
              </div>

              <div className="pt-3 flex items-center justify-end gap-2.5">
                <button
                  type="button"
                  onClick={() => setShowPasswordModal(false)}
                  className="btn-secondary px-4 py-2 text-xs"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="btn-brand px-5 py-2 text-xs"
                >
                  Simpan Password
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}
