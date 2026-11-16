import { useState } from "react";
import {
  Search,
  Filter,
  Plus,
  Send,
  Printer,
  CheckCircle2,
  Clock,
  AlertCircle,
  FileText,
  ChevronDown,
  X,
} from "lucide-react";

export default function AdminOrdersTab({ onOpenNewOrder }) {
  const [search, setSearch] = useState("");
  const [filterStatus, setFilterStatus] = useState("Semua");

  const [orders, setOrders] = useState([
    {
      id: "INV-2611-095",
      customer: "Teh Solo Manis Harum",
      hp: "6281234567890",
      item: "Cup PP 22oz Oval",
      qty: 10000,
      total: 8800000,
      dp: 0,
      sisa: 8800000,
      status: "Menunggu DP",
      tgl: "15 Nov 2026",
      sablon: "2 Warna (Merah + Hijau)",
      mesin: "Mesin 2",
    },
    {
      id: "INV-2611-092",
      customer: "Kopi Kenangan Senopati",
      hp: "6281987654321",
      item: "Cup PP 16oz Oval (8gr)",
      qty: 5000,
      total: 3750000,
      dp: 2000000,
      sisa: 1750000,
      status: "Naik Cetak",
      tgl: "14 Nov 2026",
      sablon: "1 Warna (Hitam) 2 Sisi",
      mesin: "Mesin 1",
    },
    {
      id: "INV-2611-089",
      customer: "Boba Time Ciledug",
      hp: "6285712345678",
      item: "Paper Cup 12oz Double Wall",
      qty: 3000,
      total: 2940000,
      dp: 2940000,
      sisa: 0,
      status: "Siap Kirim",
      tgl: "13 Nov 2026",
      sablon: "Sablon Coklat Tua",
      mesin: "Mesin 3",
    },
    {
      id: "INV-2611-082",
      customer: "Daily Matcha Bar Bintaro",
      hp: "6287811223344",
      item: "Cup PP Dof 16oz Frosted",
      qty: 2000,
      total: 1700000,
      dp: 1700000,
      sisa: 0,
      status: "Selesai",
      tgl: "11 Nov 2026",
      sablon: "1 Warna (Putih)",
      mesin: "Mesin 1",
    },
    {
      id: "INV-2611-078",
      customer: "Kopi Nako Bogor",
      hp: "6281355667788",
      item: "Paper Cup 8oz Hot Coffee",
      qty: 5000,
      total: 3500000,
      dp: 3500000,
      sisa: 0,
      status: "Selesai",
      tgl: "10 Nov 2026",
      sablon: "Sablon Hitam Elegan",
      mesin: "Mesin 3",
    },
  ]);

  const filtered = orders.filter((o) => {
    const cocokTeks =
      o.id.toLowerCase().includes(search.toLowerCase()) ||
      o.customer.toLowerCase().includes(search.toLowerCase()) ||
      o.item.toLowerCase().includes(search.toLowerCase());
    const cocokStatus = filterStatus === "Semua" || o.status === filterStatus;
    return cocokTeks && cocokStatus;
  });

  const kirimWa = (o) => {
    const text = `Halo Kak ${o.customer}, terima kasih telah memesan di IndoPack Lestari.\n\nNomor Invoice: ${o.id}\nItem: ${o.item} (${o.qty.toLocaleString()} pcs)\nTotal: Rp ${o.total.toLocaleString()}\nStatus: ${o.status}\n\nAda yang dapat kami bantu seputar pesanan Anda?`;
    window.open(`https://wa.me/${o.hp}?text=${encodeURIComponent(text)}`, "_blank");
  };

  const getStatusBadge = (status) => {
    switch (status) {
      case "Menunggu DP":
        return <span className="px-2.5 py-1 text-xs font-bold rounded-full bg-amber-100 text-amber-800">Menunggu DP</span>;
      case "Naik Cetak":
        return (
          <span className="px-2.5 py-1 text-xs font-bold rounded-full bg-blue-100 text-blue-800 inline-flex items-center gap-1.5">
            <span className="w-1.5 h-1.5 rounded-full bg-blue-600 animate-pulse"></span>
            Naik Cetak
          </span>
        );
      case "Siap Kirim":
        return <span className="px-2.5 py-1 text-xs font-bold rounded-full bg-emerald-100 text-emerald-800">Siap Kirim</span>;
      case "Selesai":
        return <span className="px-2.5 py-1 text-xs font-bold rounded-full bg-slate-100 text-slate-700">Selesai</span>;
      default:
        return <span className="px-2.5 py-1 text-xs font-bold rounded-full bg-slate-100 text-slate-600">{status}</span>;
    }
  };

  return (
    <div className="space-y-6">
      {/* Top Header Controls */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 bg-white p-5 rounded-2xl border border-slate-200 shadow-sm">
        <div>
          <h3 className="font-bold text-slate-800 text-lg">Daftar Pesanan &amp; Invoice Sablon</h3>
          <p className="text-xs text-slate-500">Kelola konfirmasi pembayaran, antrean produksi, dan pengiriman invoice</p>
        </div>

        <button
          type="button"
          onClick={onOpenNewOrder}
          className="cursor-pointer bg-red-700 hover:bg-red-800 text-white text-xs sm:text-sm font-bold px-4 py-2.5 rounded-xl flex items-center gap-2 shadow-sm transition self-start sm:self-auto"
        >
          <Plus className="w-4 h-4" />
          <span>Buat Pesanan Baru</span>
        </button>
      </div>

      {/* Filter and Search Bar */}
      <div className="flex flex-col md:flex-row items-stretch md:items-center justify-between gap-3 bg-white p-4 rounded-2xl border border-slate-200 shadow-sm">
        <div className="relative flex-1">
          <input
            type="text"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
            placeholder="Cari nomor invoice, nama cafe/pelanggan, jenis cup..."
            className="w-full pl-9 pr-4 py-2 rounded-xl border border-slate-200 text-xs sm:text-sm text-slate-800 focus:outline-none focus:border-red-700"
          />
          <Search className="w-4 h-4 text-slate-400 absolute left-3 top-3" />
        </div>

        <div className="flex items-center gap-2 overflow-x-auto pb-1 md:pb-0 text-xs font-bold">
          {["Semua", "Menunggu DP", "Naik Cetak", "Siap Kirim", "Selesai"].map((st) => (
            <button
              key={st}
              type="button"
              onClick={() => setFilterStatus(st)}
              className={`cursor-pointer px-3.5 py-2 rounded-xl transition ${
                filterStatus === st
                  ? "bg-red-700 text-white shadow-sm"
                  : "bg-slate-100 text-slate-600 hover:bg-slate-200"
              }`}
            >
              {st}
            </button>
          ))}
        </div>
      </div>

      {/* Order Table */}
      <div className="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs sm:text-sm">
            <thead>
              <tr className="bg-slate-50 border-b border-slate-200 text-slate-600 font-bold text-xs uppercase tracking-wider">
                <th className="p-4">No. Invoice &amp; Tgl</th>
                <th className="p-4">Nama Pelanggan</th>
                <th className="p-4">Spesifikasi Cup &amp; Sablon</th>
                <th className="p-4">Jumlah (pcs)</th>
                <th className="p-4">Total Nilai</th>
                <th className="p-4">Status</th>
                <th className="p-4 text-right">Aksi Cepat</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100 text-slate-700">
              {filtered.length === 0 ? (
                <tr>
                  <td colSpan={7} className="p-8 text-center text-slate-400">
                    Tidak ada pesanan yang sesuai dengan filter.
                  </td>
                </tr>
              ) : (
                filtered.map((o) => (
                  <tr key={o.id} className="hover:bg-slate-50/80 transition">
                    <td className="p-4">
                      <div className="font-bold text-slate-900">{o.id}</div>
                      <div className="text-xs text-slate-400">{o.tgl}</div>
                    </td>
                    <td className="p-4">
                      <div className="font-bold text-slate-800">{o.customer}</div>
                      <div className="text-xs text-slate-500">{o.hp}</div>
                    </td>
                    <td className="p-4">
                      <div className="font-semibold text-slate-800">{o.item}</div>
                      <div className="text-xs text-slate-500">{o.sablon}</div>
                    </td>
                    <td className="p-4 font-bold text-slate-800">
                      {o.qty.toLocaleString()}
                    </td>
                    <td className="p-4">
                      <div className="font-bold text-slate-900">Rp {o.total.toLocaleString()}</div>
                      {o.sisa > 0 ? (
                        <div className="text-[11px] text-amber-600 font-semibold">Sisa: Rp {o.sisa.toLocaleString()}</div>
                      ) : (
                        <div className="text-[11px] text-emerald-600 font-semibold">Lunas 100%</div>
                      )}
                    </td>
                    <td className="p-4">{getStatusBadge(o.status)}</td>
                    <td className="p-4 text-right">
                      <div className="flex items-center justify-end gap-1.5">
                        <button
                          type="button"
                          onClick={() => kirimWa(o)}
                          title="Hubungi / Kirim WA"
                          className="cursor-pointer p-2 rounded-lg bg-emerald-50 text-emerald-700 hover:bg-emerald-100 transition"
                        >
                          <Send className="w-4 h-4" />
                        </button>
                        <button
                          type="button"
                          onClick={() => alert(`Cetak Surat Jalan / Invoice: ${o.id}`)}
                          title="Cetak Surat Jalan"
                          className="cursor-pointer p-2 rounded-lg bg-slate-100 text-slate-700 hover:bg-slate-200 transition"
                        >
                          <Printer className="w-4 h-4" />
                        </button>
                      </div>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
}
