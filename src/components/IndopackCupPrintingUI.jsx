import { urlKecil } from "../utils/gambar";
import { useState, useEffect } from "react";
import { getLiveBrands, getLiveProducts, syncAllBrands, syncAllProducts } from "../utils/api";
import { Link } from "react-router-dom";
import { defaultInitialProducts, defaultInitialBrands, sizePresetImages } from "./AdminDashboard";
import {
  Search,
  ShoppingCart,
  Menu,
  X,
  Leaf,
  Truck,
  ShieldCheck,
  MessageCircle,
  MousePointerClick,
  HandCoins,
  PenTool,
  ClipboardCheck,
  PackageSearch,
  Printer,
  ChevronRight,
  Sparkles,
  Eye,
  Star,
  MapPin,
  Coffee,
  Lock,
} from "lucide-react";
import logoIpl from "../assets/logo_ipl.png";
import bck from "../assets/bck.jpeg";
import heroCups from "../assets/hero_cups.png";
import cup1 from "../assets/cup1.jpeg";
import cup2 from "../assets/cup2.jpeg";
import cup3 from "../assets/cup3.jpeg";

const brands = [];

const cupSizes = [];

const materials = [
  { name: "PP Cup Bening", note: "Food grade, tahan dingin & panas ringan" },
  { name: "Paper Cup", note: "Ramah lingkungan, mudah didaur ulang" },
  { name: "PP Cup Dof", note: "Tampilan matte premium untuk branding" },
];

const steps = [
  {
    icon: MousePointerClick,
    title: "1. Pilih Produk",
    desc: "Tentukan PRODUK yang ingin dipesan (UKURAN, JUMLAH, & DESAIN).",
  },
  {
    icon: HandCoins,
    title: "2. Negosiasi Harga",
    desc: "Hubungi tim Sales kami untuk mendapatkan PENAWARAN HARGA terbaik.",
  },
  {
    icon: PenTool,
    title: "3. Kustomisasi Desain",
    desc: "Kirim desain kemasan dalam format AI/Vector. Proses pembuatan MOCKUP memakan waktu 2-5 hari kerja.",
  },
  {
    icon: ClipboardCheck,
    title: "4. Purchase Order",
    desc: "PO dibuat setelah desain DISETUJUI, dan bukti pembayaran DP telah dikirim.",
  },
  {
    icon: PackageSearch,
    title: "5. Proses Pesanan",
    desc: "Pesanan diproses dalam ±30 HARI KERJA tergantung jumlah dan jenis produk yang dipesan*.",
  },
  {
    icon: Truck,
    title: "6. Pengiriman Produk",
    desc: "Setelah pembayaran DITERIMA, produk akan DIKIRIM ke alamat Anda.",
  },
];

function Logo({ compact = false, plain = false }) {
  return (
    <div className="flex items-center shrink-0">
      {plain ? (
        <img
          src={logoIpl}
          alt="IndoPack Lestari"
          className="h-10 sm:h-12 md:h-16 w-auto object-contain max-w-[160px] sm:max-w-[200px]"
        />
      ) : (
        <div className="bg-white rounded-2xl px-3 sm:px-4 py-1.5 sm:py-2 shadow-sm">
          <img
            src={logoIpl}
            alt="IndoPack Lestari"
            className={`${compact ? "h-8 sm:h-10" : "h-10 sm:h-14"} w-auto object-contain max-w-[140px] sm:max-w-[180px]`}
          />
        </div>
      )}
    </div>
  );
}

const isDummyProduct = (p) => {
  if (!p) return true;
  if (p.isDummy === true) return true;
  if (p.id === 1 || p.id === 2 || p.id === 3 || p.id === 4 || p.id === 5 || p.id === 6) return true;
  if (typeof p.id === "string") {
    if (p.id.startsWith("dummy-") || p.id.startsWith("prod-pp-") || p.id.startsWith("prod-pet-") || p.id.startsWith("prod-paper-")) {
      return true;
    }
  }
  return false;
};

function CupCard({ c }) {
  const cardSizes = Array.isArray(c.sizes) && c.sizes.length >= 2
    ? c.sizes
    : ["12 oz", "14 oz", "16 oz", "18 oz", "22 oz"];
  const [selectedCardSize, setSelectedCardSize] = useState(
    c.size && cardSizes.includes(c.size) ? c.size : cardSizes[0]
  );

  const activePhoto =
    (c.sizeImages && c.sizeImages[selectedCardSize]) ||
    (selectedCardSize === c.size && c.img && !Object.entries(sizePresetImages).some(([k, v]) => k !== selectedCardSize && v === c.img)
      ? c.img
      : sizePresetImages[selectedCardSize]) ||
    c.img;

  return (
    <div className="group relative flex flex-col rounded-2xl bg-white border border-slate-200 overflow-hidden hover:shadow-lg hover:-translate-y-0.5 hover:border-red-200 transition-all duration-300">
      <div className="relative aspect-[16/10] sm:aspect-[4/3] bg-gradient-to-br from-red-50 to-white overflow-hidden">
        {c.tag && (
          <span className="absolute top-3 left-3 sm:top-4 sm:left-4 z-10 rounded-full bg-red-700 text-white text-xs sm:text-sm font-semibold px-2.5 py-1 sm:px-3 sm:py-1.5 shadow">
            {c.tag}
          </span>
        )}
        <span className="absolute top-3 right-3 sm:top-4 sm:right-4 z-10 rounded-full bg-slate-900/90 text-white text-xs font-bold px-2.5 py-1 shadow">
          Ukuran: {selectedCardSize}
        </span>
        <img
          src={urlKecil(activePhoto, 800)}
          alt={`Cup ${selectedCardSize} ${c.name || ""}`}
          className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-300"
        />
      </div>
      <div className="flex flex-col gap-2 p-4 sm:p-6 flex-1 justify-between">
        <div>
          <div className="flex items-center justify-between mb-1">
            <span className="text-xs font-bold text-red-700 uppercase tracking-wider">{c.material || "PP Food Grade"}</span>
          </div>
          <h3 className="font-display font-bold text-lg sm:text-xl text-slate-900">{c.name || selectedCardSize}</h3>
          <p className="text-sm text-slate-500 leading-snug mt-1">{c.desc}</p>
          {/* Pilihan Ukuran Cup Langsung Ganti Foto */}
          <div className="mt-3">
            <span className="text-[11px] font-bold text-slate-500 uppercase tracking-wider block mb-1.5">
              Pilih Ukuran Cup:
            </span>
            <div className="flex flex-wrap gap-1.5">
              {cardSizes.map((sz) => {
                const isSel = selectedCardSize === sz;
                return (
                  <button
                    key={sz}
                    type="button"
                    onClick={() => setSelectedCardSize(sz)}
                    className={`cursor-pointer px-2.5 py-1 rounded-lg text-xs font-bold transition-all ${
                      isSel
                        ? "bg-red-700 text-white shadow-xs"
                        : "bg-slate-100 text-slate-700 hover:bg-red-50 hover:text-red-700"
                    }`}
                  >
                    {sz}
                  </button>
                );
              })}
            </div>
          </div>
        </div>
        <div>
          <div className="flex items-center justify-between mt-3 pt-3 border-t border-slate-100">
            <span className="text-xs sm:text-sm font-semibold text-slate-400">{c.moq || "MOQ 1.000 pcs"}</span>
            <span className="text-xs font-bold text-red-700 bg-red-50 border border-red-200 px-3 py-1 rounded-full">Custom Sablon</span>
          </div>
          <Link
            to={c.id ? `/katalog?product=${c.id}&size=${encodeURIComponent(selectedCardSize)}` : "/katalog"}
            className="mt-3 w-full flex items-center justify-center gap-2 rounded-full bg-red-700 hover:bg-red-800 text-white text-sm sm:text-base font-semibold py-3 cursor-pointer transition-colors shadow-sm"
          >
            <ShoppingCart className="h-4 w-4 sm:h-5 sm:w-5" />
            Pesan Cup ({selectedCardSize})
          </Link>
        </div>
      </div>
    </div>
  );
}

function BrandLogoTile({ b }) {
  const [imgError, setImgError] = useState(false);
  const [cleanedLogo, setCleanedLogo] = useState(b.logo);

  useEffect(() => {
    if (!b.logo) {
      setCleanedLogo("");
      return;
    }
    // Jika format SVG, biasanya sudah transparan alami
    if (b.logo.endsWith && b.logo.endsWith(".svg")) {
      setCleanedLogo(b.logo);
      return;
    }

    const img = new Image();
    img.crossOrigin = "anonymous";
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
        let hasLightBg = false;

        for (let y = 0; y < canvas.height; y++) {
          for (let x = 0; x < canvas.width; x++) {
            const idx = (y * canvas.width + x) * 4;
            const r = data[idx];
            const g = data[idx + 1];
            const bVal = data[idx + 2];
            const a = data[idx + 3];

            // Deteksi warna background putih / off-white / shadow vignette
            if (a > 0 && r > 230 && g > 230 && bVal > 230) {
              data[idx + 3] = 0; // Ubah jadi transparan
              hasLightBg = true;
            } else if (a > 20) {
              hasContent = true;
              if (x < minX) minX = x;
              if (x > maxX) maxX = x;
              if (y < minY) minY = y;
              if (y > maxY) maxY = y;
            }
          }
        }

        // Jika terdeteksi background putih/frame, pangkas pas logo (auto-crop)
        if (hasLightBg && hasContent && maxX > minX && maxY > minY) {
          ctx.putImageData(imgData, 0, 0);
          const cropW = maxX - minX + 1;
          const cropH = maxY - minY + 1;
          const cropCanvas = document.createElement("canvas");
          cropCanvas.width = cropW;
          cropCanvas.height = cropH;
          const cropCtx = cropCanvas.getContext("2d");
          cropCtx.drawImage(canvas, minX, minY, cropW, cropH, 0, 0, cropW, cropH);
          setCleanedLogo(cropCanvas.toDataURL("image/png"));
        } else {
          setCleanedLogo(b.logo);
        }
      } catch (err) {
        setCleanedLogo(b.logo);
      }
    };
    img.onerror = () => setCleanedLogo(b.logo);
    img.src = b.logo;
  }, [b.logo]);

  return (
    <div className="group flex items-center justify-center transition-all duration-300 hover:scale-105 cursor-default">
      {cleanedLogo && !imgError ? (
        <img
          src={cleanedLogo}
          alt={b.name}
          title={b.name + (b.type ? ` - ${b.type}` : "")}
          onError={() => setImgError(true)}
          className="h-16 sm:h-24 md:h-28 w-auto max-w-[200px] sm:max-w-[280px] md:max-w-[320px] object-contain mix-blend-multiply opacity-95 group-hover:opacity-100 transition-all duration-300"
        />
      ) : (
        <span className="font-display font-black text-xl sm:text-2xl md:text-3xl text-slate-800 tracking-tight group-hover:text-red-700 transition-colors">
          {b.name}
        </span>
      )}
    </div>
  );
}

export default function IndopackCupPrintingUI() {
  const [menuOpen, setMenuOpen] = useState(false);
  const [liveBrands, setLiveBrands] = useState(() => {
    try {
      const saved = localStorage.getItem("indopack_custom_brands");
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
          const filtered = parsed.filter(
            (b) => b && b.active !== false && !dummyNames.includes(b.name) && !String(b.id).match(/^b[1-8]$/)
          );
          if (filtered.length > 0) return filtered;
        }
      }
    } catch (e) {}
    return defaultInitialBrands;
  });

  const [liveProducts, setLiveProducts] = useState(() => {
    try {
      const saved = localStorage.getItem("indopack_custom_products");
      if (saved) {
        const parsed = JSON.parse(saved);
        if (Array.isArray(parsed) && parsed.length > 0) {
          const realOnly = parsed.filter((p) => p && p.active !== false && !isDummyProduct(p));
          if (realOnly.length > 0) return realOnly;
        }
      }
    } catch (e) {}
    return defaultInitialProducts;
  });

  // Sinkronisasi otomatis dua arah (LocalStorage Laptop <-> Cloud Firestore API <-> HP)
  useEffect(() => {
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

    async function loadAndSyncAll() {
      // 1. Sinkronisasi Brands (Logo Customer)
      try {
        let localBrands = [];
        try {
          const savedB = localStorage.getItem("indopack_custom_brands");
          if (savedB) {
            const parsedB = JSON.parse(savedB);
            if (Array.isArray(parsedB)) {
              localBrands = parsedB.filter(
                (b) => b && b.active !== false && !dummyNames.includes(b.name) && !String(b.id).match(/^b[1-8]$/)
              );
            }
          }
        } catch (_) {}

        const res = await getLiveBrands();
        const apiBrands =
          res && res.success && Array.isArray(res.data)
            ? res.data.filter((b) => b && b.active !== false && !dummyNames.includes(b.name) && !String(b.id).match(/^b[1-8]$/))
            : [];

        const apiIds = new Set(apiBrands.map((b) => String(b.id)));
        const localOnly = localBrands.filter((b) => !apiIds.has(String(b.id)));
        const mergedBrands =
          apiBrands.length > 0 || localBrands.length > 0
            ? [...localOnly, ...apiBrands]
            : defaultInitialBrands;

        setLiveBrands(mergedBrands);
        try {
          localStorage.setItem("indopack_custom_brands", JSON.stringify(mergedBrands));
        } catch (_) {}

        if (localOnly.length > 0 || apiBrands.length === 0) {
          syncAllBrands(mergedBrands).catch(() => {});
        }
      } catch (err) {
        console.warn("Could not load live brands:", err);
      }

      // 2. Sinkronisasi Products (Katalog Cup)
      try {
        let localProds = [];
        try {
          const savedP = localStorage.getItem("indopack_custom_products");
          if (savedP) {
            const parsedP = JSON.parse(savedP);
            if (Array.isArray(parsedP)) {
              localProds = parsedP.filter((p) => p && p.active !== false && !isDummyProduct(p));
            }
          }
        } catch (_) {}

        const prodRes = await getLiveProducts();
        const apiProds =
          prodRes && prodRes.success && Array.isArray(prodRes.data)
            ? prodRes.data.filter((p) => p && p.active !== false && !isDummyProduct(p))
            : [];

        const apiProdIds = new Set(apiProds.map((p) => String(p.id)));
        const localOnlyProds = localProds.filter((p) => !apiProdIds.has(String(p.id)));
        const mergedProds =
          apiProds.length > 0 || localProds.length > 0
            ? [...localOnlyProds, ...apiProds]
            : defaultInitialProducts;

        setLiveProducts(mergedProds);
        try {
          localStorage.setItem("indopack_custom_products", JSON.stringify(mergedProds));
        } catch (_) {}

        if (localOnlyProds.length > 0 || apiProds.length === 0) {
          syncAllProducts(mergedProds).catch(() => {});
        }
      } catch (err) {
        console.warn("Could not load live products:", err);
      }
    }

    loadAndSyncAll();

    const syncFromStorage = () => {
      try {
        const savedProds = localStorage.getItem("indopack_custom_products");
        if (savedProds) {
          const parsed = JSON.parse(savedProds);
          if (Array.isArray(parsed)) {
            const realOnly = parsed.filter((p) => p && p.active !== false && !isDummyProduct(p));
            if (realOnly.length > 0) setLiveProducts(realOnly);
          }
        }
        const savedBrands = localStorage.getItem("indopack_custom_brands");
        if (savedBrands) {
          const parsedB = JSON.parse(savedBrands);
          if (Array.isArray(parsedB)) {
            const cleanB = parsedB.filter(
              (b) => b && b.active !== false && !dummyNames.includes(b.name) && !String(b.id).match(/^b[1-8]$/)
            );
            if (cleanB.length > 0) setLiveBrands(cleanB);
          }
        }
      } catch (e) {}
    };

    window.addEventListener("storage", syncFromStorage);
    window.addEventListener("focus", syncFromStorage);
    return () => {
      window.removeEventListener("storage", syncFromStorage);
      window.removeEventListener("focus", syncFromStorage);
    };
  }, []);

  return (
    <div className="min-h-screen w-full bg-white font-sans text-slate-800 text-base overflow-x-hidden">

      {/* Navbar */}
      <header className="sticky top-0 z-20 bg-white/95 backdrop-blur border-b border-slate-100">
        <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 h-16 sm:h-20 lg:h-24 flex items-center justify-between gap-3 sm:gap-6">
          <div className="flex items-center gap-3 sm:gap-4">
            <button
              className="xl:hidden cursor-pointer p-1.5 -ml-1.5 text-slate-700 hover:text-red-700 transition-colors"
              onClick={() => setMenuOpen((v) => !v)}
              aria-label="Buka menu navigasi"
            >
              {menuOpen ? <X className="h-6 w-6 sm:h-7 sm:w-7" /> : <Menu className="h-6 w-6 sm:h-7 sm:w-7" />}
            </button>

            <Link to="/" className="flex items-center">
              <Logo plain />
            </Link>
          </div>

          <div className="hidden lg:flex flex-1 max-w-md xl:max-w-xl items-center gap-2 bg-slate-50 border border-slate-200 rounded-full px-5 py-2.5 mx-4 focus-within:ring-2 focus-within:ring-red-300">
            <Search className="h-4 w-4 text-slate-400 shrink-0" />
            <input
              type="text"
              placeholder="Cari ukuran cup, material..."
              className="flex-1 bg-transparent outline-none text-sm placeholder:text-slate-400"
            />
          </div>

          <nav className="hidden xl:flex items-center gap-8 text-sm sm:text-base font-semibold">
            <Link to="/katalog" className="hover:text-red-700 transition-colors">Katalog Cup</Link>
            <a href="#cara-pesan" className="hover:text-red-700 transition-colors">Cara Pesan</a>
            <a href="#testimoni" className="hover:text-red-700 transition-colors">Klien Kami</a>
          </nav>

          <div className="flex items-center gap-2 sm:gap-3">
            <Link
              to="/pesan"
              className="rounded-full bg-red-700 hover:bg-red-800 text-white text-xs sm:text-sm md:text-base font-semibold px-4 sm:px-6 py-2 sm:py-2.5 transition-colors shadow-sm whitespace-nowrap"
            >
              Pesan Sekarang
            </Link>
          </div>
        </div>

        {/* Mobile Navigation Drawer */}
        {menuOpen && (
          <div className="xl:hidden border-t border-slate-100 px-5 py-4 flex flex-col gap-3 text-base font-semibold bg-white shadow-lg animate-fade-in">
            <Link to="/katalog" className="py-2 hover:text-red-700 transition-colors" onClick={() => setMenuOpen(false)}>Katalog Cup</Link>
            <a href="#cara-pesan" className="py-2 hover:text-red-700 transition-colors" onClick={() => setMenuOpen(false)}>Cara Pesan</a>
            <a href="#testimoni" className="py-2 hover:text-red-700 transition-colors" onClick={() => setMenuOpen(false)}>Klien Kami</a>
            <Link to="/kontak" className="py-2 hover:text-red-700 transition-colors" onClick={() => setMenuOpen(false)}>Hubungi Kami</Link>
            <Link
              to="/pesan"
              className="mt-2 rounded-full bg-red-700 text-white font-semibold py-3 text-center text-sm"
              onClick={() => setMenuOpen(false)}
            >
              Pesan Cup Custom
            </Link>
          </div>
        )}
      </header>

      {/* Hero */}
      <section className="relative overflow-hidden">
        <div className="absolute inset-0 pointer-events-none">
          <img
            src={bck}
            alt=""
            className="w-full h-full object-cover opacity-10"
          />
          <div className="absolute inset-0 bg-white/70" />
        </div>

        <div className="absolute -right-32 -top-32 h-[18rem] sm:h-[28rem] w-[18rem] sm:w-[28rem] rounded-full bg-red-50 pointer-events-none" />
        <div className="absolute right-10 top-56 h-40 sm:h-56 w-40 sm:w-56 rounded-full bg-red-100/60 pointer-events-none" />

        <div className="relative max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 py-10 sm:py-16 lg:py-24 grid lg:grid-cols-2 gap-10 lg:gap-14 items-center">
          <div>
            <span className="inline-flex items-center gap-1.5 sm:gap-2 text-xs sm:text-sm font-bold tracking-wide bg-red-50 text-red-700 rounded-full px-3 sm:px-4 py-1.5 sm:py-2 mb-4 sm:mb-6">
              <Leaf className="h-3.5 w-3.5 sm:h-4 sm:w-4" /> Cup Printing Custom, Ramah Lingkungan
            </span>
            <h1 className="font-display text-3xl sm:text-4xl md:text-5xl lg:text-6xl font-extrabold leading-[1.15] text-slate-900">
              Cetak Cup Brandingmu Sendiri, <span className="text-red-700">Mulai 1.000 pcs</span>
            </h1>
            <p className="mt-4 sm:mt-6 text-slate-500 text-sm sm:text-base md:text-lg max-w-xl leading-relaxed">
              IndoPack Lestari mencetak paper cup & PP cup custom untuk cafe, brand minuman, dan UMKM — full color, food grade BPOM, kirim ke seluruh Indonesia.
            </p>
            <div className="mt-6 sm:mt-8 flex flex-col sm:flex-row items-stretch sm:items-center gap-3 sm:gap-4">
              <Link
                to="/pesan"
                className="cursor-pointer rounded-full bg-red-700 hover:bg-red-800 transition-colors font-semibold text-sm sm:text-base px-6 sm:px-7 py-3 sm:py-3.5 flex items-center justify-center gap-2 text-white shadow-md text-center"
              >
                <ShoppingCart className="h-4 w-4 sm:h-5 sm:w-5" /> Pesan Sekarang
              </Link>
              <Link
                to="/katalog"
                className="cursor-pointer rounded-full border-2 border-slate-300 hover:border-red-300 hover:text-red-700 transition-colors font-semibold text-sm sm:text-base px-6 sm:px-7 py-3 sm:py-3.5 text-slate-700 text-center"
              >
                Lihat Katalog
              </Link>
            </div>
            <div className="mt-8 sm:mt-10 flex flex-wrap items-center gap-4 sm:gap-8 text-xs sm:text-sm text-slate-500">
              <span className="flex items-center gap-1.5 sm:gap-2"><ShieldCheck className="h-4 w-4 sm:h-5 sm:w-5 text-red-700" /> Food grade &amp; BPOM</span>
              <span className="flex items-center gap-1.5 sm:gap-2"><Truck className="h-4 w-4 sm:h-5 sm:w-5 text-red-700" /> Kirim seluruh Indonesia</span>
            </div>
          </div>

          <div className="relative flex items-center justify-center w-full max-w-md mx-auto lg:max-w-none">
            <div className="relative w-full aspect-[16/10] sm:aspect-[4/3] rounded-[1.5rem] sm:rounded-[2.5rem] overflow-hidden border border-red-200 shadow-xl bg-white">
              <img
                src={heroCups}
                alt="IndoPack Custom Cup Printing"
                className="w-full h-full object-cover"
              />
            </div>
          </div>
        </div>
      </section>

      {/* Trust badges */}
      <section className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 py-6 sm:py-10">
        <div className="grid grid-cols-3 gap-2 sm:gap-6">
          {[
            { icon: ShieldCheck, title: "Food Grade", sub: "Aman untuk pangan & sertifikasi BPOM" },
            { icon: Printer, title: "Full Color Print", sub: "Hasil cetak tajam, presisi & anti luntur" },
            { icon: Truck, title: "Kirim Cepat", sub: "Siap kirim ke seluruh kota Indonesia" },
          ].map(({ icon: Icon, title, sub }) => (
            <div key={title} className="flex flex-col sm:flex-row items-center text-center sm:text-left gap-2 sm:gap-4 rounded-2xl bg-slate-50 border border-slate-100 p-3 sm:p-5">
              <div className="h-11 w-11 sm:h-14 sm:w-14 shrink-0 rounded-xl bg-white border border-red-100 flex items-center justify-center">
                <Icon className="h-5 w-5 sm:h-7 sm:w-7 text-red-700" />
              </div>
              <div>
                <p className="text-sm sm:text-base font-bold text-slate-800">{title}</p>
                <p className="hidden sm:block text-sm text-slate-500 mt-0.5">{sub}</p>
              </div>
            </div>
          ))}
        </div>
      </section>

      {/* Cara pesan */}
      <section id="cara-pesan" className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 py-10 sm:py-16">
        <h2 className="font-display font-bold text-2xl sm:text-3xl text-slate-900 text-center">
          Cara Pesan Cup Custom
        </h2>
        <p className="text-center text-slate-500 text-sm sm:text-base mt-2 mb-8 sm:mb-12">6 langkah mudah dari pemilihan produk sampai cup jadi</p>
        <div className="grid grid-cols-2 lg:grid-cols-3 gap-3 sm:gap-6">
          {steps.map((s) => (
            <div key={s.title} className="flex flex-col items-center text-center rounded-2xl border border-slate-200 p-3.5 sm:p-8 hover:border-red-200 hover:shadow-sm transition-all bg-white">
              <div className="h-10 w-10 sm:h-16 sm:w-16 rounded-xl sm:rounded-2xl bg-red-50 flex items-center justify-center mb-2.5 sm:mb-5">
                <s.icon className="h-5 w-5 sm:h-8 sm:w-8 text-red-700" />
              </div>
              <h3 className="font-display font-bold text-sm sm:text-lg text-slate-900 mb-1 sm:mb-2">{s.title}</h3>
              <p className="text-xs sm:text-sm text-slate-500 leading-relaxed">{s.desc}</p>
            </div>
          ))}
        </div>
      </section>

      {/* Katalog ukuran */}
      <section id="katalog" className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 py-10 sm:py-16">
        <div className="flex flex-col sm:flex-row items-start sm:items-center justify-between gap-4 mb-6 sm:mb-8">
          <div>
            <h2 className="font-display font-bold text-2xl sm:text-3xl text-slate-900">Pilih Ukuran Cup</h2>
            <p className="text-slate-500 text-xs sm:text-base mt-1">Harga per pcs untuk pemesanan cetak custom, sudah termasuk desain full color</p>
          </div>
          <Link
            to="/katalog"
            className="flex cursor-pointer items-center gap-1 rounded-full border-2 border-slate-300 hover:border-red-300 hover:text-red-700 transition-colors font-semibold text-xs sm:text-sm px-4 sm:px-5 py-2 sm:py-2.5 text-slate-700"
          >
            Lihat Semua <ChevronRight className="h-4 w-4" />
          </Link>
        </div>
        {liveProducts.length > 0 ? (
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4 sm:gap-6">
            {liveProducts.slice(0, 3).map((c) => (
              <CupCard key={c.id || c.name} c={c} />
            ))}
          </div>
        ) : (
          <div className="rounded-3xl border border-dashed border-slate-200 p-8 sm:p-12 text-center bg-slate-50/80 max-w-xl mx-auto">
            <p className="text-slate-800 text-base font-bold">Katalog Produk Sedang Disiapkan</p>
            <p className="text-slate-500 text-xs sm:text-sm mt-1">
              Pilihan kemasan dan cup sablon berkualitas tinggi akan segera hadir di halaman ini.
            </p>
          </div>
        )}
      </section>

      {/* Material */}
      <section className="bg-slate-50 py-10 sm:py-16">
        <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10">
          <h2 className="font-display font-bold text-2xl sm:text-3xl text-slate-900 mb-6 sm:mb-8 text-center sm:text-left">Pilihan Material</h2>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-4 sm:gap-6">
            {materials.map((m) => (
              <div key={m.name} className="rounded-2xl bg-white border border-slate-200 p-5 sm:p-6 flex items-start gap-3 sm:gap-4 hover:border-red-200 transition-colors">
                <div className="h-10 w-10 sm:h-12 sm:w-12 shrink-0 rounded-xl bg-red-50 flex items-center justify-center">
                  <Leaf className="h-5 w-5 sm:h-6 sm:w-6 text-red-700" />
                </div>
                <div>
                  <h3 className="font-display font-bold text-sm sm:text-base text-slate-800">{m.name}</h3>
                  <p className="text-xs sm:text-sm text-slate-500 mt-1">{m.note}</p>
                </div>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* Brand Logos Klien & Mitra - Seamless FlexyCup Style */}
      <section id="testimoni" className="py-12 sm:py-16 bg-white">
        <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10">
          <div className="text-center max-w-3xl mx-auto mb-8 sm:mb-12">
            <p className="text-xs sm:text-sm font-extrabold tracking-widest uppercase text-slate-400 mb-2">
              TRUSTED BY THE BEST
            </p>
            <h2 className="font-display font-black text-xl sm:text-3xl text-slate-900 leading-tight">
              Dipercaya 100+ Cafe &amp; Brand Minuman Nusantara
            </h2>
          </div>

          {/* Clean Logos without containers, blending directly into UI */}
          {liveBrands.length > 0 ? (
            <div className="flex flex-wrap items-center justify-center gap-8 sm:gap-14 md:gap-20">
              {liveBrands.map((b) => (
                <BrandLogoTile key={b.id || b.name} b={b} />
              ))}
            </div>
          ) : (
            <div className="text-center py-6">
              <p className="text-slate-400 text-xs sm:text-sm font-medium">
                Logo brand dan mitra terpercaya IndoPack Lestari sedang dipersiapkan.
              </p>
            </div>
          )}
        </div>
      </section>

      {/* CTA */}
      <section className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 pb-12 sm:pb-20">
        <div className="rounded-3xl bg-gradient-to-br from-red-700 to-red-900 px-6 sm:px-12 lg:px-16 py-10 sm:py-14 text-white flex flex-col sm:flex-row items-center justify-between gap-6 sm:gap-8 text-center sm:text-left">
          <div>
            <h3 className="font-display font-bold text-2xl sm:text-3xl">Siap cetak cup branding kamu?</h3>
            <p className="text-red-100/90 text-sm sm:text-base mt-2">Konsultasi gratis desain & dapatkan penawaran harga hari ini.</p>
          </div>
          <Link
            to="/pesan"
            className="cursor-pointer shrink-0 rounded-full bg-white text-red-700 hover:bg-red-50 transition-colors font-bold text-sm sm:text-base px-7 sm:px-8 py-3.5 sm:py-4 flex items-center justify-center gap-2 shadow-lg"
          >
            Pesan Sekarang <ChevronRight className="h-4 w-4 sm:h-5 sm:w-5" />
          </Link>
        </div>
      </section>

      {/* Footer */}
      <footer className="bg-slate-950 text-slate-300">
        <div className="max-w-[1400px] mx-auto px-4 sm:px-6 lg:px-10 py-10 sm:py-12 flex flex-col items-center text-center">
          <p className="font-bold text-white text-base sm:text-lg mb-3">Kontak Kami</p>
          <div className="flex flex-wrap items-center justify-center gap-4 sm:gap-8 text-xs sm:text-sm text-slate-400">
            <span className="flex items-center gap-1.5">
              WhatsApp / Telp: <a href="https://wa.me/6285228107178" target="_blank" rel="noopener noreferrer" className="text-white hover:text-red-400 font-semibold transition-colors">0852-2810-7178</a>
            </span>
            <span className="flex items-center gap-1.5">
              Email: <a href="mailto:cs@indopacklestari.co.id" className="text-white hover:text-red-400 font-semibold transition-colors">cs@indopacklestari.co.id</a>
            </span>
            <span>Lokasi: Jakarta Timur, Indonesia</span>
          </div>
          <div className="border-t border-slate-800 w-full mt-8 pt-5 text-center text-xs text-slate-500">
            <span>© 2026 IndoPack Lestari. Trusted Packaging &amp; Cup Partner.</span>
          </div>
        </div>
      </footer>
    </div>
  );
}
