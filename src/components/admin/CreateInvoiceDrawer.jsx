import { useState, useEffect, useMemo, useRef } from "react";
import {
  Plus,
  Trash2,
  X,
  UserCheck,
  AlertTriangle,
  Upload,
  CheckCircle2,
  Package,
  Calendar,
  Send
} from "lucide-react";
import SlideOverDrawer from "../shared/SlideOverDrawer";
import SearchInput from "../shared/SearchInput";
import IndoDateInput from "../shared/IndoDateInput";
import { fetchStoreApi } from "../../utils/api";

const fmtRp = (v) => `Rp ${Math.round(Number(v || 0)).toLocaleString("id-ID")}`;

const TERMIN_OPTIONS = [
  { id: "dp", kode: "DP_COD", label: "DP" },
  { id: "lunas", kode: "CASH", label: "Lunas di depan" },
  { id: "tempo7", kode: "TEMPO_7", label: "Tempo 7 hari", days: 7 },
  { id: "tempo14", kode: "TEMPO_14", label: "Tempo 14 hari", days: 14 },
  { id: "tempo30", kode: "TEMPO_30", label: "Tempo 30 hari", days: 30 }
];

const CETAK_OPTIONS = ["Polos", "Sablon 1 Warna", "Sablon 2 Warna"];
const DEFAULT_WARNA = ["Hitam", "Putih", "Merah", "Biru", "Kuning", "Hijau", "Coklat", "Gold"];
const mapBankAccountsToRekOptions = (accounts) => {
  if (!Array.isArray(accounts)) return [];
  return accounts
    .filter((b) => b && (b.nama || b.bank))
    .map((b) => {
      const labelBase = b.nama || b.bank || "Rekening";
      const fullLabel =
        b.kodeAkun && !String(labelBase).startsWith(String(b.kodeAkun))
          ? `${b.kodeAkun} ${labelBase}`
          : labelBase;
      return {
        id: b.id || fullLabel,
        label: fullLabel,
        bank: b.bank || "",
        nomorRekening: b.nomorRekening || "",
        isPrimary: Boolean(b.isPrimary),
        tunai: /tunai|kas/i.test(`${b.bank || ""} ${b.nama || ""}`)
      };
    });
};

function loadInitialRekOptions() {
  try {
    const raw = localStorage.getItem("indopack_bank_accounts");
    const parsed = raw ? JSON.parse(raw) : [];
    return mapBankAccountsToRekOptions(parsed);
  } catch {
    return [];
  }
}

const CATATAN_STANDAR = [
  "Barang yang sudah disablon tidak dapat dikembalikan.",
  "Produksi dimulai setelah DP diterima dan desain disetujui.",
  "Toleransi hasil cetak ±5% mengikuti standar produksi sablon."
];

const MARGIN_MIN_PERSEN = 15;

function majuHariKerja(startDate, hariKerja) {
  const d = new Date(startDate);
  let added = 0;
  while (added < hariKerja) {
    d.setDate(d.getDate() + 1);
    const day = d.getDay();
    if (day !== 0 && day !== 6) added += 1;
  }
  return d.toISOString().slice(0, 10);
}

function getProductStock(p) {
  return Number(p?.stock ?? p?.stokTersedia ?? p?.stokFisik ?? p?.stockQty ?? 0);
}

function isTutupProduct(p) {
  const tipe = String(p?.itemType || p?.tipeItem || "").trim().toLowerCase();
  if (tipe === "lid" || tipe === "tutup") return true;
  if (tipe === "body") return false;
  const kat = String(p?.category || p?.kategori || "").toUpperCase();
  const nama = String(p?.name || p?.nama || "").toUpperCase();
  return kat === "TUTUP" || kat === "LID" || nama.includes("TUTUP") || nama.includes("LID") || nama.startsWith("CAP ");
}

function loadHppRecipes() {
  try {
    const raw = localStorage.getItem("indopack_hpp_recipes");
    return raw ? JSON.parse(raw) : {};
  } catch {
    return {};
  }
}

export default function CreateInvoiceDrawer({ open, onClose, onCreated, initialRepeatOrder = null, initialProducts = [] }) {
  const [customers, setCustomers] = useState([]);
  const [products, setProducts] = useState(() => (Array.isArray(initialProducts) ? initialProducts : []));
  const [invoices, setInvoices] = useState([]);
  const [hppRecipes, setHppRecipes] = useState(loadHppRecipes);
  const [loadingData, setLoadingData] = useState(false);
  const [reloadingProducts, setReloadingProducts] = useState(false);
  const [productsError, setProductsError] = useState("");
  const hasProductsRef = useRef(Array.isArray(initialProducts) && initialProducts.length > 0);

  useEffect(() => {
    hasProductsRef.current = products.length > 0;
  }, [products]);

  useEffect(() => {
    if (Array.isArray(initialProducts) && initialProducts.length > 0) {
      setProducts((prev) => (prev.length === 0 ? initialProducts : prev));
      setProductsError("");
    }
  }, [initialProducts]);

  // Customer state
  const [selectedCust, setSelectedCust] = useState(null);
  const [custSearch, setCustSearch] = useState("");
  const [showCustPicker, setShowCustPicker] = useState(false);
  const [showNewCust, setShowNewCust] = useState(false);
  const [newCust, setNewCust] = useState({ name: "", businessName: "", phone: "", address: "", bolehTanpaDp: false, batasKredit: 0 });
  const [alamatKirim, setAlamatKirim] = useState("");
  const [sumberKebiasaan, setSumberKebiasaan] = useState(null);
  const [customerScreens, setCustomerScreens] = useState([]);

  // Items state
  const [baris, setBaris] = useState([]);
  const [pickerMode, setPickerMode] = useState(null); // null | "BODY" | "TUTUP"
  const [prodSearch, setProdSearch] = useState("");
  const [warnaList, setWarnaList] = useState(DEFAULT_WARNA);
  const [desainFile, setDesainFile] = useState("");

  // Payment & terms state (1:1 buat_invoice.dart)
  const [termin, setTermin] = useState("dp");
  const [tanpaDp, setTanpaDp] = useState(false);
  const [dpManual, setDpManual] = useState("");
  const [deadline, setDeadline] = useState(() => majuHariKerja(new Date(), 3));
  const [marketing, setMarketing] = useState("");
  const [dpSekarang, setDpSekarang] = useState(false);
  const [rekeningOptions, setRekeningOptions] = useState(loadInitialRekOptions);
  const [rekDp, setRekDp] = useState(() => {
    const opts = loadInitialRekOptions();
    return opts.find((o) => o.isPrimary) || opts[0] || null;
  });
  const appliedRepeatKeyRef = useRef("");
  const [buktiDpName, setBuktiDpName] = useState("");
  const [buktiDpDataUrl, setBuktiDpDataUrl] = useState("");
  const [catatanChecked, setCatatanChecked] = useState(() => new Set(CATATAN_STANDAR));
  const [catatanKhusus, setCatatanKhusus] = useState("");
  const [ppnAktif, setPpnAktif] = useState(false);
  const [overrideCreditLimit, setOverrideCreditLimit] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [errorMsg, setErrorMsg] = useState("");

  const loadProductsList = async () => {
    setReloadingProducts(true);
    setProductsError("");
    try {
      let pRes = await fetchStoreApi("/products");
      if (!pRes?.success || !Array.isArray(pRes?.data)) {
        await new Promise((r) => setTimeout(r, 400));
        pRes = await fetchStoreApi("/products");
      }
      if (pRes?.success && Array.isArray(pRes.data)) {
        if (pRes.data.length > 0 || !hasProductsRef.current) {
          setProducts(pRes.data);
        }
        setProductsError("");
        return pRes;
      }
      if (!hasProductsRef.current) {
        setProductsError(pRes?.error || "Gagal memuat daftar stok produk dari server.");
      }
      return pRes;
    } finally {
      setReloadingProducts(false);
    }
  };

  useEffect(() => {
    if (!open) {
      appliedRepeatKeyRef.current = "";
      return;
    }
    if (Array.isArray(initialProducts) && initialProducts.length > 0 && products.length === 0) {
      setProducts(initialProducts);
    }
    setLoadingData(true);
    setErrorMsg("");
    setProductsError("");
    Promise.all([
      fetchStoreApi("/customers"),
      loadProductsList(),
      fetchStoreApi("/invoices"),
      fetchStoreApi("/resep-hpp"),
      fetchStoreApi("/app-settings/bank_accounts")
    ])
      .then(([cRes, _pRes, iRes, hRes, bRes]) => {
        if (cRes?.success) setCustomers(cRes.data || []);
        if (iRes?.success) setInvoices(iRes.data || []);
        if (bRes?.success && Array.isArray(bRes.data)) {
          const mappedOpts = mapBankAccountsToRekOptions(bRes.data);
          setRekeningOptions(mappedOpts);
          const pri = mappedOpts.find((r) => r.isPrimary) || mappedOpts[0] || null;
          setRekDp((prev) => {
            if (prev && mappedOpts.some((r) => r.id === prev.id)) {
              return mappedOpts.find((r) => r.id === prev.id) || pri;
            }
            return pri;
          });
        }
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
      })
      .finally(() => setLoadingData(false));
  }, [open]);

  useEffect(() => {
    if (!open || !selectedCust?.name) {
      setCustomerScreens([]);
      return;
    }
    let active = true;
    const qs = new URLSearchParams();
    if (selectedCust.id) qs.set("customerId", selectedCust.id);
    if (selectedCust.name) qs.set("customerName", selectedCust.name);
    fetchStoreApi(`/screens?${qs.toString()}`).then((res) => {
      if (!active) return;
      if (res?.success) setCustomerScreens(res.data || []);
    });
    return () => {
      active = false;
    };
  }, [open, selectedCust?.id, selectedCust?.name]);

  const resetForm = () => {
    setCustomerScreens([]);
    setSelectedCust(null);
    setAlamatKirim("");
    setSumberKebiasaan(null);
    setBaris([]);
    setTermin("dp");
    setTanpaDp(false);
    setDpManual("");
    setDeadline(majuHariKerja(new Date(), 3));
    setMarketing("");
    setDpSekarang(false);
    const opts = rekeningOptions.length ? rekeningOptions : loadInitialRekOptions();
    setRekDp(opts.find((o) => o.isPrimary) || opts[0] || null);
    setBuktiDpName("");
    setBuktiDpDataUrl("");
    setCatatanChecked(new Set(CATATAN_STANDAR));
    setCatatanKhusus("");
    setDesainFile("");
    setPpnAktif(false);
    setOverrideCreditLimit(false);
    setErrorMsg("");
    appliedRepeatKeyRef.current = "";
  };

  const getProductCostAndPrice = (p, custName) => {
    const sku = String(p.sku || p.kodeBarang || p.id);
    const custRec = custName ? hppRecipes[custName]?.[sku] : null;
    const stdRec = hppRecipes.STANDAR?.[sku];
    const rec = custRec || stdRec;
    const harga = Number(rec?.hargaJual ?? p.price ?? p.hargaJual ?? p.harga ?? 0);
    const modal = rec
      ? (Number(rec.modalCup) || 0) + (Number(rec.biayaTutup) || 0) + (Number(rec.biayaSablon) || 0) + (Number(rec.biayaOngkir) || 0) + (Number(rec.biayaTambahan) || 0)
      : Number(p.costPrice || Math.round(harga * 0.68));
    return { harga, modal };
  };

  const handleSelectCustomer = (c) => {
    setSelectedCust(c);
    setOverrideCreditLimit(false);
    setAlamatKirim(c.address || c.alamat || "");
    setShowCustPicker(false);
    setShowNewCust(false);

    // Cek kebiasaan invoice terakhir customer (persis _pilihCustomer di APK)
    const cName = String(c.name || c.namaCustomer || "").toLowerCase();
    const terakhir = invoices.find(
      (i) =>
        (String(i.customerId || "") === String(c.id) || String(i.customerName || "").toLowerCase() === cName) &&
        String(i.status || "").toLowerCase() !== "draft"
    );

    if (terakhir) {
      setSumberKebiasaan(terakhir.nomorInvoice || terakhir.id);
      const kode = String(terakhir.paymentTerms || "");
      const foundTerm = TERMIN_OPTIONS.find((t) => t.kode === kode);
      if (foundTerm) {
        setTermin(foundTerm.id);
        if (foundTerm.id !== "dp" && foundTerm.id !== "lunas") setTanpaDp(true);
      }
      if (terakhir.marketing) setMarketing(terakhir.marketing);
    } else {
      setSumberKebiasaan(null);
    }

    if (c.terminDefault) {
      const tDef = TERMIN_OPTIONS.find((t) => t.id === c.terminDefault || t.kode === c.terminDefault);
      if (tDef) {
        setTermin(tDef.id);
        if (tDef.id !== "dp" && tDef.id !== "lunas") setTanpaDp(true);
      }
    }
    if (c.marketing) setMarketing(c.marketing);
  };

  useEffect(() => {
    if (!open || loadingData || !initialRepeatOrder) return;
    const repeatKey = String(
      initialRepeatOrder.key ||
        initialRepeatOrder.invoice?.id ||
        initialRepeatOrder.invoice?.nomorInvoice ||
        initialRepeatOrder.product?.sku ||
        initialRepeatOrder.customer?.id ||
        "repeat"
    );
    if (appliedRepeatKeyRef.current === repeatKey) return;
    appliedRepeatKeyRef.current = repeatKey;

    const custInput = initialRepeatOrder.customer;
    let resolvedCust = custInput || null;
    if (custInput && customers.length > 0) {
      const targetName = String(custInput.name || "").trim().toLowerCase();
      resolvedCust =
        customers.find((c) => custInput.id && String(c.id || "") === String(custInput.id)) ||
        customers.find((c) => targetName && String(c.name || "").trim().toLowerCase() === targetName) ||
        custInput;
    }

    if (resolvedCust) {
      handleSelectCustomer(resolvedCust);
    }

    const srcInv = initialRepeatOrder.invoice;
    if (srcInv) {
      if (srcInv.customerAddress) setAlamatKirim(srcInv.customerAddress);
      setSumberKebiasaan(srcInv.nomorInvoice || srcInv.id || "Repeat Order");
      const foundTerm = TERMIN_OPTIONS.find(
        (t) => t.kode === srcInv.paymentTerms || t.id === srcInv.paymentTerms
      );
      if (foundTerm) {
        setTermin(foundTerm.id);
        setTanpaDp(foundTerm.id !== "dp" && foundTerm.id !== "lunas");
      }
      if (Number(srcInv.ppnNominal || 0) > 0) setPpnAktif(true);
      if (srcInv.marketing) setMarketing(srcInv.marketing);

      const rawItems = Array.isArray(srcInv.items) ? srcInv.items : [];
      const pairedLidSkus = new Set();
      rawItems.forEach((it) => {
        if (it?.itemType !== "TUTUP" && it?.pairedKodeBarang && Number(it.hargaTutup || 0) > 0) {
          pairedLidSkus.add(String(it.pairedKodeBarang).toLowerCase());
        }
      });

      const rebuiltRows = [];
      rawItems.forEach((it, idx) => {
        const itId = String(it?.id || "");
        const itSku = String(it?.sku || it?.productId || "");
        if (
          it?.itemType === "TUTUP" &&
          (itId.endsWith("-lid") || (itSku && pairedLidSkus.has(itSku.toLowerCase())))
        ) {
          return;
        }
        const matchedProd =
          products.find(
            (p) =>
              (itSku &&
                (String(p.sku || "") === itSku ||
                  String(p.kodeBarang || "") === itSku ||
                  String(p.id || "") === itSku)) ||
              (it?.name && String(p.name || p.nama || "").toLowerCase() === String(it.name).toLowerCase())
          ) || {
            id: it?.productId || itSku || `SKU-${idx}`,
            sku: itSku || `SKU-${idx}`,
            kodeBarang: itSku || `SKU-${idx}`,
            name: it?.name || "Produk Cup",
            price: Number(it?.price || 0),
            stock: 0
          };

        const pricing = getProductCostAndPrice(matchedProd, resolvedCust?.name || srcInv.customerName);
        const harga = pricing.harga > 0 ? pricing.harga : Number(it?.price || 0);
        const qty = Math.max(1, Number(it?.qty ?? it?.quantity ?? matchedProd.moq ?? 1000) || 1000);
        const isLid = isTutupProduct(matchedProd);

        let pairedLid = null;
        if (!isLid && (it?.pairedKodeBarang || (it?.tutupType && it.tutupType !== "Tanpa Tutup"))) {
          const lidKey = String(it.pairedKodeBarang || "").toLowerCase();
          const lidName = String(it.tutupType || "").toLowerCase();
          pairedLid =
            products.find(
              (p) =>
                (lidKey &&
                  (String(p.sku || "").toLowerCase() === lidKey ||
                    String(p.kodeBarang || "").toLowerCase() === lidKey ||
                    String(p.id || "").toLowerCase() === lidKey)) ||
                (lidName && String(p.name || p.nama || "").toLowerCase() === lidName)
            ) || null;
        }
        const lidPricing = pairedLid
          ? getProductCostAndPrice(pairedLid, resolvedCust?.name || srcInv.customerName)
          : { harga: 0, modal: 0 };
        const warnaArr = [it?.warnaSablon, it?.warnaSablon2].filter((w) => w && w !== "-");

        rebuiltRows.push({
          id: `B-RO-${Date.now()}-${idx}-${Math.random().toString(36).slice(2, 5)}`,
          p: matchedProd,
          qty,
          harga,
          modalBody: pricing.modal,
          cetak: it?.printSablon || (isLid ? "Polos" : "Sablon 1 Warna"),
          warna: warnaArr.length > 0 ? warnaArr : isLid ? [] : ["Hitam"],
          ukuranLogo: it?.ukuranLogo || "",
          tutup: pairedLid,
          qtyTutup: pairedLid ? Number(it?.qtyTutup || qty) : 0,
          hargaTutup: pairedLid
            ? it?.tutupBundling
              ? 0
              : lidPricing.harga > 0
              ? lidPricing.harga
              : Number(it?.hargaTutup || 0)
            : 0,
          modalTutup: pairedLid ? lidPricing.modal : 0
        });
      });

      if (rebuiltRows.length > 0) setBaris(rebuiltRows);
    } else if (initialRepeatOrder.product) {
      const sp = initialRepeatOrder.product;
      const matchedProd =
        products.find(
          (p) =>
            String(p.sku || p.kodeBarang || p.id) === String(sp.sku || sp.kodeBarang || sp.id)
        ) || sp;
      const pricing = getProductCostAndPrice(matchedProd, resolvedCust?.name);
      const isLid = isTutupProduct(matchedProd);
      setBaris([
        {
          id: `B-RO-${Date.now()}`,
          p: matchedProd,
          qty: Number(matchedProd.moq || 0) > 0 ? Number(matchedProd.moq) : 1000,
          harga: pricing.harga > 0 ? pricing.harga : Number(sp.price || 0),
          modalBody: pricing.modal,
          cetak: isLid ? "Polos" : "Sablon 1 Warna",
          warna: isLid ? [] : ["Hitam"],
          ukuranLogo: "",
          tutup: null,
          qtyTutup: 0,
          hargaTutup: 0,
          modalTutup: 0
        }
      ]);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, loadingData, initialRepeatOrder, customers, products]);

  const handleSaveNewCustomer = async () => {
    if (!newCust.name.trim()) return;
    const payload = {
      id: `CUST-${Date.now()}`,
      name: newCust.name.trim(),
      businessName: newCust.businessName.trim(),
      phone: newCust.phone.trim(),
      address: newCust.address.trim(),
      bolehTanpaDp: Boolean(newCust.bolehTanpaDp),
      batasKredit: Number(newCust.batasKredit) || 0
    };
    try {
      const res = await fetchStoreApi("/customers", { method: "POST", body: JSON.stringify(payload) });
      const created = res?.data || payload;
      setCustomers((prev) => [created, ...prev]);
      handleSelectCustomer(created);
      setNewCust({ name: "", businessName: "", phone: "", address: "", bolehTanpaDp: false, batasKredit: 0 });
    } catch {
      setCustomers((prev) => [payload, ...prev]);
      handleSelectCustomer(payload);
    }
  };

  const lidProducts = useMemo(() => products.filter(isTutupProduct), [products]);
  const bodyProducts = useMemo(() => products.filter((p) => !isTutupProduct(p)), [products]);

  const handleAddProduct = (p) => {
    const sku = String(p.sku || p.kodeBarang || p.id);
    const existing = baris.find((b) => String(b.p.sku || b.p.kodeBarang || b.p.id) === sku);
    if (existing) {
      setBaris((prev) =>
        prev.map((b) =>
          b.id === existing.id
            ? {
                ...b,
                qty: b.qty + 1000,
                qtyTutup: b.tutup && b.qtyTutup === b.qty ? b.qty + 1000 : b.qtyTutup
              }
            : b
        )
      );
      setPickerMode(null);
      return;
    }
    const { harga, modal } = getProductCostAndPrice(p, selectedCust?.name);
    const moq = Number(p.moq || 0);
    const isLid = isTutupProduct(p);
    const row = {
      id: `B-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`,
      p,
      qty: moq > 0 ? moq : 1000,
      harga,
      modalBody: modal,
      cetak: isLid ? "Polos" : "Sablon 1 Warna",
      warna: isLid ? [] : ["Hitam"],
      ukuranLogo: "",
      tutup: null,
      qtyTutup: 0,
      hargaTutup: 0,
      modalTutup: 0
    };
    setBaris((prev) => [...prev, row]);
    setPickerMode(null);
  };

  const updateBaris = (id, patch) => {
    setBaris((prev) => prev.map((b) => (b.id === id ? { ...b, ...patch } : b)));
  };

  const attachLid = (rowId, lidProd) => {
    if (!lidProd) {
      updateBaris(rowId, { tutup: null, qtyTutup: 0, hargaTutup: 0, modalTutup: 0 });
      return;
    }
    const row = baris.find((b) => b.id === rowId);
    const { harga, modal } = getProductCostAndPrice(lidProd, selectedCust?.name);
    updateBaris(rowId, {
      tutup: lidProd,
      qtyTutup: row?.qty || 1000,
      hargaTutup: harga,
      modalTutup: modal
    });
  };

  // Calculations (1:1 buat_invoice.dart)
  const subtotal = useMemo(
    () => baris.reduce((s, b) => s + b.qty * b.harga + (b.tutup ? b.qtyTutup * b.hargaTutup : 0), 0),
    [baris]
  );
  const ppnNominal = ppnAktif ? Math.round(subtotal * 0.11) : 0;
  const total = subtotal + ppnNominal;
  const dpNominal = useMemo(() => {
    if (termin === "lunas") return Math.round(total);
    if (termin === "dp") return Math.min(Math.round(total), Math.max(0, Number(dpManual) || 0));
    return 0;
  }, [termin, dpManual, total]);

  const totalModal = useMemo(
    () => baris.reduce((s, b) => s + b.qty * b.modalBody + (b.tutup ? b.qtyTutup * b.modalTutup : 0), 0),
    [baris]
  );
  const marginPersen = useMemo(() => {
    if (baris.length === 0 || subtotal <= 0 || totalModal <= 0) return null;
    return Math.round(((subtotal - totalModal) / subtotal) * 1000) / 10;
  }, [baris, subtotal, totalModal]);

  const piutangCustomer = useMemo(() => {
    if (!selectedCust) return 0;
    const cName = String(selectedCust.name || "").toLowerCase();
    return invoices
      .filter(
        (i) =>
          (String(i.customerId || "") === String(selectedCust.id) || String(i.customerName || "").toLowerCase() === cName) &&
          Number(i.sisaTagihan || 0) > 0 &&
          i.status !== "paid" &&
          i.status !== "lunas"
      )
      .reduce((s, i) => s + Number(i.sisaTagihan || 0), 0);
  }, [selectedCust, invoices]);

  const custCreditLimit = Number(selectedCust?.limitKredit ?? selectedCust?.batasKredit ?? 0);
  const projectedCustomerPiutang = piutangCustomer + Math.max(0, total - dpNominal);
  const isCreditExceeded = Boolean(selectedCust && custCreditLimit > 0 && projectedCustomerPiutang > custCreditLimit);

  const alasanOwner = useMemo(() => {
    const reasons = [];
    if (marginPersen !== null && marginPersen < MARGIN_MIN_PERSEN) {
      reasons.push(`Margin ${marginPersen}% (< ${MARGIN_MIN_PERSEN}%)`);
    }
    baris.forEach((b) => {
      const moq = Number(b.p.moq || 0);
      if (moq > 0 && b.qty < moq) {
        reasons.push(`${b.p.name || b.p.nama} di bawah MOQ ${moq.toLocaleString("id-ID")}`);
      }
    });
    if (isCreditExceeded && !overrideCreditLimit) {
      reasons.push(`Lewat batas kredit ${fmtRp(custCreditLimit)}`);
    }
    if (tanpaDp && !selectedCust?.bolehTanpaDp) {
      reasons.push("Produksi tanpa DP (butuh ACC Owner)");
    }
    return reasons;
  }, [marginPersen, baris, selectedCust, custCreditLimit, isCreditExceeded, overrideCreditLimit, tanpaDp]);

  const stockShortages = useMemo(() => {
    const out = [];
    baris.forEach((b) => {
      const stk = getProductStock(b.p);
      if (b.qty > stk) out.push(`${b.p.name || b.p.nama} kurang ${(b.qty - stk).toLocaleString("id-ID")} pcs`);
      if (b.tutup) {
        const lidStk = getProductStock(b.tutup);
        if (b.qtyTutup > lidStk) out.push(`${b.tutup.name || b.tutup.nama} kurang ${(b.qtyTutup - lidStk).toLocaleString("id-ID")} pcs`);
      }
    });
    return out;
  }, [baris]);

  const handleBuktiFile = (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setBuktiDpName(file.name);
    const reader = new FileReader();
    reader.onload = () => setBuktiDpDataUrl(String(reader.result || ""));
    reader.readAsDataURL(file);
  };

  const handleSubmit = async (draft) => {
    setErrorMsg("");
    if (!selectedCust) {
      setErrorMsg("Pilih customer terlebih dahulu.");
      return;
    }
    if (baris.length === 0) {
      setErrorMsg("Tambahkan minimal 1 barang (Body atau Tutup).");
      return;
    }
    if (!draft && stockShortages.length > 0) {
      setErrorMsg(`Stok tidak mencukupi: ${stockShortages[0]}`);
      return;
    }
    if (!draft && dpSekarang && dpNominal > 0) {
      if (!rekDp) {
        setErrorMsg("Pilih rekening bank/kas terlebih dahulu (tambahkan di Pengaturan -> Rekening Bank).");
        return;
      }
      if (!rekDp.tunai && !buktiDpDataUrl) {
        setErrorMsg("DP transfer wajib melampirkan foto bukti transfer.");
        return;
      }
    }

    setSubmitting(true);
    try {
      const termObj = TERMIN_OPTIONS.find((t) => t.id === termin) || TERMIN_OPTIONS[0];
      const todayIso = new Date().toISOString().slice(0, 10);
      let dueIso = deadline;
      if (termObj.days) {
        const d = new Date();
        d.setDate(d.getDate() + termObj.days);
        dueIso = d.toISOString().slice(0, 10);
      }

      const itemsPayload = [];
      baris.forEach((b) => {
        const rowIsLid = isTutupProduct(b.p);
        const rowBypass = Boolean(rowIsLid || b.cetak === "Polos");
        itemsPayload.push({
          id: b.id,
          productId: b.p.id,
          sku: b.p.sku || b.p.kodeBarang || b.p.id,
          name: b.p.name || b.p.nama,
          quantity: b.qty,
          qty: b.qty,
          price: b.harga,
          subtotal: b.qty * b.harga,
          printSablon: b.cetak,
          warnaSablon: b.warna[0] || "-",
          warnaSablon2: b.warna[1] || null,
          ukuranLogo: b.ukuranLogo || null,
          bypassProduksi: rowBypass,
          routingProduksi: rowBypass ? "SIAP_KIRIM" : "ANTREAN_PRODUKSI",
          tutupType: b.tutup ? b.tutup.name || b.tutup.nama : "Tanpa Tutup",
          tutupBundling: Boolean(b.tutup && b.hargaTutup === 0),
          qtyTutup: b.tutup ? b.qtyTutup : 0,
          hargaTutup: b.tutup ? b.hargaTutup : 0,
          pairedKodeBarang: b.tutup ? b.tutup.sku || b.tutup.kodeBarang || b.tutup.id : null
        });
        if (b.tutup && b.qtyTutup > 0 && b.hargaTutup > 0) {
          itemsPayload.push({
            id: `${b.id}-lid`,
            productId: b.tutup.id,
            sku: b.tutup.sku || b.tutup.kodeBarang || b.tutup.id,
            name: b.tutup.name || b.tutup.nama,
            quantity: b.qtyTutup,
            qty: b.qtyTutup,
            price: b.hargaTutup,
            subtotal: b.qtyTutup * b.hargaTutup,
            printSablon: "Polos",
            bypassProduksi: true,
            routingProduksi: "SIAP_KIRIM",
            itemType: "TUTUP"
          });
        }
      });

      const catatanFinal = [
        ...CATATAN_STANDAR.filter((c) => catatanChecked.has(c)),
        ...(catatanKhusus.trim() ? [catatanKhusus.trim()] : [])
      ].join("\n");

      const terbayarAwal = !draft && dpSekarang && dpNominal > 0 ? dpNominal : 0;
      const sisaTagihan = Math.max(0, total - terbayarAwal);
      const statusInv = draft
        ? "Draft"
        : sisaTagihan === 0 && total > 0
        ? "paid"
        : terbayarAwal > 0
        ? "partial"
        : "pending";

      const nomor = `INV-${new Date().getFullYear()}-${String(Math.floor(Math.random() * 9000) + 1000)}`;
      const payload = {
        nomorInvoice: nomor,
        tanggal: todayIso,
        jatuhTempo: dueIso,
        deadlineTanggal: deadline,
        customerId: selectedCust.id,
        customerName: selectedCust.name || selectedCust.namaCustomer,
        customerBusiness: selectedCust.businessName || "",
        customerPhone: selectedCust.phone || "",
        customerAddress: alamatKirim || selectedCust.address || "",
        paymentTerms: termObj.kode,
        marketing: marketing.trim() || null,
        produksiTanpaDp: Boolean(tanpaDp && !selectedCust.bolehTanpaDp),
        overrideCreditLimit: Boolean(overrideCreditLimit),
        statusApproval: draft ? "Draft" : alasanOwner.length > 0 ? "Menunggu Owner" : "Disetujui",
        alasanOwner,
        items: itemsPayload,
        subtotal,
        ppnNominal,
        totalAmount: total,
        grandTotal: total,
        downPayment: terbayarAwal,
        dpAmount: terbayarAwal,
        dpTargetNominal: dpNominal,
        sisaTagihan,
        remainingAmount: sisaTagihan,
        status: statusInv,
        desainPath: desainFile || null,
        catatan: catatanFinal
      };

      const res = await fetchStoreApi("/invoices", {
        method: "POST",
        body: JSON.stringify(payload)
      });
      if (!res?.success) {
        setErrorMsg(res?.error || "Gagal menyimpan invoice ke server.");
        return;
      }

      const createdInv = res.data || payload;
      const createdInvId = createdInv.id || createdInv.invoiceId || nomor;
      const createdNomor = createdInv.nomorInvoice || nomor;
      let dpWarning = "";

      // Jika DP / Lunas sudah diterima sekarang, catat juga ke arus kas dengan relasi invoiceId & nomorInvoice
      if (!draft && terbayarAwal > 0) {
        const dpTxPayload = {
          type: "in",
          category: termin === "lunas" ? "Pelunasan B2B" : "DP Pesanan B2B",
          amount: terbayarAwal,
          nominal: terbayarAwal,
          rekening: rekDp?.label || "1101 Kas Tunai",
          date: todayIso,
          tanggal: todayIso,
          description: `${termin === "lunas" ? "Pelunasan" : "DP"} ${createdNomor} — ${payload.customerName}`,
          invoiceId: createdInvId,
          refId: createdInvId,
          nomorInvoice: createdNomor,
          customerName: payload.customerName,
          buktiPath: buktiDpName || null,
          ...(buktiDpDataUrl ? { buktiTransferUrl: buktiDpDataUrl } : {})
        };
        try {
          let dpRes = await fetchStoreApi("/transactions", {
            method: "POST",
            body: JSON.stringify(dpTxPayload)
          });
          if (!dpRes?.success) {
            await new Promise((r) => setTimeout(r, 400));
            dpRes = await fetchStoreApi("/transactions", {
              method: "POST",
              body: JSON.stringify(dpTxPayload)
            });
          }
          if (!dpRes?.success) {
            dpWarning = `Invoice ${createdNomor} berhasil disimpan, namun pencatatan DP ke Cashflow gagal (${dpRes?.error || "server error"}). Mohon cek Buku Kas.`;
          }
        } catch (dpErr) {
          dpWarning = `Invoice ${createdNomor} berhasil disimpan, namun pencatatan DP ke Cashflow gagal (${dpErr?.message || "koneksi terputus"}). Mohon cek Buku Kas.`;
        }
      }

      if (dpWarning && typeof window !== "undefined" && typeof window.alert === "function") {
        window.alert(dpWarning);
      }

      resetForm();
      onCreated?.(createdInv, draft, dpWarning ? { dpWarning } : undefined);
      onClose?.();
    } finally {
      setSubmitting(false);
    }
  };

  const pickerProducts = useMemo(() => {
    const base = pickerMode === "TUTUP" ? lidProducts : bodyProducts;
    if (!prodSearch.trim()) return base;
    const q = prodSearch.toLowerCase();
    return base.filter(
      (p) =>
        String(p.name || p.nama || "").toLowerCase().includes(q) ||
        String(p.sku || p.kodeBarang || "").toLowerCase().includes(q)
    );
  }, [pickerMode, lidProducts, bodyProducts, prodSearch]);

  const filteredCustomers = useMemo(() => {
    if (!custSearch.trim()) return customers;
    const q = custSearch.toLowerCase();
    return customers.filter(
      (c) =>
        String(c.name || "").toLowerCase().includes(q) ||
        String(c.businessName || "").toLowerCase().includes(q) ||
        String(c.phone || "").includes(q)
    );
  }, [customers, custSearch]);

  const drawerFooter = (
    <div className="space-y-3">
      {isCreditExceeded && (
        <div className="px-3.5 py-2.5 rounded-xl bg-[#FEF3C7] border border-[#FCD34D] text-xs text-[#92400E] space-y-1.5">
          <div className="font-bold flex items-center gap-1.5">
            <AlertTriangle size={14} className="shrink-0" />
            <span>Batas Kredit Customer Terlewati ({fmtRp(projectedCustomerPiutang)} &gt; {fmtRp(custCreditLimit)})</span>
          </div>
          <label className="inline-flex items-center gap-2 text-[11px] font-semibold cursor-pointer">
            <input
              type="checkbox"
              checked={overrideCreditLimit}
              onChange={(e) => setOverrideCreditLimit(e.target.checked)}
              className="accent-[#8E0E24]"
            />
            <span>Otorisasi Owner: Izinkan terbit walau melewati batas kredit</span>
          </label>
        </div>
      )}
      {alasanOwner.length > 0 && (
        <div className="px-3.5 py-2 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] text-xs font-semibold text-[#8E0E24]">
          {alasanOwner.join(" · ")} · perlu persetujuan Owner
        </div>
      )}

      <div className="flex items-center justify-between gap-2">
        <div>
          <div className="text-[11px] font-semibold text-[#6B7280]">Total Invoice</div>
          <div className="text-xl font-extrabold tabular-nums text-[#111827]">{fmtRp(total)}</div>
          {ppnNominal > 0 && (
            <div className="text-[11px] text-[#6B7280] tabular-nums">Termasuk PPN 11% · {fmtRp(ppnNominal)}</div>
          )}
        </div>
        {marginPersen !== null && (
          <span
            className={`px-3 py-1 rounded-full text-xs font-bold tabular-nums ${
              marginPersen < MARGIN_MIN_PERSEN ? "bg-[#FDF2F4] text-[#8E0E24]" : "bg-[#ECFDF3] text-[#0D8A4E]"
            }`}
          >
            Margin {marginPersen}%
          </span>
        )}
      </div>

      <div className="grid grid-cols-2 gap-2.5">
        <button
          type="button"
          disabled={submitting}
          onClick={() => handleSubmit(true)}
          className="btn-secondary justify-center py-2.5"
        >
          Simpan Draft
        </button>
        <button
          type="button"
          disabled={submitting}
          onClick={() => handleSubmit(false)}
          className={`inline-flex items-center justify-center gap-1.5 px-4 py-2.5 rounded-full text-white text-[13px] font-semibold cursor-pointer disabled:opacity-50 ${
            alasanOwner.length > 0 ? "bg-[#111827] hover:bg-black" : "bg-[#8E0E24] hover:bg-[#760B1E]"
          }`}
        >
          {alasanOwner.length > 0 ? <Send size={14} /> : <CheckCircle2 size={14} />}
          {submitting ? "Menyimpan..." : alasanOwner.length > 0 ? "Kirim ke Owner" : "Konfirmasi"}
        </button>
      </div>
    </div>
  );

  return (
    <SlideOverDrawer
      open={open}
      onClose={onClose}
      title="Buat Invoice Baru"
      subtitle="Nomor invoice terbit otomatis saat disimpan."
      widthClass="max-w-3xl"
      footer={drawerFooter}
    >
      <div className="space-y-5">
        {errorMsg && (
          <div className="p-3.5 rounded-xl bg-[#FDF2F4] border border-[#F5C2C7] text-xs font-semibold text-[#8E0E24] flex items-center gap-2">
            <AlertTriangle size={15} className="shrink-0" />
            <span>{errorMsg}</span>
          </div>
        )}

        {/* 1. CUSTOMER & ALAMAT KIRIM */}
        <section className="rounded-[16px] border border-[#E5E7EB] bg-white p-4 space-y-3">
          <div className="flex items-center justify-between">
            <h3 className="text-xs font-bold uppercase tracking-wide text-[#6B7280]">1. Customer &amp; Alamat Kirim</h3>
            <div className="flex items-center gap-2">
              {selectedCust && (
                <button
                  type="button"
                  onClick={() => setShowCustPicker((v) => !v)}
                  className="text-xs font-semibold text-[#8E0E24] hover:underline cursor-pointer"
                >
                  Ganti Customer
                </button>
              )}
              <button
                type="button"
                onClick={() => {
                  setShowNewCust((v) => !v);
                  setShowCustPicker(false);
                }}
                className="text-xs font-semibold text-[#111827] hover:underline cursor-pointer"
              >
                {showNewCust ? "Batal" : "+ Customer Baru"}
              </button>
            </div>
          </div>

          {!selectedCust && !showNewCust && (
            <div className="space-y-2.5">
              <SearchInput
                value={custSearch}
                onChange={(e) => setCustSearch(e.target.value)}
                placeholder="Cari nama customer / brand / WA..."
                className="w-full"
              />
              <div className="max-h-40 overflow-y-auto divide-y divide-[#F3F4F6] border border-[#E5E7EB] rounded-xl">
                {loadingData ? (
                  <div className="p-3 text-xs text-[#6B7280] text-center">Memuat customer...</div>
                ) : filteredCustomers.length === 0 ? (
                  <div className="p-3 text-xs text-[#6B7280] text-center">
                    Belum ada customer cocok. Klik <b>+ Customer Baru</b> di kanan atas.
                  </div>
                ) : (
                  filteredCustomers.slice(0, 12).map((c) => (
                    <button
                      key={c.id}
                      type="button"
                      onClick={() => handleSelectCustomer(c)}
                      className="w-full text-left px-3.5 py-2.5 hover:bg-[#F8F9FA] flex items-center justify-between gap-2 cursor-pointer"
                    >
                      <div>
                        <div className="text-xs font-bold text-[#111827]">{c.name}</div>
                        <div className="text-[11px] text-[#6B7280]">
                          {[c.businessName, c.phone].filter(Boolean).join(" · ") || "Pelanggan B2B"}
                        </div>
                      </div>
                      {c.bolehTanpaDp && (
                        <span className="px-2 py-0.5 rounded-full bg-emerald-50 text-emerald-700 text-[10px] font-bold">
                          Boleh Tanpa DP
                        </span>
                      )}
                    </button>
                  ))
                )}
              </div>
            </div>
          )}

          {showNewCust && (
            <div className="p-3.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] space-y-2.5">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                <input
                  className="bento-input"
                  placeholder="Nama Customer *"
                  value={newCust.name}
                  onChange={(e) => setNewCust({ ...newCust, name: e.target.value })}
                />
                <input
                  className="bento-input"
                  placeholder="Nama Brand / Usaha"
                  value={newCust.businessName}
                  onChange={(e) => setNewCust({ ...newCust, businessName: e.target.value })}
                />
                <input
                  className="bento-input"
                  placeholder="No. WhatsApp"
                  value={newCust.phone}
                  onChange={(e) => setNewCust({ ...newCust, phone: e.target.value })}
                />
                <input
                  className="bento-input"
                  placeholder="Alamat Kirim"
                  value={newCust.address}
                  onChange={(e) => setNewCust({ ...newCust, address: e.target.value })}
                />
              </div>
              <div className="flex flex-wrap items-center justify-between gap-2">
                <label className="inline-flex items-center gap-2 text-xs text-[#111827] cursor-pointer">
                  <input
                    type="checkbox"
                    checked={newCust.bolehTanpaDp}
                    onChange={(e) => setNewCust({ ...newCust, bolehTanpaDp: e.target.checked })}
                    className="accent-[#8E0E24]"
                  />
                  Izin produksi tanpa DP (Owner)
                </label>
                <button type="button" onClick={handleSaveNewCustomer} className="btn-brand text-xs py-1.5 px-3.5">
                  Simpan &amp; Pilih Customer
                </button>
              </div>
            </div>
          )}

          {selectedCust && !showNewCust && (
            <div className="space-y-2.5">
              <div className="p-3.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] flex items-center justify-between gap-3">
                <div className="flex items-center gap-2.5 min-w-0">
                  <span className="w-9 h-9 rounded-full bg-[#FDF2F4] text-[#8E0E24] flex items-center justify-center shrink-0">
                    <UserCheck size={16} />
                  </span>
                  <div className="min-w-0">
                    <div className="text-sm font-bold text-[#111827] truncate">{selectedCust.name}</div>
                    <div className="text-xs text-[#6B7280] truncate">
                      {[selectedCust.businessName, selectedCust.phone].filter(Boolean).join(" · ") || "Pelanggan B2B"}
                    </div>
                  </div>
                </div>
                <span className="px-2.5 py-1 rounded-full bg-white border border-[#E5E7EB] text-xs font-semibold text-[#111827] shrink-0">
                  {TERMIN_OPTIONS.find((t) => t.id === termin)?.label}
                </span>
              </div>

              {showCustPicker && (
                <div className="space-y-2 pt-1">
                  <SearchInput value={custSearch} onChange={(e) => setCustSearch(e.target.value)} placeholder="Cari customer lain..." className="w-full" />
                  <div className="max-h-36 overflow-y-auto divide-y divide-[#F3F4F6] border border-[#E5E7EB] rounded-xl">
                    {filteredCustomers.slice(0, 10).map((c) => (
                      <button
                        key={c.id}
                        type="button"
                        onClick={() => handleSelectCustomer(c)}
                        className="w-full text-left px-3 py-2 text-xs hover:bg-[#F8F9FA] cursor-pointer"
                      >
                        <b>{c.name}</b> {c.businessName ? `· ${c.businessName}` : ""}
                      </button>
                    ))}
                  </div>
                </div>
              )}

              {sumberKebiasaan && (
                <div className="px-3 py-2 rounded-xl bg-blue-50 border border-blue-100 text-xs text-blue-700 font-medium">
                  Diisi otomatis dari kebiasaan <b>{sumberKebiasaan}</b> (termin &amp; marketing). Tetap bisa diubah.
                </div>
              )}

              {customerScreens.length > 0 && (() => {
                const siapList = customerScreens.filter((s) => s.statusKondisi === "SIAP_PAKAI");
                const shown = siapList.length > 0 ? siapList : customerScreens;
                return (
                  <div className="flex flex-wrap items-center gap-1.5">
                    {shown.slice(0, 3).map((scr) => (
                      <span
                        key={scr.id}
                        className={`inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-[11px] font-bold border ${
                          scr.statusKondisi === "SIAP_PAKAI"
                            ? "bg-[#ECFDF3] border-[#BBF7D0] text-[#0C844B]"
                            : "bg-[#FEF3C7] border-[#FDE68A] text-[#B45309]"
                        }`}
                      >
                        Screen Tersedia: <span className="num-mono">{scr.kodeScreen}</span> ({scr.lokasiRak || "Rak -"} ·{" "}
                        {scr.statusKondisi === "SIAP_PAKAI" ? "Siap Pakai" : "Perlu Re-Afdruk"})
                      </span>
                    ))}
                  </div>
                );
              })()}

              <div>
                <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">Alamat Kirim</label>
                <input
                  className="bento-input"
                  placeholder="Alamat tujuan pengiriman..."
                  value={alamatKirim}
                  onChange={(e) => setAlamatKirim(e.target.value)}
                />
              </div>
            </div>
          )}
        </section>

        {/* 2. DAFTAR ITEM (BODY + TUTUP DARI MASTER STOK) */}
        <section className="rounded-[16px] border border-[#E5E7EB] bg-white p-4 space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <div>
              <h3 className="text-xs font-bold uppercase tracking-wide text-[#6B7280]">
                2. Daftar Item ({baris.length} item)
              </h3>
            </div>
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => {
                  setProdSearch("");
                  setPickerMode("BODY");
                  if (products.length === 0 && !loadingData && !reloadingProducts) {
                    loadProductsList();
                  }
                }}
                className="btn-brand text-xs py-1.5 px-3"
              >
                <Plus size={13} /> Tambah Body
              </button>
              <button
                type="button"
                onClick={() => {
                  setProdSearch("");
                  setPickerMode("TUTUP");
                  if (products.length === 0 && !loadingData && !reloadingProducts) {
                    loadProductsList();
                  }
                }}
                className="btn-secondary text-xs py-1.5 px-3"
              >
                <Plus size={13} /> Tambah Tutup
              </button>
            </div>
          </div>

          {baris.length > 0 && (() => {
            const jmlProd = baris.filter((x) => !isTutupProduct(x.p) && x.cetak !== "Polos").length;
            const jmlBypass = baris.length - jmlProd;
            return (
              <div className="flex flex-wrap items-center gap-2 px-3 py-2 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] text-[11px] font-semibold">
                <span className="text-[#6B7280]">Alur Item Otomatis:</span>
                {jmlProd > 0 && (
                  <span className="px-2.5 py-0.5 rounded-full bg-[#EFF6FF] text-[#1D4ED8] border border-[#BFDBFE] whitespace-nowrap">
                    {jmlProd} Masuk Antrean Produksi
                  </span>
                )}
                {jmlBypass > 0 && (
                  <span className="px-2.5 py-0.5 rounded-full bg-[#ECFDF3] text-[#0D8A4E] border border-[#A7F3D0] whitespace-nowrap">
                    {jmlBypass} Bypass Produksi → Siap Kirim
                  </span>
                )}
              </div>
            );
          })()}

          {pickerMode && (
            <div className="p-3.5 rounded-xl bg-[#F8F9FA] border border-[#8E0E24]/30 space-y-2.5">
              <div className="flex items-center justify-between">
                <span className="text-xs font-bold text-[#111827]">
                  Pilih {pickerMode === "TUTUP" ? "Tutup (Stok)" : "Body Cup (Stok)"}
                </span>
                <button type="button" onClick={() => setPickerMode(null)} className="text-xs text-[#6B7280] hover:text-[#111827] cursor-pointer">
                  <X size={14} />
                </button>
              </div>
              <SearchInput
                value={prodSearch}
                onChange={(e) => setProdSearch(e.target.value)}
                placeholder="Cari SKU atau nama barang..."
                className="w-full"
              />
              <div className="max-h-60 overflow-y-auto divide-y divide-[#E5E7EB] bg-white rounded-xl border border-[#E5E7EB]">
                {(loadingData || reloadingProducts) && products.length === 0 ? (
                  <div className="p-3 text-xs text-[#6B7280] text-center">Memuat daftar stok...</div>
                ) : productsError && products.length === 0 ? (
                  <div className="p-3 text-xs text-center space-y-2">
                    <div className="text-[#8E0E24] font-semibold">{productsError}</div>
                    <button
                      type="button"
                      disabled={reloadingProducts}
                      onClick={() => loadProductsList()}
                      className="btn-secondary text-[11px] py-1 px-3 mx-auto disabled:opacity-50"
                    >
                      Muat Ulang Stok
                    </button>
                  </div>
                ) : pickerProducts.length === 0 ? (
                  <div className="p-3 text-xs text-[#6B7280] text-center space-y-2">
                    <div>Tidak ada produk ditemukan.</div>
                    {!prodSearch.trim() && (
                      <button
                        type="button"
                        disabled={reloadingProducts}
                        onClick={() => loadProductsList()}
                        className="btn-secondary text-[11px] py-1 px-3 mx-auto disabled:opacity-50"
                      >
                        Muat Ulang
                      </button>
                    )}
                  </div>
                ) : (
                  pickerProducts.map((p) => {
                    const stk = getProductStock(p);
                    return (
                      <button
                        key={p.id}
                        type="button"
                        onClick={() => handleAddProduct(p)}
                        className="w-full text-left px-3.5 py-2.5 hover:bg-[#F8F9FA] flex items-center justify-between gap-2 cursor-pointer"
                      >
                        <div className="min-w-0">
                          <div className="text-xs font-bold text-[#111827] truncate">{p.name || p.nama}</div>
                          <div className="text-[11px] text-[#6B7280] tabular-nums">
                            {p.sku || p.kodeBarang || p.id} · {fmtRp(p.price || 0)}/pcs
                          </div>
                        </div>
                        <span className={`text-xs font-bold tabular-nums shrink-0 ${stk > 0 ? "text-emerald-700" : "text-[#8E0E24]"}`}>
                          Stok {stk.toLocaleString("id-ID")}
                        </span>
                      </button>
                    );
                  })
                )}
              </div>
            </div>
          )}

          {baris.length === 0 ? (
            <div className="p-6 rounded-xl bg-[#F8F9FA] border border-dashed border-[#D1D5DB] text-center space-y-1">
              <Package size={24} className="mx-auto text-[#9CA3AF]" />
              <div className="text-xs font-bold text-[#111827]">Belum ada item</div>
              <div className="text-[11px] text-[#6B7280]">Klik tombol <b>+ Tambah Body</b> atau <b>+ Tambah Tutup</b> untuk memilih dari master stok.</div>
            </div>
          ) : (
            <div className="space-y-3">
              {baris.map((b) => {
                const stk = getProductStock(b.p);
                const moq = Number(b.p.moq || 0);
                const isLidOnly = isTutupProduct(b.p);
                const isBypass = isLidOnly || b.cetak === "Polos";
                const maksWarna = b.cetak.toLowerCase().includes("2 warna") ? 2 : b.cetak === "Polos" ? 0 : 1;
                const rowSub = b.qty * b.harga + (b.tutup ? b.qtyTutup * b.hargaTutup : 0);
                const rowMod = b.qty * b.modalBody + (b.tutup ? b.qtyTutup * b.modalTutup : 0);
                const rowMargin = rowSub > 0 && rowMod > 0 ? Math.round(((rowSub - rowMod) / rowSub) * 1000) / 10 : null;
                return (
                  <div key={b.id} className="rounded-[16px] border border-[#E5E7EB] bg-[#F8F9FA] p-4 space-y-3">
                    <div className="flex items-start justify-between gap-2">
                      <div>
                        <div className="text-sm font-bold text-[#111827]">{b.p.name || b.p.nama}</div>
                        <div className="flex flex-wrap items-center gap-1.5 mt-1 text-[10px] font-semibold">
                          <span className="px-2 py-0.5 rounded bg-white border border-[#E5E7EB] text-[#111827] tabular-nums">
                            {b.p.sku || b.p.kodeBarang || b.p.id}
                          </span>
                          {b.p.size && <span className="px-2 py-0.5 rounded bg-white border border-[#E5E7EB] text-[#6B7280]">{b.p.size}</span>}
                          {moq > 0 && <span className="px-2 py-0.5 rounded bg-white border border-[#E5E7EB] text-[#6B7280]">MOQ {moq.toLocaleString("id-ID")}</span>}
                          {isBypass ? (
                            <span className="px-2 py-0.5 rounded-full bg-[#ECFDF3] text-[#0D8A4E] border border-[#A7F3D0] whitespace-nowrap">
                              Bypass Produksi → Siap Kirim
                            </span>
                          ) : (
                            <span className="px-2 py-0.5 rounded-full bg-[#EFF6FF] text-[#1D4ED8] border border-[#BFDBFE] whitespace-nowrap">
                              Masuk Antrean Produksi
                            </span>
                          )}
                        </div>
                      </div>
                      <button
                        type="button"
                        onClick={() => setBaris((prev) => prev.filter((x) => x.id !== b.id))}
                        className="p-1.5 rounded-lg text-[#6B7280] hover:text-[#8E0E24] hover:bg-white cursor-pointer"
                        title="Hapus baris"
                      >
                        <Trash2 size={15} />
                      </button>
                    </div>

                    {/* 2-Column BODY | TUTUP */}
                    <div className={`grid grid-cols-1 ${isLidOnly ? "" : "md:grid-cols-2"} gap-3`}>
                      <div className="rounded-xl bg-white border border-[#E5E7EB] p-3 space-y-2">
                        <div className="flex items-center justify-between">
                          <span className="text-[10px] font-extrabold uppercase text-[#6B7280]">{isLidOnly ? "TUTUP" : "BODY"}</span>
                          <span className={`text-[11px] font-bold tabular-nums ${stk >= b.qty ? "text-emerald-700" : "text-[#8E0E24]"}`}>
                            Stok {stk.toLocaleString("id-ID")}
                          </span>
                        </div>
                        <div className="space-y-2.5">
                          <div>
                            <label className="block text-[10px] font-semibold text-[#6B7280] mb-1">Jumlah (pcs)</label>
                            <div className="flex items-center gap-1.5">
                              <button
                                type="button"
                                onClick={() => {
                                  const nextQ = Math.max(0, b.qty - 500);
                                  updateBaris(b.id, {
                                    qty: nextQ,
                                    qtyTutup: b.tutup && b.qtyTutup === b.qty ? nextQ : b.qtyTutup
                                  });
                                }}
                                className="w-8 h-8 rounded-lg bg-[#F3F4F6] hover:bg-[#E5E7EB] text-xs font-bold shrink-0 cursor-pointer"
                              >
                                −
                              </button>
                              <input
                                type="number"
                                min={0}
                                className="bento-input min-w-[96px] flex-1 py-1.5 px-2.5 text-center tabular-nums text-xs font-bold"
                                value={b.qty}
                                onChange={(e) => {
                                  const nextQ = Math.max(0, Number(e.target.value) || 0);
                                  updateBaris(b.id, {
                                    qty: nextQ,
                                    qtyTutup: b.tutup && b.qtyTutup === b.qty ? nextQ : b.qtyTutup
                                  });
                                }}
                              />
                              <button
                                type="button"
                                onClick={() => {
                                  const nextQ = b.qty + 500;
                                  updateBaris(b.id, {
                                    qty: nextQ,
                                    qtyTutup: b.tutup && b.qtyTutup === b.qty ? nextQ : b.qtyTutup
                                  });
                                }}
                                className="w-8 h-8 rounded-lg bg-[#F3F4F6] hover:bg-[#E5E7EB] text-xs font-bold shrink-0 cursor-pointer"
                              >
                                +
                              </button>
                            </div>
                          </div>
                          <div>
                            <label className="block text-[10px] font-semibold text-[#6B7280] mb-1">Harga / pcs (Rp)</label>
                            <input
                              type="number"
                              min={0}
                              className="bento-input py-1.5 tabular-nums text-xs font-semibold"
                              value={b.harga}
                              onChange={(e) => updateBaris(b.id, { harga: Math.max(0, Number(e.target.value) || 0) })}
                            />
                          </div>
                        </div>
                      </div>

                      {!isLidOnly && (
                        <div className="rounded-xl bg-white border border-[#E5E7EB] p-3 space-y-2">
                          <div className="flex items-center justify-between">
                            <span className="text-[10px] font-extrabold uppercase text-[#6B7280]">TUTUP</span>
                            {b.tutup && (
                              <button
                                type="button"
                                onClick={() => attachLid(b.id, null)}
                                className="text-[11px] font-bold text-[#8E0E24] hover:underline cursor-pointer"
                              >
                                Lepas
                              </button>
                            )}
                          </div>
                          {!b.tutup ? (
                            <select
                              className="bento-input text-xs"
                              value=""
                              onChange={(e) => {
                                const lid = lidProducts.find((x) => String(x.id) === e.target.value);
                                if (lid) attachLid(b.id, lid);
                              }}
                            >
                              <option value="">+ Pilih Tutup dari Stok...</option>
                              {lidProducts.map((l) => (
                                <option key={l.id} value={l.id}>
                                  {l.name || l.nama} (Stok: {getProductStock(l).toLocaleString("id-ID")})
                                </option>
                              ))}
                            </select>
                          ) : (
                            <>
                              <div className="flex items-center justify-between text-xs">
                                <span className="font-bold text-[#111827] truncate">{b.tutup.name || b.tutup.nama}</span>
                                <span className={`text-[11px] font-bold tabular-nums shrink-0 ${getProductStock(b.tutup) >= b.qtyTutup ? "text-emerald-700" : "text-[#8E0E24]"}`}>
                                  Stok {getProductStock(b.tutup).toLocaleString("id-ID")}
                                </span>
                              </div>
                              <div className="grid grid-cols-2 gap-2">
                                <div>
                                  <label className="block text-[10px] font-semibold text-[#6B7280] mb-0.5">Qty Tutup</label>
                                  <input
                                    type="number"
                                    min={0}
                                    className="bento-input py-1.5 tabular-nums text-xs"
                                    value={b.qtyTutup}
                                    onChange={(e) => updateBaris(b.id, { qtyTutup: Math.max(0, Number(e.target.value) || 0) })}
                                  />
                                </div>
                                <div>
                                  <label className="block text-[10px] font-semibold text-[#6B7280] mb-0.5">Harga Tutup (0 = All-In)</label>
                                  <input
                                    type="number"
                                    min={0}
                                    className="bento-input py-1.5 tabular-nums text-xs"
                                    value={b.hargaTutup}
                                    onChange={(e) => updateBaris(b.id, { hargaTutup: Math.max(0, Number(e.target.value) || 0) })}
                                  />
                                </div>
                              </div>
                            </>
                          )}
                        </div>
                      )}
                    </div>

                    {moq > 0 && b.qty < moq && (
                      <div className="px-3 py-1.5 rounded-lg bg-[#FDF2F4] text-[11px] font-semibold text-[#8E0E24]">
                        Di bawah MOQ {moq.toLocaleString("id-ID")} pcs · konfirmasi butuh persetujuan Owner
                      </div>
                    )}
                    {stk < b.qty && (
                      <div className="px-3 py-1.5 rounded-lg bg-[#FDF2F4] text-[11px] font-semibold text-[#8E0E24]">
                        Stok kurang {(b.qty - stk).toLocaleString("id-ID")} pcs · invoice tidak bisa diterbitkan
                      </div>
                    )}

                    {/* Sablon & Warna */}
                    <div className="space-y-2 pt-1">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <span className="text-[11px] font-semibold text-[#6B7280] mr-1">Jenis Sablon:</span>
                        {CETAK_OPTIONS.map((opt) => (
                          <button
                            key={opt}
                            type="button"
                            onClick={() => {
                              const nextMax = opt.toLowerCase().includes("2 warna") ? 2 : opt === "Polos" ? 0 : 1;
                              updateBaris(b.id, {
                                cetak: opt,
                                warna: b.warna.slice(0, nextMax)
                              });
                            }}
                            className={`px-2.5 py-1 rounded-full text-[11px] font-semibold cursor-pointer ${
                              b.cetak === opt ? "bg-[#8E0E24] text-white" : "bg-white border border-[#E5E7EB] text-[#111827]"
                            }`}
                          >
                            {opt}
                          </button>
                        ))}
                      </div>

                      {b.cetak === "Polos" ? (
                        <p className="text-[11px] text-[#6B7280]">
                          Polos: tidak disablon dan tidak masuk antrean produksi. Langsung siap kirim dari stok.
                        </p>
                      ) : (
                        <div className="space-y-2">
                          <div className="flex flex-wrap items-center gap-1.5">
                            <span className="text-[11px] font-semibold text-[#6B7280] mr-1">Warna (maks {maksWarna}):</span>
                            {warnaList.map((w) => {
                              const picked = b.warna.includes(w);
                              return (
                                <button
                                  key={w}
                                  type="button"
                                  onClick={() => {
                                    if (picked) {
                                      updateBaris(b.id, { warna: b.warna.filter((x) => x !== w) });
                                    } else if (maksWarna === 1) {
                                      updateBaris(b.id, { warna: [w] });
                                    } else if (b.warna.length < maksWarna) {
                                      updateBaris(b.id, { warna: [...b.warna, w] });
                                    }
                                  }}
                                  className={`px-2.5 py-1 rounded-full text-[11px] font-semibold cursor-pointer ${
                                    picked ? "bg-[#111827] text-white" : "bg-white border border-[#E5E7EB] text-[#111827]"
                                  }`}
                                >
                                  {w}
                                </button>
                              );
                            })}
                          </div>
                          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                            <input
                              className="bento-input py-1.5 text-xs"
                              placeholder="Ukuran logo (cm), mis. 6 x 6"
                              value={b.ukuranLogo}
                              onChange={(e) => updateBaris(b.id, { ukuranLogo: e.target.value })}
                            />
                            <label className="flex items-center gap-2 px-3 py-1.5 rounded-xl bg-white border border-[#E5E7EB] text-xs text-[#6B7280] cursor-pointer">
                              <Upload size={13} />
                              <span className="truncate">{desainFile || "Lampirkan file desain (opsional)"}</span>
                              <input
                                type="file"
                                accept="image/*,.pdf"
                                className="hidden"
                                onChange={(e) => setDesainFile(e.target.files?.[0]?.name || "")}
                              />
                            </label>
                          </div>
                        </div>
                      )}
                    </div>

                    <div className="flex items-center justify-between pt-2 border-t border-[#E5E7EB] text-xs">
                      <span className="text-[#6B7280]">
                        {b.tutup
                          ? `Body ${fmtRp(b.qty * b.harga)} + Tutup ${fmtRp(b.qtyTutup * b.hargaTutup)}`
                          : "Subtotal baris"}
                      </span>
                      <div className="flex items-center gap-2">
                        {rowMargin !== null && (
                          <span
                            className={`px-2 py-0.5 rounded-full text-[11px] font-bold tabular-nums whitespace-nowrap ${
                              rowMargin < MARGIN_MIN_PERSEN ? "bg-[#FDF2F4] text-[#8E0E24]" : "bg-[#ECFDF3] text-[#0D8A4E]"
                            }`}
                          >
                            Margin {rowMargin}%
                          </span>
                        )}
                        <span className="font-extrabold tabular-nums text-[#111827]">{fmtRp(rowSub)}</span>
                      </div>
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </section>

        {/* 3. PEMBAYARAN, TERMIN, DEADLINE & CATATAN */}
        <section className="rounded-[16px] border border-[#E5E7EB] bg-white p-4 space-y-4">
          <h3 className="text-xs font-bold uppercase tracking-wide text-[#6B7280]">3. Pembayaran, Termin &amp; Deadline</h3>

          <div className="space-y-1.5">
            <div className="text-[11px] font-semibold text-[#6B7280]">Termin Pembayaran</div>
            <div className="flex flex-wrap gap-1.5">
              {TERMIN_OPTIONS.map((t) => (
                <button
                  key={t.id}
                  type="button"
                  onClick={() => {
                    setTermin(t.id);
                    setDpManual("");
                    if (t.id !== "dp" && t.id !== "lunas") setTanpaDp(true);
                  }}
                  className={`px-3 py-1.5 rounded-full text-xs font-semibold cursor-pointer ${
                    termin === t.id ? "bg-[#8E0E24] text-white" : "bg-[#F3F4F6] text-[#111827]"
                  }`}
                >
                  {t.label}
                </button>
              ))}
            </div>
          </div>

          {selectedCust?.bolehTanpaDp ? (
            <div className="px-3 py-2 rounded-xl bg-emerald-50 border border-emerald-200 text-xs text-emerald-800 font-medium">
              Customer ini boleh produksi tanpa DP (izin Owner).
            </div>
          ) : (
            <label className="flex items-start gap-2.5 p-3 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] text-xs cursor-pointer">
              <input
                type="checkbox"
                checked={tanpaDp}
                onChange={(e) => setTanpaDp(e.target.checked)}
                className="accent-[#8E0E24] mt-0.5"
              />
              <div>
                <div className="font-bold text-[#111827]">Produksi tanpa DP</div>
                <div className="text-[11px] text-[#6B7280]">Pesanan masuk persetujuan Owner dulu, lalu langsung diproduksi.</div>
              </div>
            </label>
          )}

          {termin === "dp" && (
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 p-3.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB]">
              <div>
                <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                  Nominal DP Sebelum Produksi (Rp)
                </label>
                <input
                  type="number"
                  min={0}
                  max={total}
                  className="bento-input tabular-nums"
                  placeholder="Isi nominal DP..."
                  value={dpManual}
                  onChange={(e) => setDpManual(e.target.value)}
                />
              </div>
              <div className="flex flex-col justify-center text-xs space-y-1">
                <div className="flex justify-between">
                  <span className="text-[#6B7280]">Persentase DP</span>
                  <span className="font-bold tabular-nums text-[#111827]">
                    {total > 0 ? Math.round((dpNominal / total) * 100) : 0}%
                  </span>
                </div>
                <div className="flex justify-between">
                  <span className="text-[#6B7280]">Pelunasan saat terima</span>
                  <span className="font-extrabold tabular-nums text-[#8E0E24]">{fmtRp(Math.max(0, total - dpNominal))}</span>
                </div>
              </div>
            </div>
          )}

          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">
                <Calendar size={11} className="inline mr-1" /> Deadline (+3 hari kerja)
              </label>
              <IndoDateInput
                value={deadline}
                onChange={(iso) => setDeadline(iso)}
                ariaLabel="Deadline"
              />
            </div>
            <div>
              <label className="block text-[11px] font-semibold text-[#6B7280] mb-1">Marketing (Opsional)</label>
              <input
                className="bento-input"
                placeholder="Nama marketing"
                value={marketing}
                onChange={(e) => setMarketing(e.target.value)}
              />
            </div>
            <div className="flex items-end pb-1">
              <label className="inline-flex items-center gap-2 text-xs font-semibold text-[#111827] cursor-pointer">
                <input
                  type="checkbox"
                  checked={ppnAktif}
                  onChange={(e) => setPpnAktif(e.target.checked)}
                  className="accent-[#8E0E24]"
                />
                Tambah PPN 11%
              </label>
            </div>
          </div>

          {(termin === "dp" || termin === "lunas") && (
            <div className="p-3.5 rounded-xl bg-[#F8F9FA] border border-[#E5E7EB] space-y-3">
              <label className="flex items-center justify-between gap-2 cursor-pointer">
                <div>
                  <div className="text-xs font-bold text-[#111827]">
                    {termin === "lunas" ? "Sudah dibayar sekarang" : "DP sudah diterima sekarang"}
                  </div>
                  <div className="text-[11px] text-[#6B7280]">Kalau belum, catat nanti dari detail invoice.</div>
                </div>
                <input
                  type="checkbox"
                  checked={dpSekarang}
                  onChange={(e) => setDpSekarang(e.target.checked)}
                  className="accent-[#8E0E24] w-4 h-4"
                />
              </label>

              {dpSekarang && (
                <div className="space-y-2.5 pt-2 border-t border-[#E5E7EB]">
                  {rekeningOptions.length === 0 ? (
                    <div className="px-3 py-2 rounded-xl bg-amber-50 border border-amber-200 text-xs text-amber-800">
                      Belum ada rekening kas/bank terdaftar. Tambahkan di <b>Pengaturan → Rekening Bank</b> terlebih dahulu.
                    </div>
                  ) : (
                    <div className="flex flex-wrap gap-1.5">
                      {rekeningOptions.map((r) => (
                        <button
                          key={r.id}
                          type="button"
                          onClick={() => setRekDp(r)}
                          className={`px-3 py-1 rounded-full text-xs font-semibold cursor-pointer ${
                            rekDp?.id === r.id ? "bg-[#111827] text-white" : "bg-white border border-[#E5E7EB] text-[#111827]"
                          }`}
                        >
                          {r.label}
                        </button>
                      ))}
                    </div>
                  )}
                  {rekDp && !rekDp.tunai && (
                    <label className="flex items-center justify-between gap-2 px-3.5 py-2 rounded-xl bg-white border border-[#E5E7EB] text-xs cursor-pointer">
                      <span className="inline-flex items-center gap-2 text-[#111827] font-semibold">
                        <Upload size={14} className="text-[#8E0E24]" />
                        {buktiDpName || "Upload foto bukti transfer DP (Wajib)"}
                      </span>
                      <span className="text-[11px] text-[#8E0E24] font-bold">Pilih File</span>
                      <input type="file" accept="image/*" className="hidden" onChange={handleBuktiFile} />
                    </label>
                  )}
                </div>
              )}
            </div>
          )}

          <div className="space-y-2 pt-2 border-t border-[#F3F4F6]">
            <div className="text-[11px] font-semibold text-[#6B7280]">Catatan di Invoice</div>
            {CATATAN_STANDAR.map((note) => (
              <label key={note} className="flex items-center gap-2 text-xs text-[#111827] cursor-pointer">
                <input
                  type="checkbox"
                  checked={catatanChecked.has(note)}
                  onChange={(e) => {
                    const next = new Set(catatanChecked);
                    if (e.target.checked) next.add(note);
                    else next.delete(note);
                    setCatatanChecked(next);
                  }}
                  className="accent-[#8E0E24]"
                />
                <span>{note}</span>
              </label>
            ))}
            <textarea
              rows={2}
              className="bento-input text-xs"
              placeholder="Catatan khusus (opsional)..."
              value={catatanKhusus}
              onChange={(e) => setCatatanKhusus(e.target.value)}
            />
          </div>
        </section>

      </div>
    </SlideOverDrawer>
  );
}
