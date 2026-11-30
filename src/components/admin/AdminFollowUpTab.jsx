import { useState, useEffect, useMemo } from "react";
import { MessageCircle, Clock, AlertTriangle, RefreshCw, Search, CheckCircle2 } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";

const fmtRp = (n) => `Rp ${Math.round(Number(n) || 0).toLocaleString("id-ID")}`;

function normalizeWaPhone(raw) {
  const digits = String(raw || "").replace(/\D/g, "");
  if (!digits) return "";
  if (digits.startsWith("0")) return `62${digits.slice(1)}`;
  if (digits.startsWith("8")) return `62${digits}`;
  return digits;
}

function buildTagihMessage(inv) {
  let template =
    "Halo Kak {customer}, kami dari PT IndoPack Lestari mengonfirmasi tagihan Invoice {nomor} sebesar {sisa} (Jatuh tempo: {tempo}). Mohon info jika sudah dilakukan pembayaran. Terima kasih.";
  try {
    const saved = JSON.parse(localStorage.getItem("indopack_wa_templates") || "{}");
    if (saved?.tagihan) template = saved.tagihan;
  } catch {
    // pakai default
  }
  const customer = inv.customerName || inv.customer?.name || "Customer";
  const nomor = inv.nomorInvoice || inv.id || "-";
  const sisa = fmtRp(inv.sisaTagihan ?? inv.remainingAmount ?? 0);
  const tempo = String(inv.jatuhTempo || inv.dueDate || "-").slice(0, 10);
  return template
    .replace(/\{customer\}|\{nama\}/gi, customer)
    .replace(/\{nomor\}|\{invoice\}/gi, nomor)
    .replace(/\{sisa\}|\{nominal\}/gi, sisa)
    .replace(/\{tempo\}|\{jatuh_tempo\}/gi, tempo);
}

export default function AdminFollowUpTab({ onNavigate = null }) {
  const [invoices, setInvoices] = useState([]);
  const [customers, setCustomers] = useState([]);
  const [loading, setLoading] = useState(true);
  const [filterMode, setFilterMode] = useState("SEMUA"); // SEMUA | JATUH_TEMPO | MENDATANG
  const [search, setSearch] = useState("");

  const load = async () => {
    setLoading(true);
    try {
      const [invRes, custRes] = await Promise.all([
        fetchStoreApi("/invoices"),
        fetchStoreApi("/customers"),
      ]);
      if (invRes?.success) setInvoices(Array.isArray(invRes.data) ? invRes.data : []);
      if (custRes?.success) setCustomers(Array.isArray(custRes.data) ? custRes.data : []);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
  }, []);

  const phoneByCustomer = useMemo(() => {
    const map = new Map();
    for (const c of customers) {
      const name = String(c?.name || c?.namaCustomer || "").trim().toLowerCase();
      const phone = c?.phone || c?.whatsapp || c?.telp || "";
      if (name && phone) map.set(name, phone);
    }
    return map;
  }, [customers]);

  const today = new Date().toISOString().slice(0, 10);

  const queue = useMemo(() => {
    return invoices
      .map((inv) => {
        const sisa = Number(inv.sisaTagihan ?? inv.remainingAmount ?? inv.sisaPiutang ?? 0);
        const tempo = String(inv.jatuhTempo || inv.dueDate || "").slice(0, 10);
        const isOverdue = Boolean(tempo && tempo < today);
        const custName = inv.customerName || inv.customer?.name || "Pelanggan";
        const phone = inv.customerPhone || inv.customer?.phone || phoneByCustomer.get(custName.trim().toLowerCase()) || "";
        return { ...inv, sisa, tempo, isOverdue, custName, phone };
      })
      .filter((x) => x.sisa > 0 && String(x.status || "").toLowerCase() !== "batal")
      .filter((x) => {
        if (filterMode === "JATUH_TEMPO") return x.isOverdue;
        if (filterMode === "MENDATANG") return !x.isOverdue;
        return true;
      })
      .filter((x) => {
        const q = search.trim().toLowerCase();
        if (!q) return true;
        return (
          x.custName.toLowerCase().includes(q) ||
          String(x.nomorInvoice || x.id || "").toLowerCase().includes(q)
        );
      })
      .sort((a, b) => Number(b.isOverdue) - Number(a.isOverdue) || (a.tempo || "9999").localeCompare(b.tempo || "9999"));
  }, [invoices, phoneByCustomer, today, filterMode, search]);

  const totalPiutang = queue.reduce((s, x) => s + x.sisa, 0);
  const overdueCount = queue.filter((x) => x.isOverdue).length;

  return (
    <div className="space-y-4">
      <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
        <div className="bento-card p-4">
          <div className="text-[11px] font-bold uppercase text-[#6B7280]">Antrean Tagih Aktif</div>
          <div className="text-xl font-extrabold text-[#111827] tabular-nums mt-1">{queue.length} faktur</div>
        </div>
        <div className="bento-card p-4">
          <div className="text-[11px] font-bold uppercase text-[#8E0E24]">Melewati Jatuh Tempo</div>
          <div className="text-xl font-extrabold text-[#8E0E24] tabular-nums mt-1">{overdueCount} faktur</div>
        </div>
        <div className="bento-card p-4">
          <div className="text-[11px] font-bold uppercase text-[#6B7280]">Total Sisa Piutang</div>
          <div className="text-xl font-extrabold text-[#111827] tabular-nums mt-1">{fmtRp(totalPiutang)}</div>
        </div>
      </div>

      <div className="bento-card p-5 space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-2.5">
          <div className="flex items-center gap-1.5 flex-wrap">
            {[
              { id: "SEMUA", label: "Semua Antrean" },
              { id: "JATUH_TEMPO", label: "Jatuh Tempo" },
              { id: "MENDATANG", label: "Belum Jatuh Tempo" },
            ].map((f) => (
              <button
                key={f.id}
                type="button"
                onClick={() => setFilterMode(f.id)}
                className={`px-3 py-1.5 rounded-full text-xs font-bold cursor-pointer transition-colors ${
                  filterMode === f.id ? "bg-[#8E0E24] text-white" : "bg-[#F3F4F6] text-[#4B5563] hover:bg-[#E5E7EB]"
                }`}
              >
                {f.label}
              </button>
            ))}
          </div>

          <div className="flex items-center gap-2">
            <div className="relative w-56">
              <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-[#9CA3AF]" />
              <input
                className="bento-input pl-8 py-1.5 text-xs w-full"
                placeholder="Cari customer / nomor invoice..."
                value={search}
                onChange={(e) => setSearch(e.target.value)}
              />
            </div>
            <button type="button" onClick={load} className="btn-secondary text-xs">
              <RefreshCw size={14} className={loading ? "animate-spin" : ""} /> Refresh
            </button>
          </div>
        </div>

        {loading ? (
          <div className="py-10 text-center text-xs text-[#6B7280]">Memuat antrean tindak lanjut...</div>
        ) : queue.length === 0 ? (
          <div className="p-8 rounded-xl border border-dashed border-[#E5E7EB] text-center space-y-1.5">
            <CheckCircle2 size={24} className="mx-auto text-emerald-600" />
            <div className="text-xs font-bold text-[#111827]">Semua tagihan bersih &amp; tidak ada antrean tindak lanjut.</div>
          </div>
        ) : (
          <div className="divide-y divide-[#E5E7EB] border border-[#E5E7EB] rounded-xl overflow-hidden">
            {queue.map((inv) => {
              const waPhone = normalizeWaPhone(inv.phone);
              const waUrl = `https://wa.me/${waPhone}?text=${encodeURIComponent(buildTagihMessage(inv))}`;
              return (
                <div key={inv.id} className="p-4 bg-white flex flex-wrap items-center justify-between gap-3 hover:bg-[#F9FAFB]">
                  <div className="min-w-0 space-y-0.5">
                    <div className="flex items-center gap-2 flex-wrap">
                      <span className="font-mono text-xs font-extrabold text-[#111827]">{inv.nomorInvoice || inv.id}</span>
                      <span className="text-xs font-bold text-[#111827]">{inv.custName}</span>
                      {inv.isOverdue ? (
                        <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-bold bg-[#FDF2F4] text-[#8E0E24]">
                          <AlertTriangle size={11} /> Jatuh Tempo ({inv.tempo})
                        </span>
                      ) : (
                        <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-bold bg-[#F3F4F6] text-[#4B5563]">
                          <Clock size={11} /> Tempo {inv.tempo || "-"}
                        </span>
                      )}
                    </div>
                    <div className="text-xs text-[#6B7280]">
                      Sisa tagihan: <strong className="text-[#8E0E24] tabular-nums">{fmtRp(inv.sisa)}</strong>
                      {inv.phone ? ` · WA: ${inv.phone}` : " · Nomor WA belum diisi"}
                    </div>
                  </div>
                  <div className="flex items-center gap-2 shrink-0">
                    <a
                      href={waUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="btn-brand text-xs py-1.5 px-3"
                    >
                      <MessageCircle size={14} /> Tagih WA
                    </a>
                    {onNavigate && (
                      <button type="button" onClick={() => onNavigate("/penjualan")} className="btn-secondary text-xs py-1.5 px-3">
                        Detail
                      </button>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}
