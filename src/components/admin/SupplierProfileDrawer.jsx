import { useEffect, useMemo, useState } from "react";
import {
  AlertTriangle,
  Building2,
  CheckCircle2,
  Clock,
  Eye,
  FileText,
  Mail,
  MapPin,
  MessageSquare,
  Package,
  Pencil,
  Phone,
  Plus,
  ShieldCheck,
  Trash2,
  TrendingDown,
  TrendingUp,
  UserPlus,
} from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import { BankLogoBadge } from "../shared/BrandBadges";

export const SUPPLIER_CATEGORIES = [
  "Cup PP",
  "Cup PET",
  "PP Inject",
  "Cup Paper",
  "Tutup / Lid",
  "Tinta & Screen",
  "Dus & Packing",
];

const LEGACY_CATEGORY_MAP = {
  "bahan cup polos": "Cup PP",
  "tutup/lid": "Tutup / Lid",
  "tinta & bahan sablon": "Tinta & Screen",
  "kardus/packaging": "Dus & Packing",
};

export function normalizeSupplyCategories(sup = {}, localMeta = {}) {
  const raw =
    (Array.isArray(sup?.supplyCategories) && sup.supplyCategories.length > 0 && sup.supplyCategories) ||
    (Array.isArray(localMeta?.supplyCategories) && localMeta.supplyCategories.length > 0 && localMeta.supplyCategories) ||
    sup?.kategoriPemasok ||
    localMeta?.kategoriPemasok ||
    "";
  const parts = Array.isArray(raw)
    ? raw
    : String(raw || "")
        .split(/[;,]+/)
        .map((x) => x.trim())
        .filter(Boolean);
  const mapped = parts
    .map((p) => {
      const clean = String(p || "").trim();
      return LEGACY_CATEGORY_MAP[clean.toLowerCase()] || clean;
    })
    .filter(Boolean);
  const unique = Array.from(new Set(mapped));
  return unique.length > 0 ? unique : ["Cup PP"];
}

export const SUPPLIER_TERMINS = [
  { value: "cod", label: "COD / Bayar di Tempat" },
  { value: "tempo7", label: "Tempo 7 Hari" },
  { value: "tempo14", label: "Tempo 14 Hari" },
  { value: "tempo30", label: "Tempo 30 Hari" },
];

export const SUPPLIER_BANKS = ["BCA", "Mandiri", "BNI", "BRI", "CIMB", "BSI", "Permata", "Lainnya"];
export const PIC_ROLES = ["Sales", "Finance", "Gudang", "Owner"];

const MATCHING_BADGES = {
  MATCHED: { label: "Matched", cls: "bg-[#ECFDF3] text-[#0C844B]" },
  MENUNGGU_FAKTUR: { label: "Menunggu Faktur", cls: "bg-[#FEF3C7] text-[#B45309]" },
  SELISIH_HARGA: { label: "Selisih Harga", cls: "bg-[#FDF2F4] text-[#8E0E24]" },
  SELISIH_QTY: { label: "Selisih Qty / Reject", cls: "bg-[#FDF2F4] text-[#8E0E24]" },
  BELUM_DITERIMA: { label: "Menunggu Kedatangan", cls: "bg-[#F2F4F7] text-[#4B5563]" },
};

function formatWaUrl(phone, text = "") {
  const digits = String(phone || "").replace(/[^0-9]/g, "");
  if (!digits) return null;
  const normalized = digits.startsWith("0") ? `62${digits.slice(1)}` : digits;
  return `https://wa.me/${normalized}${text ? `?text=${encodeURIComponent(text)}` : ""}`;
}

function getLocalVendorMeta(supplierName) {
  try {
    const raw = localStorage.getItem("indopack_supplier_master_meta");
    const map = raw ? JSON.parse(raw) : {};
    return map[String(supplierName || "").trim().toLowerCase()] || {};
  } catch {
    return {};
  }
}

function saveLocalVendorMeta(supplierName, meta) {
  try {
    const raw = localStorage.getItem("indopack_supplier_master_meta");
    const map = raw ? JSON.parse(raw) : {};
    map[String(supplierName || "").trim().toLowerCase()] = meta;
    localStorage.setItem("indopack_supplier_master_meta", JSON.stringify(map));
  } catch {
    // ignore storage quota errors
  }
}

export default function SupplierProfileDrawer({
  open,
  onClose,
  supplierName,
  products = [],
  onPreviewDoc,
  onAttachFaktur,
  onOpenReceiveForPo,
  onUpdated,
}) {
  const [tab, setTab] = useState("PRICELIST"); // PRICELIST | PO | HARGA
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");
  const [detail, setDetail] = useState(null);
  const [skuFilter, setSkuFilter] = useState("SEMUA");
  const [editing, setEditing] = useState(false);
  const [savingProfile, setSavingProfile] = useState(false);

  const [profileForm, setProfileForm] = useState({
    supplyCategories: ["Cup PP"],
    kategoriPemasok: "Cup PP",
    address: "",
    city: "",
    npwp: "",
    statusPkp: "PKP",
    picName: "",
    picRole: "Sales",
    phone: "",
    email: "",
    terminDefault: "tempo14",
    leadTimeDays: 7,
    bankName: "BCA",
    bankAcc: "",
    nameAcc: "",
    notes: "",
    contacts: [],
    pricelist: [],
  });

  const [newContact, setNewContact] = useState({ name: "", role: "Sales", phone: "", email: "" });
  const [newPricelist, setNewPricelist] = useState({ productId: "", sku: "", namaBarang: "", hargaBeli: "", moq: 1000, leadTimeHari: 3 });

  const loadDetail = async () => {
    if (!open || !supplierName) return;
    setLoading(true);
    setError("");
    try {
      const localMeta = getLocalVendorMeta(supplierName);
      const res = await fetchStoreApi(`/purchase-orders/suppliers/${encodeURIComponent(supplierName)}`);
      const supData = res?.success ? res.data : { supplier: { name: supplierName }, summary: {}, poHistory: [], priceHistory: [] };
      const sup = { ...localMeta, ...(supData?.supplier || {}) };
      setDetail({ ...supData, supplier: sup });

      const rawBank = String(sup.bankAcc || "");
      const detectedBank =
        sup.bankName ||
        SUPPLIER_BANKS.find((b) => rawBank.toUpperCase().includes(b.toUpperCase())) ||
        "BCA";
      const supplyCategories = normalizeSupplyCategories(sup, localMeta);

      setProfileForm({
        supplyCategories,
        kategoriPemasok: supplyCategories.join(", "),
        address: sup.address || localMeta.address || "",
        city: sup.city || localMeta.city || "",
        npwp: sup.npwp || localMeta.npwp || "",
        statusPkp: sup.statusPkp || localMeta.statusPkp || "PKP",
        picName: sup.picName || localMeta.picName || "",
        picRole: sup.picRole || localMeta.picRole || "Sales",
        phone: sup.phone || localMeta.phone || "",
        email: sup.email || localMeta.email || "",
        terminDefault: sup.terminDefault || localMeta.terminDefault || "tempo14",
        leadTimeDays: Number(sup.leadTimeDays ?? localMeta.leadTimeDays ?? 7),
        bankName: detectedBank,
        bankAcc: sup.bankAcc || localMeta.bankAcc || "",
        nameAcc: sup.nameAcc || localMeta.nameAcc || "",
        notes: sup.notes || localMeta.notes || "",
        contacts: Array.isArray(sup.contacts)
          ? sup.contacts
          : Array.isArray(localMeta.contacts)
          ? localMeta.contacts
          : [],
        pricelist: Array.isArray(sup.pricelist)
          ? sup.pricelist
          : Array.isArray(localMeta.pricelist)
          ? localMeta.pricelist
          : [],
      });
    } catch (err) {
      setError(err.message || "Gagal memuat profil supplier.");
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    if (open && supplierName) {
      setTab("PRICELIST");
      setSkuFilter("SEMUA");
      setEditing(false);
      loadDetail();
    }
  }, [open, supplierName]);

  // Gabungkan pricelist kontrak + SKU dari histori harga beli PO terakhir
  const mergedPricelist = useMemo(() => {
    const map = new Map();
    const history = detail?.priceHistory || [];
    history.forEach((ev) => {
      const key = ev.sku || ev.productId || ev.nama;
      if (!key) return;
      if (!map.has(key)) {
        map.set(key, {
          sku: ev.sku || ev.productId || "-",
          namaBarang: ev.nama || key,
          hargaBeli: Number(ev.hargaBeli || 0),
          moq: Number(ev.qtyBeli || 1000),
          leadTimeHari: Number(ev.leadTimeHari || 3),
          lastPoDate: ev.tanggal || "-",
          source: "Histori PO",
        });
      }
    });
    (profileForm.pricelist || []).forEach((item) => {
      const key = item.sku || item.namaBarang;
      if (!key) return;
      const existing = map.get(key);
      map.set(key, {
        sku: item.sku || existing?.sku || "-",
        namaBarang: item.namaBarang || existing?.namaBarang || key,
        hargaBeli: Number(item.hargaBeli || existing?.hargaBeli || 0),
        moq: Number(item.moq || existing?.moq || 1000),
        leadTimeHari: Number(item.leadTimeHari || existing?.leadTimeHari || 3),
        lastPoDate: existing?.lastPoDate || item.updatedAt || "Kontrak Vendor",
        source: "Pricelist Kontrak",
      });
    });
    return Array.from(map.values());
  }, [detail?.priceHistory, profileForm.pricelist]);

  const skuOptions = useMemo(() => {
    const list = detail?.priceHistory || [];
    const seen = new Map();
    list.forEach((ev) => {
      const k = ev.sku || ev.productId || ev.nama;
      if (k && !seen.has(k)) seen.set(k, `${ev.nama} (${ev.sku || k})`);
    });
    return Array.from(seen.entries());
  }, [detail?.priceHistory]);

  const filteredPrices = useMemo(() => {
    const list = detail?.priceHistory || [];
    if (skuFilter === "SEMUA") return list;
    return list.filter((ev) => (ev.sku || ev.productId || ev.nama) === skuFilter);
  }, [detail?.priceHistory, skuFilter]);

  const persistProfilePayload = async (nextForm) => {
    const targetName = detail?.supplier?.name || supplierName;
    saveLocalVendorMeta(targetName, nextForm);
    const res = await fetchStoreApi("/purchase-orders/suppliers", {
      method: "POST",
      body: JSON.stringify({
        name: targetName,
        ...nextForm,
      }),
    });
    return res;
  };

  const handleSaveProfile = async (e) => {
    e.preventDefault();
    setSavingProfile(true);
    try {
      await persistProfilePayload(profileForm);
      setEditing(false);
      await loadDetail();
      onUpdated?.();
    } finally {
      setSavingProfile(false);
    }
  };

  const handleAddContact = async (e) => {
    e.preventDefault();
    if (!newContact.name.trim()) return;
    const nextContacts = [
      ...(profileForm.contacts || []),
      {
        id: `PIC-${Date.now()}`,
        name: newContact.name.trim(),
        role: newContact.role || "Sales",
        phone: newContact.phone.trim(),
        email: newContact.email.trim(),
      },
    ];
    const nextForm = { ...profileForm, contacts: nextContacts };
    setProfileForm(nextForm);
    setNewContact({ name: "", role: "Sales", phone: "", email: "" });
    await persistProfilePayload(nextForm);
  };

  const handleRemoveContact = async (id) => {
    const nextContacts = (profileForm.contacts || []).filter((c) => c.id !== id);
    const nextForm = { ...profileForm, contacts: nextContacts };
    setProfileForm(nextForm);
    await persistProfilePayload(nextForm);
  };

  const handleAddPricelistItem = async (e) => {
    e.preventDefault();
    if (!newPricelist.namaBarang.trim() && !newPricelist.sku.trim()) return;
    const item = {
      id: `PL-${Date.now()}`,
      productId: newPricelist.productId || "",
      sku: newPricelist.sku.trim() || `SKU-${Date.now().toString().slice(-4)}`,
      namaBarang: newPricelist.namaBarang.trim() || newPricelist.sku.trim(),
      hargaBeli: Number(newPricelist.hargaBeli || 0),
      moq: Number(newPricelist.moq || 1000),
      leadTimeHari: Number(newPricelist.leadTimeHari || 3),
      updatedAt: new Date().toISOString().slice(0, 10),
    };
    const nextList = [
      item,
      ...(profileForm.pricelist || []).filter((x) => x.sku !== item.sku),
    ];
    const nextForm = { ...profileForm, pricelist: nextList };
    setProfileForm(nextForm);
    setNewPricelist({ productId: "", sku: "", namaBarang: "", hargaBeli: "", moq: 1000, leadTimeHari: 3 });
    await persistProfilePayload(nextForm);
    onUpdated?.();
  };

  const handleRemovePricelistItem = async (sku) => {
    const nextList = (profileForm.pricelist || []).filter((x) => x.sku !== sku);
    const nextForm = { ...profileForm, pricelist: nextList };
    setProfileForm(nextForm);
    await persistProfilePayload(nextForm);
    onUpdated?.();
  };

  const sup = { ...profileForm, ...(detail?.supplier || {}), name: detail?.supplier?.name || supplierName };
  const summary = detail?.summary || {};
  const poHistory = detail?.poHistory || [];
  const mainWaUrl = formatWaUrl(profileForm.phone || sup.phone);
  const terminLabel =
    SUPPLIER_TERMINS.find((t) => t.value === (profileForm.terminDefault || sup.terminDefault))?.label ||
    sup.terminDefault ||
    "Tempo 14 Hari";

  return (
    <SlideOverDrawer
      open={open}
      onClose={onClose}
      title={sup.name || supplierName || "Master Vendor & Pricelist Supplier"}
      subtitle="Modul #28 Standar Odoo Purchase · Identitas PKP, Multi-Kontak PIC, Rekening Berlogo & 3 Tab Vendor"
      widthClass="max-w-3xl"
    >
      {loading && !detail ? (
        <div className="py-12 text-center text-xs text-[#6B7280]">Memuat master supplier, pricelist, dan histori PO...</div>
      ) : error ? (
        <div className="rounded-[14px] border border-[#F5C2C7] bg-[#FDF2F4] p-4 text-xs text-[#8E0E24] font-semibold flex items-center gap-2">
          <AlertTriangle size={16} /> {error}
        </div>
      ) : (
        <div className="space-y-4">
          {/* Header Vendor Identity, Category, PKP, Bank Account with Official Logo & Direct WhatsApp */}
          <div className="bento-card p-4 space-y-3">
            <div className="flex flex-wrap items-start justify-between gap-3">
              <div className="flex items-start gap-3">
                <div className="w-11 h-11 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] flex items-center justify-center text-[#8E0E24] shrink-0">
                  <Building2 size={20} />
                </div>
                <div className="space-y-1.5">
                  <div className="flex flex-wrap items-center gap-1.5">
                    <span className="text-sm font-extrabold text-[#111827] dark:text-[#F3F4F6] mr-1">{sup.name}</span>
                    {(profileForm.supplyCategories || ["Cup PP"]).map((cat) => (
                      <span
                        key={cat}
                        className="px-2 py-0.5 rounded-full bg-[#FDF2F4] text-[#8E0E24] dark:bg-[#8E0E24]/25 dark:text-[#FCA5A5] font-bold text-[10.5px]"
                      >
                        {cat}
                      </span>
                    ))}
                    <span className="px-2 py-0.5 rounded-full bg-[#ECFDF3] text-[#0C844B] dark:bg-[#064E3B]/30 dark:text-[#6EE7B7] font-bold text-[10px]">
                      {profileForm.statusPkp || "PKP"} {profileForm.npwp ? `· NPWP ${profileForm.npwp}` : ""}
                    </span>
                    <span className="px-2 py-0.5 rounded-full bg-[#F2F4F7] text-[#374151] dark:bg-[#1F2937] dark:text-[#D1D5DB] font-semibold text-[10px]">
                      {terminLabel}
                    </span>
                  </div>

                  <div className="flex flex-wrap items-center gap-3 text-[11px] text-[#4B5563]">
                    <span className="inline-flex items-center gap-1">
                      <MapPin size={11} className="text-[#8E0E24]" />
                      {profileForm.address || sup.address || "Alamat gudang belum diisi"}
                      {profileForm.city ? `, ${profileForm.city}` : ""}
                    </span>
                    {profileForm.email && (
                      <span className="inline-flex items-center gap-1">
                        <Mail size={11} /> {profileForm.email}
                      </span>
                    )}
                  </div>

                  {/* PIC Utama & Tombol Chat WA Langsung */}
                  <div className="flex flex-wrap items-center gap-2 pt-0.5 text-[11px]">
                    <span className="text-[#6B7280]">
                      PIC Utama:{" "}
                      <b className="text-[#111827]">
                        {profileForm.picName || "Belum diisi"} ({profileForm.picRole || "Sales"})
                      </b>
                    </span>
                    {mainWaUrl ? (
                      <a
                        href={mainWaUrl}
                        target="_blank"
                        rel="noreferrer"
                        className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full bg-[#ECFDF3] border border-[#BBF7D0] text-[#0C844B] font-bold text-[11px]"
                      >
                        <Phone size={11} /> Chat WA {profileForm.phone}
                      </a>
                    ) : (
                      <span className="text-[#9CA3AF]">No. WA belum diisi</span>
                    )}
                  </div>
                </div>
              </div>

              <button
                type="button"
                onClick={() => setEditing((v) => !v)}
                className="btn-secondary py-1.5 px-3 text-[11px]"
              >
                <Pencil size={12} /> {editing ? "Tutup Form Edit" : "Edit Master Vendor"}
              </button>
            </div>

            {/* Kartu Rekening Supplier Berlogo Resmi */}
            <div className="p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] flex flex-wrap items-center justify-between gap-3">
              <div className="flex items-center gap-3">
                <BankLogoBadge bank={profileForm.bankName || "BCA"} size="sm" />
                <div>
                  <div className="text-[10.5px] font-bold uppercase text-[#6B7280]">
                    Rekening Pembayaran PO Supplier
                  </div>
                  <div className="text-xs font-extrabold text-[#111827]">
                    {profileForm.bankName || "BCA"} ·{" "}
                    <span className="num-mono">{profileForm.bankAcc || "Nomor rekening belum diisi"}</span>
                    {profileForm.nameAcc ? ` a.n. ${profileForm.nameAcc}` : ""}
                  </div>
                </div>
              </div>
              <span className="inline-flex items-center gap-1 text-[10.5px] font-semibold text-[#0C844B]">
                <ShieldCheck size={13} /> Terverifikasi untuk Transfer PO
              </span>
            </div>

            {/* Multi-Kontak PIC (Sales / Finance / Gudang) */}
            {(profileForm.contacts || []).length > 0 && (
              <div className="space-y-1.5 pt-1">
                <div className="text-[10.5px] font-bold uppercase text-[#6B7280]">
                  Daftar Kontak PIC Supplier ({profileForm.contacts.length})
                </div>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                  {profileForm.contacts.map((c) => {
                    const wa = formatWaUrl(c.phone);
                    return (
                      <div
                        key={c.id || c.name}
                        className="p-2.5 rounded-xl border border-[#E5E7EB] bg-white flex items-center justify-between gap-2 text-xs"
                      >
                        <div className="min-w-0">
                          <div className="font-bold text-[#111827] truncate">
                            {c.name}{" "}
                            <span className="px-1.5 py-0.5 rounded bg-[#F3F4F6] text-[#374151] text-[10px] font-semibold">
                              {c.role || "Sales"}
                            </span>
                          </div>
                          <div className="text-[10.5px] text-[#6B7280] truncate">
                            {c.phone || "-"} {c.email ? `· ${c.email}` : ""}
                          </div>
                        </div>
                        <div className="flex items-center gap-1 shrink-0">
                          {wa && (
                            <a
                              href={wa}
                              target="_blank"
                              rel="noreferrer"
                              className="px-2 py-1 rounded-lg bg-[#ECFDF3] text-[#0C844B] font-bold text-[10.5px] inline-flex items-center gap-1"
                            >
                              <MessageSquare size={11} /> WA
                            </a>
                          )}
                          {editing && (
                            <button
                              type="button"
                              onClick={() => handleRemoveContact(c.id)}
                              className="p-1 text-[#8E0E24] hover:bg-[#FDF2F4] rounded cursor-pointer"
                            >
                              <Trash2 size={12} />
                            </button>
                          )}
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            )}

            {/* Form Edit Master Vendor Lengkap Ala Odoo */}
            {editing && (
              <div className="pt-3 border-t border-[#E5E7EB] space-y-3">
                <form onSubmit={handleSaveProfile} className="grid grid-cols-1 sm:grid-cols-2 gap-2.5 text-xs">
                  <div className="sm:col-span-2">
                    <label className="block text-[10.5px] font-bold text-[#6B7280] dark:text-[#9CA3AF] mb-1.5">
                      Kategori Suplai (Bisa pilih &gt;1)
                    </label>
                    <div className="flex flex-wrap gap-1.5">
                      {SUPPLIER_CATEGORIES.map((cat) => {
                        const selected = (profileForm.supplyCategories || []).includes(cat);
                        return (
                          <button
                            key={cat}
                            type="button"
                            onClick={() => {
                              const current = Array.isArray(profileForm.supplyCategories) ? profileForm.supplyCategories : ["Cup PP"];
                              const nextCats = selected
                                ? (current.length > 1 ? current.filter((c) => c !== cat) : current)
                                : [...current, cat];
                              setProfileForm({
                                ...profileForm,
                                supplyCategories: nextCats,
                                kategoriPemasok: nextCats.join(", "),
                              });
                            }}
                            className={`px-2.5 py-1 rounded-full text-[11px] font-semibold border transition-colors cursor-pointer ${
                              selected
                                ? "bg-[#8E0E24] text-white border-[#8E0E24]"
                                : "bg-[#F8F9FA] text-[#374151] border-[#E5E7EB] hover:border-[#8E0E24]/50 dark:bg-[#1F2937] dark:text-[#D1D5DB] dark:border-[#374151]"
                            }`}
                          >
                            {selected ? "✓ " : ""}{cat}
                          </button>
                        );
                      })}
                    </div>
                  </div>
                  <div>
                    <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Termin Pembayaran</label>
                    <select
                      className="bento-input"
                      value={profileForm.terminDefault}
                      onChange={(e) => setProfileForm({ ...profileForm, terminDefault: e.target.value })}
                    >
                      {SUPPLIER_TERMINS.map((t) => (
                        <option key={t.value} value={t.value}>
                          {t.label}
                        </option>
                      ))}
                    </select>
                  </div>
                  <div>
                    <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Estimasi Kirim / Lead Time (Hari)</label>
                    <input
                      type="number"
                      min={1}
                      className="bento-input num-mono"
                      placeholder="7"
                      value={profileForm.leadTimeDays ?? 7}
                      onChange={(e) => setProfileForm({ ...profileForm, leadTimeDays: Math.max(1, Number(e.target.value) || 1) })}
                    />
                  </div>

                  <div>
                    <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Nama Sales / PIC Utama</label>
                    <input
                      className="bento-input"
                      placeholder="Mis. Bpk. Hendra"
                      value={profileForm.picName}
                      onChange={(e) => setProfileForm({ ...profileForm, picName: e.target.value })}
                    />
                  </div>
                  <div>
                    <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Jabatan PIC</label>
                    <select
                      className="bento-input"
                      value={profileForm.picRole}
                      onChange={(e) => setProfileForm({ ...profileForm, picRole: e.target.value })}
                    >
                      {PIC_ROLES.map((r) => (
                        <option key={r} value={r}>
                          {r}
                        </option>
                      ))}
                    </select>
                  </div>

                  <div>
                    <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">No. HP / WhatsApp PIC</label>
                    <input
                      className="bento-input"
                      placeholder="0812..."
                      value={profileForm.phone}
                      onChange={(e) => setProfileForm({ ...profileForm, phone: e.target.value })}
                    />
                  </div>
                  <div>
                    <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Email Supplier</label>
                    <input
                      className="bento-input"
                      placeholder="sales@supplier.co.id"
                      value={profileForm.email}
                      onChange={(e) => setProfileForm({ ...profileForm, email: e.target.value })}
                    />
                  </div>

                  <div className="sm:col-span-2 grid grid-cols-1 sm:grid-cols-3 gap-2">
                    <div className="sm:col-span-2">
                      <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Alamat Gudang / Kantor</label>
                      <input
                        className="bento-input"
                        placeholder="Jl. Raya Industri..."
                        value={profileForm.address}
                        onChange={(e) => setProfileForm({ ...profileForm, address: e.target.value })}
                      />
                    </div>
                    <div>
                      <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Kota</label>
                      <input
                        className="bento-input"
                        placeholder="Tangerang / Bekasi"
                        value={profileForm.city}
                        onChange={(e) => setProfileForm({ ...profileForm, city: e.target.value })}
                      />
                    </div>
                  </div>

                  <div>
                    <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">NPWP Supplier</label>
                    <input
                      className="bento-input"
                      placeholder="00.000.000.0-000.000"
                      value={profileForm.npwp}
                      onChange={(e) => setProfileForm({ ...profileForm, npwp: e.target.value })}
                    />
                  </div>
                  <div>
                    <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Status Pajak / PKP</label>
                    <select
                      className="bento-input"
                      value={profileForm.statusPkp}
                      onChange={(e) => setProfileForm({ ...profileForm, statusPkp: e.target.value })}
                    >
                      <option value="PKP">PKP (Faktur Pajak PPN 11%)</option>
                      <option value="Non-PKP">Non-PKP</option>
                    </select>
                  </div>

                  <div className="sm:col-span-2 grid grid-cols-1 sm:grid-cols-3 gap-2">
                    <div>
                      <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Bank Supplier</label>
                      <select
                        className="bento-input"
                        value={profileForm.bankName}
                        onChange={(e) => setProfileForm({ ...profileForm, bankName: e.target.value })}
                      >
                        {SUPPLIER_BANKS.map((b) => (
                          <option key={b} value={b}>
                            {b}
                          </option>
                        ))}
                      </select>
                    </div>
                    <div>
                      <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Nomor Rekening</label>
                      <input
                        className="bento-input"
                        placeholder="Nomor rekening supplier"
                        value={profileForm.bankAcc}
                        onChange={(e) => setProfileForm({ ...profileForm, bankAcc: e.target.value })}
                      />
                    </div>
                    <div>
                      <label className="block text-[10.5px] font-bold text-[#6B7280] mb-1">Atas Nama Rekening</label>
                      <input
                        className="bento-input"
                        placeholder="PT / CV Supplier"
                        value={profileForm.nameAcc}
                        onChange={(e) => setProfileForm({ ...profileForm, nameAcc: e.target.value })}
                      />
                    </div>
                  </div>

                  <div className="sm:col-span-2 flex justify-end">
                    <button type="submit" disabled={savingProfile} className="btn-brand py-1.5 px-4 text-xs">
                      {savingProfile ? "Menyimpan..." : "Simpan Master Supplier"}
                    </button>
                  </div>
                </form>

                {/* Tambah Multi-Kontak PIC */}
                <form
                  onSubmit={handleAddContact}
                  className="p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] space-y-2 text-xs"
                >
                  <div className="font-bold text-[#111827] flex items-center gap-1.5">
                    <UserPlus size={13} className="text-[#8E0E24]" /> Tambah Kontak PIC Tambahan (Sales / Finance / Gudang)
                  </div>
                  <div className="grid grid-cols-1 sm:grid-cols-4 gap-2">
                    <input
                      className="bento-input text-xs"
                      placeholder="Nama Kontak *"
                      value={newContact.name}
                      onChange={(e) => setNewContact({ ...newContact, name: e.target.value })}
                    />
                    <select
                      className="bento-input text-xs"
                      value={newContact.role}
                      onChange={(e) => setNewContact({ ...newContact, role: e.target.value })}
                    >
                      {PIC_ROLES.map((r) => (
                        <option key={r} value={r}>
                          {r}
                        </option>
                      ))}
                    </select>
                    <input
                      className="bento-input text-xs"
                      placeholder="No. WA"
                      value={newContact.phone}
                      onChange={(e) => setNewContact({ ...newContact, phone: e.target.value })}
                    />
                    <div className="flex gap-1.5">
                      <input
                        className="bento-input text-xs flex-1"
                        placeholder="Email"
                        value={newContact.email}
                        onChange={(e) => setNewContact({ ...newContact, email: e.target.value })}
                      />
                      <button type="submit" className="btn-secondary px-3 py-1.5 text-xs shrink-0">
                        + PIC
                      </button>
                    </div>
                  </div>
                </form>
              </div>
            )}
          </div>

          {/* 4 KPI Summary Cards */}
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
            <div className="bento-card p-3">
              <div className="text-[10.5px] font-semibold text-[#6B7280] uppercase">Total PO</div>
              <div className="text-base font-bold num-mono text-[#111827] mt-0.5">{Number(summary.poCount || 0)} PO</div>
              <div className="text-[10.5px] text-[#6B7280]">{Number(summary.receiptCount || 0)} penerimaan</div>
            </div>
            <div className="bento-card p-3">
              <div className="text-[10.5px] font-semibold text-[#6B7280] uppercase">Total Pembelian</div>
              <div className="text-base font-bold num-mono text-[#111827] mt-0.5">
                Rp {Number(summary.totalPembelian || 0).toLocaleString("id-ID")}
              </div>
              <div className="text-[10.5px] text-[#0C844B] num-mono">
                Masuk {Number(summary.totalQtyMasuk || 0).toLocaleString("id-ID")} pcs
              </div>
            </div>
            <div className="bento-card p-3">
              <div className="text-[10.5px] font-semibold text-[#6B7280] uppercase">Sisa Hutang</div>
              <div
                className={`text-base font-bold num-mono mt-0.5 ${
                  Number(summary.sisaHutang || 0) > 0 ? "text-[#8E0E24]" : "text-[#0C844B]"
                }`}
              >
                Rp {Number(summary.sisaHutang || 0).toLocaleString("id-ID")}
              </div>
              <div className="text-[10.5px] text-[#6B7280]">
                Terbayar Rp {Number(summary.totalDibayar || 0).toLocaleString("id-ID")}
              </div>
            </div>
            <div className="bento-card p-3">
              <div className="text-[10.5px] font-semibold text-[#6B7280] uppercase">Total Reject QC</div>
              <div
                className={`text-base font-bold num-mono mt-0.5 ${
                  Number(summary.totalQtyReject || 0) > 0 ? "text-[#8E0E24]" : "text-[#111827]"
                }`}
              >
                {Number(summary.totalQtyReject || 0).toLocaleString("id-ID")} pcs
              </div>
              <div className="text-[10.5px] text-[#6B7280]">Akumulasi retur/cacat</div>
            </div>
          </div>

          {/* 3-Tab Switcher Standar Odoo Purchase */}
          <div className="flex flex-wrap items-center justify-between gap-2 border-b border-[#E5E7EB] pb-2">
            <div className="flex flex-wrap items-center gap-1.5">
              <button
                type="button"
                onClick={() => setTab("PRICELIST")}
                className={`px-3.5 py-1.5 rounded-full text-xs font-semibold cursor-pointer ${
                  tab === "PRICELIST" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"
                }`}
              >
                1. Produk &amp; Pricelist Supplier ({mergedPricelist.length})
              </button>
              <button
                type="button"
                onClick={() => setTab("PO")}
                className={`px-3.5 py-1.5 rounded-full text-xs font-semibold cursor-pointer ${
                  tab === "PO" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"
                }`}
              >
                2. Riwayat PO Supplier ({poHistory.length})
              </button>
              <button
                type="button"
                onClick={() => setTab("HARGA")}
                className={`px-3.5 py-1.5 rounded-full text-xs font-semibold cursor-pointer ${
                  tab === "HARGA" ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"
                }`}
              >
                3. Riwayat Perubahan Harga Beli ({(detail?.priceHistory || []).length})
              </button>
            </div>

            {tab === "HARGA" && skuOptions.length > 0 && (
              <select
                className="bento-input py-1 px-3 text-xs w-auto min-w-[200px]"
                value={skuFilter}
                onChange={(e) => setSkuFilter(e.target.value)}
              >
                <option value="SEMUA">Semua SKU ({skuOptions.length})</option>
                {skuOptions.map(([k, lbl]) => (
                  <option key={k} value={k}>
                    {lbl}
                  </option>
                ))}
              </select>
            )}
          </div>

          {/* TAB 1: PRODUK & PRICELIST SUPPLIER */}
          {tab === "PRICELIST" ? (
            <div className="space-y-3">
              <form
                onSubmit={handleAddPricelistItem}
                className="bento-card p-3.5 space-y-2.5 text-xs bg-[#F8F9FA] dark:bg-[#161B22]"
              >
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="font-bold text-[#111827] dark:text-[#F3F4F6] flex items-center gap-1.5">
                    <Package size={14} className="text-[#8E0E24]" /> Tambah / Perbarui Pricelist SKU &amp; Lead Time Supplier
                  </div>
                  {Array.isArray(products) && products.length > 0 && (
                    <select
                      className="bento-input py-1 px-2.5 text-[11px] w-full sm:w-56"
                      value={newPricelist.productId || ""}
                      onChange={(e) => {
                        const prod = products.find((p) => String(p.id) === String(e.target.value));
                        if (!prod) return;
                        setNewPricelist((prev) => ({
                          ...prev,
                          productId: prod.id,
                          sku: prod.sku || prod.kodeBarang || prod.id,
                          namaBarang: prod.name || prod.nama || prod.sku,
                          hargaBeli: prev.hargaBeli || Number(prod.costPrice || 0) || "",
                        }));
                      }}
                    >
                      <option value="">-- Ambil cepat dari Master SKU --</option>
                      {products.map((p) => (
                        <option key={p.id} value={p.id}>
                          {p.name || p.nama} ({p.sku || p.kodeBarang || p.id})
                        </option>
                      ))}
                    </select>
                  )}
                </div>
                <div className="grid grid-cols-1 sm:grid-cols-6 gap-2">
                  <input
                    className="bento-input text-xs"
                    placeholder="Kode SKU (mis. CUP-16-PP)"
                    value={newPricelist.sku}
                    onChange={(e) => setNewPricelist({ ...newPricelist, sku: e.target.value })}
                  />
                  <input
                    className="bento-input text-xs sm:col-span-2"
                    placeholder="Nama Barang / Bahan *"
                    value={newPricelist.namaBarang}
                    onChange={(e) => setNewPricelist({ ...newPricelist, namaBarang: e.target.value })}
                    required
                  />
                  <input
                    type="number"
                    className="bento-input text-xs num-mono"
                    placeholder="Harga Beli (Rp) *"
                    value={newPricelist.hargaBeli}
                    onChange={(e) => setNewPricelist({ ...newPricelist, hargaBeli: e.target.value })}
                    required
                  />
                  <input
                    type="number"
                    min={1}
                    className="bento-input text-xs num-mono"
                    placeholder="MOQ (pcs)"
                    title="Minimal Order Qty (MOQ pcs)"
                    value={newPricelist.moq}
                    onChange={(e) => setNewPricelist({ ...newPricelist, moq: e.target.value })}
                  />
                  <div className="flex gap-1.5">
                    <input
                      type="number"
                      className="bento-input text-xs w-16 num-mono"
                      placeholder="Hr"
                      title="Lead Time Kirim (Hari)"
                      value={newPricelist.leadTimeHari}
                      onChange={(e) => setNewPricelist({ ...newPricelist, leadTimeHari: e.target.value })}
                    />
                    <button type="submit" className="btn-brand px-3 py-1.5 text-xs shrink-0">
                      + Simpan
                    </button>
                  </div>
                </div>
              </form>

              {mergedPricelist.length === 0 ? (
                <div className="bento-card p-8 text-center text-xs text-[#6B7280]">
                  Belum ada pricelist SKU untuk supplier ini. Tambahkan SKU di atas atau buat PO pertama.
                </div>
              ) : (
                <div className="bento-card overflow-hidden">
                  <div className="overflow-x-auto">
                    <table className="w-full text-left text-xs">
                      <thead>
                        <tr className="border-b border-[#E5E7EB] bg-[#F8F9FA] text-[#6B7280] text-[10.5px] uppercase font-bold">
                          <th className="py-2.5 px-3">Kode SKU</th>
                          <th className="py-2.5 px-3">Nama Produk / Bahan</th>
                          <th className="py-2.5 px-2 text-right">Harga Beli Terakhir</th>
                          <th className="py-2.5 px-2 text-right">MOQ</th>
                          <th className="py-2.5 px-2 text-center">Lead Time</th>
                          <th className="py-2.5 px-3 text-right">Sumber / Update</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-[#E5E7EB]">
                        {mergedPricelist.map((pl, i) => (
                          <tr key={`${pl.sku}-${i}`}>
                            <td className="py-2.5 px-3 font-bold num-mono text-[#8E0E24]">{pl.sku}</td>
                            <td className="py-2.5 px-3 font-semibold text-[#111827]">{pl.namaBarang}</td>
                            <td className="py-2.5 px-2 text-right num-mono font-extrabold text-[#111827]">
                              Rp {Number(pl.hargaBeli || 0).toLocaleString("id-ID")}
                            </td>
                            <td className="py-2.5 px-2 text-right num-mono text-[#4B5563]">
                              {Number(pl.moq || 1000).toLocaleString("id-ID")} pcs
                            </td>
                            <td className="py-2.5 px-2 text-center">
                              <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full bg-[#F3F4F6] text-[#111827] text-[10.5px] font-semibold">
                                <Clock size={11} /> {Number(pl.leadTimeHari || 3)} hari
                              </span>
                            </td>
                            <td className="py-2.5 px-3 text-right">
                              <div className="inline-flex items-center gap-2">
                                <span className="text-[10.5px] text-[#6B7280]">{pl.lastPoDate}</span>
                                {pl.source === "Pricelist Kontrak" && (
                                  <button
                                    type="button"
                                    onClick={() => handleRemovePricelistItem(pl.sku)}
                                    className="text-[#8E0E24] hover:underline text-[10.5px] cursor-pointer"
                                  >
                                    Hapus
                                  </button>
                                )}
                              </div>
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                </div>
              )}
            </div>
          ) : tab === "PO" ? (
            /* TAB 2: RIWAYAT PO SUPPLIER */
            poHistory.length === 0 ? (
              <div className="bento-card p-8 text-center text-xs text-[#6B7280]">
                Belum ada transaksi PO maupun penerimaan barang dari supplier ini.
              </div>
            ) : (
              <div className="space-y-3">
                {poHistory.map((po) => {
                  const matchBadge = MATCHING_BADGES[po.matchingStatus] || MATCHING_BADGES.MENUNGGU_FAKTUR;
                  const sjDoc = po.docs?.suratJalan;
                  const fkDoc = po.docs?.fakturSupplier;
                  const qcDoc = po.docs?.fisikQc;
                  return (
                    <div key={po.id} className="bento-card p-4 space-y-3">
                      <div className="flex flex-wrap items-start justify-between gap-2">
                        <div>
                          <div className="flex flex-wrap items-center gap-2">
                            <span className="num-mono text-sm font-bold text-[#8E0E24]">{po.noPo}</span>
                            <span className="text-xs text-[#6B7280] num-mono">{po.tanggal || "-"}</span>
                            <span
                              className={`px-2 py-0.5 rounded-full text-[10.5px] font-semibold ${
                                po.statusPo === "DITERIMA"
                                  ? "bg-[#ECFDF3] text-[#0C844B]"
                                  : po.statusPo === "PARSIAL"
                                  ? "bg-[#FEF3C7] text-[#B45309]"
                                  : "bg-[#F2F4F7] text-[#4B5563]"
                              }`}
                            >
                              {po.statusPo}
                            </span>
                            <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-semibold ${matchBadge.cls}`}>
                              {matchBadge.label}
                            </span>
                          </div>
                          {po.noFakturSupplier && (
                            <div className="text-[11px] text-[#4B5563] mt-0.5">
                              No. Faktur: <b className="num-mono text-[#111827]">{po.noFakturSupplier}</b>{" "}
                              {po.tanggalFaktur ? `(${po.tanggalFaktur})` : ""}
                            </div>
                          )}
                        </div>

                        <div className="text-right">
                          <div className="num-mono text-sm font-bold text-[#111827]">
                            Rp {Number(po.totalNilai || 0).toLocaleString("id-ID")}
                          </div>
                          <div
                            className={`text-[11px] font-semibold num-mono ${
                              Number(po.sisaHutang || 0) > 0 ? "text-[#8E0E24]" : "text-[#0C844B]"
                            }`}
                          >
                            {Number(po.sisaHutang || 0) > 0
                              ? `Sisa Hutang Rp ${Number(po.sisaHutang).toLocaleString("id-ID")}`
                              : po.statusBayar || "Lunas"}
                          </div>
                        </div>
                      </div>

                      {/* Daftar SKU & Qty Pesan vs Diterima */}
                      <div className="overflow-x-auto border border-[#E5E7EB] rounded-[12px]">
                        <table className="w-full text-left text-[11.5px]">
                          <thead>
                            <tr className="bg-[#F8F9FA] border-b border-[#E5E7EB] text-[#6B7280] text-[10px] uppercase">
                              <th className="py-1.5 px-3">SKU / Barang</th>
                              <th className="py-1.5 px-2 text-right">Pesan</th>
                              <th className="py-1.5 px-2 text-right">Masuk Bagus</th>
                              <th className="py-1.5 px-2 text-right">Reject</th>
                              <th className="py-1.5 px-3 text-right">Harga Beli</th>
                            </tr>
                          </thead>
                          <tbody className="divide-y divide-[#E5E7EB]">
                            {(po.items || []).map((it, i) => (
                              <tr key={`${po.id}-${it.sku || it.productId}-${i}`}>
                                <td className="py-1.5 px-3">
                                  <span className="font-semibold text-[#111827]">{it.nama}</span>
                                  {it.sku && (
                                    <span className="text-[10.5px] text-[#6B7280] ml-1.5 num-mono">({it.sku})</span>
                                  )}
                                </td>
                                <td className="py-1.5 px-2 text-right num-mono">
                                  {Number(it.qtyPesan || 0).toLocaleString("id-ID")}
                                </td>
                                <td className="py-1.5 px-2 text-right num-mono font-bold text-[#0C844B]">
                                  {Number(it.qtyBagus || 0).toLocaleString("id-ID")}
                                </td>
                                <td
                                  className={`py-1.5 px-2 text-right num-mono ${
                                    Number(it.qtyReject || 0) > 0 ? "text-[#8E0E24] font-bold" : "text-[#6B7280]"
                                  }`}
                                >
                                  {Number(it.qtyReject || 0).toLocaleString("id-ID")}
                                </td>
                                <td className="py-1.5 px-3 text-right num-mono">
                                  Rp {Number(it.hargaBeli || 0).toLocaleString("id-ID")}
                                </td>
                              </tr>
                            ))}
                          </tbody>
                        </table>
                      </div>

                      {/* Akses Cepat Foto Surat Jalan / Faktur / Susulkan Faktur */}
                      <div className="flex flex-wrap items-center justify-between gap-2 pt-1">
                        <div className="flex flex-wrap items-center gap-1.5">
                          {sjDoc?.id ? (
                            <button
                              type="button"
                              onClick={() => onPreviewDoc?.({ ...sjDoc, category: "surat_jalan" })}
                              className="inline-flex items-center gap-1 px-2.5 py-1 rounded-[8px] bg-[#ECFDF3] border border-[#BBF7D0] text-[#0C844B] text-[11px] font-semibold cursor-pointer"
                            >
                              <Eye size={12} /> Foto Surat Jalan
                            </button>
                          ) : (
                            <span className="text-[11px] text-[#6B7280] px-2 py-1 rounded-[8px] bg-[#F2F4F7]">
                              Surat Jalan: Belum ada
                            </span>
                          )}

                          {fkDoc?.id ? (
                            <button
                              type="button"
                              onClick={() => onPreviewDoc?.({ ...fkDoc, category: "faktur_supplier" })}
                              className="inline-flex items-center gap-1 px-2.5 py-1 rounded-[8px] bg-[#FDF2F4] border border-[#F5C2C7] text-[#8E0E24] text-[11px] font-semibold cursor-pointer"
                            >
                              <FileText size={12} /> Foto Faktur Supplier
                            </button>
                          ) : (
                            <span className="text-[11px] text-[#6B7280] px-2 py-1 rounded-[8px] bg-[#F2F4F7]">
                              Faktur: Belum ada
                            </span>
                          )}

                          {qcDoc?.id && (
                            <button
                              type="button"
                              onClick={() => onPreviewDoc?.({ ...qcDoc, category: "fisik_qc" })}
                              className="inline-flex items-center gap-1 px-2.5 py-1 rounded-[8px] bg-[#F2F4F7] border border-[#E5E7EB] text-[#111827] text-[11px] font-semibold cursor-pointer"
                            >
                              <Eye size={12} /> Fisik / QC
                            </button>
                          )}
                        </div>

                        <div className="flex items-center gap-1.5">
                          {po.statusPo !== "DITERIMA" && onOpenReceiveForPo && (
                            <button
                              type="button"
                              onClick={() => onOpenReceiveForPo(po)}
                              className="btn-secondary py-1 px-3 text-[11px]"
                            >
                              <Plus size={12} /> Terima Barang
                            </button>
                          )}
                          {po.receiptId &&
                            (!po.noFakturSupplier || !fkDoc?.id || po.matchingStatus === "MENUNGGU_FAKTUR") &&
                            onAttachFaktur && (
                              <button
                                type="button"
                                onClick={() => onAttachFaktur(po.receiptId)}
                                className="btn-brand py-1 px-3 text-[11px]"
                              >
                                <FileText size={12} /> Susulkan Faktur
                              </button>
                            )}
                        </div>
                      </div>
                    </div>
                  );
                })}
              </div>
            )
          ) : (
            /* TAB 3: RIWAYAT PERUBAHAN HARGA BELI */
            filteredPrices.length === 0 ? (
              <div className="bento-card p-8 text-center text-xs text-[#6B7280]">
                Belum ada riwayat perubahan harga pembelian dari supplier ini.
              </div>
            ) : (
              <div className="bento-card overflow-hidden">
                <div className="overflow-x-auto">
                  <table className="w-full text-left text-xs">
                    <thead>
                      <tr className="border-b border-[#E5E7EB] bg-[#F8F9FA] text-[#6B7280] text-[10.5px] uppercase font-bold">
                        <th className="py-2.5 px-3">SKU / Nama</th>
                        <th className="py-2.5 px-2">Tanggal</th>
                        <th className="py-2.5 px-2">No. PO &amp; Faktur</th>
                        <th className="py-2.5 px-2 text-right">Qty Beli</th>
                        <th className="py-2.5 px-2 text-right">Harga Beli</th>
                        <th className="py-2.5 px-2 text-right">HPP Efektif</th>
                        <th className="py-2.5 px-3 text-right">Selisih %</th>
                      </tr>
                    </thead>
                    <tbody className="divide-y divide-[#E5E7EB]">
                      {filteredPrices.map((ev, idx) => {
                        const pct = Number(ev.deltaPct || 0);
                        const hasPrev = ev.prevHargaBeli !== null && ev.prevHargaBeli !== undefined;
                        return (
                          <tr key={`${ev.receiptId}-${ev.sku}-${idx}`}>
                            <td className="py-2.5 px-3">
                              <div className="font-bold text-[#111827]">{ev.nama}</div>
                              <div className="text-[10.5px] text-[#6B7280] num-mono">{ev.sku || ev.productId}</div>
                            </td>
                            <td className="py-2.5 px-2 num-mono text-[#6B7280] whitespace-nowrap">
                              {ev.tanggal || "-"}
                            </td>
                            <td className="py-2.5 px-2">
                              <div className="font-semibold text-[#8E0E24] num-mono">{ev.noPo}</div>
                              <div className="text-[10.5px] text-[#6B7280] num-mono">
                                {ev.noFakturSupplier || "Menunggu faktur"}
                              </div>
                            </td>
                            <td className="py-2.5 px-2 text-right num-mono font-semibold">
                              {Number(ev.qtyBeli || 0).toLocaleString("id-ID")}
                            </td>
                            <td className="py-2.5 px-2 text-right num-mono font-bold text-[#111827]">
                              Rp {Number(ev.hargaBeli || 0).toLocaleString("id-ID")}
                            </td>
                            <td className="py-2.5 px-2 text-right num-mono text-[#4B5563]">
                              Rp {Number(ev.hppEfektif || 0).toLocaleString("id-ID")}
                            </td>
                            <td className="py-2.5 px-3 text-right whitespace-nowrap">
                              {!hasPrev ? (
                                <span className="px-2 py-0.5 rounded-full bg-[#F2F4F7] text-[#4B5563] text-[10.5px] font-semibold">
                                  Harga Awal
                                </span>
                              ) : pct > 0 ? (
                                <span className="inline-flex items-center gap-0.5 px-2 py-0.5 rounded-full bg-[#FDF2F4] text-[#8E0E24] text-[10.5px] font-bold num-mono">
                                  <TrendingUp size={11} /> +{pct}%
                                </span>
                              ) : pct < 0 ? (
                                <span className="inline-flex items-center gap-0.5 px-2 py-0.5 rounded-full bg-[#ECFDF3] text-[#0C844B] text-[10.5px] font-bold num-mono">
                                  <TrendingDown size={11} /> {pct}%
                                </span>
                              ) : (
                                <span className="inline-flex items-center gap-0.5 px-2 py-0.5 rounded-full bg-[#F2F4F7] text-[#4B5563] text-[10.5px] font-semibold num-mono">
                                  <CheckCircle2 size={11} /> 0%
                                </span>
                              )}
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              </div>
            )
          )}
        </div>
      )}
    </SlideOverDrawer>
  );
}
