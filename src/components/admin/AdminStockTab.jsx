import { useState } from "react";
import { Package, AlertTriangle, CheckCircle2, Plus, RefreshCw, Search } from "lucide-react";

export default function AdminStockTab() {
  const [search, setSearch] = useState("");
  const [filterKat, setFilterKat] = useState("Semua");

  const [stockItems, setStockItems] = useState([
    { id: "STK-01", name: "Cup PP 16oz Oval Terlaris (8gr)", kategori: "Cup PP Bening", sisa: 4, satuan: "dus (4.000 pcs)", min: 10, status: "Kritis", supplier: "PT Polychem Indo" },
    { id: "STK-02", name: "Tinta Sablon Hitam Matte", kategori: "Tinta Sablon", sisa: 1.2, satuan: "kg", min: 5, status: "Kritis", supplier: "CV Warna Prima" },
    { id: "STK-03", name: "Cup PP 14oz Oval Sedang", kategori: "Cup PP Bening", sisa: 8, satuan: "dus (8.000 pcs)", min: 10, status: "Menipis", supplier: "PT Polychem Indo" },
    { id: "STK-04", name: "Paper Cup 12oz Hot Double Wall", kategori: "Paper Cup", sisa: 15, satuan: "dus (15.000 pcs)", min: 10, status: "Aman", supplier: "PT Paper Packaging" },
    { id: "STK-05", name: "Cup PP 22oz Jumbo Oval", kategori: "Cup PP Bening", sisa: 22, satuan: "dus (22.000 pcs)", min: 10, status: "Aman", supplier: "PT Polychem Indo" },
    { id: "STK-06", name: "Tinta Sablon Putih Solid", kategori: "Tinta Sablon", sisa: 8.5, satuan: "kg", min: 5, status: "Aman", supplier: "CV Warna Prima" },
    { id: "STK-07", name: "Dome Lid 95mm (Tutup Cembung)", kategori: "Lid & Tutup", sisa: 30, satuan: "dus (30.000 pcs)", min: 15, status: "Aman", supplier: "PT Plastik Mitra" },
    { id: "STK-08", name: "Strawless Lid 95mm Eco", kategori: "Lid & Tutup", sisa: 18, satuan: "dus (18.000 pcs)", min: 10, status: "Aman", supplier: "PT Plastik Mitra" },
  ]);

  const filtered = stockItems.filter((item) => {
    const cocokTeks = item.name.toLowerCase().includes(search.toLowerCase()) || item.kategori.toLowerCase().includes(search.toLowerCase());
    const cocokKat = filterKat === "Semua" || item.kategori === filterKat;
    return cocokTeks && cocokKat;
  });

  const getStatusBadge = (status) => {
    switch (status) {
      case "Kritis":
        return <span className="px-2.5 py-1 text-xs font-bold rounded-full bg-red-100 text-red-700">Kritis (Segera PO)</span>;
      case "Menipis":
        return <span className="px-2.5 py-1 text-xs font-bold rounded-full bg-amber-100 text-amber-700">Menipis</span>;
      default:
        return <span className="px-2.5 py-1 text-xs font-bold rounded-full bg-emerald-100 text-emerald-700">Stok Aman</span>;
    }
  };

  return (
    <div className="space-y-6">
      {/* Header Info */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 bg-white p-5 rounded-2xl border border-slate-200 shadow-sm">
        <div>
          <h3 className="font-bold text-slate-800 text-lg flex items-center gap-2">
            <Package className="w-5 h-5 text-red-700" />
            Manajemen Stok Bahan Baku Gudang
          </h3>
          <p className="text-xs text-slate-500">Pantau ketersediaan cup polos, tinta sablon, tutup lid, dan buat Purchase Order ke supplier</p>
        </div>

        <button
          type="button"
          onClick={() => alert("Buka Form PO Pembelian Supplier")}
          className="cursor-pointer bg-red-700 hover:bg-red-800 text-white text-xs sm:text-sm font-bold px-4 py-2.5 rounded-xl flex items-center gap-2 shadow-sm transition self-start sm:self-auto"
        >
          <Plus className="w-4 h-4" />
          <span>Buat PO Supplier</span>
        </button>
      </div>

      {/* Filter and Search */}
      <div className="flex flex-col md:flex-row items-stretch md:items-center justify-between gap-3 bg-white p-4 rounded-2xl border border-slate-200 shadow-sm">
        <div className="relative flex-1">
          <input
            type="text"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Cari nama bahan baku, jenis cup, warna tinta..."
            className="w-full pl-9 pr-4 py-2 rounded-xl border border-slate-200 text-xs sm:text-sm text-slate-800 focus:outline-none focus:border-red-700"
          />
          <Search className="w-4 h-4 text-slate-400 absolute left-3 top-3" />
        </div>

        <div className="flex items-center gap-2 overflow-x-auto pb-1 md:pb-0 text-xs font-bold">
          {["Semua", "Cup PP Bening", "Paper Cup", "Tinta Sablon", "Lid & Tutup"].map((kat) => (
            <button
              key={kat}
              type="button"
              onClick={() => setFilterKat(kat)}
              className={`cursor-pointer px-3.5 py-2 rounded-xl transition ${
                filterKat === kat
                  ? "bg-red-700 text-white shadow-sm"
                  : "bg-slate-100 text-slate-600 hover:bg-slate-200"
              }`}
            >
              {kat}
            </button>
          ))}
        </div>
      </div>

      {/* Stock Table */}
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs sm:text-sm">
            <thead>
              <tr className="bg-slate-50 border-b border-slate-200 text-slate-600 font-bold text-xs uppercase tracking-wider">
                <th className="p-4">Kode &amp; Nama Bahan Baku</th>
                <th className="p-4">Kategori</th>
                <th className="p-4">Sisa Stok Fisik</th>
                <th className="p-4">Ambang Minimum</th>
                <th className="p-4">Status</th>
                <th className="p-4">Supplier Utama</th>
                <th className="p-4 text-right">Aksi</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100 text-slate-700">
              {filtered.map((item) => (
                <tr key={item.id} className="hover:bg-slate-50/80 transition">
                  <td className="p-4">
                    <div className="font-bold text-slate-900">{item.name}</div>
                    <div className="text-xs text-slate-400">{item.id}</div>
                  </td>
                  <td className="p-4 font-semibold text-slate-700">{item.kategori}</td>
                  <td className="p-4 font-bold text-slate-900">
                    {item.sisa} {item.satuan}
                  </td>
                  <td className="p-4 text-slate-500">
                    Min. {item.min} {item.satuan.split(" ")[0]}
                  </td>
                  <td className="p-4">{getStatusBadge(item.status)}</td>
                  <td className="p-4 text-slate-600 text-xs">{item.supplier}</td>
                  <td className="p-4 text-right">
                    <button
                      type="button"
                      onClick={() => alert(`Input stok masuk / PO untuk: ${item.name}`)}
                      className="cursor-pointer text-xs font-bold text-red-700 hover:text-red-800 bg-red-50 hover:bg-red-100 px-3 py-1.5 rounded-lg transition"
                    >
                      Restock PO
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
