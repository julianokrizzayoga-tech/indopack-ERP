import { useState } from "react";
import {
  TrendingUp,
  DollarSign,
  AlertTriangle,
  Clock,
  CheckCircle2,
  Package,
  Wrench,
  ChevronRight,
  ArrowUpRight,
  Plus,
  Send,
  FileText,
  ShieldCheck,
  RefreshCw,
} from "lucide-react";

export default function AdminOverviewTab({ onSwitchTab, onOpenNewOrder }) {
  const [periode, setPeriode] = useState("bulan");

  // Metrik dinamis berdasarkan periode
  const metricsData = {
    hari: {
      omset: "Rp 6.850.000",
      target: "Rp 5.000.000",
      omsetProgress: 100,
      omsetGrowth: "+37.0%",
      laba: "Rp 2.450.000",
      margin: "35.8%",
      piutang: "Rp 18.650.000",
      piutangCount: 12,
      jatuhTempo: "Rp 1.500.000",
      volume: "18.500 pcs",
      kapasitas: "88%",
    },
    minggu: {
      omset: "Rp 34.200.000",
      target: "Rp 35.000.000",
      omsetProgress: 97.7,
      omsetGrowth: "+11.4%",
      laba: "Rp 11.900.000",
      margin: "34.8%",
      piutang: "Rp 18.650.000",
      piutangCount: 12,
      jatuhTempo: "Rp 6.200.000",
      volume: "82.000 pcs",
      kapasitas: "94%",
    },
    bulan: {
      omset: "Rp 128.450.000",
      target: "Rp 150.000.000",
      omsetProgress: 85.6,
      omsetGrowth: "+14.2%",
      laba: "Rp 44.120.000",
      margin: "34.3%",
      piutang: "Rp 18.650.000",
      piutangCount: 12,
      jatuhTempo: "Rp 6.200.000",
      volume: "312.000 pcs",
      kapasitas: "92%",
    },
    tahun: {
      omset: "Rp 1.450.800.000",
      target: "Rp 1.600.000.000",
      omsetProgress: 90.6,
      omsetGrowth: "+22.5%",
      laba: "Rp 508.000.000",
      margin: "35.0%",
      piutang: "Rp 18.650.000",
      piutangCount: 12,
      jatuhTempo: "Rp 6.200.000",
      volume: "3.480.000 pcs",
      kapasitas: "89%",
    },
  };

  const m = metricsData[periode] || metricsData.bulan;

  return (
    <div className="space-y-6">
      {/* Top Filter & Quick CTA */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 bg-white p-4 sm:p-5 rounded-2xl border border-slate-200 shadow-sm">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl bg-red-50 text-red-700 flex items-center justify-center font-bold">
            <TrendingUp className="w-5 h-5" />
          </div>
          <div>
            <h3 className="font-bold text-slate-800 text-sm sm:text-base">Ringkasan Operasional Pabrik</h3>
            <p className="text-xs text-slate-500">Pantau kinerja keuangan, antrean cetak sablon & gudang secara real-time</p>
          </div>
        </div>

        <div className="flex items-center gap-3">
          <div className="flex items-center gap-2 bg-slate-100 px-3 py-1.5 rounded-xl border border-slate-200 text-xs font-semibold text-slate-700">
            <span>Periode:</span>
            <select
              value={periode}
              onChange={(e) => setPeriode(e.target.value)}
              className="bg-transparent text-red-700 font-bold focus:outline-none cursor-pointer"
            >
              <option value="hari">Hari Ini</option>
              <option value="minggu">Minggu Ini</option>
              <option value="bulan">Bulan Ini (November 2026)</option>
              <option value="tahun">Tahun 2026</option>
            </select>
          </div>

          <button
            type="button"
            onClick={onOpenNewOrder}
            className="cursor-pointer bg-red-700 hover:bg-red-800 text-white text-xs font-bold px-4 py-2 rounded-xl flex items-center gap-1.5 shadow-sm transition"
          >
            <Plus className="w-4 h-4" />
            <span>Pesanan Baru</span>
          </button>
        </div>
      </div>

      {/* Alert Banner: Stok Bahan Kritis */}
      <div className="bg-gradient-to-r from-red-50 via-rose-50 to-amber-50 border border-red-200 rounded-2xl p-4 sm:p-5 flex flex-col md:flex-row md:items-center justify-between gap-4 shadow-sm">
        <div className="flex items-start sm:items-center gap-3.5">
          <div className="w-10 h-10 rounded-xl bg-red-600 text-white flex items-center justify-center shrink-0 shadow-md">
            <AlertTriangle className="w-5 h-5" />
          </div>
          <div>
            <h4 className="text-sm font-bold text-red-900">Perhatian: 2 Bahan Baku Mencapai Ambang Batas Kritis</h4>
            <p className="text-xs text-red-700/90 mt-0.5">
              <strong>Cup PP 16oz Oval</strong> (Sisa 4 dus) dan <strong>Tinta Sablon Hitam Matte</strong> (Sisa 1.2 kg). Segera buat PO ke supplier.
            </p>
          </div>
        </div>
        <button
          type="button"
          onClick={() => onSwitchTab("stok")}
          className="cursor-pointer shrink-0 px-4 py-2 bg-red-700 hover:bg-red-800 text-white text-xs font-bold rounded-xl transition shadow-sm"
        >
          Cek &amp; Restock Bahan
        </button>
      </div>

      {/* Bento Grid 4 Kartu KPI */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4 sm:gap-6">
        {/* Metrik 1: Total Omset */}
        <div className="bg-white rounded-2xl p-5 border border-slate-200 shadow-sm hover:border-slate-300 transition">
          <div className="flex items-center justify-between text-slate-500 mb-2">
            <span className="text-xs font-bold uppercase tracking-wider">Total Penjualan</span>
            <span className="text-emerald-700 text-xs font-bold flex items-center gap-0.5 bg-emerald-50 px-2 py-0.5 rounded-full">
              {m.omsetGrowth}
            </span>
          </div>
          <div className="text-2xl font-black text-slate-800">{m.omset}</div>
          <div className="mt-3 flex items-center justify-between text-xs text-slate-500 pt-3 border-t border-slate-100">
            <span>Target: {m.target}</span>
            <span className="font-bold text-slate-700">{m.omsetProgress}%</span>
          </div>
          <div className="w-full bg-slate-100 h-2 rounded-full mt-1.5 overflow-hidden">
            <div className="bg-red-700 h-full rounded-full transition-all duration-500" style={{ width: `${Math.min(100, m.omsetProgress)}%` }}></div>
          </div>
        </div>

        {/* Metrik 2: Estimasi Laba Kotor */}
        <div className="bg-white rounded-2xl p-5 border border-slate-200 shadow-sm hover:border-slate-300 transition">
          <div className="flex items-center justify-between text-slate-500 mb-2">
            <span className="text-xs font-bold uppercase tracking-wider">Estimasi Laba Kotor</span>
            <span className="text-xs font-bold bg-slate-100 text-slate-700 px-2 py-0.5 rounded-full">
              HPP Valid
            </span>
          </div>
          <div className="text-2xl font-black text-emerald-600">{m.laba}</div>
          <div className="mt-3 flex items-center justify-between text-xs text-slate-500 pt-3 border-t border-slate-100">
            <span>Margin Keuntungan</span>
            <span className="font-bold text-emerald-700">{m.margin}</span>
          </div>
          <p className="text-[11px] text-slate-400 mt-1">Setelah HPP cup, tinta, listrik &amp; upah</p>
        </div>

        {/* Metrik 3: Piutang Pelanggan */}
        <div className="bg-white rounded-2xl p-5 border border-slate-200 shadow-sm hover:border-slate-300 transition">
          <div className="flex items-center justify-between text-slate-500 mb-2">
            <span className="text-xs font-bold uppercase tracking-wider">Piutang Pelanggan</span>
            <span className="text-xs font-bold bg-amber-50 text-amber-700 px-2 py-0.5 rounded-full">
              {m.piutangCount} Invoice
            </span>
          </div>
          <div className="text-2xl font-black text-amber-600">{m.piutang}</div>
          <div className="mt-3 flex items-center justify-between text-xs text-slate-500 pt-3 border-t border-slate-100">
            <span>Jatuh tempo minggu ini</span>
            <span className="font-bold text-red-600">{m.jatuhTempo}</span>
          </div>
          <p className="text-[11px] text-slate-400 mt-1">Perlu follow-up reminder via WhatsApp</p>
        </div>

        {/* Metrik 4: Volume Produksi */}
        <div className="bg-white rounded-2xl p-5 border border-slate-200 shadow-sm hover:border-slate-300 transition">
          <div className="flex items-center justify-between text-slate-500 mb-2">
            <span className="text-xs font-bold uppercase tracking-wider">Volume Cetak Cup</span>
            <span className="text-xs font-bold bg-blue-50 text-blue-700 px-2 py-0.5 rounded-full">
              3 Mesin
            </span>
          </div>
          <div className="text-2xl font-black text-slate-800">{m.volume}</div>
          <div className="mt-3 flex items-center justify-between text-xs text-slate-500 pt-3 border-t border-slate-100">
            <span>Kapasitas Terpakai</span>
            <span className="font-bold text-slate-700">{m.kapasitas}</span>
          </div>
          <div className="w-full bg-slate-100 h-2 rounded-full mt-1.5 overflow-hidden">
            <div className="bg-blue-600 h-full rounded-full transition-all duration-500" style={{ width: m.kapasitas }}></div>
          </div>
        </div>
      </div>

      {/* Main Grid: Pipeline Pesanan Sablon & Status Mesin */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">

        {/* Kolom Kiri: Antrean Pesanan & Status Pipeline (2 Cols) */}
        <div className="lg:col-span-2 bg-white rounded-2xl p-5 sm:p-6 border border-slate-200 shadow-sm flex flex-col justify-between">
          <div>
            <div className="flex items-center justify-between mb-4 pb-3 border-b border-slate-100">
              <div>
                <h3 className="font-bold text-slate-800 text-base">Antrean Pesanan Sablon &amp; Status Produksi</h3>
                <p className="text-xs text-slate-500">Pantau proses dari DP, cetak, QC hingga siap ambil/kirim</p>
              </div>
              <button
                type="button"
                onClick={() => onSwitchTab("pesanan")}
                className="cursor-pointer text-xs font-bold text-red-700 hover:text-red-800 flex items-center gap-1"
              >
                Lihat Semua (48) <ChevronRight className="w-4 h-4" />
              </button>
            </div>

            {/* Pipeline Stage Pills */}
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 mb-5">
              <div className="bg-slate-50 p-3 rounded-xl border border-slate-200/80 text-center">
                <span className="text-[11px] font-semibold text-slate-500 block">Antre Desain</span>
                <span className="text-xl font-black text-slate-800">6</span>
                <span className="text-[10px] text-slate-400 block">Setting film</span>
              </div>
              <div className="bg-blue-50/70 p-3 rounded-xl border border-blue-200/80 text-center">
                <span className="text-[11px] font-semibold text-blue-700 block">Naik Cetak</span>
                <span className="text-xl font-black text-blue-700">8</span>
                <span className="text-[10px] text-blue-500 block">Mesin aktif</span>
              </div>
              <div className="bg-amber-50/70 p-3 rounded-xl border border-amber-200/80 text-center">
                <span className="text-[11px] font-semibold text-amber-700 block">Pengeringan/QC</span>
                <span className="text-xl font-black text-amber-700">5</span>
                <span className="text-[10px] text-amber-600 block">Cek ketebalan</span>
              </div>
              <div className="bg-emerald-50/70 p-3 rounded-xl border border-emerald-200/80 text-center">
                <span className="text-[11px] font-semibold text-emerald-700 block">Siap Kirim</span>
                <span className="text-xl font-black text-emerald-700">11</span>
                <span className="text-[10px] text-emerald-600 block">Packing dus</span>
              </div>
            </div>

            {/* Tabel Transaksi Terkini */}
            <div className="overflow-x-auto">
              <table className="w-full text-left text-xs">
                <thead>
                  <tr className="text-slate-400 border-b border-slate-100 font-semibold pb-2">
                    <th className="py-2.5">Invoice / Brand</th>
                    <th className="py-2.5">Item Cup &amp; Warna</th>
                    <th className="py-2.5">Jumlah</th>
                    <th className="py-2.5">Status Produksi</th>
                    <th className="py-2.5 text-right">Aksi</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 text-slate-700">
                  <tr className="hover:bg-slate-50/80">
                    <td className="py-3">
                      <div className="font-bold text-slate-800">INV-2611-092</div>
                      <div className="text-[11px] text-slate-500">Kopi Kenangan Senopati</div>
                    </td>
                    <td className="py-3">
                      <div className="font-semibold text-slate-800">Cup PP 16oz Oval (8gr)</div>
                      <div className="text-[11px] text-slate-500">Sablon 1 Warna (Hitam) 2 Sisi</div>
                    </td>
                    <td className="py-3 font-bold text-slate-800">5.000 pcs</td>
                    <td className="py-3">
                      <span className="px-2.5 py-1 text-[11px] bg-blue-100 text-blue-800 rounded-full font-bold inline-flex items-center gap-1.5">
                        <span className="w-1.5 h-1.5 rounded-full bg-blue-600 animate-pulse"></span>
                        Mesin 1 (70%)
                      </span>
                    </td>
                    <td className="py-3 text-right">
                      <button
                        type="button"
                        onClick={() => alert("Lihat detail invoice INV-2611-092")}
                        className="cursor-pointer text-slate-600 hover:text-red-700 font-bold p-1"
                      >
                        Detail
                      </button>
                    </td>
                  </tr>

                  <tr className="hover:bg-slate-50/80">
                    <td className="py-3">
                      <div className="font-bold text-slate-800">INV-2611-095</div>
                      <div className="text-[11px] text-slate-500">Teh Solo Manis Harum</div>
                    </td>
                    <td className="py-3">
                      <div className="font-semibold text-slate-800">Cup PP 22oz Jumbo</div>
                      <div className="text-[11px] text-slate-500">Sablon 2 Warna (Merah + Hijau)</div>
                    </td>
                    <td className="py-3 font-bold text-slate-800">10.000 pcs</td>
                    <td className="py-3">
                      <span className="px-2.5 py-1 text-[11px] bg-amber-100 text-amber-800 rounded-full font-bold inline-flex items-center gap-1.5">
                        Menunggu DP
                      </span>
                    </td>
                    <td className="py-3 text-right">
                      <button
                        type="button"
                        onClick={() => alert("Kirim reminder invoice via WhatsApp ke Teh Solo")}
                        className="cursor-pointer text-red-700 hover:text-red-800 font-bold p-1"
                      >
                        Kirim WA
                      </button>
                    </td>
                  </tr>

                  <tr className="hover:bg-slate-50/80">
                    <td className="py-3">
                      <div className="font-bold text-slate-800">INV-2611-089</div>
                      <div className="text-[11px] text-slate-500">Boba Time Ciledug</div>
                    </td>
                    <td className="py-3">
                      <div className="font-semibold text-slate-800">Paper Cup 12oz Hot Double Wall</div>
                      <div className="text-[11px] text-slate-500">Sablon Coklat Tua</div>
                    </td>
                    <td className="py-3 font-bold text-slate-800">3.000 pcs</td>
                    <td className="py-3">
                      <span className="px-2.5 py-1 text-[11px] bg-emerald-100 text-emerald-800 rounded-full font-bold inline-flex items-center gap-1.5">
                        Siap Kirim
                      </span>
                    </td>
                    <td className="py-3 text-right">
                      <button
                        type="button"
                        onClick={() => alert("Cetak Surat Jalan untuk INV-2611-089")}
                        className="cursor-pointer text-emerald-700 hover:text-emerald-800 font-bold p-1"
                      >
                        Surat Jalan
                      </button>
                    </td>
                  </tr>
                </tbody>
              </table>
            </div>
          </div>
        </div>

        {/* Kolom Kanan: Status Mesin Sablon & Persetujuan Owner (1 Col) */}
        <div className="space-y-6">

          {/* Kartu Status Mesin Sablon */}
          <div className="bg-white rounded-2xl p-5 border border-slate-200 shadow-sm">
            <div className="flex items-center justify-between mb-3 pb-2 border-b border-slate-100">
              <h3 className="font-bold text-slate-800 text-sm flex items-center gap-2">
                <Wrench className="w-4 h-4 text-red-700" />
                Status Mesin Sablon
              </h3>
              <span className="text-xs font-bold text-emerald-700 bg-emerald-50 px-2 py-0.5 rounded-full">
                3 Aktif
              </span>
            </div>

            <div className="space-y-3.5">
              {/* Mesin 1 */}
              <div className="p-3 bg-slate-50 rounded-xl border border-slate-200">
                <div className="flex items-center justify-between text-xs mb-1">
                  <span className="font-bold text-slate-800">Mesin #1 (PP Semi-Auto)</span>
                  <span className="text-emerald-700 font-bold">Running</span>
                </div>
                <div className="text-[11px] text-slate-500 mb-2">Kopi Kenangan 16oz (3.500 / 5.000)</div>
                <div className="w-full bg-slate-200 h-2 rounded-full overflow-hidden">
                  <div className="bg-emerald-600 h-full rounded-full" style={{ width: "70%" }}></div>
                </div>
              </div>

              {/* Mesin 2 */}
              <div className="p-3 bg-slate-50 rounded-xl border border-slate-200">
                <div className="flex items-center justify-between text-xs mb-1">
                  <span className="font-bold text-slate-800">Mesin #2 (Sablon 2 Warna)</span>
                  <span className="text-blue-700 font-bold">Setup Film</span>
                </div>
                <div className="text-[11px] text-slate-500 mb-2">Teh Solo 22oz (Mulai pk 13.00)</div>
                <div className="w-full bg-slate-200 h-2 rounded-full overflow-hidden">
                  <div className="bg-blue-600 h-full rounded-full" style={{ width: "25%" }}></div>
                </div>
              </div>

              {/* Mesin 3 */}
              <div className="p-3 bg-slate-50 rounded-xl border border-slate-200">
                <div className="flex items-center justify-between text-xs mb-1">
                  <span className="font-bold text-slate-800">Mesin #3 (Paper Cup Rotary)</span>
                  <span className="text-emerald-700 font-bold">Running</span>
                </div>
                <div className="text-[11px] text-slate-500 mb-2">Kopi Nako 8oz (1.800 / 2.000)</div>
                <div className="w-full bg-slate-200 h-2 rounded-full overflow-hidden">
                  <div className="bg-emerald-600 h-full rounded-full" style={{ width: "90%" }}></div>
                </div>
              </div>
            </div>
          </div>

          {/* Kartu Persetujuan Khusus Owner */}
          <div className="bg-white rounded-2xl p-5 border border-slate-200 shadow-sm">
            <div className="flex items-center justify-between mb-3 pb-2 border-b border-slate-100">
              <h3 className="font-bold text-slate-800 text-sm flex items-center gap-2">
                <ShieldCheck className="w-4 h-4 text-red-700" />
                Persetujuan Khusus
              </h3>
              <span className="text-xs font-bold text-red-700 bg-red-50 px-2 py-0.5 rounded-full">
                1 Pending
              </span>
            </div>

            <div className="p-3 bg-red-50/70 border border-red-200 rounded-xl text-xs">
              <div className="flex items-center justify-between font-bold text-red-950">
                <span>Diskon Khusus 12%</span>
                <span className="text-[10px] text-slate-500 font-normal">Hari ini</span>
              </div>
              <p className="text-[11px] text-slate-600 mt-1">Pemesan: Kopi Janji Jiwa (Total 20.000 pcs)</p>
              <div className="mt-2.5 flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => alert("Diskon disetujui")}
                  className="cursor-pointer flex-1 py-1.5 bg-red-700 hover:bg-red-800 text-white font-bold rounded-lg transition text-[11px]"
                >
                  Setujui
                </button>
                <button
                  type="button"
                  onClick={() => alert("Diskon ditolak")}
                  className="cursor-pointer flex-1 py-1.5 bg-slate-100 hover:bg-slate-200 text-slate-700 font-bold rounded-lg transition text-[11px]"
                >
                  Tolak
                </button>
              </div>
            </div>
          </div>

        </div>

      </div>
    </div>
  );
}
