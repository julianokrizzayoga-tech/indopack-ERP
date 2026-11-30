import { useState, useEffect, useMemo } from "react";
import { Sparkles, Plus, Trash2, Search, Loader2, AlertTriangle, CheckCircle2 } from "lucide-react";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import { fetchStoreApi } from "../../utils/api";

const DEFAULT_CATEGORIES = {
  MASUK: ["Pelunasan Penjualan", "DP Customer", "Penjualan Tunai", "Pendapatan Lain"],
  KELUAR: [
    "Bahan Baku Cup Polos",
    "Tinta & Kimia Sablon",
    "Gaji & Upah",
    "Ongkir & Armada",
    "Bensin & Transportasi",
    "Listrik & Air",
    "Biaya Operasional",
  ],
};

export default function MutationRulesDrawer({ open, onClose, categoriesByType = null }) {
  const [rules, setRules] = useState([]);
  const [loading, setLoading] = useState(false);
  const [saving, setSaving] = useState(false);
  const [search, setSearch] = useState("");
  const [keyword, setKeyword] = useState("");
  const [tipe, setTipe] = useState("KELUAR");
  const [kategori, setKategori] = useState("Biaya Operasional");
  const [msg, setMsg] = useState("");
  const [errMsg, setErrMsg] = useState("");

  const availableCategories = useMemo(() => {
    const src = categoriesByType?.[tipe] || DEFAULT_CATEGORIES[tipe] || [];
    return [...new Set([...src, ...(DEFAULT_CATEGORIES[tipe] || [])])];
  }, [categoriesByType, tipe]);

  const loadRules = async () => {
    setLoading(true);
    setErrMsg("");
    try {
      const res = await fetchStoreApi("/transactions/aturan-mutasi");
      if (res?.success) setRules(Array.isArray(res.data) ? res.data : []);
      else setErrMsg(res?.error || "Gagal memuat daftar aturan mutasi.");
    } catch (err) {
      setErrMsg(err?.message || "Gagal memuat aturan mutasi dari server.");
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    if (open) loadRules();
  }, [open]);

  const handleSave = async (e) => {
    e.preventDefault();
    const cleanKw = keyword.trim().toUpperCase();
    const cleanKat = kategori.trim();
    if (cleanKw.length < 2 || !cleanKat) {
      setErrMsg("Kata kunci minimal 2 huruf dan kategori wajib diisi.");
      return;
    }
    setSaving(true);
    setErrMsg("");
    setMsg("");
    try {
      const res = await fetchStoreApi("/transactions/aturan-mutasi", {
        method: "POST",
        body: JSON.stringify({ keyword: cleanKw, tipe, kategori: cleanKat }),
      });
      if (!res?.success) {
        setErrMsg(res?.error || "Gagal menyimpan aturan mutasi.");
      } else {
        setKeyword("");
        setMsg(`Aturan "${cleanKw}" -> ${cleanKat} (${tipe}) tersimpan & sinkron ke Web, APK & Bot.`);
        await loadRules();
      }
    } catch (err) {
      setErrMsg(err?.message || "Gagal menyimpan aturan.");
    } finally {
      setSaving(false);
    }
  };

  const handleDelete = async (rule) => {
    if (!window.confirm(`Hapus aturan auto-kategori "${rule.keyword}" -> ${rule.kategori}?`)) return;
    setErrMsg("");
    setMsg("");
    try {
      const res = await fetchStoreApi(`/transactions/aturan-mutasi/${encodeURIComponent(rule.id)}`, {
        method: "DELETE",
      });
      if (!res?.success) setErrMsg(res?.error || "Gagal menghapus aturan.");
      else {
        setMsg(`Aturan "${rule.keyword}" dihapus.`);
        await loadRules();
      }
    } catch (err) {
      setErrMsg(err?.message || "Gagal menghapus aturan.");
    }
  };

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) return rules;
    return rules.filter(
      (r) =>
        String(r.keyword || "").toLowerCase().includes(q) ||
        String(r.kategori || "").toLowerCase().includes(q) ||
        String(r.tipe || "").toLowerCase().includes(q)
    );
  }, [rules, search]);

  return (
    <SlideOverDrawer
      open={open}
      onClose={onClose}
      title="Aturan Auto-Kategori Mutasi Bank"
      subtitle="Kelola kata kunci otomatis untuk impor mutasi bank & struk (sinkron 100% dengan VPS, APK & Telegram Bot)."
      widthClass="max-w-xl"
    >
      <div className="space-y-5">
        <form onSubmit={handleSave} className="p-4 rounded-xl bg-[#F5F6F8] border border-[#E5E7EB] space-y-3">
          <div className="flex items-center gap-2 text-xs font-extrabold text-[#111827] uppercase tracking-wide">
            <Sparkles size={15} className="text-[#8E0E24]" />
            <span>Tambah / Perbarui Aturan Kata Kunci</span>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
            <div className="sm:col-span-2">
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Kata Kunci Keterangan Mutasi *</label>
              <input
                className="bento-input text-xs uppercase"
                placeholder="Contoh: PLN, PERTAMINA, CAFE KOPI"
                value={keyword}
                onChange={(e) => setKeyword(e.target.value)}
                required
              />
            </div>
            <div>
              <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Arah Transaksi</label>
              <select
                className="bento-input text-xs"
                value={tipe}
                onChange={(e) => {
                  const next = e.target.value;
                  setTipe(next);
                  const list = categoriesByType?.[next] || DEFAULT_CATEGORIES[next] || [];
                  if (list.length > 0) setKategori(list[0]);
                }}
              >
                <option value="KELUAR">KELUAR (Pengeluaran)</option>
                <option value="MASUK">MASUK (Pemasukan)</option>
              </select>
            </div>
          </div>

          <div>
            <label className="block text-[11px] font-bold text-[#6B7280] mb-1">Kategori Kas Tujuan *</label>
            <input
              list="mutation-rule-categories"
              className="bento-input text-xs"
              placeholder="Pilih atau ketik nama kategori..."
              value={kategori}
              onChange={(e) => setKategori(e.target.value)}
              required
            />
            <datalist id="mutation-rule-categories">
              {availableCategories.map((c) => (
                <option key={c} value={c} />
              ))}
            </datalist>
          </div>

          <button type="submit" disabled={saving} className="btn-brand w-full py-2 text-xs">
            {saving ? <Loader2 size={14} className="animate-spin" /> : <Plus size={14} />}
            <span>Simpan Aturan Auto-Kategori</span>
          </button>
        </form>

        {msg && (
          <div className="p-3 rounded-xl bg-emerald-50 border border-emerald-200 text-emerald-800 text-xs font-semibold flex items-center gap-2">
            <CheckCircle2 size={15} className="shrink-0" />
            <span>{msg}</span>
          </div>
        )}
        {errMsg && (
          <div className="p-3 rounded-xl bg-[#FDF2F4] border border-[#FECDD3] text-[#8E0E24] text-xs font-semibold flex items-center gap-2">
            <AlertTriangle size={15} className="shrink-0" />
            <span>{errMsg}</span>
          </div>
        )}

        <div className="space-y-2.5">
          <div className="flex items-center justify-between gap-2">
            <div className="text-xs font-extrabold text-[#111827] uppercase tracking-wide">
              Daftar Aturan Aktif ({filtered.length})
            </div>
            <div className="relative w-52">
              <Search size={13} className="absolute left-2.5 top-1/2 -translate-y-1/2 text-[#9CA3AF]" />
              <input
                className="bento-input pl-8 py-1.5 text-xs w-full"
                placeholder="Cari kata kunci..."
                value={search}
                onChange={(e) => setSearch(e.target.value)}
              />
            </div>
          </div>

          {loading ? (
            <div className="py-8 text-center text-xs text-[#6B7280]">Memuat aturan mutasi...</div>
          ) : filtered.length === 0 ? (
            <div className="p-6 rounded-xl border border-dashed border-[#E5E7EB] text-center text-xs text-[#6B7280]">
              Belum ada aturan auto-kategori tersimpan. Tambahkan di atas atau lakukan impor mutasi untuk melatih sistem otomatis.
            </div>
          ) : (
            <div className="divide-y divide-[#E5E7EB] border border-[#E5E7EB] rounded-xl overflow-hidden bg-white">
              {filtered.map((r) => (
                <div key={r.id} className="px-3.5 py-2.5 flex items-center justify-between gap-3 hover:bg-[#F9FAFB]">
                  <div className="min-w-0">
                    <div className="flex items-center gap-2">
                      <span
                        className={`px-2 py-0.5 rounded-full text-[10px] font-extrabold ${
                          r.tipe === "MASUK"
                            ? "bg-emerald-50 text-emerald-700"
                            : "bg-[#FDF2F4] text-[#8E0E24]"
                        }`}
                      >
                        {r.tipe}
                      </span>
                      <span className="text-xs font-extrabold text-[#111827] font-mono truncate">{r.keyword}</span>
                    </div>
                    <div className="text-[11px] text-[#6B7280] mt-0.5">
                      Kategori: <span className="font-bold text-[#111827]">{r.kategori}</span> · Dipakai {Number(r.hitCount || 1)}×
                    </div>
                  </div>
                  <button
                    type="button"
                    onClick={() => handleDelete(r)}
                    title="Hapus aturan"
                    className="p-1.5 rounded-lg text-[#6B7280] hover:text-[#8E0E24] hover:bg-[#FDF2F4] cursor-pointer shrink-0"
                  >
                    <Trash2 size={14} />
                  </button>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </SlideOverDrawer>
  );
}
