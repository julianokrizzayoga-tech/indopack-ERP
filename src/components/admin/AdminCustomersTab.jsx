import { useState, useEffect } from "react";
import {
  Building2,
  Phone,
  MapPin,
  Plus,
  X,
  Download,
  AlertTriangle,
  CheckCircle2,
  Eye,
  Pencil,
  FileText,
  Send,
  Printer,
  ChevronDown,
  ChevronUp,
  RotateCcw,
} from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import { subscribeVpsSync } from "../../utils/vpsRealtime";
import { exportToExcel } from "../../utils/excelExport";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import MarketingLetterDrawer from "./MarketingLetterDrawer";
import CreateInvoiceDrawer from "./CreateInvoiceDrawer";

function loadLocalHppRecipes() {
  try {
    const raw = localStorage.getItem("indopack_hpp_recipes");
    return raw ? JSON.parse(raw) : {};
  } catch {
    return {};
  }
}

export default function AdminCustomersTab({ initialProspekMode = false, standaloneMode = false }) {
  const [clients, setClients] = useState([]);
  const [invoices, setInvoices] = useState([]);
  const [products, setProducts] = useState([]);
  const [hppRecipes, setHppRecipes] = useState(loadLocalHppRecipes);
  const [selectedCustomer, setSelectedCustomer] = useState(null);
  const [detailTab, setDetailTab] = useState("profil");
  const [repeatDrawerOpen, setRepeatDrawerOpen] = useState(false);
  const [repeatPayload, setRepeatPayload] = useState(null);
  const [loading, setLoading] = useState(true);
  const [isOpen, setIsOpen] = useState(false);
  const [editingCustomerId, setEditingCustomerId] = useState(null);
  const [letterDrawerOpen, setLetterDrawerOpen] = useState(false);
  const [letterRecipient, setLetterRecipient] = useState(null);
  const [savedLetters, setSavedLetters] = useState(() => {
    try {
      const raw = localStorage.getItem("indopack_b2b_letters");
      return raw ? JSON.parse(raw) : [];
    } catch {
      return [];
    }
  });
  const [showHistory, setShowHistory] = useState(Boolean(initialProspekMode));
  useEffect(() => {
    if (initialProspekMode) setShowHistory(true);
  }, [initialProspekMode]);
  const [form, setForm] = useState({
    name: "",
    businessName: "",
    phone: "",
    address: "",
    terminDefault: "dp",
    batasKredit: 0,
    marketing: "",
    bolehTanpaDp: false
  });

  const load = async () => {
    setLoading(true);
    try {
      const [res, iRes, pRes, hRes] = await Promise.all([
        fetchStoreApi("/customers"),
        fetchStoreApi("/invoices"),
        fetchStoreApi("/products"),
        fetchStoreApi("/resep-hpp"),
      ]);
      if (res?.success) setClients(res.data || []);
      if (iRes?.success) setInvoices(iRes.data || []);
      if (pRes?.success) setProducts(pRes.data || []);
      if (hRes?.success && Array.isArray(hRes.data)) {
        const mapped = {};
        hRes.data.forEach((row) => {
          const ck = String(row.customerKey || "STANDAR");
          const sku = String(row.sku || "");
          if (!sku) return;
          if (!mapped[ck]) mapped[ck] = {};
          mapped[ck][sku] = {
            modalCup: Number(row.modalCup ?? row.hargaCupPolos ?? 0),
            biayaTutup: Number(row.biayaTutup ?? row.hargaTutup ?? 0),
            biayaSablon: Number(row.biayaSablon ?? row.jasaSablon ?? 35),
            biayaOngkir: Number(row.biayaOngkir ?? row.overhead ?? 15),
            biayaTambahan: Number(row.biayaTambahan ?? row.biayaTinta ?? 0),
            targetMargin: Number(row.targetMargin ?? 25),
            hargaJual: Number(row.hargaJual ?? 0)
          };
        });
        if (Object.keys(mapped).length > 0) setHppRecipes(mapped);
      }
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
    return subscribeVpsSync(["customers", "invoices", "resepHpp"], () => load());
  }, []);

  const handleSavedLetter = (newLetter) => {
    setSavedLetters((prev) => {
      const filtered = prev.filter((item) => item.nomorSurat !== newLetter.nomorSurat);
      const updated = [newLetter, ...filtered].slice(0, 50);
      try {
        localStorage.setItem("indopack_b2b_letters", JSON.stringify(updated));
      } catch {
        // ignore
      }
      return updated;
    });
  };

  const openLetterForCustomer = (c = null) => {
    setLetterRecipient(c);
    setLetterDrawerOpen(true);
  };

  const getCustomerStats = (c) => {
    const cName = String(c.name || "").trim().toLowerCase();
    const cBiz = String(c.businessName || "").trim().toLowerCase();
    const matched = invoices.filter((inv) => {
      if (c.id && inv.customerId && String(inv.customerId) === String(c.id)) return true;
      const invName = String(inv.customerName || inv.customer?.name || "").trim().toLowerCase();
      const invBiz = String(inv.customerBusiness || inv.customer?.businessName || "").trim().toLowerCase();
      return (cName && invName === cName) || (cBiz && invBiz && invBiz === cBiz);
    });
    const totalOmset = matched.reduce((s, inv) => s + (Number(inv.totalAmount || inv.grandTotal) || 0), 0);
    const sisaPiutang = matched.reduce((s, inv) => s + (Number(inv.sisaTagihan) || 0), 0);
    return { invoiceCount: matched.length, totalOmset, sisaPiutang, matchedInvoices: matched };
  };

  const openCreateCustomer = () => {
    setEditingCustomerId(null);
    setForm({
      name: "",
      businessName: "",
      phone: "",
      address: "",
      terminDefault: "dp",
      batasKredit: 0,
      marketing: "",
      bolehTanpaDp: false
    });
    setIsOpen(true);
  };

  const openEditCustomer = (c) => {
    setEditingCustomerId(c.id);
    setForm({
      name: c.name || "",
      businessName: c.businessName || "",
      phone: c.phone || "",
      address: c.address || "",
      terminDefault: c.terminDefault || "dp",
      batasKredit: Number(c.batasKredit || 0),
      marketing: c.marketing || "",
      bolehTanpaDp: Boolean(c.bolehTanpaDp)
    });
    setSelectedCustomer(null);
    setIsOpen(true);
  };

  const handleAdd = async (e) => {
    e.preventDefault();
    const payload = {
      ...form,
      batasKredit: Number(form.batasKredit) || 0,
      bolehTanpaDp: Boolean(form.bolehTanpaDp)
    };
    if (editingCustomerId) {
      await fetchStoreApi(`/customers/${encodeURIComponent(editingCustomerId)}`, {
        method: "PUT",
        body: JSON.stringify(payload)
      });
    } else {
      await fetchStoreApi("/customers", {
        method: "POST",
        body: JSON.stringify(payload)
      });
    }
    setIsOpen(false);
    setEditingCustomerId(null);
    setForm({
      name: "",
      businessName: "",
      phone: "",
      address: "",
      terminDefault: "dp",
      batasKredit: 0,
      marketing: "",
      bolehTanpaDp: false
    });
    load();
  };

  const handleExport = () => {
    exportToExcel(`pelanggan-indopack-${new Date().toISOString().slice(0, 10)}.xlsx`, [
      {
        name: "Pelanggan B2B",
        rows: clients.map((c) => {
          const st = getCustomerStats(c);
          return {
            ID: c.id,
            "Nama PIC": c.name || "-",
            "Brand / Usaha": c.businessName || "-",
            "No WhatsApp": c.phone || "-",
            Alamat: c.address || "-",
            "Jumlah Faktur": st.invoiceCount,
            "Total Belanja (LTV)": st.totalOmset,
            "Sisa Piutang": st.sisaPiutang,
            "Status Kredit": st.sisaPiutang > 0 ? "Piutang Aktif" : "Lunas / Lancar"
          };
        })
      }
    ]);
  };

  return (
    <div className="space-y-4">
      <div className="bento-card p-5 flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 className="text-base font-bold">
            {initialProspekMode ? "Prospek & Surat Penawaran B2B" : "Direktori Pelanggan B2B & Brand Mitra"}
          </h3>
          <p className="text-xs text-[#6B7280]">
            {initialProspekMode
              ? "Buat surat penawaran resmi PDF/WhatsApp & pantau prospek mitra dari database VPS"
              : "Data klien, histori repeat order 1-klik, & piutang terhubung ke /api/customers"}
          </p>
        </div>
        <div className="flex gap-2">
          <button
            type="button"
            onClick={() => openLetterForCustomer(null)}
            className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl border border-[#8E0E24] text-[#8E0E24] bg-[#FDF2F4] text-xs font-bold cursor-pointer hover:bg-[#FCE7EB]"
          >
            <FileText size={14} /> {initialProspekMode ? "+ Buat Surat Penawaran B2B" : "Surat Penawaran B2B"}
          </button>
          <button onClick={handleExport} className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-[#111827] text-white text-xs font-bold cursor-pointer">
            <Download size={14} /> Export Excel
          </button>
          {!standaloneMode && (
            <button onClick={openCreateCustomer} className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[#8E0E24] text-white text-xs font-bold cursor-pointer">
              <Plus size={14} /> Tambah Pelanggan
            </button>
          )}
          {standaloneMode && !initialProspekMode && (
            <button onClick={openCreateCustomer} className="inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-[#8E0E24] text-white text-xs font-bold cursor-pointer">
              <Plus size={14} /> Tambah Pelanggan
            </button>
          )}
        </div>
      </div>

      {/* RIWAYAT SURAT PENAWARAN & PROSPEK B2B */}
      {(initialProspekMode || savedLetters.length > 0) && (
        <div className="bento-card p-4 space-y-3">
          <div
            className="flex items-center justify-between cursor-pointer"
            onClick={() => setShowHistory(!showHistory)}
          >
            <div className="flex items-center gap-2">
              <FileText size={15} className="text-[#8E0E24]" />
              <h4 className="text-xs font-bold text-[#111827]">
                Riwayat Surat Penawaran &amp; Katalog B2B ({savedLetters.length})
              </h4>
              <span className="text-[10px] bg-[#F3F4F6] text-[#4B5563] px-2 py-0.5 rounded-full font-medium">
                {savedLetters.length > 0 ? "Tersimpan" : "Siap Dibuat"}
              </span>
            </div>
            <button type="button" className="text-[#6B7280]">
              {showHistory ? <ChevronUp size={16} /> : <ChevronDown size={16} />}
            </button>
          </div>
          {showHistory && savedLetters.length === 0 && (
            <div className="p-5 rounded-xl border border-dashed border-[#D1D5DB] bg-[#F8F9FA] text-center space-y-2">
              <p className="text-xs font-semibold text-[#111827]">Belum ada surat penawaran B2B tersimpan.</p>
              <p className="text-[11px] text-[#6B7280]">Klik tombol di bawah untuk membuat penawaran harga cup sablon resmi ber-logo PT IndoPack Lestari.</p>
              <button
                type="button"
                onClick={() => openLetterForCustomer(null)}
                className="btn-brand text-xs mx-auto"
              >
                <FileText size={13} /> Buat Surat Penawaran Sekarang
              </button>
            </div>
          )}
          {showHistory && savedLetters.length > 0 && (
            <div className="divide-y divide-[#E5E7EB] border border-[#E5E7EB] rounded-xl overflow-hidden max-h-60 overflow-y-auto">
              {savedLetters.map((l) => (
                <div key={l.id || l.nomorSurat} className="p-3 bg-white flex flex-wrap items-center justify-between gap-2 text-xs">
                  <div>
                    <div className="font-bold text-[#111827] num-mono flex items-center gap-1.5">
                      <span>{l.nomorSurat}</span>
                      <span className="text-[10px] font-semibold text-[#8E0E24] bg-[#FDF2F4] px-2 py-0.2 rounded">
                        {l.companyName}
                      </span>
                    </div>
                    <div className="text-[11px] text-[#6B7280]">
                      {l.tanggalSurat} · PIC: {l.picName} · WA: {l.phone} · {l.items?.length || 0} SKU
                    </div>
                  </div>
                  <div className="flex items-center gap-3">
                    <div className="text-right">
                      <div className="font-bold text-[#111827] num-mono">
                        Rp {Number(l.totalPenawaran || 0).toLocaleString("id-ID")}
                      </div>
                      <div className="text-[10px] text-emerald-700 font-medium">
                        {l.status || "Tersimpan"}
                      </div>
                    </div>
                    <button
                      type="button"
                      onClick={() => {
                        setLetterRecipient({
                          id: l.customerId,
                          name: l.picName,
                          businessName: l.companyName,
                          phone: l.phone,
                          address: l.address,
                        });
                        setLetterDrawerOpen(true);
                      }}
                      className="btn-secondary py-1 px-2.5 text-[11px]"
                    >
                      Buka / Kirim Ulang
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {loading ? (
        <div className="bento-card p-8 text-center text-xs text-[#6B7280]">Memuat data pelanggan...</div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          {clients.map((c) => {
            const st = getCustomerStats(c);
            const hasPiutang = st.sisaPiutang > 0;
            return (
              <div key={c.id} className="bento-card p-5 space-y-3">
                <div className="flex justify-between items-start">
                  <div>
                    <div className="font-bold text-sm">{c.name}</div>
                    {c.businessName && <div className="text-xs font-bold text-[#8E0E24]">{c.businessName}</div>}
                  </div>
                  <span className="w-9 h-9 rounded-xl bg-[#F5F6F8] flex items-center justify-center">
                    <Building2 size={16} className="text-[#8E0E24]" />
                  </span>
                </div>
                <div className="grid grid-cols-2 gap-2 text-xs p-2.5 rounded-xl bg-[#F5F6F8]">
                  <div>
                    <div className="text-[10px] text-[#6B7280]">Total Belanja ({st.invoiceCount} INV)</div>
                    <div className="tabular-nums font-bold">Rp {st.totalOmset.toLocaleString("id-ID")}</div>
                  </div>
                  <div>
                    <div className="text-[10px] text-[#6B7280]">Sisa Piutang</div>
                    <div className={`tabular-nums font-bold ${hasPiutang ? "text-[#8E0E24]" : "text-emerald-600"}`}>
                      Rp {st.sisaPiutang.toLocaleString("id-ID")}
                    </div>
                  </div>
                </div>
                <div className="flex items-center gap-1.5 flex-wrap text-[11px]">
                  <span className={`inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full font-bold ${hasPiutang ? "bg-[#FDF2F4] text-[#8E0E24]" : "bg-emerald-50 text-emerald-700"}`}>
                    {hasPiutang ? <AlertTriangle size={11} /> : <CheckCircle2 size={11} />}
                    {hasPiutang ? "Piutang Aktif" : "Lunas / Lancar"}
                  </span>
                  {c.bolehTanpaDp && (
                    <span className="px-2 py-0.5 rounded-full bg-blue-50 text-blue-700 font-bold">
                      Boleh Tanpa DP
                    </span>
                  )}
                  {Number(c.batasKredit || 0) > 0 && (
                    <span className="px-2 py-0.5 rounded-full bg-[#F3F4F6] text-[#111827] font-semibold tabular-nums">
                      Limit Rp {Number(c.batasKredit).toLocaleString("id-ID")}
                    </span>
                  )}
                </div>
                <div className="flex items-center justify-between gap-2 text-xs pt-2 border-t border-[#E5E7EB]">
                  <div className="space-y-1 min-w-0">
                    {c.phone && (
                      <a href={`https://wa.me/${String(c.phone).replace(/[^0-9]/g, "").replace(/^0/, "62")}`} target="_blank" rel="noreferrer" className="flex items-center gap-1.5 text-emerald-600 font-bold">
                        <Phone size={12} /> {c.phone}
                      </a>
                    )}
                    <div className="flex items-center gap-1.5 text-[#6B7280] truncate">
                      <MapPin size={12} className="shrink-0" /> {c.address || "-"}
                    </div>
                  </div>
                  <div className="flex items-center gap-1.5 shrink-0">
                    <button
                      type="button"
                      onClick={() => openLetterForCustomer(c)}
                      className="btn-secondary py-1 px-2 text-[11px] text-[#8E0E24] border-[#F5C2C7]"
                      title="Buat Surat Penawaran Resmi (SPH) / Katalog B2B"
                    >
                      <FileText size={12} /> SPH
                    </button>
                    <button
                      type="button"
                      onClick={() => {
                        setDetailTab("profil");
                        setSelectedCustomer({ customer: c, stats: st });
                      }}
                      className="btn-secondary py-1 px-2.5 text-[11px]"
                    >
                      <Eye size={12} /> Detail Mitra
                    </button>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      )}

      {/* SLIDE-OVER DRAWER #15: DETAIL MITRA, HARGA KONTRAK & 1-KLIK REPEAT ORDER */}
      <SlideOverDrawer
        open={Boolean(selectedCustomer)}
        onClose={() => setSelectedCustomer(null)}
        title={selectedCustomer ? `${selectedCustomer.customer.businessName || selectedCustomer.customer.name}` : ""}
        subtitle={selectedCustomer ? `PIC: ${selectedCustomer.customer.name} · Termin: ${selectedCustomer.customer.terminDefault || "DP"}` : ""}
        widthClass="max-w-xl"
      >
        {selectedCustomer && (() => {
          const { customer: c, stats: st } = selectedCustomer;
          const limit = Number(c.batasKredit || 0);
          const pctLimit = limit > 0 ? Math.min(100, Math.round((st.sisaPiutang / limit) * 100)) : 0;
          const sortedInvoices = [...(st.matchedInvoices || [])].sort((a, b) =>
            String(b.tanggal || b.createdAt || "").localeCompare(String(a.tanggal || a.createdAt || ""))
          );
          const latestOrderInvoice =
            sortedInvoices.find((i) => String(i.status || "").toLowerCase() !== "draft") || sortedInvoices[0] || null;
          const custKey = Object.keys(hppRecipes || {}).find(
            (k) =>
              k.toLowerCase() === String(c.name || "").trim().toLowerCase() ||
              (c.businessName && k.toLowerCase() === String(c.businessName || "").trim().toLowerCase())
          );
          const custContracts = custKey ? Object.entries(hppRecipes[custKey] || {}) : [];

          const triggerRepeat = (invObj = null, prodObj = null) => {
            setRepeatPayload({
              key: `${c.id || c.name}-${invObj?.id || prodObj?.sku || "new"}-${Date.now()}`,
              customer: c,
              invoice: invObj,
              product: prodObj
            });
            setRepeatDrawerOpen(true);
          };

          return (
            <div className="space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <span className="text-xs text-[#6B7280]">WhatsApp: <b className="text-[#111827]">{c.phone || "-"}</b></span>
                <div className="flex flex-wrap items-center gap-1.5">
                  <button
                    type="button"
                    onClick={() => triggerRepeat(latestOrderInvoice, null)}
                    className="inline-flex items-center gap-1.5 py-1.5 px-3 rounded-xl bg-[#8E0E24] text-white font-bold text-xs cursor-pointer hover:bg-[#730B1D]"
                  >
                    <RotateCcw size={12} /> 1-Klik Repeat Order
                  </button>
                  <button
                    type="button"
                    onClick={() => openLetterForCustomer(c)}
                    className="inline-flex items-center gap-1.5 py-1.5 px-3 rounded-xl bg-[#FDF2F4] text-[#8E0E24] font-bold text-xs cursor-pointer hover:bg-[#FCE7EB]"
                  >
                    <FileText size={12} /> Buat SPH
                  </button>
                  <button
                    type="button"
                    onClick={() => openEditCustomer(c)}
                    className="btn-secondary py-1.5 px-3 text-xs"
                  >
                    <Pencil size={12} /> Edit
                  </button>
                </div>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                <div className="p-3.5 rounded-[16px] bg-[#F5F6F8] border border-[#E5E7EB]">
                  <div className="text-[11px] text-[#6B7280] font-semibold">Total Order ({st.invoiceCount})</div>
                  <div className="text-sm font-extrabold text-[#111827] num-mono mt-1">Rp {st.totalOmset.toLocaleString("id-ID")}</div>
                </div>
                <div className="p-3.5 rounded-[16px] bg-[#F5F6F8] border border-[#E5E7EB]">
                  <div className="text-[11px] text-[#6B7280] font-semibold">Sisa Piutang</div>
                  <div className="text-sm font-extrabold text-[#8E0E24] num-mono mt-1">Rp {st.sisaPiutang.toLocaleString("id-ID")}</div>
                </div>
                <div className="p-3.5 rounded-[16px] bg-[#F5F6F8] border border-[#E5E7EB]">
                  <div className="text-[11px] text-[#6B7280] font-semibold">Limit Kredit</div>
                  <div className="text-sm font-extrabold text-[#111827] num-mono mt-1">
                    {limit > 0 ? `Rp ${limit.toLocaleString("id-ID")}` : "Tanpa Batas"}
                  </div>
                </div>
              </div>

              {/* 2 Tab Detail Mitra */}
              <div className="flex gap-1.5 border-b border-[#E5E7EB] pb-2">
                <button
                  type="button"
                  onClick={() => setDetailTab("profil")}
                  className={`px-3 py-1.5 rounded-full text-xs font-bold cursor-pointer ${
                    detailTab === "profil"
                      ? "bg-[#111827] text-white"
                      : "bg-[#F3F4F6] text-[#4B5563] hover:bg-[#E5E7EB]"
                  }`}
                >
                  Profil &amp; Harga Kontrak ({custContracts.length})
                </button>
                <button
                  type="button"
                  onClick={() => setDetailTab("riwayat")}
                  className={`px-3 py-1.5 rounded-full text-xs font-bold cursor-pointer ${
                    detailTab === "riwayat"
                      ? "bg-[#111827] text-white"
                      : "bg-[#F3F4F6] text-[#4B5563] hover:bg-[#E5E7EB]"
                  }`}
                >
                  Riwayat Pesanan &amp; Transaksi ({sortedInvoices.length})
                </button>
              </div>

              {detailTab === "profil" ? (
                <div className="space-y-4">
                  <div className="p-3.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] text-xs space-y-1.5">
                    <div className="flex justify-between gap-2">
                      <span className="text-[#6B7280]">Alamat Kirim</span>
                      <span className="font-semibold text-[#111827] text-right">{c.address || "-"}</span>
                    </div>
                    <div className="flex justify-between gap-2">
                      <span className="text-[#6B7280]">Termin &amp; Marketing</span>
                      <span className="font-semibold text-[#111827]">
                        {(c.terminDefault || "dp").toUpperCase()} · {c.marketing || "Umum"}
                      </span>
                    </div>
                    <div className="flex justify-between gap-2">
                      <span className="text-[#6B7280]">Izin Produksi Tanpa DP</span>
                      <span className={`font-bold ${c.bolehTanpaDp ? "text-emerald-700" : "text-[#6B7280]"}`}>
                        {c.bolehTanpaDp ? "Diizinkan Owner" : "Wajib DP / Approval"}
                      </span>
                    </div>
                  </div>

                  {limit > 0 && (
                    <div className="p-3.5 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] text-xs space-y-1.5">
                      <div className="flex justify-between font-bold text-[#8E0E24]">
                        <span>Pemakaian Plafon Kredit</span>
                        <span className="num-mono">{pctLimit}%</span>
                      </div>
                      <div className="h-2 rounded-full bg-white overflow-hidden">
                        <div className="h-full rounded-full bg-[#8E0E24]" style={{ width: `${pctLimit}%` }} />
                      </div>
                    </div>
                  )}

                  <div className="space-y-2">
                    <div className="text-[11px] font-bold uppercase text-[#6B7280]">
                      Harga Kontrak Khusus Customer (Resep HPP)
                    </div>
                    {custContracts.length === 0 ? (
                      <div className="p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] text-xs text-[#6B7280]">
                        Belum ada harga kontrak khusus tersimpan untuk customer ini (menggunakan harga standar SKU).
                      </div>
                    ) : (
                      <div className="divide-y divide-[#E5E7EB] border border-[#E5E7EB] rounded-xl overflow-hidden">
                        {custContracts.map(([sku, rec]) => {
                          const prod = products.find(
                            (p) => String(p.sku || p.kodeBarang || p.id) === sku
                          ) || { id: sku, sku, kodeBarang: sku, name: sku, price: rec.hargaJual };
                          const modalTotal =
                            (Number(rec.modalCup) || 0) +
                            (Number(rec.biayaTutup) || 0) +
                            (Number(rec.biayaSablon) || 0) +
                            (Number(rec.biayaOngkir) || 0) +
                            (Number(rec.biayaTambahan) || 0);
                          return (
                            <div key={sku} className="p-3 bg-white flex items-center justify-between gap-2 text-xs">
                              <div className="min-w-0">
                                <div className="font-bold text-[#111827] truncate">{prod.name || prod.nama || sku}</div>
                                <div className="text-[11px] text-[#6B7280] num-mono">
                                  {sku} · Modal Rp {Math.round(modalTotal).toLocaleString("id-ID")} · Jual{" "}
                                  <b className="text-[#8E0E24]">Rp {Number(rec.hargaJual || 0).toLocaleString("id-ID")}</b>/pcs
                                </div>
                              </div>
                              <button
                                type="button"
                                onClick={() => triggerRepeat(null, prod)}
                                className="btn-secondary py-1 px-2.5 text-[11px] shrink-0 text-[#8E0E24] border-[#F5C2C7]"
                              >
                                <RotateCcw size={11} /> Order SKU
                              </button>
                            </div>
                          );
                        })}
                      </div>
                    )}
                  </div>
                </div>
              ) : (
                <div className="space-y-2">
                  <div className="text-[11px] font-bold uppercase text-[#6B7280]">
                    Riwayat Pesanan &amp; Transaksi Keuangan Mitra
                  </div>
                  {sortedInvoices.length === 0 ? (
                    <p className="text-xs text-[#6B7280]">Belum ada invoice untuk mitra ini.</p>
                  ) : (
                    <div className="divide-y divide-[#E5E7EB] border border-[#E5E7EB] rounded-xl overflow-hidden">
                      {sortedInvoices.map((inv) => {
                        const totalVal = Number(inv.totalAmount || inv.grandTotal || 0);
                        const sisaVal = Number(inv.sisaTagihan ?? inv.remainingAmount ?? 0);
                        const paidVal = Math.max(0, totalVal - sisaVal);
                        const itemsPreview = Array.isArray(inv.items)
                          ? inv.items
                              .slice(0, 2)
                              .map((it) => `${it.name || it.sku || "Cup"} (${Number(it.qty || it.quantity || 0).toLocaleString("id-ID")})`)
                              .join(", ")
                          : "";
                        return (
                          <div key={inv.id} className="p-3 bg-white flex flex-wrap items-center justify-between gap-2 text-xs">
                            <div className="min-w-0 flex-1">
                              <div className="font-bold text-[#111827] num-mono flex items-center gap-1.5">
                                <span>{inv.nomorInvoice || inv.id}</span>
                                <span className="text-[10px] font-semibold px-2 py-0.5 rounded-full bg-[#F3F4F6] text-[#4B5563]">
                                  {inv.paymentTerms || inv.status || "Invoice"}
                                </span>
                              </div>
                              <div className="text-[11px] text-[#6B7280] mt-0.5">
                                {String(inv.tanggal || inv.createdAt || "-").slice(0, 10)}
                                {itemsPreview ? ` · ${itemsPreview}` : ""}
                              </div>
                            </div>
                            <div className="flex items-center gap-2.5 shrink-0">
                              <div className="text-right">
                                <div className="font-bold num-mono text-[#111827]">Rp {totalVal.toLocaleString("id-ID")}</div>
                                <div className="text-[10.5px] num-mono text-[#6B7280]">
                                  Terbayar Rp {paidVal.toLocaleString("id-ID")}
                                </div>
                                <div className={`text-[11px] num-mono font-semibold ${sisaVal > 0 ? "text-[#8E0E24]" : "text-emerald-700"}`}>
                                  {sisaVal > 0 ? `Sisa Rp ${sisaVal.toLocaleString("id-ID")}` : "Lunas"}
                                </div>
                              </div>
                              <button
                                type="button"
                                onClick={() => triggerRepeat(inv, null)}
                                className="inline-flex items-center gap-1 py-1.5 px-2.5 rounded-xl bg-[#FDF2F4] text-[#8E0E24] font-bold text-[11px] cursor-pointer hover:bg-[#FCE7EB]"
                                title="Buat invoice baru dari pesanan ini"
                              >
                                <RotateCcw size={11} /> Repeat
                              </button>
                            </div>
                          </div>
                        );
                      })}
                    </div>
                  )}
                </div>
              )}
            </div>
          );
        })()}
      </SlideOverDrawer>

      {isOpen && (
        <div className="fixed inset-0 z-50 bg-black/50 backdrop-blur-[1px] flex items-center justify-center p-4">
          <form onSubmit={handleAdd} className="bento-card w-full max-w-md p-6 space-y-3">
            <div className="flex justify-between items-center">
              <h3 className="font-bold text-base text-[#111827]">{editingCustomerId ? "Edit Profil Pelanggan B2B" : "Tambah Pelanggan B2B"}</h3>
              <button type="button" onClick={() => setIsOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <input className="bento-input" placeholder="Nama PIC *" value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} required />
            <input className="bento-input" placeholder="Nama Brand / Usaha" value={form.businessName} onChange={(e) => setForm({ ...form, businessName: e.target.value })} />
            <input className="bento-input" placeholder="No. WhatsApp" value={form.phone} onChange={(e) => setForm({ ...form, phone: e.target.value })} />
            <input className="bento-input" placeholder="Alamat Pengiriman" value={form.address} onChange={(e) => setForm({ ...form, address: e.target.value })} />
            <div className="grid grid-cols-2 gap-2.5">
              <div>
                <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">Termin Bawaan</label>
                <select className="bento-input text-xs" value={form.terminDefault} onChange={(e) => setForm({ ...form, terminDefault: e.target.value })}>
                  <option value="dp">DP</option>
                  <option value="lunas">Lunas di depan</option>
                  <option value="tempo7">Tempo 7 hari</option>
                  <option value="tempo14">Tempo 14 hari</option>
                  <option value="tempo30">Tempo 30 hari</option>
                </select>
              </div>
              <div>
                <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">Batas Kredit (Rp)</label>
                <input type="number" min={0} className="bento-input tabular-nums text-xs" placeholder="0 = Tanpa batas" value={form.batasKredit} onChange={(e) => setForm({ ...form, batasKredit: e.target.value })} />
              </div>
            </div>
            <input className="bento-input" placeholder="Marketing Bawaan (Opsional)" value={form.marketing} onChange={(e) => setForm({ ...form, marketing: e.target.value })} />
            <label className="flex items-start gap-2.5 p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] text-xs cursor-pointer">
              <input
                type="checkbox"
                checked={form.bolehTanpaDp}
                onChange={(e) => setForm({ ...form, bolehTanpaDp: e.target.checked })}
                className="accent-[#8E0E24] mt-0.5"
              />
              <div>
                <div className="font-bold text-[#111827]">Boleh Produksi Tanpa DP (Izin Owner)</div>
                <div className="text-[11px] text-[#6B7280]">Pesanan dari customer ini boleh langsung masuk antrean produksi tanpa menunggu DP.</div>
              </div>
            </label>
            <button type="submit" className="btn-brand w-full justify-center py-2.5">Simpan Pelanggan</button>
          </form>
        </div>
      )}

      {/* GENERATOR SURAT MARKETING & PENAWARAN B2B ALA ODOO */}
      <MarketingLetterDrawer
        open={letterDrawerOpen}
        onClose={() => setLetterDrawerOpen(false)}
        initialRecipient={letterRecipient}
        products={products}
        letterSequence={savedLetters.length + 1}
        onSavedLetter={handleSavedLetter}
        onConvertedToInvoice={() => {
          load();
        }}
      />

      {/* 1-KLIK REPEAT ORDER: CREATE INVOICE DRAWER */}
      <CreateInvoiceDrawer
        open={repeatDrawerOpen}
        initialRepeatOrder={repeatPayload}
        onClose={() => setRepeatDrawerOpen(false)}
        onCreated={() => {
          setRepeatDrawerOpen(false);
          setSelectedCustomer(null);
          load();
        }}
      />
    </div>
  );
}
