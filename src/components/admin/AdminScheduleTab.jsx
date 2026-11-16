import { useState } from "react";
import { Wrench, Clock, CheckCircle2, AlertCircle, Calendar, Plus } from "lucide-react";

export default function AdminScheduleTab() {
  const machines = [
    {
      id: "M1",
      name: "Mesin #1 - Sablon Cup PP Semi-Auto High Speed",
      status: "Beroperasi",
      operator: "Budi Santoso",
      kapasitasHarian: "15.000 pcs / hari",
      tercapaiHariIni: "10.500 pcs",
      progress: 70,
      currentJob: {
        invoice: "INV-2611-092",
        customer: "Kopi Kenangan Senopati",
        cup: "Cup PP 16oz Oval (8gr)",
        qty: "5.000 pcs",
        estSelesai: "14:30 WIB",
      },
      queue: [
        { invoice: "INV-2611-094", customer: "Janji Jiwa Blok M", cup: "Cup PP 14oz Oval", qty: "3.000 pcs" },
        { invoice: "INV-2611-096", customer: "Haus Indonesia Tebet", cup: "Cup PP 16oz Datar", qty: "5.000 pcs" },
      ],
    },
    {
      id: "M2",
      name: "Mesin #2 - Sablon Cup 2 Warna Rotary Multi-Color",
      status: "Setup Film",
      operator: "Ahmad Riyadi",
      kapasitasHarian: "12.000 pcs / hari",
      tercapaiHariIni: "3.000 pcs",
      progress: 25,
      currentJob: {
        invoice: "INV-2611-095",
        customer: "Teh Solo Manis Harum",
        cup: "Cup PP 22oz Jumbo (Merah + Hijau)",
        qty: "10.000 pcs",
        estSelesai: "17:00 WIB",
      },
      queue: [
        { invoice: "INV-2611-098", customer: "Fore Coffee Pondok Indah", cup: "Cup PET 16oz Bening", qty: "4.000 pcs" },
      ],
    },
    {
      id: "M3",
      name: "Mesin #3 - Paper Cup & Cup Injeksi Rotary",
      status: "Beroperasi",
      operator: "Dedi Kurniawan",
      kapasitasHarian: "10.000 pcs / hari",
      tercapaiHariIni: "9.000 pcs",
      progress: 90,
      currentJob: {
        invoice: "INV-2611-089",
        customer: "Boba Time Ciledug",
        cup: "Paper Cup 12oz Double Wall",
        qty: "3.000 pcs",
        estSelesai: "12:15 WIB (Selesai QC)",
      },
      queue: [
        { invoice: "INV-2611-091", customer: "Anomali Coffee Kemang", cup: "Paper Cup 8oz Hot", qty: "2.500 pcs" },
      ],
    },
  ];

  return (
    <div className="space-y-6">
      {/* Header Info */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 bg-white p-5 rounded-2xl border border-slate-200 shadow-sm">
        <div>
          <h3 className="font-bold text-slate-800 text-lg flex items-center gap-2">
            <Wrench className="w-5 h-5 text-red-700" />
            Jadwal Sablon &amp; Utilisasi Mesin Pabrik
          </h3>
          <p className="text-xs text-slate-500">Pantau kapasitas produksi harian, operator yang bertugas, dan estimasi waktu selesai</p>
        </div>

        <div className="flex items-center gap-2">
          <span className="px-3 py-1.5 rounded-xl bg-emerald-50 text-emerald-800 border border-emerald-200 text-xs font-bold flex items-center gap-1.5">
            <span className="w-2 h-2 rounded-full bg-emerald-600 animate-pulse"></span>
            3 Mesin Siap Jalan
          </span>
        </div>
      </div>

      {/* Mesin Cards */}
      <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
        {machines.map((m) => (
          <div key={m.id} className="bg-white rounded-2xl border border-slate-200 p-5 shadow-sm flex flex-col justify-between">
            <div>
              <div className="flex items-center justify-between mb-2">
                <span className="text-xs font-black text-red-700 uppercase tracking-wider">{m.id}</span>
                <span
                  className={`px-2.5 py-0.5 text-xs font-bold rounded-full ${
                    m.status === "Beroperasi"
                      ? "bg-emerald-100 text-emerald-800"
                      : "bg-blue-100 text-blue-800"
                  }`}
                >
                  {m.status}
                </span>
              </div>

              <h4 className="font-bold text-slate-900 text-sm mb-1">{m.name}</h4>
              <p className="text-xs text-slate-500 mb-3">Operator: <strong className="text-slate-700">{m.operator}</strong></p>

              {/* Progress Bar */}
              <div className="bg-slate-50 p-3 rounded-xl border border-slate-100 mb-4">
                <div className="flex items-center justify-between text-xs text-slate-600 mb-1.5">
                  <span>Target Harian: {m.tercapaiHariIni}</span>
                  <span className="font-bold text-slate-900">{m.progress}%</span>
                </div>
                <div className="w-full bg-slate-200 h-2 rounded-full overflow-hidden">
                  <div
                    className={`h-full rounded-full transition-all duration-500 ${
                      m.status === "Beroperasi" ? "bg-emerald-600" : "bg-blue-600"
                    }`}
                    style={{ width: `${m.progress}%` }}
                  ></div>
                </div>
                <p className="text-[10px] text-slate-400 mt-1">Kapasitas Maksimal: {m.kapasitasHarian}</p>
              </div>

              {/* Current Job */}
              <div className="p-3 bg-red-50/50 rounded-xl border border-red-100 mb-4 text-xs">
                <span className="text-[10px] uppercase font-bold text-red-700 block mb-1">Sedang Dikerjakan:</span>
                <div className="font-bold text-slate-900">{m.currentJob.customer}</div>
                <div className="text-slate-600">{m.currentJob.cup} ({m.currentJob.qty})</div>
                <div className="text-red-700 font-semibold mt-1 flex items-center gap-1">
                  <Clock className="w-3.5 h-3.5" /> Est. Selesai: {m.currentJob.estSelesai}
                </div>
              </div>

              {/* Antrean Berikutnya */}
              <div>
                <span className="text-[11px] font-bold text-slate-600 block mb-2">Antrean Job Mesin Ini ({m.queue.length}):</span>
                <div className="space-y-1.5">
                  {m.queue.map((q, idx) => (
                    <div key={idx} className="p-2 bg-slate-50 rounded-lg text-xs flex items-center justify-between">
                      <div>
                        <div className="font-semibold text-slate-800">{q.customer}</div>
                        <div className="text-[11px] text-slate-500">{q.cup}</div>
                      </div>
                      <span className="font-bold text-slate-700 text-xs">{q.qty}</span>
                    </div>
                  ))}
                </div>
              </div>
            </div>

            <button
              type="button"
              onClick={() => alert(`Kelola antrean dan pergantian screen film untuk ${m.name}`)}
              className="cursor-pointer w-full mt-5 py-2 bg-slate-100 hover:bg-slate-200 text-slate-800 text-xs font-bold rounded-xl transition text-center"
            >
              Atur Antrean Mesin
            </button>
          </div>
        ))}
      </div>
    </div>
  );
}
