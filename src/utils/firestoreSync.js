import { getAdminIdToken } from "./api.js";

export const FIRESTORE_DOCUMENTS_BASE =
  "https://firestore.googleapis.com/v1/projects/indopack-lestari/databases/(default)/documents";

export function toFirestoreValue(val) {
  if (val === null || val === undefined) return { nullValue: null };
  if (typeof val === "boolean") return { booleanValue: val };
  if (typeof val === "number") {
    if (!Number.isFinite(val)) return { doubleValue: 0 };
    if (Number.isInteger(val)) return { integerValue: String(val) };
    return { doubleValue: val };
  }
  if (typeof val === "string") return { stringValue: val };
  if (Array.isArray(val)) {
    return { arrayValue: { values: val.map((item) => toFirestoreValue(item)) } };
  }
  if (typeof val === "object") {
    return { mapValue: { fields: toFirestoreFields(val) } };
  }
  return { stringValue: String(val) };
}

export function toFirestoreFields(obj) {
  const fields = {};
  for (const [k, v] of Object.entries(obj || {})) {
    if (v === undefined) continue;
    fields[k] = toFirestoreValue(v);
  }
  return fields;
}

export function fromFirestoreValue(val) {
  if (!val || typeof val !== "object") return null;
  if ("nullValue" in val) return null;
  if ("booleanValue" in val) return Boolean(val.booleanValue);
  if ("integerValue" in val) return Number(val.integerValue);
  if ("doubleValue" in val) return Number(val.doubleValue);
  if ("stringValue" in val) return val.stringValue;
  if ("timestampValue" in val) return val.timestampValue;
  if ("arrayValue" in val) {
    return (val.arrayValue?.values || []).map((v) => fromFirestoreValue(v));
  }
  if ("mapValue" in val) {
    return fromFirestoreFields(val.mapValue?.fields || {});
  }
  return null;
}

export function fromFirestoreFields(fields) {
  const out = {};
  for (const [k, v] of Object.entries(fields || {})) {
    out[k] = fromFirestoreValue(v);
  }
  return out;
}

function safeDocId(raw) {
  return String(raw || "")
    .trim()
    .replace(/[/\\#?]+/g, "_")
    .slice(0, 140) || `DOC_${Date.now()}`;
}

async function resolveToken(explicitToken) {
  return explicitToken || (await getAdminIdToken());
}

export async function upsertFirestoreDoc(collection, docId, data, { token = null, merge = true } = {}) {
  const activeToken = await resolveToken(token);
  if (!activeToken) return { ok: false, skipped: true, reason: "NO_AUTH_TOKEN" };

  const cleanId = safeDocId(docId);
  const fields = toFirestoreFields(data);
  const masks = merge
    ? Object.keys(fields)
        .map((k) => `updateMask.fieldPaths=${encodeURIComponent(k)}`)
        .join("&")
    : "";
  const url = `${FIRESTORE_DOCUMENTS_BASE}/${encodeURIComponent(collection)}/${encodeURIComponent(cleanId)}${
    masks ? `?${masks}` : ""
  }`;
  try {
    const res = await fetch(url, {
      method: "PATCH",
      headers: {
        Authorization: `Bearer ${activeToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ fields }),
    });
    const json = await res.json().catch(() => ({}));
    return { ok: res.ok, status: res.status, id: cleanId, data: json };
  } catch (err) {
    return { ok: false, error: err.message };
  }
}

export async function getFirestoreDoc(collection, docId, { token = null } = {}) {
  const activeToken = await resolveToken(token);
  const headers = activeToken ? { Authorization: `Bearer ${activeToken}` } : {};
  const cleanId = safeDocId(docId);
  try {
    const res = await fetch(
      `${FIRESTORE_DOCUMENTS_BASE}/${encodeURIComponent(collection)}/${encodeURIComponent(cleanId)}`,
      { headers }
    );
    if (!res.ok) return { ok: false, status: res.status, data: null };
    const json = await res.json();
    return { ok: true, status: res.status, data: fromFirestoreFields(json?.fields || {}) };
  } catch (err) {
    return { ok: false, error: err.message, data: null };
  }
}

export async function deleteFirestoreDoc(collection, docId, { token = null } = {}) {
  const activeToken = await resolveToken(token);
  if (!activeToken) return { ok: false, skipped: true };
  const cleanId = safeDocId(docId);
  try {
    const res = await fetch(
      `${FIRESTORE_DOCUMENTS_BASE}/${encodeURIComponent(collection)}/${encodeURIComponent(cleanId)}`,
      { method: "DELETE", headers: { Authorization: `Bearer ${activeToken}` } }
    );
    return { ok: res.ok, status: res.status };
  } catch (err) {
    return { ok: false, error: err.message };
  }
}

/**
 * Sinkronkan SKU Master + Layer FIFO awal ke Firestore koleksi `products` dan `stock_batches`
 * agar langsung terbaca real-time oleh APK Flutter (`entities.dart` ProductEntity & StockBatchEntity).
 */
export async function syncSkuToFirestore(skuItem, opts = {}) {
  const kode = safeDocId(skuItem.sku || skuItem.kodeBarang || skuItem.id);
  const qty = Math.max(0, Math.round(Number(skuItem.stock ?? skuItem.stockQty ?? 0)));
  const cost = Number(skuItem.costPrice ?? skuItem.hargaBeli ?? 0);
  const sell = Number(skuItem.price ?? skuItem.hargaJual ?? skuItem.harga ?? (cost > 0 ? Math.round(cost * 1.35) : 0));
  const nowMs = Date.now();

  const prodPayload = {
    kodeBarang: kode,
    namaBarang: String(skuItem.name || skuItem.namaBarang || kode),
    merk: String(skuItem.brand || skuItem.merk || skuItem.kode || ""),
    material: String(skuItem.material || skuItem.category || "PP"),
    bottomType: String(skuItem.bottomType || ""),
    model: String(skuItem.model || skuItem.name || ""),
    ukuran: String(skuItem.size || skuItem.ukuran || "-"),
    warna: String(skuItem.color || skuItem.warna || "Bening"),
    harga: sell,
    hargaBeli: cost,
    hargaJual: sell,
    stockQty: qty,
    kategori: String(skuItem.category || skuItem.kategori || "CUP PP"),
    unit: String(skuItem.unit || "Pcs"),
    reorderPoint: Math.max(0, Math.round(Number(skuItem.minStock ?? skuItem.reorderPoint ?? 1000))),
    stokMaks: 0,
    isHargaBeliEstimasi: false,
    uomDusToPcs: Math.max(1, Math.round(Number(skuItem.isiPerDus ?? skuItem.uomDusToPcs ?? 1000))),
    dusPanjang: Number(skuItem.panjangCm ?? skuItem.dusPanjang ?? 0),
    dusLebar: Number(skuItem.lebarCm ?? skuItem.dusLebar ?? 0),
    dusTinggi: Number(skuItem.tinggiCm ?? skuItem.dusTinggi ?? 0),
    updatedAt: nowMs,
  };

  const prodRes = await upsertFirestoreDoc("products", kode, prodPayload, opts);
  let batchRes = null;
  if (qty > 0 && cost >= 0) {
    const batchId = `BATCH-OPEN-${kode}`;
    batchRes = await upsertFirestoreDoc(
      "stock_batches",
      batchId,
      {
        id: batchId,
        kodeBarang: kode,
        tanggalMasuk: nowMs,
        hargaBeliPabrik: cost,
        qtyMasuk: qty,
        qtyTersisa: qty,
        noPoPabrik: skuItem.noPoPabrik || "SALDO-AWAL",
        supplierId: skuItem.supplierId || "",
        catatan: skuItem.catatan || "Layer HPP FIFO Awal",
      },
      opts
    );
  }
  return { prodRes, batchRes };
}

/**
 * Sinkronkan daftar rekening resmi ke Firestore `settings/payment_methods` & `bank_accounts`.
 */
export async function syncBankAccountsToFirestore(accounts = [], opts = {}) {
  const nowMs = Date.now();
  const normalizedItems = (Array.isArray(accounts) ? accounts : []).map((acc, idx) => {
    const nama = String(acc.nama || acc.bank || "Kas Tunai").trim();
    const nomor = String(acc.nomorRekening || "").trim();
    const id = String(acc.id || `rek_${nama.toLowerCase().replace(/[^a-z0-9]+/g, "_")}`);
    const isTunai = /tunai|kas/i.test(nama) && !nomor;
    const isQris = /qris/i.test(nama);
    return {
      id,
      nama,
      tipe: "SEMUA",
      jenis: isTunai ? "TUNAI" : isQris ? "QRIS" : "BANK",
      nomorRekening: nomor,
      atasNama: String(acc.atasNama || "PT IndoPack Lestari"),
      aktif: acc.aktif !== false,
      utama: Boolean(acc.isPrimary ?? acc.utama ?? idx === 0),
      kodeAkun: String(acc.kodeAkun || (isTunai ? "1101" : "1102")),
      alias: Array.isArray(acc.alias) ? acc.alias : [],
    };
  });

  const pmRes = await upsertFirestoreDoc(
    "settings",
    "payment_methods",
    { items: normalizedItems, updatedAt: nowMs },
    { ...opts, merge: true }
  );
  const accResults = [];
  for (const item of normalizedItems) {
    accResults.push(await upsertFirestoreDoc("bank_accounts", item.id, { ...item, updatedAt: nowMs }, opts));
  }
  return { pmRes, accResults };
}

/**
 * Sinkronkan 1 transaksi kas ke koleksi Firestore `cashflow_transactions`.
 */
export async function syncCashflowToFirestore(tx, opts = {}) {
  const id = safeDocId(tx.id || `TRX-${Date.now()}`);
  const tgl = String(tx.tanggal || tx.date || new Date().toISOString().slice(0, 10)).slice(0, 10);
  const parsedMs = Date.parse(`${tgl}T00:00:00Z`);
  const ts = Number.isFinite(parsedMs) ? parsedMs : Date.now();
  const isIn =
    String(tx.tipe || tx.type || "")
      .trim()
      .toUpperCase() === "MASUK" ||
    String(tx.type || "")
      .trim()
      .toLowerCase() === "in";
  return upsertFirestoreDoc(
    "cashflow_transactions",
    id,
    {
      id,
      tanggal: tgl,
      timestamp: ts,
      nominal: Number(tx.nominal ?? tx.amount ?? 0),
      kategori: String(tx.kategori || tx.category || (isIn ? "Pemasukan Usaha" : "Biaya Operasional")),
      tipe: isIn ? "MASUK" : "KELUAR",
      metodePembayaran: String(tx.rekening || tx.metodePembayaran || "Bank BCA"),
      sumberDana: String(tx.rekening || tx.sumberDana || "Bank BCA"),
      keterangan: String(tx.keterangan || tx.description || "-"),
      invoiceId: tx.invoiceId || null,
      statusApproval: tx.statusApproval || "Disetujui",
      referensiTransaksi: tx.referensiTransaksi || tx.source || "",
      createdAt: Date.now(),
      ppn: Number(tx.ppn || 0),
      potongKasbon: Number(tx.potongKasbon || 0),
    },
    opts
  );
}

/**
 * Sinkronkan Customer ke koleksi Firestore `customers`.
 */
export async function syncCustomerToFirestore(cust, opts = {}) {
  const id = safeDocId(cust.id || `CUST-${cust.name || cust.namaCustomer}`);
  const nama = String(cust.name || cust.namaCustomer || "").trim();
  return upsertFirestoreDoc(
    "customers",
    id,
    {
      id,
      namaCustomer: nama,
      name: nama,
      namaBisnis: cust.businessName || cust.namaBisnis || "",
      phone: cust.phone || "",
      alamat: cust.address || cust.alamat || "",
      lokasi: cust.location || cust.lokasi || "",
      bolehTanpaDp: Boolean(cust.bolehTanpaDp),
      batasKredit: Number(cust.batasKredit || 0),
      limitKredit: Number(cust.batasKredit || 0),
      terminDefault: cust.terminDefault || "dp",
      marketing: cust.marketing || "",
      email: cust.email || "",
      npwp: cust.npwp || "",
      createdAt: Date.now(),
    },
    opts
  );
}

/**
 * Sinkronkan Invoice / Piutang Pembukaan ke koleksi Firestore `invoices` (+ `debts` jika piutang terbuka).
 */
export async function syncInvoiceToFirestore(inv, opts = {}) {
  const id = safeDocId(inv.id || inv.nomorInvoice || `INV-${Date.now()}`);
  const total = Number(inv.totalAkhir ?? inv.totalAmount ?? inv.total ?? 0);
  const dp = Number(inv.downPayment ?? inv.dpAmount ?? inv.jumlahBayar ?? 0);
  const sisa = inv.remainingAmount !== undefined ? Number(inv.remainingAmount) : Math.max(0, total - dp);
  const tgl = String(inv.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10);
  const isPaid = sisa <= 0;

  return upsertFirestoreDoc(
    "invoices",
    id,
    {
      id,
      nomorInvoice: String(inv.nomorInvoice || id),
      tanggal: tgl,
      customerId: String(inv.customerId || ""),
      customerName: String(inv.customerName || ""),
      subtotal: Number(inv.subtotal ?? total),
      diskonPersen: Number(inv.diskonPersen || 0),
      diskonNominal: Number(inv.diskonNominal || 0),
      downPayment: dp,
      totalAkhir: total,
      remainingAmount: sisa,
      statusPesanan: inv.statusPesanan || (isPaid ? "Selesai" : "Menunggu Pelunasan"),
      statusApproval: inv.statusApproval || "Disetujui",
      paymentTerms: inv.paymentTerms || "DP_COD",
      dueDate: inv.dueDate || "",
      alamatKirim: inv.alamatKirim || "",
      marketing: inv.marketing || "",
      accOwner: Boolean(inv.accOwner ?? true),
      stockDeducted: Boolean(inv.stockDeducted ?? inv.skipStockDeduction ?? false),
      createdAt: Date.now(),
      versi: 1,
      ppnPersen: Number(inv.ppnPersen || 0),
      ppnTermasuk: Boolean(inv.ppnTermasuk),
    },
    opts
  );
}

/**
 * Sinkronkan Supplier ke koleksi Firestore `suppliers`.
 */
export async function syncSupplierToFirestore(sup, opts = {}) {
  const nama = String(sup.nama || sup.name || "").trim();
  const id = safeDocId(sup.id || `SUP-${nama}`);
  return upsertFirestoreDoc(
    "suppliers",
    id,
    {
      id,
      nama,
      name: nama,
      kontak: sup.phone || sup.kontak || "",
      phone: sup.phone || sup.kontak || "",
      alamat: sup.address || sup.alamat || "",
      pic: sup.picName || sup.pic || "",
      npwp: sup.npwp || "",
      rekening: sup.bankAcc ? `${sup.bankName || ""} ${sup.bankAcc}`.trim() : sup.rekening || "",
      terminHari: Number(sup.terminHari ?? 14),
      tarifSablonPerPcs: 0,
      isMarketing: false,
      email: sup.email || "",
      catatan: sup.kategoriPemasok || sup.catatan || "",
      createdAt: Date.now(),
    },
    opts
  );
}

/**
 * Sinkronkan Utang Supplier atau Piutang ke koleksi Firestore `debts` (HutangPiutangEntity).
 */
export async function syncDebtToFirestore(debt, opts = {}) {
  const id = safeDocId(debt.id || `DEBT-${Date.now()}`);
  const sisa = Number(debt.sisa ?? debt.nominal ?? 0);
  return upsertFirestoreDoc(
    "debts",
    id,
    {
      id,
      tipe: String(debt.tipe || "HUTANG").toUpperCase(),
      pihak: String(debt.pihak || "-"),
      pihakId: debt.pihakId || "",
      keterangan: String(debt.keterangan || "-"),
      nominal: sisa,
      tanggal: String(debt.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10),
      jatuhTempo: debt.jatuhTempo || "",
      status: sisa <= 0 ? "Lunas" : "Belum Lunas",
      nomorFaktur: debt.nomorFaktur || debt.nomorInvoice || "",
      poId: debt.poId || "",
      ppn: Number(debt.ppn || 0),
      createdAt: Date.now(),
      versi: 1,
    },
    opts
  );
}

const HASH_LS_KEY = "indopack_imported_file_hashes";

/**
 * Cek apakah fileHash sudah pernah diimpor sebelumnya (Idempotency Guard lokal + Firestore).
 */
export async function checkImportHashExists(fileHash, opts = {}) {
  if (!fileHash) return false;
  try {
    const raw = localStorage.getItem(HASH_LS_KEY);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (parsed && typeof parsed === "object" && parsed[fileHash]) return true;
    }
  } catch {}
  const remote = await getFirestoreDoc("system", "import_hashes", opts);
  const hashes = remote?.data?.hashes;
  return Boolean(hashes && typeof hashes === "object" && hashes[fileHash]);
}

/**
 * Catat fileHash setelah impor sukses agar file identik tidak bisa di-impor ulang.
 */
export async function recordImportHash(fileHash, meta = {}, opts = {}) {
  if (!fileHash) return false;
  const entry = {
    fileName: String(meta.fileName || ""),
    kind: String(meta.kind || ""),
    importedAt: new Date().toISOString(),
  };
  try {
    const raw = localStorage.getItem(HASH_LS_KEY);
    const prev = raw ? JSON.parse(raw) : {};
    prev[fileHash] = entry;
    localStorage.setItem(HASH_LS_KEY, JSON.stringify(prev));
  } catch {}
  const remote = await getFirestoreDoc("system", "import_hashes", opts);
  const existingHashes = (remote?.data?.hashes && typeof remote.data.hashes === "object") ? remote.data.hashes : {};
  const nextHashes = { ...existingHashes, [fileHash]: entry };
  const res = await upsertFirestoreDoc("system", "import_hashes", { hashes: nextHashes, updatedAt: Date.now() }, opts);
  return res.ok;
}
