import { useState, useEffect, useMemo } from "react";
import {
  Search,
  Plus,
  Send,
  Printer,
  CheckCircle2,
  Clock,
  Trash2,
  Download,
  Package,
  X,
  Eye,
  Factory,
  Truck,
  MapPin
} from "lucide-react";
import { fetchStoreApi, openAuthenticatedPdf } from "../../utils/api";
import { exportToExcel } from "../../utils/excelExport";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import SearchInput from "../shared/SearchInput";
import CategoryDonutChart from "../shared/CategoryDonutChart";
import DateRangePopover from "../shared/DateRangePopover";
import { BankLogoBadge, EkspedisiLogoBadge } from "../shared/BrandBadges";
import PeriodFilterBar from "../shared/PeriodFilterBar";
import IndoDateInput from "../shared/IndoDateInput";
import { getPeriodLabel, isTodayDate, matchPeriodDate } from "../../utils/periodFilter";

const ORDER_STAGE_TABS = [
  "Semua",
  "Menunggu Produksi",
  "Sedang Produksi",
  "Siap Kirim",
  "Dikirim",
  "Selesai (Diterima Customer)"
];

const COURIER_COMPARE_MATRIX = [
  { name: "JNE Trucking (JTR)", mode: "darat", divisor: 4000, ratePerKg: 3500, minKg: 10, eta: "2–4 hari kerja" },
  { name: "J&T Cargo", mode: "darat", divisor: 4000, ratePerKg: 3200, minKg: 10, eta: "2–3 hari kerja" },
  { name: "Indah Logistik Cargo", mode: "darat", divisor: 4000, ratePerKg: 2800, minKg: 10, eta: "3–5 hari kerja" },
  { name: "Sentral Cargo", mode: "laut", divisor: 6000, ratePerKg: 2600, minKg: 10, eta: "3–6 hari kerja" },
  { name: "Lalamove", mode: "darat", divisor: 4000, ratePerKg: 4200, minKg: 15, eta: "Same-day (Jabodetabek)" },
  { name: "Deliveree", mode: "darat", divisor: 4000, ratePerKg: 3900, minKg: 20, eta: "Same-day / H+1" },
  { name: "Armada Internal", mode: "darat", divisor: 4000, ratePerKg: 2000, minKg: 15, eta: "Jadwal Kirim Pabrik (1–2 hari)" },
];

function computeOrderLifecycle(inv, workOrders = [], suratJalans = []) {
  const invKey = String(inv?.nomorInvoice || inv?.id || "").toLowerCase();
  const invId = String(inv?.id || "").toLowerCase();
  const wo = (workOrders || []).find((w) => {
    const wid = String(w.invoiceId || w.nomorInvoice || "").toLowerCase();
    return wid && (wid === invKey || wid === invId);
  });
  const sj = (suratJalans || []).find((s) => {
    const sid = String(s.invoiceId || s.nomorInvoice || "").toLowerCase();
    return sid && (sid === invKey || sid === invId);
  });

  const itemsArr = Array.isArray(inv?.items) ? inv.items : [];
  const isAllBypass =
    itemsArr.length > 0 &&
    itemsArr.every((it) => it.bypassProduksi || it.printSablon === "Polos" || it.itemType === "TUTUP");
  const stPesanan = String(inv?.statusPesanan || inv?.status || "").toLowerCase();
  const sjStatus = String(sj?.status || "").toLowerCase();
  const woStatus = String(wo?.status || "").toLowerCase();
  const qtyPlan = Number(wo?.qtyRencana || wo?.qty || 0);
  const qtyDone = Number(wo?.qtyJadi || wo?.qtySelesai || 0);
  const prodPct = qtyPlan > 0 ? Math.min(100, Math.round((qtyDone / qtyPlan) * 100)) : woStatus.includes("proses") ? 50 : 0;

  let stage = "Menunggu Produksi";
  let stageStep = 2; // 1..6
  let badgeText = "Menunggu Produksi";

  if (
    sjStatus.includes("selesai") ||
    sjStatus.includes("diterima") ||
    sjStatus.includes("pod") ||
    sj?.podPhotoUrl ||
    stPesanan.includes("selesai") ||
    stPesanan.includes("diterima")
  ) {
    stage = "Selesai (Diterima Customer)";
    stageStep = 6;
    const tglPod = String(sj?.podDate || sj?.deliveredAt || sj?.updatedAt || "").slice(0, 10);
    badgeText = tglPod ? `Selesai · Diterima ${tglPod}` : "Selesai · POD";
  } else if (sj || stPesanan.includes("dikirim") || stPesanan.includes("sent")) {
    stage = "Dikirim";
    stageStep = 5;
    const exp = sj?.ekspedisi || sj?.namaKurir || inv?.ekspedisi || "Ekspedisi";
    badgeText = `Dikirim · ${exp}`;
  } else if (
    stPesanan.includes("siap") ||
    woStatus.includes("selesai") ||
    woStatus.includes("qc") ||
    isAllBypass
  ) {
    stage = "Siap Kirim";
    stageStep = 4;
    badgeText = isAllBypass ? "Siap Kirim · Polos" : "Siap Kirim · QC Lulus";
  } else if (woStatus.includes("proses") || woStatus.includes("produksi") || stPesanan.includes("proses") || stPesanan.includes("produksi")) {
    stage = "Sedang Produksi";
    stageStep = 3;
    badgeText = `Sedang Produksi · ${prodPct}%`;
  }

  return {
    stage,
    stageStep,
    badgeText,
    prodPct,
    isAllBypass,
    wo,
    sj,
    machine: wo?.mesin || wo?.machine || "Mesin Rotary #1",
    ekspedisi: sj?.ekspedisi || sj?.namaKurir || inv?.ekspedisi || "",
    noResi: sj?.noResi || sj?.resi || "",
    noSj: sj?.nomorSuratJalan || sj?.id || "",
    podPhotoUrl: sj?.podPhotoUrl || sj?.buktiPodUrl || "",
  };
}

function recommendFleet(kubikasiM3, beratFisikKg) {
  if (kubikasiM3 <= 3 && beratFisikKg <= 800) return { armada: "Blindvan / L300", kapasitas: "≤ 3 m³ · ≤ 800 kg" };
  if (kubikasiM3 <= 9 && beratFisikKg <= 2200) return { armada: "Engkel CDE", kapasitas: "≤ 9 m³ · ≤ 2.200 kg" };
  if (kubikasiM3 <= 16 && beratFisikKg <= 4500) return { armada: "Double CDD", kapasitas: "≤ 16 m³ · ≤ 4.500 kg" };
  return { armada: "Kontainer 20ft / Fuso", kapasitas: "≤ 28 m³ · > 4.500 kg" };
}

function computeShippingComparison(inv, productsList = []) {
  const itemsArr = Array.isArray(inv?.items) ? inv.items : [];
  let totalPcs = 0;
  let totalDus = 0;
  let totalSlop = 0;
  let beratFisik = 0;
  let totalVolCm3 = 0;
  const missingDimSkus = [];
  const biteshipItems = [];

  for (const it of itemsArr) {
    const qty = Math.max(0, Number(it.quantity || it.qty) || 0);
    if (qty <= 0) continue;
    totalPcs += qty;
    const key = String(it.productId || it.sku || it.kode || it.name || "").trim().toLowerCase();
    const matched = (productsList || []).find(
      (p) =>
        (it.productId && p.id === it.productId) ||
        (key && (String(p.sku || "").trim().toLowerCase() === key || String(p.name || "").trim().toLowerCase() === key))
    );
    const isiDus = Math.max(1, Number(matched?.isiPerDus || it.isiPerDus || 1000));
    const isiSlop = Math.max(1, Number(matched?.isiPerSlop || 50));
    const pCm = Number(matched?.panjangCm || matched?.lengthCm || 0);
    const lCm = Number(matched?.lebarCm || matched?.widthCm || 0);
    const tCm = Number(matched?.tinggiCm || matched?.heightCm || 0);
    const hasDim = pCm > 0 && lCm > 0 && tCm > 0;
    if (!hasDim) missingDimSkus.push(it.name || it.sku || "SKU");

    const effP = hasDim ? pCm : 52;
    const effL = hasDim ? lCm : 42;
    const effT = hasDim ? tCm : 40;
    const gramasi = Number(matched?.gramasiPcs || 0);
    const kosongKg = Number(matched?.beratKosongDusKg ?? 0.6);
    const beratPerDus =
      Number(matched?.beratDusKg || 0) > 0
        ? Number(matched.beratDusKg)
        : gramasi > 0
          ? Number(((gramasi * isiDus) / 1000 + kosongKg).toFixed(2))
          : 8.0;

    const dusItem = Math.max(1, Math.ceil(qty / isiDus));
    totalDus += dusItem;
    totalSlop += Math.ceil(qty / isiSlop);
    beratFisik += beratPerDus * dusItem;
    totalVolCm3 += effP * effL * effT * dusItem;

    biteshipItems.push({
      name: `${String(it.name || "Cup Kemasan").slice(0, 50)} (${dusItem} dus)`,
      value: Math.max(1000, Math.round(Number(it.subtotal || it.price * qty || 100000))),
      quantity: dusItem,
      weight: Math.max(100, Math.round(beratPerDus * 1000)),
      length: Math.max(1, Math.round(effP)),
      width: Math.max(1, Math.round(effL)),
      height: Math.max(1, Math.round(effT)),
    });
  }

  if (totalDus === 0) {
    totalPcs = 1000;
    totalDus = 1;
    totalSlop = 20;
    beratFisik = 8.0;
    totalVolCm3 = 52 * 42 * 40;
  }

  const beratFisikFixed = Number(beratFisik.toFixed(1));
  const kubikasiM3 = Number((totalVolCm3 / 1_000_000).toFixed(3));
  const volDaratKg = Number((totalVolCm3 / 4000).toFixed(1));
  const volLautKg = Number((totalVolCm3 / 6000).toFixed(1));
  const fleet = recommendFleet(kubikasiM3, beratFisikFixed);

  const rows = COURIER_COMPARE_MATRIX.map((c) => {
    const volKg = c.divisor === 6000 ? volLautKg : volDaratKg;
    const billedKg = Math.max(c.minKg, Math.ceil(Math.max(beratFisikFixed, volKg)));
    const estimasiOngkir = Math.round(billedKg * c.ratePerKg);
    return {
      ...c,
      billedKg,
      estimasiOngkir,
    };
  }).sort((a, b) => a.estimasiOngkir - b.estimasiOngkir);

  return {
    totalPcs,
    totalDus,
    totalSlop,
    beratFisik: beratFisikFixed,
    kubikasiM3,
    volDaratKg,
    volLautKg,
    missingDimSkus: [...new Set(missingDimSkus)],
    fleet,
    biteshipItems,
    rows,
  };
}

const STEPPER_STAGES = ["Draft", "ACC", "DP", "Produksi", "Siap Kirim", "Dikirim", "Lunas"];

function getStageIndex(inv) {
  const st = String(inv?.statusPesanan || inv?.status || "").toLowerCase();
  if (st.includes("lunas") || st === "paid" || Number(inv?.sisaTagihan ?? inv?.remainingAmount ?? 1) <= 0) return 6;
  if (st.includes("dikirim") || st.includes("sent")) return 5;
  if (st.includes("siap")) return 4;
  if (st.includes("proses") || st.includes("produksi")) return 3;
  if (st.includes("partial") || Number(inv?.dpAmount || 0) > 0) return 2;
  if (st.includes("disetujui") || st.includes("approved") || st === "unpaid") return 1;
  return 0;
}

export default function AdminOrdersTab({
  userRole = "Owner",
  refreshKey = 0,
  initialSubTab = "INVOICE",
  standaloneMode = false
}) {
  const [subTab, setSubTab] = useState(initialSubTab); // INVOICE | QUOTATIONS | AGING
  useEffect(() => {
    if (initialSubTab) setSubTab(initialSubTab);
  }, [initialSubTab]);
  const [search, setSearch] = useState("");
  const [filterStatus, setFilterStatus] = useState("Semua");
  const [filterPiutang, setFilterPiutang] = useState("Semua"); // Semua | Ada Piutang | Lunas
  const [dateRange, setDateRange] = useState({ startDate: "", endDate: "", preset: "all" });
  const [orderViewTab, setOrderViewTab] = useState("AKTIF"); // AKTIF | RIWAYAT
  const [riwayatPeriod, setRiwayatPeriod] = useState("today");
  const [riwayatCustom, setRiwayatCustom] = useState({ start: "", end: "" });
  const [selectedInvId, setSelectedInvId] = useState(null);
  const [invoices, setInvoices] = useState([]);
  const [products, setProducts] = useState([]);
  const [workOrders, setWorkOrders] = useState([]);
  const [suratJalans, setSuratJalans] = useState([]);
  const [quotations, setQuotations] = useState([]);
  const [customers, setCustomers] = useState([]);
  const [bankAccounts, setBankAccounts] = useState([]);
  const [paymentSummary, setPaymentSummary] = useState(null);
  const [savingCourier, setSavingCourier] = useState("");
  const [destPostal, setDestPostal] = useState("");
  const [liveRates, setLiveRates] = useState([]);
  const [liveRatesLoading, setLiveRatesLoading] = useState(false);
  const [liveRatesErr, setLiveRatesErr] = useState("");
  const [isQuoteModalOpen, setIsQuoteModalOpen] = useState(false);
  const [quoteForm, setQuoteForm] = useState({ customerName: "", customerPhone: "", sku: "", namaProduk: "Cup PP 16oz Sablon Custom", qty: 5000, hargaSatuan: 700, hppPerPcs: 480, diskonNominal: 0, minMarginPct: 15, catatan: "" });
  const [reviseTarget, setReviseTarget] = useState(null);
  const [reviseForm, setReviseForm] = useState({ hargaSatuan: 700, qty: 5000, diskonNominal: 0, catatan: "" });
  const [loading, setLoading] = useState(true);
  const [detailInv, setDetailInv] = useState(null);
  const [woBanner, setWoBanner] = useState("");
  const [payAction, setPayAction] = useState(null); // null | "BAYAR" | "REFUND" | "RETUR" | "BATAL"
  const [payForm, setPayForm] = useState({
    nominal: "",
    tanggal: new Date().toISOString().slice(0, 10),
    rekening: "1102 Bank BCA",
    otorisasiOwner: false,
    alasanOtorisasi: "",
    catatan: "",
    buktiTransferUrl: "",
    buktiTransferName: ""
  });
  const [actionMsg, setActionMsg] = useState("");

  const loadData = async () => {
    setLoading(true);
    try {
      const [iRes, cRes, qRes, bRes, wRes, sjRes, pRes] = await Promise.all([
        fetchStoreApi("/invoices"),
        fetchStoreApi("/customers"),
        fetchStoreApi("/quotations"),
        fetchStoreApi("/app-settings/bank_accounts"),
        fetchStoreApi("/work-orders").catch(() => ({ success: false })),
        fetchStoreApi("/surat-jalan").catch(() => ({ success: false })),
        fetchStoreApi("/products").catch(() => ({ success: false }))
      ]);
      if (iRes?.success) setInvoices(iRes.data || []);
      if (cRes?.success) setCustomers(cRes.data || []);
      if (qRes?.success) setQuotations(qRes.data || []);
      if (wRes?.success) setWorkOrders(wRes.data || []);
      if (sjRes?.success) setSuratJalans(sjRes.data || []);
      if (pRes?.success) setProducts(pRes.data || []);
      if (bRes?.success) {
        const list = Array.isArray(bRes.data) ? bRes.data : [];
        setBankAccounts(list);
        try {
          localStorage.setItem("indopack_bank_accounts", JSON.stringify(list));
          const pri = list.find((b) => b?.isPrimary) || list[0];
          if (pri) localStorage.setItem("indopack_primary_bank", JSON.stringify(pri));
          else localStorage.removeItem("indopack_primary_bank");
        } catch {}
      }
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    loadData();
  }, [refreshKey]);

  useEffect(() => {
    if (!detailInv?.id) {
      setPaymentSummary(null);
      return;
    }
    let active = true;
    fetchStoreApi(`/invoices/${encodeURIComponent(detailInv.id)}/pembayaran-atomik`).then((res) => {
      if (active && res?.success) setPaymentSummary(res.data || null);
    }).catch(() => {});
    return () => { active = false; };
  }, [detailInv?.id]);

  const handleDelete = async (id) => {
    if (!window.confirm("Hapus invoice ini dari database?")) return;
    await fetchStoreApi(`/invoices/${id}`, { method: "DELETE" });
    loadData();
  };

  const handleCreateWoFromInvoice = async (inv) => {
    const items = Array.isArray(inv.items) ? inv.items : [];
    const qtyRencana = items.reduce((s, it) => s + (Number(it.quantity || it.qty) || 0), 0) || 1000;
    const firstItem = items[0]?.name || "Cup PP 16oz Sablon";
    const namaBahan = firstItem.replace(/sablon.*/i, "Polos").trim() || "Cup Polos";
    const res = await fetchStoreApi("/work-orders", {
      method: "POST",
      body: JSON.stringify({
        invoiceId: inv.nomorInvoice || inv.id,
        namaBahan,
        skuBahan: items[0]?.skuBahan || "",
        namaHasil: firstItem,
        skuHasil: items[0]?.sku || "",
        qtyRencana,
        biayaTinta: Math.round(qtyRencana * 40),
        jasaSablon: Math.round(qtyRencana * 35)
      })
    });
    if (res?.success) {
      setWoBanner(`Work Order ${res.data?.id || ""} otomatis dibuat untuk ${inv.nomorInvoice || inv.id} (${qtyRencana.toLocaleString("id-ID")} pcs).`);
    } else {
      setWoBanner(res?.error || "Gagal membuat Work Order dari invoice ini.");
    }
  };

  const handleExportExcel = () => {
    const periodTag = dateRange.startDate && dateRange.endDate
      ? `${dateRange.startDate}_sd_${dateRange.endDate}`
      : new Date().toISOString().slice(0, 10);
    exportToExcel(`riwayat-pesanan-indopack-${periodTag}.xlsx`, [
      {
        name: "Riwayat Pesanan",
        rows: filtered.map((inv) => {
          const lc = computeOrderLifecycle(inv, workOrders, suratJalans);
          return {
            "No Invoice": inv.nomorInvoice || inv.id,
            Tanggal: String(inv.tanggal || inv.createdAt || "-").slice(0, 10),
            Pelanggan: inv.customerName || inv.customer?.name || "-",
            Brand: inv.customerBusiness || "-",
            "Item Utama": inv.items?.[0]?.name || "-",
            "Tahap Pesanan": lc.badgeText,
            Ekspedisi: lc.ekspedisi || "-",
            "No Resi": lc.noResi || "-",
            "Total Tagihan": Number(inv.totalAmount || inv.grandTotal || 0),
            "DP / Terbayar": Number(inv.dpAmount || inv.jumlahBayar || 0),
            "Sisa Piutang": Number(inv.sisaTagihan || 0),
            "Status Bayar": Number(inv.sisaTagihan ?? 1) <= 0 ? "Lunas" : "Ada Piutang"
          };
        })
      }
    ]);
  };

  const handleSelectCourierForInvoice = async (inv, courierRow) => {
    setSavingCourier(courierRow.name);
    try {
      const res = await fetchStoreApi(`/invoices/${encodeURIComponent(inv.id)}`, {
        method: "PUT",
        body: JSON.stringify({
          ekspedisi: courierRow.name,
          estimasiOngkir: courierRow.estimasiOngkir,
          beratTertagihKg: courierRow.billedKg,
        }),
      });
      if (res?.success) {
        setDetailInv((prev) => (prev ? { ...prev, ekspedisi: courierRow.name, estimasiOngkir: courierRow.estimasiOngkir } : prev));
        setWoBanner(`Ekspedisi ${courierRow.name} (Est. Rp ${courierRow.estimasiOngkir.toLocaleString("id-ID")}) dipilih untuk ${inv.nomorInvoice || inv.id}.`);
        loadData();
      }
    } finally {
      setSavingCourier("");
    }
  };

  const periodInvoices = useMemo(() => {
    return invoices.filter((inv) => {
      const tgl = String(inv.tanggal || inv.createdAt || "").slice(0, 10);
      if (dateRange.startDate && tgl && tgl < dateRange.startDate) return false;
      if (dateRange.endDate && tgl && tgl > dateRange.endDate) return false;
      return true;
    });
  }, [invoices, dateRange]);

  const periodSummary = useMemo(() => {
    let totalOmzet = 0;
    let produksiCount = 0;
    let kirimCount = 0;
    let selesaiCount = 0;
    let selesaiOmzet = 0;
    let totalPiutang = 0;
    let piutangCount = 0;
    for (const inv of periodInvoices) {
      const tot = Number(inv.totalAmount || inv.grandTotal || 0);
      const sisa = Math.max(0, Number(inv.sisaTagihan ?? (tot - Number(inv.dpAmount || 0))));
      const lc = computeOrderLifecycle(inv, workOrders, suratJalans);
      totalOmzet += tot;
      if (lc.stage === "Menunggu Produksi" || lc.stage === "Sedang Produksi") produksiCount += 1;
      else if (lc.stage === "Siap Kirim" || lc.stage === "Dikirim") kirimCount += 1;
      else if (lc.stage === "Selesai (Diterima Customer)") {
        selesaiCount += 1;
        selesaiOmzet += tot;
      }
      if (sisa > 0 && String(inv.statusPesanan || "").toLowerCase() !== "batal") {
        totalPiutang += sisa;
        piutangCount += 1;
      }
    }
    return {
      totalCount: periodInvoices.length,
      totalOmzet,
      produksiCount,
      kirimCount,
      selesaiCount,
      selesaiOmzet,
      totalPiutang,
      piutangCount,
    };
  }, [periodInvoices, workOrders, suratJalans]);

  const isOrderCompleted = (inv, lc) => {
    const stPesanan = String(inv?.statusPesanan || "").trim().toLowerCase();
    const st = String(inv?.status || "").trim().toLowerCase();
    return lc?.stage === "Selesai (Diterima Customer)" || stPesanan === "batal" || st === "cancelled" || st === "void";
  };
  const orderDoneDate = (inv) => inv?.completedAt || inv?.selesaiTanggal || inv?.updatedAt || inv?.tanggal || inv?.createdAt;

  const { aktifOrdersCount, riwayatOrdersCount } = useMemo(() => {
    let aktif = 0;
    let riwayat = 0;
    for (const inv of periodInvoices) {
      const lc = computeOrderLifecycle(inv, workOrders, suratJalans);
      const completed = isOrderCompleted(inv, lc);
      const doneDate = orderDoneDate(inv);
      if (!completed || isTodayDate(doneDate)) aktif += 1;
      if (completed && matchPeriodDate(doneDate, riwayatPeriod, riwayatCustom.start, riwayatCustom.end)) riwayat += 1;
    }
    return { aktifOrdersCount: aktif, riwayatOrdersCount: riwayat };
  }, [periodInvoices, workOrders, suratJalans, riwayatPeriod, riwayatCustom]);

  const filtered = periodInvoices.filter((inv) => {
    const tot = Number(inv.totalAmount || inv.grandTotal || 0);
    const sisa = Math.max(0, Number(inv.sisaTagihan ?? (tot - Number(inv.dpAmount || 0))));
    const isPaid = inv.status === "paid" || inv.status === "lunas" || sisa <= 0;
    const lc = computeOrderLifecycle(inv, workOrders, suratJalans);
    const completed = isOrderCompleted(inv, lc);
    const doneDate = orderDoneDate(inv);

    if (orderViewTab === "AKTIF") {
      if (completed && !isTodayDate(doneDate)) return false;
    } else {
      if (!completed) return false;
      if (!matchPeriodDate(doneDate, riwayatPeriod, riwayatCustom.start, riwayatCustom.end)) return false;
    }

    if (filterStatus !== "Semua" && lc.stage !== filterStatus) return false;
    if (filterPiutang === "Ada Piutang" && isPaid) return false;
    if (filterPiutang === "Lunas" && !isPaid) return false;
    if (!search.trim()) return true;
    const q = search.toLowerCase();
    return (
      (inv.nomorInvoice || inv.id || "").toLowerCase().includes(q) ||
      (inv.customerName || inv.customer?.name || "").toLowerCase().includes(q) ||
      (inv.customerBusiness || "").toLowerCase().includes(q)
    );
  });
  const activeInspectedInv = filtered.find((inv) => inv.id === selectedInvId) || filtered[0] || null;
  const riwayatOmzetTotal = useMemo(
    () => filtered.reduce((s, inv) => s + Number(inv.totalAmount || inv.grandTotal || 0), 0),
    [filtered]
  );

  return (
    <div className="space-y-4">
      {!standaloneMode && (
        <div className="inline-flex flex-wrap items-center gap-1.5 bg-white p-1.5 rounded-full border border-[#E5E7EB]">
          {[
            { id: "INVOICE", label: `Invoice & Pembayaran (${invoices.length})` },
            { id: "QUOTATIONS", label: `Penawaran & Prospek B2B (${quotations.length})` },
            { id: "AGING", label: "Umur Piutang (Aging)" }
          ].map((t) => (
            <button
              key={t.id}
              type="button"
              onClick={() => setSubTab(t.id)}
              className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer whitespace-nowrap ${
                subTab === t.id ? "bg-[#8E0E24] text-white" : "text-[#6B7280] hover:text-[#111827]"
              }`}
            >
              {t.label}
            </button>
          ))}
        </div>
      )}

      {subTab === "INVOICE" && (
      <>
      {/* 5 Kartu Summary Dinamis Per Periode */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-3">
        <div className="bento-card p-4">
          <div className="text-[11px] font-semibold text-[#6B7280]">Total Pesanan &amp; Omzet</div>
          <div className="text-base font-extrabold text-[#111827] tabular-nums mt-1">
            Rp {periodSummary.totalOmzet.toLocaleString("id-ID")}
          </div>
          <div className="text-[11px] text-[#6B7280] mt-0.5 tabular-nums">{periodSummary.totalCount} invoice</div>
        </div>
        <div className="bento-card p-4">
          <div className="text-[11px] font-semibold text-[#6B7280]">Menunggu &amp; Sedang Produksi</div>
          <div className="text-base font-extrabold text-[#1D4ED8] tabular-nums mt-1">
            {periodSummary.produksiCount} order
          </div>
          <div className="text-[11px] text-[#6B7280] mt-0.5">Antrean &amp; mesin rotary</div>
        </div>
        <div className="bento-card p-4">
          <div className="text-[11px] font-semibold text-[#6B7280]">Siap Kirim &amp; Dikirim</div>
          <div className="text-base font-extrabold text-[#B45309] tabular-nums mt-1">
            {periodSummary.kirimCount} order
          </div>
          <div className="text-[11px] text-[#6B7280] mt-0.5">QC lulus / dalam ekspedisi</div>
        </div>
        <div className="bento-card p-4">
          <div className="text-[11px] font-semibold text-[#6B7280]">Selesai (Diterima / POD)</div>
          <div className="text-base font-extrabold text-[#0C844B] tabular-nums mt-1">
            {periodSummary.selesaiCount} order
          </div>
          <div className="text-[11px] text-[#6B7280] mt-0.5 tabular-nums">
            Rp {periodSummary.selesaiOmzet.toLocaleString("id-ID")}
          </div>
        </div>
        <div className="bento-card p-4">
          <div className="text-[11px] font-semibold text-[#6B7280]">Total Sisa Piutang Periode</div>
          <div className="text-base font-extrabold text-[#8E0E24] tabular-nums mt-1">
            Rp {periodSummary.totalPiutang.toLocaleString("id-ID")}
          </div>
          <div className="text-[11px] text-[#6B7280] mt-0.5 tabular-nums">
            {periodSummary.piutangCount} invoice belum lunas
          </div>
        </div>
      </div>

      {/* Filter Periode Kalender + Tab Aktif vs Riwayat Selesai + Pill Piutang + Ekspor */}
      <div className="bento-card p-4 space-y-3">
        <div className="flex flex-wrap items-center justify-between gap-2 pb-2 border-b border-[#E5E7EB]">
          <div className="inline-flex items-center gap-1.5 bg-[#F5F6F8] dark:bg-[#111827] p-1 rounded-full border border-[#E5E7EB] dark:border-[#374151]">
            <button
              type="button"
              onClick={() => setOrderViewTab("AKTIF")}
              className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer whitespace-nowrap ${
                orderViewTab === "AKTIF"
                  ? "bg-[#8E0E24] text-white"
                  : "text-[#6B7280] dark:text-[#D1D5DB] hover:text-[#111827]"
              }`}
            >
              Aktif / Berjalan ({aktifOrdersCount})
            </button>
            <button
              type="button"
              onClick={() => setOrderViewTab("RIWAYAT")}
              className={`px-3.5 py-1.5 rounded-full text-xs font-bold cursor-pointer whitespace-nowrap ${
                orderViewTab === "RIWAYAT"
                  ? "bg-[#8E0E24] text-white"
                  : "text-[#6B7280] dark:text-[#D1D5DB] hover:text-[#111827]"
              }`}
            >
              Riwayat Selesai ({riwayatOrdersCount})
            </button>
          </div>
          {orderViewTab === "RIWAYAT" && (
            <span className="px-3 py-1 rounded-full bg-[#ECFDF3] dark:bg-[#064E3B]/40 text-[#0C844B] dark:text-[#6EE7B7] border border-[#BBF7D0] dark:border-[#0C844B]/40 text-xs font-bold tabular-nums">
              Selesai {getPeriodLabel(riwayatPeriod, riwayatCustom.start, riwayatCustom.end)}: {filtered.length} Pesanan · Rp {riwayatOmzetTotal.toLocaleString("id-ID")}
            </span>
          )}
        </div>
        {orderViewTab === "RIWAYAT" && (
          <div className="p-2.5 rounded-[12px] bg-[#F5F6F8] dark:bg-[#111827] border border-[#E5E7EB] dark:border-[#374151]">
            <PeriodFilterBar
              period={riwayatPeriod}
              onPeriodChange={setRiwayatPeriod}
              customStart={riwayatCustom.start}
              customEnd={riwayatCustom.end}
              onCustomChange={setRiwayatCustom}
            />
          </div>
        )}
        <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-3">
          <div className="flex items-center gap-2 flex-wrap">
            <DateRangePopover
              startDate={dateRange.startDate}
              endDate={dateRange.endDate}
              onChange={(next) => setDateRange(next)}
            />
            <div className="inline-flex items-center gap-1 bg-[#F5F6F8] p-1 rounded-full border border-[#E5E7EB]">
              {["Semua", "Ada Piutang", "Lunas"].map((p) => (
                <button
                  key={p}
                  type="button"
                  onClick={() => setFilterPiutang(p)}
                  className={`px-2.5 py-1 rounded-full text-[11px] font-bold cursor-pointer whitespace-nowrap ${
                    filterPiutang === p
                      ? p === "Ada Piutang"
                        ? "bg-[#FEF3C7] text-[#B45309]"
                        : p === "Lunas"
                          ? "bg-[#ECFDF3] text-[#0C844B]"
                          : "bg-white text-[#111827] shadow-xs"
                      : "text-[#6B7280] hover:text-[#111827]"
                  }`}
                >
                  {p}
                </button>
              ))}
            </div>
          </div>
          <div className="flex items-center gap-2 flex-wrap w-full lg:w-auto">
            <SearchInput
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Cari No. INV / Klien..."
              className="w-full sm:w-60"
            />
            <button type="button" onClick={handleExportExcel} className="btn-secondary text-xs text-[#111827] dark:text-[#F3F4F6]">
              <Download className="w-4 h-4 shrink-0" /> Ekspor Riwayat (.xlsx)
            </button>
          </div>
        </div>

        <div className="flex items-center gap-1.5 flex-wrap pt-2 border-t border-[#E5E7EB]">
          {ORDER_STAGE_TABS.map((st) => (
            <button
              key={st}
              type="button"
              onClick={() => setFilterStatus(st)}
              className={`px-3 py-1 rounded-full text-xs font-semibold transition-colors cursor-pointer whitespace-nowrap ${
                filterStatus === st
                  ? "bg-[#8E0E24] text-white"
                  : "bg-white border border-[#E5E7EB] text-[#4B5563] hover:bg-[#F2F4F7]"
              }`}
            >
              {st}
            </button>
          ))}
          {(filterStatus !== "Semua" || filterPiutang !== "Semua" || search.trim() !== "" || dateRange.startDate || dateRange.endDate) && (
            <button
              type="button"
              onClick={() => {
                setFilterStatus("Semua");
                setFilterPiutang("Semua");
                setSearch("");
                setDateRange({ startDate: "", endDate: "", preset: "all" });
              }}
              className="px-2.5 py-1 text-xs font-semibold text-[#8E0E24] hover:underline cursor-pointer whitespace-nowrap"
            >
              Reset Filter
            </button>
          )}
        </div>
      </div>

      {woBanner && (
        <div className="p-3 rounded-[12px] bg-[#ECFDF3] border border-[#BBF7D0] text-[#0C844B] text-xs font-bold flex items-center justify-between gap-2">
          <span>{woBanner}</span>
          <button type="button" onClick={() => setWoBanner("")} className="cursor-pointer"><X size={14} /></button>
        </div>
      )}

      {/* 12-Column Split Workspace (Stitch Penjualan: 8-Col Invoice Table + 4-Col Invoice Detail Inspector) */}
      <div className="grid grid-cols-1 xl:grid-cols-12 gap-4 items-start">
        <section className="xl:col-span-8 bento-card overflow-hidden">
          <header className="flex items-center justify-between gap-2 border-b border-[#E5E7EB] px-5 py-3.5">
            <div className="flex items-center gap-2">
              <h2 className="text-[15px] font-bold text-[#111827] whitespace-nowrap">
                {orderViewTab === "AKTIF" ? "Daftar Invoice Aktif" : "Riwayat Pesanan Selesai"}
              </h2>
              <span className="rounded-full bg-[#F2F4F7] px-2 py-0.5 text-[11px] font-semibold tabular-nums text-[#4B5563]">
                {filtered.length} transaksi
              </span>
            </div>
            <span className="text-[11px] text-[#6B7280] hidden sm:inline">Klik baris untuk inspeksi di kanan</span>
          </header>
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b border-[#E5E7EB] bg-[#F5F6F8] text-[#6B7280] uppercase text-[11px] font-semibold">
                  <th className="py-2.5 px-4">No. Invoice</th>
                  <th className="py-2.5 px-3">Customer &amp; Produk</th>
                  <th className="py-2.5 px-3 text-right">Total &amp; Sisa</th>
                  <th className="py-2.5 px-3 text-center">Status</th>
                  <th className="py-2.5 px-4 text-right">Aksi</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#E5E7EB]">
                {loading ? (
                  <tr><td colSpan={5} className="py-10 text-center text-[#6B7280]">Memuat data dari server...</td></tr>
                ) : filtered.length === 0 ? (
                  <tr><td colSpan={5} className="py-10 text-center text-[#6B7280]">Belum ada invoice sesuai filter.</td></tr>
                ) : (
                  filtered.map((inv) => {
                    const totalValRow = Number(inv.totalAmount || inv.grandTotal || 0);
                    const sisaValRow = Math.max(0, Number(inv.sisaTagihan ?? (totalValRow - Number(inv.dpAmount || 0))));
                    const isPaid = inv.status === "paid" || inv.status === "lunas" || sisaValRow <= 0;
                    const slotTerisi = Array.isArray(inv.pembayaranSlots)
                      ? inv.pembayaranSlots.length
                      : Number(inv.dpAmount || 0) > 0
                        ? (isPaid ? 2 : 1)
                        : 0;
                    const lc = computeOrderLifecycle(inv, workOrders, suratJalans);
                    const cust = inv.customerName || inv.customer?.name || "Pelanggan";
                    const itemsArr = Array.isArray(inv.items) ? inv.items : [];
                    const extraCount = Math.max(0, itemsArr.length - 1);
                    const isSelected = activeInspectedInv?.id === inv.id;
                    const stageBadgeCls =
                      lc.stageStep >= 6
                        ? "bg-[#ECFDF3] text-[#0C844B]"
                        : lc.stageStep >= 4
                          ? "bg-[#FEF3C7] text-[#B45309]"
                          : lc.stageStep === 3
                            ? "bg-[#EFF6FF] text-[#1D4ED8]"
                            : "bg-[#F3F4F6] text-[#4B5563]";
                    return (
                      <tr
                        key={inv.id}
                        onClick={() => setSelectedInvId(inv.id)}
                        className={`cursor-pointer transition-colors ${isSelected ? "bg-[#FDF2F4]/60" : "hover:bg-[#F5F6F8]/70"}`}
                      >
                        <td className="py-3 px-4 align-top whitespace-nowrap">
                          <div className={`font-bold tabular-nums ${isSelected ? "text-[#8E0E24]" : "text-[#111827]"}`}>
                            {inv.nomorInvoice || inv.id}
                          </div>
                          <div className="text-[11px] text-[#6B7280] tabular-nums">
                            {String(inv.tanggal || inv.createdAt || "-").slice(0, 10)}
                          </div>
                        </td>
                        <td className="py-3 px-3 align-top">
                          <div className="font-bold text-[#111827]">{cust}</div>
                          <div className="text-[11px] text-[#4B5563]">
                            {itemsArr[0]?.name || "Cup Sablon"}
                            {extraCount > 0 ? ` (+${extraCount} item)` : ""}
                            {itemsArr[0]?.tutupType && itemsArr[0].tutupType !== "Tanpa Tutup" ? ` · + ${itemsArr[0].tutupType}` : ""}
                          </div>
                          <div className="flex flex-wrap items-center gap-1 mt-1">
                            <span className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10.5px] font-semibold ${stageBadgeCls}`}>
                              {lc.badgeText}
                            </span>
                            {isOrderCompleted(inv, lc) && isTodayDate(orderDoneDate(inv)) && (
                              <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10.5px] font-semibold bg-[#ECFDF3] dark:bg-[#064E3B]/40 text-[#0C844B] dark:text-[#6EE7B7]">
                                Selesai Hari Ini
                              </span>
                            )}
                          </div>
                        </td>
                        <td className="py-3 px-3 align-top text-right tabular-nums whitespace-nowrap">
                          <div className="font-bold text-[#111827]">
                            Rp {totalValRow.toLocaleString("id-ID")}
                          </div>
                          {isPaid ? (
                            <span className="inline-flex items-center gap-1 mt-0.5 px-2 py-0.5 rounded-full bg-[#ECFDF3] text-[#0C844B] text-[10.5px] font-bold">
                              <CheckCircle2 size={10} /> Lunas
                            </span>
                          ) : (
                            <div className="text-[11px] font-bold text-[#B45309] mt-0.5">
                              Sisa Rp {sisaValRow.toLocaleString("id-ID")} · Slot {slotTerisi}/3
                            </div>
                          )}
                        </td>
                        <td className="py-3 px-3 align-top text-center whitespace-nowrap">
                          <span className={`inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-semibold ${isPaid ? "bg-[#ECFDF3] text-[#0C844B]" : "bg-[#FDF2F4] text-[#8E0E24]"}`}>
                            {isPaid ? <CheckCircle2 size={11} /> : <Clock size={11} />}
                            {isPaid ? "Lunas" : "Ada Piutang"}
                          </span>
                        </td>
                        <td className="py-3 px-4 align-top text-right whitespace-nowrap">
                          <button
                            type="button"
                            onClick={(e) => { e.stopPropagation(); setSelectedInvId(inv.id); setDetailInv(inv); }}
                            className="inline-flex items-center gap-1 px-2.5 py-1 rounded-[8px] border border-[#E5E7EB] bg-white hover:bg-[#FDF2F4] hover:text-[#8E0E24] text-[11px] font-semibold text-[#111827] cursor-pointer"
                            title="Lacak Orderan End-to-End & Compare Ongkir"
                          >
                            <Eye size={12} /> Lacak &amp; Detail
                          </button>
                        </td>
                      </tr>
                    );
                  })
                )}
              </tbody>
            </table>
          </div>
        </section>

        {/* Right 4 cols: Sticky Invoice Detail Inspector */}
        <aside className="xl:col-span-4 bento-card p-5 space-y-4 xl:sticky xl:top-20">
          {!activeInspectedInv ? (
            <div className="py-10 text-center text-xs text-[#6B7280]">
              Pilih salah satu invoice pada tabel untuk melihat detail, item bundling &amp; ringkasan 3 slot bayar.
            </div>
          ) : (() => {
            const inv = activeInspectedInv;
            const totalVal = Number(inv.totalAmount || inv.grandTotal || 0);
            const sisaVal = Number(inv.sisaTagihan ?? Math.max(0, totalVal - Number(inv.dpAmount || 0)));
            const terbayarVal = Math.max(0, totalVal - sisaVal);
            const isPaid = inv.status === "paid" || inv.status === "lunas" || sisaVal <= 0;
            const isPartial = !isPaid && (inv.status === "partial" || Number(inv.dpAmount) > 0);
            const cust = inv.customerName || inv.customer?.name || "Pelanggan B2B";
            const phone = String(inv.customerPhone || inv.customer?.phone || "").replace(/[^0-9]/g, "").replace(/^0/, "62");
            const itemsArr = Array.isArray(inv.items) ? inv.items : [];
            return (
              <>
                <header className="flex items-start justify-between gap-2 border-b border-[#E5E7EB] pb-3">
                  <div>
                    <div className="text-[11px] font-semibold uppercase tracking-[0.4px] text-[#6B7280]">Inspector Invoice</div>
                    <h3 className="text-[15px] font-bold tabular-nums text-[#8E0E24] mt-0.5">{inv.nomorInvoice || inv.id}</h3>
                    <div className="text-xs font-semibold text-[#111827] mt-0.5">{cust}</div>
                    {inv.customerBusiness && <div className="text-[11px] text-[#6B7280]">{inv.customerBusiness}</div>}
                  </div>
                  <span className={`px-2.5 py-0.5 rounded-full text-[11px] font-semibold whitespace-nowrap ${isPaid ? "bg-[#ECFDF3] text-[#0C844B]" : isPartial ? "bg-[#FEF3C7] text-[#B45309]" : "bg-[#FDF2F4] text-[#8E0E24]"}`}>
                    {isPaid ? "Lunas" : isPartial ? "DP Masuk" : "Menunggu"}
                  </span>
                </header>

                <div className="space-y-2">
                  <div className="text-[11px] font-semibold uppercase tracking-wide text-[#6B7280]">Rincian Item &amp; Produksi ({itemsArr.length})</div>
                  <div className="divide-y divide-[#E5E7EB] rounded-[12px] border border-[#E5E7EB] bg-[#F5F6F8]/60 px-3">
                    {itemsArr.length === 0 ? (
                      <div className="py-2.5 text-xs text-[#6B7280]">Tidak ada item tercatat.</div>
                    ) : (
                      itemsArr.slice(0, 4).map((it, idx) => {
                        const isBypass = it.bypassProduksi || it.printSablon === "Polos" || it.itemType === "TUTUP";
                        return (
                          <div key={idx} className="py-2.5 text-xs space-y-0.5">
                            <div className="flex items-center justify-between gap-2">
                              <span className="font-semibold text-[#111827] truncate">{it.name || it.nama || "Item Cup"}</span>
                              <span className="tabular-nums font-semibold text-[#111827] whitespace-nowrap">
                                {Number(it.quantity || it.qty || 0).toLocaleString("id-ID")} pcs
                              </span>
                            </div>
                            <div className="flex items-center justify-between gap-2 text-[11px] text-[#6B7280]">
                              <span>{it.tutupType && it.tutupType !== "Tanpa Tutup" ? `+ ${it.tutupType}` : (it.printSablon || "Polos")}</span>
                              <span className={isBypass ? "text-[#0C844B] font-semibold" : "text-[#1D4ED8] font-semibold"}>
                                {isBypass ? "Bypass Produksi → Siap Kirim" : "Masuk Antrean Sablon"}
                              </span>
                            </div>
                          </div>
                        );
                      })
                    )}
                  </div>
                </div>

                <div className="rounded-[12px] border border-[#E5E7EB] bg-[#F5F6F8] p-3.5 space-y-1.5 text-xs">
                  <div className="flex justify-between"><span className="text-[#6B7280]">Total Tagihan</span><span className="font-bold tabular-nums text-[#111827]">Rp {totalVal.toLocaleString("id-ID")}</span></div>
                  <div className="flex justify-between"><span className="text-[#6B7280]">Terbayar (Slot Masuk)</span><span className="font-bold tabular-nums text-[#0C844B]">Rp {terbayarVal.toLocaleString("id-ID")}</span></div>
                  <div className="flex justify-between border-t border-[#E5E7EB] pt-1.5"><span className="font-semibold text-[#111827]">Sisa Tagihan</span><span className="font-bold tabular-nums text-[#8E0E24]">Rp {sisaVal.toLocaleString("id-ID")}</span></div>
                </div>

                <div className="grid grid-cols-2 gap-2">
                  <button
                    type="button"
                    onClick={() => setDetailInv(inv)}
                    className="col-span-2 btn-brand w-full text-xs py-2"
                  >
                    <Printer size={14} /> Buka Detail, Bayar &amp; Cetak PDF
                  </button>
                  <button
                    type="button"
                    onClick={() => handleCreateWoFromInvoice(inv)}
                    className="btn-secondary text-xs py-2"
                  >
                    <Factory size={13} /> Buat WO Sablon
                  </button>
                  {phone && (
                    <a
                      href={`https://wa.me/${phone}?text=${encodeURIComponent(`Halo ${cust}, tagihan Invoice ${inv.nomorInvoice || inv.id} sisa Rp ${sisaVal.toLocaleString("id-ID")}.`)}`}
                      target="_blank"
                      rel="noreferrer"
                      className="inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-full bg-[#ECFDF3] border border-[#BBF7D0] text-[#0C844B] text-xs font-semibold hover:brightness-95"
                    >
                      <Send size={13} /> Tagih WA
                    </a>
                  )}
                  {(() => {
                    const inspLc = computeOrderLifecycle(inv, workOrders, suratJalans);
                    const isVoided = String(inv.statusPesanan || "").toLowerCase() === "batal" || String(inv.status || "").toLowerCase() === "cancelled";
                    const canHardDelete = inspLc.stageStep <= 1 && terbayarVal <= 0 && !isPaid && !isVoided;
                    if (canHardDelete) {
                      return (
                        <button
                          type="button"
                          onClick={() => handleDelete(inv.id)}
                          className={`${phone ? "col-span-2 " : ""}inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-full bg-[#FDF2F4] dark:bg-[#8E0E24]/20 border border-[#F5C2C7] dark:border-[#8E0E24]/40 text-[#8E0E24] dark:text-[#FCA5A5] text-xs font-semibold cursor-pointer`}
                        >
                          <Trash2 size={13} /> Hapus Draft
                        </button>
                      );
                    }
                    if (!isVoided) {
                      return (
                        <button
                          type="button"
                          onClick={() => {
                            setDetailInv(inv);
                            setPayForm((prev) => ({ ...prev, catatan: "" }));
                            setPayAction("BATAL");
                          }}
                          className={`${phone ? "col-span-2 " : ""}inline-flex items-center justify-center gap-1.5 px-3 py-2 rounded-full bg-[#FEF3C7] dark:bg-[#78350F]/30 border border-[#FDE68A] dark:border-[#B45309]/40 text-[#B45309] dark:text-[#FCD34D] text-xs font-semibold cursor-pointer`}
                        >
                          <X size={13} /> Batal / Void
                        </button>
                      );
                    }
                    return null;
                  })()}
                </div>
              </>
            );
          })()}
        </aside>
      </div>
      </>
      )}

      {/* SUB-TAB: PENAWARAN & PROSPEK B2B (Stitch #16 + Odoo Revision/Margin Guard/1-Click Convert) */}
      {subTab === "QUOTATIONS" && (
        <div className="space-y-4">
          <div className="bento-card p-4 flex flex-wrap items-center justify-between gap-3">
            <div>
              <h3 className="text-sm font-extrabold text-[#111827]">Penawaran B2B Berantai (Quotation &rarr; Invoice + Work Order)</h3>
              <p className="text-xs text-[#6B7280]">Simpan riwayat revisi harga, penjaga margin minimum Owner, dan konversi 1-klik ke SPK + Faktur</p>
            </div>
            <button type="button" onClick={() => setIsQuoteModalOpen(true)} className="btn-brand text-xs">
              <Plus size={14} /> Buat Penawaran Baru
            </button>
          </div>
          {woBanner && (
            <div className="p-3 rounded-xl bg-[#ECFDF3] text-[#0D8A4E] text-xs font-bold flex items-center justify-between gap-2">
              <span>{woBanner}</span>
              <button type="button" onClick={() => setWoBanner("")} className="cursor-pointer"><X size={14} /></button>
            </div>
          )}
          <div className="bento-card p-5 overflow-x-auto">
            <table className="w-full text-left text-xs">
              <thead>
                <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[11px] font-bold">
                  <th className="py-2.5 px-3">No. Quotation</th>
                  <th className="py-2.5 px-3">Customer / Produk</th>
                  <th className="py-2.5 px-3 text-right">Subtotal</th>
                  <th className="py-2.5 px-3 text-right">Margin</th>
                  <th className="py-2.5 px-3 text-center">Status &amp; Versi</th>
                  <th className="py-2.5 px-3 text-right">Aksi</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#E5E7EB]">
                {quotations.length === 0 ? (
                  <tr><td colSpan={6} className="py-8 text-center text-[#6B7280]">Belum ada penawaran B2B tersimpan.</td></tr>
                ) : (
                  quotations.map((q) => (
                    <tr key={q.id}>
                      <td className="py-3 px-3 font-bold num-mono text-[#8E0E24]">{q.nomorQuotation || q.id}</td>
                      <td className="py-3 px-3">
                        <div className="font-bold text-[#111827]">{q.customerName}</div>
                        <div className="text-[11px] text-[#6B7280]">{q.namaProduk} · {Number(q.qty || 0).toLocaleString("id-ID")} pcs @ Rp {Number(q.hargaSatuan || 0).toLocaleString("id-ID")}</div>
                      </td>
                      <td className="py-3 px-3 text-right font-bold num-mono">Rp {Number(q.subtotal || 0).toLocaleString("id-ID")}</td>
                      <td className={`py-3 px-3 text-right font-bold num-mono ${q.butuhAccOwner ? "text-[#8E0E24]" : "text-[#0D8A4E]"}`}>{q.marginPct}%</td>
                      <td className="py-3 px-3 text-center whitespace-nowrap">
                        <span className={`px-2 py-0.5 rounded-full text-[10.5px] font-bold ${
                          q.status === "CONVERTED" ? "bg-[#ECFDF3] text-[#0D8A4E]" :
                          q.status === "BUTUH_ACC_OWNER" ? "bg-[#FDF2F4] text-[#8E0E24]" :
                          q.status === "ACC" ? "bg-[#EFF6FF] text-[#1D4ED8]" : "bg-[#F2F4F7] text-[#111827]"
                        }`}>
                          {q.status} (v{q.versi || 1})
                        </span>
                      </td>
                      <td className="py-3 px-3 text-right whitespace-nowrap space-x-1.5">
                        {q.status !== "CONVERTED" && (
                          <>
                            <button
                              type="button"
                              onClick={() => {
                                setReviseTarget(q);
                                setReviseForm({ hargaSatuan: q.hargaSatuan, qty: q.qty, diskonNominal: q.diskonNominal || 0, catatan: "" });
                              }}
                              className="btn-secondary py-1 px-2.5 text-[11px]"
                            >
                              Revisi
                            </button>
                            <button
                              type="button"
                              onClick={async () => {
                                const r = await fetchStoreApi(`/quotations/${q.id}/convert`, { method: "POST", body: JSON.stringify({}) });
                                if (r?.success) {
                                  setWoBanner(`Berhasil konversi ${q.nomorQuotation} menjadi ${r.data?.invoice?.nomorInvoice} & ${r.data?.workOrder?.id}.`);
                                  loadData();
                                } else {
                                  setWoBanner(r?.error || "Gagal konversi penawaran.");
                                }
                              }}
                              className="btn-brand py-1 px-2.5 text-[11px]"
                            >
                              Konversi INV + WO
                            </button>
                          </>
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

      {/* SUB-TAB: UMUR PIUTANG / AGING (Stitch #28) */}
      {subTab === "AGING" && (() => {
        const nowMs = Date.now();
        const unpaid = invoices.filter((i) => Number(i.sisaTagihan || 0) > 0 && i.status !== "paid" && i.status !== "lunas");
        const buckets = [
          { label: "0-7 Hari / Lancar", value: 0, color: "#0D8A4E" },
          { label: "8-30 Hari", value: 0, color: "#1D4ED8" },
          { label: "31-60 Hari", value: 0, color: "#B45309" },
          { label: "> 60 Hari Macet", value: 0, color: "#8E0E24" },
        ];
        const rowsWithAge = unpaid.map((inv) => {
          const refDate = inv.jatuhTempo || inv.tanggal || inv.createdAt;
          const diffDays = refDate ? Math.floor((nowMs - new Date(refDate).getTime()) / 86400000) : 0;
          const sisa = Number(inv.sisaTagihan || 0);
          if (diffDays <= 7) buckets[0].value += sisa;
          else if (diffDays <= 30) buckets[1].value += sisa;
          else if (diffDays <= 60) buckets[2].value += sisa;
          else buckets[3].value += sisa;
          return { ...inv, ageDays: Math.max(0, diffDays) };
        });
        const totalAll = buckets.reduce((s, b) => s + b.value, 0);
        return (
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-5">
            <div className="bento-card p-5 space-y-3">
              <h3 className="text-sm font-extrabold text-[#111827]">Distribusi Umur Piutang</h3>
              <CategoryDonutChart
                data={buckets.filter((b) => b.value > 0)}
                centerLabel="Total Piutang"
                centerValue={`Rp ${(totalAll / 1000000).toFixed(1)}jt`}
                size={168}
                strokeWidth={22}
                formatValue={(v) => `Rp ${Number(v).toLocaleString("id-ID")}`}
              />
            </div>
            <div className="bento-card p-5 lg:col-span-2 overflow-x-auto space-y-3">
              <h3 className="text-sm font-extrabold text-[#111827]">Daftar Tagihan Jatuh Tempo ({rowsWithAge.length})</h3>
              <table className="w-full text-left text-xs">
                <thead>
                  <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[11px] font-bold">
                    <th className="py-2 px-2">Invoice</th>
                    <th className="py-2 px-2">Customer</th>
                    <th className="py-2 px-2 text-right">Umur</th>
                    <th className="py-2 px-2 text-right">Sisa Piutang</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-[#E5E7EB]">
                  {rowsWithAge.sort((a, b) => b.ageDays - a.ageDays).map((r) => (
                    <tr
                      key={r.id}
                      onClick={() => setDetailInv(r)}
                      className="hover:bg-[#FDF2F4]/60 cursor-pointer transition-colors"
                      title="Klik untuk buka detail & catat penagihan invoice"
                    >
                      <td className="py-2.5 px-2 font-bold num-mono text-[#8E0E24]">{r.nomorInvoice || r.id}</td>
                      <td className="py-2.5 px-2 font-semibold">{r.customerName || "Customer"}</td>
                      <td className="py-2.5 px-2 text-right num-mono">{r.ageDays} hari</td>
                      <td className="py-2.5 px-2 text-right font-bold num-mono">Rp {Number(r.sisaTagihan || 0).toLocaleString("id-ID")}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        );
      })()}

      {isQuoteModalOpen && (
        <div className="fixed inset-0 z-50 bg-[#111827]/40 flex items-center justify-center p-4">
          <form
            onSubmit={async (e) => {
              e.preventDefault();
              await fetchStoreApi("/quotations", { method: "POST", body: JSON.stringify(quoteForm) });
              setIsQuoteModalOpen(false);
              loadData();
            }}
            className="bento-card w-full max-w-md p-6 space-y-3"
          >
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Buat Penawaran B2B</h3>
              <button type="button" onClick={() => setIsQuoteModalOpen(false)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <input className="bento-input" placeholder="Nama Customer *" value={quoteForm.customerName} onChange={(e) => setQuoteForm({ ...quoteForm, customerName: e.target.value })} required />
            <input className="bento-input" placeholder="Spesifikasi Cup & Sablon *" value={quoteForm.namaProduk} onChange={(e) => setQuoteForm({ ...quoteForm, namaProduk: e.target.value })} required />
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
              <input type="number" className="bento-input num-mono" placeholder="Qty (pcs)" value={quoteForm.qty} onChange={(e) => setQuoteForm({ ...quoteForm, qty: Number(e.target.value) })} required />
              <input type="number" className="bento-input num-mono" placeholder="Harga/pcs" value={quoteForm.hargaSatuan} onChange={(e) => setQuoteForm({ ...quoteForm, hargaSatuan: Number(e.target.value) })} required />
              <input type="number" className="bento-input num-mono" placeholder="HPP/pcs" value={quoteForm.hppPerPcs} onChange={(e) => setQuoteForm({ ...quoteForm, hppPerPcs: Number(e.target.value) })} />
            </div>
            <button type="submit" className="btn-brand w-full py-2.5">Simpan Penawaran v1</button>
          </form>
        </div>
      )}

      {reviseTarget && (
        <div className="fixed inset-0 z-50 bg-[#111827]/40 flex items-center justify-center p-4">
          <form
            onSubmit={async (e) => {
              e.preventDefault();
              await fetchStoreApi(`/quotations/${reviseTarget.id}/revisi`, { method: "POST", body: JSON.stringify(reviseForm) });
              setReviseTarget(null);
              loadData();
            }}
            className="bento-card w-full max-w-md p-6 space-y-3"
          >
            <div className="flex justify-between items-center">
              <h3 className="font-extrabold text-base text-[#111827]">Revisi Penawaran ({reviseTarget.nomorQuotation})</h3>
              <button type="button" onClick={() => setReviseTarget(null)} className="cursor-pointer"><X size={16} /></button>
            </div>
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
              <input type="number" className="bento-input num-mono" placeholder="Qty" value={reviseForm.qty} onChange={(e) => setReviseForm({ ...reviseForm, qty: Number(e.target.value) })} required />
              <input type="number" className="bento-input num-mono" placeholder="Harga Baru" value={reviseForm.hargaSatuan} onChange={(e) => setReviseForm({ ...reviseForm, hargaSatuan: Number(e.target.value) })} required />
              <input type="number" className="bento-input num-mono" placeholder="Diskon Rp" value={reviseForm.diskonNominal} onChange={(e) => setReviseForm({ ...reviseForm, diskonNominal: Number(e.target.value) })} />
            </div>
            <input className="bento-input" placeholder="Alasan revisi" value={reviseForm.catatan} onChange={(e) => setReviseForm({ ...reviseForm, catatan: e.target.value })} />
            <button type="submit" className="btn-brand w-full py-2.5">Simpan Revisi Versi Baru</button>
          </form>
        </div>
      )}

      <SlideOverDrawer
        open={Boolean(detailInv)}
        onClose={() => { setDetailInv(null); setPayAction(null); setActionMsg(""); }}
        title={detailInv ? `${detailInv.nomorInvoice || detailInv.id} · ${detailInv.customerName || detailInv.customer?.name || "Pelanggan"}` : ""}
        subtitle="Detail pesanan, status 7 tahap, pembayaran, refund, retur, dan ekspor pajak Coretax"
        widthClass="max-w-2xl"
      >
        {detailInv && (() => {
          const stageIdx = getStageIndex(detailInv);
          const totalVal = Number(detailInv.totalAmount || detailInv.grandTotal || detailInv.totalAkhir || 0);
          const sisaVal = Number(detailInv.sisaTagihan ?? detailInv.remainingAmount ?? Math.max(0, totalVal - Number(detailInv.dpAmount || 0)));
          const waPhone = String(detailInv.customerPhone || detailInv.customer?.phone || "").replace(/[^0-9]/g, "");

          let primaryBank = {
            nama: "Belum Diatur",
            bank: "Belum Diatur",
            nomorRekening: "Input di Pengaturan → Rekening Resmi",
            atasNama: "PT IndoPack Lestari"
          };
          if (bankAccounts.length > 0) {
            primaryBank = bankAccounts.find((b) => b?.isPrimary) || bankAccounts[0];
          } else {
            try {
              const rawBanks = localStorage.getItem("indopack_bank_accounts");
              if (rawBanks) {
                const parsed = JSON.parse(rawBanks);
                if (Array.isArray(parsed) && parsed.length > 0) {
                  primaryBank = parsed.find((b) => b.isPrimary) || parsed[0];
                }
              }
            } catch {}
          }

          let waTpl = null;
          try {
            const rawTpl = localStorage.getItem("indopack_wa_templates");
            if (rawTpl) waTpl = JSON.parse(rawTpl)?.tagihan || null;
          } catch {}
          const custLabel = detailInv.customerName || detailInv.customer?.name || "Bapak/Ibu";
          const invNo = detailInv.nomorInvoice || detailInv.id;
          const waBody = waTpl
            ? String(waTpl)
                .replace(/\{\{CUSTOMER\}\}/g, custLabel)
                .replace(/\{\{NO_INVOICE\}\}/g, invNo)
                .replace(/\{\{TOTAL\}\}/g, `Rp ${totalVal.toLocaleString("id-ID")}`)
                .replace(/\{\{SISA\}\}/g, `Rp ${sisaVal.toLocaleString("id-ID")}`)
                .replace(/\{\{BANK\}\}/g, primaryBank.bank || "Belum Diatur")
                .replace(/\{\{REKENING\}\}/g, primaryBank.nomorRekening || "(Input di Pengaturan -> Rekening Resmi)")
                .replace(/\{\{ATAS_NAMA\}\}/g, primaryBank.atasNama || primaryBank.nama || "PT IndoPack Lestari")
            : `Halo ${custLabel}, berikut ringkasan tagihan ${invNo} PT IndoPack Lestari:\n` +
              `Total Tagihan: Rp ${totalVal.toLocaleString("id-ID")}\n` +
              `Sisa Tagihan: Rp ${sisaVal.toLocaleString("id-ID")}\n\n` +
              `Mohon pembayaran ditransfer ke Rekening Utama Resmi:\n` +
              `Bank: ${primaryBank.bank || "Belum Diatur"}\n` +
              `No. Rekening: ${primaryBank.nomorRekening || "(Input di Pengaturan -> Rekening Resmi)"}\n` +
              `Atas Nama: ${primaryBank.atasNama || primaryBank.nama || "PT IndoPack Lestari"}\n\n` +
              `Terima kasih.`;
          const waText = encodeURIComponent(waBody);

          const exportCoretaxCsv = () => {
            const headers = ["Nomor Invoice", "Tanggal", "Pelanggan", "DPP", "PPN 11%", "Total", "Status"];
            const dpp = Math.round(totalVal / 1.11);
            const ppn = detailInv.includePpn ? totalVal - dpp : 0;
            const row = [
              detailInv.nomorInvoice || detailInv.id,
              String(detailInv.tanggal || detailInv.createdAt || "").slice(0, 10),
              `"${String(detailInv.customerName || detailInv.customer?.name || "-").replace(/"/g, '""')}"`,
              detailInv.includePpn ? dpp : totalVal,
              ppn,
              totalVal,
              detailInv.status || "unpaid",
            ];
            const blob = new Blob([[headers.join(","), row.join(",")].join("\n")], { type: "text/csv;charset=utf-8;" });
            const url = URL.createObjectURL(blob);
            const a = document.createElement("a");
            a.href = url;
            a.download = `CORETAX-${(detailInv.nomorInvoice || detailInv.id).replace(/[^A-Za-z0-9_-]/g, "_")}.csv`;
            a.click();
            URL.revokeObjectURL(url);
          };

          const submitDetailAction = async (e) => {
            e.preventDefault();
            setActionMsg("");
            const nom = Number(payForm.nominal || 0);
            if ((payAction === "BAYAR" || payAction === "REFUND") && nom <= 0) {
              setActionMsg("Nominal wajib lebih dari 0.");
              return;
            }
            if (payAction === "BAYAR") {
              if (payForm.otorisasiOwner && payForm.alasanOtorisasi.trim().length < 5) {
                setActionMsg("Otorisasi Owner wajib menyertakan alasan minimal 5 karakter.");
                return;
              }
              const res = await fetchStoreApi(`/invoices/${encodeURIComponent(detailInv.id)}/pembayaran-atomik`, {
                method: "POST",
                body: JSON.stringify({
                  requestId: `WEB-${detailInv.id}-${Date.now()}`,
                  nominal: nom,
                  tanggal: payForm.tanggal,
                  rekening: payForm.rekening,
                  refund: false,
                  otorisasiOwner: Boolean(payForm.otorisasiOwner),
                  alasanOtorisasi: payForm.alasanOtorisasi,
                  buktiTransferUrl: payForm.buktiTransferUrl || "",
                  buktiTransferName: payForm.buktiTransferName || ""
                })
              });
              if (!res?.success) {
                setActionMsg(res?.error || res?.message || "Pembayaran atomik ditolak server.");
                return;
              }
            } else if (payAction === "REFUND") {
              const res = await fetchStoreApi(`/invoices/${encodeURIComponent(detailInv.id)}/pembayaran-atomik`, {
                method: "POST",
                body: JSON.stringify({
                  requestId: `WEB-REF-${detailInv.id}-${Date.now()}`,
                  nominal: nom,
                  tanggal: payForm.tanggal,
                  rekening: payForm.rekening,
                  refund: true
                })
              });
              if (!res?.success) {
                setActionMsg(res?.error || res?.message || "Refund ditolak server.");
                return;
              }
            } else if (payAction === "RETUR") {
              const res = await fetchStoreApi(`/invoices/${detailInv.id}`, {
                method: "PUT",
                body: JSON.stringify({ note: `${detailInv.note || ""} [Retur: ${payForm.catatan || "Retur barang"}]`.trim() }),
              });
              if (!res?.success) {
                setActionMsg(res?.error || "Gagal mencatat retur.");
                return;
              }
            } else if (payAction === "BATAL") {
              const res = await fetchStoreApi(`/invoices/${detailInv.id}`, {
                method: "PUT",
                body: JSON.stringify({ status: "cancelled", statusPesanan: "Batal", note: `Batal: ${payForm.catatan || "-"}` }),
              });
              if (!res?.success) {
                setActionMsg(res?.error || "Gagal membatalkan invoice.");
                return;
              }
            }
            setPayAction(null);
            setDetailInv(null);
            loadData();
          };

          const lcDetail = computeOrderLifecycle(detailInv, workOrders, suratJalans);
          const shippingComp = computeShippingComparison(detailInv, products);
          const handleCekBiteshipLive = async () => {
            const tujuan = String(destPostal || detailInv?.customer?.kodePos || "").replace(/\D/g, "").slice(0, 5);
            if (tujuan.length !== 5) {
              setLiveRatesErr("Masukkan 5 digit kode pos tujuan customer untuk cek tarif BiteShip Live.");
              return;
            }
            setLiveRatesErr("");
            setLiveRatesLoading(true);
            try {
              const res = await fetchStoreApi("/ongkir", {
                method: "POST",
                body: JSON.stringify({
                  asal: "15111",
                  tujuan,
                  items: shippingComp.biteshipItems,
                }),
              });
              if (res?.error) {
                setLiveRatesErr(res.error);
                setLiveRates([]);
              } else {
                const list = (Array.isArray(res?.tarif) ? res.tarif : [])
                  .sort((a, b) => Number(a.harga || 0) - Number(b.harga || 0))
                  .slice(0, 8);
                setLiveRates(list);
                if (list.length === 0) setLiveRatesErr("Tidak ada tarif BiteShip live tersedia untuk kode pos tersebut.");
              }
            } catch (err) {
              setLiveRatesErr(err?.message || "Gagal mengambil tarif BiteShip live.");
            } finally {
              setLiveRatesLoading(false);
            }
          };
          const timeline6 = [
            { step: 1, title: "Invoice Terbit & Status DP/Piutang", desc: sisaVal <= 0 ? "Lunas Rp 0" : `Sisa Rp ${sisaVal.toLocaleString("id-ID")}` },
            { step: 2, title: "Antrean / Menunggu Produksi", desc: lcDetail.wo ? `WO ${lcDetail.wo.id}` : "Siap dijadwalkan" },
            { step: 3, title: "Sedang Produksi", desc: lcDetail.isAllBypass ? "Bypass (Cup Polos)" : `${lcDetail.prodPct}% · ${lcDetail.machine}` },
            { step: 4, title: "Siap Kirim", desc: lcDetail.isAllBypass ? "Bypass Produksi" : "QC Lulus" },
            { step: 5, title: "Dikirim", desc: lcDetail.noSj ? `${lcDetail.noSj}${lcDetail.noResi ? ` · Resi ${lcDetail.noResi}` : ""}` : (lcDetail.ekspedisi || "Belum dikirim") },
            { step: 6, title: "Selesai (Diterima Customer / POD)", desc: lcDetail.podPhotoUrl ? "Foto POD terlampir" : (lcDetail.stageStep >= 6 ? "Diterima Customer" : "Menunggu konfirmasi") },
          ];

          return (
            <div className="space-y-5">
              {/* Linimasa 6-Tahap Terpadu End-to-End */}
              <div className="p-4 rounded-[16px] bg-[#F8F9FA] border border-[#E5E7EB] space-y-3">
                <div className="flex items-center justify-between gap-2">
                  <div className="text-[11px] font-bold text-[#6B7280] uppercase">
                    Linimasa Lacak Orderan End-to-End (6 Tahap)
                  </div>
                  <span className="px-2.5 py-0.5 rounded-full text-[11px] font-bold bg-[#FDF2F4] text-[#8E0E24]">
                    {lcDetail.badgeText}
                  </span>
                </div>
                <div className="space-y-2">
                  {timeline6.map((t) => {
                    const done = t.step <= lcDetail.stageStep;
                    return (
                      <div key={t.step} className="flex items-start gap-2.5 text-xs">
                        <div className={`w-5 h-5 rounded-full text-[10px] font-bold flex items-center justify-center shrink-0 mt-0.5 ${done ? "bg-[#8E0E24] text-white" : "bg-[#E5E7EB] text-[#6B7280]"}`}>
                          {t.step}
                        </div>
                        <div className="min-w-0 flex-1 flex items-center justify-between gap-2">
                          <span className={`font-semibold ${done ? "text-[#111827]" : "text-[#6B7280]"}`}>{t.title}</span>
                          <span className="text-[11px] text-[#6B7280] text-right truncate">{t.desc}</span>
                        </div>
                      </div>
                    );
                  })}
                </div>
                {lcDetail.ekspedisi && (
                  <div className="pt-2 border-t border-[#E5E7EB] flex items-center justify-between gap-2">
                    <div className="flex items-center gap-2">
                      <EkspedisiLogoBadge ekspedisi={lcDetail.ekspedisi} size={32} />
                      <span className="text-xs font-bold text-[#111827]">{lcDetail.ekspedisi}</span>
                    </div>
                    {lcDetail.noResi && <span className="text-[11px] font-bold tabular-nums text-[#111827]">Resi: {lcDetail.noResi}</span>}
                  </div>
                )}
              </div>

              {/* Compare Harga & Estimasi Ekspedisi Berdampingan */}
              <div className="p-4 rounded-[16px] bg-white border border-[#E5E7EB] space-y-3">
                <div className="flex items-center justify-between gap-2 flex-wrap">
                  <div>
                    <div className="text-[11px] font-bold text-[#111827] uppercase flex items-center gap-1.5">
                      <Truck size={13} className="text-[#8E0E24]" /> Compare Harga Ekspedisi &amp; Rekomendasi Armada
                    </div>
                    <div className="text-[11px] text-[#6B7280] mt-0.5 tabular-nums">
                      {shippingComp.totalDus} dus ({shippingComp.totalSlop} slop) · Fisik {shippingComp.beratFisik} kg · Kubikasi {shippingComp.kubikasiM3} m³ · Darat {shippingComp.volDaratKg} kg · Laut {shippingComp.volLautKg} kg
                    </div>
                    <div className="mt-1.5 inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full bg-[#EFF6FF] text-[#1D4ED8] text-[10.5px] font-bold">
                      Rekomendasi Armada: {shippingComp.fleet.armada} ({shippingComp.fleet.kapasitas})
                    </div>
                  </div>
                </div>
                {shippingComp.missingDimSkus.length > 0 && (
                  <div className="p-2.5 rounded-xl bg-[#FEF3C7] border border-[#FCD34D] text-[11px] text-[#92400E] font-semibold">
                    Peringatan Dimensi: SKU berikut belum memiliki P×L×T dus di Master Stok ({shippingComp.missingDimSkus.slice(0, 3).join(", ")}) — kalkulasi memakai estimasi standar 52×42×40 cm.
                  </div>
                )}
                <div className="flex items-center gap-2 flex-wrap pt-1">
                  <input
                    type="text"
                    maxLength={5}
                    value={destPostal}
                    onChange={(e) => setDestPostal(e.target.value.replace(/\D/g, ""))}
                    placeholder="Kode Pos Tujuan (5 digit)"
                    className="bento-input text-xs w-44 py-1.5 tabular-nums"
                  />
                  <button
                    type="button"
                    disabled={liveRatesLoading}
                    onClick={handleCekBiteshipLive}
                    className="px-3 py-1.5 rounded-lg bg-[#8E0E24] hover:bg-[#760B1E] text-white text-[11px] font-bold cursor-pointer disabled:opacity-50"
                  >
                    {liveRatesLoading ? "Mengecek BiteShip..." : "Cek Tarif Live BiteShip"}
                  </button>
                  {liveRatesErr && <span className="text-[11px] text-[#8E0E24] font-semibold">{liveRatesErr}</span>}
                </div>
                {liveRates.length > 0 && (
                  <div className="p-3 rounded-xl bg-[#ECFDF3] border border-[#BBF7D0] space-y-1.5">
                    <div className="text-[11px] font-bold text-[#0C844B]">Tarif BiteShip Live (Kode Pos 15111 → {destPostal})</div>
                    <div className="divide-y divide-[#BBF7D0]/70">
                      {liveRates.map((r, i) => (
                        <div key={`${r.kode}-${r.kodeLayanan}-${i}`} className="py-1.5 flex items-center justify-between gap-2 text-[11px]">
                          <div className="flex items-center gap-2 min-w-0">
                            <EkspedisiLogoBadge ekspedisi={r.kurir} size={24} />
                            <span className="font-bold text-[#111827] truncate">{r.kurir} · {r.layanan}</span>
                            <span className="text-[#6B7280] shrink-0">({r.estimasi})</span>
                          </div>
                          <div className="flex items-center gap-2 shrink-0">
                            <span className="font-extrabold text-[#0C844B] tabular-nums">Rp {Number(r.harga || 0).toLocaleString("id-ID")}</span>
                            <button
                              type="button"
                              onClick={() => handleSelectCourierForInvoice(detailInv, { name: `${r.kurir} (${r.layanan})`, estimasiOngkir: Number(r.harga || 0), billedKg: shippingComp.volDaratKg })}
                              className="px-2 py-0.5 rounded bg-[#0C844B] text-white text-[10px] font-bold cursor-pointer"
                            >
                              Pilih
                            </button>
                          </div>
                        </div>
                      ))}
                    </div>
                  </div>
                )}
                <div className="overflow-x-auto">
                  <table className="w-full text-left text-[11px]">
                    <thead>
                      <tr className="border-b border-[#E5E7EB] text-[#6B7280] uppercase text-[10px]">
                        <th className="py-1.5 pr-2">Ekspedisi</th>
                        <th className="py-1.5 px-2 text-right">Berat Tagih</th>
                        <th className="py-1.5 px-2 text-right">Est. Ongkir</th>
                        <th className="py-1.5 px-2">Estimasi Tiba</th>
                        <th className="py-1.5 pl-2 text-right">Aksi</th>
                      </tr>
                    </thead>
                    <tbody className="divide-y divide-[#E5E7EB]">
                      {shippingComp.rows.map((row) => {
                        const isChosen = String(detailInv.ekspedisi || "").toLowerCase() === row.name.toLowerCase();
                        return (
                          <tr key={row.name} className={isChosen ? "bg-[#FDF2F4]/60" : ""}>
                            <td className="py-2 pr-2">
                              <div className="flex items-center gap-2">
                                <EkspedisiLogoBadge ekspedisi={row.name} size={28} />
                                <span className="font-semibold text-[#111827]">{row.name}</span>
                              </div>
                            </td>
                            <td className="py-2 px-2 text-right tabular-nums font-semibold text-[#111827]">
                              {row.billedKg} kg
                            </td>
                            <td className="py-2 px-2 text-right tabular-nums font-bold text-[#8E0E24]">
                              Rp {row.estimasiOngkir.toLocaleString("id-ID")}
                            </td>
                            <td className="py-2 px-2 text-[#4B5563] whitespace-nowrap">{row.eta}</td>
                            <td className="py-2 pl-2 text-right whitespace-nowrap">
                              <button
                                type="button"
                                disabled={savingCourier === row.name}
                                onClick={() => handleSelectCourierForInvoice(detailInv, row)}
                                className={`px-2.5 py-1 rounded-lg text-[10.5px] font-bold cursor-pointer ${
                                  isChosen
                                    ? "bg-[#0C844B] text-white"
                                    : "bg-[#FDF2F4] text-[#8E0E24] hover:bg-[#8E0E24] hover:text-white"
                                }`}
                              >
                                {isChosen ? "Terpilih" : savingCourier === row.name ? "Menyimpan..." : "Pilih Ekspedisi Ini"}
                              </button>
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              </div>

              {/* Ringkasan Nominal */}
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                <div className="p-3.5 rounded-[16px] bg-[#F8F9FA] border border-[#E5E7EB]">
                  <div className="text-[11px] text-[#6B7280] font-semibold">Total Tagihan</div>
                  <div className="text-sm font-extrabold text-[#111827] num-mono mt-1">Rp {totalVal.toLocaleString("id-ID")}</div>
                </div>
                <div className="p-3.5 rounded-[16px] bg-[#F8F9FA] border border-[#E5E7EB]">
                  <div className="text-[11px] text-[#6B7280] font-semibold">Sudah Dibayar</div>
                  <div className="text-sm font-extrabold text-emerald-700 num-mono mt-1">Rp {Math.max(0, totalVal - sisaVal).toLocaleString("id-ID")}</div>
                </div>
                <div className="p-3.5 rounded-[16px] bg-[#F8F9FA] border border-[#E5E7EB]">
                  <div className="text-[11px] text-[#6B7280] font-semibold">Sisa Piutang</div>
                  <div className="text-sm font-extrabold text-[#8E0E24] num-mono mt-1">Rp {sisaVal.toLocaleString("id-ID")}</div>
                </div>
              </div>

              {/* Rekening Utama Resmi Info (#08 & #27) */}
              <div className="p-3.5 rounded-[16px] bg-[#FDF2F4] border border-[#F5C2C7] flex items-center justify-between gap-3">
                <div className="flex items-center gap-3">
                  <BankLogoBadge bank={primaryBank.bank} size={36} />
                  <div>
                    <span className="text-[10px] font-bold text-[#8E0E24] uppercase tracking-wider block">Rekening Resmi untuk Pembayaran</span>
                    <span className="text-xs font-bold text-[#111827]">{primaryBank.nama || primaryBank.bank} • {primaryBank.nomorRekening}</span>
                    <span className="text-[11px] text-[#6B7280] block">a/n {primaryBank.atasNama || "PT IndoPack Lestari"}</span>
                  </div>
                </div>
                <span className="text-[10.5px] font-bold px-2.5 py-1 rounded-full bg-white text-[#8E0E24] border border-[#F5C2C7] shrink-0">
                  Rekening Utama
                </span>
              </div>

              {/* Aksi Cepat Invoice */}
              <div className="flex flex-wrap gap-2">
                {sisaVal > 0 && (
                  <button
                    type="button"
                    onClick={() => {
                      setPayForm({
                        ...payForm,
                        nominal: String(sisaVal),
                        otorisasiOwner: false,
                        alasanOtorisasi: "",
                        buktiTransferUrl: "",
                        buktiTransferName: ""
                      });
                      setPayAction("BAYAR");
                    }}
                    className="btn-brand text-xs py-1.5 px-3.5"
                  >
                    Catat Pembayaran
                  </button>
                )}
                <button type="button" onClick={() => { setPayForm({ ...payForm, nominal: "", catatan: "" }); setPayAction("REFUND"); }} className="btn-secondary text-xs py-1.5 px-3">
                  Refund
                </button>
                <button type="button" onClick={() => { setPayForm({ ...payForm, catatan: "" }); setPayAction("RETUR"); }} className="btn-secondary text-xs py-1.5 px-3">
                  Retur Barang
                </button>
                <button type="button" onClick={() => { setPayForm({ ...payForm, catatan: "" }); setPayAction("BATAL"); }} className="btn-secondary text-xs py-1.5 px-3 text-[#8E0E24]">
                  Batal Invoice
                </button>
                <button type="button" onClick={exportCoretaxCsv} className="btn-secondary text-xs py-1.5 px-3">
                  <Download size={13} /> CSV Coretax
                </button>
                <a
                  href={waPhone ? `https://wa.me/${waPhone}?text=${waText}` : `https://wa.me/?text=${waText}`}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="btn-secondary text-xs py-1.5 px-3"
                >
                  <Send size={13} /> Tagih WA
                </a>
                <button
                  type="button"
                  onClick={() => openAuthenticatedPdf(`/invoices/${encodeURIComponent(detailInv.id)}/pdf`).catch(() => window.print())}
                  className="btn-secondary text-xs py-1.5 px-3"
                >
                  <Printer size={13} /> Cetak PDF
                </button>
              </div>

              {Array.isArray(paymentSummary?.barisBayar) && paymentSummary.barisBayar.length > 0 && (
                <div className="p-3 rounded-[14px] bg-white border border-[#E5E7EB] space-y-1.5 text-[11px]">
                  <div className="flex justify-between font-bold text-[#6B7280] uppercase">
                    <span>Riwayat Pembayaran Atomik</span>
                    <span className="num-mono text-[#8E0E24]">Slot {Math.min(3, paymentSummary.pembayaran || paymentSummary.barisBayar.length)}/3</span>
                  </div>
                  {paymentSummary.barisBayar.map((pb) => (
                    <div key={pb.id} className="flex items-center justify-between border-t border-[#F3F4F6] pt-1">
                      <span className="text-[#111827] font-semibold">
                        {pb.tanggal} · {pb.metode}
                        {pb.buktiTransferName ? ` · 📎 ${pb.buktiTransferName}` : ""}
                      </span>
                      <span className="num-mono font-bold text-[#0C844B]">
                        {Number(pb.jumlah || 0) < 0 ? `- Rp ${Math.abs(Number(pb.jumlah)).toLocaleString("id-ID")}` : `Rp ${Number(pb.jumlah || 0).toLocaleString("id-ID")}`}
                      </span>
                    </div>
                  ))}
                </div>
              )}

              {/* Sub-form Aksi Pembayaran / Refund / Retur / Batal */}
              {payAction && (
                <form onSubmit={submitDetailAction} className="p-4 rounded-[16px] bg-[#F8F9FA] border border-[#E5E7EB] space-y-3">
                  <div className="flex items-center justify-between">
                    <h4 className="text-xs font-extrabold text-[#111827] uppercase">
                      {payAction === "BAYAR" && "Catat Pembayaran Atomik (Maks. 3 Slot)"}
                      {payAction === "REFUND" && "Catat Refund Pembayaran"}
                      {payAction === "RETUR" && "Catat Retur Barang"}
                      {payAction === "BATAL" && "Batalkan Invoice"}
                    </h4>
                    <button type="button" onClick={() => setPayAction(null)} className="text-xs text-[#6B7280] cursor-pointer">Tutup</button>
                  </div>
                  {actionMsg && <div className="rounded-lg bg-[#FDF2F4] border border-[#F5C2C7] px-3 py-2 text-xs font-semibold text-[#8E0E24]">{actionMsg}</div>}
                  {(payAction === "BAYAR" || payAction === "REFUND") && (
                    <>
                      <div className="grid grid-cols-2 gap-2">
                        <IndoDateInput value={payForm.tanggal} onChange={(iso) => setPayForm({ ...payForm, tanggal: iso })} required ariaLabel="Tanggal Pembayaran" />
                        <select className="bento-input" value={payForm.rekening} onChange={(e) => setPayForm({ ...payForm, rekening: e.target.value })}>
                          {bankAccounts.map((b) => (
                            <option key={b.id || b.nomorRekening} value={`${b.kodeAkun || ""} ${b.nama || b.bank || b.nomorRekening}`.trim()}>
                              {b.nama || b.bank} · {b.nomorRekening}
                            </option>
                          ))}
                          {bankAccounts.length === 0 && (
                            <option value="Bank Utama">Bank Transfer (Belum Diatur)</option>
                          )}
                          <option value="1101 Kas Tunai">1101 Kas Tunai</option>
                        </select>
                      </div>
                      <input type="number" className="bento-input num-mono" placeholder="Nominal (Rp)" value={payForm.nominal} onChange={(e) => setPayForm({ ...payForm, nominal: e.target.value })} required />
                      {payAction === "BAYAR" && (
                        <label className="block text-[11px] font-semibold text-[#6B7280]">
                          Bukti Transfer (Foto / PDF — Opsional)
                          <input
                            type="file"
                            accept="image/*,.pdf"
                            className="mt-1 block w-full text-[11px] text-[#4B5563] file:mr-2 file:py-1 file:px-2.5 file:rounded-lg file:border file:border-[#E5E7EB] file:text-[11px] file:font-semibold file:bg-white"
                            onChange={(e) => {
                              const file = e.target.files?.[0];
                              if (!file) return;
                              if (file.size > 1500000) {
                                setActionMsg("Ukuran bukti transfer maksimal 1,5 MB.");
                                return;
                              }
                              const reader = new FileReader();
                              reader.onload = () => {
                                setPayForm((prev) => ({
                                  ...prev,
                                  buktiTransferUrl: String(reader.result || ""),
                                  buktiTransferName: file.name
                                }));
                              };
                              reader.readAsDataURL(file);
                            }}
                          />
                          {payForm.buktiTransferName && (
                            <span className="mt-1 inline-block text-[10.5px] text-[#0C844B]">✓ Terlampir: {payForm.buktiTransferName}</span>
                          )}
                        </label>
                      )}
                    </>
                  )}
                  {payAction === "BAYAR" && String(userRole).toLowerCase() === "owner" && (
                    <div className="space-y-2 pt-1">
                      <label className="inline-flex items-center gap-2 text-xs font-semibold text-[#111827] cursor-pointer">
                        <input
                          type="checkbox"
                          checked={payForm.otorisasiOwner}
                          onChange={(e) => setPayForm({ ...payForm, otorisasiOwner: e.target.checked })}
                        />
                        Otorisasi Khusus Owner (Pelunasan sisa pasca-3-slot setelah refund)
                      </label>
                      {payForm.otorisasiOwner && (
                        <input
                          className="bento-input"
                          placeholder="Alasan otorisasi wajib diisi (5–200 karakter)"
                          value={payForm.alasanOtorisasi}
                          onChange={(e) => setPayForm({ ...payForm, alasanOtorisasi: e.target.value })}
                          required
                        />
                      )}
                    </div>
                  )}
                  {(payAction === "REFUND" || payAction === "RETUR" || payAction === "BATAL") && (
                    <input
                      className="bento-input"
                      placeholder="Alasan / catatan wajib diisi"
                      value={payForm.catatan}
                      onChange={(e) => setPayForm({ ...payForm, catatan: e.target.value })}
                      required
                    />
                  )}
                  <button type="submit" className="btn-brand w-full py-2">Konfirmasi &amp; Simpan</button>
                </form>
              )}

              {/* Daftar Item */}
              <div className="space-y-2 text-xs">
                <div className="font-bold text-[#6B7280] uppercase text-[11px]">Rincian Barang</div>
                {(detailInv.items || []).map((it, i) => (
                  <div key={i} className="flex justify-between items-center p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB]">
                    <div>
                      <div className="font-bold text-[#111827]">{it.name || it.keterangan}</div>
                      <div className="text-[11px] text-[#6B7280] num-mono">
                        {Number(it.quantity || it.qty || 0).toLocaleString("id-ID")} pcs {it.tutupType && it.tutupType !== "Tanpa Tutup" ? `· + ${it.tutupType}` : ""}
                      </div>
                    </div>
                    <div className="num-mono font-bold text-[#111827]">
                      Rp {Number(it.subtotal || (it.quantity || it.qty || 0) * (it.price || 0)).toLocaleString("id-ID")}
                    </div>
                  </div>
                ))}
              </div>
            </div>
          );
        })()}
      </SlideOverDrawer>
    </div>
  );
}
