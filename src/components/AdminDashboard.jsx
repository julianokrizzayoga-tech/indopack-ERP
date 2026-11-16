import { unggahDataUrl, urlKecil } from "../utils/gambar";
import { useState, useEffect, useRef } from "react";
import { Link } from "react-router-dom";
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
} from "lucide-react";
import AdminLogin from "./AdminLogin";
import AdminOverviewTab from "./admin/AdminOverviewTab";
import AdminOrdersTab from "./admin/AdminOrdersTab";
import AdminScheduleTab from "./admin/AdminScheduleTab";
import AdminStockTab from "./admin/AdminStockTab";
import { getLiveProducts, saveLiveProduct, syncAllProducts, getLiveBrands, syncAllBrands, saveLiveBrand, deleteLiveProduct, getAdminIdToken } from "../utils/api";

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

// Database barang cup gudang IndoPack (Katalog Multi-SKU Puluhan Cup)
const cupGudangOptions = [
  // PP Oval Bening
  { id: "CUP-12-PP-OVAL", name: "Cup PP 12oz Oval Kopi", size: "12 oz", material: "PP Bening", price: 650, moq: "MOQ 1.000 pcs", defaultLids: ["Flat Lid 95mm", "Dome Lid 95mm"], preset: "bening", category: "PP Bening" },
  { id: "CUP-14-PP-OVAL", name: "Cup PP 14oz Oval Sedang", size: "14 oz", material: "PP Bening", price: 700, moq: "MOQ 1.000 pcs", defaultLids: ["Flat Lid 95mm", "Dome Lid 95mm"], preset: "bening", category: "PP Bening" },
  { id: "CUP-16-PP-OVAL", name: "Cup PP 16oz Oval Terlaris", size: "16 oz", material: "PP Bening", price: 750, moq: "MOQ 1.000 pcs", defaultLids: ["Dome Lid 95mm", "Flat Lid 95mm"], preset: "bening", category: "PP Bening" },
  { id: "CUP-18-PP-OVAL", name: "Cup PP 18oz Oval Medium-Large", size: "18 oz", material: "PP Bening", price: 800, moq: "MOQ 1.000 pcs", defaultLids: ["Dome Lid 95mm", "Flat Lid 95mm"], preset: "bening", category: "PP Bening" },
  { id: "CUP-22-PP-OVAL", name: "Cup PP 22oz Oval Jumbo", size: "22 oz", material: "PP Bening", price: 880, moq: "MOQ 1.000 pcs", defaultLids: ["Dome Lid 95mm", "Flat Lid 95mm"], preset: "bening", category: "PP Bening" },

  // PP Datar Bening
  { id: "CUP-12-PP-FLAT", name: "Cup PP 12oz Datar Standar", size: "12 oz", material: "PP Bening", price: 620, moq: "MOQ 1.000 pcs", defaultLids: ["Flat Lid 95mm"], preset: "bening", category: "PP Bening" },
  { id: "CUP-14-PP-FLAT", name: "Cup PP 14oz Datar Standar", size: "14 oz", material: "PP Bening", price: 670, moq: "MOQ 1.000 pcs", defaultLids: ["Flat Lid 95mm"], preset: "bening", category: "PP Bening" },
  { id: "CUP-16-PP-FLAT", name: "Cup PP 16oz Datar Cafe", size: "16 oz", material: "PP Bening", price: 720, moq: "MOQ 1.000 pcs", defaultLids: ["Flat Lid 95mm", "Dome Lid 95mm"], preset: "bening", category: "PP Bening" },

  // PP Dof Frosted Matte
  { id: "CUP-16-DOF", name: "Cup PP Dof 16oz Matte Frosted", size: "16 oz", material: "PP Dof", price: 850, moq: "MOQ 500 pcs", defaultLids: ["Dome Lid 95mm", "Flat Lid 95mm", "Strawless Lid 95mm"], preset: "dof", category: "PP Dof" },
  { id: "CUP-22-DOF", name: "Cup PP Dof 22oz Matte Frosted", size: "22 oz", material: "PP Dof", price: 950, moq: "MOQ 500 pcs", defaultLids: ["Dome Lid 95mm", "Flat Lid 95mm", "Strawless Lid 95mm"], preset: "dof", category: "PP Dof" },

  // PET Kristal
  { id: "CUP-12-PET", name: "Cup PET 12oz Bening Kristal", size: "12 oz", material: "PET Kristal", price: 850, moq: "MOQ 1.000 pcs", defaultLids: ["Flat Lid 95mm", "Strawless Lid 95mm"], preset: "bening", category: "PET" },
  { id: "CUP-16-PET", name: "Cup PET 16oz Bening Kristal", size: "16 oz", material: "PET Kristal", price: 950, moq: "MOQ 1.000 pcs", defaultLids: ["Flat Lid 95mm", "Strawless Lid 95mm"], preset: "bening", category: "PET" },
  { id: "CUP-22-PET", name: "Cup PET 22oz Jumbo Cold Cup", size: "22 oz", material: "PET Kristal", price: 1050, moq: "MOQ 1.000 pcs", defaultLids: ["Flat Lid 95mm", "Strawless Lid 95mm"], preset: "bening", category: "PET" },

  // Paper Cup Hot / Cold
  { id: "CUP-08-PAPER", name: "Paper Cup 8oz Hot Coffee", size: "8 oz", material: "Paper Cup", price: 700, moq: "MOQ 1.000 pcs", defaultLids: ["Strawless Lid 95mm"], preset: "paper", category: "Paper Cup" },
  { id: "CUP-12-PAPER", name: "Paper Cup 12oz Hot/Cold", size: "12 oz", material: "Paper Cup", price: 850, moq: "MOQ 1.000 pcs", defaultLids: ["Flat Lid 95mm", "Strawless Lid 95mm"], preset: "paper", category: "Paper Cup" },
  { id: "CUP-16-PAPER", name: "Paper Cup 16oz Double Wall", size: "16 oz", material: "Paper Cup", price: 980, moq: "MOQ 1.000 pcs", defaultLids: ["Strawless Lid 95mm"], preset: "paper", category: "Paper Cup" },

  // Cup Injeksi Tebal
  { id: "CUP-500-INJEKSI", name: "Cup Injeksi 500ml Tebal Hard Cup", size: "16 oz", material: "Injeksi Hard Cup", price: 1350, moq: "MOQ 500 pcs", defaultLids: ["Flat Lid 95mm"], preset: "dof", category: "Injeksi" },
  { id: "CUP-700-INJEKSI", name: "Cup Injeksi 700ml Tebal Hard Cup", size: "22 oz", material: "Injeksi Hard Cup", price: 1550, moq: "MOQ 500 pcs", defaultLids: ["Flat Lid 95mm"], preset: "dof", category: "Injeksi" },
];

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

// Produk resmi awal IndoPack (otomatis tersinkron ke Cloud Firestore, Web, & Flutter App)
export const defaultInitialProducts = [
  {
    id: "CUP-16-PP-OVAL",
    kodeBarang: "CUP-16-PP-OVAL",
    name: "Cup PP 16oz Oval Terlaris",
    nama: "Cup PP 16oz Oval Terlaris",
    size: "16 oz",
    ukuran: "16 oz",
    sizes: ["8 oz", "12 oz", "14 oz", "16 oz", "18 oz", "22 oz"],
    material: "PP Bening",
    materials: ["PP Bening", "PP Dof", "PET Kristal", "Paper Cup"],
    price: 750,
    harga: 750,
    moq: "MOQ 1.000 pcs",
    tag: "Baru",
    desc: "Cup berkualitas tinggi food grade untuk cafe & UMKM.",
    lids: ["Dome Lid 95mm (Cembung)", "Flat Lid 95mm (Datar)", "Strawless Lid (Kopi Panas/Cold Foam)"],
    straws: ["Sedotan Plastik Higienis", "Sedotan Kertas Eco-Friendly"],
    img: "/assets/cup_16oz.jpeg",
    fotoUrl: "/assets/cup_16oz.jpeg",
    img2: "/assets/cup2.jpeg",
    fotoUrl2: "/assets/cup2.jpeg",
    img3: "/assets/cup3.jpeg",
    fotoUrl3: "/assets/cup3.jpeg",
    images: ["/assets/cup_16oz.jpeg", "/assets/cup2.jpeg", "/assets/cup3.jpeg"],
    sizeImages: { ...sizePresetImages },
    lidImg: "",
    lidFotoUrl: "",
    active: true,
    aktif: true,
  },
];

const BRANDS_STORAGE_KEY = "indopack_custom_brands";

export const defaultInitialBrands = [
  {
    id: "brand-ipl-partner-1",
    name: "IndoPack Partner",
    type: "Coffee Shop & Beverage",
    city: "Jakarta",
    logo: "/assets/logo_mitra_ipl.png",
    active: true,
  },
  {
    id: "brand-ipl-partner-2",
    name: "IndoPack Lestari",
    type: "Trusted Packaging Partner",
    city: "Indonesia",
    logo: "/assets/logo_ipl.png",
    active: true,
  },
];

export default function AdminDashboard() {
  const brandFileInputRef = useRef(null);
  const productFileInputRef = useRef(null);
  const productFile2Ref = useRef(null);
  const productFile3Ref = useRef(null);
  const lidFileInputRef = useRef(null);

  const [isAuthenticated, setIsAuthenticated] = useState(() => {
    try {
      const sess = sessionStorage.getItem("indopack_admin_session") || localStorage.getItem("indopack_admin_session");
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
    try {
      const saved = localStorage.getItem(STORAGE_KEY);
      if (saved) {
        const parsed = JSON.parse(saved);
        if (Array.isArray(parsed)) {
          // Bersihkan data dummy, pertahankan hanya produk asli yang diinput user
          const realOnly = parsed.filter(
            (p) => p && p.id !== 1 && p.id !== 2 && p.id !== 3 && p.isDummy !== true &&
              !(typeof p.id === 'string' && (p.id.startsWith('dummy-') || p.id.startsWith('prod-pp-') || p.id.startsWith('prod-pet-') || p.id.startsWith('prod-paper-')))
          );
            localStorage.setItem(STORAGE_KEY, JSON.stringify(realOnly));
            if (realOnly.length > 0) return realOnly;
          }
        }
      } catch (e) {
        console.warn("Could not parse local products:", e);
      }
      return defaultInitialProducts;
    });

  // Sinkronisasi otomatis produk Admin dengan backend API Vercel
  useEffect(() => {
    async function syncAdmin() {
      try {
        const saved = localStorage.getItem(STORAGE_KEY);
        let currentReal = [];
        if (saved) {
          try {
            const parsed = JSON.parse(saved);
            if (Array.isArray(parsed)) {
              currentReal = parsed.filter(
                (p) => p && p.id !== 1 && p.id !== 2 && p.id !== 3 && p.isDummy !== true &&
                  !(typeof p.id === 'string' && (p.id.startsWith('dummy-') || p.id.startsWith('prod-pp-') || p.id.startsWith('prod-pet-') || p.id.startsWith('prod-paper-')))
              );
            }
          } catch (e) {}
        }
        
        // Server = sumber data. Salinan di browser hanya dikirim bila server masih kosong, supaya
        // produk yang sudah dihapus dari HP/browser lain tidak muncul lagi.
        const res = await getLiveProducts(true);
        const serverAda = res && res.success && Array.isArray(res.data) && res.data.length > 0;
        if (!serverAda && currentReal.length > 0) {
          await syncAllProducts(currentReal);
        } else {
          if (serverAda) {
            const apiReal = res.data.filter(
              (p) => p && p.id !== 1 && p.id !== 2 && p.id !== 3 && p.isDummy !== true &&
                !(typeof p.id === 'string' && (p.id.startsWith('dummy-') || p.id.startsWith('prod-pp-') || p.id.startsWith('prod-pet-') || p.id.startsWith('prod-paper-')))
            );
            if (apiReal.length > 0) {
              setProducts(apiReal);
              localStorage.setItem(STORAGE_KEY, JSON.stringify(apiReal));
            }
          }
        }

        // Simpan & sinkron data logo brand klien ke API backend agar tampil di HP & semua browser
        const savedB = localStorage.getItem(BRANDS_STORAGE_KEY);
        let currentB = [];
        if (savedB) {
          try {
            const parsedB = JSON.parse(savedB);
            if (Array.isArray(parsedB)) {
              currentB = parsedB.filter((b) => b && b.active !== false);
            }
          } catch (e) {}
        }
        if (currentB.length > 0) {
          await syncAllBrands(currentB);
        } else {
          const brandRes = await getLiveBrands(true);
          if (brandRes && brandRes.success && Array.isArray(brandRes.data) && brandRes.data.length > 0) {
            setBrands(brandRes.data);
            localStorage.setItem(BRANDS_STORAGE_KEY, JSON.stringify(brandRes.data));
          }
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
      const sess = JSON.parse(localStorage.getItem("indopack_admin_session") || "{}");
      const baru = { ...sess, idToken: hasil.idToken, refreshToken: hasil.refreshToken, tokenExpiresAt: Date.now() + 3600 * 1000 };
      sessionStorage.setItem("indopack_admin_session", JSON.stringify(baru));
      localStorage.setItem("indopack_admin_session", JSON.stringify(baru));
    } catch (e) {}
    setShowPasswordModal(false);
    setNewPassword("");
    setConfirmPassword("");
    setPasswordError("");
    showToast("Password admin berhasil diperbarui!");
  };

  // Form State untuk Tambah Produk
  const [selectedCupCode, setSelectedCupCode] = useState(cupGudangOptions[0].id);
  const [productName, setProductName] = useState(cupGudangOptions[0].name);
  const [productPrice, setProductPrice] = useState(cupGudangOptions[0].price);
  const [productMoq, setProductMoq] = useState("MOQ 1.000 pcs");
  const [productTag, setProductTag] = useState("Baru");
  const [productDesc, setProductDesc] = useState("Cup berkualitas tinggi food grade untuk cafe & UMKM.");
  const [selectedLids, setSelectedLids] = useState(cupGudangOptions[0].defaultLids);
  const [selectedStraws, setSelectedStraws] = useState(["Sedotan Plastik Higienis"]);
  const [photoPreview, setPhotoPreview] = useState(sizePresetImages[cupGudangOptions[0].size] || presetImages[cupGudangOptions[0].preset]);
  const [photoPreview2, setPhotoPreview2] = useState("");
  const [photoPreview3, setPhotoPreview3] = useState("");
  const [lidPhotoPreview, setLidPhotoPreview] = useState("");
  const [sizeImages, setSizeImages] = useState(() => ({ ...sizePresetImages }));
  const [editingSizeKey, setEditingSizeKey] = useState(cupGudangOptions[0].size);
  const sizeFileInputRef = useRef(null);
  const [cupSearchQuery, setCupSearchQuery] = useState("");
  const [cupCategoryFilter, setCupCategoryFilter] = useState("Semua");
  const [activeTab, setActiveTab] = useState("ringkasan");
  const [showNewOrderModal, setShowNewOrderModal] = useState(false);

  // State Logo Brand Mitra / Klien
  const [brands, setBrands] = useState(() => {
    try {
      const saved = localStorage.getItem(BRANDS_STORAGE_KEY);
      if (saved) {
        const parsed = JSON.parse(saved);
        if (Array.isArray(parsed)) {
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
          const realOnly = parsed.filter(
            (b) => b && !dummyNames.includes(b.name) && !String(b.id).match(/^b[1-8]$/)
          );
          localStorage.setItem(BRANDS_STORAGE_KEY, JSON.stringify(realOnly));
          if (realOnly.length > 0) return realOnly;
        }
      }
    } catch (e) {
      console.warn("Could not parse local brands:", e);
    }
    return defaultInitialBrands;
  });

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
    const updated = products.map((p) => (p.id === id ? { ...p, active: !p.active } : p));
    saveToStorage(updated);
    showToast("Status produk diperbarui.");
  };

  if (!isAuthenticated) {
    return <AdminLogin onLoginSuccess={() => setIsAuthenticated(true)} />;
  }

  return (
    <div className="min-h-screen bg-slate-50 text-slate-800 font-sans pb-20">
      {/* Toast Notification */}
      {notification && (
        <div className="fixed top-6 right-6 z-50 bg-slate-900 text-white text-sm font-semibold px-5 py-3 rounded-2xl shadow-xl flex items-center gap-2 animate-bounce">
          <CheckCircle2 className="w-5 h-5 text-emerald-400 shrink-0" />
          <span>{notification}</span>
        </div>
      )}

      {/* Top Bar */}
      <header className="sticky top-0 z-30 bg-white border-b border-slate-200">
        <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 h-16 sm:h-20 flex items-center justify-between">
          <div className="flex items-center gap-3">
            <Link
              to="/katalog"
              className="flex items-center gap-1.5 text-xs sm:text-sm font-bold text-slate-500 hover:text-red-700 transition-colors"
            >
              <ArrowLeft className="w-4 h-4" /> Lihat Toko
            </Link>
            <span className="text-slate-300">|</span>
            <div className="flex items-center gap-2">
              <span className="h-2 w-2 rounded-full bg-emerald-500 animate-pulse" />
              <h1 className="font-display font-extrabold text-base sm:text-lg text-slate-900">
                Dashboard Etalase IndoPack
              </h1>
            </div>
          </div>

          <div className="flex items-center gap-2 sm:gap-3">
            <a
              href="/admin/"
              target="_blank"
              rel="noopener noreferrer"
              title="Buka Aplikasi ERP Akuntansi & Pabrik (Flutter Web)"
              className="cursor-pointer flex items-center gap-1.5 text-xs font-bold text-white bg-slate-900 hover:bg-slate-800 border border-slate-700 px-3.5 py-2 rounded-full transition-colors shadow-sm"
            >
              <ExternalLink className="w-3.5 h-3.5 text-rose-400" />
              <span className="hidden lg:inline">ERP Gudangku (Flutter)</span>
            </a>

            {activeTab === "produk" ? (
              <button
                onClick={() => setShowAddModal(true)}
                className="cursor-pointer flex items-center gap-1.5 rounded-full bg-red-700 hover:bg-red-800 text-white text-xs sm:text-sm font-bold px-3.5 sm:px-5 py-2 sm:py-2.5 transition-colors shadow-sm"
              >
                <Plus className="w-4 h-4" />
                <span className="hidden sm:inline">Tambah Produk Cup</span>
                <span className="sm:hidden">Tambah Cup</span>
              </button>
            ) : activeTab === "portofolio" ? (
              <button
                onClick={() => setShowAddBrandModal(true)}
                className="cursor-pointer flex items-center gap-1.5 rounded-full bg-red-700 hover:bg-red-800 text-white text-xs sm:text-sm font-bold px-3.5 sm:px-5 py-2 sm:py-2.5 transition-colors shadow-sm"
              >
                <Plus className="w-4 h-4" />
                <span className="hidden sm:inline">Tambah Logo Mitra</span>
                <span className="sm:hidden">+ Logo</span>
              </button>
            ) : (
              <button
                onClick={() => setShowNewOrderModal(true)}
                className="cursor-pointer flex items-center gap-1.5 rounded-full bg-red-700 hover:bg-red-800 text-white text-xs sm:text-sm font-bold px-3.5 sm:px-5 py-2 sm:py-2.5 transition-colors shadow-sm"
              >
                <Plus className="w-4 h-4" />
                <span className="hidden sm:inline">Pesanan Baru</span>
                <span className="sm:hidden">+ Pesanan</span>
              </button>
            )}

            <button
              onClick={() => setShowPasswordModal(true)}
              title="Ganti Password / PIN Admin"
              className="cursor-pointer flex items-center gap-1.5 text-xs font-semibold text-slate-600 hover:text-slate-900 border border-slate-200 hover:bg-slate-50 px-3 py-2 rounded-full transition-colors"
            >
              <KeyRound className="w-3.5 h-3.5 text-slate-500" />
              <span className="hidden md:inline">Ganti PIN</span>
            </button>

            <button
              onClick={handleLogout}
              title="Keluar dari Panel Admin"
              className="cursor-pointer flex items-center gap-1.5 text-xs font-bold text-red-700 hover:text-white hover:bg-red-700 border border-red-200 px-3 py-2 rounded-full transition-colors"
            >
              <LogOut className="w-3.5 h-3.5" />
              <span className="hidden md:inline">Keluar</span>
            </button>
          </div>
        </div>
      </header>

      {/* Main Content */}
      <main className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 pt-6 sm:pt-8">
        {/* Navigation Tabs */}
        <div className="flex items-center gap-2 mb-6 border-b border-slate-200 pb-3 overflow-x-auto">
          <button
            type="button"
            onClick={() => setActiveTab("ringkasan")}
            className={`cursor-pointer px-4 py-2 rounded-xl text-xs sm:text-sm font-bold flex items-center gap-2 transition-all whitespace-nowrap ${
              activeTab === "ringkasan"
                ? "bg-red-700 text-white shadow-sm"
                : "bg-white text-slate-600 hover:bg-slate-100 border border-slate-200"
            }`}
          >
            <LayoutDashboard className="w-4 h-4" />
            <span>Ringkasan Pabrik</span>
          </button>

          <button
            type="button"
            onClick={() => setActiveTab("pesanan")}
            className={`cursor-pointer px-4 py-2 rounded-xl text-xs sm:text-sm font-bold flex items-center gap-2 transition-all whitespace-nowrap ${
              activeTab === "pesanan"
                ? "bg-red-700 text-white shadow-sm"
                : "bg-white text-slate-600 hover:bg-slate-100 border border-slate-200"
            }`}
          >
            <ShoppingCart className="w-4 h-4" />
            <span>Pesanan &amp; Invoice</span>
          </button>

          <button
            type="button"
            onClick={() => setActiveTab("jadwal")}
            className={`cursor-pointer px-4 py-2 rounded-xl text-xs sm:text-sm font-bold flex items-center gap-2 transition-all whitespace-nowrap ${
              activeTab === "jadwal"
                ? "bg-red-700 text-white shadow-sm"
                : "bg-white text-slate-600 hover:bg-slate-100 border border-slate-200"
            }`}
          >
            <Wrench className="w-4 h-4" />
            <span>Jadwal Mesin Sablon</span>
          </button>

          <button
            type="button"
            onClick={() => setActiveTab("stok")}
            className={`cursor-pointer px-4 py-2 rounded-xl text-xs sm:text-sm font-bold flex items-center gap-2 transition-all whitespace-nowrap ${
              activeTab === "stok"
                ? "bg-red-700 text-white shadow-sm"
                : "bg-white text-slate-600 hover:bg-slate-100 border border-slate-200"
            }`}
          >
            <Package className="w-4 h-4" />
            <span>Stok Gudang</span>
          </button>

          <button
            type="button"
            onClick={() => setActiveTab("produk")}
            className={`cursor-pointer px-4 py-2 rounded-xl text-xs sm:text-sm font-bold flex items-center gap-2 transition-all whitespace-nowrap ${
              activeTab === "produk"
                ? "bg-red-700 text-white shadow-sm"
                : "bg-white text-slate-600 hover:bg-slate-100 border border-slate-200"
            }`}
          >
            <Layers className="w-4 h-4" />
            <span>Katalog Etalase ({products.length})</span>
          </button>

          <button
            type="button"
            onClick={() => setActiveTab("portofolio")}
            className={`cursor-pointer px-4 py-2 rounded-xl text-xs sm:text-sm font-bold flex items-center gap-2 transition-all whitespace-nowrap ${
              activeTab === "portofolio"
                ? "bg-red-700 text-white shadow-sm"
                : "bg-white text-slate-600 hover:bg-slate-100 border border-slate-200"
            }`}
          >
            <Sparkles className="w-4 h-4" />
            <span>Logo Mitra ({brands.length})</span>
          </button>
        </div>

        {/* Tab 1: Ringkasan Dashboard */}
        {activeTab === "ringkasan" && (
          <AdminOverviewTab
            onSwitchTab={setActiveTab}
            onOpenNewOrder={() => setShowNewOrderModal(true)}
          />
        )}

        {/* Tab 2: Pesanan & Invoice */}
        {activeTab === "pesanan" && (
          <AdminOrdersTab
            onOpenNewOrder={() => setShowNewOrderModal(true)}
          />
        )}

        {/* Tab 3: Jadwal Mesin Sablon */}
        {activeTab === "jadwal" && (
          <AdminScheduleTab />
        )}

        {/* Tab 4: Stok Gudang */}
        {activeTab === "stok" && (
          <AdminStockTab />
        )}

        {/* Tab 1: Product Grid */}
        {activeTab === "produk" && (
          products.length === 0 ? (
            <div className="bg-white rounded-3xl p-10 sm:p-14 border border-dashed border-slate-300 text-center flex flex-col items-center">
              <div className="w-16 h-16 rounded-full bg-red-50 text-red-700 flex items-center justify-center mb-4">
                <Package className="w-8 h-8" />
              </div>
              <h3 className="font-bold text-lg text-slate-800">Belum Ada Produk di Etalase</h3>
              <p className="text-xs sm:text-sm text-slate-500 mt-1 max-w-md mb-6">
                Semua data dummy telah dibersihkan. Klik tombol di bawah untuk memasukkan produk cup baru ke etalase online Anda.
              </p>
              <button
                type="button"
                onClick={() => setShowAddModal(true)}
                className="cursor-pointer inline-flex items-center gap-2 px-6 py-3 rounded-full bg-red-700 hover:bg-red-800 text-white font-bold text-xs sm:text-sm shadow-md transition-colors"
              >
                <Plus className="w-4 h-4" /> Tambah Produk Cup Baru
              </button>
            </div>
          ) : (
            <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
              {products.map((p) => (
                <div
                  key={p.id}
                  className={`rounded-3xl border bg-white overflow-hidden shadow-sm hover:shadow-md transition-all flex flex-col justify-between ${
                    p.active ? "border-slate-200" : "border-slate-200 opacity-60 bg-slate-50"
                  }`}
                >
                  <div>
                    {/* Photo Preview Auto-fit */}
                    <div className="relative aspect-[4/3] bg-slate-100 overflow-hidden">
                      <img
                        src={urlKecil(p.img, 600)}
                        alt={p.name}
                        className="w-full h-full object-cover"
                      />
                      {p.tag && (
                        <span className="absolute top-3 left-3 rounded-full bg-red-700 text-white text-xs font-bold px-3 py-1 shadow">
                          {p.tag}
                        </span>
                      )}
                      <span className="absolute top-3 right-3 rounded-full bg-black/60 backdrop-blur-sm text-white text-xs font-semibold px-2.5 py-1">
                        {p.size} · {p.material}
                      </span>
                    </div>

                    {/* Details */}
                    <div className="p-5 sm:p-6">
                      <div className="flex items-baseline justify-between gap-2">
                        <h3 className="font-bold text-lg text-slate-900 leading-snug line-clamp-1">{p.name}</h3>
                      </div>
                      <p className="text-xs text-slate-500 mt-1 line-clamp-2">{p.desc}</p>
                      
                      <div className="flex items-center justify-between mt-3 pt-3 border-t border-slate-100">
                        <span className="text-xs font-semibold text-slate-500">{p.moq}</span>
                        <span className="text-xs font-bold text-red-700 bg-red-50 border border-red-200 px-2.5 py-0.5 rounded-full">Katalog Aktif</span>
                      </div>

                      {/* Pasangan Tutup Terhubung */}
                      <div className="mt-3 pt-2">
                        <span className="text-[11px] font-bold text-slate-400 uppercase tracking-wider block mb-1.5 flex items-center gap-1">
                          <Layers className="w-3 h-3 text-red-700" /> Pasangan Tutup Terpilih:
                        </span>
                        <div className="flex flex-wrap gap-1">
                          {p.lids && p.lids.length > 0 ? (
                            p.lids.map((lid, idx) => (
                              <span
                                key={idx}
                                className="text-[11px] font-semibold px-2 py-0.5 rounded-full bg-emerald-50 text-emerald-700 border border-emerald-200"
                              >
                                {lid}
                              </span>
                            ))
                          ) : (
                            <span className="text-xs text-slate-400 italic">Tanpa tutup</span>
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
                      className={`cursor-pointer text-xs font-bold px-3 py-1.5 rounded-full border transition-colors ${
                        p.active
                          ? "bg-emerald-50 text-emerald-700 border-emerald-300"
                          : "bg-slate-100 text-slate-500 border-slate-200"
                      }`}
                    >
                      {p.active ? "✓ Tampil di Web" : "✕ Disembunyikan"}
                    </button>

                    {/* Opsi HAPUS PRODUK */}
                    <button
                      type="button"
                      onClick={() => setProductToDelete(p)}
                      className="cursor-pointer text-xs font-bold text-red-600 hover:text-white hover:bg-red-600 border border-red-200 px-3 py-1.5 rounded-full flex items-center gap-1.5 transition-colors"
                      title="Hapus produk ini dari toko"
                    >
                      <Trash2 className="w-3.5 h-3.5" />
                      <span>Hapus</span>
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )
        )}

        {/* Tab 2: Logo Brand Mitra & Klien Management */}
        {activeTab === "portofolio" && (
          <div className="space-y-8">
            {/* Header info */}
            <div className="bg-white rounded-3xl p-6 sm:p-8 border border-slate-200">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 mb-6">
                <div>
                  <h3 className="text-xl font-bold text-slate-900">Logo Brand Mitra &amp; Klien Terpercaya</h3>
                  <p className="text-xs sm:text-sm text-slate-500 mt-1">
                    Kelola logo brand cafe dan UMKM yang ditampilkan di deretan logo mitra pada halaman utama (<span className="underline">/#testimoni</span>).
                  </p>
                </div>
                <div className="flex items-center gap-3">
                  <span className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full bg-emerald-50 text-emerald-700 text-xs font-bold border border-emerald-200">
                    <CheckCircle2 className="w-3.5 h-3.5" /> {brands.filter((b) => b.active).length} Logo Live di Web
                  </span>
                  <button
                    type="button"
                    onClick={() => setShowAddBrandModal(true)}
                    className="cursor-pointer inline-flex items-center gap-1.5 px-4 py-2 rounded-full bg-red-700 hover:bg-red-800 text-white font-bold text-xs shadow-sm transition-colors"
                  >
                    <Plus className="w-3.5 h-3.5" /> Tambah Logo Klien
                  </button>
                </div>
              </div>

              {/* Grid Logo Brand Mitra */}
              {brands.length === 0 ? (
                <div className="py-12 sm:py-16 text-center flex flex-col items-center bg-slate-50 rounded-2xl border border-dashed border-slate-300">
                  <div className="w-14 h-14 rounded-full bg-red-50 text-red-700 flex items-center justify-center mb-3">
                    <Sparkles className="w-6 h-6" />
                  </div>
                  <h4 className="font-bold text-base text-slate-800">Belum Ada Logo Mitra Terdaftar</h4>
                  <p className="text-xs text-slate-500 mt-1 max-w-sm mb-5">
                    Semua data dummy telah dibersihkan. Unggah logo mitra atau klien cafe Anda sekarang untuk ditampilkan di web.
                  </p>
                  <button
                    type="button"
                    onClick={() => setShowAddBrandModal(true)}
                    className="cursor-pointer inline-flex items-center gap-2 px-5 py-2.5 rounded-full bg-red-700 hover:bg-red-800 text-white font-bold text-xs shadow-sm transition-colors"
                  >
                    <Plus className="w-4 h-4" /> + Tambah Logo Klien Pertama
                  </button>
                </div>
              ) : (
                <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-4 gap-4 sm:gap-6">
                  {brands.map((b) => (
                    <div
                      key={b.id}
                      className={`rounded-2xl border bg-white p-5 flex flex-col justify-between transition-all ${
                        b.active ? "border-slate-200 shadow-sm" : "border-slate-200 opacity-50 bg-slate-50"
                      }`}
                    >
                      <div className="flex flex-col items-center text-center">
                        {/* Logo Container - Seamless on Card */}
                        <div className="w-full h-24 sm:h-28 flex items-center justify-center p-2 mb-3">
                          {b.logo ? (
                            <img src={b.logo} alt={b.name} className="max-h-full max-w-full object-contain mix-blend-multiply" />
                          ) : (
                            <div className="w-14 h-14 rounded-full bg-red-100 text-red-700 flex items-center justify-center font-black text-xl">
                              {b.name.charAt(0)}
                            </div>
                          )}
                        </div>
                        <h4 className="font-bold text-sm text-slate-900 line-clamp-1">{b.name}</h4>
                        <p className="text-[11px] text-slate-500 mt-0.5">{b.type} · {b.city}</p>
                      </div>

                      <div className="mt-4 pt-3 border-t border-slate-100 flex items-center justify-between text-xs">
                        <button
                          type="button"
                          onClick={() => toggleBrandActive(b.id)}
                          className={`cursor-pointer inline-flex items-center gap-1 px-2.5 py-1 rounded-full text-[11px] font-bold transition-colors ${
                            b.active
                              ? "bg-emerald-100 text-emerald-800 hover:bg-emerald-200"
                              : "bg-slate-200 text-slate-600 hover:bg-slate-300"
                          }`}
                        >
                          <Check className="w-3 h-3" />
                          <span>{b.active ? "Tayang" : "Sembunyi"}</span>
                        </button>

                        <button
                          type="button"
                          onClick={() => setBrandToDelete(b)}
                          className="cursor-pointer text-[11px] font-bold text-red-600 hover:text-white hover:bg-red-600 border border-red-200 px-2.5 py-1 rounded-full flex items-center gap-1 transition-colors"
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
      </main>

      {/* MODAL TAMBAH LOGO BRAND KLIEN */}
      {showAddBrandModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm animate-fade-in">
          <div className="relative w-full max-w-md bg-white rounded-3xl shadow-2xl p-6 sm:p-8">
            <div className="flex items-center justify-between pb-4 border-b border-slate-100">
              <div>
                <h3 className="text-lg font-extrabold text-slate-900">
                  Tambah Logo Mitra / Klien
                </h3>
                <p className="text-xs text-slate-500 mt-0.5">
                  Input logo brand customer yang akan tampil di deretan mitra web.
                </p>
              </div>
              <button
                type="button"
                onClick={() => setShowAddBrandModal(false)}
                className="cursor-pointer p-2 rounded-full hover:bg-slate-100 text-slate-400 hover:text-slate-600 transition-colors"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <form onSubmit={handleAddBrand} className="mt-5 flex flex-col gap-4">
              <div>
                <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block mb-1">
                  Nama Brand Klien *
                </label>
                <input
                  type="text"
                  required
                  value={brandName}
                  onChange={(e) => setBrandName(e.target.value)}
                  placeholder="Contoh: Janji Jiwa, Kopi Kenangan"
                  className="w-full text-xs sm:text-sm px-3.5 py-2.5 rounded-xl border border-slate-200 focus:outline-none focus:ring-2 focus:ring-red-500"
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block mb-1">
                    Jenis Usaha
                  </label>
                  <input
                    type="text"
                    value={brandType}
                    onChange={(e) => setBrandType(e.target.value)}
                    placeholder="Contoh: Coffee Shop"
                    className="w-full text-xs sm:text-sm px-3.5 py-2.5 rounded-xl border border-slate-200 focus:outline-none focus:ring-2 focus:ring-red-500"
                  />
                </div>
                <div>
                  <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block mb-1">
                    Kota Klien
                  </label>
                  <input
                    type="text"
                    value={brandCity}
                    onChange={(e) => setBrandCity(e.target.value)}
                    placeholder="Contoh: Jakarta"
                    className="w-full text-xs sm:text-sm px-3.5 py-2.5 rounded-xl border border-slate-200 focus:outline-none focus:ring-2 focus:ring-red-500"
                  />
                </div>
              </div>

              {/* Upload Logo Preview & Input */}
              <div>
                <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block mb-1.5">
                  Logo Brand Klien
                </label>
                <div className="flex items-center gap-4 p-3 rounded-2xl bg-slate-50 border border-slate-200 mb-2">
                  <div className="w-16 h-16 rounded-xl bg-white border border-slate-200 flex items-center justify-center p-2 shrink-0 overflow-hidden">
                    {brandLogoPreview ? (
                      <img src={brandLogoPreview} alt="Preview Logo" className="max-h-full max-w-full object-contain" />
                    ) : (
                      <div className="w-10 h-10 rounded-full bg-slate-100 flex items-center justify-center text-slate-400 font-bold text-xs">
                        Logo
                      </div>
                    )}
                  </div>
                  <div className="flex-1 flex flex-col gap-1.5">
                    <button
                      type="button"
                      onClick={() => brandFileInputRef.current?.click()}
                      className="cursor-pointer inline-flex items-center justify-center gap-2 rounded-full border border-slate-300 hover:border-red-500 bg-white px-3.5 py-2.5 text-xs font-bold text-slate-700 transition-colors shadow-sm w-full"
                    >
                      <Upload className="w-4 h-4 text-red-700" />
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
                        className="text-[11px] text-red-600 hover:text-red-700 font-semibold text-center cursor-pointer"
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
                    className="w-full text-xs px-3.5 py-2 rounded-xl border border-slate-200 focus:outline-none focus:ring-2 focus:ring-red-500 text-slate-600 placeholder:text-slate-400"
                  />
                </div>
              </div>

              <div className="flex items-center gap-3 pt-3">
                <button
                  type="button"
                  onClick={() => setShowAddBrandModal(false)}
                  className="cursor-pointer flex-1 py-2.5 rounded-full border border-slate-200 text-slate-600 font-bold text-xs hover:bg-slate-100 transition-colors"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="cursor-pointer flex-1 py-2.5 rounded-full bg-red-700 hover:bg-red-800 text-white font-bold text-xs shadow-md transition-colors"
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
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm animate-fade-in">
          <div className="relative w-full max-w-sm bg-white rounded-3xl shadow-2xl p-6 text-center flex flex-col items-center">
            <div className="w-12 h-12 rounded-2xl bg-red-50 text-red-700 flex items-center justify-center mb-3">
              <AlertTriangle className="w-6 h-6" />
            </div>
            <h3 className="text-lg font-extrabold text-slate-900 mb-1">Hapus Logo Mitra?</h3>
            <p className="text-slate-500 text-xs mb-5">
              Logo brand <span className="font-bold text-slate-800">"{brandToDelete.name}"</span> akan dihapus dari deretan mitra web.
            </p>
            <div className="flex items-center gap-3 w-full">
              <button
                type="button"
                onClick={() => setBrandToDelete(null)}
                className="cursor-pointer flex-1 py-2.5 rounded-full border border-slate-200 text-slate-600 font-bold text-xs hover:bg-slate-100 transition-colors"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={() => handleDeleteBrand(brandToDelete.id)}
                className="cursor-pointer flex-1 py-2.5 rounded-full bg-red-700 hover:bg-red-800 text-white font-bold text-xs shadow-md transition-colors"
              >
                Ya, Hapus
              </button>
            </div>
          </div>
        </div>
      )}

      {/* MODAL HAPUS PRODUK */}
      {productToDelete && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm animate-fade-in">
          <div className="relative w-full max-w-md bg-white rounded-3xl shadow-2xl p-6 sm:p-8 text-center flex flex-col items-center">
            <div className="w-14 h-14 rounded-2xl bg-red-50 text-red-700 flex items-center justify-center mb-4">
              <AlertTriangle className="w-8 h-8" />
            </div>
            <h3 className="text-xl font-extrabold text-slate-900 mb-2">Hapus Produk dari Toko?</h3>
            <p className="text-slate-500 text-sm mb-6 leading-relaxed">
              Produk <span className="font-bold text-slate-800">"{productToDelete.name}"</span> akan dihapus dari etalase toko online pembeli.
            </p>
            <div className="flex items-center gap-3 w-full">
              <button
                type="button"
                onClick={() => setProductToDelete(null)}
                className="cursor-pointer flex-1 rounded-full border border-slate-200 hover:bg-slate-50 text-slate-700 font-semibold py-3 text-sm transition-colors"
              >
                Batal
              </button>
              <button
                type="button"
                onClick={confirmDelete}
                className="cursor-pointer flex-1 rounded-full bg-red-700 hover:bg-red-800 text-white font-bold py-3 text-sm transition-colors shadow-md flex items-center justify-center gap-1.5"
              >
                <Trash2 className="w-4 h-4" /> Ya, Hapus
              </button>
            </div>
          </div>
        </div>
      )}

      {/* MODAL PESANAN BARU CEPAT */}
      {showNewOrderModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm overflow-y-auto">
          <div className="relative w-full max-w-lg bg-white rounded-3xl shadow-2xl p-6 sm:p-8 my-8 max-h-[92vh] overflow-y-auto">
            <div className="flex items-center justify-between pb-4 border-b border-slate-100">
              <div>
                <h3 className="text-xl font-black text-slate-900">Input Pesanan Sablon Baru</h3>
                <p className="text-xs text-slate-500 mt-0.5">Catat order pelanggan dan masukkan ke antrean cetak pabrik</p>
              </div>
              <button
                type="button"
                onClick={() => setShowNewOrderModal(false)}
                className="cursor-pointer p-2 rounded-full hover:bg-slate-100 text-slate-400 hover:text-slate-700"
              >
                ✕
              </button>
            </div>

            <form
              onSubmit={(e) => {
                e.preventDefault();
                showToast("Pesanan berhasil dibuat & masuk antrean produksi!");
                setShowNewOrderModal(false);
                setActiveTab("pesanan");
              }}
              className="mt-6 space-y-4 text-xs sm:text-sm"
            >
              <div>
                <label className="block font-bold text-slate-800 mb-1">Nama Brand / Pelanggan *</label>
                <input
                  type="text"
                  required
                  placeholder="Contoh: Kopi Janji Jiwa Bintaro"
                  className="w-full px-4 py-2.5 rounded-xl border border-slate-200 text-slate-800 focus:outline-none focus:border-red-700 font-semibold"
                />
              </div>

              <div>
                <label className="block font-bold text-slate-800 mb-1">Nomor WhatsApp Pelanggan *</label>
                <input
                  type="tel"
                  required
                  placeholder="081234567890"
                  className="w-full px-4 py-2.5 rounded-xl border border-slate-200 text-slate-800 focus:outline-none focus:border-red-700 font-semibold"
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block font-bold text-slate-800 mb-1">Ukuran &amp; Jenis Cup *</label>
                  <select className="w-full px-3 py-2.5 rounded-xl border border-slate-200 text-slate-800 focus:outline-none focus:border-red-700 font-semibold bg-white cursor-pointer">
                    <option>Cup PP 16oz Oval (8gr)</option>
                    <option>Cup PP 14oz Oval</option>
                    <option>Cup PP 22oz Jumbo</option>
                    <option>Paper Cup 12oz Hot Double Wall</option>
                    <option>Paper Cup 8oz Hot</option>
                    <option>Cup PP Dof 16oz Frosted</option>
                  </select>
                </div>
                <div>
                  <label className="block font-bold text-slate-800 mb-1">Jumlah (pcs) *</label>
                  <input
                    type="number"
                    min="1000"
                    step="500"
                    defaultValue="5000"
                    required
                    className="w-full px-4 py-2.5 rounded-xl border border-slate-200 text-slate-800 focus:outline-none focus:border-red-700 font-semibold"
                  />
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block font-bold text-slate-800 mb-1">Warna Sablon *</label>
                  <select className="w-full px-3 py-2.5 rounded-xl border border-slate-200 text-slate-800 focus:outline-none focus:border-red-700 font-semibold bg-white cursor-pointer">
                    <option>1 Warna (Hitam)</option>
                    <option>1 Warna (Putih)</option>
                    <option>1 Warna (Coklat / Warna Lain)</option>
                    <option>2 Warna (Multi-Color)</option>
                  </select>
                </div>
                <div>
                  <label className="block font-bold text-slate-800 mb-1">Alokasi Mesin</label>
                  <select className="w-full px-3 py-2.5 rounded-xl border border-slate-200 text-slate-800 focus:outline-none focus:border-red-700 font-semibold bg-white cursor-pointer">
                    <option>Mesin 1 (Semi-Auto PP)</option>
                    <option>Mesin 2 (Sablon 2 Warna)</option>
                    <option>Mesin 3 (Paper Cup Rotary)</option>
                  </select>
                </div>
              </div>

              <div className="pt-4 flex items-center justify-end gap-3 border-t border-slate-100">
                <button
                  type="button"
                  onClick={() => setShowNewOrderModal(false)}
                  className="cursor-pointer px-4 py-2 rounded-xl border border-slate-200 text-slate-600 font-bold hover:bg-slate-50 transition"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="cursor-pointer px-5 py-2 rounded-xl bg-red-700 hover:bg-red-800 text-white font-bold transition shadow-sm"
                >
                  Simpan &amp; Terbitkan Invoice
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* MODAL TAMBAH PRODUK (DENGAN SMART MATCHING & AUTO-FIT) */}
      {showAddModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm overflow-y-auto">
          <div className="relative w-full max-w-2xl bg-white rounded-3xl shadow-2xl p-6 sm:p-8 my-8 max-h-[92vh] overflow-y-auto">
            <div className="flex items-center justify-between pb-4 border-b border-slate-100">
              <div>
                <h3 className="text-xl sm:text-2xl font-black text-slate-900">Tambah Produk Cup Baru</h3>
                <p className="text-xs text-slate-500 mt-0.5">Otomatis sinkron dengan pasangan tutup &amp; foto auto-fit</p>
              </div>
              <button
                type="button"
                onClick={() => setShowAddModal(false)}
                className="cursor-pointer p-2 rounded-full hover:bg-slate-100 text-slate-400 hover:text-slate-700"
              >
                ✕
              </button>
            </div>

            <form onSubmit={handleAddProduct} className="mt-6 flex flex-col gap-6">
              {/* 1. Pilih Cup dari Gudang (Mendukung Puluhan SKU dengan Filter & Search) */}
              <div>
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 mb-2">
                  <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block">
                    1. Pilih Jenis Cup dari Gudang
                  </label>
                  <span className="text-[11px] font-semibold text-slate-500">
                    {cupGudangOptions.length} SKU Master Tersedia
                  </span>
                </div>

                {/* Filter Kategori & Search Bar */}
                <div className="flex flex-col gap-2 mb-3">
                  <div className="flex items-center gap-1.5 overflow-x-auto pb-1 text-xs">
                    {["Semua", "PP Bening", "PP Dof", "PET", "Paper Cup", "Injeksi"].map((kat) => (
                      <button
                        key={kat}
                        type="button"
                        onClick={() => setCupCategoryFilter(kat)}
                        className={`px-3 py-1.5 rounded-full font-bold whitespace-nowrap transition-colors ${
                          cupCategoryFilter === kat
                            ? "bg-red-700 text-white shadow-sm"
                            : "bg-slate-100 text-slate-600 hover:bg-slate-200"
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
                    className="w-full text-xs px-3.5 py-2.5 rounded-xl border border-slate-200 bg-slate-50 focus:bg-white focus:outline-none focus:ring-2 focus:ring-red-500"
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
                        className={`cursor-pointer p-3 rounded-2xl border text-left flex items-start justify-between transition-all ${
                          selectedCupCode === cup.id
                            ? "border-red-600 bg-red-50/50 ring-2 ring-red-200"
                            : "border-slate-200 bg-white hover:border-slate-300"
                        }`}
                      >
                        <div>
                          <p className="font-bold text-xs text-slate-900 leading-tight">{cup.name}</p>
                          <p className="text-[11px] text-slate-500 mt-0.5">
                            {cup.size} · {cup.material} · {cup.moq}
                          </p>
                        </div>
                        {selectedCupCode === cup.id && (
                          <Check className="w-4 h-4 text-red-700 shrink-0 mt-0.5" />
                        )}
                      </button>
                    ))}
                </div>
              </div>

              {/* 2. Upload / Preview Foto Produk (2-3 Foto) & Foto Tutup Cup */}
              <div>
                <div className="flex items-center justify-between mb-2">
                  <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block">
                    2. Foto Produk (Mendukung 2-3 Foto) &amp; Foto Tutup Cup
                  </label>
                  <span className="text-[11px] font-semibold text-slate-500">Auto-Fit 4:3 Sesuai Template</span>
                </div>

                <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 p-4 rounded-2xl border border-slate-200 bg-slate-50">
                  {/* Slot 1: Foto Utama */}
                  <div className="flex flex-col gap-2">
                    <span className="text-[11px] font-bold text-slate-700">Foto 1 (Utama) *</span>
                    <div 
                      onClick={() => productFileInputRef.current?.click()}
                      className="relative aspect-[4/3] w-full rounded-xl overflow-hidden bg-white border-2 border-dashed border-red-300 hover:border-red-600 cursor-pointer shadow-xs group"
                    >
                      <img src={photoPreview} alt="Foto 1" className="w-full h-full object-cover" />
                      <div className="absolute inset-0 bg-black/30 opacity-0 group-hover:opacity-100 flex items-center justify-center transition-opacity">
                        <span className="text-[10px] font-bold text-white bg-black/60 px-2 py-1 rounded">Ganti</span>
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => productFileInputRef.current?.click()}
                      className="cursor-pointer text-[11px] font-bold text-red-700 border border-red-200 bg-white hover:bg-red-50 py-1.5 px-2 rounded-lg text-center"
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
                    <span className="text-[11px] font-bold text-slate-700">Foto 2 (Opsional)</span>
                    <div 
                      onClick={() => productFile2Ref.current?.click()}
                      className="relative aspect-[4/3] w-full rounded-xl overflow-hidden bg-white border-2 border-dashed border-slate-200 hover:border-red-400 cursor-pointer shadow-xs group flex items-center justify-center"
                    >
                      {photoPreview2 ? (
                        <>
                          <img src={photoPreview2} alt="Foto 2" className="w-full h-full object-cover" />
                          <div className="absolute inset-0 bg-black/30 opacity-0 group-hover:opacity-100 flex items-center justify-center transition-opacity">
                            <span className="text-[10px] font-bold text-white bg-black/60 px-2 py-1 rounded">Ganti</span>
                          </div>
                        </>
                      ) : (
                        <div className="text-center p-2 text-slate-400">
                          <Plus className="w-5 h-5 mx-auto mb-1 text-slate-400" />
                          <span className="text-[10px] block">Tambah Foto 2</span>
                        </div>
                      )}
                    </div>
                    <button
                      type="button"
                      onClick={() => productFile2Ref.current?.click()}
                      className="cursor-pointer text-[11px] font-bold text-slate-700 border border-slate-200 bg-white hover:bg-slate-50 py-1.5 px-2 rounded-lg text-center"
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
                    <span className="text-[11px] font-bold text-slate-700">Foto 3 (Opsional)</span>
                    <div 
                      onClick={() => productFile3Ref.current?.click()}
                      className="relative aspect-[4/3] w-full rounded-xl overflow-hidden bg-white border-2 border-dashed border-slate-200 hover:border-red-400 cursor-pointer shadow-xs group flex items-center justify-center"
                    >
                      {photoPreview3 ? (
                        <>
                          <img src={photoPreview3} alt="Foto 3" className="w-full h-full object-cover" />
                          <div className="absolute inset-0 bg-black/30 opacity-0 group-hover:opacity-100 flex items-center justify-center transition-opacity">
                            <span className="text-[10px] font-bold text-white bg-black/60 px-2 py-1 rounded">Ganti</span>
                          </div>
                        </>
                      ) : (
                        <div className="text-center p-2 text-slate-400">
                          <Plus className="w-5 h-5 mx-auto mb-1 text-slate-400" />
                          <span className="text-[10px] block">Tambah Foto 3</span>
                        </div>
                      )}
                    </div>
                    <button
                      type="button"
                      onClick={() => productFile3Ref.current?.click()}
                      className="cursor-pointer text-[11px] font-bold text-slate-700 border border-slate-200 bg-white hover:bg-slate-50 py-1.5 px-2 rounded-lg text-center"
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
                    <span className="text-[11px] font-bold text-red-700">Foto Tutup Cup *</span>
                    <div 
                      onClick={() => lidFileInputRef.current?.click()}
                      className="relative aspect-[4/3] w-full rounded-xl overflow-hidden bg-white border-2 border-dashed border-emerald-300 hover:border-emerald-600 cursor-pointer shadow-xs group flex items-center justify-center"
                    >
                      {lidPhotoPreview ? (
                        <>
                          <img src={lidPhotoPreview} alt="Foto Tutup" className="w-full h-full object-cover" />
                          <div className="absolute inset-0 bg-black/30 opacity-0 group-hover:opacity-100 flex items-center justify-center transition-opacity">
                            <span className="text-[10px] font-bold text-white bg-black/60 px-2 py-1 rounded">Ganti</span>
                          </div>
                        </>
                      ) : (
                        <div className="text-center p-2 text-emerald-700 w-full h-full relative flex items-center justify-center">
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
                      className="cursor-pointer text-[11px] font-bold text-emerald-800 border border-emerald-200 bg-emerald-50 hover:bg-emerald-100 py-1.5 px-2 rounded-lg text-center"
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
                <div className="mt-3 p-3.5 rounded-2xl border border-slate-200 bg-white">
                  <div className="flex flex-wrap items-center justify-between gap-2 mb-2.5">
                    <span className="text-[11px] font-bold text-slate-800 uppercase tracking-wider">
                      Foto per Ukuran Cup (Otomatis Tampil Saat Customer Ganti Ukuran)
                    </span>
                    <span className="text-[10px] font-semibold text-red-700 bg-red-50 px-2 py-0.5 rounded-full border border-red-200">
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
                              ? "border-red-700 bg-red-50/40 ring-1 ring-red-200"
                              : "border-slate-200 hover:border-red-300"
                          }`}
                        >
                          <div className="relative aspect-[4/3] w-full rounded-lg overflow-hidden bg-slate-100">
                            <img src={szImg} alt={`Ukuran ${sz}`} className="w-full h-full object-cover" />
                            <span className="absolute top-1 left-1 bg-black/70 text-white text-[9px] font-bold px-1.5 py-0.5 rounded">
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
                            className="cursor-pointer w-full text-[10px] font-bold text-red-700 hover:underline text-center py-0.5"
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
                  <label className="text-xs font-bold text-slate-800 uppercase tracking-wider flex items-center gap-1.5">
                    <Sparkles className="w-3.5 h-3.5 text-red-700" />
                    3. Setup Pasangan Tutup yang Cocok
                  </label>
                  <span className="text-[11px] font-semibold text-emerald-700 bg-emerald-50 px-2 py-0.5 rounded-full border border-emerald-200">
                    Smart Match 95mm
                  </span>
                </div>
                <p className="text-xs text-slate-500 mb-3">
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
                        className={`cursor-pointer p-3 rounded-2xl border text-left transition-all ${
                          isSelected
                            ? "border-emerald-600 bg-emerald-50/40 ring-1 ring-emerald-300"
                            : "border-slate-200 bg-white hover:border-slate-300 text-slate-600"
                        }`}
                      >
                        <div className="flex items-center justify-between">
                          <span className="text-[10px] font-bold text-slate-400">{lid.tag}</span>
                          {isSelected && <Check className="w-3.5 h-3.5 text-emerald-700" />}
                        </div>
                        <p className="text-xs font-bold text-slate-900 mt-1 leading-snug">{lid.name}</p>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* 5. Detail Harga, Tag & Deskripsi */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div>
                  <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block mb-1.5">
                    Harga Jual per Pcs (Rp)
                  </label>
                  <input
                    type="number"
                    value={productPrice}
                    onChange={(e) => setProductPrice(e.target.value)}
                    className="w-full rounded-2xl border border-slate-200 bg-slate-50 px-4 py-2.5 text-sm font-semibold outline-none focus:ring-2 focus:ring-red-300"
                  />
                </div>
                <div>
                  <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block mb-1.5">
                    Minimal Order (MOQ)
                  </label>
                  <input
                    type="text"
                    value={productMoq}
                    onChange={(e) => setProductMoq(e.target.value)}
                    className="w-full rounded-2xl border border-slate-200 bg-slate-50 px-4 py-2.5 text-sm font-semibold outline-none focus:ring-2 focus:ring-red-300"
                  />
                </div>
              </div>

              {/* Submit Buttons */}
              <div className="pt-4 border-t border-slate-100 flex items-center justify-end gap-3">
                <button
                  type="button"
                  onClick={() => setShowAddModal(false)}
                  className="cursor-pointer px-5 py-2.5 rounded-full border border-slate-200 text-slate-600 font-semibold text-sm hover:bg-slate-50"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="cursor-pointer px-7 py-2.5 rounded-full bg-red-700 hover:bg-red-800 text-white font-bold text-sm shadow-md transition-colors"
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
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm animate-fade-in">
          <div className="relative w-full max-w-md bg-white rounded-3xl shadow-2xl p-6 sm:p-8">
            <div className="flex items-center justify-between pb-4 border-b border-slate-100">
              <div className="flex items-center gap-2.5">
                <div className="p-2 rounded-xl bg-red-50 text-red-700">
                  <KeyRound className="w-5 h-5" />
                </div>
                <h3 className="text-lg font-bold text-slate-900">Ubah Password Admin</h3>
              </div>
              <button
                type="button"
                onClick={() => setShowPasswordModal(false)}
                className="cursor-pointer text-slate-400 hover:text-slate-600 p-1"
              >
                ✕
              </button>
            </div>

            {passwordError && (
              <div className="mt-4 p-3 rounded-xl bg-red-50 border border-red-200 text-red-700 text-xs font-medium">
                {passwordError}
              </div>
            )}

            <form onSubmit={handleChangePassword} className="mt-4 space-y-4">
              <div>
                <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                  Password Baru
                </label>
                <input
                  type="password"
                  required
                  value={newPassword}
                  onChange={(e) => setNewPassword(e.target.value)}
                  placeholder="Minimal 6 karakter"
                  className="w-full px-4 py-2.5 rounded-xl border border-slate-200 bg-slate-50 focus:bg-white text-sm outline-none focus:ring-2 focus:ring-red-400"
                />
              </div>

              <div>
                <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                  Konfirmasi Password Baru
                </label>
                <input
                  type="password"
                  required
                  value={confirmPassword}
                  onChange={(e) => setConfirmPassword(e.target.value)}
                  placeholder="Ulangi password baru"
                  className="w-full px-4 py-2.5 rounded-xl border border-slate-200 bg-slate-50 focus:bg-white text-sm outline-none focus:ring-2 focus:ring-red-400"
                />
              </div>

              <div className="pt-3 flex items-center justify-end gap-2.5">
                <button
                  type="button"
                  onClick={() => setShowPasswordModal(false)}
                  className="cursor-pointer px-4 py-2 rounded-full border border-slate-200 text-xs font-semibold text-slate-600 hover:bg-slate-50"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="cursor-pointer px-5 py-2 rounded-full bg-red-700 hover:bg-red-800 text-white text-xs font-bold transition-colors shadow-sm"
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
