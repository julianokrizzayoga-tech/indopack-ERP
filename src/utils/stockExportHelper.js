import { fmtDateDmy, normalizeToIsoDate } from "./dateIndo.js";

/**
 * Hitung HPP / Harga Beli per pcs dengan prioritas field eksplisit lalu fallback margin standar.
 */
export function getProductHppUnit(p) {
  const explicit = Number(p?.costPrice ?? p?.hpp ?? p?.hargaBeli ?? 0);
  if (Number.isFinite(explicit) && explicit > 0) return explicit;
  return Math.round((Number(p?.price) || 0) * 0.68);
}

/**
 * Ekstrak tanggal YYYY-MM-DD dan waktu lokal ringkas dari objek log mutasi stok.
 */
function getLogIsoDateAndTime(log) {
  const raw = String(log?.timestamp || log?.createdAt || log?.tanggal || log?.date || "").trim();
  const isoDate = normalizeToIsoDate(raw);
  const timeMatch = raw.match(/T(\d{2}:\d{2}:\d{2})/);
  return {
    isoDate,
    waktu: isoDate ? `${fmtDateDmy(isoDate)}${timeMatch ? ` ${timeMatch[1]}` : ""}` : raw || "-",
  };
}

/**
 * Hitung perubahan stok (+/- pcs) dari sebuah record log mutasi.
 */
export function extractStockDeltaFromLog(log) {
  if (!log || typeof log !== "object") return 0;
  const qc = log.qtyChange ?? log.quantityChange ?? log.delta;
  if (qc !== undefined && qc !== null && qc !== "" && !Number.isNaN(Number(qc))) {
    return Number(qc);
  }
  const qty = Math.abs(Number(log.qty ?? log.quantity ?? log.jumlah ?? 0) || 0);
  if (qty <= 0) return 0;

  const action = String(log.action || log.movementType || log.type || "").toUpperCase();
  if (
    ["OUT", "KELUAR", "SCRAP", "SCRAP_REJECT", "STOCK_OUT", "SURAT_JALAN", "PRODUCTION_OUT", "USAGE", "PEMAKAIAN"].includes(action) ||
    action.includes("OUT") ||
    action.includes("KELUAR")
  ) {
    return -qty;
  }
  if (
    ["IN", "MASUK", "RESTOCK", "PO_RECEIVE", "RECEIPT", "TERIMA_PO", "STOCK_IN"].includes(action) ||
    action.includes("IN") ||
    action.includes("MASUK")
  ) {
    return qty;
  }
  return 0;
}

/**
 * Susun baris Excel Master Stok dengan HPP/Harga Beli khusus Owner & Admin.
 */
export function buildStockMasterRows(products = [], { includeCost = true } = {}) {
  return (Array.isArray(products) ? products : []).map((p) => {
    const stockPcs = Math.max(0, Number(p?.stock ?? p?.stokTersedia ?? 0) || 0);
    const isiPerDus = Math.max(1, Number(p?.isiPerDus || 1000) || 1000);
    const base = {
      SKU: p?.sku || p?.kodeBarang || p?.id || "-",
      Nama: p?.name || p?.nama || "-",
      Kategori: p?.category || p?.kategori || "-",
      Ukuran: p?.size || "-",
      "Stok (Pcs)": stockPcs,
      "Stok (Dus)": Math.floor(stockPcs / isiPerDus),
    };
    if (!includeCost) return base;

    const hppFifo = getProductHppUnit(p);
    const hargaJual = Math.max(0, Number(p?.price || 0) || 0);
    return {
      ...base,
      "Harga Beli / HPP FIFO": hppFifo,
      "Total Nilai Stok (HPP)": stockPcs * hppFifo,
      "Harga Jual": hargaJual,
      "Potensi Nilai Jual": stockPcs * hargaJual,
    };
  });
}

/**
 * Bangun 2 sheet Excel posisi stok dan rincian mutasi untuk tanggal tertentu (YYYY-MM-DD).
 */
export function buildStockPerDayExportSheets(
  products = [],
  logs = [],
  targetDateIso = "",
  { includeCost = true } = {}
) {
  const safeTargetIso = normalizeToIsoDate(targetDateIso) || new Date().toISOString().slice(0, 10);
  const dmyLabel = fmtDateDmy(safeTargetIso);
  const safeProducts = Array.isArray(products) ? products : [];
  const safeLogs = Array.isArray(logs) ? logs : [];

  const productIndexByKey = new Map();
  const productByKey = new Map();
  safeProducts.forEach((p, idx) => {
    const keys = [p?.id, p?.sku, p?.kodeBarang]
      .filter(Boolean)
      .map((k) => String(k).trim().toLowerCase());
    keys.forEach((k) => {
      if (!productIndexByKey.has(k)) productIndexByKey.set(k, idx);
      if (!productByKey.has(k)) productByKey.set(k, p);
    });
  });

  const statsByIndex = safeProducts.map(() => ({
    afterDelta: 0,
    masukHari: 0,
    keluarHari: 0,
  }));
  const dayMutationLogs = [];

  for (const log of safeLogs) {
    if (!log || typeof log !== "object") continue;
    const { isoDate, waktu } = getLogIsoDateAndTime(log);
    if (!isoDate) continue;

    const delta = extractStockDeltaFromLog(log);
    const candKeys = [log.productId, log.sku, log.kodeBarang]
      .filter(Boolean)
      .map((k) => String(k).trim().toLowerCase());
    let matchedIdx = -1;
    let matchedProd = null;
    for (const k of candKeys) {
      if (productIndexByKey.has(k)) {
        matchedIdx = productIndexByKey.get(k);
        matchedProd = productByKey.get(k);
        break;
      }
    }

    if (matchedIdx >= 0 && delta !== 0) {
      if (isoDate > safeTargetIso) {
        statsByIndex[matchedIdx].afterDelta += delta;
      } else if (isoDate === safeTargetIso) {
        if (delta > 0) statsByIndex[matchedIdx].masukHari += delta;
        else statsByIndex[matchedIdx].keluarHari += Math.abs(delta);
      }
    }

    const isStockRelated = matchedIdx >= 0 || Boolean(log.productId || log.sku || log.kodeBarang) || delta !== 0;
    if (isoDate === safeTargetIso && isStockRelated) {
      dayMutationLogs.push({
        _sort: String(log.timestamp || log.createdAt || ""),
        Waktu: waktu,
        SKU: log.sku || log.kodeBarang || matchedProd?.sku || log.productId || "-",
        "Nama Barang": log.productName || log.namaBarang || matchedProd?.name || matchedProd?.nama || "-",
        Aksi: log.action || log.movementType || log.type || (delta >= 0 ? "MASUK" : "KELUAR"),
        "Masuk (Pcs)": delta > 0 ? delta : 0,
        "Keluar (Pcs)": delta < 0 ? Math.abs(delta) : 0,
        Keterangan: log.reason || log.details || log.notes || "-",
      });
    }
  }

  dayMutationLogs.sort((a, b) => a._sort.localeCompare(b._sort));
  const mutationRows = dayMutationLogs.map(({ _sort, ...rest }) => rest);

  const stockRows = safeProducts.map((p, idx) => {
    const currentStock = Math.max(0, Number(p?.stock ?? p?.stokTersedia ?? 0) || 0);
    const isiPerDus = Math.max(1, Number(p?.isiPerDus || 1000) || 1000);
    const { afterDelta, masukHari, keluarHari } = statsByIndex[idx];
    const saldoAkhir = Math.max(0, currentStock - afterDelta);
    const saldoAwal = Math.max(0, saldoAkhir - masukHari + keluarHari);

    const base = {
      SKU: p?.sku || p?.kodeBarang || p?.id || "-",
      Nama: p?.name || p?.nama || "-",
      Kategori: p?.category || p?.kategori || "-",
      Ukuran: p?.size || "-",
      "Saldo Awal (Pcs)": saldoAwal,
      "Masuk (Pcs)": masukHari,
      "Keluar (Pcs)": keluarHari,
      "Saldo Akhir (Pcs)": saldoAkhir,
      "Saldo Akhir (Dus)": Math.floor(saldoAkhir / isiPerDus),
    };
    if (!includeCost) return base;

    const hppFifo = getProductHppUnit(p);
    const hargaJual = Math.max(0, Number(p?.price || 0) || 0);
    return {
      ...base,
      "Harga Beli / HPP FIFO": hppFifo,
      "Total Nilai Stok (HPP)": saldoAkhir * hppFifo,
      "Harga Jual": hargaJual,
    };
  });

  return [
    { name: `Stok Per ${dmyLabel}`, rows: stockRows },
    { name: `Mutasi ${dmyLabel}`, rows: mutationRows },
  ];
}
