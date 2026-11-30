import { useState, useEffect, useMemo } from "react";
import { Factory, Clock, CheckCircle2, AlertCircle, Plus, X, Wrench, Download, Calendar, UserCheck, Play, Settings2 } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import { subscribeVpsSync } from "../../utils/vpsRealtime";
import { exportEmployeePerformanceExcel } from "../../utils/excelExport";
import CategoryDonutChart from "../shared/CategoryDonutChart";
import MachineManagerModal, { DEFAULT_PRODUCTION_MACHINES, summarizeMachines } from "../shared/MachineManagerModal";
import CreateScheduleDrawer from "./CreateScheduleDrawer";
import ProductionCalendarView from "./ProductionCalendarView";
import PeriodFilterBar from "../shared/PeriodFilterBar";
import IndoDateInput from "../shared/IndoDateInput";
import { getPeriodLabel, isTodayDate, matchPeriodDate } from "../../utils/periodFilter";

export default function AdminScheduleTab({ userRole = "Owner", userEmail = "" }) {
  const normRole = String(userRole || "").trim().toLowerCase();
  const isOperator = ["operator", "warehouse staff", "staff", "kasir", "gudang"].includes(normRole);

  const [subTab, setSubTab] = useState(isOperator ? "OPERATOR" : "SPK"); // SPK | CALENDAR | OPERATOR | WORK_ORDER | MAINTENANCE
  const [invoices, setInvoices] = useState([]);
  const [products, setProducts] = useState([]);
  const [workOrders, setWorkOrders] = useState([]);
  const [schedules, setSchedules] = useState([]);
  const [machines, setMachines] = useState(DEFAULT_PRODUCTION_MACHINES);
  const [isMachineModalOpen, setIsMachineModalOpen] = useState(false);
  const [staffOptions, setStaffOptions] = useState([]);
  const [selectedCalendarDate, setSelectedCalendarDate] = useState(new Date().toISOString().slice(0, 10));
  const [scheduleDrawer, setScheduleDrawer] = useState({ open: false, date: new Date().toISOString().slice(0, 10), schedule: null });
  const [opFilterName, setOpFilterName] = useState("ALL");
  const [opFilterStatus, setOpFilterStatus] = useState("ALL");
  const [riwayatPeriod, setRiwayatPeriod] = useState("today");
  const [riwayatCustom, setRiwayatCustom] = useState({ start: "", end: "" });
  const [opFinishTarget, setOpFinishTarget] = useState(null);
  const [opFinishForm, setOpFinishForm] = useState({
    jamAktualMulai: "08:00",
    jamAktualSelesai: "12:00",
    qtyJadi: 0,
    qtyReject: 0,
    catatanOperator: "",
    modeSelesai: "SELESAI",
    halangan: "",
    alasanTelat: "",
    fotoHasilUrl: "",
    fotoHasilName: ""
  });
  const [opFinishError, setOpFinishError] = useState("");
  const [opBusy, setOpBusy] = useState(false);

  const { activeMachines, activeNames: activeMachineNames, totalJamHarian } = useMemo(
    () => summarizeMachines(machines),
    [machines]
  );
  const defaultMachine = activeMachineNames[0] || "Rotary #1";

  const [woSummary, setWoSummary] = useState({ totalWorkOrders: 0, totalScrap: 0, scrapRatePct: 0 });
  const [qcAnalytics, setQcAnalytics] = useState(null);
  const [maintenanceData, setMaintenanceData] = useState({ logs: [], oeeByMesin: [], overdueCount: 0 });
  const [machineFilter, setMachineFilter] = useState("ALL");
  const [loading, setLoading] = useState(true);
  const [finishTarget, setFinishTarget] = useState(null);
  const [finishForm, setFinishForm] = useState({ qtyJadi: 980, qtyScrap: 20, hargaBahanPerPcs: 350, alasanReject: "Tinta Meleset", catatanScrap: "" });
  const [isServisOpen, setIsServisOpen] = useState(false);
  const [servisForm, setServisForm] = useState({ mesin: "Rotary #1", jenisServis: "Kalibrasi Screen & Karet Rakel", biaya: 250000, jadwalBerikutnya: new Date(Date.now() + 30 * 86400000).toISOString().slice(0, 10), catatan: "" });
  const [downtimes, setDowntimes] = useState([]);
  const [isDowntimeOpen, setIsDowntimeOpen] = useState(false);
  const [downtimeForm, setDowntimeForm] = useState({ mesin: "Rotary #1", menit: 30, alasan: "Ganti screen / tinta sablon" });
  const [splitTarget, setSplitTarget] = useState(null);
  const [splitForm, setSplitForm] = useState({ mesinBaru: "Rotary #1", qtyPecah: 500, tanggalBaru: new Date().toISOString().slice(0, 10) });

  const load = async () => {
    setLoading(true);
    try {
      const [iRes, pRes, wRes, sRes, qcRes, mRes, mcRes] = await Promise.all([
        isOperator ? Promise.resolve(null) : fetchStoreApi("/invoices"),
        fetchStoreApi("/products"),
        fetchStoreApi("/work-orders"),
        fetchStoreApi("/work-orders/schedules"),
        fetchStoreApi("/work-orders/qc-analytics"),
        fetchStoreApi("/maintenance"),
        fetchStoreApi("/work-orders/machines")
      ]);
      if (iRes?.success) setInvoices(iRes.data || []);
      if (pRes?.success) setProducts(pRes.data || []);
      if (wRes?.success) {
        setWorkOrders(wRes.data || []);
        setWoSummary(wRes.summary || { totalWorkOrders: 0, totalScrap: 0, scrapRatePct: 0 });
      }
      if (sRes?.success) {
        setSchedules(sRes.data || []);
        setStaffOptions(sRes.staffOptions || []);
      }
      if (qcRes?.success) setQcAnalytics(qcRes.data || null);
      if (mRes?.success && mRes.data) {
        setMaintenanceData(mRes.data);
        setDowntimes((mRes.data.logs || []).filter((l) => l.jenis === "DOWNTIME"));
      }
      if (mcRes?.success && Array.isArray(mcRes.data) && mcRes.data.length > 0) {
        setMachines(mcRes.data);
      }
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
    return subscribeVpsSync(["workOrders", "invoices", "products"], () => load());
  }, [isOperator]);

  useEffect(() => {
    if (isOperator && subTab === "SPK") {
      setSubTab("OPERATOR");
    }
  }, [isOperator, subTab]);

  const jobs = invoices
    .filter((inv) => {
      if (String(inv?.source || "").toLowerCase().includes("impor pembukaan")) return false;
      const items = Array.isArray(inv?.items) ? inv.items : [];
      if (
        items.length > 0 &&
        items.every(
          (it) =>
            it?.bypassProduksi === true ||
            String(it?.kode || it?.sku || "").toUpperCase() === "SALDO-AWAL-PIUTANG" ||
            /^saldo awal piutang/i.test(String(it?.keterangan || it?.name || ""))
        )
      ) {
        return false;
      }
      return true;
    })
    .map((inv, idx) => ({
      id: inv.id,
      spkNo: `SPK-ROT-${100 + idx}`,
      brand: inv.customerBusiness || inv.customerName || "Pelanggan",
      item: inv.items?.[0]?.name || "Cup Sablon Custom",
      qty: (inv.items || []).reduce((s, it) => s + (Number(it.quantity || it.qty) || 0), 0),
      machine: inv.mesin || defaultMachine,
      stage: inv.productionStage || (inv.status === "paid" ? "DONE" : "PENDING"),
      due: String(inv.jatuhTempo || inv.tanggal || "-").slice(0, 10),
      doneDate: inv.completedAt || inv.selesaiTanggal || inv.updatedAt || inv.tanggal || inv.createdAt
    }))
    .filter((j) => machineFilter === "ALL" || j.machine === machineFilter);

  const openCreateScheduleDrawer = (dateOverride = selectedCalendarDate, scheduleObj = null) => {
    setScheduleDrawer({
      open: true,
      date: dateOverride || new Date().toISOString().slice(0, 10),
      schedule: scheduleObj
    });
  };

  const handleDeleteSchedule = async (id) => {
    await fetchStoreApi(`/work-orders/schedules/${encodeURIComponent(id)}`, { method: "DELETE" });
    load();
  };

  const handleOperatorStartTask = async (sched) => {
    await fetchStoreApi(`/work-orders/schedules/${encodeURIComponent(sched.id)}`, {
      method: "PUT",
      body: JSON.stringify({ status: "BERJALAN" })
    });
    load();
  };

  const handleOperatorFinishTask = async (e) => {
    e.preventDefault();
    if (!opFinishTarget) return;
    setOpFinishError("");

    const modeSelesai = opFinishForm.modeSelesai === "CARRY_OVER" ? "CARRY_OVER" : "SELESAI";
    const halangan = String(opFinishForm.halangan || "").trim();
    const alasanTelat = String(opFinishForm.alasanTelat || "").trim();
    const toMin = (hhmm) => {
      const m = /^(\d{1,2}):(\d{2})$/.exec(String(hhmm || "").trim());
      return m ? Number(m[1]) * 60 + Number(m[2]) : null;
    };
    const actEndMin = toMin(opFinishForm.jamAktualSelesai);
    const planEndMin = toMin(opFinishTarget.jamSelesai);
    const isLate = actEndMin !== null && planEndMin !== null && actEndMin > planEndMin;

    if (modeSelesai === "SELESAI" && !halangan && !opFinishForm.fotoHasilUrl) {
      setOpFinishError("Foto hasil cetak / QC wajib diunggah untuk menyelesaikan tugas (atau pilih Halangan / Carry-Over).");
      return;
    }
    if (isLate && alasanTelat.length < 3) {
      setOpFinishError("Jam selesai aktual melewati jam rencana. Alasan telat wajib diisi.");
      return;
    }

    setOpBusy(true);
    try {
      const res = await fetchStoreApi(`/work-orders/schedules/${encodeURIComponent(opFinishTarget.id)}`, {
        method: "PUT",
        body: JSON.stringify({
          status: "SELESAI",
          jamAktualMulai: opFinishForm.jamAktualMulai,
          jamAktualSelesai: opFinishForm.jamAktualSelesai,
          qtyJadi: Number(opFinishForm.qtyJadi || 0),
          qtyReject: Number(opFinishForm.qtyReject || 0),
          catatanOperator: opFinishForm.catatanOperator,
          modeSelesai,
          halangan,
          alasanTelat,
          fotoHasilUrl: opFinishForm.fotoHasilUrl || "",
          fotoHasilName: opFinishForm.fotoHasilName || ""
        })
      });
      if (!res?.success) {
        setOpFinishError(res?.error || "Gagal menyimpan laporan operator.");
        return;
      }
      setOpFinishTarget(null);
      load();
    } finally {
      setOpBusy(false);
    }
  };

  const handleExportPerformance = () => {
    const mappedLogs = schedules.map((s) => ({
      tanggal: s.tanggal || "-",
      noWo: s.noPoWo || (s.jenis === "WO" ? s.workOrderId : "MANUAL"),
      karyawan: s.operatorName || "Operator",
      jabatan: s.operatorJabatan || `Operator ${s.mesin || "Rotary"}`,
      customerItem: `${s.judul}${s.jenis === "MANUAL" ? " [Jadwal Manual]" : ""}`,
      jamRencanaMulai: s.jamMulai || "08:00",
      jamRencanaSelesai: s.jamSelesai || "12:00",
      durasiRencanaMin: Number(s.durasiRencanaMin || 0),
      jamAktualMulai: s.jamAktualMulai || "-",
      jamAktualSelesai: s.jamAktualSelesai || "-",
      durasiAktualMin: Number(s.durasiAktualMin || s.durasiRencanaMin || 0),
      qtyTarget: Number(s.targetQty || 0),
      qtyJadi: Number(s.qtyJadi || 0),
      qtyReject: Number(s.qtyReject || 0),
      status: s.ketepatanStatus || (s.status === "SELESAI" ? "Tepat Waktu" : s.status || "Terjadwal"),
      catatan: [s.catatan, s.catatanOperator].filter(Boolean).join(" | ") || "-"
    }));
    exportEmployeePerformanceExcel(mappedLogs, `Performa_Karyawan_IndoPack_${new Date().toISOString().slice(0, 10)}`);
  };

  const schedDoneDate = (s) => s.completedAt || s.updatedAt || s.tanggal || s.createdAt;

  const filteredOperatorTasks = useMemo(() => {
    return schedules.filter((s) => {
      const st = String(s.status || "").toUpperCase();
      if (opFilterStatus === "ALL" && st === "SELESAI" && !isTodayDate(schedDoneDate(s))) {
        return false;
      }
      if (opFilterName !== "ALL" && String(s.operatorName || "").toLowerCase() !== opFilterName.toLowerCase()) {
        return false;
      }
      if (opFilterStatus !== "ALL" && st !== opFilterStatus) {
        return false;
      }
      return true;
    });
  }, [schedules, opFilterName, opFilterStatus]);

  const riwayatCombined = useMemo(() => {
    const fromSched = schedules
      .filter((s) => String(s.status || "").toUpperCase() === "SELESAI")
      .map((s) => ({
        id: `sched-${s.id}`,
        kode: s.noPoWo || (s.jenis === "WO" ? s.workOrderId : "MANUAL"),
        judul: s.judul || "Tugas Produksi",
        mesin: s.mesin || "-",
        operatorName: s.operatorName || "Operator",
        tanggal: String(schedDoneDate(s) || "").slice(0, 10),
        jamAktualMulai: s.jamAktualMulai || s.jamMulai || "-",
        jamAktualSelesai: s.jamAktualSelesai || s.jamSelesai || "-",
        qtyTarget: Number(s.targetQty || 0),
        qtyJadi: Number(s.qtyJadi || s.targetQty || 0),
        qtyReject: Number(s.qtyReject || 0),
        source: s.jenis === "WO" ? "Work Order" : "Jadwal"
      }));
    const fromWo = workOrders
      .filter((w) => ["SELESAI", "DONE"].includes(String(w.status || "").toUpperCase()))
      .map((w) => ({
        id: `wo-${w.id}`,
        kode: w.noWo || w.id,
        judul: w.namaHasil || w.namaBahan || "Work Order Sablon",
        mesin: w.mesin || "-",
        operatorName: w.operatorName || "Tim Sablon",
        tanggal: String(w.selesaiTanggal || w.updatedAt || w.tanggal || w.createdAt || "").slice(0, 10),
        jamAktualMulai: w.jamMulai || "-",
        jamAktualSelesai: w.jamSelesai || "-",
        qtyTarget: Number(w.qtyRencana || 0),
        qtyJadi: Number(w.qtyJadi || w.qtyRencana || 0),
        qtyReject: Number(w.qtyScrap || 0),
        source: "Work Order"
      }));
    return [...fromSched, ...fromWo]
      .filter((r) => matchPeriodDate(r.tanggal, riwayatPeriod, riwayatCustom.start, riwayatCustom.end))
      .sort((a, b) => String(b.tanggal).localeCompare(String(a.tanggal)));
  }, [schedules, workOrders, riwayatPeriod, riwayatCustom]);

  const operatorNamesList = useMemo(() => {
    const set = new Set();
    staffOptions.forEach((st) => st.name && set.add(st.name));
    schedules.forEach((s) => s.operatorName && set.add(s.operatorName));
    return Array.from(set).sort((a, b) => a.localeCompare(b, "id-ID"));
  }, [staffOptions, schedules]);

  const moveStage = async (id, nextStage) => {
    await fetchStoreApi(`/invoices/${id}`, { method: "PUT", body: JSON.stringify({ productionStage: nextStage }) });
    load();
  };

  const handleCompleteWo = async (e) => {
    e.preventDefault();
    if (!finishTarget) return;
    const scrapQty = Math.max(0, Number(finishForm.qtyScrap || 0));
    await fetchStoreApi(`/work-orders/${finishTarget.id}/selesai`, {
      method: "POST",
      body: JSON.stringify({
        qtyJadi: Number(finishForm.qtyJadi),
        qtyScrap: scrapQty,
        hargaBahanPerPcs: Number(finishForm.hargaBahanPerPcs),
        catatanScrap: finishForm.catatanScrap,
        qcRejectReasons: scrapQty > 0 ? [{ alasan: finishForm.alasanReject || "Reject Produksi", qty: scrapQty }] : []
      })
    });
    setFinishTarget(null);
    load();
  };

  const cols = [
    { key: "PENDING", title: "Menunggu Bahan / Antrean", icon: AlertCircle, tone: "bg-[#FEF3C7] text-[#B45309]" },
    { key: "RUNNING", title: "Sedang Cetak (Running)", icon: Factory, tone: "bg-[#FDF2F4] text-[#8E0E24]" },
    { key: "DONE", title: "Selesai Siap Kirim", icon: CheckCircle2, tone: "bg-[#ECFDF3] text-[#0C844B]" }
  ];

  return (
    <div className="space-y-4">
      <div className="bento-card p-4 flex flex-wrap items-center justify-between gap-3">
        <div className="flex gap-2 flex-wrap">
          {!isOperator && (
            <button onClick={() => setSubTab("SPK")} className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer ${subTab === "SPK" ? "bg-[#8E0E24] text-white" : "bg-[#F5F6F8] text-[#111827]"}`}>
              Antrean SPK Rotary ({jobs.length})
            </button>
          )}
          <button onClick={() => setSubTab("CALENDAR")} className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer inline-flex items-center gap-1.5 ${subTab === "CALENDAR" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827]"}`}>
            <Calendar size={13} /> Kalender Jadwal ({schedules.length})
          </button>
          <button onClick={() => setSubTab("OPERATOR")} className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer inline-flex items-center gap-1.5 ${subTab === "OPERATOR" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827]"}`}>
            <UserCheck size={13} /> Tugas Operator ({schedules.length})
          </button>
          <button onClick={() => setSubTab("WORK_ORDER")} className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer inline-flex items-center gap-1.5 ${subTab === "WORK_ORDER" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827]"}`}>
            <Wrench size={13} /> Work Order &amp; Scrap ({workOrders.length})
          </button>
          <button onClick={() => setSubTab("MAINTENANCE")} className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer inline-flex items-center gap-1.5 ${subTab === "MAINTENANCE" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827]"}`}>
            <Clock size={13} /> Maintenance &amp; OEE Mesin
          </button>
          <button onClick={() => setSubTab("RIWAYAT")} className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer inline-flex items-center gap-1.5 ${subTab === "RIWAYAT" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] dark:bg-[#1F2937] text-[#111827] dark:text-[#D1D5DB]"}`}>
            <CheckCircle2 size={13} /> Riwayat Produksi Selesai ({riwayatCombined.length})
          </button>
        </div>

        <div className="flex items-center gap-2 flex-wrap">
          {subTab === "SPK" && !isOperator && (
            <div className="flex gap-1.5 flex-wrap items-center">
              {["ALL", ...activeMachineNames].map((m) => (
                <button
                  key={m}
                  onClick={() => setMachineFilter(m)}
                  className={`px-3 py-1.5 rounded-full text-xs font-bold cursor-pointer ${machineFilter === m ? "bg-[#111827] text-white" : "bg-[#F2F4F7] text-[#4B5563]"}`}
                >
                  {m === "ALL" ? `Semua Mesin (${activeMachines.length})` : m}
                </button>
              ))}
            </div>
          )}

          <span className="px-2.5 py-1 rounded-full bg-[#F5F6F8] border border-[#E5E7EB] text-[11px] font-bold text-[#4B5563] num-mono">
            {activeMachines.length} Mesin · {totalJamHarian} jam/hari
          </span>

          {!isOperator && (
            <button type="button" onClick={() => setIsMachineModalOpen(true)} className="btn-secondary py-1.5 px-3 text-xs">
              <Settings2 size={13} /> Kelola Mesin
            </button>
          )}

          <button type="button" onClick={() => setIsDowntimeOpen(true)} className="btn-secondary py-1.5 px-3 text-xs">
            <Clock size={13} /> Catat Downtime ({downtimes.length})
          </button>

          {!isOperator && (
            <>
              <button
                type="button"
                onClick={() => {
                  const first = jobs[0] || { id: "SPK-01", spkNo: "SPK-ROT-100", qty: 1000 };
                  setSplitTarget(first);
                  setSplitForm({ mesinBaru: defaultMachine, qtyPecah: Math.max(100, Math.floor((first.qty || 1000) / 2)), tanggalBaru: new Date().toISOString().slice(0, 10) });
                }}
                className="btn-secondary py-1.5 px-3 text-xs"
              >
                Pecah / Ubah Jadwal
              </button>
              <button
                type="button"
                onClick={handleExportPerformance}
                className="btn-secondary py-1.5 px-3 text-xs"
                title="Unduh Laporan 2-Sheet: Sheet 1 Rekap Performa + Sheet 2 Log Jam Mulai-Selesai"
              >
                <Download size={13} /> Ekspor Excel Performa Karyawan
              </button>
              <button
                type="button"
                onClick={() => openCreateScheduleDrawer(selectedCalendarDate, null)}
                className="btn-brand py-1.5 px-3.5 text-xs"
              >
                <Plus size={14} /> Buat Jadwal Manual
              </button>
            </>
          )}
        </div>
      </div>

      {/* #15: KALENDER JADWAL PRODUKSI */}
      {subTab === "CALENDAR" && (
        <ProductionCalendarView
          schedules={schedules}
          machines={machines}
          selectedDate={selectedCalendarDate}
          onSelectDate={setSelectedCalendarDate}
          onOpenCreateSchedule={(dt) => openCreateScheduleDrawer(dt, null)}
          onEditSchedule={(sched) => openCreateScheduleDrawer(sched.tanggal, sched)}
          onDeleteSchedule={handleDeleteSchedule}
          onOpenManageMachines={() => setIsMachineModalOpen(true)}
          isOperator={isOperator}
        />
      )}

      {/* #14: DAFTAR TUGAS OPERATOR */}
      {subTab === "OPERATOR" && (
        <div className="space-y-4">
          <div className="bento-card p-4 flex flex-wrap items-center justify-between gap-3">
            <div>
              <h3 className="text-sm font-extrabold text-[#111827]">Daftar Tugas Produksi &amp; Setting Mesin Operator (#14)</h3>
              <p className="text-[11px] text-[#6B7280]">Tugas manual dan Work Order tersinkronisasi langsung dengan log jam aktual &amp; Excel performa karyawan</p>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <select className="bento-input py-1.5 px-3 text-xs w-auto" value={opFilterName} onChange={(e) => setOpFilterName(e.target.value)}>
                <option value="ALL">Semua Operator ({operatorNamesList.length})</option>
                {operatorNamesList.map((n) => (
                  <option key={n} value={n}>{n}</option>
                ))}
              </select>
              <select className="bento-input py-1.5 px-3 text-xs w-auto" value={opFilterStatus} onChange={(e) => setOpFilterStatus(e.target.value)}>
                <option value="ALL">Semua Status</option>
                <option value="TERJADWAL">Terjadwal</option>
                <option value="BERJALAN">Sedang Berjalan</option>
                <option value="SELESAI">Selesai</option>
              </select>
            </div>
          </div>

          {filteredOperatorTasks.length === 0 ? (
            <div className="bento-card p-8 text-center space-y-2">
              <div className="text-xs text-[#6B7280]">Belum ada tugas jadwal produksi sesuai filter.</div>
              {!isOperator && (
                <button type="button" onClick={() => openCreateScheduleDrawer(selectedCalendarDate, null)} className="btn-brand text-xs py-1.5 px-3.5">
                  <Plus size={13} /> + Buat Jadwal Manual
                </button>
              )}
            </div>
          ) : (
            <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4">
              {filteredOperatorTasks.map((s) => (
                <div key={s.id} className="bento-card p-4 space-y-3 flex flex-col justify-between">
                  <div className="space-y-2">
                    <div className="flex items-center justify-between gap-2 text-[11px]">
                      <span className="num-mono font-bold text-[#8E0E24]">{s.tanggal} · {s.jamMulai}–{s.jamSelesai}</span>
                      <div className="flex items-center gap-1">
                        {String(s.status || "").toUpperCase() === "SELESAI" && isTodayDate(schedDoneDate(s)) && (
                          <span className="px-2 py-0.5 rounded-full bg-[#ECFDF3] dark:bg-[#064E3B]/40 text-[#0C844B] dark:text-[#6EE7B7] text-[10px] font-bold">
                            Selesai Hari Ini
                          </span>
                        )}
                        <span className={`px-2 py-0.5 rounded-full text-[10px] font-bold ${
                          s.jenis === "WO" ? "bg-[#EFF6FF] text-[#1D4ED8]" : "bg-[#FDF2F4] text-[#8E0E24]"
                        }`}>
                          {s.jenis === "WO" ? "Work Order" : "Jadwal Manual"}
                        </span>
                      </div>
                    </div>

                    <div className="text-sm font-bold text-[#111827]">{s.judul}</div>

                    <div className="flex flex-wrap items-center gap-2 text-[11px] text-[#4B5563]">
                      <span className="px-2 py-0.5 rounded-full bg-[#F2F4F7] font-semibold">{s.mesin}</span>
                      <span className="font-semibold text-[#111827]">{s.operatorName}</span>
                      {Number(s.targetQty || 0) > 0 && (
                        <span className="num-mono text-[#6B7280]">Target {Number(s.targetQty).toLocaleString("id-ID")} pcs</span>
                      )}
                    </div>

                    {s.catatan && (
                      <div className="rounded-lg bg-[#F8F9FA] border border-[#E5E7EB] px-2.5 py-1.5 text-[11px] text-[#4B5563]">
                        {s.catatan}
                      </div>
                    )}

                    {(s.jamAktualMulai || s.status === "SELESAI") && (
                      <div className="text-[11px] num-mono text-[#0C844B] font-semibold">
                        Aktual: {s.jamAktualMulai || s.jamMulai} – {s.jamAktualSelesai || "..."} · Jadi {Number(s.qtyJadi || 0).toLocaleString("id-ID")} pcs
                      </div>
                    )}
                  </div>

                  <div className="flex items-center justify-between gap-2 pt-2 border-t border-[#E5E7EB]">
                    <span className={`px-2.5 py-0.5 rounded-full text-[10.5px] font-bold ${
                      s.status === "SELESAI"
                        ? "bg-[#ECFDF3] text-[#0C844B]"
                        : s.status === "BERJALAN"
                          ? "bg-[#FEF3C7] text-[#B45309]"
                          : "bg-[#F2F4F7] text-[#4B5563]"
                    }`}>
                      {s.status}
                    </span>

                    <div className="flex items-center gap-1.5">
                      {s.status === "TERJADWAL" && (
                        <button
                          type="button"
                          onClick={() => handleOperatorStartTask(s)}
                          className="btn-secondary py-1 px-2.5 text-[11px]"
                        >
                          <Play size={11} /> Mulai
                        </button>
                      )}
                      {s.status !== "SELESAI" && (
                        <button
                          type="button"
                          onClick={() => {
                            setOpFinishTarget(s);
                            setOpFinishError("");
                            setOpFinishForm({
                              jamAktualMulai: s.jamAktualMulai || s.jamMulai || "08:00",
                              jamAktualSelesai: s.jamSelesai || "12:00",
                              qtyJadi: Number(s.targetQty || 0),
                              qtyReject: 0,
                              catatanOperator: "",
                              modeSelesai: "SELESAI",
                              halangan: "",
                              alasanTelat: "",
                              fotoHasilUrl: "",
                              fotoHasilName: ""
                            });
                          }}
                          className="btn-brand py-1 px-3 text-[11px]"
                        >
                          <CheckCircle2 size={11} /> Selesai
                        </button>
                      )}
                    </div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {subTab === "SPK" && (loading ? (
        <div className="bento-card p-8 text-center text-xs text-[#6B7280]">Memuat antrean SPK...</div>
      ) : (
        <div className="grid grid-cols-1 lg:grid-cols-3 gap-4">
          {cols.map((c) => {
            const Icon = c.icon;
            const list = jobs.filter((j) => j.stage === c.key && (c.key !== "DONE" || isTodayDate(j.doneDate)));
            return (
              <div key={c.key} className="bento-card p-5 space-y-3">
                <div className="flex justify-between items-center pb-2 border-b border-[#E5E7EB]">
                  <div className="flex items-center gap-2">
                    <span className={`w-8 h-8 rounded-xl flex items-center justify-center ${c.tone}`}><Icon size={15} /></span>
                    <span className="text-xs font-bold">{c.title}</span>
                  </div>
                  <span className="tabular-nums text-xs font-bold px-2 py-0.5 rounded-full bg-[#F5F6F8]">{list.length}</span>
                </div>
                <div className="space-y-2.5">
                  {list.length === 0 ? (
                    <div className="text-xs text-[#6B7280] text-center py-6">Kosong</div>
                  ) : (
                    list.map((j) => (
                      <div key={j.id} className="p-3.5 rounded-[16px] bg-[#F5F6F8] border border-[#E5E7EB] space-y-1.5">
                        <div className="flex justify-between text-[11px]">
                          <span className="tabular-nums font-bold text-[#8E0E24]">{j.spkNo}</span>
                          <span className="font-bold">{j.machine}</span>
                        </div>
                        <div className="text-xs font-bold">{j.brand}</div>
                        <div className="text-[11px] text-[#6B7280]">{j.item}</div>
                        <div className="flex justify-between text-[11px] pt-1">
                          <span className="tabular-nums font-bold">{j.qty.toLocaleString("id-ID")} pcs</span>
                          <span className="inline-flex items-center gap-1 text-[#6B7280]"><Clock size={11} /> {j.due}</span>
                        </div>
                        <div className="flex gap-1.5 pt-2 border-t border-[#E5E7EB]">
                          {c.key !== "PENDING" && <button onClick={() => moveStage(j.id, "PENDING")} className="flex-1 py-1 rounded-lg text-[10px] font-bold bg-white cursor-pointer">Antrean</button>}
                          {c.key !== "RUNNING" && <button onClick={() => moveStage(j.id, "RUNNING")} className="flex-1 py-1 rounded-lg text-[10px] font-bold bg-[#FDF2F4] text-[#8E0E24] cursor-pointer">Cetak</button>}
                          {c.key !== "DONE" && <button onClick={() => moveStage(j.id, "DONE")} className="flex-1 py-1 rounded-lg text-[10px] font-bold bg-[#ECFDF3] text-[#0C844B] cursor-pointer">Selesai</button>}
                        </div>
                      </div>
                    ))
                  )}
                </div>
              </div>
            );
          })}
        </div>
      ))}

      {subTab === "WORK_ORDER" && (
        <div className="space-y-4">
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            <div className="bento-card p-5"><div className="text-[11px] font-bold text-[#6B7280] uppercase">Total Batch WO</div><div className="text-xl font-bold tabular-nums mt-1">{woSummary.totalWorkOrders}</div></div>
            <div className="bento-card p-5"><div className="text-[11px] font-bold text-[#6B7280] uppercase">Total Reject / Scrap</div><div className="text-xl font-bold tabular-nums mt-1 text-[#8E0E24]">{Number(woSummary.totalScrap || 0).toLocaleString("id-ID")} pcs</div></div>
            <div className="bento-card p-5"><div className="text-[11px] font-bold text-[#6B7280] uppercase">Rasio Scrap</div><div className="text-xl font-bold tabular-nums mt-1">{woSummary.scrapRatePct || 0}%</div></div>
          </div>

          <div className="bento-card p-5 overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[11px] font-bold">
                  <th className="py-2.5 px-3">ID WO</th>
                  <th className="py-2.5 px-3">Batch Produk</th>
                  <th className="py-2.5 px-3 text-right">Rencana</th>
                  <th className="py-2.5 px-3 text-right">Hasil Jadi</th>
                  <th className="py-2.5 px-3 text-right">Scrap</th>
                  <th className="py-2.5 px-3 text-right">HPP Efektif</th>
                  <th className="py-2.5 px-3 text-center">Aksi</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#E5E7EB]">
                {workOrders.length === 0 ? (
                  <tr><td colSpan={7} className="py-8 text-center text-[#6B7280]">Belum ada Work Order sablon.</td></tr>
                ) : (
                  workOrders.map((w) => (
                    <tr key={w.id}>
                      <td className="py-3 px-3 tabular-nums font-bold text-[#8E0E24]">{w.id}</td>
                      <td className="py-3 px-3">
                        <div className="font-bold">{w.namaHasil}</div>
                        <div className="text-[10px] text-[#6B7280]">
                          Bahan: {w.namaBahan}
                          {(w.batchLot || w.lotBahan) ? ` · Batch/Lot: ${w.batchLot || w.lotBahan}` : ""}
                          {w.lokasiStok ? ` · ${w.lokasiStok}` : ""}
                        </div>
                        <div className="flex flex-wrap items-center gap-1.5 mt-1">
                          {w.screenStatus && (
                            <span className={`px-2 py-0.5 rounded-full text-[9.5px] font-bold ${
                              w.screenStatus === "PERLU_AFDRUK_ULANG"
                                ? "bg-[#FDF2F4] text-[#8E0E24]"
                                : w.screenStatus === "WARNING_85"
                                  ? "bg-[#FEF3C7] text-[#B45309]"
                                  : "bg-[#ECFDF3] text-[#0C844B]"
                            }`}>
                              Screen Rotary: {Number(w.screenUsagePct || 0)}% ({w.screenStatus === "PERLU_AFDRUK_ULANG" ? "Afdruk Ulang >=100%" : w.screenStatus === "WARNING_85" ? "Aus >85%" : "Aman"})
                            </span>
                          )}
                          {w.mrpStatus === "STOK_TIDAK_CUKUP" && (
                            <span className="px-2 py-0.5 rounded-full text-[9.5px] font-bold bg-[#FDF2F4] text-[#8E0E24]">
                              MRP: Stok Polos Kurang
                            </span>
                          )}
                        </div>
                      </td>
                      <td className="py-3 px-3 text-right tabular-nums">{Number(w.qtyRencana || 0).toLocaleString("id-ID")}</td>
                      <td className="py-3 px-3 text-right tabular-nums text-[#0C844B] font-bold">{Number(w.qtyJadi || 0).toLocaleString("id-ID")}</td>
                      <td className="py-3 px-3 text-right tabular-nums text-[#8E0E24]">{Number(w.qtyScrap || 0).toLocaleString("id-ID")}</td>
                      <td className="py-3 px-3 text-right tabular-nums font-bold">Rp {Number(w.hppEfektifPerPcs || 0).toLocaleString("id-ID")}</td>
                      <td className="py-3 px-3 text-center">
                        {w.status === "SELESAI" ? (
                          <span className="px-2.5 py-1 rounded-full bg-[#ECFDF3] text-[#0C844B] font-bold text-[10px]">Selesai</span>
                        ) : (
                          <button
                            onClick={() => {
                              setFinishTarget(w);
                              setFinishForm({ qtyJadi: w.qtyRencana, qtyScrap: 0, hargaBahanPerPcs: 350, alasanReject: "Tinta Meleset", catatanScrap: "" });
                            }}
                            className="px-3 py-1 rounded-lg bg-[#8E0E24] text-white text-[11px] font-bold cursor-pointer"
                          >
                            Selesaikan &amp; Scrap
                          </button>
                        )}
                      </td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {/* SUB-TAB 3: PREVENTIVE MAINTENANCE, OEE & QC ROOT-CAUSE */}
      {subTab === "MAINTENANCE" && (
        <div className="space-y-4">
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            {(maintenanceData.oeeByMesin || []).map((m) => (
              <div key={m.mesin} className="bento-card p-5 space-y-2">
                <div className="flex items-center justify-between">
                  <span className="text-xs font-bold text-[#111827]">{m.mesin}</span>
                  <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-bold ${m.overdueService ? "bg-[#FDF2F4] text-[#8E0E24]" : "bg-[#ECFDF3] text-[#0D8A4E]"}`}>
                    {m.overdueService ? "Perlu Servis" : "Normal"}
                  </span>
                </div>
                <div className="text-2xl font-extrabold num-mono text-[#111827]">{m.availabilityPct}% OEE</div>
                <div className="text-[11px] text-[#6B7280] num-mono">Downtime: {m.totalDowntimeMenit} mnt · Servis Berikutnya: {m.jadwalServisBerikutnya}</div>
              </div>
            ))}
            <div className="bento-card p-5 flex flex-col justify-between space-y-3">
              <div>
                <div className="text-xs font-bold text-[#111827]">Catat Preventive Maintenance</div>
                <div className="text-[11px] text-[#6B7280]">Jadwalkan pembersihan roller, ganti karet rakel &amp; cek screen</div>
              </div>
              <button type="button" onClick={() => setIsServisOpen(true)} className="btn-brand text-xs w-full">
                <Plus size={14} /> Catat Servis Mesin
              </button>
            </div>
          </div>

          <div className="grid grid-cols-1 lg:grid-cols-3 gap-4">
            <div className="bento-card p-5 space-y-3">
              <h3 className="text-sm font-extrabold text-[#111827]">Analisa Penyebab Reject QC</h3>
              {(qcAnalytics?.byReason || []).length === 0 ? (
                <p className="text-xs text-[#6B7280]">Belum ada catatan alasan reject QC pada Work Order selesai.</p>
              ) : (
                <CategoryDonutChart
                  data={(qcAnalytics.byReason || []).map((r, i) => ({
                    label: r.alasan,
                    value: Number(r.qty || 0),
                    color: ["#8E0E24", "#B45309", "#1D4ED8", "#0D8A4E", "#6B7280"][i % 5],
                  }))}
                  centerLabel="Total Scrap"
                  centerValue={`${Number(qcAnalytics?.totalScrap || 0).toLocaleString("id-ID")} pcs`}
                  size={156}
                  strokeWidth={20}
                  formatValue={(v) => `${Number(v).toLocaleString("id-ID")} pcs`}
                />
              )}
            </div>

            <div className="bento-card p-5 lg:col-span-2 overflow-x-auto space-y-3">
              <h3 className="text-sm font-extrabold text-[#111827]">Log Downtime &amp; Servis Mesin Rotary ({(maintenanceData.logs || []).length})</h3>
              <table className="w-full text-left text-xs">
                <thead>
                  <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[11px] font-bold">
                    <th className="py-2 px-2">Tanggal</th>
                    <th className="py-2 px-2">Jenis</th>
                    <th className="py-2 px-2">Mesin</th>
                    <th className="py-2 px-2">Keterangan / Alasan</th>
                    <th className="py-2 px-2 text-right">Durasi / Jadwal</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB]">
                  {(maintenanceData.logs || []).length === 0 ? (
                    <tr><td colSpan={5} className="py-6 text-center text-[#6B7280]">Belum ada log downtime atau servis mesin tercatat.</td></tr>
                  ) : (
                    (maintenanceData.logs || []).slice(0, 20).map((l) => (
                      <tr key={l.id}>
                        <td className="py-2.5 px-2 num-mono text-[#6B7280]">{l.tanggal}</td>
                        <td className="py-2.5 px-2">
                          <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-bold ${l.jenis === "DOWNTIME" ? "bg-[#FDF2F4] text-[#8E0E24]" : "bg-[#ECFDF3] text-[#0D8A4E]"}`}>
                            {l.jenis}
                          </span>
                        </td>
                        <td className="py-2.5 px-2 font-bold">{l.mesin}</td>
                        <td className="py-2.5 px-2">{l.alasan || l.jenisServis}</td>
                        <td className="py-2.5 px-2 text-right num-mono font-bold">
                          {l.jenis === "DOWNTIME" ? `${l.durasiMenit} mnt` : `Next: ${l.jadwalBerikutnya}`}
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* RIWAYAT PRODUKSI SELESAI (ANTI-NUMPUK) */}
      {subTab === "RIWAYAT" && (
        <div className="space-y-4">
          <div className="bento-card p-4 space-y-3">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div>
                <h3 className="text-sm font-extrabold text-[#111827]">Riwayat Produksi Selesai &amp; Jam Kerja</h3>
                <p className="text-[11px] text-[#6B7280]">Arsip Work Order &amp; jadwal operator selesai per periode (jam mulai–selesai)</p>
              </div>
              <div className="flex flex-wrap items-center gap-2">
                <span className="px-3 py-1 rounded-full bg-[#ECFDF3] dark:bg-[#064E3B]/40 text-[#0C844B] dark:text-[#6EE7B7] border border-[#BBF7D0] dark:border-[#0C844B]/40 text-xs font-bold tabular-nums">
                  Selesai {getPeriodLabel(riwayatPeriod, riwayatCustom.start, riwayatCustom.end)}: {riwayatCombined.length} Tugas/WO · {riwayatCombined.reduce((s, r) => s + Number(r.qtyJadi || 0), 0).toLocaleString("id-ID")} pcs
                </span>
                {!isOperator && (
                  <button
                    type="button"
                    onClick={handleExportPerformance}
                    className="btn-secondary py-1.5 px-3 text-xs"
                  >
                    <Download size={13} /> Ekspor Excel Performa
                  </button>
                )}
              </div>
            </div>
            <PeriodFilterBar
              period={riwayatPeriod}
              onPeriodChange={setRiwayatPeriod}
              customStart={riwayatCustom.start}
              customEnd={riwayatCustom.end}
              onCustomChange={setRiwayatCustom}
            />
          </div>

          <div className="bento-card p-5 overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[11px] font-bold">
                  <th className="py-2.5 px-3">No. Tugas / WO</th>
                  <th className="py-2.5 px-3">Pekerjaan &amp; Sumber</th>
                  <th className="py-2.5 px-3">Operator &amp; Mesin</th>
                  <th className="py-2.5 px-3">Tanggal</th>
                  <th className="py-2.5 px-3">Jam Mulai–Selesai</th>
                  <th className="py-2.5 px-3 text-right">Target</th>
                  <th className="py-2.5 px-3 text-right">Hasil Jadi</th>
                  <th className="py-2.5 px-3 text-right">Reject</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#E5E7EB]">
                {riwayatCombined.length === 0 ? (
                  <tr><td colSpan={8} className="py-8 text-center text-[#6B7280]">Belum ada produksi selesai pada periode ini.</td></tr>
                ) : (
                  riwayatCombined.map((r) => (
                    <tr key={r.id} className="hover:bg-[#F8F9FA]">
                      <td className="py-2.5 px-3 num-mono font-bold text-[#8E0E24]">{r.kode}</td>
                      <td className="py-2.5 px-3">
                        <div className="font-bold text-[#111827]">{r.judul}</div>
                        <span className="inline-block mt-0.5 px-2 py-0.5 rounded-full bg-[#F2F4F7] dark:bg-[#1F2937] text-[#4B5563] dark:text-[#D1D5DB] text-[10px] font-bold">{r.source}</span>
                      </td>
                      <td className="py-2.5 px-3">
                        <div className="font-semibold text-[#111827]">{r.operatorName}</div>
                        <div className="text-[11px] text-[#6B7280]">{r.mesin}</div>
                      </td>
                      <td className="py-2.5 px-3 num-mono text-[#6B7280]">{r.tanggal}</td>
                      <td className="py-2.5 px-3 num-mono font-semibold text-[#0C844B]">{r.jamAktualMulai} – {r.jamAktualSelesai}</td>
                      <td className="py-2.5 px-3 text-right num-mono">{r.qtyTarget.toLocaleString("id-ID")} pcs</td>
                      <td className="py-2.5 px-3 text-right num-mono font-bold text-[#0C844B]">{r.qtyJadi.toLocaleString("id-ID")} pcs</td>
                      <td className="py-2.5 px-3 text-right num-mono text-[#8E0E24]">{r.qtyReject > 0 ? `${r.qtyReject.toLocaleString("id-ID")} pcs` : "-"}</td>
                    </tr>
                  ))
                )}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {/* MODAL SELESAIKAN TUGAS OPERATOR (#14) */}
      {opFinishTarget && (
        <div className="fixed inset-0 z-50 bg-[#111827]/45 flex items-center justify-center p-4 overflow-y-auto">
          <form onSubmit={handleOperatorFinishTask} className="bento-card w-full max-w-md p-6 space-y-3 my-4">
            <div className="flex justify-between items-center">
              <div>
                <h3 className="font-extrabold text-base text-[#111827]">Laporkan Hasil Tugas Produksi</h3>
                <p className="text-[11px] text-[#6B7280]">{opFinishTarget.judul} · {opFinishTarget.mesin} (Rencana s/d {opFinishTarget.jamSelesai})</p>
              </div>
              <button type="button" onClick={() => setOpFinishTarget(null)} className="cursor-pointer"><X size={16} /></button>
            </div>
            {opFinishError && (
              <div className="rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] px-3 py-2 text-[11px] font-bold text-[#8E0E24]">
                {opFinishError}
              </div>
            )}
            <div className="grid grid-cols-2 gap-2">
              {[
                { id: "SELESAI", label: "Selesai Penuh" },
                { id: "CARRY_OVER", label: "Carry-Over Sisa Besok" }
              ].map((m) => (
                <button
                  key={m.id}
                  type="button"
                  onClick={() => setOpFinishForm({ ...opFinishForm, modeSelesai: m.id })}
                  className={`py-2 px-3 rounded-xl text-[11px] font-bold border cursor-pointer ${
                    opFinishForm.modeSelesai === m.id
                      ? "bg-[#FDF2F4] border-[#8E0E24] text-[#8E0E24]"
                      : "bg-[#F5F6F8] border-[#E5E7EB] text-[#6B7280]"
                  }`}
                >
                  {m.label}
                </button>
              ))}
            </div>
            <div className="grid grid-cols-2 gap-2">
              <label className="text-[11px] font-bold text-[#6B7280]">
                Jam Aktual Mulai
                <input type="time" className="bento-input num-mono mt-1" value={opFinishForm.jamAktualMulai} onChange={(e) => setOpFinishForm({ ...opFinishForm, jamAktualMulai: e.target.value })} required />
              </label>
              <label className="text-[11px] font-bold text-[#6B7280]">
                Jam Aktual Selesai
                <input type="time" className="bento-input num-mono mt-1" value={opFinishForm.jamAktualSelesai} onChange={(e) => setOpFinishForm({ ...opFinishForm, jamAktualSelesai: e.target.value })} required />
              </label>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <label className="text-[11px] font-bold text-[#6B7280]">
                Output Jadi (Pcs)
                <input type="number" min={0} className="bento-input num-mono mt-1" value={opFinishForm.qtyJadi} onChange={(e) => setOpFinishForm({ ...opFinishForm, qtyJadi: e.target.value })} />
              </label>
              <label className="text-[11px] font-bold text-[#6B7280]">
                Reject QC (Pcs)
                <input type="number" min={0} className="bento-input num-mono mt-1" value={opFinishForm.qtyReject} onChange={(e) => setOpFinishForm({ ...opFinishForm, qtyReject: e.target.value })} />
              </label>
            </div>
            <label className="block text-[11px] font-bold text-[#6B7280]">
              Kendala / Halangan Produksi
              <select
                className="bento-input mt-1 text-xs"
                value={opFinishForm.halangan}
                onChange={(e) => setOpFinishForm({ ...opFinishForm, halangan: e.target.value })}
              >
                <option value="">Tidak Ada Halangan (Normal)</option>
                <option value="Listrik Mati">Listrik Mati / Gangguan PLN</option>
                <option value="Tinta / Bahan Habis">Tinta / Cup Polos Habis</option>
                <option value="Mesin Trouble">Mesin Rotary Trouble / Servis</option>
                <option value="Tunggu ACC Desain">Menunggu ACC Desain / Film</option>
              </select>
            </label>
            {opFinishTarget.jamSelesai && opFinishForm.jamAktualSelesai > opFinishTarget.jamSelesai && (
              <label className="block text-[11px] font-bold text-[#8E0E24]">
                Alasan Terlambat (Wajib karena melewati {opFinishTarget.jamSelesai})
                <input
                  className="bento-input mt-1 text-xs border-[#F5C2C7]"
                  placeholder="Jelaskan alasan keterlambatan..."
                  value={opFinishForm.alasanTelat}
                  onChange={(e) => setOpFinishForm({ ...opFinishForm, alasanTelat: e.target.value })}
                  required
                />
              </label>
            )}
            <label className="block text-[11px] font-bold text-[#6B7280]">
              Foto Hasil Cetak / QC {opFinishForm.modeSelesai === "SELESAI" && !opFinishForm.halangan ? "(Wajib)" : "(Opsional)"}
              <input
                type="file"
                accept="image/*"
                className="mt-1 block w-full text-[11px] text-[#4B5563] file:mr-2 file:py-1.5 file:px-3 file:rounded-lg file:border file:border-[#E5E7EB] file:text-[11px] file:font-bold file:bg-[#F5F6F8] hover:file:bg-[#E5E7EB]"
                onChange={(e) => {
                  const file = e.target.files?.[0];
                  if (!file) return;
                  if (file.size > 1500000) {
                    setOpFinishError("Ukuran foto maksimal 1,5 MB.");
                    return;
                  }
                  const reader = new FileReader();
                  reader.onload = () => {
                    setOpFinishForm((prev) => ({
                      ...prev,
                      fotoHasilUrl: String(reader.result || ""),
                      fotoHasilName: file.name
                    }));
                  };
                  reader.readAsDataURL(file);
                }}
              />
              {opFinishForm.fotoHasilName && (
                <span className="mt-1 inline-block text-[10.5px] font-semibold text-[#0C844B]">
                  ✓ Terlampir: {opFinishForm.fotoHasilName}
                </span>
              )}
            </label>
            <input className="bento-input text-xs" placeholder="Catatan kendala / hasil kerja (opsional)" value={opFinishForm.catatanOperator} onChange={(e) => setOpFinishForm({ ...opFinishForm, catatanOperator: e.target.value })} />
            <button type="submit" disabled={opBusy} className="btn-brand w-full py-2.5 text-xs">
              {opBusy ? "Menyimpan..." : opFinishForm.modeSelesai === "CARRY_OVER" ? "Simpan & Buat Carry-Over Besok" : "Simpan Laporan Tugas Selesai"}
            </button>
          </form>
        </div>
      )}

      {finishTarget && (
        <div className="fixed inset-0 z-50 bg-[#111827]/45 flex items-center justify-center p-4">
          <form onSubmit={handleCompleteWo} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-bold text-base">Selesaikan Batch ({finishTarget.id})</h3>
              <button type="button" onClick={() => setFinishTarget(null)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <div className="grid grid-cols-3 gap-2">
              <div><label className="text-[10px] font-bold text-[#6B7280]">Qty Jadi</label><input type="number" className="bento-input tabular-nums" value={finishForm.qtyJadi} onChange={(e) => setFinishForm({ ...finishForm, qtyJadi: e.target.value })} required /></div>
              <div><label className="text-[10px] font-bold text-[#6B7280]">Qty Scrap/Rusak</label><input type="number" className="bento-input tabular-nums" value={finishForm.qtyScrap} onChange={(e) => setFinishForm({ ...finishForm, qtyScrap: e.target.value })} required /></div>
              <div><label className="text-[10px] font-bold text-[#6B7280]">HPP Bahan/pcs</label><input type="number" className="bento-input tabular-nums" value={finishForm.hargaBahanPerPcs} onChange={(e) => setFinishForm({ ...finishForm, hargaBahanPerPcs: e.target.value })} required /></div>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <select className="bento-input" value={finishForm.alasanReject} onChange={(e) => setFinishForm({ ...finishForm, alasanReject: e.target.value })}>
                <option value="Tinta Meleset">Alasan QC: Tinta Meleset</option>
                <option value="Cup Penyok">Alasan QC: Cup Penyok</option>
                <option value="Screen Aus">Alasan QC: Screen Aus</option>
                <option value="Noda Tinta">Alasan QC: Noda Tinta</option>
                <option value="Lainnya">Alasan QC: Lainnya</option>
              </select>
              <input className="bento-input" placeholder="Catatan QC (opsional)" value={finishForm.catatanScrap} onChange={(e) => setFinishForm({ ...finishForm, catatanScrap: e.target.value })} />
            </div>
            <button type="submit" className="w-full py-2.5 rounded-full bg-[#0C844B] text-white text-xs font-bold cursor-pointer">Selesaikan &amp; Posting Jurnal Scrap</button>
          </form>
        </div>
      )}

      {/* POP-UP: CATAT SERVIS PREVENTIF MESIN */}
      {isServisOpen && (
        <div className="fixed inset-0 z-50 bg-[#111827]/40 flex items-center justify-center p-4">
          <form
            onSubmit={async (e) => {
              e.preventDefault();
              await fetchStoreApi("/maintenance/servis", { method: "POST", body: JSON.stringify(servisForm) });
              setIsServisOpen(false);
              load();
            }}
            className="bento-card w-full max-w-md p-6 space-y-3"
          >
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Catat Servis Preventif Mesin</h3>
              <button type="button" onClick={() => setIsServisOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <select className="bento-input" value={servisForm.mesin} onChange={(e) => setServisForm({ ...servisForm, mesin: e.target.value })}>
              {activeMachineNames.map((m) => (
                <option key={m} value={m}>{m}</option>
              ))}
            </select>
            <input className="bento-input" placeholder="Jenis Servis / Penggantian Parts *" value={servisForm.jenisServis} onChange={(e) => setServisForm({ ...servisForm, jenisServis: e.target.value })} required />
            <div className="grid grid-cols-2 gap-2">
              <input type="number" className="bento-input num-mono" placeholder="Biaya Servis (Rp)" value={servisForm.biaya} onChange={(e) => setServisForm({ ...servisForm, biaya: Number(e.target.value) })} />
              <IndoDateInput value={servisForm.jadwalBerikutnya} onChange={(iso) => setServisForm({ ...servisForm, jadwalBerikutnya: iso })} ariaLabel="Jadwal Servis Berikutnya" />
            </div>
            <button type="submit" className="btn-brand w-full py-2.5">Simpan Jadwal Servis</button>
          </form>
        </div>
      )}

      {/* POP-UP: CATAT MESIN BERHENTI (DOWNTIME) */}
      {isDowntimeOpen && (
        <div className="fixed inset-0 z-50 bg-[#111827]/40 flex items-center justify-center p-4">
          <form
            onSubmit={async (e) => {
              e.preventDefault();
              await fetchStoreApi("/maintenance/downtime", {
                method: "POST",
                body: JSON.stringify({
                  mesin: downtimeForm.mesin,
                  durasiMenit: Number(downtimeForm.menit || 0),
                  alasan: downtimeForm.alasan,
                }),
              });
              setIsDowntimeOpen(false);
              load();
            }}
            className="bento-card w-full max-w-md p-6 space-y-3"
          >
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Catat Mesin Berhenti (Downtime)</h3>
              <button type="button" onClick={() => setIsDowntimeOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <select className="bento-input" value={downtimeForm.mesin} onChange={(e) => setDowntimeForm({ ...downtimeForm, mesin: e.target.value })}>
                {activeMachineNames.map((m) => (
                  <option key={m} value={m}>{m}</option>
                ))}
              </select>
              <input type="number" min="1" className="bento-input num-mono" placeholder="Durasi (menit)" value={downtimeForm.menit} onChange={(e) => setDowntimeForm({ ...downtimeForm, menit: Number(e.target.value) || 0 })} required />
            </div>
            <input className="bento-input" placeholder="Alasan berhenti (mis. ganti screen, perbaikan roller)" value={downtimeForm.alasan} onChange={(e) => setDowntimeForm({ ...downtimeForm, alasan: e.target.value })} required />
            <button type="submit" className="btn-brand w-full py-2.5">Simpan Catatan Downtime</button>
            {downtimes.length > 0 && (
              <div className="pt-2 border-t border-[#E5E7EB] space-y-1.5 max-h-36 overflow-y-auto">
                {downtimes.map((d) => (
                  <div key={d.id} className="flex justify-between text-xs bg-[#F8F9FA] px-2.5 py-1.5 rounded-lg">
                    <span className="font-semibold text-[#111827]">{d.mesin} · {d.alasan}</span>
                    <span className="num-mono text-[#8E0E24] font-bold">{d.durasiMenit ?? d.menit} mnt</span>
                  </div>
                ))}
              </div>
            )}
          </form>
        </div>
      )}

      {/* POP-UP: PECAH / UBAH JADWAL TUGAS */}
      {splitTarget && (
        <div className="fixed inset-0 z-50 bg-[#111827]/40 flex items-center justify-center p-4">
          <form
            onSubmit={async (e) => {
              e.preventDefault();
              await fetchStoreApi("/work-orders", {
                method: "POST",
                body: JSON.stringify({
                  namaBahan: splitTarget.item || "Cup Sablon",
                  namaHasil: `${splitTarget.item || "Cup Sablon"} (${splitForm.mesinBaru})`,
                  mesin: splitForm.mesinBaru,
                  qtyRencana: Number(splitForm.qtyPecah) || 500,
                  biayaTinta: 0,
                  jasaSablon: 0,
                }),
              });
              setSplitTarget(null);
              load();
            }}
            className="bento-card w-full max-w-md p-6 space-y-3"
          >
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Pecah / Ubah Jadwal Tugas</h3>
              <button type="button" onClick={() => setSplitTarget(null)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <div className="text-xs text-[#6B7280]">SPK Induk: <strong className="text-[#111827] num-mono">{splitTarget.spkNo}</strong></div>
            <div className="grid grid-cols-2 gap-2">
              <select className="bento-input" value={splitForm.mesinBaru} onChange={(e) => setSplitForm({ ...splitForm, mesinBaru: e.target.value })}>
                {activeMachineNames.map((m) => (
                  <option key={m} value={m}>{m}</option>
                ))}
              </select>
              <input type="number" min="1" className="bento-input num-mono" placeholder="Qty Pecahan (pcs)" value={splitForm.qtyPecah} onChange={(e) => setSplitForm({ ...splitForm, qtyPecah: e.target.value })} required />
            </div>
            <IndoDateInput value={splitForm.tanggalBaru} onChange={(iso) => setSplitForm({ ...splitForm, tanggalBaru: iso })} required ariaLabel="Tanggal Baru" />
            <button type="submit" className="btn-brand w-full py-2.5">Simpan Pecahan Jadwal</button>
          </form>
        </div>
      )}

      {/* MODAL KELOLA MESIN PRODUKSI */}
      <MachineManagerModal
        open={isMachineModalOpen}
        onClose={() => setIsMachineModalOpen(false)}
        machines={machines}
        onChanged={load}
        isOperator={isOperator}
      />

      {/* DRAWER BUAT / EDIT JADWAL PRODUKSI MANUAL & WO */}
      <CreateScheduleDrawer
        open={scheduleDrawer.open}
        onClose={() => setScheduleDrawer((s) => ({ ...s, open: false }))}
        initialDate={scheduleDrawer.date}
        initialSchedule={scheduleDrawer.schedule}
        workOrders={workOrders}
        invoices={invoices}
        products={products}
        staffOptions={staffOptions}
        existingSchedules={schedules}
        machines={machines}
        onSaved={(saved) => {
          if (saved?.tanggal) setSelectedCalendarDate(String(saved.tanggal).slice(0, 10));
          load();
        }}
      />
    </div>
  );
}
