const MS_PER_DAY = 86400000;

export function getEffectiveReorderPoint(product) {
  const raw =
    product?.reorderPoint !== undefined && product?.reorderPoint !== null && product?.reorderPoint !== ""
      ? product.reorderPoint
      : product?.minStock !== undefined && product?.minStock !== null && product?.minStock !== ""
        ? product.minStock
        : 1000;
  const num = Number(raw);
  return Number.isFinite(num) ? Math.max(0, num) : 1000;
}

export function computeReorderPoint({
  avgDailyOut = 0,
  leadTimeDays = 0,
  safetyStock = 0,
  fallbackMinStock = 1000,
} = {}) {
  const avg = Number(avgDailyOut) || 0;
  const lt = Number(leadTimeDays) || 0;
  const safety = Math.max(0, Number(safetyStock) || 0);
  const fb = Number.isFinite(Number(fallbackMinStock)) ? Math.max(0, Number(fallbackMinStock)) : 1000;
  if (avg > 0 && lt > 0) {
    return Math.max(0, Math.round(avg * lt + safety));
  }
  return fb;
}

function getLogTimestampMs(log) {
  const raw = log?.timestamp || log?.createdAt || log?.tanggal || log?.date || "";
  if (!raw) return null;
  const ms = new Date(raw).getTime();
  return Number.isFinite(ms) ? ms : null;
}

function getOutgoingQtyFromLog(log) {
  if (!log || typeof log !== "object") return 0;
  const action = String(log.action || log.movementType || log.type || "").toUpperCase();
  const qc = log.qtyChange ?? log.quantityChange ?? log.delta;
  if (qc !== undefined && qc !== null && !Number.isNaN(Number(qc))) {
    const n = Number(qc);
    if (n < 0) return Math.abs(n);
  }
  if (
    action === "OUT" ||
    action === "KELUAR" ||
    action === "SCRAP" ||
    action === "SCRAP_REJECT" ||
    action === "STOCK_OUT" ||
    action === "SURAT_JALAN" ||
    action === "PRODUCTION_OUT"
  ) {
    const qty = Number(log.qty ?? log.quantity ?? log.jumlah ?? 0);
    return Number.isFinite(qty) ? Math.abs(qty) : 0;
  }
  return 0;
}

export function classifyAbcInventory(products = [], logs = [], nowMs = Date.now()) {
  const cutoffMs = nowMs - 30 * MS_PER_DAY;
  const outByKey = new Map();

  for (const log of Array.isArray(logs) ? logs : []) {
    const outQty = getOutgoingQtyFromLog(log);
    if (outQty <= 0) continue;
    const ms = getLogTimestampMs(log);
    if (ms !== null && (ms < cutoffMs || ms > nowMs + MS_PER_DAY)) continue;
    const keys = [log.productId, log.sku, log.kodeBarang]
      .filter(Boolean)
      .map((k) => String(k).trim().toLowerCase());
    for (const k of keys) {
      outByKey.set(k, (outByKey.get(k) || 0) + outQty);
      break;
    }
  }

  const scored = (Array.isArray(products) ? products : []).map((p) => {
    const idKey = p?.id ? String(p.id).trim().toLowerCase() : "";
    const skuKey = (p?.sku || p?.kodeBarang) ? String(p.sku || p.kodeBarang).trim().toLowerCase() : "";
    const out30 = (idKey ? outByKey.get(idKey) : 0) || (skuKey ? outByKey.get(skuKey) : 0) || 0;
    const unitVal = Math.max(1, Number(p?.costPrice ?? p?.hpp ?? p?.price ?? 1) || 1);
    const stockVal = Math.max(0, Number(p?.stock ?? p?.stockQty ?? 0) || 0);
    const score = out30 > 0 ? out30 * unitVal : stockVal * unitVal * 0.001;
    const avgDailyOut = out30 > 0 ? out30 / 30 : 0;
    return { p, out30, avgDailyOut, score };
  });

  scored.sort((a, b) => b.score - a.score);
  const totalScore = scored.reduce((s, x) => s + x.score, 0);

  const result = {};
  let running = 0;

  scored.forEach((item, idx) => {
    const { p, avgDailyOut, score } = item;
    running += score;
    const cumShare = totalScore > 0 ? running / totalScore : 1;

    let abcClass = "C";
    if (totalScore > 0 && score > 0) {
      if (idx === 0 || cumShare <= 0.8) {
        abcClass = "A";
      } else if (cumShare <= 0.95) {
        abcClass = "B";
      }
    }

    const cycleDays = abcClass === "A" ? 7 : abcClass === "B" ? 14 : 30;
    let daysSinceOpname = null;
    if (p?.lastOpnameAt) {
      const opMs = new Date(p.lastOpnameAt).getTime();
      if (Number.isFinite(opMs)) {
        daysSinceOpname = Math.max(0, Math.floor((nowMs - opMs) / MS_PER_DAY));
      }
    }
    const isDue = daysSinceOpname === null || daysSinceOpname >= cycleDays;

    const pid = String(p?.id || p?.sku || p?.kodeBarang || idx);
    result[pid] = {
      abcClass,
      cycleDays,
      daysSinceOpname,
      isDue,
      avgDailyOut: Number(avgDailyOut.toFixed(2)),
    };
  });

  return result;
}

export function extractBatchIdFromScan(rawInput) {
  const s = String(rawInput ?? "").trim();
  if (!s) return "";
  if (s.startsWith("{")) {
    try {
      const parsed = JSON.parse(s);
      if (parsed && typeof parsed === "object" && parsed.batch) {
        return String(parsed.batch).trim();
      }
    } catch {
      // Fallback to raw trimmed string
    }
  }
  return s;
}
