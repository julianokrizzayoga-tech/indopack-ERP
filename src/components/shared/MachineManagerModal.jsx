import { useState } from "react";
import { Archive, CheckCircle2, Factory, Plus, Power, Trash2, X } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";

export const DEFAULT_PRODUCTION_MACHINES = [
  {
    id: "MESIN-ROTARY-1",
    nama: "Rotary #1",
    kode: "ROT-01",
    kapasitasJamPerHari: 10,
    kapasitasPcsPerHari: 6000,
    status: "Aktif",
    archived: false,
    isDefault: true,
    usage: { workOrderCount: 0, scheduleCount: 0, maintenanceCount: 0, totalUsage: 0 },
  },
];

export function isMachineActiveRecord(m) {
  return Boolean(m) && !m.archived && String(m.status || "Aktif").trim().toLowerCase() === "aktif";
}

export function summarizeMachines(machines = []) {
  const source = Array.isArray(machines) && machines.length > 0 ? machines : DEFAULT_PRODUCTION_MACHINES;
  const activeMachines = source.filter(isMachineActiveRecord);
  const activeList = activeMachines.length > 0 ? activeMachines : DEFAULT_PRODUCTION_MACHINES;
  return {
    allMachines: source,
    activeMachines: activeList,
    activeNames: activeList.map((m) => m.nama).filter(Boolean),
    totalJamHarian: activeList.reduce((s, m) => s + Math.max(0, Number(m.kapasitasJamPerHari || 10)), 0),
    totalPcsHarian: activeList.reduce(
      (s, m) => s + Math.max(0, Number(m.kapasitasPcsPerHari || Number(m.kapasitasJamPerHari || 10) * 600)),
      0
    ),
  };
}

export function MachineManagerPanel({ machines = [], onChanged = () => {}, isOperator = false }) {
  const [nama, setNama] = useState("");
  const [kapasitasJamPerHari, setKapasitasJamPerHari] = useState(10);
  const [status, setStatus] = useState("Aktif");
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState(null); // { type: 'ok' | 'err', text }

  const list = Array.isArray(machines) && machines.length > 0 ? machines : DEFAULT_PRODUCTION_MACHINES;
  const activeCount = list.filter(isMachineActiveRecord).length;
  const { totalJamHarian, totalPcsHarian } = summarizeMachines(list);

  const handleAdd = async (e) => {
    e.preventDefault();
    const cleanName = String(nama || "").trim();
    if (!cleanName) {
      setMsg({ type: "err", text: "Nama mesin wajib diisi." });
      return;
    }
    setBusy(true);
    setMsg(null);
    try {
      const jam = Math.min(24, Math.max(1, Number(kapasitasJamPerHari || 10)));
      const res = await fetchStoreApi("/work-orders/machines", {
        method: "POST",
        body: JSON.stringify({
          nama: cleanName,
          kapasitasJamPerHari: jam,
          kapasitasPcsPerHari: Math.round(jam * 600),
          status,
        }),
      });
      if (!res?.success) {
        setMsg({ type: "err", text: res?.error || "Gagal menambah mesin baru." });
        return;
      }
      setNama("");
      setKapasitasJamPerHari(10);
      setStatus("Aktif");
      setMsg({ type: "ok", text: `Mesin "${cleanName}" berhasil ditambahkan dan langsung tersedia di dropdown jadwal.` });
      await onChanged();
    } catch (err) {
      setMsg({ type: "err", text: err?.message || "Gagal menambah mesin." });
    } finally {
      setBusy(false);
    }
  };

  const handleToggleStatus = async (m) => {
    const currentlyActive = isMachineActiveRecord(m);
    if (currentlyActive && activeCount <= 1) {
      setMsg({ type: "err", text: "Minimal harus ada 1 mesin produksi aktif." });
      return;
    }
    setBusy(true);
    setMsg(null);
    try {
      const nextStatus = currentlyActive ? "Nonaktif" : "Aktif";
      const res = await fetchStoreApi(`/work-orders/machines/${encodeURIComponent(m.id)}`, {
        method: "PUT",
        body: JSON.stringify({ status: nextStatus, archived: false }),
      });
      if (!res?.success) {
        setMsg({ type: "err", text: res?.error || "Gagal memperbarui status mesin." });
        return;
      }
      setMsg({ type: "ok", text: `Status mesin "${m.nama}" diubah menjadi ${nextStatus}.` });
      await onChanged();
    } finally {
      setBusy(false);
    }
  };

  const handleDeleteOrArchive = async (m) => {
    const currentlyActive = isMachineActiveRecord(m);
    if (currentlyActive && activeCount <= 1) {
      setMsg({ type: "err", text: "Tidak dapat menghapus atau menonaktifkan satu-satunya mesin aktif." });
      return;
    }
    const usageTotal = Number(m?.usage?.totalUsage || 0);
    const confirmText =
      usageTotal > 0
        ? `Mesin "${m.nama}" sudah tercatat di ${usageTotal} jadwal/WO historis. Arsipkan aman agar laporan lama tetap utuh?`
        : `Hapus permanen mesin "${m.nama}"? (Belum ada histori jadwal/WO pada mesin ini).`;
    if (!window.confirm(confirmText)) return;

    setBusy(true);
    setMsg(null);
    try {
      const res = await fetchStoreApi(`/work-orders/machines/${encodeURIComponent(m.id)}`, {
        method: "DELETE",
      });
      if (!res?.success) {
        setMsg({ type: "err", text: res?.error || "Gagal menghapus mesin." });
        return;
      }
      setMsg({
        type: "ok",
        text: res.message || (res.mode === "archived" ? `Mesin "${m.nama}" diarsipkan aman.` : `Mesin "${m.nama}" dihapus.`),
      });
      await onChanged();
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="space-y-4">
      {/* Ringkasan Kapasitas Dinamis */}
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
        <div className="p-3.5 rounded-[12px] bg-[#F5F6F8] border border-[#E5E7EB]">
          <div className="text-[11px] font-bold uppercase text-[#6B7280]">Mesin Produksi Aktif</div>
          <div className="text-lg font-extrabold text-[#111827] num-mono mt-0.5">{activeCount} Unit</div>
        </div>
        <div className="p-3.5 rounded-[12px] bg-[#F5F6F8] border border-[#E5E7EB]">
          <div className="text-[11px] font-bold uppercase text-[#6B7280]">Kapasitas Jam / Hari</div>
          <div className="text-lg font-extrabold text-[#8E0E24] num-mono mt-0.5">{totalJamHarian} Jam</div>
        </div>
        <div className="p-3.5 rounded-[12px] bg-[#F5F6F8] border border-[#E5E7EB]">
          <div className="text-[11px] font-bold uppercase text-[#6B7280]">Estimasi Kapasitas Harian</div>
          <div className="text-lg font-extrabold text-[#0C844B] num-mono mt-0.5">
            {totalPcsHarian.toLocaleString("id-ID")} pcs
          </div>
        </div>
      </div>

      {msg && (
        <div
          className={`px-3.5 py-2.5 rounded-xl text-xs font-semibold border ${
            msg.type === "err"
              ? "bg-[#FDF2F4] text-[#8E0E24] border-[#F5C2C7]"
              : "bg-[#ECFDF3] text-[#0C844B] border-[#BBF7D0]"
          }`}
        >
          {msg.text}
        </div>
      )}

      {/* Form Tambah Mesin Baru */}
      {!isOperator && (
        <form onSubmit={handleAdd} className="p-4 rounded-[12px] bg-[#F5F6F8] border border-[#E5E7EB] space-y-3">
          <div className="flex items-center gap-2 text-xs font-bold text-[#111827]">
            <Plus size={14} className="text-[#8E0E24]" /> + Tambah Mesin Baru
          </div>
          <div className="grid grid-cols-1 md:grid-cols-12 gap-2.5 items-end">
            <label className="md:col-span-5 text-[11px] font-semibold text-[#4B5563]">
              Nama Mesin
              <input
                type="text"
                className="bento-input mt-1 text-xs"
                placeholder="Mis. Rotary #2"
                value={nama}
                onChange={(e) => setNama(e.target.value)}
                required
              />
            </label>
            <label className="md:col-span-3 text-[11px] font-semibold text-[#4B5563]">
              Kapasitas Jam / Hari
              <input
                type="number"
                min={1}
                max={24}
                className="bento-input mt-1 text-xs num-mono"
                value={kapasitasJamPerHari}
                onChange={(e) => setKapasitasJamPerHari(Number(e.target.value) || 10)}
                required
              />
            </label>
            <label className="md:col-span-2 text-[11px] font-semibold text-[#4B5563]">
              Status
              <select className="bento-input mt-1 text-xs" value={status} onChange={(e) => setStatus(e.target.value)}>
                <option value="Aktif">Aktif</option>
                <option value="Nonaktif">Nonaktif</option>
              </select>
            </label>
            <div className="md:col-span-2">
              <button type="submit" disabled={busy} className="btn-brand w-full py-2 text-xs">
                <Plus size={14} /> Simpan
              </button>
            </div>
          </div>
        </form>
      )}

      {/* Daftar Mesin Produksi */}
      <div className="overflow-x-auto border border-[#E5E7EB] rounded-[12px]">
        <table className="w-full text-left text-xs">
          <thead>
            <tr className="bg-[#F5F6F8] border-b border-[#E5E7EB] text-[#6B7280] text-[10.5px] uppercase font-bold">
              <th className="py-2.5 px-3">Nama Mesin</th>
              <th className="py-2.5 px-3">Kapasitas</th>
              <th className="py-2.5 px-3">Histori Pakai</th>
              <th className="py-2.5 px-3">Status</th>
              {!isOperator && <th className="py-2.5 px-3 text-right">Aksi</th>}
            </tr>
          </thead>
          <tbody className="divide-y divide-[#E5E7EB] bg-white">
            {list.map((m) => {
              const active = isMachineActiveRecord(m);
              const isLastActive = active && activeCount <= 1;
              const usageTotal = Number(m?.usage?.totalUsage || 0);
              return (
                <tr key={m.id} className={m.archived ? "opacity-60 bg-[#F9FAFB]" : ""}>
                  <td className="py-2.5 px-3">
                    <div className="font-bold text-[#111827] flex items-center gap-1.5">
                      <Factory size={13} className="text-[#8E0E24]" />
                      <span>{m.nama}</span>
                    </div>
                    <div className="text-[10.5px] text-[#6B7280] num-mono">{m.kode || m.id}</div>
                  </td>
                  <td className="py-2.5 px-3 num-mono">
                    <div className="font-bold text-[#111827]">{Number(m.kapasitasJamPerHari || 10)} jam/hari</div>
                    <div className="text-[10.5px] text-[#6B7280]">
                      ~{Number(m.kapasitasPcsPerHari || Number(m.kapasitasJamPerHari || 10) * 600).toLocaleString("id-ID")} pcs/hari
                    </div>
                  </td>
                  <td className="py-2.5 px-3">
                    {usageTotal > 0 ? (
                      <span className="px-2 py-0.5 rounded-full bg-[#FEF3C7] text-[#B45309] text-[10.5px] font-bold">
                        {usageTotal} histori WO/Jadwal
                      </span>
                    ) : (
                      <span className="text-[#6B7280] text-[11px]">Belum dipakai</span>
                    )}
                  </td>
                  <td className="py-2.5 px-3">
                    <span
                      className={`inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[10.5px] font-bold ${
                        active
                          ? "bg-[#ECFDF3] text-[#0C844B]"
                          : m.archived
                          ? "bg-[#F3F4F6] text-[#6B7280]"
                          : "bg-[#FEF3C7] text-[#B45309]"
                      }`}
                    >
                      <CheckCircle2 size={10} /> {m.archived ? "Arsip" : m.status || "Aktif"}
                    </span>
                  </td>
                  {!isOperator && (
                    <td className="py-2.5 px-3 text-right">
                      <div className="inline-flex items-center gap-1.5">
                        {!m.archived && (
                          <button
                            type="button"
                            disabled={busy || isLastActive}
                            onClick={() => handleToggleStatus(m)}
                            title={isLastActive ? "Minimal harus tersisa 1 mesin aktif" : active ? "Nonaktifkan mesin" : "Aktifkan mesin"}
                            className="px-2.5 py-1 rounded-lg border border-[#E5E7EB] text-[11px] font-semibold text-[#111827] hover:bg-[#F5F6F8] disabled:opacity-45 cursor-pointer inline-flex items-center gap-1"
                          >
                            <Power size={11} /> {active ? "Nonaktifkan" : "Aktifkan"}
                          </button>
                        )}
                        {!m.archived && (
                          <button
                            type="button"
                            disabled={busy || isLastActive}
                            onClick={() => handleDeleteOrArchive(m)}
                            title={
                              isLastActive
                                ? "Tidak boleh menghapus mesin aktif terakhir"
                                : usageTotal > 0
                                ? "Arsipkan aman (memiliki histori WO/Jadwal)"
                                : "Hapus permanen mesin"
                            }
                            className="px-2.5 py-1 rounded-lg border border-[#F5C2C7] bg-[#FDF2F4] text-[11px] font-bold text-[#8E0E24] hover:opacity-90 disabled:opacity-45 cursor-pointer inline-flex items-center gap-1"
                          >
                            {usageTotal > 0 ? <Archive size={11} /> : <Trash2 size={11} />}
                            {usageTotal > 0 ? "Arsipkan" : "Hapus"}
                          </button>
                        )}
                      </div>
                    </td>
                  )}
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
    </div>
  );
}

export default function MachineManagerModal({ open = false, onClose = () => {}, machines = [], onChanged = () => {}, isOperator = false }) {
  if (!open) return null;

  return (
    <div className="fixed inset-0 z-50 bg-[#111827]/45 flex items-center justify-center p-4">
      <div className="bento-card w-full max-w-3xl max-h-[90vh] flex flex-col overflow-hidden">
        <div className="flex items-center justify-between px-6 py-4 border-b border-[#E5E7EB] bg-white">
          <div className="flex items-center gap-2.5">
            <span className="w-9 h-9 rounded-xl bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center">
              <Factory size={18} />
            </span>
            <div>
              <h3 className="font-extrabold text-base text-[#111827]">Kelola Mesin Produksi (Rotary)</h3>
              <p className="text-[11.5px] text-[#6B7280]">
                Atur jumlah mesin aktif, kapasitas jam kerja harian, serta arsip/hapus mesin secara dinamis
              </p>
            </div>
          </div>
          <button type="button" onClick={onClose} className="p-1.5 rounded-lg text-[#6B7280] hover:bg-[#F5F6F8] cursor-pointer" aria-label="Tutup">
            <X size={18} />
          </button>
        </div>

        <div className="p-6 overflow-y-auto">
          <MachineManagerPanel machines={machines} onChanged={onChanged} isOperator={isOperator} />
        </div>
      </div>
    </div>
  );
}
