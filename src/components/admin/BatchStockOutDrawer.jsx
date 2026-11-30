import { useEffect, useMemo, useState } from "react";
import { AlertTriangle, CheckCircle2, ClipboardPaste, Link2, Plus, Sparkles, Trash2 } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import {
  checkCupLidDiameterMismatch,
  getRecommendedLidForCup,
  parseWaDispatchText,
} from "../../utils/stockDispatchParser";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import IndoDateInput from "../shared/IndoDateInput";

const PLACEHOLDER_WA = `*25 November*
- Little Maui - PET 12 oz Oval - 1000 pcs
- Ruang Kopi - PP 16 oz - 1000 pcs
- Toko Kopi Abdul - PP 14 oz + Sippy Lid 93 - 1000 pcs`;

export default function BatchStockOutDrawer({
  open,
  onClose,
  products = [],
  isOperator = false,
  onSuccess,
}) {
  const todayIso = new Date().toISOString().slice(0, 10);
  const [waText, setWaText] = useState("");
  const [rows, setRows] = useState([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [infoBanner, setInfoBanner] = useState("");

  useEffect(() => {
    if (!open) return;
    setWaText("");
    setError("");
    setInfoBanner("");
    const first = products[0];
    setRows(
      first
        ? [
            {
              id: `ROW-${Date.now()}`,
              tanggal: todayIso,
              customer: "",
              productId: first.id,
              sku: first.sku || first.kodeBarang || "",
              qty: 1000,
              rawSpec: "",
            },
          ]
        : []
    );
  }, [open, products, todayIso]);

  const productById = useMemo(() => {
    const map = new Map();
    for (const p of products) map.set(String(p.id), p);
    return map;
  }, [products]);

  const enrichedRows = useMemo(() => {
    // Kelompokkan berdasarkan customer + tanggal untuk cek pairing Cup vs Lid (Opsi 2)
    const groups = new Map();
    rows.forEach((r) => {
      const k = `${String(r.tanggal || todayIso)}|${String(r.customer || "").trim().toLowerCase()}`;
      if (!groups.has(k)) groups.set(k, []);
      const prod = productById.get(String(r.productId)) || null;
      if (prod) groups.get(k).push(prod);
    });

    // Hitung akumulasi pemakaian per SKU bila ada 2+ baris SKU yang sama
    const runningDemand = new Map();

    return rows.map((r) => {
      const prod = productById.get(String(r.productId)) || null;
      const qtyNum = Math.max(0, Math.round(Number(r.qty || 0)));
      const curStock = Number(prod?.stock ?? prod?.stockQty ?? 0);
      const prevUsed = prod ? (runningDemand.get(String(prod.id)) || 0) : 0;
      if (prod) runningDemand.set(String(prod.id), prevUsed + qtyNum);
      const availBeforeRow = Math.max(0, curStock - prevUsed);
      const remainAfter = availBeforeRow - qtyNum;

      const gk = `${String(r.tanggal || todayIso)}|${String(r.customer || "").trim().toLowerCase()}`;
      const siblings = groups.get(gk) || [];

      const recLid = prod ? getRecommendedLidForCup(prod, products) : null;
      const alreadyHasLid = recLid
        ? siblings.some((sp) => String(sp.sku || sp.kodeBarang || "").toUpperCase().startsWith("LID-"))
        : true;

      let diameterWarning = null;
      if (prod && String(prod.sku || "").toUpperCase().startsWith("LID-")) {
        for (const cup of siblings) {
          const msg = checkCupLidDiameterMismatch(cup, prod);
          if (msg) {
            diameterWarning = msg;
            break;
          }
        }
      }

      return {
        ...r,
        prod,
        qtyNum,
        curStock,
        availBeforeRow,
        remainAfter,
        isShort: !prod || availBeforeRow < qtyNum,
        recLid: !alreadyHasLid ? recLid : null,
        diameterWarning,
      };
    });
  }, [rows, productById, products, todayIso]);

  const handleAnalyzeWa = () => {
    setError("");
    if (!waText.trim()) {
      setError("Tempelkan teks daftar pengiriman dari WhatsApp terlebih dahulu.");
      return;
    }
    const parsed = parseWaDispatchText(waText, products, todayIso);
    if (parsed.length === 0) {
      setError("Belum ada baris pengiriman yang terbaca. Pastikan format mis. '- Little Maui - PET 12 oz Oval - 1000 pcs'.");
      return;
    }
    setRows(parsed);
    const unmatched = parsed.filter((r) => !r.productId).length;
    setInfoBanner(
      `${parsed.length} baris SKU otomatis terisi dari teks WhatsApp` +
        (unmatched > 0 ? ` (${unmatched} baris perlu dipilih SKU-nya secara manual)` : ".")
    );
  };

  const updateRow = (idx, field, value) => {
    setRows((prev) =>
      prev.map((row, i) => {
        if (i !== idx) return row;
        if (field === "productId") {
          const prod = productById.get(String(value));
          return { ...row, productId: value, sku: prod?.sku || prod?.kodeBarang || "" };
        }
        return { ...row, [field]: value };
      })
    );
  };

  const addManualRow = () => {
    const first = products[0];
    setRows((prev) => [
      ...prev,
      {
        id: `ROW-${Date.now()}-${prev.length}`,
        tanggal: prev[prev.length - 1]?.tanggal || todayIso,
        customer: prev[prev.length - 1]?.customer || "",
        productId: first?.id || "",
        sku: first?.sku || first?.kodeBarang || "",
        qty: 1000,
        rawSpec: "",
      },
    ]);
  };

  const addPairedLidRow = (rowIdx, recLid, parentRow) => {
    if (!recLid?.prod) return;
    const lidRow = {
      id: `LID-${Date.now()}-${rowIdx}`,
      tanggal: parentRow.tanggal || todayIso,
      customer: parentRow.customer || "",
      productId: recLid.prod.id,
      sku: recLid.prod.sku || recLid.prod.kodeBarang || "",
      qty: parentRow.qtyNum || 1000,
      rawSpec: `Pasangan ${recLid.diameterLabel}`,
    };
    setRows((prev) => {
      const next = [...prev];
      next.splice(rowIdx + 1, 0, lidRow);
      return next;
    });
  };

  const removeRow = (idx) => {
    setRows((prev) => (prev.length > 1 ? prev.filter((_, i) => i !== idx) : prev));
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setError("");
    if (enrichedRows.length === 0) {
      setError("Minimal 1 baris barang keluar wajib diisi.");
      return;
    }
    if (enrichedRows.some((r) => !r.productId || r.qtyNum <= 0)) {
      setError("Pastikan setiap baris memiliki SKU valid dan Qty > 0.");
      return;
    }
    setBusy(true);
    try {
      const res = await fetchStoreApi("/products/batch-stock-out", {
        method: "POST",
        body: JSON.stringify({
          items: enrichedRows.map((r) => ({
            productId: r.productId,
            sku: r.sku,
            qty: r.qtyNum,
            tanggal: r.tanggal || todayIso,
            customer: r.customer?.trim() || "Pengiriman Harian",
            note: r.rawSpec || "",
          })),
        }),
      });
      if (!res?.success) {
        throw new Error(res?.error || "Gagal memotong stok massal.");
      }
      onSuccess?.();
      onClose?.();
    } catch (err) {
      setError(err.message || "Terjadi kesalahan saat menyimpan barang keluar.");
    } finally {
      setBusy(false);
    }
  };

  const shortCount = enrichedRows.filter((r) => r.isShort).length;
  const totalPcs = enrichedRows.reduce((s, r) => s + r.qtyNum, 0);

  return (
    <SlideOverDrawer
      open={open}
      onClose={onClose}
      title="Barang Keluar Harian (Paste WA + Pairing Lid)"
      subtitle="Potong stok FIFO massal dari catatan kirim WhatsApp tanpa menyentuh Cashflow — otomatis ingat aturan PP/PET/Flat/Oval"
      widthClass="max-w-4xl"
    >
      <form onSubmit={handleSubmit} className="space-y-4">
        {/* Opsi 1: Paste WA */}
        <div className="rounded-[16px] border border-[#F5C2C7] dark:border-[#8E0E24]/50 bg-[#FDF2F4]/60 dark:bg-[#8E0E24]/15 p-3.5 space-y-2.5">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="text-xs font-extrabold text-[#8E0E24] dark:text-[#FCA5A5] flex items-center gap-1.5">
              <ClipboardPaste size={14} /> Tempel Daftar Kirim dari WhatsApp (Opsi 1)
            </div>
            <button
              type="button"
              onClick={handleAnalyzeWa}
              className="btn-brand py-1.5 px-3 text-xs"
            >
              <Sparkles size={13} /> Analisa &amp; Isi Tabel
            </button>
          </div>
          <textarea
            rows={4}
            className="bento-input text-xs font-mono"
            placeholder={PLACEHOLDER_WA}
            value={waText}
            onChange={(e) => setWaText(e.target.value)}
          />
          <p className="text-[11px] text-[#6B7280] dark:text-[#D1D5DB]">
            Aturan otomatis: <b>PP</b> → ASB Flat (kecuali tertulis Oval/Inject) · <b>PET</b> → Flat (kecuali tertulis Oval) · <b>Sippy Lid</b> tanpa 93 → Lid 92,5.
          </p>
        </div>

        {error && (
          <div className="rounded-xl border border-[#F5C2C7] bg-[#FDF2F4] p-3 text-xs font-semibold text-[#8E0E24] flex items-center gap-2">
            <AlertTriangle size={14} className="shrink-0" /> {error}
          </div>
        )}

        {infoBanner && (
          <div className="rounded-xl border border-[#BBF7D0] bg-[#ECFDF3] dark:bg-[#064E3B]/35 p-3 text-xs font-semibold text-[#0C844B] dark:text-[#6EE7B7] flex items-center gap-2">
            <CheckCircle2 size={14} className="shrink-0" /> {infoBanner}
          </div>
        )}

        {/* Tabel Preview Editable + Opsi 2 Auto-Pairing */}
        <div className="rounded-[16px] border border-[#E5E7EB] dark:border-[#30363D] bg-[#F8F9FA] dark:bg-[#161B22] p-3.5 space-y-2.5">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div className="text-xs font-bold text-[#111827] dark:text-[#F3F4F6]">
              Rincian Barang Keluar ({enrichedRows.length} baris · {totalPcs.toLocaleString("id-ID")} pcs)
            </div>
            <button
              type="button"
              onClick={addManualRow}
              className="inline-flex items-center gap-1 text-xs font-bold text-[#8E0E24] hover:underline cursor-pointer"
            >
              <Plus size={13} /> Tambah Baris
            </button>
          </div>

          <div className="space-y-2 max-h-[420px] overflow-y-auto pr-1">
            {enrichedRows.map((row, idx) => (
              <div
                key={row.id || idx}
                className="rounded-xl bg-white dark:bg-[#0D1117] border border-[#E5E7EB] dark:border-[#30363D] p-2.5 space-y-2"
              >
                <div className="grid grid-cols-12 gap-2 items-end">
                  <div className="col-span-6 sm:col-span-3">
                    <label className="block text-[10px] font-bold uppercase text-[#6B7280] mb-0.5">Tanggal</label>
                    <IndoDateInput
                      size="sm"
                      value={row.tanggal}
                      onChange={(iso) => updateRow(idx, "tanggal", iso)}
                      required
                    />
                  </div>
                  <div className="col-span-6 sm:col-span-3">
                    <label className="block text-[10px] font-bold uppercase text-[#6B7280] mb-0.5">Customer</label>
                    <input
                      type="text"
                      className="bento-input text-xs"
                      placeholder="Nama customer..."
                      value={row.customer}
                      onChange={(e) => updateRow(idx, "customer", e.target.value)}
                    />
                  </div>
                  <div className="col-span-12 sm:col-span-3">
                    <label className="block text-[10px] font-bold uppercase text-[#6B7280] mb-0.5">SKU Gudang</label>
                    <select
                      className="bento-input text-xs"
                      value={row.productId}
                      onChange={(e) => updateRow(idx, "productId", e.target.value)}
                      required
                    >
                      <option value="">-- Pilih SKU --</option>
                      {products.map((p) => (
                        <option key={p.id} value={p.id}>
                          {p.name || p.nama} ({p.sku || p.kodeBarang}) · Stok {Number(p.stock ?? p.stockQty ?? 0).toLocaleString("id-ID")}
                        </option>
                      ))}
                    </select>
                  </div>
                  <div className="col-span-9 sm:col-span-2">
                    <label className="block text-[10px] font-bold uppercase text-[#6B7280] mb-0.5">Qty (pcs)</label>
                    <input
                      type="number"
                      min={1}
                      className="bento-input num-mono text-xs"
                      value={row.qty}
                      onChange={(e) => updateRow(idx, "qty", e.target.value)}
                      required
                    />
                  </div>
                  <div className="col-span-3 sm:col-span-1 flex justify-end">
                    <button
                      type="button"
                      disabled={rows.length <= 1}
                      onClick={() => removeRow(idx)}
                      className="p-1.5 rounded-lg text-[#6B7280] hover:text-[#8E0E24] disabled:opacity-30 cursor-pointer"
                      title="Hapus baris"
                    >
                      <Trash2 size={14} />
                    </button>
                  </div>
                </div>

                {/* Status Stok + Pairing Opsi 2 */}
                <div className="flex flex-wrap items-center justify-between gap-2 text-[11px]">
                  <div className="flex flex-wrap items-center gap-1.5">
                    {row.prod ? (
                      <span
                        className={`px-2 py-0.5 rounded-full font-bold tabular-nums ${
                          row.isShort
                            ? "bg-[#FEF3C7] dark:bg-[#78350F]/35 text-[#B45309] dark:text-[#FCD34D]"
                            : "bg-[#ECFDF3] dark:bg-[#064E3B]/35 text-[#0C844B] dark:text-[#6EE7B7]"
                        }`}
                      >
                        {row.isShort
                          ? `Stok kurang (${row.availBeforeRow.toLocaleString("id-ID")} < ${row.qtyNum.toLocaleString("id-ID")} · sisa → 0)`
                          : `Stok cukup (${row.availBeforeRow.toLocaleString("id-ID")} → ${row.remainAfter.toLocaleString("id-ID")})`}
                      </span>
                    ) : (
                      <span className="px-2 py-0.5 rounded-full bg-[#FDF2F4] text-[#8E0E24] font-bold">
                        SKU belum terpilih
                      </span>
                    )}
                    {row.rawSpec && (
                      <span className="text-[#6B7280] truncate max-w-[200px]">WA: &ldquo;{row.rawSpec}&rdquo;</span>
                    )}
                    {row.diameterWarning && (
                      <span className="px-2 py-0.5 rounded-full bg-[#FEF3C7] text-[#B45309] font-bold inline-flex items-center gap-1">
                        <AlertTriangle size={11} /> {row.diameterWarning}
                      </span>
                    )}
                  </div>

                  {row.recLid && (
                    <button
                      type="button"
                      onClick={() => addPairedLidRow(idx, row.recLid, row)}
                      className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full bg-[#EFF6FF] dark:bg-[#1E3A8A]/30 text-[#1D4ED8] dark:text-[#93C5FD] border border-[#BFDBFE] text-[10.5px] font-bold cursor-pointer"
                    >
                      <Link2 size={11} /> + Pasang Lid {row.recLid.diameterLabel} ({row.qtyNum.toLocaleString("id-ID")} pcs)
                    </button>
                  )}
                </div>
              </div>
            ))}
          </div>
        </div>

        {!isOperator && shortCount > 0 && (
          <div className="rounded-xl border border-[#FDE68A] bg-[#FFFBEB] dark:bg-[#78350F]/30 p-3 text-xs text-[#B45309] dark:text-[#FCD34D] font-semibold">
            Perhatian: ada {shortCount} baris yang stok sistemnya lebih kecil dari qty keluar (akan tercatat keluar penuh di log dan stok sistem menjadi 0 — pastikan barang masuk supplier yang belum terinput segera dicatat).
          </div>
        )}

        <div className="flex items-center justify-end gap-2 pt-2">
          <button type="button" onClick={onClose} className="btn-secondary text-xs">
            Batal
          </button>
          <button type="submit" disabled={busy || enrichedRows.length === 0} className="btn-brand text-xs">
            {busy ? "Memproses FIFO..." : `Potong Semua Stok FIFO (${enrichedRows.length} baris)`}
          </button>
        </div>
      </form>
    </SlideOverDrawer>
  );
}
