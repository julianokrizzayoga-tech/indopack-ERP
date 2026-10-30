import { useState, useMemo, useEffect, useRef } from "react";
import { getLiveProducts, syncAllProducts } from "../utils/api";
import { Link, useNavigate, useSearchParams } from "react-router-dom";
import { defaultInitialProducts, sizePresetImages } from "./AdminDashboard";
import {
  ShoppingCart,
  Filter,
  X,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  SlidersHorizontal,
  Search,
  PackageSearch,
  Eye,
  Check,
  ArrowRight,
  ArrowLeft,
  Lock,
  Minus,
  Plus,
  MessageCircle,
  ShieldCheck,
  Sparkles,
  Layers,
  Upload,
  Trash2,
  Image as ImageIcon,
} from "lucide-react";

// Helper filter to strictly purge dummy data
const isDummyProduct = (p) => {
  if (!p) return true;
  if (p.isDummy === true) return true;
  if (p.id === 1 || p.id === 2 || p.id === 3 || p.id === 4 || p.id === 5 || p.id === 6) return true;
  if (typeof p.id === "string") {
    if (
      p.id.startsWith("dummy-") ||
      p.id.startsWith("prod-pp-") ||
      p.id.startsWith("prod-pet-") ||
      p.id.startsWith("prod-paper-")
    ) {
      return true;
    }
  }
  return false;
};

// Placeholder image dari assets
const placeholderImg = "/assets/cup1.jpeg";
const placeholderImg2 = "/assets/cup2.jpeg";

const allCups = [];

const sizeOptions = ["8 oz", "12 oz", "14 oz", "16 oz", "18 oz", "22 oz"];
const materialOptions = ["PP Bening", "PP Dof", "PET Kristal", "Paper Cup", "Injeksi Hard Cup"];
const sortOptions = [
  { value: "terlaris", label: "Terlaris" },
  { value: "terbaru", label: "Terbaru" },
];

function FilterChip({ label, active, onClick }) {
  return (
    <button
      onClick={onClick}
      aria-pressed={active}
      className={`cursor-pointer rounded-full border px-4 py-2 text-sm font-semibold transition-colors ${
        active
          ? "bg-red-700 border-red-700 text-white"
          : "bg-white border-slate-200 text-slate-600 hover:border-red-300 hover:text-red-700"
      }`}
    >
      {label}
    </button>
  );
}

function CatalogCard({ c, onOpenDetail, selectedFilterSize }) {
  const displaySize = selectedFilterSize || c.size || "16 oz";
  const displayImg =
    (c.sizeImages && c.sizeImages[displaySize]) ||
    (selectedFilterSize && sizePresetImages[selectedFilterSize]) ||
    c.img ||
    sizePresetImages[displaySize] ||
    placeholderImg;

  return (
    <div className="group relative flex flex-col rounded-2xl bg-white border border-slate-200 overflow-hidden hover:shadow-lg hover:-translate-y-0.5 hover:border-red-200 transition-all duration-300">
      <div 
        onClick={() => onOpenDetail(c)}
        className="relative aspect-[4/3] bg-gradient-to-br from-red-50 to-white overflow-hidden cursor-pointer"
        title="Klik untuk melihat foto & spesifikasi detail"
      >
        {c.tag && (
          <span className="absolute top-4 left-4 z-10 rounded-full bg-red-700 text-white text-sm font-semibold px-3 py-1.5 shadow-md">
            {c.tag}
          </span>
        )}
        <span className="absolute top-4 right-4 z-10 rounded-full bg-white/95 backdrop-blur-sm border border-slate-200 text-slate-800 text-xs font-bold px-3 py-1.5 shadow-xs">
          Ukuran: {displaySize}
        </span>
        <img
          src={displayImg}
          alt={`Cup ${displaySize} ${c.material}`}
          loading="lazy"
          className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-500"
        />
        <div className="absolute inset-0 bg-black/20 opacity-0 group-hover:opacity-100 transition-opacity flex items-center justify-center">
          <span className="bg-white/90 backdrop-blur-sm text-slate-900 font-bold text-xs px-3 py-1.5 rounded-full shadow flex items-center gap-1.5">
            <Eye className="w-3.5 h-3.5 text-red-700" /> Lihat Detail
          </span>
        </div>
      </div>
      <div className="flex flex-col gap-2 p-6 flex-1 justify-between">
        <div>
          <div className="flex items-center justify-between">
            <span className="text-xs font-bold text-red-700 uppercase tracking-wide">{c.material}</span>
            <button 
              onClick={() => onOpenDetail(c)}
              className="text-xs text-slate-400 hover:text-red-700 font-semibold flex items-center gap-1 transition-colors"
            >
              <Eye className="w-3.5 h-3.5" /> Detail
            </button>
          </div>
          <h3 
            onClick={() => onOpenDetail(c)}
            className="font-bold text-xl text-slate-900 mt-1 cursor-pointer hover:text-red-700 transition-colors"
          >
            {c.name || `${c.size} ${c.material}`}
          </h3>
          <p className="text-sm text-slate-500 leading-snug line-clamp-2 mt-1">{c.desc}</p>
        </div>

        <div>
          <div className="flex items-center justify-between mt-3 pt-3 border-t border-slate-100">
            <span className="text-sm font-semibold text-slate-400">{c.moq || "MOQ 1.000 pcs"}</span>
            <span className="text-xs font-bold text-red-700 bg-red-50 border border-red-200 px-3 py-1 rounded-full">Custom Sablon</span>
          </div>
          <div className="grid grid-cols-2 gap-2 mt-3">
            <button
              type="button"
              onClick={() => onOpenDetail(c)}
              className="w-full flex items-center justify-center gap-1.5 rounded-full border border-slate-200 hover:border-red-700 hover:text-red-700 text-slate-700 text-sm font-semibold py-2.5 cursor-pointer transition-colors"
            >
              <Eye className="h-4 w-4" /> Detail
            </button>
            <button
              type="button"
              onClick={() => onOpenDetail(c)}
              className="w-full flex items-center justify-center gap-1.5 rounded-full bg-red-700 hover:bg-red-800 text-white text-sm font-semibold py-2.5 cursor-pointer transition-colors shadow-xs"
            >
              <ShoppingCart className="h-4 w-4" /> Pesan
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}

function CardSkeleton() {
  return (
    <div className="rounded-2xl border border-slate-200 overflow-hidden animate-pulse">
      <div className="aspect-[4/3] bg-slate-100" />
      <div className="p-6 flex flex-col gap-3">
        <div className="h-3 w-16 bg-slate-100 rounded" />
        <div className="h-5 w-24 bg-slate-100 rounded" />
        <div className="h-4 w-full bg-slate-100 rounded" />
        <div className="h-4 w-3/4 bg-slate-100 rounded" />
        <div className="h-11 w-full bg-slate-100 rounded-full mt-2" />
      </div>
    </div>
  );
}

export default function CatalogPage() {
  const [searchParams] = useSearchParams();
  const targetProductId = searchParams.get("product") || searchParams.get("id");
  const targetSize = searchParams.get("size");
  const [liveCups, setLiveCups] = useState(defaultInitialProducts);
  const [loading, setLoading] = useState(true);
  const [selectedDetailCup, setSelectedDetailCup] = useState(null);

  useEffect(() => {
    async function loadData() {
      try {
        let apiProducts = [];

        // 1. Cek dari API backend / Cloud Firestore
        try {
          const res = await getLiveProducts();
          if (res && res.success && Array.isArray(res.data)) {
            const realFromApi = res.data.filter((p) => p && p.active !== false && !isDummyProduct(p));
            if (realFromApi.length > 0) {
              apiProducts = realFromApi;
            }
          }
        } catch (apiErr) {
          console.warn("API load error:", apiErr);
        }

        // 2. Cek produk tersimpan dari Admin Dashboard (Local Storage)
        let localProducts = [];
        const local = localStorage.getItem("indopack_custom_products");
        if (local) {
          try {
            const parsed = JSON.parse(local);
            if (Array.isArray(parsed) && parsed.length > 0) {
              localProducts = parsed.filter((p) => p && p.active !== false && !isDummyProduct(p));
            }
          } catch (e) {
            console.warn("Storage parse error:", e);
          }
        }

        const apiIds = new Set(apiProducts.map((p) => String(p.id)));
        const localOnly = localProducts.filter((p) => !apiIds.has(String(p.id)));
        const currentProducts =
          apiProducts.length > 0 || localProducts.length > 0
            ? [...localOnly, ...apiProducts]
            : defaultInitialProducts;

        setLiveCups(currentProducts);
        try {
          localStorage.setItem("indopack_custom_products", JSON.stringify(currentProducts));
        } catch (_) {}

        if (localOnly.length > 0 || apiProducts.length === 0) {
          syncAllProducts(currentProducts).catch(() => {});
        }

        // Jika URL memiliki parameter ?product=... atau ?id=..., langsung buka detail cup tersebut
        if (targetProductId && currentProducts.length > 0) {
          const found = currentProducts.find((p) => String(p.id) === String(targetProductId));
          if (found) setSelectedDetailCup(found);
        }
      } catch (err) {
        console.warn("Could not load products:", err);
        setLiveCups(defaultInitialProducts);
      } finally {
        setLoading(false);
      }
    }
    loadData();

    // Listener sinkronisasi langsung saat admin menambahkan produk di tab sebelah
    const handleStorageChange = () => {
      try {
        const local = localStorage.getItem("indopack_custom_products");
        if (local) {
          const parsed = JSON.parse(local);
          if (Array.isArray(parsed)) {
            const realOnly = parsed.filter((p) => p && p.active !== false && !isDummyProduct(p));
            setLiveCups(realOnly);
          }
        }
      } catch (e) {}
    };

    window.addEventListener("storage", handleStorageChange);
    window.addEventListener("focus", handleStorageChange);
    return () => {
      window.removeEventListener("storage", handleStorageChange);
      window.removeEventListener("focus", handleStorageChange);
    };
  }, []);

  const [mobileFilterOpen, setMobileFilterOpen] = useState(false);
  const [activeSizes, setActiveSizes] = useState([]);
  const [activeMaterials, setActiveMaterials] = useState([]);
  const [sortBy, setSortBy] = useState("terlaris");
  const [query, setQuery] = useState("");

  const toggle = (list, setList, value) =>
    setList(list.includes(value) ? list.filter((v) => v !== value) : [...list, value]);

  const resetFilters = () => {
    setActiveSizes([]);
    setActiveMaterials([]);
    setQuery("");
  };

  const filtered = useMemo(() => {
    let result = liveCups.filter((c) => {
      const supportedSizes = Array.isArray(c.sizes) && c.sizes.length > 0 ? c.sizes : ["8 oz", "12 oz", "14 oz", "16 oz", "18 oz", "22 oz"];
      const matchSize =
        activeSizes.length === 0 ||
        activeSizes.includes(c.size) ||
        activeSizes.some((sz) => supportedSizes.includes(sz));
      const matchMaterial = activeMaterials.length === 0 || activeMaterials.includes(c.material);
      const q = query.trim().toLowerCase();
      const matchQuery =
        !q ||
        (c.name && c.name.toLowerCase().includes(q)) ||
        (c.size && c.size.toLowerCase().includes(q)) ||
        (c.material && c.material.toLowerCase().includes(q)) ||
        (c.desc && c.desc.toLowerCase().includes(q));
      return matchSize && matchMaterial && matchQuery;
    });

    if (sortBy === "murah") result = [...result].sort((a, b) => a.price - b.price);
    if (sortBy === "mahal") result = [...result].sort((a, b) => b.price - a.price);
    if (sortBy === "terlaris")
      result = [...result].sort((a, b) => (b.tag === "Terlaris" ? 1 : 0) - (a.tag === "Terlaris" ? 1 : 0));
    if (sortBy === "terbaru")
      result = [...result].sort((a, b) => (b.id || 0) - (a.id || 0));

    return result;
  }, [liveCups, activeSizes, activeMaterials, sortBy, query]);

  const activeFilterCount = activeSizes.length + activeMaterials.length;

  const FilterPanel = (
    <div className="flex flex-col gap-6">
      <div>
        <p className="text-sm font-bold text-slate-800 mb-3">Ukuran</p>
        <div className="flex flex-wrap gap-2">
          {sizeOptions.map((s) => (
            <FilterChip key={s} label={s} active={activeSizes.includes(s)} onClick={() => toggle(activeSizes, setActiveSizes, s)} />
          ))}
        </div>
      </div>
      <div>
        <p className="text-sm font-bold text-slate-800 mb-3">Material</p>
        <div className="flex flex-wrap gap-2">
          {materialOptions.map((m) => (
            <FilterChip key={m} label={m} active={activeMaterials.includes(m)} onClick={() => toggle(activeMaterials, setActiveMaterials, m)} />
          ))}
        </div>
      </div>
      {activeFilterCount > 0 && (
        <button onClick={resetFilters} className="cursor-pointer self-start text-sm font-semibold text-red-700 hover:text-red-800 flex items-center gap-1">
          <X className="h-4 w-4" /> Reset filter ({activeFilterCount})
        </button>
      )}
    </div>
  );

  // Jika produk sedang dilihat detailnya, tampilkan Full Page View sesuai referensi Yoboy Cup
  if (selectedDetailCup) {
    return (
      <ProductDetailPage
        cup={selectedDetailCup}
        initialSize={targetSize || activeSizes[0] || null}
        allCups={liveCups}
        onBack={() => {
          setSelectedDetailCup(null);
          window.scrollTo({ top: 0, behavior: "smooth" });
        }}
      />
    );
  }

  return (
    <div className="min-h-screen w-full bg-white font-sans text-slate-800 text-base overflow-x-hidden">
      {/* Breadcrumb & Admin Portal Link */}
      <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 pt-4 sm:pt-6 flex items-center justify-between">
        <nav className="text-xs sm:text-sm text-slate-400">
          <Link to="/" className="hover:text-red-700 cursor-pointer transition-colors">Beranda</Link>
          <span className="mx-2">/</span>
          <span className="text-slate-700 font-semibold">Katalog Cup</span>
        </nav>
      </div>

      {/* Header */}
      <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 pt-3 sm:pt-4 pb-6 sm:pb-8">
        <h1 className="text-2xl sm:text-4xl lg:text-5xl font-extrabold text-slate-900 leading-tight">Katalog Cup Custom</h1>
        <p className="mt-2 sm:mt-3 text-slate-500 text-sm sm:text-base lg:text-lg max-w-xl">
          Pilih ukuran & material sesuai kebutuhan brand kamu, cetak full color mulai 500 pcs.
        </p>
      </div>

      <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 pb-16 sm:pb-20">
        {/* Search + sort + mobile filter trigger */}
        <div className="flex flex-col sm:flex-row items-center gap-3 mb-6">
          <div className="flex items-center gap-2 bg-slate-50 border border-slate-200 rounded-full px-5 py-3 w-full sm:flex-1 focus-within:ring-2 focus-within:ring-red-300">
            <Search className="h-5 w-5 text-slate-400 shrink-0" />
            <input
              type="search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Cari ukuran atau material..."
              className="flex-1 bg-transparent outline-none text-base placeholder:text-slate-400"
            />
          </div>

          <button
            onClick={() => setMobileFilterOpen(true)}
            className="lg:hidden cursor-pointer flex items-center gap-2 rounded-full border-2 border-slate-300 px-5 py-3 text-base font-semibold text-slate-700 hover:border-red-300 hover:text-red-700 transition-colors w-full sm:w-auto justify-center"
          >
            <Filter className="h-5 w-5" /> Filter {activeFilterCount > 0 && `(${activeFilterCount})`}
          </button>

          <div className="relative w-full sm:w-auto">
            <label htmlFor="sort" className="sr-only">Urutkan produk</label>
            <select
              id="sort"
              value={sortBy}
              onChange={(e) => setSortBy(e.target.value)}
              className="cursor-pointer appearance-none rounded-full border-2 border-slate-300 bg-white pl-5 pr-10 py-3 text-base font-semibold text-slate-700 hover:border-red-300 focus:outline-none focus:ring-2 focus:ring-red-300 w-full"
            >
              {sortOptions.map((o) => (
                <option key={o.value} value={o.value}>
                  {o.label}
                </option>
              ))}
            </select>
            <ChevronDown className="pointer-events-none absolute right-4 top-1/2 -translate-y-1/2 h-5 w-5 text-slate-400" />
          </div>
        </div>

        <div className="grid lg:grid-cols-[240px_1fr] gap-10">
          {/* Sidebar filter — desktop */}
          <aside className="hidden lg:block sticky top-6 self-start rounded-2xl border border-slate-200 p-6">
            <div className="flex items-center gap-2 mb-6">
              <SlidersHorizontal className="h-5 w-5 text-red-700" />
              <p className="font-bold text-lg text-slate-900">Filter</p>
            </div>
            {FilterPanel}
          </aside>

          {/* Grid produk */}
          <div>
            <p className="text-sm text-slate-500 mb-4">
              {loading ? "Memuat produk..." : `Menampilkan ${filtered.length} produk`}
            </p>

            {loading ? (
              <div className="grid sm:grid-cols-2 xl:grid-cols-3 gap-6">
                {Array.from({ length: 6 }).map((_, i) => (
                  <CardSkeleton key={i} />
                ))}
              </div>
            ) : liveCups.length === 0 ? (
              <div className="flex flex-col items-center justify-center text-center rounded-3xl border border-dashed border-slate-200 py-16 sm:py-20 px-6 bg-slate-50/80">
                <PackageSearch className="h-14 w-14 text-slate-300 mb-3" />
                <h3 className="font-bold text-xl text-slate-800">Katalog Produk Sedang Disiapkan</h3>
                <p className="text-slate-500 text-sm mt-1.5 max-w-md">
                  Pilihan produk cup dan kemasan berkualitas tinggi akan segera hadir di halaman ini.
                </p>
              </div>
            ) : filtered.length === 0 ? (
              <div className="flex flex-col items-center justify-center text-center rounded-2xl border border-dashed border-slate-300 py-20 px-6">
                <PackageSearch className="h-14 w-14 text-slate-300 mb-4" />
                <h3 className="font-bold text-xl text-slate-800">Produk tidak ditemukan</h3>
                <p className="text-slate-500 text-base mt-2 max-w-sm">
                  Coba ubah filter ukuran atau material, atau reset pencarian kamu.
                </p>
                <button
                  onClick={resetFilters}
                  className="mt-6 cursor-pointer rounded-full bg-red-700 hover:bg-red-800 text-white text-base font-semibold px-6 py-3 transition-colors"
                >
                  Reset Filter
                </button>
              </div>
            ) : (
              <div className="grid sm:grid-cols-2 xl:grid-cols-3 gap-6">
                {filtered.map((c) => (
                  <CatalogCard
                    key={c.id}
                    c={c}
                    selectedFilterSize={activeSizes[0] || null}
                    onOpenDetail={(item) => setSelectedDetailCup(item)}
                  />
                ))}
              </div>
            )}
          </div>
        </div>
      </div>

      {/* Mobile filter drawer */}
      {mobileFilterOpen && (
        <div className="fixed inset-0 z-50 lg:hidden">
          <div className="absolute inset-0 bg-black/40" onClick={() => setMobileFilterOpen(false)} />
          <div className="absolute right-0 top-0 h-full w-full max-w-sm bg-white p-6 overflow-y-auto">
            <div className="flex items-center justify-between mb-6">
              <p className="font-bold text-lg text-slate-900">Filter</p>
              <button onClick={() => setMobileFilterOpen(false)} aria-label="Tutup filter" className="cursor-pointer p-2">
                <X className="h-6 w-6" />
              </button>
            </div>
            {FilterPanel}
            <button
              onClick={() => setMobileFilterOpen(false)}
              className="mt-8 w-full cursor-pointer rounded-full bg-red-700 hover:bg-red-800 text-white text-base font-semibold py-3 transition-colors"
            >
              Tampilkan {filtered.length} Produk
            </button>
          </div>
        </div>
      )}

    </div>
  );
}

// ------------------------------------------------------------------------------------------------
// FULL PRODUCT DETAIL PAGE (SESUAI TEMPLATE RESMI INDOPACK DENGAN KONTAINER KOTAK)
// - Kiri: Kontainer kotak kartu (aspect square/4:3) dengan foto produk asli IndoPack + live preview logo customer
// - Kanan: Detail spesifikasi, harga IndoPack, varian ukuran, pilihan tutup, pilihan sedotan, upload desain, & tombol order
// ------------------------------------------------------------------------------------------------
function ProductDetailPage({ cup, onBack, initialSize = null, allCups = [] }) {
  const navigate = useNavigate();

  // Varian ukuran IndoPack
  const defaultVariantSizes = [
    "12 oz",
    "14 oz",
    "16 oz",
    "18 oz",
    "22 oz",
  ];

  const availableSizes = useMemo(() => {
    if (Array.isArray(cup.sizes) && cup.sizes.length >= 2) return cup.sizes;
    return defaultVariantSizes;
  }, [cup]);

  const [selectedSize, setSelectedSize] = useState(() => {
    if (initialSize && availableSizes.includes(initialSize)) return initialSize;
    if (cup.size) {
      return availableSizes.find((s) => s.toLowerCase().includes(cup.size.toLowerCase())) || availableSizes[0];
    }
    return availableSizes[0];
  });

  // Pasangan Tutup (Lid) Resmi IndoPack
  // Tutup yang cocok dikirim app dari master stok; daftar bawaan bila belum ada.
  const availableLids =
    Array.isArray(cup.lids) && cup.lids.length > 0
      ? [...cup.lids, "Tanpa Tutup"]
      : ["Flat Lid 95mm (Datar)", "Dome Lid 95mm (Cembung)", "Strawless Lid 95mm", "Tanpa Tutup"];

  // Spesifikasi per ukuran dari master stok (tanpa harga; harga lewat penawaran WA).
  const spekUkuran = (cup.spek && cup.spek[selectedSize]) || null;
  const [selectedLid, setSelectedLid] = useState(availableLids[0]);

  // Pilihan Sedotan: yang dipasangkan admin di app (Etalase > Pasangan); daftar bawaan bila belum ada.
  const warnaSedotan = (n) => {
    const t = n.toLowerCase();
    if (t.includes("hijau")) return "#16a34a";
    if (t.includes("hitam")) return "#0f172a";
    if (t.includes("merah")) return "#b91c1c";
    if (t.includes("kertas") || t.includes("paper")) return "#d6b98c";
    return "#cbd5e1";
  };
  const availableStraws = [
    ...(Array.isArray(cup.straws) && cup.straws.length > 0
      ? cup.straws.map((n) => ({ id: n, name: n, color: warnaSedotan(n), label: n }))
      : [
          { id: "boba-hijau", name: "Sedotan Boba Hijau (12mm)", color: "#16a34a", label: "Hijau Boba (12mm)" },
          { id: "bening", name: "Sedotan Bening Steril (5mm)", color: "#cbd5e1", label: "Bening Steril (5mm)" },
          { id: "hitam", name: "Sedotan Hitam Cafe (5mm)", color: "#0f172a", label: "Hitam Cafe (5mm)" },
        ]),
    { id: "tanpa", name: "Tanpa Sedotan", color: "#94a3b8", label: "Tanpa Sedotan" },
  ];
  const [selectedStraw, setSelectedStraw] = useState(availableStraws[0].name);

  // MOQ & Kuantiti
  const minQty = useMemo(() => {
    const match = (cup.moq || "").match(/\d[\d.]*/);
    if (match) {
      const num = parseInt(match[0].replace(/\./g, ""), 10);
      return isNaN(num) || num <= 0 ? 500 : num;
    }
    return 500;
  }, [cup.moq]);

  const [quantity, setQuantity] = useState(minQty);
  const step = 250;
  const handleDec = () => setQuantity((prev) => Math.max(minQty, prev - step));
  const handleInc = () => setQuantity((prev) => prev + step);

  // Pesan WhatsApp terformat langsung
  const waText = encodeURIComponent(
    `Halo IndoPack Lestari, saya ingin pesan cetak cup custom:\n\n` +
    `• Produk: ${cup.name}\n` +
    `• Ukuran: ${selectedSize}\n` +
    `• Material: ${cup.material || "PP Food Grade"}\n` +
    `• Pasangan Tutup: ${selectedLid}\n` +
    `• Pilihan Sedotan: ${selectedStraw}\n` +
    `• Jumlah Pesanan: ${quantity.toLocaleString('id-ID')} pcs\n\n` +
    `Mohon info penawaran harga resmi dan langkah pemesanan selanjutnya. Terima kasih!`
  );
  const waUrl = `https://wa.me/6285228107178?text=${waText}`;

  return (
    <div className="min-h-screen w-full bg-slate-50 font-sans text-slate-800 text-base pb-24">
      
      {/* Top Header & Tombol Kembali */}
      <div className="bg-white border-b border-slate-200">
        <div className="max-w-[1300px] mx-auto px-4 sm:px-6 lg:px-8 py-4 sm:py-5 flex items-center justify-between">
          <button
            type="button"
            onClick={onBack}
            className="cursor-pointer inline-flex items-center gap-2 text-sm sm:text-base font-bold text-slate-700 hover:text-red-700 transition-colors group"
          >
            <ArrowLeft className="w-5 h-5 transition-transform group-hover:-translate-x-1" />
            <span>Kembali ke Katalog Produk</span>
          </button>
          <span className="text-xs font-semibold text-slate-400 hidden sm:inline">
            IndoPack Kemasan Custom
          </span>
        </div>
      </div>

      {/* Main Grid: Kiri Galeri Foto Cup & Tutup, Kanan Pilihan Spesifikasi & Tombol Pesan Langsung WA */}
      <div className="max-w-[1300px] mx-auto px-4 sm:px-6 lg:px-8 py-8 sm:py-12">
        <div className="grid lg:grid-cols-12 gap-8 lg:gap-12 items-start">
          
          {/* KOLOM KIRI (lg:col-span-5): Kontainer Kotak Foto Produk Asli (Bisa 2-3 Foto) + Foto Tutup Cup */}
          <div className="lg:col-span-5 flex flex-col items-center">
            <DynamicCupPreview
              cup={cup}
              selectedSize={selectedSize}
              onSelectSize={setSelectedSize}
              availableSizes={availableSizes}
              selectedLid={selectedLid}
              selectedStraw={selectedStraw}
              allCups={allCups}
            />

            {/* Kotak Jaminan Mutu & Standar Pangan */}
            <div className="w-full mt-6 rounded-2xl bg-white border border-slate-200 p-5 space-y-3 text-xs text-slate-600 shadow-xs">
              <div className="flex items-center gap-2.5 text-slate-800 font-bold">
                <ShieldCheck className="w-4 h-4 text-red-700 shrink-0" />
                <span>Food Grade &amp; Higienis Standar Minuman</span>
              </div>
              <div className="flex items-center gap-2.5 text-slate-800 font-bold">
                <Sparkles className="w-4 h-4 text-red-700 shrink-0" />
                <span>Hasil Cetak Sablon Tajam, Presisi &amp; Anti Luntur</span>
              </div>
              <div className="flex items-center gap-2.5 text-slate-800 font-bold">
                <Layers className="w-4 h-4 text-red-700 shrink-0" />
                <span>Bisa Dipress Sealer Maupun Tutup Lid Khusus</span>
              </div>
            </div>
          </div>

          {/* KOLOM KANAN (lg:col-span-7): Detail Spesifikasi & Pilihan IndoPack */}
          <div className="lg:col-span-7 flex flex-col gap-6 bg-white p-6 sm:p-8 rounded-3xl border border-slate-200 shadow-xs">
            
            {/* Header Produk */}
            <div>
              <div className="flex items-center gap-2 mb-2.5">
                <span className="text-xs font-bold text-red-700 bg-red-50 border border-red-200 px-3 py-1 rounded-full uppercase tracking-wider">
                  {cup.material || "PP Food Grade"}
                </span>
                {cup.tag && (
                  <span className="text-xs font-bold text-white bg-red-700 px-3 py-1 rounded-full shadow-xs">
                    {cup.tag}
                  </span>
                )}
              </div>

              <h1 className="text-2xl sm:text-3xl lg:text-4xl font-black text-slate-900 tracking-tight">
                {cup.name}
              </h1>
              
              <p className="mt-2 text-xs sm:text-sm text-slate-500 font-medium">
                Minimal pemesanan mulai dari <span className="font-bold text-slate-800">{minQty.toLocaleString('id-ID')} pcs</span>
              </p>

              <p className="mt-3 text-xs sm:text-sm text-slate-600 leading-relaxed">
                {cup.desc || "Cup berkualitas tinggi food grade untuk kebutuhan cafe, coffee shop, & UMKM minuman kekinian. Tahan panas/dingin dan presisi mesin sealer."}
              </p>

              {/* Status & Mutu Layanan */}
              <div className="mt-4 flex flex-wrap items-center gap-2.5 pt-3 border-t border-slate-100">
                <span className="text-xs font-bold text-emerald-800 bg-emerald-50 border border-emerald-200 px-3.5 py-1.5 rounded-full flex items-center gap-1.5">
                  <ShieldCheck className="w-4 h-4 text-emerald-600" /> Standar Food Grade Minuman
                </span>
                <span className="text-xs font-bold text-red-700 bg-red-50 border border-red-200 px-3.5 py-1.5 rounded-full">
                  Cetak Sablon Presisi Full Color
                </span>
              </div>
            </div>

            {/* 1. Pilihan Ukuran Cup */}
            <div>
              <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block mb-2">
                1. Pilih Ukuran Cup
              </label>
              <div className="flex flex-wrap gap-2">
                {availableSizes.map((sz) => {
                  const isActive = selectedSize === sz;
                  return (
                    <button
                      key={sz}
                      type="button"
                      onClick={() => setSelectedSize(sz)}
                      className={`cursor-pointer px-4 py-2 rounded-xl text-xs sm:text-sm font-bold transition-all shadow-xs ${
                        isActive
                          ? "bg-red-700 text-white border-2 border-red-700 shadow-md"
                          : "bg-white text-slate-700 border border-slate-200 hover:border-red-300 hover:text-red-700"
                      }`}
                    >
                      {sz}
                    </button>
                  );
                })}
              </div>
            </div>

            {/* Spesifikasi ukuran terpilih (dari master stok Indopack) */}
            {spekUkuran && (
              <div>
                <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block mb-2">
                  Spesifikasi {selectedSize}
                </label>
                <dl className="grid grid-cols-[auto_1fr] gap-x-4 gap-y-2 text-xs sm:text-sm bg-slate-50 border border-slate-200 rounded-2xl p-4">
                  {Object.entries(spekUkuran).map(([label, nilai]) => (
                    <div key={label} className="contents">
                      <dt className="text-slate-500">{label}</dt>
                      <dd className="font-semibold text-slate-800 break-words">{nilai}</dd>
                    </div>
                  ))}
                </dl>
              </div>
            )}

            {/* 2. Pasangan Tutup (Lid) */}
            <div>
              <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block mb-2">
                2. Pasangan Tutup (Lid)
              </label>
              <div className="flex flex-wrap gap-2">
                {availableLids.map((lid) => {
                  const isActive = selectedLid === lid;
                  return (
                    <button
                      key={lid}
                      type="button"
                      onClick={() => setSelectedLid(lid)}
                      className={`cursor-pointer px-4 py-2 rounded-xl text-xs sm:text-sm font-bold transition-all shadow-xs ${
                        isActive
                          ? "bg-red-700 text-white border-2 border-red-700 shadow-md"
                          : "bg-white text-slate-700 border border-slate-200 hover:border-red-300 hover:text-red-700"
                      }`}
                    >
                      {lid}
                    </button>
                  );
                })}
              </div>
            </div>

            {/* 3. Pilihan Sedotan */}
            <div>
              <label className="text-xs font-bold text-slate-800 uppercase tracking-wider block mb-2">
                3. Pilihan Sedotan
              </label>
              <div className="flex flex-wrap gap-2">
                {availableStraws.map((st) => {
                  const isActive = selectedStraw === st.name;
                  return (
                    <button
                      key={st.id}
                      type="button"
                      onClick={() => setSelectedStraw(st.name)}
                      className={`cursor-pointer px-4 py-2 rounded-xl text-xs sm:text-sm font-bold transition-all shadow-xs flex items-center gap-2 ${
                        isActive
                          ? "bg-red-700 text-white border-2 border-red-700 shadow-md"
                          : "bg-white text-slate-700 border border-slate-200 hover:border-red-300 hover:text-red-700"
                      }`}
                    >
                      <span className="w-2.5 h-2.5 rounded-full shrink-0" style={{ backgroundColor: st.color }} />
                      <span>{st.label}</span>
                    </button>
                  );
                })}
              </div>
            </div>

            {/* 4. Jumlah Pesanan & Tombol Pesan Langsung ke WhatsApp (Kompak, Proporsional & Rapi) */}
            <div className="p-4 sm:p-4.5 rounded-2xl bg-slate-50/80 border border-slate-200 flex flex-col sm:flex-row sm:items-center justify-between gap-3 sm:gap-4">
              <div className="flex items-center gap-3">
                <span className="text-xs text-slate-600 font-bold uppercase tracking-wider">
                  Jumlah:
                </span>
                <div className="flex items-center gap-1.5">
                  <button
                    type="button"
                    onClick={handleDec}
                    disabled={quantity <= minQty}
                    className="cursor-pointer p-1.5 rounded-lg bg-white border border-slate-200 hover:border-red-300 hover:text-red-700 text-slate-700 disabled:opacity-30 disabled:cursor-not-allowed transition-colors shadow-2xs"
                    title={`Kurangi ${step} pcs`}
                  >
                    <Minus className="w-3.5 h-3.5" />
                  </button>
                  <span className="w-24 text-center font-bold text-xs sm:text-sm text-slate-900 bg-white border border-slate-200 py-1.5 px-2 rounded-lg shadow-2xs">
                    {quantity.toLocaleString('id-ID')} pcs
                  </span>
                  <button
                    type="button"
                    onClick={handleInc}
                    className="cursor-pointer p-1.5 rounded-lg bg-white border border-slate-200 hover:border-red-300 hover:text-red-700 text-slate-700 transition-colors shadow-2xs"
                    title={`Tambah ${step} pcs`}
                  >
                    <Plus className="w-3.5 h-3.5" />
                  </button>
                </div>
              </div>

              {/* Tombol Pesan Kompak & Proporsional Langsung ke WhatsApp */}
              <a
                href={waUrl}
                target="_blank"
                rel="noopener noreferrer"
                className="cursor-pointer inline-flex items-center justify-center gap-2 px-5 py-2.5 rounded-full bg-red-700 hover:bg-red-800 text-white font-bold text-xs sm:text-sm transition-all shadow-sm hover:shadow hover:-translate-y-0.5 text-center"
              >
                <ShoppingCart className="w-4 h-4" />
                <span>Pesan via WhatsApp</span>
              </a>
            </div>

          </div>
        </div>
      </div>

    </div>
  );
}

// ------------------------------------------------------------------------------------------------
// DYNAMIC CUP PREVIEW (KONTAINER KOTAK SESUAI TEMPLATE INDOPACK & KARTU LIST KATALOG)
// - Mendukung preview 2-3 foto produk dengan galeri & tombol navigasi
// - Kontainer foto Tutup Cup menggunakan dimensi & bentuk kotak yang sama persis dengan kontainer cup
// ------------------------------------------------------------------------------------------------
function DynamicCupPreview({
  cup,
  selectedSize = "16 oz",
  onSelectSize,
  availableSizes = [],
  selectedLid,
  selectedStraw,
  allCups = [],
}) {
  // Peta foto spesifik per ukuran cup agar setiap ukuran (12 oz, 14 oz, 16 oz, 18 oz, 22 oz) memiliki foto yang sesuai
  const sizePhotoMap = useMemo(() => {
    const map = { ...sizePresetImages };

    // Jika ada produk lain di katalog dengan ukuran spesifik, gunakan fotonya jika berbeda
    const usedUrls = new Set(Object.values(map));
    if (Array.isArray(allCups)) {
      allCups.forEach((p) => {
        if (p && p.size && p.img && !usedUrls.has(p.img)) {
          map[p.size] = p.img;
          usedUrls.add(p.img);
        }
      });
    }

    // Jika produk ini memiliki sizeImages dari admin, prioritaskan (pastikan tiap ukuran tetap unik)
    if (cup.sizeImages && typeof cup.sizeImages === "object") {
      Object.entries(cup.sizeImages).forEach(([sz, url]) => {
        if (url) map[sz] = url;
      });
    }

    // Jika foto utama produk (cup.img) adalah foto custom yang berbeda dari preset ukuran lain, pasang ke ukuran utama cup
    if (cup.size && cup.img && !Object.entries(map).some(([k, v]) => k !== cup.size && v === cup.img)) {
      map[cup.size] = cup.img;
    }

    return map;
  }, [cup, allCups]);

  const activeSizePhoto = sizePhotoMap[selectedSize] || sizePresetImages[selectedSize] || cup.img || "/assets/cup_16oz.jpeg";

  // Susun 2-3 foto untuk galeri produk (Foto 1 selalu mengikuti ukuran cup yang sedang dipilih)
  const cupPhotos = useMemo(() => {
    const list = [activeSizePhoto];
    if (cup.img2 && !list.includes(cup.img2)) list.push(cup.img2);
    if (cup.img3 && !list.includes(cup.img3)) list.push(cup.img3);
    if (Array.isArray(cup.images)) {
      cup.images.forEach((im) => {
        if (im && !list.includes(im)) list.push(im);
      });
    }
    // Sediakan foto sudut pelengkap agar galeri tetap menampilkan 3 foto
    const fallbacks = ["/assets/cup1.jpeg", "/assets/cup2.jpeg", "/assets/cup3.jpeg", "/assets/cup4.jpeg"];
    for (const fb of fallbacks) {
      if (list.length >= 3) break;
      if (!list.includes(fb)) list.push(fb);
    }
    return list.slice(0, 3);
  }, [cup, activeSizePhoto]);

  const [activePhotoIdx, setActivePhotoIdx] = useState(0);

  // Otomatis kembali ke Foto 1 (foto ukuran terpilih) setiap kali user mengganti ukuran cup
  useEffect(() => {
    setActivePhotoIdx(0);
  }, [selectedSize]);

  // Ambil foto real untuk tutup cup
  const getLidPhoto = (lid) => {
    if (cup.lidImg) return cup.lidImg;
    const lower = (lid || "").toLowerCase();
    if (lower.includes("dome") || lower.includes("cembung")) return "/assets/lid_dome.jpeg";
    if (lower.includes("strawless")) return "/assets/lid_strawless.jpeg";
    return "/assets/lid_flat.jpeg";
  };

  return (
    <div className="w-full flex flex-col items-center">
      
      {/* 1. KONTAINER FOTO UTAMA CUP (aspect-[4/3] rounded-2xl border border-slate-200 overflow-hidden) */}
      <div className="relative aspect-[4/3] w-full rounded-2xl border border-slate-200 bg-gradient-to-br from-red-50 to-white overflow-hidden shadow-sm group">
        <div className="absolute top-4 left-4 z-10 flex items-center gap-1.5">
          {cup.tag && (
            <span className="rounded-full bg-red-700 text-white text-xs font-bold px-3 py-1.5 shadow-sm">
              {cup.tag}
            </span>
          )}
          <span
            data-testid="active-size-badge"
            className="rounded-full bg-slate-900/90 backdrop-blur-sm text-white text-xs font-bold px-3 py-1.5 shadow-sm"
          >
            Ukuran: {selectedSize}
          </span>
        </div>
        
        <span className="absolute top-4 right-4 z-10 rounded-full bg-white/95 backdrop-blur-sm border border-slate-200 text-slate-800 text-xs font-bold px-3 py-1.5 shadow-xs">
          {cup.material || "PP Food Grade"}
        </span>

        {/* Gambar Cup Full Dimensi Sesuai Ukuran yang Dipilih */}
        <img
          data-testid="main-cup-photo"
          src={cupPhotos[activePhotoIdx] || activeSizePhoto}
          alt={`${cup.name} Ukuran ${selectedSize} foto ${activePhotoIdx + 1}`}
          className="w-full h-full object-cover transition-all duration-300"
        />

        {/* Navigasi Kiri / Kanan jika ada 2-3 foto */}
        {cupPhotos.length > 1 && (
          <>
            <button
              type="button"
              onClick={() => setActivePhotoIdx((prev) => (prev === 0 ? cupPhotos.length - 1 : prev - 1))}
              className="cursor-pointer absolute left-3 top-1/2 -translate-y-1/2 p-2 rounded-full bg-white/80 hover:bg-white text-slate-800 shadow-md backdrop-blur transition-all"
              title="Foto sebelumnya"
            >
              <ChevronLeft className="w-4 h-4" />
            </button>
            <button
              type="button"
              onClick={() => setActivePhotoIdx((prev) => (prev === cupPhotos.length - 1 ? 0 : prev + 1))}
              className="cursor-pointer absolute right-3 top-1/2 -translate-y-1/2 p-2 rounded-full bg-white/80 hover:bg-white text-slate-800 shadow-md backdrop-blur transition-all"
              title="Foto berikutnya"
            >
              <ChevronRight className="w-4 h-4" />
            </button>
            <div className="absolute bottom-3 left-1/2 -translate-x-1/2 bg-black/60 backdrop-blur-sm px-2.5 py-1 rounded-full text-[11px] font-bold text-white shadow">
              {activePhotoIdx + 1} / {cupPhotos.length} • {selectedSize}
            </div>
          </>
        )}
      </div>

      {/* 2. THUMBNAIL GALERI 2-3 FOTO */}
      {cupPhotos.length > 1 && (
        <div className="grid grid-cols-3 gap-2.5 w-full mt-3">
          {cupPhotos.map((src, idx) => (
            <button
              key={`${selectedSize}-${idx}`}
              type="button"
              onClick={() => setActivePhotoIdx(idx)}
              className={`cursor-pointer relative aspect-[4/3] rounded-xl overflow-hidden border-2 transition-all ${
                activePhotoIdx === idx
                  ? "border-red-700 ring-2 ring-red-100 shadow-sm"
                  : "border-slate-200 opacity-70 hover:opacity-100 hover:border-slate-300"
              }`}
            >
              <img src={src} alt={`Thumbnail ${idx + 1}`} className="w-full h-full object-cover" />
              <span className="absolute bottom-1 right-1 text-[9px] font-bold px-1.5 py-0.5 rounded bg-black/60 text-white">
                {idx === 0 ? ` Cup ${selectedSize}` : `Sudut ${idx + 1}`}
              </span>
            </button>
          ))}
        </div>
      )}

      {/* 3. KONTAINER FOTO TUTUP CUP (BENTUK & UKURAN SAMA PERSIS DENGAN CUP, REAL FOTO BUKAN IKON) */}
      {selectedLid && selectedLid !== "Tanpa Tutup" && (
        <div className="w-full mt-6">
          <div className="flex items-center justify-between mb-2">
            <span className="text-xs font-bold text-slate-800 uppercase tracking-wider flex items-center gap-1.5">
              <Layers className="w-4 h-4 text-red-700" /> Foto Tutup Cup ({selectedLid})
            </span>
            <span className="text-[11px] font-semibold text-emerald-700 bg-emerald-50 border border-emerald-200 px-2.5 py-0.5 rounded-full">
              Food Grade 95mm
            </span>
          </div>
          <div className="relative aspect-[4/3] w-full rounded-2xl border border-slate-200 bg-gradient-to-br from-red-50 to-white overflow-hidden shadow-sm">
            <span className="absolute top-3 left-3 z-10 rounded-full bg-red-700 text-white text-xs font-bold px-3 py-1 shadow-sm">
              Pasangan Tutup
            </span>
            <span className="absolute top-3 right-3 z-10 rounded-full bg-white/95 backdrop-blur-sm border border-slate-200 text-slate-800 text-xs font-bold px-3 py-1 shadow-xs">
              {selectedLid}
            </span>
            <img
              src={getLidPhoto(selectedLid)}
              alt={`Tutup ${selectedLid}`}
              className="w-full h-full object-cover transition-transform duration-500 hover:scale-105"
            />
          </div>
        </div>
      )}

      {/* 4. KONTAINER FOTO SEDOTAN (JIKA DIPILIH, BENTUK SAMA DENGAN CUP) */}
      {selectedStraw && selectedStraw !== "Tanpa Sedotan" && (
        <div className="w-full mt-5">
          <div className="flex items-center justify-between mb-2">
            <span className="text-xs font-bold text-slate-800 uppercase tracking-wider flex items-center gap-1.5">
              <Sparkles className="w-4 h-4 text-red-700" /> Foto Sedotan ({selectedStraw})
            </span>
            <span className="text-[11px] font-semibold text-emerald-700 bg-emerald-50 border border-emerald-200 px-2.5 py-0.5 rounded-full">
              Steril &amp; Higienis
            </span>
          </div>
          <div className="relative aspect-[4/3] w-full rounded-2xl border border-slate-200 bg-gradient-to-br from-red-50 to-white overflow-hidden shadow-sm">
            <span className="absolute top-3 left-3 z-10 rounded-full bg-red-700 text-white text-xs font-bold px-3 py-1 shadow-sm">
              Pilihan Sedotan
            </span>
            <span className="absolute top-3 right-3 z-10 rounded-full bg-white/95 backdrop-blur-sm border border-slate-200 text-slate-800 text-xs font-bold px-3 py-1 shadow-xs">
              {selectedStraw}
            </span>
            <img
              src="/assets/straws.jpeg"
              alt={`Sedotan ${selectedStraw}`}
              className="w-full h-full object-cover transition-transform duration-500 hover:scale-105"
            />
          </div>
        </div>
      )}

    </div>
  );
}
