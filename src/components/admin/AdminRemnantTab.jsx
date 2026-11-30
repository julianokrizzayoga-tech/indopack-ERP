import { useState, useEffect, useMemo } from "react";
import { Layers, Download, Search, RefreshCw, Package } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import { exportToExcel } from "../../utils/excelExport";

export default function AdminRemnantTab() {
  const [products, setProducts] = useState([]);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState("");

  const load = async () => {
    setLoading(true);
    try {
      const res = await fetchStoreApi("/products");
      if (res?.success) setProducts(Array.isArray(res.data) ? res.data : []);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
  }, []);

  const remnants = useMemo(() => {
    const q = search.trim().toLowerCase();
    return products
      .map((p) => ({
        ...p,
        remnant: Number(p?.stokSisaSablon ?? p?.remnantQty ?? 0),
        stockMain: Number(p?.stockQty ?? p?.stock ?? p?.stokFisik ?? 0),
      }))
      .filter((p) => !p.isArchived && p.remnant > 0)
      .filter((p) => {
        if (!q) return true;
        return (
          String(p.name || p.nama || "").toLowerCase().includes(q) ||
          String(p.sku || p.kodeBarang || "").toLowerCase().includes(q) ||
          String(p.customerName || p.brand || "").toLowerCase().includes(q)
        );
      })
      .sort((a, b) => b.remnant - a.remnant);
  }, [products, search]);

  const totalRemnantPcs = remnants.reduce((s, p) => s + p.remnant, 0);

  const handleExport = () => {
    exportToExcel("Rekap_Sisa_Sablon_IndoPack", [
      {
        name: "Sisa Sablon",
        rows: remnants.map((p) => ({
          SKU: p.sku || p.id,
          "Nama Barang": p.name || p.nama || "-",
          Kategori: p.category || p.kategori || "-",
          "Stok Sisa Sablon (pcs)": p.remnant,
          "Stok Utama (pcs)": p.stockMain,
        })),
      },
    ]);
  };

  return (
    <div className="space-y-4">
      <div className="bento-card p-5 flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl bg-amber-50 text-amber-700 flex items-center justify-center shrink-0">
            <Layers size={20} />
          </div>
          <div>
            <h3 className="text-base font-extrabold text-[#111827]">
              Rekap Stok Sisa Sablon ({remnants.length} SKU · {totalRemnantPcs.toLocaleString("id-ID")} pcs)
            </h3>
            <p className="text-xs text-[#6B7280]">Pantau cup hasil cetak berlebih/cadangan yang siap dipakai untuk repeat order atau pengganti QC.</p>
          </div>
        </div>
        <div className="flex items-center gap-2">
          <button type="button" onClick={load} className="btn-secondary text-xs">
            <RefreshCw size={14} className={loading ? "animate-spin" : ""} /> Refresh
          </button>
          <button type="button" onClick={handleExport} disabled={remnants.length === 0} className="btn-brand text-xs">
            <Download size={14} /> Ekspor Excel
          </button>
        </div>
      </div>

      <div className="bento-card p-5 space-y-4">
        <div className="relative max-w-sm">
          <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-[#9CA3AF]" />
          <input
            className="bento-input pl-8 py-1.5 text-xs w-full"
            placeholder="Cari SKU, nama cup, atau brand..."
            value={search}
            onChange={(e) => setSearch(e.target.value)}
          />
        </div>

        {loading ? (
          <div className="py-10 text-center text-xs text-[#6B7280]">Memuat rekap sisa sablon...</div>
        ) : remnants.length === 0 ? (
          <div className="p-8 rounded-xl border border-dashed border-[#E5E7EB] text-center space-y-1.5">
            <Package size={24} className="mx-auto text-[#9CA3AF]" />
            <div className="text-xs font-bold text-[#111827]">Belum ada stok sisa sablon tercatat.</div>
            <div className="text-[11px] text-[#6B7280]">Stok sisa sablon otomatis bertambah saat Work Order produksi selesai dengan surplus cetak.</div>
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[11px] font-bold">
                  <th className="py-2.5 px-3">SKU</th>
                  <th className="py-2.5 px-3">Nama Produk / Desain</th>
                  <th className="py-2.5 px-3">Kategori</th>
                  <th className="py-2.5 px-3 text-right">Sisa Sablon</th>
                  <th className="py-2.5 px-3 text-right">Stok Polos/Utama</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#E5E7EB]">
                {remnants.map((p) => (
                  <tr key={p.id} className="hover:bg-[#F9FAFB]">
                    <td className="py-2.5 px-3 font-mono font-bold text-[#111827]">{p.sku || p.id}</td>
                    <td className="py-2.5 px-3 font-semibold text-[#111827]">{p.name || p.nama || "-"}</td>
                    <td className="py-2.5 px-3 text-[#6B7280]">{p.category || p.kategori || "-"}</td>
                    <td className="py-2.5 px-3 text-right font-extrabold text-amber-700 tabular-nums">
                      {p.remnant.toLocaleString("id-ID")} pcs
                    </td>
                    <td className="py-2.5 px-3 text-right text-[#6B7280] tabular-nums">
                      {p.stockMain.toLocaleString("id-ID")} pcs
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}
