const BULAN_MAP = {
  januari: 1, jan: 1,
  februari: 2, feb: 2,
  maret: 3, mar: 3,
  april: 4, apr: 4,
  mei: 5, may: 5,
  juni: 6, jun: 6,
  juli: 7, jul: 7,
  agustus: 8, agu: 8, agt: 8, aug: 8,
  september: 9, sep: 9, sept: 9,
  oktober: 10, okt: 10, oct: 10,
  november: 11, nov: 11,
  desember: 12, des: 12, dec: 12,
};

function norm(s) {
  return String(s || "").trim().toUpperCase();
}

function getSku(p) {
  return norm(p?.sku || p?.kodeBarang || p?.id);
}

function getName(p) {
  return norm(p?.name || p?.nama || "");
}

function parseDateHeading(line, fallbackYear = new Date().getFullYear(), defaultDate = "") {
  const clean = String(line || "").replace(/[*_`~]/g, "").trim();
  const iso = clean.match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (iso) return `${iso[1]}-${iso[2]}-${iso[3]}`;

  const dmy = clean.match(/^(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?$/);
  if (dmy) {
    const yr = dmy[3] ? (dmy[3].length === 2 ? `20${dmy[3]}` : dmy[3]) : String(fallbackYear);
    return `${yr}-${String(Number(dmy[2])).padStart(2, "0")}-${String(Number(dmy[1])).padStart(2, "0")}`;
  }

  const ind = clean.match(/^(\d{1,2})\s+([A-Za-z]+)(?:\s+(\d{4}))?$/);
  if (ind) {
    const m = BULAN_MAP[ind[2].toLowerCase()];
    if (m) {
      const yr = ind[3] || String(fallbackYear);
      return `${yr}-${String(m).padStart(2, "0")}-${String(Number(ind[1])).padStart(2, "0")}`;
    }
  }
  return defaultDate;
}

function parseQtyToken(rawQty) {
  const txt = String(rawQty || "").trim().toLowerCase();
  const m = txt.match(/([\d.,]+)\s*(pcs|pc|dus|ctn|karton)?/i);
  if (!m) return { qty: 0, isCtn: false };
  const num = Number(m[1].replace(/\./g, "").replace(/,/g, "")) || 0;
  const isCtn = /dus|ctn|karton/i.test(m[2] || "");
  return { qty: Math.round(num), isCtn };
}

function detectCupSizeToken(text) {
  const up = norm(text);
  const slashMatch = up.match(/\b(\d{1,2})\s*\/\s*(\d{1,2})\s*OZ\b/);
  if (slashMatch) {
    return [slashMatch[1], slashMatch[2]];
  }
  const single = up.match(/\b(\d{1,2})\s*OZ\b/);
  if (single) return [single[1]];
  return [];
}

/**
 * Kamus baku pencocokan SKU PT IndoPack Lestari:
 * - PP tanpa kata INJECT -> CUP-PP-ASB-...
 * - PET -> CUP-PET-...
 * - Tanpa kata OVAL -> FLAT; dengan kata OVAL -> OVAL
 * - SIPPY LID 93 -> LID-SIPPY-LID-93; SIPPY LID tanpa 93 -> LID-SIPPY-LID-92-5
 */
export function matchDispatchItemToProduct(rawItemText, products = []) {
  const up = norm(rawItemText);
  if (!up || !Array.isArray(products) || products.length === 0) return null;

  // 1. Cek jika teks sudah berupa SKU exact
  const exact = products.find((p) => getSku(p) === up);
  if (exact) return exact;

  // 2. Deteksi jenis tutup / lid
  if (/\b(LID|TUTUP|SIPPY|DOME|FLAT LID|TOPPO|SAMBUNG|FLIP)\b/.test(up)) {
    if (up.includes("SIPPY")) {
      const target93 = up.includes("93");
      const exactLid = products.find((p) => {
        const sku = getSku(p);
        if (!sku.includes("SIPPY")) return false;
        return target93 ? sku.includes("93") : sku.includes("92-5") || sku.includes("92,5");
      });
      if (exactLid) return exactLid;
    }
    if (up.includes("PETBOWL") || up.includes("PET BOWL") || up.includes("117")) {
      const bowlLid = products.find((p) => getSku(p) === "LID-CAP-PETBOWL");
      if (bowlLid) return bowlLid;
    }
    if (up.includes("DOME")) {
      const dome = products.find((p) => getSku(p).includes("DOME-LID-92-5"));
      if (dome) return dome;
    }
    if (up.includes("FLAT")) {
      const flatLid = products.find((p) => getSku(p) === "LID-FLAT-LID-92-5" || getSku(p).includes("FLAT-LID-92-5"));
      if (flatLid) return flatLid;
    }
    if (up.includes("TOPPO")) {
      const toppo = products.find((p) => getSku(p).includes("TOPPO"));
      if (toppo) return toppo;
    }
  }

  // 3. Deteksi Cup
  const isInject = up.includes("INJECT");
  const isPP = /\bPP\b/.test(up);
  const isPET = /\bPET\b/.test(up);
  const isPaper = up.includes("PAPER");
  const isBowl = up.includes("BOWL");
  const isOval = up.includes("OVAL");
  const isShoufle = up.includes("SHOUFLE");
  const shapeWanted = isOval ? "OVAL" : isShoufle ? "SHOUFLE" : "FLAT";
  const sizes = detectCupSizeToken(up);

  let best = null;
  let bestScore = -1;

  for (const p of products) {
    const sku = getSku(p);
    const name = getName(p);
    const hay = `${sku} ${name}`;
    if (sku.startsWith("LID-") && !isBowl) continue;

    let score = 0;
    // Filter keras aturan IndoPack: tulisan PP -> ASB (bukan Inject)
    if (isPP && !isInject) {
      if (sku.includes("INJECT")) continue;
      if (sku.includes("CUP-PP-ASB")) score += 40;
      else if (sku.includes("CUP-PP")) score += 20;
      else continue;
    } else if (isPP && isInject) {
      if (!sku.includes("INJECT")) continue;
      score += 40;
    } else if (isPET) {
      if (!sku.includes("CUP-PET")) continue;
      score += 35;
      if (isBowl && hay.includes("BOWL")) score += 30;
      if (!isBowl && hay.includes("BOWL")) continue;
    } else if (isPaper) {
      if (!sku.includes("CUP-PAPER")) continue;
      score += 35;
    }

    // Bentuk (Oval vs Flat)
    if (shapeWanted === "OVAL") {
      if (hay.includes("OVAL")) score += 30;
      else score -= 40;
    } else if (shapeWanted === "FLAT") {
      if (hay.includes("FLAT")) score += 30;
      else if (hay.includes("OVAL") || hay.includes("SHOUFLE")) score -= 40;
    } else if (shapeWanted === "SHOUFLE") {
      if (hay.includes("SHOUFLE")) score += 30;
    }

    // Ukuran oz: cocok ukuran pertama atau alternatif (mis. 12/14 oz -> cocok 12 oz atau 14 oz)
    if (sizes.length > 0) {
      const sizeHitIdx = sizes.findIndex((sz) => new RegExp(`\\b${sz}[\\s-]*OZ\\b`).test(hay));
      if (sizeHitIdx === 0) score += 25;
      else if (sizeHitIdx > 0) score += 18;
      else score -= 50;
    }

    // Prioritaskan varian utama (tanpa akhiran -2 bila stok utama tersedia) dan stok > 0 sebagai tie-breaker
    const stock = Number(p?.stock ?? p?.stockQty ?? 0);
    if (!/-2$/.test(sku)) score += 3;
    if (stock > 0) score += 2;

    if (score > bestScore && score > 0) {
      bestScore = score;
      best = p;
    }
  }

  return best;
}

export function getRecommendedLidForCup(cupProd, products = []) {
  if (!cupProd || !Array.isArray(products)) return null;
  const hay = `${getSku(cupProd)} ${getName(cupProd)}`;
  if (!hay.includes("CUP-")) return null;

  let targetSku = "";
  let diameterLabel = "";
  if (hay.includes("PET-BOWL") || hay.includes("PET BOWL")) {
    targetSku = "LID-CAP-PETBOWL";
    diameterLabel = "117mm";
  } else if (hay.includes("CUP-PET")) {
    targetSku = "LID-SIPPY-LID-92-5";
    diameterLabel = "92,5mm";
  } else if (hay.includes("CUP-PP-ASB")) {
    targetSku = "LID-SIPPY-LID-93";
    diameterLabel = "93mm";
  } else if (hay.includes("CUP-PAPER") && /\b8[\s-]*OZ\b/.test(hay)) {
    targetSku = "LID-CAP-PAPER-WHITE-80MM";
    diameterLabel = "80mm";
  }
  if (!targetSku) return null;
  const prod = products.find((p) => getSku(p) === targetSku) || null;
  return prod ? { prod, diameterLabel } : null;
}

export function checkCupLidDiameterMismatch(cupProd, lidProd) {
  if (!cupProd || !lidProd) return null;
  const cupHay = `${getSku(cupProd)} ${getName(cupProd)}`;
  const lidSku = getSku(lidProd);
  if (!cupHay.includes("CUP-") || !lidSku.startsWith("LID-")) return null;

  if (cupHay.includes("CUP-PET") && !cupHay.includes("BOWL") && lidSku.includes("93")) {
    return "Cek diameter tutup: Cup PET standar pakai 92,5mm (bukan 93mm)";
  }
  if (cupHay.includes("CUP-PP-ASB") && (lidSku.includes("92-5") || lidSku.includes("92,5"))) {
    return "Cek diameter tutup: Cup PP ASB standar pakai 93mm (bukan 92,5mm)";
  }
  if (cupHay.includes("BOWL") && !lidSku.includes("BOWL")) {
    return "Cek diameter tutup: Bowl membutuhkan Lid Bowl";
  }
  return null;
}

export function parseWaDispatchText(rawText, products = [], defaultDate = new Date().toISOString().slice(0, 10)) {
  const lines = String(rawText || "").split(/\r?\n/);
  const rows = [];
  let activeDate = defaultDate;
  const fallbackYear = Number(String(defaultDate).slice(0, 4)) || new Date().getFullYear();

  for (const rawLine of lines) {
    const trimmed = rawLine.trim();
    if (!trimmed) continue;

    // Deteksi baris header tanggal, misalnya "*25 November*"
    const maybeDate = parseDateHeading(trimmed, fallbackYear, "");
    if (maybeDate && !trimmed.includes("-") && !/\bpcs\b/i.test(trimmed)) {
      activeDate = maybeDate;
      continue;
    }

    const lineBody = trimmed.replace(/^[-•*]\s*/, "").trim();
    if (!lineBody) continue;

    // Format umum: "Customer - Item (+ Lid) - Qty pcs" atau "Customer Item - Qty"
    const dashParts = lineBody.split(/\s+-\s+|\s*-\s+(?=\d)/).map((x) => x.trim()).filter(Boolean);
    let customer = "";
    let itemsExpr = "";
    let qtyRaw = "";

    if (dashParts.length >= 3) {
      customer = dashParts[0];
      qtyRaw = dashParts[dashParts.length - 1];
      itemsExpr = dashParts.slice(1, -1).join(" - ");
    } else if (dashParts.length === 2) {
      // Misal: "Home Yogya PET 12/14 oz + Sippy Lid - 5000 pcs"
      const left = dashParts[0];
      qtyRaw = dashParts[1];
      const specIdx = left.search(/\b(PET|PP|PAPER|CUP|LID)\b/i);
      if (specIdx > 0) {
        customer = left.slice(0, specIdx).trim();
        itemsExpr = left.slice(specIdx).trim();
      } else {
        customer = left;
        itemsExpr = left;
      }
    } else {
      continue;
    }

    const { qty, isCtn } = parseQtyToken(qtyRaw);
    if (qty <= 0) continue;

    const itemTokens = itemsExpr.split(/\s*\+\s*/).map((x) => x.trim()).filter(Boolean);
    for (const token of itemTokens) {
      const matchedProd = matchDispatchItemToProduct(token, products);
      const qtyPcs = isCtn ? qty * Number(matchedProd?.isiPerDus || 500) : qty;
      rows.push({
        id: `OUT-${rows.length + 1}-${Date.now()}`,
        tanggal: activeDate || defaultDate,
        customer: customer || "Pelanggan",
        rawSpec: token,
        productId: matchedProd?.id || "",
        sku: matchedProd?.sku || matchedProd?.kodeBarang || "",
        qty: qtyPcs,
      });
    }
  }

  return rows;
}
