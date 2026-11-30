import { useState, useMemo, useEffect } from "react";
import {
  Plus,
  Search,
  Calculator,
  Download,
  X,
  Trash2,
  Edit2,
  Check,
  AlertTriangle,
  Layers,
  Sparkles,
  ArrowRight,
  TrendingUp,
  Percent
} from "lucide-react";
import CategoryDonutChart from "../shared/CategoryDonutChart";
import ScrollableCategoryPicker from "../shared/ScrollableCategoryPicker";
import { fetchStoreApi, ensureCleanLocalCache } from "../../utils/api";
import { exportToExcel } from "../../utils/excelExport";

// Default cost categories for BOM
const DEFAULT_BOM_CATEGORIES = [
  "Bahan Utama Cup Polos",
  "Tinta & Kimia Sablon",
  "Tenaga Kerja & Listrik Rotary",
  "Screen & Film Afdruk",
  "Packing Box & Lakban",
  "Biaya Alokasi Mesin & Depresiasi",
];

// Instalasi bersih: 0 resep dummy bawaan
const DEFAULT_SAMPLE_RECIPES = {};

export default function AdminBomManager({
  products = [],
  onRefreshProducts = () => {},
}) {
  const [liveProducts, setLiveProducts] = useState(products);
  const [workOrders, setWorkOrders] = useState([]);
  useEffect(() => {
    setLiveProducts(products);
  }, [products]);

  const [recipes, setRecipes] = useState(() => {
    ensureCleanLocalCache();
    try {
      const saved = localStorage.getItem("indopack_bom_recipes_v2");
      if (saved) return JSON.parse(saved);
    } catch {}
    return DEFAULT_SAMPLE_RECIPES;
  });

  const [categories, setCategories] = useState(() => {
    try {
      const saved = localStorage.getItem("indopack_bom_categories");
      if (saved) return JSON.parse(saved);
    } catch {}
    return DEFAULT_BOM_CATEGORIES;
  });

  const [selectedSku, setSelectedSku] = useState("");
  const [filterVariant, setFilterVariant] = useState("Semua");
  const [searchQuery, setSearchQuery] = useState("");

  // Drawer Tambah / Edit BOM (#44)
  const [isDrawerOpen, setIsDrawerOpen] = useState(false);
  const [editingRecipe, setEditingRecipe] = useState(null);

  // Kalkulator Simulasi Margin State
  const [simHargaJual, setSimHargaJual] = useState(750);
  const [simVolume, setSimVolume] = useState(1000);

  // Sync to localStorage & load from /resep-hpp + /products server on mount
  useEffect(() => {
    let active = true;
    Promise.all([
      fetchStoreApi("/resep-hpp"),
      fetchStoreApi("/work-orders"),
      products.length === 0 ? fetchStoreApi("/products") : Promise.resolve(null),
    ]).then(([res, woRes, prodRes]) => {
      if (!active) return;
      if (woRes?.success && Array.isArray(woRes.data)) {
        setWorkOrders(woRes.data);
      }
      if (prodRes?.success && Array.isArray(prodRes.data)) {
        setLiveProducts(prodRes.data);
      }
      if (!res?.success || !Array.isArray(res.data)) return;
      const fromServer = {};
      res.data.forEach((row) => {
        const sku = String(row.sku || row.id || "").trim();
        if (!sku) return;
        if (Array.isArray(row.components) && row.components.length > 0) {
          fromServer[sku] = {
            id: row.id,
            sku,
            name: row.namaProduk || row.name || sku,
            variant: row.variant || "Sablon 1 Warna",
            batchQty: Number(row.batchQty || 1000),
            priceDefault: Number(row.hargaJual || row.priceDefault || 750),
            components: row.components
          };
        }
      });
      if (Object.keys(fromServer).length > 0) {
        setRecipes((prev) => ({ ...prev, ...fromServer }));
      }
    }).catch(() => {});
    return () => { active = false; };
  }, [products.length]);

  useEffect(() => {
    try {
      localStorage.setItem("indopack_bom_recipes_v2", JSON.stringify(recipes));
    } catch {}
  }, [recipes]);

  useEffect(() => {
    try {
      localStorage.setItem("indopack_bom_categories", JSON.stringify(categories));
    } catch {}
  }, [categories]);

  // Merge products into recipe rows
  const displayRows = useMemo(() => {
    const list = [];

    // From existing recipes
    Object.values(recipes).forEach((rc) => {
      list.push(rc);
    });

    // From products that don't have recipes yet
    liveProducts.forEach((p) => {
      const sku = String(p.sku || p.kodeBarang || p.id);
      if (!recipes[sku]) {
        list.push({
          sku,
          name: p.name || p.nama || sku,
          variant: "Polos / Standar",
          batchQty: 1000,
          priceDefault: Number(p.price || p.harga || 650),
          components: [
            { id: "c1", category: "Bahan Utama Cup Polos", name: `Bahan Baku ${p.name || p.nama}`, qty: 1000, unit: "pcs", unitCost: Math.round((Number(p.price || 650) * 0.7)) },
            { id: "c2", category: "Tenaga Kerja & Listrik Rotary", name: "Overhead Pabrik", qty: 1000, unit: "pcs", unitCost: 25 },
          ],
        });
      }
    });

    // Filter by variant & search
    return list.filter((row) => {
      const matchesSearch =
        row.name.toLowerCase().includes(searchQuery.toLowerCase()) ||
        row.sku.toLowerCase().includes(searchQuery.toLowerCase());
      if (!matchesSearch) return false;

      if (filterVariant === "Semua") return true;
      if (filterVariant === "Polos") return row.variant.toLowerCase().includes("polos");
      if (filterVariant === "Sablon 1-2 Warna") return row.variant.toLowerCase().includes("1") || row.variant.toLowerCase().includes("2");
      if (filterVariant === "Sablon 3-4 Warna") return row.variant.toLowerCase().includes("3") || row.variant.toLowerCase().includes("4");
      return true;
    });
  }, [recipes, liveProducts, searchQuery, filterVariant]);

  const actualWoBySku = useMemo(() => {
    const map = new Map();
    for (const wo of workOrders) {
      if (String(wo.status || "").toUpperCase() !== "SELESAI") continue;
      const keys = [wo.skuHasil, wo.skuBahan, wo.namaHasil].map((k) => String(k || "").trim().toLowerCase()).filter(Boolean);
      const hppAkt = Number(wo.hppEfektifPerPcs || 0);
      const qtyJadi = Number(wo.qtyJadi || 0);
      const qtyScrap = Number(wo.qtyScrap || 0);
      for (const k of keys) {
        const cur = map.get(k) || { totalHppWeighted: 0, totalJadi: 0, totalScrap: 0, count: 0 };
        if (hppAkt > 0 && qtyJadi > 0) {
          cur.totalHppWeighted += hppAkt * qtyJadi;
          cur.totalJadi += qtyJadi;
        }
        cur.totalScrap += qtyScrap;
        cur.count += 1;
        map.set(k, cur);
      }
    }
    const out = new Map();
    for (const [k, v] of map.entries()) {
      const avgHpp = v.totalJadi > 0 ? Math.round(v.totalHppWeighted / v.totalJadi) : 0;
      const totOut = v.totalJadi + v.totalScrap;
      const scrapPct = totOut > 0 ? Number(((v.totalScrap / totOut) * 100).toFixed(1)) : 0;
      out.set(k, { avgHpp, scrapPct, woCount: v.count });
    }
    return out;
  }, [workOrders]);

  const getActualWoMetrics = (row) => {
    if (!row) return null;
    return (
      actualWoBySku.get(String(row.sku || "").trim().toLowerCase()) ||
      actualWoBySku.get(String(row.name || "").trim().toLowerCase()) ||
      null
    );
  };

  // Selected Recipe Calculation
  const activeRecipe = useMemo(() => {
    const found = displayRows.find((r) => r.sku === selectedSku);
    return found || displayRows[0] || null;
  }, [displayRows, selectedSku]);

  // Calculate HPP components
  const activeMetrics = useMemo(() => {
    if (!activeRecipe) return { totalBatchCost: 0, hppPerPcs: 0, marginRp: 0, marginPct: 0, grouped: [] };

    const batchQty = activeRecipe.batchQty || 1000;
    let total = 0;
    const catMap = {};

    activeRecipe.components.forEach((c) => {
      const sub = Number(c.qty || 0) * Number(c.unitCost || 0);
      total += sub;
      catMap[c.category] = (catMap[c.category] || 0) + sub;
    });

    const hppPerPcs = Math.round(total / batchQty);
    const jual = simHargaJual || activeRecipe.priceDefault || 750;
    const marginRp = jual - hppPerPcs;
    const marginPct = jual > 0 ? ((marginRp / jual) * 100).toFixed(1) : "0.0";

    const donutColors = ["#8E0E24", "#0D8A4E", "#1D4ED8", "#B45309", "#9333EA", "#0284C7"];
    const grouped = Object.entries(catMap).map(([label, val], idx) => ({
      label,
      value: val,
      color: donutColors[idx % donutColors.length],
    }));

    return {
      totalBatchCost: total,
      hppPerPcs,
      marginRp,
      marginPct,
      grouped,
    };
  }, [activeRecipe, simHargaJual]);

  // Open Drawer to edit or create
  const handleOpenAddDrawer = (recipeToEdit = null) => {
    if (recipeToEdit) {
      setEditingRecipe(JSON.parse(JSON.stringify(recipeToEdit)));
    } else {
      setEditingRecipe({
        sku: `CUP-${Date.now().toString().slice(-4)}`,
        name: "",
        variant: "Sablon 1 Warna",
        batchQty: 1000,
        priceDefault: 750,
        components: [
          { id: `c-${Date.now()}-1`, category: "Bahan Utama Cup Polos", name: "Bahan Cup Polos", qty: 1000, unit: "pcs", unitCost: 450 },
          { id: `c-${Date.now()}-2`, category: "Tinta & Kimia Sablon", name: "Tinta Sablon", qty: 0.25, unit: "kg", unitCost: 110000 },
        ],
      });
    }
    setIsDrawerOpen(true);
  };

  const handleSaveRecipe = async (e) => {
    e.preventDefault();
    if (!editingRecipe || !editingRecipe.sku) return;

    const next = {
      ...recipes,
      [editingRecipe.sku]: editingRecipe,
    };
    setRecipes(next);
    setSelectedSku(editingRecipe.sku);
    setIsDrawerOpen(false);

    const bQty = Number(editingRecipe.batchQty || 1000);
    const comps = Array.isArray(editingRecipe.components) ? editingRecipe.components : [];
    const totalCost = comps.reduce((s, c) => s + Number(c.qty || 0) * Number(c.unitCost || 0), 0);
    const totalHpp = bQty > 0 ? Math.round(totalCost / bQty) : 0;
    try {
      await fetchStoreApi("/resep-hpp", {
        method: "POST",
        body: JSON.stringify({
          id: editingRecipe.id || `BOM-${editingRecipe.sku}`,
          sku: editingRecipe.sku,
          namaProduk: editingRecipe.name || editingRecipe.sku,
          variant: editingRecipe.variant || "Sablon 1 Warna",
          batchQty: bQty,
          hargaJual: Number(editingRecipe.priceDefault || 0),
          priceDefault: Number(editingRecipe.priceDefault || 0),
          totalHpp,
          components: comps,
          categories
        })
      });
    } catch {
      // tetap tersimpan lokal jika offline
    }
  };

  const handleAddCategory = (newCat) => {
    if (!categories.includes(newCat)) {
      setCategories([...categories, newCat]);
    }
  };

  const handleDeleteCategory = (catToDelete) => {
    setCategories(categories.filter((c) => c !== catToDelete));
  };

  // Export to Excel Akuntan
  const handleExportHppExcel = () => {
    const rows = displayRows.map((r, i) => {
      const batchQty = r.batchQty || 1000;
      const totalCost = r.components.reduce((sum, c) => sum + (Number(c.qty || 0) * Number(c.unitCost || 0)), 0);
      const hpp = Math.round(totalCost / batchQty);
      const jual = r.priceDefault || 0;
      const margin = jual > 0 ? `${(((jual - hpp) / jual) * 100).toFixed(1)}%` : "0%";

      return {
        No: i + 1,
        "Kode SKU": r.sku,
        "Nama Produk Cup": r.name,
        "Varian Cetak": r.variant,
        "Batch (Pcs)": batchQty,
        "Biaya Batch (Rp)": totalCost,
        "HPP Satuan (Rp/pcs)": hpp,
        "Harga Jual (Rp/pcs)": jual,
        "Margin Kotor (%)": margin,
      };
    });

    exportToExcel(rows, `Master_BOM_Kalkulator_HPP_IndoPack_${new Date().toISOString().slice(0, 10)}`);
  };

  return (
    <div className="space-y-6">
      {/* PAGE HEADER & ACTION BAR (#43) */}
      <section className="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div>
          <div className="flex items-center gap-1.5 text-xs font-semibold text-[#6B7280] mb-1">
            <span>Gudang &amp; PO</span>
            <span>/</span>
            <span className="text-[#8E0E24]">Master List Cup, BOM &amp; HPP</span>
          </div>
          <h1 className="text-xl sm:text-2xl font-extrabold text-[#111827] tracking-tight">
            Master List Cup, BOM Sablon &amp; Kalkulator HPP
          </h1>
          <p className="text-xs text-[#6B7280] mt-0.5">
            Rincian komponen biaya penyusun per cup (BOM), kategori biaya dinamis (+ tambah/hapus) &amp; simulasi margin
          </p>
        </div>

        <div className="flex items-center gap-2 shrink-0">
          <button
            type="button"
            onClick={handleExportHppExcel}
            className="inline-flex h-9 items-center gap-1.5 whitespace-nowrap rounded-lg border border-[#E5E7EB] bg-white px-3 text-xs font-semibold text-[#374151] hover:bg-[#F9FAFB] transition-colors cursor-pointer shadow-xs"
          >
            <Download size={14} />
            <span>Ekspor Master HPP (.xlsx)</span>
          </button>
          <button
            type="button"
            onClick={() => handleOpenAddDrawer(null)}
            className="inline-flex h-9 items-center gap-1.5 whitespace-nowrap rounded-lg bg-[#8E0E24] hover:bg-[#760B1E] px-3.5 text-xs font-bold text-white transition-colors cursor-pointer shadow-xs"
          >
            <Plus size={15} />
            <span>+ Tambah Resep / BOM</span>
          </button>
        </div>
      </section>

      {/* 3-COLUMN KPI SUMMARY STRIP */}
      <section className="grid grid-cols-1 sm:grid-cols-3 gap-4">
        <article className="flex flex-col justify-between gap-1.5 rounded-[16px] border border-[#E5E7EB] bg-white p-4 shadow-xs">
          <span className="text-xs font-semibold text-[#6B7280]">Total Varian Cup &amp; Resep BOM</span>
          <span className="text-2xl font-extrabold text-[#111827] tabular-nums">
            {displayRows.length} Varian
          </span>
          <span className="text-xs text-[#6B7280]">
            Tersinkron dengan katalog produk aktif
          </span>
        </article>

        <article className="flex flex-col justify-between gap-1.5 rounded-[16px] border border-[#E5E7EB] bg-white p-4 shadow-xs">
          <span className="text-xs font-semibold text-[#6B7280]">Rata-Rata Margin Kotor Resep</span>
          <span className="text-2xl font-extrabold text-[#0D8A4E] tabular-nums">
            {displayRows.length === 0
              ? "0%"
              : `${(
                  displayRows.reduce((sum, r) => {
                    const bCost = r.components.reduce((s, c) => s + Number(c.qty || 0) * Number(c.unitCost || 0), 0);
                    const h = bCost / (r.batchQty || 1000);
                    const j = Number(r.priceDefault || 0);
                    return sum + (j > 0 ? ((j - h) / j) * 100 : 0);
                  }, 0) / displayRows.length
                ).toFixed(1)}%`}
          </span>
          <span className="text-xs text-[#6B7280]">
            Dihitung otomatis dari seluruh komponen BOM
          </span>
        </article>

        <article className="flex flex-col justify-between gap-1.5 rounded-[16px] border border-[#E5E7EB] bg-white p-4 shadow-xs">
          <span className="text-xs font-semibold text-[#6B7280]">Peringatan Margin Tipis (&lt;18%)</span>
          <span className="text-2xl font-extrabold text-[#B45309] tabular-nums">
            {displayRows.filter((r) => {
              const bCost = r.components.reduce((sum, c) => sum + (Number(c.qty || 0) * Number(c.unitCost || 0)), 0);
              const h = bCost / (r.batchQty || 1000);
              const j = r.priceDefault || 750;
              return j > 0 && ((j - h) / j) < 0.18;
            }).length} Varian SKU
          </span>
          <span className="text-xs text-[#6B7280]">
            Perlu evaluasi harga bahan atau harga jual
          </span>
        </article>
      </section>

      {/* SPLIT WORKSPACE (7-Col Left: Master List Table / 5-Col Right: Detail BOM & Kalkulator HPP) */}
      <section className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
        {/* LEFT CARD (7-Col): Master List Table */}
        <article className="lg:col-span-7 rounded-[16px] border border-[#E5E7EB] bg-white overflow-hidden shadow-xs">
          <div className="p-4 border-b border-[#E5E7EB] space-y-3">
            <div className="flex items-center justify-between">
              <h2 className="text-sm font-bold text-[#111827]">
                Master List Cup &amp; HPP Satuan
              </h2>
              <span className="text-xs font-semibold text-[#6B7280] tabular-nums">
                {displayRows.length} Resep Aktif
              </span>
            </div>

            {/* Filter Pills */}
            <div className="flex flex-wrap items-center gap-1.5">
              {["Semua", "Polos", "Sablon 1-2 Warna", "Sablon 3-4 Warna"].map((v) => (
                <button
                  key={v}
                  type="button"
                  onClick={() => setFilterVariant(v)}
                  className={`text-[11.5px] font-semibold px-3 py-1 rounded-full transition-colors cursor-pointer ${
                    filterVariant === v
                      ? "bg-[#8E0E24] text-white"
                      : "bg-[#F3F4F6] text-[#4B5563] hover:bg-[#E5E7EB]"
                  }`}
                >
                  {v}
                </button>
              ))}
            </div>

            {/* Search Input */}
            <div className="relative">
              <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-[#9CA3AF]" />
              <input
                type="text"
                value={searchQuery}
                onChange={(e) => setSearchQuery(e.target.value)}
                placeholder="Cari ukuran cup (12oz, 16oz), material PP/PET, atau SKU..."
                className="w-full bg-[#F9FAFB] border border-[#E5E7EB] rounded-xl pl-8 pr-3 py-2 text-xs text-[#111827] focus:outline-none focus:ring-1 focus:ring-[#8E0E24]"
              />
            </div>
          </div>

          {/* Table */}
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs border-collapse">
              <thead>
                <tr className="bg-[#F9FAFB] border-b border-[#E5E7EB] text-[#6B7280]">
                  <th className="py-2.5 px-4 font-semibold">Produk &amp; Kode SKU</th>
                  <th className="py-2.5 px-3 font-semibold">Varian Cetak</th>
                  <th className="py-2.5 px-3 text-right font-semibold">Total HPP /pcs</th>
                  <th className="py-2.5 px-3 text-right font-semibold">Harga Jual &amp; Margin</th>
                  <th className="py-2.5 px-4 text-right font-semibold">Aksi</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#F3F4F6]">
                {displayRows.map((row) => {
                  const isSelected = row.sku === selectedSku;
                  const bQty = row.batchQty || 1000;
                  const bCost = row.components.reduce(
                    (s, c) => s + Number(c.qty || 0) * Number(c.unitCost || 0),
                    0
                  );
                  const hpp = Math.round(bCost / bQty);
                  const jual = row.priceDefault || 750;
                  const marginRp = jual - hpp;
                  const marginPct = jual > 0 ? ((marginRp / jual) * 100).toFixed(1) : "0.0";
                  const isLowMargin = Number(marginPct) < 18;

                  return (
                    <tr
                      key={row.sku}
                      onClick={() => {
                        setSelectedSku(row.sku);
                        setSimHargaJual(jual);
                      }}
                      className={`cursor-pointer transition-colors ${
                        isSelected
                          ? "bg-[#FDF2F4] ring-1 ring-inset ring-[#F5C2C7]"
                          : "hover:bg-[#F9FAFB]"
                      }`}
                    >
                      <td className="py-3 px-4">
                        <div className="font-bold text-[#111827]">{row.name}</div>
                        <div className="text-[11px] text-[#6B7280] font-sans">{row.sku}</div>
                      </td>
                      <td className="py-3 px-3">
                        <span className="inline-flex px-2 py-0.5 rounded-full text-[10.5px] font-semibold bg-[#EFF6FF] text-[#1D4ED8] whitespace-nowrap">
                          {row.variant}
                        </span>
                      </td>
                      <td className="py-3 px-3 text-right font-bold text-[#111827] tabular-nums whitespace-nowrap">
                        <div>Rp {hpp.toLocaleString("id-ID")}</div>
                        {(() => {
                          const akt = getActualWoMetrics(row);
                          if (!akt || !akt.avgHpp) return null;
                          const diffPct = hpp > 0 ? Math.round(((akt.avgHpp - hpp) / hpp) * 100) : 0;
                          return (
                            <div className={`text-[10px] font-semibold ${diffPct > 5 ? "text-[#8E0E24]" : "text-[#0D8A4E]"}`}>
                              Aktual WO: Rp {akt.avgHpp.toLocaleString("id-ID")} ({diffPct > 0 ? "+" : ""}{diffPct}% · Scrap {akt.scrapPct}%)
                            </div>
                          );
                        })()}
                      </td>
                      <td className="py-3 px-3 text-right tabular-nums whitespace-nowrap">
                        <div className="font-semibold text-[#111827]">
                          Rp {jual.toLocaleString("id-ID")}
                        </div>
                        <span
                          className={`text-[10px] font-bold ${
                            isLowMargin ? "text-[#B45309]" : "text-[#0D8A4E]"
                          }`}
                        >
                          Margin {marginPct}%
                        </span>
                      </td>
                      <td className="py-3 px-4 text-right">
                        <button
                          type="button"
                          onClick={(e) => {
                            e.stopPropagation();
                            handleOpenAddDrawer(row);
                          }}
                          className="text-[11px] font-bold text-[#8E0E24] hover:underline whitespace-nowrap"
                        >
                          Edit BOM
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </article>

        {/* RIGHT CARD (5-Col): Detail BOM & Kalkulator HPP */}
        <article className="lg:col-span-5 rounded-[16px] border border-[#E5E7EB] bg-white p-5 space-y-5 shadow-xs">
          {activeRecipe ? (
            <>
              {/* Header Info */}
              <div className="pb-4 border-b border-[#E5E7EB] flex items-start justify-between gap-3">
                <div>
                  <span className="text-[10.5px] font-bold text-[#8E0E24] uppercase tracking-wider">
                    Detail Resep Aktif
                  </span>
                  <h3 className="text-base font-extrabold text-[#111827] mt-0.5">
                    {activeRecipe.name}
                  </h3>
                  <div className="text-xs text-[#6B7280] mt-0.5">
                    SKU: {activeRecipe.sku} · {activeRecipe.variant} · Batch {activeRecipe.batchQty || 1000} pcs
                  </div>
                </div>
                <button
                  type="button"
                  onClick={() => handleOpenAddDrawer(activeRecipe)}
                  className="px-2.5 py-1.5 rounded-lg border border-[#E5E7EB] hover:bg-[#F9FAFB] text-xs font-semibold text-[#374151] flex items-center gap-1 cursor-pointer"
                >
                  <Edit2 size={13} />
                  <span>Ubah</span>
                </button>
              </div>

              {/* Rincian Komponen Biaya BOM */}
              <div className="space-y-2">
                <div className="text-xs font-bold text-[#111827] flex items-center justify-between">
                  <span>Komponen Biaya Penyusun (BOM)</span>
                  <span className="text-[#6B7280] font-normal tabular-nums">
                    {activeRecipe.components.length} Item
                  </span>
                </div>

                <div className="divide-y divide-[#F3F4F6] border border-[#E5E7EB] rounded-xl overflow-hidden bg-[#FAFAFA]">
                  {activeRecipe.components.map((c) => {
                    const subtotal = Number(c.qty || 0) * Number(c.unitCost || 0);
                    return (
                      <div key={c.id} className="p-2.5 flex items-center justify-between text-xs">
                        <div className="min-w-0 pr-2">
                          <div className="font-semibold text-[#111827] truncate">{c.name}</div>
                          <div className="text-[10.5px] text-[#6B7280] truncate">
                            {c.category} · {c.qty} {c.unit} @ Rp {Number(c.unitCost).toLocaleString("id-ID")}
                          </div>
                        </div>
                        <div className="font-bold text-[#111827] tabular-nums whitespace-nowrap">
                          Rp {subtotal.toLocaleString("id-ID")}
                        </div>
                      </div>
                    );
                  })}
                </div>

                {/* Subtotal Batch & Unit HPP */}
                <div className="p-3 bg-[#FDF2F4] rounded-xl border border-[#F5C2C7] flex items-center justify-between text-xs">
                  <div>
                    <span className="text-[#8E0E24] font-bold block">Total HPP Rencana (BOM)</span>
                    <span className="text-[11px] text-[#6B7280]">
                      Batch 1.000 pcs = Rp {activeMetrics.totalBatchCost.toLocaleString("id-ID")}
                    </span>
                  </div>
                  <div className="text-lg font-bold text-[#8E0E24] tabular-nums">
                    Rp {activeMetrics.hppPerPcs.toLocaleString("id-ID")}
                    <span className="text-xs font-normal text-[#6B7280]"> /pcs</span>
                  </div>
                </div>
                {(() => {
                  const akt = getActualWoMetrics(activeRecipe);
                  if (!akt || !akt.avgHpp) return null;
                  const diffRp = akt.avgHpp - activeMetrics.hppPerPcs;
                  const diffPct = activeMetrics.hppPerPcs > 0 ? ((diffRp / activeMetrics.hppPerPcs) * 100).toFixed(1) : "0.0";
                  return (
                    <div className="p-3 rounded-xl border border-[#E5E7EB] bg-[#F8F9FA] grid grid-cols-3 gap-2 text-xs">
                      <div>
                        <span className="text-[10px] text-[#6B7280] block">HPP Aktual (WO)</span>
                        <span className="font-bold num-mono text-[#111827]">Rp {akt.avgHpp.toLocaleString("id-ID")}</span>
                      </div>
                      <div>
                        <span className="text-[10px] text-[#6B7280] block">Varian vs BOM</span>
                        <span className={`font-bold num-mono ${diffRp > 0 ? "text-[#8E0E24]" : "text-[#0D8A4E]"}`}>
                          {diffRp > 0 ? "+" : ""}Rp {diffRp.toLocaleString("id-ID")} ({diffRp > 0 ? "+" : ""}{diffPct}%)
                        </span>
                      </div>
                      <div>
                        <span className="text-[10px] text-[#6B7280] block">Scrap Aktual ({akt.woCount} WO)</span>
                        <span className="font-bold num-mono text-[#B45309]">{akt.scrapPct}%</span>
                      </div>
                    </div>
                  );
                })()}
              </div>

              {/* Donut Chart: Komposisi Biaya BOM (Mandatory Reusable Donut) */}
              <div className="pt-2 border-t border-[#E5E7EB]">
                <div className="text-xs font-bold text-[#111827] mb-3">
                  Komposisi Biaya BOM
                </div>
                <CategoryDonutChart
                  data={activeMetrics.grouped}
                  centerLabel="HPP Batch"
                  centerValue={`Rp ${(activeMetrics.totalBatchCost / 1000).toFixed(0)}rb`}
                  size={150}
                  strokeWidth={20}
                  formatValue={(val) => `Rp ${val.toLocaleString("id-ID")}`}
                />
              </div>

              {/* Kalkulator Simulasi Margin & Harga Jual */}
              <div className="pt-3 border-t border-[#E5E7EB] space-y-3">
                <div className="flex items-center gap-1.5 text-xs font-bold text-[#111827]">
                  <Calculator size={15} className="text-[#8E0E24]" />
                  <span>Kalkulator HPP &amp; Simulasi Margin</span>
                </div>

                <div className="grid grid-cols-2 gap-3">
                  <div>
                    <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                      Simulasi Harga Jual (Rp/pcs)
                    </label>
                    <input
                      type="number"
                      value={simHargaJual}
                      onChange={(e) => setSimHargaJual(Number(e.target.value) || 0)}
                      className="w-full bg-[#F9FAFB] border border-[#E5E7EB] rounded-xl px-3 py-2 text-xs font-bold text-[#111827] tabular-nums focus:outline-none focus:ring-1 focus:ring-[#8E0E24]"
                    />
                  </div>
                  <div>
                    <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                      Simulasi Volume (Pcs)
                    </label>
                    <input
                      type="number"
                      value={simVolume}
                      onChange={(e) => setSimVolume(Number(e.target.value) || 0)}
                      className="w-full bg-[#F9FAFB] border border-[#E5E7EB] rounded-xl px-3 py-2 text-xs font-bold text-[#111827] tabular-nums focus:outline-none focus:ring-1 focus:ring-[#8E0E24]"
                    />
                  </div>
                </div>

                <div className="p-3 bg-[#F9FAFB] rounded-xl border border-[#E5E7EB] grid grid-cols-2 gap-2 text-xs">
                  <div>
                    <span className="text-[11px] text-[#6B7280] block">Margin Kotor per Pcs</span>
                    <span className="font-bold text-[#111827] tabular-nums">
                      Rp {activeMetrics.marginRp.toLocaleString("id-ID")} ({activeMetrics.marginPct}%)
                    </span>
                  </div>
                  <div>
                    <span className="text-[11px] text-[#6B7280] block">Estimasi Profit Order</span>
                    <span className="font-extrabold text-[#0D8A4E] tabular-nums">
                      Rp {((activeMetrics.marginRp * simVolume) || 0).toLocaleString("id-ID")}
                    </span>
                  </div>
                </div>
              </div>
            </>
          ) : (
            <div className="p-8 text-center text-xs text-[#6B7280]">
              Pilih salah satu produk cup di tabel sebelah kiri untuk melihat rincian BOM.
            </div>
          )}
        </article>
      </section>

      {/* SLIDE-OVER DRAWER: TAMBAH / EDIT RESEP BOM CUP BARU (#44) */}
      {isDrawerOpen && editingRecipe && (
        <div className="fixed inset-0 z-50 overflow-hidden bg-black/40 backdrop-blur-xs flex justify-end animate-fade-in">
          <form
            onSubmit={handleSaveRecipe}
            className="w-full max-w-2xl bg-white h-full flex flex-col shadow-[0_8px_24px_rgba(17,24,39,0.08)] border-l border-[#E5E7EB]"
          >
            {/* Drawer Header */}
            <div className="px-6 py-4 border-b border-[#E5E7EB] flex items-center justify-between bg-white">
              <div className="flex items-center gap-3">
                <div className="w-9 h-9 rounded-full bg-[#8E0E24] text-white flex items-center justify-center shrink-0">
                  <Layers size={18} />
                </div>
                <div>
                  <h3 className="text-base font-bold text-[#111827]">
                    {editingRecipe.name ? "Edit Resep BOM Cup" : "Tambah Resep BOM Cup Baru"}
                  </h3>
                  <p className="text-xs text-[#6B7280]">
                    Atur komponen biaya penyusun, batch 1.000 pcs &amp; HPP satuan
                  </p>
                </div>
              </div>
              <button
                type="button"
                onClick={() => setIsDrawerOpen(false)}
                className="p-1.5 rounded-full text-[#6B7280] hover:text-[#111827] hover:bg-[#F3F4F6] cursor-pointer"
              >
                <X size={18} />
              </button>
            </div>

            {/* Drawer Body */}
            <div className="flex-1 overflow-y-auto p-6 space-y-5 bg-[#FAFAFA]">
              {/* Basic Fields */}
              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="block text-xs font-semibold text-[#374151] mb-1">
                    Kode SKU Cup
                  </label>
                  <input
                    type="text"
                    required
                    value={editingRecipe.sku}
                    onChange={(e) => setEditingRecipe({ ...editingRecipe, sku: e.target.value })}
                    placeholder="Contoh: CUP-16-PP-OVAL"
                    className="w-full bg-white border border-[#E5E7EB] rounded-xl px-3 py-2 text-xs text-[#111827] focus:outline-none focus:ring-1 focus:ring-[#8E0E24]"
                  />
                </div>
                <div>
                  <label className="block text-xs font-semibold text-[#374151] mb-1">
                    Varian Cetak
                  </label>
                  <select
                    value={editingRecipe.variant}
                    onChange={(e) => setEditingRecipe({ ...editingRecipe, variant: e.target.value })}
                    className="w-full bg-white border border-[#E5E7EB] rounded-xl px-3 py-2 text-xs text-[#111827] focus:outline-none focus:ring-1 focus:ring-[#8E0E24]"
                  >
                    <option value="Polos">Polos (Tanpa Cetak)</option>
                    <option value="Sablon 1 Warna">Sablon 1 Warna</option>
                    <option value="Sablon 2 Warna">Sablon 2 Warna</option>
                    <option value="Sablon 3-4 Warna">Sablon 3-4 Warna</option>
                  </select>
                </div>
              </div>

              <div>
                <label className="block text-xs font-semibold text-[#374151] mb-1">
                  Nama Cup &amp; Spesifikasi
                </label>
                <input
                  type="text"
                  required
                  value={editingRecipe.name}
                  onChange={(e) => setEditingRecipe({ ...editingRecipe, name: e.target.value })}
                  placeholder="Contoh: Cup PP 16oz Oval Sablon Mitra Cafe"
                  className="w-full bg-white border border-[#E5E7EB] rounded-xl px-3 py-2 text-xs text-[#111827] focus:outline-none focus:ring-1 focus:ring-[#8E0E24]"
                />
              </div>

              {/* Komponen Biaya Penyusun Table with ScrollableCategoryPicker */}
              <div className="space-y-3">
                <div className="flex items-center justify-between">
                  <label className="text-xs font-bold text-[#111827]">
                    Komponen Biaya Penyusun (Batch 1.000 Pcs)
                  </label>
                  <button
                    type="button"
                    onClick={() => {
                      const newComp = {
                        id: `c-${Date.now()}`,
                        category: categories[0] || "Bahan Utama Cup Polos",
                        name: "Komponen Baru",
                        qty: 1,
                        unit: "pcs",
                        unitCost: 1000,
                      };
                      setEditingRecipe({
                        ...editingRecipe,
                        components: [...editingRecipe.components, newComp],
                      });
                    }}
                    className="inline-flex items-center gap-1 text-xs font-bold text-[#8E0E24] hover:underline cursor-pointer"
                  >
                    <Plus size={14} />
                    <span>Tambah Baris Komponen</span>
                  </button>
                </div>

                <div className="space-y-2.5">
                  {editingRecipe.components.map((comp, idx) => {
                    const subtotal = Number(comp.qty || 0) * Number(comp.unitCost || 0);
                    return (
                      <div
                        key={comp.id || idx}
                        className="p-3 bg-white rounded-xl border border-[#E5E7EB] shadow-xs space-y-2"
                      >
                        <div className="flex items-center justify-between gap-2">
                          <div className="w-1/2">
                            <ScrollableCategoryPicker
                              categories={categories}
                              selected={comp.category}
                              onSelect={(cat) => {
                                const comps = [...editingRecipe.components];
                                comps[idx].category = cat;
                                setEditingRecipe({ ...editingRecipe, components: comps });
                              }}
                              onAddCategory={handleAddCategory}
                              onDeleteCategory={handleDeleteCategory}
                              label=""
                              placeholder="Pilih Kategori BOM..."
                              className="w-full"
                            />
                          </div>

                          <input
                            type="text"
                            value={comp.name}
                            onChange={(e) => {
                              const comps = [...editingRecipe.components];
                              comps[idx].name = e.target.value;
                              setEditingRecipe({ ...editingRecipe, components: comps });
                            }}
                            placeholder="Nama Bahan / Komponen"
                            className="w-1/2 bg-[#F9FAFB] border border-[#E5E7EB] rounded-lg px-2.5 py-1.5 text-xs text-[#111827] focus:outline-none"
                          />

                          <button
                            type="button"
                            onClick={() => {
                              const comps = editingRecipe.components.filter((_, i) => i !== idx);
                              setEditingRecipe({ ...editingRecipe, components: comps });
                            }}
                            className="p-1 text-[#9CA3AF] hover:text-[#DC2626] rounded cursor-pointer"
                          >
                            <Trash2 size={15} />
                          </button>
                        </div>

                        <div className="grid grid-cols-3 gap-2 pt-1 border-t border-[#F3F4F6] text-xs">
                          <div>
                            <span className="text-[10px] text-[#6B7280] block">Qty per 1.000 pcs</span>
                            <div className="flex items-center gap-1 mt-0.5">
                              <input
                                type="number"
                                step="any"
                                value={comp.qty}
                                onChange={(e) => {
                                  const comps = [...editingRecipe.components];
                                  comps[idx].qty = Number(e.target.value) || 0;
                                  setEditingRecipe({ ...editingRecipe, components: comps });
                                }}
                                className="w-full bg-[#F9FAFB] border border-[#E5E7EB] rounded px-2 py-1 text-xs text-[#111827] font-semibold"
                              />
                              <input
                                type="text"
                                value={comp.unit}
                                onChange={(e) => {
                                  const comps = [...editingRecipe.components];
                                  comps[idx].unit = e.target.value;
                                  setEditingRecipe({ ...editingRecipe, components: comps });
                                }}
                                placeholder="unit"
                                className="w-14 bg-[#F9FAFB] border border-[#E5E7EB] rounded px-1.5 py-1 text-[11px] text-[#6B7280]"
                              />
                            </div>
                          </div>

                          <div>
                            <span className="text-[10px] text-[#6B7280] block">Harga Satuan (Rp)</span>
                            <input
                              type="number"
                              value={comp.unitCost}
                              onChange={(e) => {
                                const comps = [...editingRecipe.components];
                                comps[idx].unitCost = Number(e.target.value) || 0;
                                setEditingRecipe({ ...editingRecipe, components: comps });
                              }}
                              className="w-full bg-[#F9FAFB] border border-[#E5E7EB] rounded px-2 py-1 text-xs text-[#111827] font-semibold mt-0.5"
                            />
                          </div>

                          <div className="text-right">
                            <span className="text-[10px] text-[#6B7280] block">Subtotal</span>
                            <div className="font-extrabold text-[#111827] tabular-nums mt-1.5">
                              Rp {subtotal.toLocaleString("id-ID")}
                            </div>
                          </div>
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            </div>

            {/* Drawer Footer with Calculation */}
            <div className="p-4 border-t border-[#E5E7EB] bg-white flex items-center justify-between gap-4">
              {(() => {
                const totalCost = editingRecipe.components.reduce(
                  (s, c) => s + Number(c.qty || 0) * Number(c.unitCost || 0),
                  0
                );
                const hppPcs = Math.round(totalCost / (editingRecipe.batchQty || 1000));
                return (
                  <div>
                    <span className="text-[11px] text-[#6B7280] block">Kalkulasi HPP Baru:</span>
                    <div className="text-sm font-extrabold text-[#8E0E24] tabular-nums">
                      Rp {hppPcs.toLocaleString("id-ID")}{" "}
                      <span className="text-xs font-normal text-[#6B7280]">
                        /pcs (Batch Rp {totalCost.toLocaleString("id-ID")})
                      </span>
                    </div>
                  </div>
                );
              })()}

              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => setIsDrawerOpen(false)}
                  className="px-4 py-2 rounded-xl border border-[#E5E7EB] text-xs font-semibold text-[#4B5563] hover:bg-[#F3F4F6] cursor-pointer"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  className="px-5 py-2 rounded-xl bg-[#8E0E24] hover:bg-[#760B1E] text-white text-xs font-bold transition-colors cursor-pointer shadow-xs"
                >
                  Simpan Resep BOM
                </button>
              </div>
            </div>
          </form>
        </div>
      )}
    </div>
  );
}
