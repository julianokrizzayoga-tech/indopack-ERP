import { useEffect, useMemo, useState } from "react";
import { AlertTriangle, Calendar, Clock, Factory, FileText, UserCheck, Wrench } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import IndoDateInput from "../shared/IndoDateInput";

export const PRODUCTION_MACHINES = [
  "Rotary #1",
  "Packing / QC",
  "Gudang / Persiapan"
];

const MANUAL_PRESETS = [
  "Cetak Sampel Customer",
  "Setting Screen & Kalibrasi Mesin",
  "Mixing Tinta Khusus",
  "Packing & Sorting QC",
  "Servis & Bersih Roller Harian"
];

function parseTimeMin(hhmm) {
  const m = /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(String(hhmm || "").trim());
  if (!m) return null;
  return Number(m[1]) * 60 + Number(m[2]);
}

function formatDurationLabel(mins) {
  if (!Number.isFinite(mins) || mins <= 0) return "Jam selesai harus > jam mulai";
  const h = Math.floor(mins / 60);
  const m = mins % 60;
  if (h > 0 && m > 0) return `${h} jam ${m} menit (${mins} mnt)`;
  if (h > 0) return `${h} jam (${mins} mnt)`;
  return `${m} menit`;
}

function normStr(v) {
  return String(v || "").trim().toLowerCase().replace(/\s+/g, " ");
}

export default function CreateScheduleDrawer({
  open,
  onClose,
  initialDate,
  initialSchedule = null,
  workOrders = [],
  invoices = [],
  products = [],
  staffOptions = [],
  existingSchedules = [],
  machines = [],
  onSaved
}) {
  const activeRotaryNames = useMemo(() => {
    const active = (Array.isArray(machines) ? machines : [])
      .filter((m) => !m?.archived && String(m?.status || "Aktif").trim().toLowerCase() === "aktif")
      .map((m) => String(m.nama || "").trim())
      .filter(Boolean);
    return active.length > 0 ? active : ["Rotary #1"];
  }, [machines]);

  const machineOptions = useMemo(() => {
    const base = [...activeRotaryNames, "Packing / QC", "Gudang / Persiapan"];
    if (initialSchedule?.mesin && !base.includes(initialSchedule.mesin)) {
      base.push(initialSchedule.mesin);
    }
    return Array.from(new Set(base));
  }, [activeRotaryNames, initialSchedule]);

  const defaultMachine = activeRotaryNames[0] || "Rotary #1";

  const [jenis, setJenis] = useState("MANUAL"); // MANUAL | WO
  const [workOrderId, setWorkOrderId] = useState("");
  const [judul, setJudul] = useState("");
  const [tanggal, setTanggal] = useState("");
  const [mesin, setMesin] = useState(defaultMachine);
  const [operatorName, setOperatorName] = useState("");
  const [customOperatorMode, setCustomOperatorMode] = useState(false);
  const [jamMulai, setJamMulai] = useState("08:00");
  const [jamSelesai, setJamSelesai] = useState("12:00");
  const [targetQty, setTargetQty] = useState(0);
  const [catatan, setCatatan] = useState("");
  const [allowConflict, setAllowConflict] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState("");

  const activeWoOptions = useMemo(() => {
    const out = [];
    workOrders.forEach((w) => {
      if (String(w.status || "").toUpperCase() !== "SELESAI") {
        out.push({
          id: w.id,
          label: `${w.id} · ${w.namaHasil || w.skuHasil || "Sablon"} (${Number(w.qtyRencana || 0).toLocaleString("id-ID")} pcs)`,
          judul: `${w.namaHasil || "Sablon Custom"} (${w.id})`,
          qty: Number(w.qtyRencana || 0),
          mesin: w.mesin || defaultMachine,
          invoiceId: w.invoiceId || ""
        });
      }
    });
    return out;
  }, [workOrders, defaultMachine]);

  useEffect(() => {
    if (!open) return;
    setError("");
    setAllowConflict(false);
    const defaultStaff = staffOptions[0]?.name || "";

    if (initialSchedule) {
      const hasPresetStaff = staffOptions.some((s) => normStr(s.name) === normStr(initialSchedule.operatorName));
      setJenis(initialSchedule.jenis === "WO" ? "WO" : "MANUAL");
      setWorkOrderId(initialSchedule.workOrderId || "");
      setJudul(initialSchedule.judul || "");
      setTanggal(String(initialSchedule.tanggal || initialDate || new Date().toISOString().slice(0, 10)).slice(0, 10));
      setMesin(initialSchedule.mesin || defaultMachine);
      setOperatorName(initialSchedule.operatorName || defaultStaff);
      setCustomOperatorMode(Boolean(initialSchedule.operatorName && !hasPresetStaff));
      setJamMulai(initialSchedule.jamMulai || "08:00");
      setJamSelesai(initialSchedule.jamSelesai || "12:00");
      setTargetQty(Number(initialSchedule.targetQty || 0));
      setCatatan(initialSchedule.catatan || "");
      return;
    }

    setJenis("MANUAL");
    setWorkOrderId(activeWoOptions[0]?.id || "");
    setJudul("");
    setTanggal(String(initialDate || new Date().toISOString().slice(0, 10)).slice(0, 10));
    setMesin(defaultMachine);
    setOperatorName(defaultStaff);
    setCustomOperatorMode(staffOptions.length === 0);
    setJamMulai("08:00");
    setJamSelesai("12:00");
    setTargetQty(0);
    setCatatan("");
  }, [open, initialDate, initialSchedule, staffOptions.length]);

  const durationMin = useMemo(() => {
    const s = parseTimeMin(jamMulai);
    const e = parseTimeMin(jamSelesai);
    if (s === null || e === null) return 0;
    return e - s;
  }, [jamMulai, jamSelesai]);

  const mrpChecks = useMemo(() => {
    const qtyNeed = Math.max(0, Number(targetQty) || 0);
    if (qtyNeed <= 0 || !Array.isArray(products) || products.length === 0) {
      return { items: [], shortages: [] };
    }
    const items = [];
    const seenIds = new Set();
    const addProductCheck = (p, labelRole, reqQty) => {
      if (!p) return;
      const key = String(p.sku || p.kodeBarang || p.id || p.name || "");
      if (!key || seenIds.has(key)) return;
      seenIds.add(key);
      const avail = Number(p.stock ?? 0);
      const shortage = Math.max(0, reqQty - avail);
      items.push({
        sku: p.sku || p.kodeBarang || p.id,
        name: p.name || p.nama || key,
        role: labelRole,
        avail,
        reqQty,
        shortage
      });
    };

    const linkedWo = workOrders.find((w) => w.id === workOrderId);
    const linkedInv = linkedWo?.invoiceId ? invoices.find((i) => i.id === linkedWo.invoiceId) : null;

    if (jenis === "WO" && linkedWo) {
      const targetSku = String(linkedWo.skuBahan || linkedWo.skuHasil || "").toLowerCase();
      const targetName = String(linkedWo.namaBahan || linkedWo.namaHasil || "").toLowerCase();
      const bodyMatch = products.find(
        (p) =>
          (targetSku &&
            (String(p.sku || "").toLowerCase() === targetSku ||
              String(p.kodeBarang || "").toLowerCase() === targetSku)) ||
          (targetName && String(p.name || p.nama || "").toLowerCase() === targetName)
      );
      if (bodyMatch) addProductCheck(bodyMatch, "Bahan Cup", qtyNeed);
      if (linkedInv && Array.isArray(linkedInv.items)) {
        linkedInv.items.forEach((it) => {
          const sku = String(it?.sku || it?.productId || "").toLowerCase();
          const lidSku = String(it?.pairedKodeBarang || "").toLowerCase();
          const pMatch = products.find(
            (p) =>
              sku &&
              (String(p.sku || "").toLowerCase() === sku || String(p.kodeBarang || "").toLowerCase() === sku)
          );
          if (pMatch) addProductCheck(pMatch, it?.itemType === "TUTUP" ? "Tutup / Lid" : "Bahan Cup", qtyNeed);
          if (lidSku) {
            const lidMatch = products.find(
              (p) =>
                String(p.sku || "").toLowerCase() === lidSku ||
                String(p.kodeBarang || "").toLowerCase() === lidSku
            );
            if (lidMatch) addProductCheck(lidMatch, "Tutup / Lid", Number(it?.qtyTutup || qtyNeed));
          }
        });
      }
    }

    if (items.length === 0 && judul.trim()) {
      const q = normStr(judul);
      const ozMatch = q.match(/\b(\d+\s*(?:oz|ml|mm))\b/i);
      const ozToken = ozMatch ? ozMatch[1].replace(/\s+/g, "").toLowerCase() : "";
      const directMatches = products.filter((p) => {
        const pName = normStr(p.name || p.nama || "");
        const pSku = normStr(p.sku || p.kodeBarang || "");
        if (pSku && q.includes(pSku)) return true;
        if (ozToken && pName.replace(/\s+/g, "").includes(ozToken)) {
          const isLid = String(p.category || "").toUpperCase().includes("TUTUP") || pName.includes("lid") || pName.includes("tutup");
          if (q.includes("lid") || q.includes("tutup")) return isLid;
          return !isLid;
        }
        return false;
      });
      directMatches.slice(0, 3).forEach((p) => addProductCheck(p, "Bahan Baku", qtyNeed));
    }

    const inkOut = products.filter(
      (p) =>
        (String(p.category || "").toUpperCase().includes("TINTA") ||
          normStr(p.name || p.nama || "").includes("tinta")) &&
        Number(p.stock ?? 0) <= 0
    );
    if (!normStr(judul).includes("polos") && inkOut.length > 0) {
      inkOut.slice(0, 2).forEach((p) => {
        const key = String(p.sku || p.kodeBarang || p.id || p.name || "");
        if (key && !seenIds.has(key)) {
          seenIds.add(key);
          items.push({
            sku: p.sku || p.kodeBarang || p.id,
            name: p.name || p.nama || key,
            role: "Tinta Sablon",
            avail: 0,
            reqQty: 1,
            shortage: 1
          });
        }
      });
    }

    return { items, shortages: items.filter((it) => it.shortage > 0) };
  }, [targetQty, products, workOrders, workOrderId, invoices, jenis, judul]);

  const detectedConflicts = useMemo(() => {
    const cStart = parseTimeMin(jamMulai);
    const cEnd = parseTimeMin(jamSelesai);
    if (cStart === null || cEnd === null || cEnd <= cStart || !tanggal) return [];
    const candMesin = normStr(mesin);
    const candOp = normStr(operatorName);
    const editId = initialSchedule?.id || "";

    return existingSchedules.filter((s) => {
      if (s.id === editId) return false;
      if (String(s.status || "").toUpperCase() === "BATAL") return false;
      if (String(s.tanggal || "").slice(0, 10) !== tanggal) return false;
      const sStart = parseTimeMin(s.jamMulai);
      const sEnd = parseTimeMin(s.jamSelesai);
      if (sStart === null || sEnd === null) return false;
      if (!(sStart < cEnd && cStart < sEnd)) return false;
      return (candMesin && normStr(s.mesin) === candMesin) || (candOp && normStr(s.operatorName) === candOp);
    });
  }, [existingSchedules, tanggal, jamMulai, jamSelesai, mesin, operatorName, initialSchedule]);

  const handleSelectWo = (woId) => {
    setWorkOrderId(woId);
    const found = activeWoOptions.find((w) => w.id === woId);
    if (found) {
      setJudul(found.judul);
      setTargetQty(found.qty);
      if (found.mesin) setMesin(found.mesin);
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setError("");
    if (durationMin <= 0) {
      setError("Jam Selesai wajib lebih besar dari Jam Mulai.");
      return;
    }
    if (!operatorName.trim()) {
      setError("Nama Operator / Karyawan penanggung jawab wajib dipilih.");
      return;
    }
    if (!judul.trim()) {
      setError("Judul tugas / jadwal wajib diisi.");
      return;
    }
    if (detectedConflicts.length > 0 && !allowConflict) {
      setError("Terdeteksi bentrok jadwal mesin/operator. Ubah jam/mesin/operator atau centang izin bentrok.");
      return;
    }

    setSubmitting(true);
    try {
      const linkedWo = workOrders.find((w) => w.id === workOrderId);
      const linkedInv = linkedWo?.invoiceId ? invoices.find((i) => i.id === linkedWo.invoiceId) : null;
      const payload = {
        jenis,
        workOrderId: jenis === "WO" ? workOrderId : "",
        invoiceId: linkedWo?.invoiceId || "",
        noPoWo: jenis === "WO" ? (linkedInv?.nomorInvoice || workOrderId || "WO") : "MANUAL",
        judul: judul.trim(),
        tanggal,
        mesin,
        operatorName: operatorName.trim(),
        operatorJabatan: staffOptions.find((s) => normStr(s.name) === normStr(operatorName))?.jabatan || `Operator ${mesin}`,
        jamMulai,
        jamSelesai,
        targetQty: Math.max(0, Number(targetQty) || 0),
        catatan: catatan.trim(),
        allowConflict
      };

      const isEdit = Boolean(initialSchedule?.id);
      const endpoint = isEdit
        ? `/work-orders/schedules/${encodeURIComponent(initialSchedule.id)}`
        : "/work-orders/schedules";
      const res = await fetchStoreApi(endpoint, {
        method: isEdit ? "PUT" : "POST",
        body: JSON.stringify(payload)
      });

      if (!res?.success) {
        throw new Error(res?.error || "Gagal menyimpan jadwal produksi.");
      }

      onSaved?.(res.data);
      onClose?.();
    } catch (err) {
      setError(err.message || "Terjadi kesalahan saat menyimpan jadwal.");
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <SlideOverDrawer
      open={open}
      onClose={onClose}
      title={initialSchedule ? "Ubah Jadwal Produksi" : "Buat Jadwal Produksi Manual"}
      subtitle="Jadwalkan tugas cetak sablon, cetak sampel, atau setting mesin lengkap dengan operator & target jam"
      widthClass="max-w-xl"
    >
      <form onSubmit={handleSubmit} className="space-y-4">
        {error && (
          <div className="rounded-[12px] border border-[#F5C2C7] bg-[#FDF2F4] p-3 text-xs font-semibold text-[#8E0E24] flex items-start gap-2">
            <AlertTriangle size={15} className="shrink-0 mt-0.5" />
            <span>{error}</span>
          </div>
        )}

        {/* 1. Jenis Jadwal */}
        <div className="space-y-2">
          <label className="block text-[11px] font-bold uppercase text-[#6B7280]">1. Jenis Jadwal</label>
          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              onClick={() => setJenis("MANUAL")}
              className={`p-3 rounded-[12px] border text-left text-xs transition-colors cursor-pointer ${
                jenis === "MANUAL"
                  ? "border-[#8E0E24] bg-[#FDF2F4] text-[#8E0E24]"
                  : "border-[#E5E7EB] bg-[#F8F9FA] text-[#4B5563] hover:bg-[#F2F4F7]"
              }`}
            >
              <div className="font-bold flex items-center gap-1.5">
                <Wrench size={13} /> Jadwal Manual / Sampel
              </div>
              <div className="text-[10.5px] opacity-80 mt-0.5">Setting mesin, cetak sampel, kalibrasi, lembur QC</div>
            </button>
            <button
              type="button"
              onClick={() => {
                setJenis("WO");
                if (activeWoOptions[0]) handleSelectWo(workOrderId || activeWoOptions[0].id);
              }}
              className={`p-3 rounded-[12px] border text-left text-xs transition-colors cursor-pointer ${
                jenis === "WO"
                  ? "border-[#8E0E24] bg-[#FDF2F4] text-[#8E0E24]"
                  : "border-[#E5E7EB] bg-[#F8F9FA] text-[#4B5563] hover:bg-[#F2F4F7]"
              }`}
            >
              <div className="font-bold flex items-center gap-1.5">
                <Factory size={13} /> Dari Work Order / SPK
              </div>
              <div className="text-[10.5px] opacity-80 mt-0.5">Tarik langsung dari antrean WO aktif ({activeWoOptions.length})</div>
            </button>
          </div>
        </div>

        {/* WO dropdown OR Manual title + presets */}
        {jenis === "WO" && (
          <div>
            <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Pilih Work Order Aktif</label>
            {activeWoOptions.length === 0 ? (
              <div className="p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] text-xs text-[#6B7280]">
                Belum ada Work Order berstatus PROSES. Anda tetap bisa mengisi judul manual atau membuat WO terlebih dahulu.
              </div>
            ) : (
              <select
                className="bento-input text-xs"
                value={workOrderId}
                onChange={(e) => handleSelectWo(e.target.value)}
              >
                <option value="">-- Pilih Work Order --</option>
                {activeWoOptions.map((wo) => (
                  <option key={wo.id} value={wo.id}>{wo.label}</option>
                ))}
              </select>
            )}
          </div>
        )}

        <div className="space-y-1.5">
          <label className="block text-[11px] font-bold uppercase text-[#6B7280]">
            Judul Tugas / Item Produksi <span className="text-[#8E0E24]">*</span>
          </label>
          <input
            className="bento-input text-xs"
            placeholder="Mis. Cetak Sampel Cup 16oz Kopi Senja / Setting Mesin Rotary #1"
            value={judul}
            onChange={(e) => setJudul(e.target.value)}
            required
          />
          {jenis === "MANUAL" && (
            <div className="flex flex-wrap gap-1 pt-0.5">
              {MANUAL_PRESETS.map((preset) => (
                <button
                  key={preset}
                  type="button"
                  onClick={() => setJudul(preset)}
                  className="px-2 py-0.5 rounded-full bg-[#F2F4F7] hover:bg-[#E5E7EB] text-[10.5px] font-semibold text-[#4B5563] cursor-pointer"
                >
                  + {preset}
                </button>
              ))}
            </div>
          )}
        </div>

        {/* 2 & 3. Tanggal, Mesin & Operator Penanggung Jawab */}
        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
          <div>
            <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
              <Calendar size={11} className="inline mr-1" /> 2. Tanggal
            </label>
            <IndoDateInput
              value={tanggal}
              onChange={(iso) => setTanggal(iso)}
              required
            />
          </div>

          <div>
            <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
              <Factory size={11} className="inline mr-1" /> 3. Mesin
            </label>
            <select
              className="bento-input text-xs"
              value={mesin}
              onChange={(e) => setMesin(e.target.value)}
              required
            >
              {machineOptions.map((m) => (
                <option key={m} value={m}>{m}</option>
              ))}
            </select>
          </div>

          <div>
            <div className="flex items-center justify-between mb-1">
              <label className="text-[11px] font-bold uppercase text-[#6B7280]">
                <UserCheck size={11} className="inline mr-1" /> Operator
              </label>
              {staffOptions.length > 0 && (
                <button
                  type="button"
                  onClick={() => setCustomOperatorMode((v) => !v)}
                  className="text-[10.5px] font-bold text-[#8E0E24] hover:underline cursor-pointer"
                >
                  {customOperatorMode ? "Pilih Staf" : "Ketik Manual"}
                </button>
              )}
            </div>
            {customOperatorMode || staffOptions.length === 0 ? (
              <input
                className="bento-input text-xs"
                placeholder="Nama Operator *"
                value={operatorName}
                onChange={(e) => setOperatorName(e.target.value)}
                required
              />
            ) : (
              <select
                className="bento-input text-xs"
                value={operatorName}
                onChange={(e) => setOperatorName(e.target.value)}
                required
              >
                <option value="">-- Pilih Operator --</option>
                {staffOptions.map((st) => (
                  <option key={st.name} value={st.name}>
                    {st.name} ({st.jabatan})
                  </option>
                ))}
              </select>
            )}
          </div>
        </div>

        {/* 4. Jam Rencana Mulai & Jam Selesai (WAJIB) + Durasi + Deteksi Bentrok */}
        <div className="rounded-[16px] border border-[#E5E7EB] bg-[#F8F9FA] p-4 space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="text-xs font-bold text-[#111827] flex items-center gap-1.5">
              <Clock size={14} className="text-[#8E0E24]" />
              <span>4. Jam Rencana Mulai &amp; Selesai (Wajib)</span>
            </div>
            <span className={`px-2.5 py-0.5 rounded-full text-[11px] font-bold num-mono ${
              durationMin > 0 ? "bg-[#ECFDF3] text-[#0C844B]" : "bg-[#FDF2F4] text-[#8E0E24]"
            }`}>
              Durasi: {formatDurationLabel(durationMin)}
            </span>
          </div>

          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="block text-[10.5px] font-bold uppercase text-[#6B7280] mb-1">Jam Mulai *</label>
              <input
                type="time"
                className="bento-input num-mono text-xs"
                value={jamMulai}
                onChange={(e) => setJamMulai(e.target.value)}
                required
              />
            </div>
            <div>
              <label className="block text-[10.5px] font-bold uppercase text-[#6B7280] mb-1">Jam Selesai *</label>
              <input
                type="time"
                className="bento-input num-mono text-xs"
                value={jamSelesai}
                onChange={(e) => setJamSelesai(e.target.value)}
                required
              />
            </div>
          </div>

          {detectedConflicts.length > 0 && (
            <div className="rounded-[12px] border border-[#F5C2C7] bg-[#FDF2F4] p-3 space-y-2 text-xs">
              <div className="font-bold text-[#8E0E24] flex items-center gap-1.5">
                <AlertTriangle size={14} />
                <span>Peringatan Bentrok Jadwal ({detectedConflicts.length})</span>
              </div>
              <div className="space-y-1 text-[11px] text-[#4B5563]">
                {detectedConflicts.map((c) => (
                  <div key={c.id} className="num-mono">
                    • [{c.jamMulai}–{c.jamSelesai}] <b>{c.judul}</b> ({c.mesin} · {c.operatorName})
                  </div>
                ))}
              </div>
              <label className="flex items-center gap-2 pt-1 text-[11px] font-semibold text-[#111827] cursor-pointer">
                <input
                  type="checkbox"
                  checked={allowConflict}
                  onChange={(e) => setAllowConflict(e.target.checked)}
                  className="accent-[#8E0E24]"
                />
                <span>Tetap simpan sebagai tugas paralel meski bentrok</span>
              </label>
            </div>
          )}
        </div>

        {/* 5. Target Qty & Catatan / Instruksi Kerja */}
        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
          <div>
            <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">5. Target Qty (Pcs)</label>
            <input
              type="number"
              min={0}
              className="bento-input num-mono text-xs"
              placeholder="0 = Setting/Non-Qty"
              value={targetQty}
              onChange={(e) => setTargetQty(e.target.value)}
            />
            <p className="text-[10px] text-[#6B7280] mt-0.5">Opsional untuk setting mesin.</p>
          </div>
          <div className="sm:col-span-2">
            <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
              <FileText size={11} className="inline mr-1" /> Catatan / Instruksi Kerja (Note WA)
            </label>
            <textarea
              rows={2}
              className="bento-input text-xs resize-none"
              placeholder="Instruksi tinta, rakel, atau detail setting agar terbaca Operator & masuk pesan WA..."
              value={catatan}
              onChange={(e) => setCatatan(e.target.value)}
            />
          </div>
        </div>

        {/* Mini-MRP: Cek Ketersediaan Bahan Baku / Cup Polos / Tutup / Tinta */}
        {Number(targetQty) > 0 && mrpChecks.items.length > 0 && (
          <div
            className={`rounded-[16px] border p-3.5 space-y-2 text-xs ${
              mrpChecks.shortages.length > 0
                ? "border-[#F5C2C7] bg-[#FDF2F4]"
                : "border-emerald-200 bg-emerald-50/70"
            }`}
          >
            <div
              className={`font-bold flex items-center gap-1.5 ${
                mrpChecks.shortages.length > 0 ? "text-[#8E0E24]" : "text-emerald-800"
              }`}
            >
              <AlertTriangle size={14} />
              <span>
                {mrpChecks.shortages.length > 0
                  ? `Peringatan Mini-MRP: ${mrpChecks.shortages.length} Bahan Baku Kurang dari Target Qty`
                  : `Mini-MRP Aman (${mrpChecks.items.length} SKU Bahan Tersedia)`}
              </span>
            </div>
            <div className="space-y-1 text-[11px]">
              {mrpChecks.items.map((item) => (
                <div
                  key={item.sku}
                  className="flex flex-wrap items-center justify-between gap-2 px-2.5 py-1.5 rounded-lg bg-white/80 border border-black/5"
                >
                  <div>
                    <span className="font-bold text-[#111827]">{item.name}</span>{" "}
                    <span className="num-mono text-[#6B7280]">({item.sku} · {item.role})</span>
                  </div>
                  <div className="num-mono font-bold">
                    {item.shortage > 0 ? (
                      <span className="text-[#8E0E24]">
                        Stok {item.avail.toLocaleString("id-ID")} pcs · Kurang{" "}
                        {item.shortage.toLocaleString("id-ID")} pcs
                      </span>
                    ) : (
                      <span className="text-emerald-700">
                        Stok {item.avail.toLocaleString("id-ID")} pcs (Cukup)
                      </span>
                    )}
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}

        <div className="flex items-center justify-end gap-2 pt-2 border-t border-[#E5E7EB]">
          <button type="button" onClick={onClose} className="btn-secondary text-xs">
            Batal
          </button>
          <button type="submit" disabled={submitting} className="btn-brand text-xs">
            {submitting
              ? "Menyimpan..."
              : initialSchedule
                ? "Simpan Perubahan Jadwal"
                : "Simpan Jadwal ke Kalender"}
          </button>
        </div>
      </form>
    </SlideOverDrawer>
  );
}
