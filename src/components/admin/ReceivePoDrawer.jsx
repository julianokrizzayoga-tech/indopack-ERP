import { useEffect, useMemo, useRef, useState } from "react";
import { AlertTriangle, Camera, CheckCircle2, FileText, Loader2, Lock, PackageCheck, Paperclip, Plus, Sparkles, Trash2, Truck, Upload, Wallet } from "lucide-react";
import { fetchStoreApi } from "../../utils/api";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import IndoDateInput from "../shared/IndoDateInput";
import { DocUploadSlot } from "../shared/DocLightboxModal";
import { uploadBuktiKasBinary, uploadPoDocumentBinary } from "../shared/DocAttachmentsModal";

const REKENING_BAYAR_OPTIONS = [
  "1102 Bank BCA",
  "1103 Bank Mandiri",
  "1104 Bank BNI",
  "1101 Kas Tunai",
  "1105 BCA Pribadi",
];

function fileToDataUrl(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result || ""));
    reader.onerror = () => reject(new Error("Gagal membaca berkas dokumen."));
    reader.readAsDataURL(file);
  });
}

const EKSPEDISI_OPTIONS = [
  { id: "Armada Supplier / Internal", badge: "SUP", color: "bg-[#FDF2F4] text-[#8E0E24]" },
  { id: "JNE Trucking (JTR)", badge: "JNE", color: "bg-[#EFF6FF] text-[#1D4ED8]" },
  { id: "J&T Cargo", badge: "J&T", color: "bg-[#FEF2F2] text-[#DC2626]" },
  { id: "Dakota Cargo", badge: "DKT", color: "bg-[#FFFBEB] text-[#B45309]" },
  { id: "Indah Cargo", badge: "IND", color: "bg-[#ECFDF3] text-[#0C844B]" },
  { id: "Lalamove / Deliveree", badge: "LLM", color: "bg-[#FFF7ED] text-[#C2410C]" },
  { id: "Ekspedisi Lainnya", badge: "KGR", color: "bg-[#F2F4F7] text-[#4B5563]" },
];

function defaultCost(prod) {
  return Number(prod?.costPrice || Math.round((Number(prod?.price) || 350) * 0.68));
}

function normStr(v) {
  return String(v || "").trim().toLowerCase();
}

function getSupplierPricelist(supName, suppliersList = []) {
  const target = normStr(supName);
  if (!target) return [];
  const supObj = (suppliersList || []).find(
    (s) => s && typeof s === "object" && normStr(s.name || s.nama) === target
  );
  let localPricelist = [];
  try {
    const raw = localStorage.getItem("indopack_supplier_master_meta");
    const map = raw ? JSON.parse(raw) : {};
    if (Array.isArray(map?.[target]?.pricelist)) {
      localPricelist = map[target].pricelist;
    }
  } catch {
    // ignore storage errors
  }
  const serverPricelist = Array.isArray(supObj?.pricelist) ? supObj.pricelist : [];
  const merged = new Map();
  for (const pl of [...localPricelist, ...serverPricelist]) {
    if (!pl || typeof pl !== "object") continue;
    const key = normStr(pl.sku || pl.productId || pl.namaBarang);
    if (!key || Number(pl.hargaBeli || 0) <= 0) continue;
    merged.set(key, pl);
  }
  return Array.from(merged.values());
}

function findPricelistForProduct(prod, pricelist = []) {
  if (!prod || !Array.isArray(pricelist) || pricelist.length === 0) return null;
  const pId = normStr(prod.id);
  const pSku = normStr(prod.sku || prod.kodeBarang);
  const pNama = normStr(prod.name || prod.nama);
  return (
    pricelist.find((pl) => {
      const plId = normStr(pl.productId);
      const plSku = normStr(pl.sku);
      const plNama = normStr(pl.namaBarang);
      return (
        (pId && (plId === pId || plSku === pId)) ||
        (pSku && (plSku === pSku || plId === pSku)) ||
        (pNama && plNama === pNama)
      );
    }) || null
  );
}

function genPoNumber(prefix = "PO") {
  const dt = new Date().toISOString().slice(0, 10).replace(/-/g, "");
  return `${prefix}-${dt}-${String(Math.floor(Math.random() * 900) + 100)}`;
}

export default function ReceivePoDrawer({
  open,
  onClose,
  products = [],
  suppliers = [],
  purchaseOrders = [],
  initialMode = "TERIMA_PO",
  initialPo = null,
  initialReceiptId = null,
  initialMatchData = null,
  isOperator = false,
  onSuccess,
  onPreviewDoc
}) {
  const [mode, setMode] = useState("TERIMA_PO"); // TERIMA_PO | BUAT_PO | SUSUL_FAKTUR
  const [selectedPoId, setSelectedPoId] = useState("DIRECT");
  const [selectedReceiptId, setSelectedReceiptId] = useState("");
  const [supplier, setSupplier] = useState("");
  const [addingSupplier, setAddingSupplier] = useState(false);
  const [newSupplierName, setNewSupplierName] = useState("");
  const [noPo, setNoPo] = useState("");
  const [noSuratJalan, setNoSuratJalan] = useState("");
  const [tanggalTerima, setTanggalTerima] = useState(new Date().toISOString().slice(0, 10));
  const [noFakturSupplier, setNoFakturSupplier] = useState("");
  const [tanggalFaktur, setTanggalFaktur] = useState("");
  const [jatuhTempo, setJatuhTempo] = useState("");
  const [ongkirTotal, setOngkirTotal] = useState(0);
  const [ekspedisi, setEkspedisi] = useState("Armada Supplier / Internal");
  const [catatan, setCatatan] = useState("");
  const [paymentMode, setPaymentMode] = useState("TEMPO_GRNI"); // TEMPO_GRNI | PREPAID_CBD | LUNAS_KAS
  const [poCreatePayMode, setPoCreatePayMode] = useState("TEMPO_GRNI"); // TEMPO_GRNI | PREPAID_CBD
  const [rekeningBayar, setRekeningBayar] = useState("1102 Bank BCA");
  const [fakturTurunHariIni, setFakturTurunHariIni] = useState(false);
  const [items, setItems] = useState([]);
  const [docs, setDocs] = useState({ suratJalan: null, fakturSupplier: null, fisikQc: null });
  const [poAttachments, setPoAttachments] = useState([]);
  const [poAttUploading, setPoAttUploading] = useState(false);
  const [ownerApproveVariance, setOwnerApproveVariance] = useState(false);
  const [scanBusy, setScanBusy] = useState(false);
  const [scanBanner, setScanBanner] = useState(null);
  const scanInputRef = useRef(null);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState("");

  const openPos = useMemo(
    () => purchaseOrders.filter((po) => po.status !== "DITERIMA" && po.status !== "SELESAI" && po.status !== "BATAL"),
    [purchaseOrders]
  );

  const selectedPoObj = useMemo(
    () => (selectedPoId && selectedPoId !== "DIRECT" ? openPos.find((p) => p.id === selectedPoId) || initialPo || null : null),
    [selectedPoId, openPos, initialPo]
  );

  const isSelectedPoPrepaidLocked = Boolean(
    !isOperator &&
    selectedPoObj &&
    String(selectedPoObj.paymentMode || "").toUpperCase() === "PREPAID_CBD" &&
    selectedPoObj.prepaidTransactionId
  );

  const pendingFakturReceipts = useMemo(() => {
    const out = [];
    purchaseOrders.forEach((po) => {
      (po.receipts || []).forEach((r) => {
        if (!r.noFakturSupplier || !r.docs?.fakturSupplier?.id || r.matchingStatus === "MENUNGGU_FAKTUR") {
          out.push({ ...r, poSupplier: po.supplier || r.supplierName });
        }
      });
    });
    return out.sort((a, b) => String(b.createdAt || "").localeCompare(String(a.createdAt || "")));
  }, [purchaseOrders]);

  const supplierPricelist = useMemo(
    () => (isOperator ? [] : getSupplierPricelist(supplier, suppliers)),
    [supplier, suppliers, isOperator]
  );

  const categorizedProducts = useMemo(() => {
    const matched = [];
    const matchedIds = new Set();
    const others = [];
    for (const p of products) {
      const pl = findPricelistForProduct(p, supplierPricelist);
      if (pl && !isOperator) {
        matched.push({ prod: p, pl });
        matchedIds.add(String(p.id));
      } else {
        others.push(p);
      }
    }
    return { matched, matchedIds, others };
  }, [products, supplierPricelist, isOperator]);

  const resolveProdPrice = (prod, plist = supplierPricelist) => {
    if (isOperator || !prod) return { price: 0, fromPricelist: false, moq: 1000 };
    const pl = findPricelistForProduct(prod, plist);
    if (pl && Number(pl.hargaBeli || 0) > 0) {
      return { price: Number(pl.hargaBeli), fromPricelist: true, moq: Number(pl.moq || 1000) };
    }
    return { price: defaultCost(prod), fromPricelist: false, moq: 1000 };
  };

  const applyPoSelection = (po) => {
    if (!po) {
      setSelectedPoId("DIRECT");
      const firstSupName = isOperator ? "" : (suppliers[0]?.name || suppliers[0] || "");
      const plist = isOperator ? [] : getSupplierPricelist(firstSupName, suppliers);
      const firstFromPl = products.find((p) => findPricelistForProduct(p, plist));
      const first = firstFromPl || products[0];
      const resolved = resolveProdPrice(first, plist);
      const isiPerDus = Number(first?.isiPerDus || 500);
      const initQty = resolved.fromPricelist ? resolved.moq : 1000;
      setNoPo(genPoNumber("PO"));
      setNoSuratJalan("");
      setSupplier(firstSupName);
      setItems([
        {
          productId: first?.id || "",
          sku: first?.sku || first?.kodeBarang || "",
          nama: first?.name || first?.nama || "",
          vendorCode: "",
          isiPerDus,
          qtyCtn: isiPerDus > 0 ? Number((initQty / isiPerDus).toFixed(2)) : 0,
          qtyPesan: initQty,
          qtyBagus: initQty,
          qtyReject: 0,
          hargaPo: resolved.price,
          hargaFakturAktual: resolved.price,
          fromPricelist: resolved.fromPricelist,
          priceNeedsReview: false,
        }
      ]);
      return;
    }

    setSelectedPoId(po.id);
    setNoPo(po.noPo || po.id);
    setNoSuratJalan(po.noSuratJalan || "");
    setSupplier(isOperator ? "" : (po.supplier || ""));
    setOngkirTotal(isOperator ? 0 : Number(po.ongkirTotal || 0));
    if (!isOperator && String(po.paymentMode || "").toUpperCase() === "PREPAID_CBD") {
      setPaymentMode("PREPAID_CBD");
      if (po.rekeningBayar) setRekeningBayar(po.rekeningBayar);
    } else if (!isOperator) {
      setPaymentMode("TEMPO_GRNI");
    }
    setItems(
      (po.items || []).map((it) => {
        const prodMatch = products.find((p) => String(p.id) === String(it.productId) || String(p.sku) === String(it.sku));
        const isiPerDus = Number(prodMatch?.isiPerDus || 500);
        const sisa = Math.max(0, Number(it.qtyPesan ?? it.qtyPcs ?? 0) - Number(it.qtyDiterima || 0));
        const initBagus = sisa > 0 ? sisa : Number(it.qtyPesan ?? it.qtyPcs ?? 1000);
        const basePrice = Number(it.hargaPo ?? it.hargaBeli ?? 0);
        return {
          productId: it.productId || "",
          sku: it.sku || "",
          nama: it.nama || it.sku || "",
          vendorCode: it.vendorCode || "",
          isiPerDus,
          qtyCtn: isiPerDus > 0 ? Number((initBagus / isiPerDus).toFixed(2)) : 0,
          qtyPesan: Number(it.qtyPesan ?? it.qtyPcs ?? 0),
          qtyBagus: initBagus,
          qtyReject: 0,
          hargaPo: isOperator ? 0 : basePrice,
          hargaFakturAktual: isOperator ? 0 : basePrice,
          priceNeedsReview: false,
        };
      })
    );
  };

  const applyReceiptForFaktur = (rec) => {
    if (!rec) return;
    setSelectedReceiptId(rec.id);
    setNoPo(rec.noPo || rec.poId || "");
    setSupplier(rec.supplierName || rec.poSupplier || "");
    setTanggalTerima(rec.tanggalTerima || new Date().toISOString().slice(0, 10));
    setNoFakturSupplier(rec.noFakturSupplier || "");
    setTanggalFaktur(rec.tanggalFaktur || new Date().toISOString().slice(0, 10));
    setJatuhTempo(rec.jatuhTempo || "");
    setOngkirTotal(Number(rec.ongkirTotal || 0));
    setDocs({
      suratJalan: rec.docs?.suratJalan || null,
      fakturSupplier: rec.docs?.fakturSupplier || null,
      fisikQc: rec.docs?.fisikQc || null
    });
    setItems(
      (rec.items || []).map((it) => ({
        productId: it.productId || "",
        sku: it.sku || "",
        nama: it.nama || "",
        qtyPesan: Number(it.qtyPesan || 0),
        qtyBagus: Number(it.qtyBagus || 0),
        qtyReject: Number(it.qtyReject || 0),
        hargaPo: Number(it.hargaPo || it.hargaBeli || 0),
        hargaFakturAktual: Number(it.hargaFakturAktual ?? it.hargaBeli ?? it.hargaPo ?? 0)
      }))
    );
  };

  useEffect(() => {
    if (!open) return;
    const safeMode = isOperator ? "TERIMA_PO" : initialMode || "TERIMA_PO";
    setMode(safeMode);
    setError("");
    setAddingSupplier(false);
    setNewSupplierName("");
    setTanggalTerima(new Date().toISOString().slice(0, 10));
    setNoSuratJalan("");
    setNoFakturSupplier("");
    setTanggalFaktur("");
    setJatuhTempo("");
    setCatatan("");
    setPaymentMode("TEMPO_GRNI");
    setPoCreatePayMode("TEMPO_GRNI");
    setRekeningBayar("1102 Bank BCA");
    setFakturTurunHariIni(false);
    setScanBanner(null);
    setDocs({ suratJalan: null, fakturSupplier: null, fisikQc: null });
    setPoAttachments([]);

    if (safeMode === "SUSUL_FAKTUR") {
      const targetRec =
        pendingFakturReceipts.find((r) => r.id === initialReceiptId) ||
        pendingFakturReceipts[0] ||
        null;
      if (targetRec) {
        applyReceiptForFaktur(targetRec);
      } else {
        setSelectedReceiptId("");
        setItems([]);
      }
    } else if (initialMatchData?.parsed) {
      const { parsed, candidate, uploadedDoc } = initialMatchData;
      const basePo = candidate?.po || initialPo || null;
      if (basePo) {
        applyPoSelection(basePo);
      } else {
        applyPoSelection(null);
        if (!isOperator && parsed.supplierName) setSupplier(parsed.supplierName);
      }
      if (parsed.docNumber) setNoSuratJalan(parsed.docNumber);
      if (parsed.docDate) setTanggalTerima(parsed.docDate);
      if (!isOperator && parsed.docType === "INVOICE" && parsed.docNumber) {
        setFakturTurunHariIni(true);
        setNoFakturSupplier(parsed.docNumber);
        setTanggalFaktur(parsed.docDate || new Date().toISOString().slice(0, 10));
      }
      if (uploadedDoc?.id) {
        setDocs((prev) => ({
          ...prev,
          ...(!isOperator && parsed.docType === "INVOICE" ? { fakturSupplier: uploadedDoc } : { suratJalan: uploadedDoc }),
        }));
      }
      if (basePo && Array.isArray(candidate?.itemDiffs)) {
        const diffByKey = new Map();
        for (const d of candidate.itemDiffs) {
          const k = normStr(d.productId || d.sku);
          if (k) diffByKey.set(k, d);
        }
        setItems((prev) =>
          prev.map((row) => {
            const d = diffByKey.get(normStr(row.productId)) || diffByKey.get(normStr(row.sku));
            if (!d || d.status === "MISSING_IN_DOC") return row;
            const nextBagus = Number(d.docQty || 0) > 0 ? Number(d.docQty) : row.qtyBagus;
            const nextCtn = row.isiPerDus > 0 ? Number((nextBagus / row.isiPerDus).toFixed(2)) : row.qtyCtn;
            const nextHarga = !isOperator && d.docHasPrice && Number(d.docHarga || 0) > 0
              ? Number(d.docHarga)
              : row.hargaFakturAktual;
            return {
              ...row,
              qtyBagus: nextBagus,
              qtyCtn: nextCtn,
              hargaFakturAktual: nextHarga,
            };
          })
        );
      } else if (!basePo && Array.isArray(parsed.items) && parsed.items.length > 0) {
        setItems(
          parsed.items.map((it) => {
            const prod = products.find((p) => String(p.id) === String(it.productId)) || null;
            const isiPerDus = Number(it.isiPerCtn || prod?.isiPerDus || 500);
            const qtyBagus = Math.max(0, Number(it.qtyPcs || 0) || 1000);
            const unitPrice = isOperator ? 0 : Number(it.unitPrice || 0);
            return {
              productId: prod?.id || "",
              sku: prod?.sku || prod?.kodeBarang || it.vendorCode || "",
              nama: prod?.name || prod?.nama || it.nama || it.description || "",
              vendorCode: it.vendorCode || "",
              isiPerDus,
              qtyCtn: isiPerDus > 0 ? Number((qtyBagus / isiPerDus).toFixed(2)) : 0,
              qtyPesan: qtyBagus,
              qtyBagus,
              qtyReject: 0,
              hargaPo: unitPrice,
              hargaFakturAktual: unitPrice,
              priceNeedsReview: Boolean(!isOperator && it.priceNeedsReview),
            };
          })
        );
      }
    } else if (initialPo) {
      applyPoSelection(initialPo);
    } else {
      applyPoSelection(null);
    }
  }, [open, initialMode, initialPo, initialReceiptId, initialMatchData, isOperator]);

  const handleSupplierChange = (nextSup) => {
    setSupplier(nextSup);
    if (isOperator || selectedPoId !== "DIRECT") return;
    const nextPlist = getSupplierPricelist(nextSup, suppliers);
    setItems((prev) =>
      prev.map((row) => {
        const prod = products.find((p) => String(p.id) === String(row.productId));
        if (!prod) return row;
        const resolved = resolveProdPrice(prod, nextPlist);
        return {
          ...row,
          hargaPo: resolved.price,
          hargaFakturAktual: resolved.price,
          fromPricelist: resolved.fromPricelist,
        };
      })
    );
  };

  const unaddedPricelist = useMemo(
    () => categorizedProducts.matched.filter(({ prod }) => !items.some((it) => String(it.productId) === String(prod.id))),
    [categorizedProducts.matched, items]
  );

  const updateRow = (idx, field, value) => {
    setItems((prev) =>
      prev.map((row, i) => {
        if (i !== idx) return row;
        if (field === "productId") {
          const prod = products.find((p) => String(p.id) === String(value));
          const resolved = resolveProdPrice(prod);
          const isiPerDus = Number(prod?.isiPerDus || row.isiPerDus || 500);
          const nextQty = Number(row.qtyBagus || 0) > 0 ? Number(row.qtyBagus) : (resolved.fromPricelist ? resolved.moq : 1000);
          return {
            ...row,
            productId: value,
            sku: prod?.sku || prod?.kodeBarang || "",
            nama: prod?.name || prod?.nama || "",
            isiPerDus,
            qtyCtn: isiPerDus > 0 ? Number((nextQty / isiPerDus).toFixed(2)) : 0,
            qtyPesan: resolved.fromPricelist ? resolved.moq : (row.qtyPesan || nextQty),
            qtyBagus: nextQty,
            hargaPo: resolved.price,
            hargaFakturAktual: resolved.price,
            fromPricelist: resolved.fromPricelist,
            priceNeedsReview: false,
          };
        }
        if (field === "qtyCtn") {
          const ctnNum = Math.max(0, Number(value || 0));
          const isi = Number(row.isiPerDus || 500) || 500;
          const pcs = Math.round(ctnNum * isi);
          return {
            ...row,
            qtyCtn: value,
            qtyBagus: pcs > 0 ? pcs : row.qtyBagus,
            ...(mode === "BUAT_PO" && pcs > 0 ? { qtyPesan: pcs } : {}),
          };
        }
        if (field === "qtyBagus") {
          const pcs = Math.max(0, Number(value || 0));
          const isi = Number(row.isiPerDus || 500) || 500;
          return {
            ...row,
            qtyBagus: value,
            qtyCtn: isi > 0 ? Number((pcs / isi).toFixed(2)) : row.qtyCtn,
          };
        }
        if (field === "hargaFakturAktual") {
          const isDirectMode = selectedPoId === "DIRECT" || !selectedPoId;
          return {
            ...row,
            hargaFakturAktual: value,
            priceNeedsReview: false,
            ...(isDirectMode ? { hargaPo: value } : {}),
          };
        }
        return { ...row, [field]: value };
      })
    );
  };

  const addItemRow = (specificProd = null) => {
    const usedIds = new Set(items.map((it) => String(it.productId)));
    const nextPlProd =
      specificProd ||
      categorizedProducts.matched.find((m) => !usedIds.has(String(m.prod.id)))?.prod ||
      products.find((p) => !usedIds.has(String(p.id))) ||
      products[0];
    const resolved = resolveProdPrice(nextPlProd);
    const isiPerDus = Number(nextPlProd?.isiPerDus || 500);
    const initQty = resolved.fromPricelist ? resolved.moq : 1000;
    setItems((prev) => [
      ...prev,
      {
        productId: nextPlProd?.id || "",
        sku: nextPlProd?.sku || nextPlProd?.kodeBarang || "",
        nama: nextPlProd?.name || nextPlProd?.nama || "",
        vendorCode: "",
        isiPerDus,
        qtyCtn: isiPerDus > 0 ? Number((initQty / isiPerDus).toFixed(2)) : 0,
        qtyPesan: initQty,
        qtyBagus: initQty,
        qtyReject: 0,
        hargaPo: resolved.price,
        hargaFakturAktual: resolved.price,
        fromPricelist: resolved.fromPricelist,
        priceNeedsReview: false,
      }
    ]);
  };

  const handleScanDocument = async (e) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    if (file.size > 10 * 1024 * 1024) {
      setScanBanner({ ok: false, text: "Ukuran file maksimal 10 MB." });
      return;
    }
    setScanBusy(true);
    setScanBanner(null);
    setError("");
    try {
      const dataUrl = await fileToDataUrl(file);
      const parseRes = await fetchStoreApi("/purchase-orders/parse-document", {
        method: "POST",
        body: JSON.stringify({
          imageBase64: dataUrl,
          mimeType: file.type || "image/jpeg",
          fileName: file.name,
        }),
      });
      if (!parseRes?.success || !parseRes.data) {
        throw new Error(parseRes?.error || "Dokumen gagal dianalisa AI. Silakan isi manual.");
      }
      const parsed = parseRes.data;
      const isInv = parsed.docType === "INVOICE";
      if (parsed.docNumber) setNoSuratJalan(parsed.docNumber);
      if (parsed.docDate) setTanggalTerima(parsed.docDate);
      if (parsed.supplierName) setSupplier(parsed.supplierName);
      if (Number(parsed.ongkir || 0) > 0) setOngkirTotal(Number(parsed.ongkir));

      if (isInv) {
        setFakturTurunHariIni(true);
        if (parsed.docNumber) setNoFakturSupplier(parsed.docNumber);
        if (parsed.docDate) setTanggalFaktur(parsed.docDate);
      }

      if (parsed.paymentHint === "PAID") {
        setPaymentMode("PREPAID_CBD");
        setPoCreatePayMode("PREPAID_CBD");
      } else if (parsed.paymentHint === "UNPAID") {
        setPaymentMode("TEMPO_GRNI");
        setPoCreatePayMode("TEMPO_GRNI");
      }

      const nextPlist = getSupplierPricelist(parsed.supplierName || supplier, suppliers);
      const parsedItems = Array.isArray(parsed.items) ? parsed.items : [];
      if (parsedItems.length > 0 && selectedPoId === "DIRECT") {
        setItems(
          parsedItems.map((it) => {
            const prod = products.find((p) => String(p.id) === String(it.productId)) || null;
            const isiPerDus = Number(it.isiPerCtn || prod?.isiPerDus || 500);
            const qtyBagus = Math.max(0, Number(it.qtyPcs || 0) || Math.round((Number(it.qtyCtn || 1)) * isiPerDus));
            const fallbackResolved = prod ? resolveProdPrice(prod, nextPlist) : { price: 0, fromPricelist: false };
            const unitPrice = Number(it.unitPrice || 0) > 0 ? Number(it.unitPrice) : fallbackResolved.price;
            return {
              productId: prod?.id || "",
              sku: prod?.sku || prod?.kodeBarang || it.vendorCode || "",
              nama: prod?.name || prod?.nama || it.nama || it.description || "",
              vendorCode: it.vendorCode || "",
              isiPerDus,
              qtyCtn: isiPerDus > 0 ? Number((qtyBagus / isiPerDus).toFixed(2)) : Number(it.qtyCtn || 0),
              qtyPesan: qtyBagus,
              qtyBagus,
              qtyReject: 0,
              hargaPo: unitPrice,
              hargaFakturAktual: unitPrice,
              fromPricelist: Boolean(prod && fallbackResolved.fromPricelist && Number(it.unitPrice || 0) <= 0),
              priceNeedsReview: Boolean(it.priceNeedsReview),
            };
          })
        );
      }

      // Sekaligus unggah file ke lampiran PO supaya user tidak upload 2 kali
      try {
        const docCategory = mode === "BUAT_PO" ? "pi_invoice" : (isInv ? "faktur_supplier" : "surat_jalan");
        const up = await uploadPoDocumentBinary(file, docCategory);
        if (up?.meta) {
          setDocs((prev) => ({
            ...prev,
            ...(isInv ? { fakturSupplier: up.meta } : { suratJalan: up.meta }),
          }));
          setPoAttachments((prev) => [
            ...prev,
            {
              id: `ATT-SCAN-${Date.now()}`,
              docType: mode === "BUAT_PO" ? "PI_INVOICE" : (isInv ? "FAKTUR_RESMI" : "SURAT_JALAN"),
              label: parsed.docNumber ? `${isInv ? "PI/Inv" : "DO"} ${parsed.docNumber}` : file.name,
              poDocId: up.poDocId,
              fileName: up.fileName,
              mimeType: up.mimeType,
              source: mode === "BUAT_PO" ? "PO" : "PO_RECEIPT",
            },
          ]);
        }
      } catch {
        // Upload lampiran opsional, jangan gagalkan auto-fill form
      }

      const needPriceCount = parsedItems.filter((x) => x.priceNeedsReview).length;
      const unmatchedCount = parsedItems.filter((x) => !x.productId).length;
      const notes = [
        `${isInv ? "Invoice" : "Delivery Order"} ${parsed.docNumber || ""} terbaca (${parsedItems.length} item)`,
        parsed.paymentHint === "PAID" ? "terdeteksi PAID (diset ke Sudah Dibayar / CBD)" : null,
        unmatchedCount > 0 ? `${unmatchedCount} item belum cocok SKU (pilih SKU agar AI ingat ke depannya)` : null,
        needPriceCount > 0 ? `${needPriceCount} item perlu cek Harga Aktual (disorot kuning)` : null,
      ]
        .filter(Boolean)
        .join(" · ");
      setScanBanner({ ok: true, text: notes });
    } catch (err) {
      setScanBanner({ ok: false, text: err.message || "Gagal scan dokumen." });
    } finally {
      setScanBusy(false);
    }
  };

  const removeItemRow = (idx) => {
    setItems((prev) => (prev.length > 1 ? prev.filter((_, i) => i !== idx) : prev));
  };

  const handleAddPoCreateAttachment = async (e, docType = "BUKTI_TRANSFER") => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    setPoAttUploading(true);
    setError("");
    try {
      if (docType === "BUKTI_TRANSFER") {
        const up = await uploadBuktiKasBinary(file);
        setPoAttachments((prev) => [
          ...prev,
          {
            id: `ATT-TF-${Date.now()}`,
            docType: "BUKTI_TRANSFER",
            label: `Bukti Transfer (${rekeningBayar})`,
            buktiKasId: up.buktiKasId,
            fileName: up.fileName,
            mimeType: up.mimeType,
            source: "PO",
          },
        ]);
      } else {
        const cat = docType === "PI_INVOICE" ? "pi_invoice" : "dokumen_lain";
        const up = await uploadPoDocumentBinary(file, cat);
        setPoAttachments((prev) => [
          ...prev,
          {
            id: `ATT-PO-${Date.now()}`,
            docType,
            label: docType === "PI_INVOICE" ? (noFakturSupplier.trim() || file.name) : file.name,
            poDocId: up.poDocId,
            fileName: up.fileName,
            mimeType: up.mimeType,
            source: "PO",
          },
        ]);
      }
    } catch (err) {
      setError(err.message || "Gagal mengunggah lampiran PO.");
    } finally {
      setPoAttUploading(false);
    }
  };

  const breakdown = useMemo(() => {
    if (isOperator) return { rows: items, subtotalBarang: 0, ongkir: 0, grandTotal: 0, matchStatus: "MENUNGGU_FAKTUR" };
    const ongkir = Math.max(0, Math.round(Number(ongkirTotal) || 0));
    const prepared = items.map((it) => {
      const qtyCount = mode === "BUAT_PO" ? Math.max(0, Number(it.qtyPesan) || 0) : Math.max(0, Number(it.qtyBagus) || 0);
      const unitPrice = mode === "BUAT_PO" ? Math.max(0, Number(it.hargaPo) || 0) : Math.max(0, Number(it.hargaFakturAktual ?? it.hargaPo) || 0);
      const nilai = qtyCount * unitPrice;
      return { ...it, qtyCount, unitPrice, nilai };
    });
    const subtotalBarang = prepared.reduce((s, r) => s + r.nilai, 0);
    const len = prepared.length || 1;
    const rows = prepared.map((r) => {
      const proporsi = subtotalBarang > 0 ? r.nilai / subtotalBarang : 1 / len;
      const alokasiOngkir = Math.round(ongkir * proporsi);
      const hppEfektif = r.qtyCount > 0 ? Math.round((r.nilai + alokasiOngkir) / r.qtyCount) : Math.round(r.unitPrice);
      return { ...r, proporsi, alokasiOngkir, hppEfektif };
    });

    const hasFaktur = Boolean(noFakturSupplier.trim()) || Boolean(docs.fakturSupplier?.id);
    const selisihNom = rows.reduce((s, r) => s + Number(r.qtyBagus || 0) * (Number(r.hargaFakturAktual || 0) - Number(r.hargaPo || 0)), 0);
    const selisihQty = rows.reduce((s, r) => (Number(r.qtyPesan || 0) > 0 ? s + (Number(r.qtyBagus || 0) - Number(r.qtyPesan || 0)) : s), 0);
    const totalReject = rows.reduce((s, r) => s + Number(r.qtyReject || 0), 0);
    const poNominalTotal = rows.reduce((s, r) => s + Number(r.qtyPesan || r.qtyBagus || 0) * Number(r.hargaPo || 0), 0);
    const poQtyTotal = rows.reduce((s, r) => s + Number(r.qtyPesan || 0), 0);
    const nominalVariancePct = poNominalTotal > 0 ? Number(((Math.abs(selisihNom) / poNominalTotal) * 100).toFixed(2)) : 0;
    const qtyVariancePct = selectedPoId !== "DIRECT" && poQtyTotal > 0 ? Number(((Math.abs(selisihQty) / poQtyTotal) * 100).toFixed(2)) : 0;
    const exceedsTolerance2Pct = hasFaktur && (nominalVariancePct > 2 || qtyVariancePct > 2);

    let matchStatus = "MENUNGGU_FAKTUR";
    if (hasFaktur) {
      if (selisihNom !== 0) matchStatus = "SELISIH_HARGA";
      else if ((selectedPoId !== "DIRECT" && selisihQty !== 0) || totalReject > 0) matchStatus = "SELISIH_QTY";
      else matchStatus = "MATCHED";
    }

    return {
      rows,
      subtotalBarang,
      ongkir,
      grandTotal: subtotalBarang + ongkir,
      matchStatus,
      selisihNom,
      nominalVariancePct,
      qtyVariancePct,
      exceedsTolerance2Pct
    };
  }, [items, ongkirTotal, mode, noFakturSupplier, docs.fakturSupplier, selectedPoId, isOperator]);

  const handleCreateSupplierInline = async () => {
    const clean = newSupplierName.trim();
    if (!clean) return;
    await fetchStoreApi("/purchase-orders/suppliers", {
      method: "POST",
      body: JSON.stringify({ name: clean })
    });
    setSupplier(clean);
    setNewSupplierName("");
    setAddingSupplier(false);
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setError("");
    setSubmitting(true);
    try {
      if (mode === "SUSUL_FAKTUR") {
        if (!selectedReceiptId) throw new Error("Pilih penerimaan barang yang akan dilampirkan fakturnya.");
        if (!noFakturSupplier.trim() && !docs.fakturSupplier?.id) {
          throw new Error("Isi No. Faktur Supplier atau unggah Foto/PDF Faktur Supplier.");
        }
        const res = await fetchStoreApi(`/purchase-orders/receipts/${encodeURIComponent(selectedReceiptId)}/attach-faktur`, {
          method: "POST",
          body: JSON.stringify({
            noFakturSupplier: noFakturSupplier.trim(),
            tanggalFaktur: tanggalFaktur || new Date().toISOString().slice(0, 10),
            jatuhTempo,
            ongkirTotal: Number(ongkirTotal) || 0,
            ownerApproveVariance,
            docs,
            items: items.map((it) => ({
              productId: it.productId,
              sku: it.sku,
              hargaFakturAktual: Number(it.hargaFakturAktual) || 0
            }))
          })
        });
        if (!res?.success) throw new Error(res?.error || "Gagal menyimpan faktur supplier.");
        onSuccess?.();
        onClose?.();
        return;
      }

      if (mode === "BUAT_PO") {
        if (!supplier.trim()) throw new Error("Pilih atau tambahkan nama supplier.");
        const isPrepaidPo = poCreatePayMode === "PREPAID_CBD";
        const res = await fetchStoreApi("/purchase-orders", {
          method: "POST",
          body: JSON.stringify({
            noPo: noPo.trim() || genPoNumber("PO"),
            supplier: supplier.trim(),
            tanggal: tanggalTerima,
            ongkirTotal: Number(ongkirTotal) || 0,
            ekspedisi,
            catatan: ekspedisi ? `[${ekspedisi}] ${catatan}`.trim() : catatan,
            paymentMode: poCreatePayMode,
            prepaidPaid: isPrepaidPo,
            rekeningBayar: isPrepaidPo ? rekeningBayar : "",
            noFakturSupplier: noFakturSupplier.trim(),
            jatuhTempo: !isPrepaidPo ? jatuhTempo : "",
            attachments: poAttachments,
            terimaLangsung: false,
            items: items.map((it) => ({
              productId: it.productId,
              sku: it.sku,
              nama: it.nama,
              qtyPesan: Number(it.qtyPesan) || 0,
              hargaPo: Number(it.hargaPo) || 0,
            }))
          })
        });
        if (!res?.success) throw new Error(res?.error || "Gagal menyimpan PO Supplier.");
        onSuccess?.();
        onClose?.();
        return;
      }

      // MODE: TERIMA_PO (existing PO or receive-direct)
      const isExistingPo = selectedPoId && selectedPoId !== "DIRECT";
      if (!isExistingPo && !isOperator && !supplier.trim()) {
        throw new Error("Nama supplier wajib dipilih untuk penerimaan langsung.");
      }
      if (!isOperator && items.some((it) => !it.productId)) {
        throw new Error("Pilih padanan SKU Gudang pada setiap baris barang terlebih dahulu.");
      }

      const effectivePayMode = isSelectedPoPrepaidLocked ? "PREPAID_CBD" : paymentMode;
      const includeFaktur = !isOperator && (fakturTurunHariIni || Boolean(noFakturSupplier.trim()) || Boolean(docs.fakturSupplier?.id));
      const payload = {
        noPo: noPo.trim() || genPoNumber("PO-DIR"),
        noSuratJalan: noSuratJalan.trim(),
        supplier: isOperator ? "Supplier PO" : supplier.trim(),
        tanggalTerima,
        catatan,
        docs: isOperator
          ? { suratJalan: docs.suratJalan, fisikQc: docs.fisikQc }
          : {
              suratJalan: docs.suratJalan,
              fakturSupplier: includeFaktur ? docs.fakturSupplier : null,
              fisikQc: docs.fisikQc,
            },
        ...(isOperator
          ? {}
          : {
              noFakturSupplier: includeFaktur ? noFakturSupplier.trim() : "",
              tanggalFaktur: includeFaktur ? (tanggalFaktur || (noFakturSupplier.trim() ? tanggalTerima : "")) : "",
              jatuhTempo: includeFaktur ? jatuhTempo : "",
              ongkirTotal: Number(ongkirTotal) || 0,
              paymentMode: effectivePayMode,
              rekeningBayar: effectivePayMode === "LUNAS_KAS" ? rekeningBayar : "",
              buatHutangGrni: effectivePayMode === "TEMPO_GRNI"
            }),
        items: items.map((it) => {
          const actualHarga = Number(it.hargaFakturAktual ?? it.hargaPo ?? 0);
          return {
            productId: it.productId,
            sku: it.sku,
            nama: it.nama,
            vendorCode: it.vendorCode || "",
            qtyPesan: Number(it.qtyPesan || 0),
            qtyBagus: Number(it.qtyBagus || 0),
            qtyReject: Number(it.qtyReject || 0),
            ...(isOperator
              ? {}
              : {
                  hargaPo: isExistingPo ? Number(it.hargaPo || 0) : actualHarga,
                  hargaFakturAktual: actualHarga > 0 ? actualHarga : undefined,
                })
          };
        })
      };

      const endpoint = isExistingPo
        ? `/purchase-orders/${encodeURIComponent(selectedPoId)}/receive`
        : "/purchase-orders/receive-direct";
      const res = await fetchStoreApi(endpoint, {
        method: "POST",
        body: JSON.stringify(payload)
      });
      if (!res?.success) throw new Error(res?.error || "Gagal mencatat penerimaan barang PO.");
      onSuccess?.();
      onClose?.();
    } catch (err) {
      setError(err.message || "Terjadi kesalahan saat memproses data PO.");
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <SlideOverDrawer
      open={open}
      onClose={onClose}
      title={isOperator ? "Terima Barang PO (Blind Receiving QC)" : "PO Supplier & Terima Barang Masuk"}
      subtitle={
        isOperator
          ? "Catat kuantitas fisik bagus/reject QC dan unggah lampiran Surat Jalan (tanpa nominal harga)"
          : "Kelola pemesanan PO, penerimaan barang multi-SKU, alokasi ongkir FIFO, dan susulan faktur supplier"
      }
      widthClass="max-w-3xl"
    >
      <form onSubmit={handleSubmit} className="space-y-4">
        {/* Mode Switcher Pills */}
        {!isOperator && (
          <div className="flex flex-wrap items-center gap-1.5 pb-2 border-b border-[#E5E7EB]">
            {[
              { id: "TERIMA_PO", label: "Terima Barang PO" },
              { id: "BUAT_PO", label: "Buat PO Baru" },
              { id: "SUSUL_FAKTUR", label: `Susulkan Faktur (${pendingFakturReceipts.length})` }
            ].map((m) => (
              <button
                key={m.id}
                type="button"
                onClick={() => {
                  setMode(m.id);
                  setError("");
                  if (m.id === "SUSUL_FAKTUR" && pendingFakturReceipts[0]) {
                    applyReceiptForFaktur(pendingFakturReceipts[0]);
                  } else if (m.id === "BUAT_PO") {
                    applyPoSelection(null);
                  }
                }}
                className={`px-3.5 py-1.5 rounded-full text-xs font-semibold cursor-pointer ${
                  mode === m.id ? "bg-[#8E0E24] text-white" : "bg-[#F2F4F7] text-[#111827] hover:bg-[#E5E7EB]"
                }`}
              >
                {m.label}
              </button>
            ))}
          </div>
        )}

        {error && (
          <div className="rounded-[12px] border border-[#F5C2C7] bg-[#FDF2F4] p-3 text-xs font-semibold text-[#8E0E24] flex items-center gap-2">
            <AlertTriangle size={15} className="shrink-0" /> {error}
          </div>
        )}

        {/* Zona Scan & Auto-Fill PI / DO / Invoice AI */}
        {!isOperator && (mode === "BUAT_PO" || (mode === "TERIMA_PO" && selectedPoId === "DIRECT")) && !initialMatchData?.candidate && (
          <div className="rounded-[16px] border border-[#F5C2C7] dark:border-[#8E0E24]/50 bg-[#FDF2F4]/70 dark:bg-[#8E0E24]/15 p-3.5 space-y-2">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div className="min-w-0">
                <div className="text-xs font-extrabold text-[#8E0E24] dark:text-[#FCA5A5] flex items-center gap-1.5">
                  <Sparkles size={14} className="shrink-0" />
                  <span>
                    {mode === "BUAT_PO"
                      ? "Scan Soft File PI Invoice / Penawaran Supplier (AI Auto-Fill)"
                      : "Scan Foto DO / Invoice Supplier (Auto-Fill AI)"}
                  </span>
                </div>
                <p className="text-[11px] text-[#6B7280] dark:text-[#D1D5DB] mt-0.5">
                  {mode === "BUAT_PO"
                    ? "Upload PI Invoice / penawaran — item, jumlah, harga & supplier otomatis terisi + file menempel ke arsip PO."
                    : "Upload foto DO / Surat Jalan / Faktur — item, jumlah & supplier otomatis terisi (tetap bisa dikoreksi) + otomatis tersimpan ke lampiran."}
                </p>
              </div>
              <input
                ref={scanInputRef}
                type="file"
                accept="image/jpeg,image/png,image/webp,application/pdf"
                onChange={handleScanDocument}
                className="hidden"
                disabled={scanBusy}
              />
              <button
                type="button"
                disabled={scanBusy}
                onClick={() => scanInputRef.current?.click()}
                className="btn-brand py-1.5 px-3 text-xs shrink-0"
              >
                {scanBusy ? <Loader2 size={13} className="animate-spin" /> : <Camera size={13} />}
                <span>{scanBusy ? "Membaca Dokumen..." : mode === "BUAT_PO" ? "Scan PI / Penawaran" : "Scan DO / Invoice"}</span>
              </button>
            </div>
            {scanBanner && (
              <div
                className={`rounded-xl px-3 py-2 text-[11px] font-semibold flex items-center gap-2 ${
                  scanBanner.ok
                    ? "bg-[#ECFDF3] dark:bg-[#064E3B]/40 text-[#0C844B] dark:text-[#6EE7B7] border border-[#BBF7D0]"
                    : "bg-white dark:bg-[#111827] text-[#8E0E24] dark:text-[#FCA5A5] border border-[#F5C2C7]"
                }`}
              >
                {scanBanner.ok ? <CheckCircle2 size={13} className="shrink-0" /> : <AlertTriangle size={13} className="shrink-0" />}
                <span>{scanBanner.text}</span>
              </div>
            )}
          </div>
        )}

        {/* Hasil Analisa AI: PO Awal vs Surat Jalan / DO (Sebelum User ACC Masuk Stok) */}
        {mode === "TERIMA_PO" && initialMatchData?.candidate && (() => {
          const cand = initialMatchData.candidate;
          const exact = Boolean(cand.isExactMatch);
          return (
            <div
              className={`rounded-[16px] border p-3.5 space-y-2.5 text-xs ${
                exact
                  ? "border-[#BBF7D0] bg-[#ECFDF3] dark:bg-[#064E3B]/25"
                  : "border-[#FDE68A] bg-[#FFFBEB] dark:bg-[#78350F]/25"
              }`}
            >
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div className={`font-extrabold flex items-center gap-1.5 ${exact ? "text-[#0C844B] dark:text-[#6EE7B7]" : "text-[#B45309] dark:text-[#FCD34D]"}`}>
                  {exact ? <CheckCircle2 size={15} /> : <AlertTriangle size={15} />}
                  <span>
                    Hasil Analisa AI (PO vs Surat Jalan): {exact ? "100% Cocok — Siap ACC Masuk Stok" : "Ditemukan Selisih Qty / Harga — Periksa Sebelum ACC"}
                  </span>
                </div>
                <span className="px-2 py-0.5 rounded-full bg-white dark:bg-[#111827] border border-[#E5E7EB] text-[10.5px] font-bold num-mono">
                  Skor Kecocokan: {cand.score}%
                </span>
              </div>
              <div className="space-y-1">
                {(cand.itemDiffs || []).map((d, idx) => (
                  <div key={idx} className="flex flex-wrap items-center justify-between gap-2 rounded-lg bg-white/85 dark:bg-[#111827]/70 px-2.5 py-1.5 text-[11px]">
                    <span className="font-semibold text-[#111827] dark:text-[#F3F4F6] truncate max-w-[260px]">
                      {d.nama || d.sku} ({d.sku || "-"})
                    </span>
                    <div className="flex items-center gap-2 num-mono">
                      <span className="text-[#6B7280]">PO: {Number(d.poQty || 0).toLocaleString("id-ID")} pcs</span>
                      <span className="font-bold text-[#111827] dark:text-[#F3F4F6]">DO: {Number(d.docQty || 0).toLocaleString("id-ID")} pcs</span>
                      <span
                        className={`px-1.5 py-0.5 rounded text-[10px] font-bold ${
                          d.status === "MATCH"
                            ? "bg-[#ECFDF3] text-[#0C844B]"
                            : d.status === "EXTRA_IN_DOC" || d.status === "MISSING_IN_DOC"
                              ? "bg-[#FDF2F4] text-[#8E0E24]"
                              : "bg-[#FEF3C7] text-[#B45309]"
                        }`}
                      >
                        {d.status === "MATCH"
                          ? "COCOK"
                          : d.status === "QTY_DIFF"
                            ? `BEDA QTY (${d.qtyDiff > 0 ? "+" : ""}${d.qtyDiff})`
                            : d.status === "PRICE_DIFF"
                              ? `BEDA HARGA`
                              : d.status === "MISSING_IN_DOC"
                                ? "TIDAK ADA DI DO"
                                : "TAMBAHAN DI DO"}
                      </span>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          );
        })()}

        {/* Mode SUSUL_FAKTUR selector */}
        {mode === "SUSUL_FAKTUR" && (
          <div className="bento-card p-3.5 space-y-2 bg-[#F8F9FA]">
            <label className="block text-[11px] font-bold uppercase text-[#6B7280]">
              Pilih Penerimaan Barang Menunggu Faktur
            </label>
            {pendingFakturReceipts.length === 0 ? (
              <p className="text-xs text-[#0C844B] font-semibold">Semua penerimaan barang sudah dilengkapi Faktur Supplier.</p>
            ) : (
              <select
                className="bento-input text-xs"
                value={selectedReceiptId}
                onChange={(e) => {
                  const rec = pendingFakturReceipts.find((r) => r.id === e.target.value);
                  if (rec) applyReceiptForFaktur(rec);
                }}
              >
                {pendingFakturReceipts.map((r) => (
                  <option key={r.id} value={r.id}>
                    {r.noPo} · {r.supplierName || r.poSupplier} · {r.tanggalTerima} ({(r.items || []).length} SKU)
                  </option>
                ))}
              </select>
            )}
          </div>
        )}

        {/* Mode TERIMA_PO existing PO selector */}
        {mode === "TERIMA_PO" && openPos.length > 0 && (
          <div className="bento-card p-3.5 space-y-1.5 bg-[#F8F9FA]">
            <label className="block text-[11px] font-bold uppercase text-[#6B7280]">
              Sumber Penerimaan Barang
            </label>
            <select
              className="bento-input text-xs"
              value={selectedPoId}
              onChange={(e) => {
                const val = e.target.value;
                if (val === "DIRECT") applyPoSelection(null);
                else applyPoSelection(openPos.find((p) => p.id === val) || null);
              }}
            >
              <option value="DIRECT">+ Penerimaan Langsung (Tanpa PO Terbuka)</option>
              {openPos.map((po) => (
                <option key={po.id} value={po.id}>
                  {po.noPo || po.id} · {!isOperator ? `${po.supplier} · ` : ""}{po.status} ({(po.items || []).length} SKU)
                </option>
              ))}
            </select>
          </div>
        )}

        {/* Header Meta Fields */}
        {mode !== "SUSUL_FAKTUR" && (
          <div className={`grid grid-cols-1 sm:grid-cols-2 ${mode === "TERIMA_PO" ? "lg:grid-cols-4" : "sm:grid-cols-3"} gap-3`}>
            <div>
              <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Nomor PO (Internal)</label>
              <input
                className="bento-input num-mono text-xs"
                value={noPo}
                onChange={(e) => setNoPo(e.target.value)}
                required
              />
            </div>

            {mode === "TERIMA_PO" && (
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">No. DO / Surat Jalan</label>
                <input
                  className="bento-input num-mono text-xs"
                  placeholder="Mis. IAT-26-4176"
                  value={noSuratJalan}
                  onChange={(e) => setNoSuratJalan(e.target.value)}
                />
              </div>
            )}

            <div>
              <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
                {mode === "BUAT_PO" ? "Tanggal PO" : "Tanggal Terima"}
              </label>
              <IndoDateInput
                size="sm"
                value={tanggalTerima}
                onChange={(iso) => setTanggalTerima(iso)}
                required
                ariaLabel="Tanggal Terima Barang"
              />
            </div>

            {!isOperator && (
              <div>
                <div className="flex items-center justify-between mb-1">
                  <label className="text-[11px] font-bold uppercase text-[#6B7280]">Supplier</label>
                  <button
                    type="button"
                    onClick={() => setAddingSupplier((v) => !v)}
                    className="text-[11px] font-bold text-[#8E0E24] hover:underline cursor-pointer"
                  >
                    {addingSupplier ? "Batal" : "+ Supplier"}
                  </button>
                </div>
                {addingSupplier || suppliers.length === 0 ? (
                  <div className="flex gap-1.5">
                    <input
                      className="bento-input text-xs flex-1"
                      placeholder="Nama supplier..."
                      value={addingSupplier ? newSupplierName : supplier}
                      onChange={(e) => {
                        if (addingSupplier) setNewSupplierName(e.target.value);
                        else setSupplier(e.target.value);
                      }}
                      required
                    />
                    {addingSupplier && (
                      <button type="button" onClick={handleCreateSupplierInline} className="btn-brand text-xs py-1.5 px-3">
                        Simpan
                      </button>
                    )}
                  </div>
                ) : (
                  <select
                    className="bento-input text-xs"
                    value={supplier}
                    onChange={(e) => handleSupplierChange(e.target.value)}
                    disabled={selectedPoId !== "DIRECT"}
                    required
                  >
                    <option value="">-- Pilih Supplier --</option>
                    {suppliers.map((sup) => {
                      const sName = typeof sup === "string" ? sup : sup.name;
                      return (
                        <option key={sName} value={sName}>{sName}</option>
                      );
                    })}
                  </select>
                )}
              </div>
            )}
          </div>
        )}

        {/* Item Rows Multi-SKU */}
        <div className="rounded-[16px] border border-[#E5E7EB] dark:border-[#30363D] bg-[#F8F9FA] dark:bg-[#161B22] p-4 space-y-3">
          <div className="flex items-center justify-between">
            <div className="text-xs font-bold text-[#111827] dark:text-[#F3F4F6] flex items-center gap-1.5">
              <PackageCheck size={14} className="text-[#8E0E24]" />
              <span>Rincian Barang ({items.length} SKU)</span>
            </div>
            {mode !== "SUSUL_FAKTUR" && selectedPoId === "DIRECT" && (
              <button
                type="button"
                onClick={() => addItemRow()}
                className="inline-flex items-center gap-1 text-xs font-bold text-[#8E0E24] hover:underline cursor-pointer"
              >
                <Plus size={13} /> Tambah Baris SKU
              </button>
            )}
          </div>

          {!isOperator && mode !== "SUSUL_FAKTUR" && selectedPoId === "DIRECT" && unaddedPricelist.length > 0 && (
            <div className="rounded-xl border border-[#BBF7D0] bg-[#ECFDF3] dark:border-[#0C844B]/40 dark:bg-[#064E3B]/25 p-2.5 space-y-1.5">
              <div className="text-[11px] font-bold text-[#0C844B] dark:text-[#6EE7B7]">
                ★ Katalog Cepat {supplier} ({unaddedPricelist.length} SKU belum masuk daftar — klik untuk tambah)
              </div>
              <div className="flex flex-wrap gap-1.5">
                {unaddedPricelist.map(({ prod, pl }) => (
                  <button
                    key={prod.id}
                    type="button"
                    onClick={() => addItemRow(prod)}
                    className="px-2 py-0.5 rounded-full text-[10.5px] font-semibold num-mono border bg-white text-[#0C844B] border-[#A7F3D0] hover:bg-[#D1FAE5] dark:bg-[#111827] dark:text-[#6EE7B7] dark:border-[#0C844B]/50 cursor-pointer transition-colors"
                  >
                    + {prod.sku || prod.name} · Rp {Number(pl.hargaBeli).toLocaleString("id-ID")}
                  </button>
                ))}
              </div>
            </div>
          )}

          <div className="space-y-2.5">
            {breakdown.rows.map((row, idx) => (
              <div key={idx} className="rounded-xl bg-white dark:bg-[#0D1117] border border-[#E5E7EB] dark:border-[#30363D] p-3 space-y-2">
                {row.vendorCode && (
                  <div className="flex flex-wrap items-center gap-1.5 text-[10.5px]">
                    <span className="px-2 py-0.5 rounded-full bg-[#EFF6FF] dark:bg-[#1E3A8A]/30 text-[#1D4ED8] dark:text-[#93C5FD] font-semibold num-mono">
                      Kode Supplier: {row.vendorCode}
                    </span>
                    {!row.productId && (
                      <span className="px-2 py-0.5 rounded-full bg-[#FEF3C7] dark:bg-[#78350F]/30 text-[#B45309] dark:text-[#FCD34D] font-semibold">
                        Pilih SKU Gudang agar sistem ingat alias ini otomatis
                      </span>
                    )}
                  </div>
                )}
                <div className="grid grid-cols-12 gap-2 items-end">
                  <div className={isOperator ? "col-span-12 sm:col-span-5" : mode === "BUAT_PO" ? "col-span-12 sm:col-span-4" : "col-span-12 sm:col-span-4"}>
                    <div className="flex items-center justify-between gap-1 mb-0.5">
                      <label className="block text-[10px] font-bold uppercase text-[#6B7280] dark:text-[#9CA3AF]">SKU / Bahan</label>
                      {row.fromPricelist && !isOperator && (
                        <span className="px-1.5 py-0.2 rounded bg-[#ECFDF3] dark:bg-[#064E3B]/30 text-[#0C844B] dark:text-[#6EE7B7] text-[9.5px] font-bold">
                          Pricelist Vendor
                        </span>
                      )}
                    </div>
                    <select
                      className="bento-input text-xs"
                      value={row.productId}
                      disabled={mode === "SUSUL_FAKTUR" || selectedPoId !== "DIRECT"}
                      onChange={(e) => updateRow(idx, "productId", e.target.value)}
                      required
                    >
                      <option value="">-- Pilih SKU Gudang --</option>
                      {categorizedProducts.matched.length > 0 && !isOperator ? (
                        <>
                          <optgroup label={`★ Vendor Pricelist (${supplier})`}>
                            {categorizedProducts.matched.map(({ prod, pl }) => (
                              <option key={prod.id} value={prod.id}>
                                ★ {prod.name || prod.nama} ({prod.sku || prod.kodeBarang || prod.id}) — Rp {Number(pl.hargaBeli).toLocaleString("id-ID")}
                              </option>
                            ))}
                          </optgroup>
                          <optgroup label="Semua SKU Gudang">
                            {categorizedProducts.others.map((p) => (
                              <option key={p.id} value={p.id}>
                                {p.name || p.nama} ({p.sku || p.kodeBarang || p.id})
                              </option>
                            ))}
                          </optgroup>
                        </>
                      ) : (
                        products.map((p) => (
                          <option key={p.id} value={p.id}>
                            {p.name || p.nama} ({p.sku || p.kodeBarang || p.id})
                          </option>
                        ))
                      )}
                    </select>
                  </div>

                  {mode === "BUAT_PO" ? (
                    <>
                      <div className="col-span-5 sm:col-span-2">
                        <label className="block text-[10px] font-bold uppercase text-[#6B7280] mb-0.5">Ctn (Isi {row.isiPerDus || 500})</label>
                        <input
                          type="number"
                          min={0}
                          step="0.5"
                          className="bento-input num-mono text-xs"
                          value={row.qtyCtn ?? ""}
                          onChange={(e) => updateRow(idx, "qtyCtn", e.target.value)}
                        />
                      </div>
                      <div className="col-span-7 sm:col-span-2">
                        <label className="block text-[10px] font-bold uppercase text-[#6B7280] mb-0.5">Qty Pesan (Pcs)</label>
                        <input
                          type="number"
                          min={1}
                          className="bento-input num-mono text-xs"
                          value={row.qtyPesan}
                          onChange={(e) => updateRow(idx, "qtyPesan", e.target.value)}
                          required
                        />
                      </div>
                    </>
                  ) : (
                    <>
                      {mode === "TERIMA_PO" && (
                        <div className="col-span-4 sm:col-span-1">
                          <label className="block text-[10px] font-bold uppercase text-[#6B7280] mb-0.5" title={`1 Ctn = ${row.isiPerDus || 500} pcs`}>Ctn</label>
                          <input
                            type="number"
                            min={0}
                            step="0.5"
                            className="bento-input num-mono text-xs"
                            value={row.qtyCtn ?? ""}
                            onChange={(e) => updateRow(idx, "qtyCtn", e.target.value)}
                          />
                        </div>
                      )}
                      <div className={mode === "SUSUL_FAKTUR" ? "col-span-6 sm:col-span-2" : "col-span-4 sm:col-span-2"}>
                        <label className="block text-[10px] font-bold uppercase text-[#6B7280] mb-0.5">Qty Bagus</label>
                        <input
                          type="number"
                          min={0}
                          disabled={mode === "SUSUL_FAKTUR"}
                          className="bento-input num-mono text-xs"
                          value={row.qtyBagus}
                          onChange={(e) => updateRow(idx, "qtyBagus", e.target.value)}
                          required
                        />
                      </div>
                      <div className={mode === "SUSUL_FAKTUR" ? "col-span-6 sm:col-span-2" : "col-span-4 sm:col-span-2"}>
                        <label className="block text-[10px] font-bold uppercase text-[#6B7280] mb-0.5">Reject QC</label>
                        <input
                          type="number"
                          min={0}
                          disabled={mode === "SUSUL_FAKTUR"}
                          className="bento-input num-mono text-xs text-[#8E0E24]"
                          value={row.qtyReject}
                          onChange={(e) => updateRow(idx, "qtyReject", e.target.value)}
                        />
                      </div>
                    </>
                  )}

                  {!isOperator && (
                    <div className={mode === "BUAT_PO" ? "col-span-10 sm:col-span-3" : "col-span-10 sm:col-span-2"}>
                      <label className="block text-[10px] font-bold uppercase text-[#6B7280] mb-0.5">
                        {mode === "BUAT_PO" ? "Harga PO/pcs" : row.priceNeedsReview ? "Cek Harga!" : "Harga Aktual"}
                      </label>
                      <input
                        type="number"
                        min={0}
                        className={`bento-input num-mono text-xs ${
                          row.priceNeedsReview ? "border-[#F59E0B] bg-[#FFFBEB] dark:bg-[#78350F]/30 text-[#B45309] dark:text-[#FCD34D]" : ""
                        }`}
                        value={mode === "BUAT_PO" ? row.hargaPo : row.hargaFakturAktual}
                        onChange={(e) => updateRow(idx, mode === "BUAT_PO" ? "hargaPo" : "hargaFakturAktual", e.target.value)}
                        required
                      />
                    </div>
                  )}

                  {mode !== "SUSUL_FAKTUR" && selectedPoId === "DIRECT" && (
                    <div className="col-span-2 sm:col-span-1 flex justify-end">
                      <button
                        type="button"
                        onClick={() => removeItemRow(idx)}
                        disabled={items.length === 1}
                        className="p-1.5 rounded-lg text-[#6B7280] hover:text-[#8E0E24] hover:bg-[#FDF2F4] disabled:opacity-30 cursor-pointer"
                        title="Hapus baris"
                      >
                        <Trash2 size={14} />
                      </button>
                    </div>
                  )}
                </div>

                {!isOperator && (
                  <div className="flex flex-wrap items-center justify-between gap-2 pt-2 border-t border-[#F3F4F6] text-[11px]">
                    <span className="text-[#6B7280]">
                      Subtotal: <b className="num-mono text-[#111827]">Rp {Number(row.nilai || 0).toLocaleString("id-ID")}</b> ({Math.round((row.proporsi || 0) * 100)}%)
                    </span>
                    <span className="text-[#6B7280]">
                      Alokasi Ongkir: <b className="num-mono text-[#111827]">Rp {Number(row.alokasiOngkir || 0).toLocaleString("id-ID")}</b>
                    </span>
                    <span className="font-bold text-[#8E0E24]">
                      HPP FIFO Efektif: <span className="num-mono">Rp {Number(row.hppEfektif || 0).toLocaleString("id-ID")}/pcs</span>
                    </span>
                  </div>
                )}
              </div>
            ))}
          </div>
        </div>

        {/* Tab BUAT_PO: Pembayaran PO (Tempo / Prepaid + Bukti TF), PI Invoice, Ekspedisi & Ongkir */}
        {!isOperator && mode === "BUAT_PO" && (
          <div className="space-y-3">
            <div className="rounded-[16px] border border-[#E5E7EB] dark:border-[#374151] bg-[#F8F9FA] dark:bg-[#161B22] p-3.5 space-y-3 text-xs">
              <div className="flex items-center gap-1.5 font-bold text-[#111827] dark:text-[#F3F4F6]">
                <Wallet size={14} className="text-[#8E0E24]" />
                <span>Skema Pembayaran PO Supplier</span>
              </div>
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                {[
                  {
                    id: "TEMPO_GRNI",
                    title: "Tempo / Hutang (Bayar Nanti)",
                    desc: "Cashflow belum dipotong sekarang; hutang baru dicatat saat barang & faktur datang.",
                  },
                  {
                    id: "PREPAID_CBD",
                    title: "Prepaid / Bayar di Muka (CBD)",
                    desc: "Langsung potong Cashflow rekening BCA saat PO dibuat. Saat barang tiba nanti tidak potong kas lagi.",
                  },
                ].map((opt) => {
                  const active = poCreatePayMode === opt.id;
                  return (
                    <button
                      key={opt.id}
                      type="button"
                      onClick={() => setPoCreatePayMode(opt.id)}
                      className={`text-left p-2.5 rounded-xl border transition-colors cursor-pointer ${
                        active
                          ? "border-[#8E0E24] bg-[#FDF2F4] dark:bg-[#8E0E24]/20"
                          : "border-[#E5E7EB] dark:border-[#374151] bg-white dark:bg-[#111827] hover:border-[#8E0E24]/40"
                      }`}
                    >
                      <div className={`font-bold text-xs ${active ? "text-[#8E0E24] dark:text-[#FCA5A5]" : "text-[#111827] dark:text-[#F3F4F6]"}`}>
                        {opt.title}
                      </div>
                      <div className="text-[10.5px] text-[#6B7280] dark:text-[#9CA3AF] mt-0.5 leading-snug">
                        {opt.desc}
                      </div>
                    </button>
                  );
                })}
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                <div>
                  <label className="block text-[10.5px] font-bold uppercase text-[#6B7280] mb-1">
                    No. PI Invoice / Referensi Supplier
                  </label>
                  <input
                    className="bento-input num-mono text-xs"
                    placeholder="Mis. PIINVIAT191026 (opsional)"
                    value={noFakturSupplier}
                    onChange={(e) => setNoFakturSupplier(e.target.value)}
                  />
                </div>
                {poCreatePayMode === "PREPAID_CBD" ? (
                  <div>
                    <label className="block text-[10.5px] font-bold uppercase text-[#6B7280] mb-1">
                      Rekening Sumber (Potong Cashflow Otomatis)
                    </label>
                    <select
                      className="bento-input text-xs"
                      value={rekeningBayar}
                      onChange={(e) => setRekeningBayar(e.target.value)}
                    >
                      {REKENING_BAYAR_OPTIONS.map((rek) => (
                        <option key={rek} value={rek}>{rek}</option>
                      ))}
                    </select>
                  </div>
                ) : (
                  <div>
                    <label className="block text-[10.5px] font-bold uppercase text-[#6B7280] mb-1">
                      Estimasi Tanggal Jatuh Tempo (Opsional)
                    </label>
                    <IndoDateInput
                      size="sm"
                      value={jatuhTempo}
                      onChange={(iso) => setJatuhTempo(iso)}
                      ariaLabel="Jatuh Tempo"
                    />
                  </div>
                )}
              </div>

              <div className="space-y-2 pt-1 border-t border-[#E5E7EB]">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="text-[11px] font-bold text-[#111827] dark:text-[#F3F4F6] flex items-center gap-1">
                    <Paperclip size={12} className="text-[#8E0E24]" />
                    Lampiran PO ({poAttachments.length} file · Otomatis sinkron ke Cashflow)
                  </span>
                  <div className="flex flex-wrap items-center gap-1.5">
                    <label className="btn-secondary py-1 px-2.5 text-[11px] cursor-pointer">
                      {poAttUploading ? <Loader2 size={12} className="animate-spin" /> : <Upload size={12} />}
                      <span>+ Upload Soft File PI</span>
                      <input
                        type="file"
                        accept="image/jpeg,image/png,image/webp,application/pdf"
                        onChange={(e) => handleAddPoCreateAttachment(e, "PI_INVOICE")}
                        disabled={poAttUploading}
                        className="hidden"
                      />
                    </label>
                    {poCreatePayMode === "PREPAID_CBD" && (
                      <label className="btn-brand py-1 px-2.5 text-[11px] cursor-pointer">
                        {poAttUploading ? <Loader2 size={12} className="animate-spin" /> : <Upload size={12} />}
                        <span>+ Upload Bukti Transfer BCA</span>
                        <input
                          type="file"
                          accept="image/jpeg,image/png,image/webp,application/pdf"
                          onChange={(e) => handleAddPoCreateAttachment(e, "BUKTI_TRANSFER")}
                          disabled={poAttUploading}
                          className="hidden"
                        />
                      </label>
                    )}
                  </div>
                </div>
                {poAttachments.length > 0 && (
                  <div className="flex flex-wrap gap-1.5">
                    {poAttachments.map((att) => (
                      <span
                        key={att.id}
                        className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-white dark:bg-[#111827] border border-[#BBF7D0] text-[10.5px] font-semibold text-[#0C844B]"
                      >
                        <CheckCircle2 size={11} />
                        <span>{att.docType === "BUKTI_TRANSFER" ? "Bukti TF" : "PI"}: {att.fileName}</span>
                        <button
                          type="button"
                          onClick={() => setPoAttachments((prev) => prev.filter((x) => x.id !== att.id))}
                          className="text-[#6B7280] hover:text-[#8E0E24] cursor-pointer"
                          title="Hapus lampiran"
                        >
                          ×
                        </button>
                      </span>
                    ))}
                  </div>
                )}
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
                  <Truck size={12} className="inline mr-1" /> Ekspedisi / Armada Pengiriman
                </label>
                <div className="flex items-center gap-2">
                  {(() => {
                    const cur = EKSPEDISI_OPTIONS.find((x) => x.id === ekspedisi) || EKSPEDISI_OPTIONS[0];
                    return (
                      <span className={`px-2 py-1.5 rounded-[8px] text-[10px] font-extrabold shrink-0 ${cur.color}`}>
                        {cur.badge}
                      </span>
                    );
                  })()}
                  <select
                    className="bento-input text-xs flex-1"
                    value={ekspedisi}
                    onChange={(e) => setEkspedisi(e.target.value)}
                  >
                    {EKSPEDISI_OPTIONS.map((opt) => (
                      <option key={opt.id} value={opt.id}>{opt.id}</option>
                    ))}
                  </select>
                </div>
              </div>
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
                  Estimasi Ongkir Ekspedisi (Rp)
                </label>
                <input
                  type="number"
                  min={0}
                  className="bento-input num-mono text-xs"
                  value={ongkirTotal}
                  onChange={(e) => setOngkirTotal(e.target.value)}
                />
                <p className="text-[10.5px] text-[#6B7280] mt-0.5">Estimasi dialokasikan proporsional ke HPP FIFO per SKU.</p>
              </div>
            </div>
            <div>
              <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Catatan PO untuk Supplier</label>
              <input
                className="bento-input text-xs"
                placeholder="Mis. Kirim via truk engkel, konfirmasi jadwal bongkar sebelum kirim"
                value={catatan}
                onChange={(e) => setCatatan(e.target.value)}
              />
            </div>
          </div>
        )}

        {/* Tab TERIMA_PO: Ongkir, Catatan & Toggle Opsional Faktur / Surat Jalan */}
        {!isOperator && mode === "TERIMA_PO" && (
          <div className="space-y-3">
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
                  <Truck size={12} className="inline mr-1" /> Total Ongkir Ekspedisi (Rp)
                </label>
                <input
                  type="number"
                  min={0}
                  className="bento-input num-mono text-xs"
                  value={ongkirTotal}
                  onChange={(e) => setOngkirTotal(e.target.value)}
                />
                <p className="text-[10.5px] text-[#6B7280] mt-0.5">Otomatis dialokasikan proporsional ke HPP FIFO per SKU.</p>
              </div>
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Catatan Penerimaan / Ekspedisi</label>
                <input
                  className="bento-input text-xs"
                  placeholder="Mis. Truk engkel, segel utuh"
                  value={catatan}
                  onChange={(e) => setCatatan(e.target.value)}
                />
              </div>
            </div>

            {/* Toggle Opsional Faktur / Surat Jalan */}
            <div className="rounded-[14px] border border-[#E5E7EB] bg-[#F8F9FA] p-3.5 space-y-3">
              <label className="flex items-start gap-2.5 text-xs cursor-pointer">
                <input
                  type="checkbox"
                  checked={fakturTurunHariIni}
                  onChange={(e) => setFakturTurunHariIni(e.target.checked)}
                  className="accent-[#8E0E24] w-4 h-4 mt-0.5 shrink-0"
                />
                <div>
                  <span className="font-bold text-[#111827] block">
                    Faktur / Surat Jalan Turun Hari Ini (Opsional)
                  </span>
                  <span className="text-[11px] text-[#6B7280]">
                    Biarkan tidak dicentang jika faktur supplier menyusul — penerimaan barang tetap tersimpan &amp; otomatis masuk ke antrean <b>Susulkan Faktur</b>.
                  </span>
                </div>
              </label>

              {fakturTurunHariIni && (
                <div className="space-y-3 pt-2 border-t border-[#E5E7EB]">
                  <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
                    <div>
                      <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
                        No. Faktur / No. SJ Supplier
                      </label>
                      <input
                        className="bento-input num-mono text-xs"
                        placeholder="Mis. INV-SUP/2026/001"
                        value={noFakturSupplier}
                        onChange={(e) => setNoFakturSupplier(e.target.value)}
                      />
                    </div>
                    <div>
                      <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Tanggal Faktur</label>
                      <IndoDateInput
                        size="sm"
                        value={tanggalFaktur}
                        onChange={(iso) => setTanggalFaktur(iso)}
                        ariaLabel="Tanggal Faktur"
                      />
                    </div>
                    <div>
                      <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Tanggal Jatuh Tempo</label>
                      <IndoDateInput
                        size="sm"
                        align="right"
                        value={jatuhTempo}
                        onChange={(iso) => setJatuhTempo(iso)}
                        ariaLabel="Tanggal Jatuh Tempo"
                      />
                    </div>
                  </div>
                  <DocUploadSlot
                    category="faktur_supplier"
                    label="Unggah File Faktur / Surat Jalan (PDF, JPG, PNG)"
                    hint="Opsional · Maks. 10 MB"
                    value={docs.fakturSupplier}
                    onChange={(val) => setDocs((prev) => ({ ...prev, fakturSupplier: val }))}
                    onPreview={(val) => onPreviewDoc?.({ ...val, category: "faktur_supplier" })}
                  />
                </div>
              )}
            </div>
          </div>
        )}

        {/* Tab SUSUL_FAKTUR: Lengkapi Faktur yang Menyusul */}
        {!isOperator && mode === "SUSUL_FAKTUR" && (
          <div className="space-y-3">
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
                  No. Faktur Supplier *
                </label>
                <input
                  className="bento-input num-mono text-xs"
                  placeholder="Mis. INV-SUP/2026/001"
                  value={noFakturSupplier}
                  onChange={(e) => setNoFakturSupplier(e.target.value)}
                  required
                />
              </div>
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Tanggal Faktur</label>
                <IndoDateInput
                  size="sm"
                  value={tanggalFaktur}
                  onChange={(iso) => setTanggalFaktur(iso)}
                  ariaLabel="Tanggal Faktur"
                />
              </div>
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Tanggal Jatuh Tempo</label>
                <IndoDateInput
                  size="sm"
                  align="right"
                  value={jatuhTempo}
                  onChange={(iso) => setJatuhTempo(iso)}
                  ariaLabel="Tanggal Jatuh Tempo"
                />
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">
                  <Truck size={12} className="inline mr-1" /> Total Ongkir Aktual (Rp)
                </label>
                <input
                  type="number"
                  min={0}
                  className="bento-input num-mono text-xs"
                  value={ongkirTotal}
                  onChange={(e) => setOngkirTotal(e.target.value)}
                />
              </div>
              <div>
                <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Catatan Faktur</label>
                <input
                  className="bento-input text-xs"
                  placeholder="Mis. Faktur pajak diterima via email"
                  value={catatan}
                  onChange={(e) => setCatatan(e.target.value)}
                />
              </div>
            </div>

            <DocUploadSlot
              category="faktur_supplier"
              label="Unggah File Faktur Supplier (PDF, JPG, PNG)"
              hint="Opsional · Maks. 10 MB"
              value={docs.fakturSupplier}
              onChange={(val) => setDocs((prev) => ({ ...prev, fakturSupplier: val }))}
              onPreview={(val) => onPreviewDoc?.({ ...val, category: "faktur_supplier" })}
            />
          </div>
        )}

        {isOperator && (
          <div>
            <label className="block text-[11px] font-bold uppercase text-[#6B7280] mb-1">Catatan Kondisi Fisik &amp; Ekspedisi</label>
            <input
              className="bento-input text-xs"
              placeholder="Mis. 10 dus diterima utuh di gudang barat"
              value={catatan}
              onChange={(e) => setCatatan(e.target.value)}
            />
          </div>
        )}

        {/* Lampiran Fisik Penerimaan (Hanya di Tab Terima Barang PO) */}
        {mode === "TERIMA_PO" && (
          <div className="space-y-2.5 pt-1">
            <div className="text-[11px] font-bold uppercase text-[#6B7280]">Lampiran Penerimaan Gudang (Opsional · Maks. 10 MB)</div>
            <div className="grid grid-cols-1 gap-2.5">
              <DocUploadSlot
                category="surat_jalan"
                label="Unggah File Surat Jalan Supplier (PDF, JPG, PNG)"
                hint="Opsional · Maks. 10 MB · Bukti tanda terima fisik barang tiba di gudang."
                value={docs.suratJalan}
                onChange={(val) => setDocs((prev) => ({ ...prev, suratJalan: val }))}
                onPreview={(val) => onPreviewDoc?.({ ...val, category: "surat_jalan" })}
              />
              <DocUploadSlot
                category="fisik_qc"
                label="Unggah Foto Fisik Barang / Reject QC (PDF, JPG, PNG)"
                hint="Opsional · Maks. 10 MB · Dokumentasi kondisi fisik dus/cup atau barang cacat QC."
                value={docs.fisikQc}
                onChange={(val) => setDocs((prev) => ({ ...prev, fisikQc: val }))}
                onPreview={(val) => onPreviewDoc?.({ ...val, category: "fisik_qc" })}
              />
            </div>
          </div>
        )}

        {!isOperator && mode === "TERIMA_PO" && (
          <div className="rounded-[16px] border border-[#E5E7EB] dark:border-[#374151] bg-[#F8F9FA] dark:bg-[#161B22] p-3.5 space-y-2.5 text-xs">
            <div className="flex items-center gap-1.5 font-bold text-[#111827] dark:text-[#F3F4F6]">
              <Wallet size={14} className="text-[#8E0E24]" />
              <span>Status Pembayaran &amp; Pencatatan Cashflow / Hutang</span>
            </div>
            {isSelectedPoPrepaidLocked ? (
              <div className="rounded-xl border border-[#BBF7D0] bg-[#ECFDF3] dark:bg-[#064E3B]/30 p-3 flex items-start gap-2.5 text-[#0C844B] dark:text-[#6EE7B7]">
                <Lock size={15} className="shrink-0 mt-0.5" />
                <div className="space-y-0.5">
                  <div className="font-extrabold text-xs">PO Sudah Dibayar di Muka (Prepaid / CBD Terkunci)</div>
                  <p className="text-[11px] leading-snug">
                    Pembayaran sudah dicatat di Cashflow via <b>{selectedPoObj?.rekeningBayar || "Bank"}</b> ({selectedPoObj?.prepaidTransactionId}). Penerimaan ini <b>hanya menambah stok &amp; FIFO tanpa memotong Cashflow lagi</b>.
                  </p>
                </div>
              </div>
            ) : (
              <>
                <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
                  {[
                    {
                      id: "TEMPO_GRNI",
                      title: "Tempo / Hutang",
                      desc: "Faktur menyusul / belum bayar → catat Hutang Supplier (GRNI), tidak potong kas sekarang.",
                    },
                    {
                      id: "PREPAID_CBD",
                      title: "Sudah Dibayar (CBD)",
                      desc: "Cashflow/TF sudah dicatat terpisah → hanya tambah stok & tutup DP tanpa double-potong kas.",
                    },
                    {
                      id: "LUNAS_KAS",
                      title: "Bayar Sekarang",
                      desc: "Lunas dari Kas/Bank → otomatis potong Cashflow & jurnal keluar sekarang (tanpa hutang).",
                    },
                  ].map((opt) => {
                    const active = paymentMode === opt.id;
                    return (
                      <button
                        key={opt.id}
                        type="button"
                        onClick={() => setPaymentMode(opt.id)}
                        className={`text-left p-2.5 rounded-xl border transition-colors cursor-pointer ${
                          active
                            ? "border-[#8E0E24] bg-[#FDF2F4] dark:bg-[#8E0E24]/20"
                            : "border-[#E5E7EB] dark:border-[#374151] bg-white dark:bg-[#111827] hover:border-[#8E0E24]/40"
                        }`}
                      >
                        <div className={`font-bold text-xs ${active ? "text-[#8E0E24] dark:text-[#FCA5A5]" : "text-[#111827] dark:text-[#F3F4F6]"}`}>
                          {opt.title}
                        </div>
                        <div className="text-[10.5px] text-[#6B7280] dark:text-[#9CA3AF] mt-0.5 leading-snug">
                          {opt.desc}
                        </div>
                      </button>
                    );
                  })}
                </div>
                {paymentMode === "LUNAS_KAS" && (
                  <div className="pt-1">
                    <label className="block text-[10.5px] font-bold uppercase text-[#6B7280] mb-1">
                      Rekening Pembayaran (Potong Cashflow Otomatis)
                    </label>
                    <select
                      className="bento-input text-xs"
                      value={rekeningBayar}
                      onChange={(e) => setRekeningBayar(e.target.value)}
                    >
                      {REKENING_BAYAR_OPTIONS.map((rek) => (
                        <option key={rek} value={rek}>{rek}</option>
                      ))}
                    </select>
                  </div>
                )}
              </>
            )}
          </div>
        )}

        {/* Ringkasan Nilai PO / 3-Way Match (Owner/Admin Only) */}
        {!isOperator && (
          <div className="rounded-[16px] border border-[#E5E7EB] bg-white p-4 space-y-2 text-xs">
            {mode !== "BUAT_PO" && (
              <div className="flex items-center justify-between">
                <span className="text-[#6B7280]">Status 3-Way Matching (PO ↔ Fisik ↔ Faktur)</span>
                <span className={`inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-[11px] font-bold ${
                  breakdown.matchStatus === "MATCHED"
                    ? "bg-[#ECFDF3] text-[#0C844B]"
                    : breakdown.matchStatus === "MENUNGGU_FAKTUR"
                      ? "bg-[#FEF3C7] text-[#B45309]"
                      : "bg-[#FDF2F4] text-[#8E0E24]"
                }`}>
                  <CheckCircle2 size={11} />
                  {breakdown.matchStatus}
                </span>
              </div>
            )}
            <div className="flex justify-between text-[#6B7280]">
              <span>Subtotal Barang</span>
              <span className="num-mono font-semibold text-[#111827]">Rp {breakdown.subtotalBarang.toLocaleString("id-ID")}</span>
            </div>
            <div className="flex justify-between text-[#6B7280]">
              <span>{mode === "BUAT_PO" ? "Estimasi Ongkir Ekspedisi" : "Alokasi Ongkir Ekspedisi"}</span>
              <span className="num-mono font-semibold text-[#111827]">Rp {breakdown.ongkir.toLocaleString("id-ID")}</span>
            </div>
            <div className="flex justify-between pt-2 border-t border-[#E5E7EB] text-sm font-bold text-[#111827]">
              <span>Total Nilai Transaksi PO</span>
              <span className="num-mono text-[#8E0E24]">Rp {breakdown.grandTotal.toLocaleString("id-ID")}</span>
            </div>
            {mode !== "BUAT_PO" && breakdown.exceedsTolerance2Pct && (
              <div className="pt-2 border-t border-[#F5C2C7] space-y-1.5 text-[11px] text-[#8E0E24]">
                <div className="font-bold">
                  Selisih 3-Way Match melewati toleransi ±2% (Harga: {breakdown.nominalVariancePct}% · Qty: {breakdown.qtyVariancePct}%)
                </div>
                <label className="flex items-center gap-2 cursor-pointer font-semibold text-[#111827]">
                  <input
                    type="checkbox"
                    checked={ownerApproveVariance}
                    onChange={(e) => setOwnerApproveVariance(e.target.checked)}
                    className="accent-[#8E0E24]"
                  />
                  <span>Otorisasi Selisih &gt; ±2% (Khusus Owner)</span>
                </label>
              </div>
            )}
          </div>
        )}

        <div className="flex items-center justify-end gap-2 pt-2">
          <button type="button" onClick={onClose} className="btn-secondary text-xs">
            Batal
          </button>
          <button type="submit" disabled={submitting} className="btn-brand text-xs">
            {submitting
              ? "Memproses..."
              : mode === "SUSUL_FAKTUR"
                ? "Simpan Faktur & Match 3-Way"
                : mode === "BUAT_PO"
                  ? (poCreatePayMode === "PREPAID_CBD" ? "Terbitkan PO & Potong Cashflow Sekarang" : "Terbitkan PO Tempo ke Supplier")
                  : isOperator
                    ? (initialMatchData?.candidate ? "ACC & Simpan Penerimaan (Blind QC)" : "Simpan Penerimaan Fisik (Blind QC)")
                    : (initialMatchData?.candidate ? "ACC & Simpan Penerimaan PO (+FIFO)" : "Simpan Penerimaan PO & Update FIFO")}
          </button>
        </div>
      </form>
    </SlideOverDrawer>
  );
}
