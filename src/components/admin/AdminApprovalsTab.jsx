import { useState, useEffect, useMemo } from "react";
import { ShieldCheck, CheckCircle2, XCircle, RefreshCw, AlertTriangle, Clock } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";

const fmtRp = (n) => `Rp ${Math.round(Number(n) || 0).toLocaleString("id-ID")}`;

export default function AdminApprovalsTab({ userRole = "Owner" }) {
  const [invoices, setInvoices] = useState([]);
  const [txs, setTxs] = useState([]);
  const [loading, setLoading] = useState(true);
  const [busyId, setBusyId] = useState("");
  const [feedback, setFeedback] = useState("");
  const [errMsg, setErrMsg] = useState("");

  const isOwner = ["owner", "super admin", "superadmin"].includes(String(userRole || "").trim().toLowerCase());

  const load = async () => {
    setLoading(true);
    setErrMsg("");
    try {
      const [invRes, txRes] = await Promise.all([
        fetchStoreApi("/invoices"),
        fetchStoreApi("/transactions"),
      ]);
      if (invRes?.success) setInvoices(Array.isArray(invRes.data) ? invRes.data : []);
      if (txRes?.success) setTxs(Array.isArray(txRes.data) ? txRes.data : []);
    } catch (err) {
      setErrMsg(err?.message || "Gagal memuat antrean persetujuan.");
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
  }, []);

  const pendingInvoices = useMemo(
    () =>
      invoices.filter((i) => {
        const st = String(i?.statusApproval || i?.approvalStatus || "").toLowerCase();
        return st.includes("menunggu") || st === "pending" || (i?.tanpaDp && st !== "disetujui" && st !== "approved" && st !== "ditolak");
      }),
    [invoices]
  );

  const pendingTxs = useMemo(
    () =>
      txs.filter((t) => {
        const st = String(t?.statusApproval || t?.approvalStatus || "").toLowerCase();
        return !t?.isVoid && (st.includes("menunggu") || st === "pending");
      }),
    [txs]
  );

  const handleDecision = async (kind, item, approve) => {
    if (!isOwner) {
      setErrMsg("Hanya Owner yang dapat menyetujui atau menolak antrean persetujuan.");
      return;
    }
    setBusyId(item.id);
    setErrMsg("");
    setFeedback("");
    const nextStatus = approve ? "Disetujui" : "Ditolak";
    try {
      const endpoint = kind === "invoice" ? `/invoices/${encodeURIComponent(item.id)}` : `/transactions/${encodeURIComponent(item.id)}`;
      const res = await fetchStoreApi(endpoint, {
        method: "PUT",
        body: JSON.stringify({
          statusApproval: nextStatus,
          approvalStatus: approve ? "approved" : "rejected",
          approvedAt: new Date().toISOString(),
        }),
      });
      if (!res?.success) {
        setErrMsg(res?.error || `Gagal memperbarui status persetujuan ${item.id}.`);
      } else {
        setFeedback(`${kind === "invoice" ? item.nomorInvoice || item.id : item.description || item.id} berhasil ditandai ${nextStatus}.`);
        await load();
      }
    } catch (err) {
      setErrMsg(err?.message || "Gagal memproses persetujuan.");
    } finally {
      setBusyId("");
    }
  };

  const totalPending = pendingInvoices.length + pendingTxs.length;

  return (
    <div className="space-y-4">
      <div className="bento-card p-5 flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center shrink-0">
            <ShieldCheck size={20} />
          </div>
          <div>
            <h3 className="text-base font-extrabold text-[#111827]">Antrean Persetujuan Owner ({totalPending})</h3>
            <p className="text-xs text-[#6B7280]">Tinjau dan ACC pesanan Tanpa DP, diskon khusus, serta transaksi kas yang menunggu otorisasi.</p>
          </div>
        </div>
        <button type="button" onClick={load} disabled={loading} className="btn-secondary text-xs">
          <RefreshCw size={14} className={loading ? "animate-spin" : ""} /> Muat Ulang
        </button>
      </div>

      {!isOwner && (
        <div className="p-3.5 rounded-xl bg-amber-50 border border-amber-200 text-amber-800 text-xs font-semibold flex items-center gap-2">
          <AlertTriangle size={15} />
          <span>Mode Lihat Saja: Eksekusi ACC / Tolak khusus untuk akun Owner.</span>
        </div>
      )}

      {feedback && (
        <div className="p-3 rounded-xl bg-emerald-50 border border-emerald-200 text-emerald-800 text-xs font-semibold flex items-center gap-2">
          <CheckCircle2 size={15} /> <span>{feedback}</span>
        </div>
      )}
      {errMsg && (
        <div className="p-3 rounded-xl bg-[#FDF2F4] border border-[#FECDD3] text-[#8E0E24] text-xs font-semibold flex items-center gap-2">
          <AlertTriangle size={15} /> <span>{errMsg}</span>
        </div>
      )}

      <div className="bento-card p-5 space-y-3">
        <h4 className="text-xs font-extrabold uppercase tracking-wider text-[#6B7280]">
          1. Invoice / Pesanan Menunggu ACC ({pendingInvoices.length})
        </h4>
        {loading ? (
          <div className="py-8 text-center text-xs text-[#6B7280]">Memuat antrean invoice...</div>
        ) : pendingInvoices.length === 0 ? (
          <div className="p-6 rounded-xl border border-dashed border-[#E5E7EB] text-center text-xs text-[#6B7280]">
            Tidak ada invoice atau pesanan Tanpa DP yang menunggu persetujuan saat ini.
          </div>
        ) : (
          <div className="divide-y divide-[#E5E7EB] border border-[#E5E7EB] rounded-xl overflow-hidden">
            {pendingInvoices.map((inv) => {
              const total = Number(inv.totalAkhir ?? inv.totalTagihan ?? inv.totalAmount ?? inv.total ?? 0);
              return (
                <div key={inv.id} className="p-4 bg-white flex flex-wrap items-center justify-between gap-3">
                  <div className="min-w-0 space-y-0.5">
                    <div className="flex items-center gap-2 flex-wrap">
                      <span className="font-mono text-xs font-extrabold text-[#8E0E24]">{inv.nomorInvoice || inv.id}</span>
                      <span className="text-xs font-bold text-[#111827]">{inv.customerName || inv.customer?.name || "Pelanggan"}</span>
                      {inv.tanpaDp && (
                        <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-amber-50 text-amber-700 border border-amber-200">
                          Tanpa DP
                        </span>
                      )}
                    </div>
                    <div className="text-[11px] text-[#6B7280] flex items-center gap-2">
                      <Clock size={12} /> <span>{String(inv.tanggal || inv.createdAt || "-").slice(0, 10)}</span>
                      <span>·</span>
                      <span className="font-bold text-[#111827] tabular-nums">{fmtRp(total)}</span>
                    </div>
                  </div>
                  <div className="flex items-center gap-2 shrink-0">
                    <button
                      type="button"
                      disabled={!isOwner || busyId === inv.id}
                      onClick={() => handleDecision("invoice", inv, true)}
                      className="btn-brand text-xs py-1.5 px-3"
                    >
                      <CheckCircle2 size={14} /> Setujui
                    </button>
                    <button
                      type="button"
                      disabled={!isOwner || busyId === inv.id}
                      onClick={() => handleDecision("invoice", inv, false)}
                      className="btn-secondary text-xs py-1.5 px-3 text-[#8E0E24]"
                    >
                      <XCircle size={14} /> Tolak
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      <div className="bento-card p-5 space-y-3">
        <h4 className="text-xs font-extrabold uppercase tracking-wider text-[#6B7280]">
          2. Transaksi Kas Menunggu ACC ({pendingTxs.length})
        </h4>
        {loading ? (
          <div className="py-6 text-center text-xs text-[#6B7280]">Memuat antrean kas...</div>
        ) : pendingTxs.length === 0 ? (
          <div className="p-6 rounded-xl border border-dashed border-[#E5E7EB] text-center text-xs text-[#6B7280]">
            Tidak ada transaksi kas yang menunggu persetujuan saat ini.
          </div>
        ) : (
          <div className="divide-y divide-[#E5E7EB] border border-[#E5E7EB] rounded-xl overflow-hidden">
            {pendingTxs.map((tx) => (
              <div key={tx.id} className="p-4 bg-white flex flex-wrap items-center justify-between gap-3">
                <div className="min-w-0 space-y-0.5">
                  <div className="text-xs font-bold text-[#111827]">{tx.description || tx.keterangan || tx.category || tx.id}</div>
                  <div className="text-[11px] text-[#6B7280] tabular-nums">
                    {String(tx.date || tx.tanggal || "-").slice(0, 10)} · {tx.category || tx.kategori || "-"} · <strong className="text-[#111827]">{fmtRp(tx.amount ?? tx.nominal ?? 0)}</strong>
                  </div>
                </div>
                <div className="flex items-center gap-2 shrink-0">
                  <button
                    type="button"
                    disabled={!isOwner || busyId === tx.id}
                    onClick={() => handleDecision("tx", tx, true)}
                    className="btn-brand text-xs py-1.5 px-3"
                  >
                    <CheckCircle2 size={14} /> Setujui
                  </button>
                  <button
                    type="button"
                    disabled={!isOwner || busyId === tx.id}
                    onClick={() => handleDecision("tx", tx, false)}
                    className="btn-secondary text-xs py-1.5 px-3 text-[#8E0E24]"
                  >
                    <XCircle size={14} /> Tolak
                  </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
