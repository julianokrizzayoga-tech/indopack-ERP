const MONTH_MAP = {
  jan: 1, januari: 1, january: 1,
  feb: 2, februari: 2, february: 2,
  mar: 3, maret: 3, march: 3,
  apr: 4, april: 4,
  mei: 5, may: 5,
  jun: 6, juni: 6, june: 6,
  jul: 7, juli: 7, july: 7,
  agu: 8, agustus: 8, aug: 8, august: 8,
  sep: 9, sept: 9, september: 9,
  okt: 10, oktober: 10, oct: 10, october: 10,
  nov: 11, november: 11,
  des: 12, desember: 12, dec: 12, december: 12,
};

function pad2(n) {
  return String(n).padStart(2, "0");
}

/**
 * Konversi tanggal Excel (serial number seperti 46300, "19/10.2026", "DD/MM/YYYY", "YYYY-MM-DD") ke YYYY-MM-DD.
 */
export function excelDateToIso(val) {
  if (val === null || val === undefined || val === "") return "";
  if (val instanceof Date && !Number.isNaN(val.getTime())) {
    return val.toISOString().slice(0, 10);
  }
  if (typeof val === "number" && Number.isFinite(val)) {
    if (val > 20000 && val < 90000) {
      const ms = Date.UTC(1899, 11, 30) + Math.round(val) * 86400000;
      return new Date(ms).toISOString().slice(0, 10);
    }
    return "";
  }
  const s = String(val).trim();
  if (!s) return "";
  if (/^\d{5}(\.\d+)?$/.test(s)) {
    const num = Number(s);
    if (num > 20000 && num < 90000) {
      const ms = Date.UTC(1899, 11, 30) + Math.round(num) * 86400000;
      return new Date(ms).toISOString().slice(0, 10);
    }
  }
  const isoMatch = s.match(/^(\d{4})[-/](\d{1,2})[-/](\d{1,2})/);
  if (isoMatch) {
    const [, y, m, d] = isoMatch;
    return `${y}-${pad2(m)}-${pad2(d)}`;
  }
  const dmyMatch = s.match(/^(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})$/);
  if (dmyMatch) {
    const day = Number(dmyMatch[1]);
    const month = Number(dmyMatch[2]);
    let year = Number(dmyMatch[3]);
    if (year < 100) year += 2000;
    if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
      return `${year}-${pad2(month)}-${pad2(day)}`;
    }
  }
  const textMonth = s.match(/^(\d{1,2})\s+([A-Za-z]+)\s+(\d{4})$/);
  if (textMonth) {
    const day = Number(textMonth[1]);
    const m = MONTH_MAP[textMonth[2].toLowerCase()];
    const year = Number(textMonth[3]);
    if (m && day >= 1 && day <= 31) {
      return `${year}-${pad2(m)}-${pad2(day)}`;
    }
  }
  return "";
}

/**
 * Parsing angka format Indonesia & internasional ("Rp 1,184,000", "1.500.000", "30554671.99").
 */
export function parseNumberId(val) {
  if (typeof val === "number") return Number.isFinite(val) ? val : 0;
  const raw = String(val ?? "").trim();
  if (!raw || raw === "-" || raw === "--") return 0;
  const cleaned = raw.replace(/rp/gi, "").replace(/\s+/g, "").replace(/[^0-9.,-]/g, "");
  if (!cleaned || cleaned === "-") return 0;
  if (/^-?\d{1,3}(,\d{3})+(\.\d+)?$/.test(cleaned)) {
    return Number(cleaned.replace(/,/g, "")) || 0;
  }
  if (/^-?\d{1,3}(\.\d{3})+(,\d+)?$/.test(cleaned)) {
    return Number(cleaned.replace(/\./g, "").replace(",", ".")) || 0;
  }
  if (cleaned.includes(",") && !cleaned.includes(".")) {
    const parts = cleaned.split(",");
    if (parts[parts.length - 1].length === 3) {
      return Number(cleaned.replace(/,/g, "")) || 0;
    }
    return Number(cleaned.replace(",", ".")) || 0;
  }
  return Number(cleaned.replace(/,/g, "")) || 0;
}

function normHeader(v) {
  return String(v ?? "").trim().toLowerCase().replace(/\s+/g, " ");
}

function findColIdx(headerCells, patterns) {
  for (const pat of patterns) {
    const idx = headerCells.findIndex((h) => h && pat(h));
    if (idx !== -1) return idx;
  }
  return -1;
}

function slugToken(str) {
  return String(str || "")
    .toUpperCase()
    .replace(/[^A-Z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
}

function toMatrix(XLSX, sheet) {
  return XLSX.utils.sheet_to_json(sheet, { header: 1, defval: "" });
}

/**
 * Mem-parse workbook Excel Stok IndoPack (sheet "STOCK HARIAN ", "DASHBOARD STOK CUP", atau tabel stok standar).
 */
export function parseStockWorkbook(XLSX, workbook) {
  if (!workbook?.SheetNames?.length) {
    return { sheetName: "", items: [], totalPcs: 0, totalValue: 0 };
  }

  const orderedNames = [...workbook.SheetNames].sort((a, b) => {
    const score = (name) => {
      const n = name.trim().toLowerCase();
      if (n === "stock harian" || n.startsWith("stock harian")) return 0;
      if (n.includes("dashboard stok")) return 1;
      if (n.includes("stok") || n.includes("stock")) return 2;
      return 3;
    };
    return score(a) - score(b);
  });

  let chosenName = "";
  let rows = [];
  let headerRowIdx = -1;
  let cols = null;

  for (const name of orderedNames) {
    const matrix = toMatrix(XLSX, workbook.Sheets[name]);
    for (let r = 0; r < Math.min(25, matrix.length); r++) {
      const hdr = (matrix[r] || []).map(normHeader);
      const itemCol = findColIdx(hdr, [
        (h) => h === "item" || h === "nama barang" || h === "namabarang",
        (h) => h.includes("nama") || h.includes("produk"),
      ]);
      const catOrCodeCol = findColIdx(hdr, [
        (h) => h === "kategori" || h === "category",
        (h) => h === "kode" || h === "kode barang" || h === "sku",
      ]);
      const stockCol = findColIdx(hdr, [
        (h) => h.includes("sisa stock") || h.includes("sisa stok"),
        (h) => h.includes("stock awal") || h.includes("stok awal") || h === "stok" || h === "stock" || h === "qty" || h === "quantity",
        (h) => h.includes("isi per dus"),
      ]);
      if (itemCol !== -1 && (catOrCodeCol !== -1 || stockCol !== -1)) {
        chosenName = name;
        rows = matrix;
        headerRowIdx = r;
        cols = {
          no: findColIdx(hdr, [(h) => h === "no" || h === "nomor"]),
          category: findColIdx(hdr, [(h) => h === "kategori" || h === "category" || h.includes("material")]),
          kode: findColIdx(hdr, [(h) => h === "kode" || h === "kode barang" || h === "sku" || h === "code"]),
          item: itemCol,
          dus: findColIdx(hdr, [(h) => h.includes("jumlah dus") || h === "dus"]),
          isi: findColIdx(hdr, [(h) => h.includes("isi per dus") || h.includes("isi/dus")]),
          minStock: findColIdx(hdr, [(h) => h.includes("minimum") || h.includes("min stock") || h.includes("min stok")]),
          sisaStock: findColIdx(hdr, [(h) => h.includes("sisa stock") || h.includes("sisa stok") || h.includes("stock terkini")]),
          stockAwal: findColIdx(hdr, [(h) => h.includes("stock awal") || h.includes("stok awal") || h === "stok" || h === "stock" || h === "qty" || h === "quantity"]),
          hargaPcs: findColIdx(hdr, [(h) => h.includes("harga per pcs") || h.includes("harga/pcs") || h.includes("hpp") || h.includes("harga beli") || h === "harga" || h === "price"]),
        };
        break;
      }
    }
    if (cols) break;
  }

  if (!cols) {
    return { sheetName: "", items: [], totalPcs: 0, totalValue: 0 };
  }

  const seenSkus = new Map();
  const items = [];

  for (let r = headerRowIdx + 1; r < rows.length; r++) {
    const row = rows[r] || [];
    const itemRaw = String(row[cols.item] ?? "").trim();
    if (!itemRaw) continue;
    if (/^(total|grand total|subtotal|item|sekarang|qty)$/i.test(itemRaw)) continue;

    const categoryRaw = cols.category !== -1 ? String(row[cols.category] ?? "").trim() : "CUP PP";
    const kodeRaw = cols.kode !== -1 ? String(row[cols.kode] ?? "").trim() : "";
    const noRaw = cols.no !== -1 ? String(row[cols.no] ?? "").trim() : "";

    // Lewati baris sub-header seperti "PER TGL 05 (pcs)"
    if (/per tgl/i.test(itemRaw) || (!categoryRaw && !kodeRaw && !noRaw && parseNumberId(row[cols.stockAwal]) <= 0 && parseNumberId(row[cols.hargaPcs]) <= 0)) {
      continue;
    }

    const dusVal = cols.dus !== -1 ? parseNumberId(row[cols.dus]) : 0;
    const isiValRaw = cols.isi !== -1 ? parseNumberId(row[cols.isi]) : 1000;
    const isiPerDus = isiValRaw > 0 ? Math.round(isiValRaw) : 1000;

    const hasSisaCell = cols.sisaStock !== -1 && String(row[cols.sisaStock] ?? "").trim() !== "";
    const hasAwalCell = cols.stockAwal !== -1 && String(row[cols.stockAwal] ?? "").trim() !== "";
    let stockPcs = 0;
    if (hasSisaCell) {
      stockPcs = Math.max(0, Math.round(parseNumberId(row[cols.sisaStock])));
    } else if (hasAwalCell) {
      stockPcs = Math.max(0, Math.round(parseNumberId(row[cols.stockAwal])));
    } else if (dusVal > 0) {
      stockPcs = Math.round(dusVal * isiPerDus);
    }

    const minStockRaw = cols.minStock !== -1 ? parseNumberId(row[cols.minStock]) : 1000;
    const minStock = minStockRaw > 0 ? Math.round(minStockRaw) : 1000;
    const costPrice = cols.hargaPcs !== -1 ? Math.max(0, Math.round(parseNumberId(row[cols.hargaPcs]))) : 0;
    const price = costPrice > 0 ? Math.round(costPrice * 1.35) : 0;

    const cleanKode = kodeRaw && kodeRaw !== "-" ? kodeRaw : "";
    const baseSku = [slugToken(categoryRaw || "CUP"), slugToken(cleanKode), slugToken(itemRaw)]
      .filter(Boolean)
      .join("-");
    const dupCount = (seenSkus.get(baseSku) || 0) + 1;
    seenSkus.set(baseSku, dupCount);
    const sku = dupCount > 1 ? `${baseSku}-${dupCount}` : baseSku;

    const sizeMatch = itemRaw.match(/(\d+(?:[.,]\d+)?\s*(?:oz|ml|mm))/i);
    const displayName = cleanKode
      ? `${categoryRaw} ${cleanKode} - ${itemRaw}`.replace(/\s+/g, " ").trim()
      : `${categoryRaw} - ${itemRaw}`.replace(/\s+/g, " ").trim();
    const isLid = /tutup|\blid\b|\bcap\b/i.test(`${categoryRaw} ${itemRaw}`);

    items.push({
      sku,
      kode: kodeRaw || "-",
      category: categoryRaw || "CUP PP",
      name: displayName,
      size: sizeMatch ? sizeMatch[1] : "-",
      itemType: isLid ? "lid" : "body",
      jumlahDus: Math.max(0, Math.round(dusVal)),
      isiPerDus,
      minStock,
      stock: stockPcs,
      costPrice,
      price,
      nilaiStok: stockPcs * costPrice,
    });
  }

  return {
    sheetName: chosenName,
    items,
    totalPcs: items.reduce((s, x) => s + x.stock, 0),
    totalValue: items.reduce((s, x) => s + x.nilaiStok, 0),
  };
}

/**
 * Mem-parse workbook Pembukuan Cashflow (seperti sheet CASHFLOW / MAY) atau Rekening Koran Bank (.xlsx / .csv).
 * Mengembalikan baris siap kirim ke `/api/transactions/preview-mutasi` (`debet` = MASUK, `kredit` = KELUAR).
 */
export function parseCashflowOrMutasiWorkbook(XLSX, workbook) {
  if (!workbook?.SheetNames?.length) {
    return { sheetName: "", mode: "UNKNOWN", rows: [], totalMasuk: 0, totalKeluar: 0 };
  }

  const orderedNames = [...workbook.SheetNames].sort((a, b) => {
    const score = (name) => {
      const n = name.trim().toLowerCase();
      if (n === "cashflow" || n.includes("cash flow")) return 0;
      if (n.includes("mutasi") || n.includes("rekening")) return 1;
      if (MONTH_MAP[n.replace(/[^a-z]/g, "")]) return 2;
      if (!n.includes("dashboard") && !n.includes("summary")) return 3;
      return 4;
    };
    return score(a) - score(b);
  });

  let chosenName = "";
  let matrix = [];
  let headerRowIdx = -1;
  let cols = null;

  for (const name of orderedNames) {
    const m = toMatrix(XLSX, workbook.Sheets[name]);
    for (let r = 0; r < Math.min(25, m.length); r++) {
      const hdr = (m[r] || []).map(normHeader);
      const tglCol = findColIdx(hdr, [(h) => h === "tanggal" || h === "tgl" || h === "date" || h.includes("tanggal")]);
      const ketCol = findColIdx(hdr, [
        (h) => h === "keterangan" || h === "item" || h === "uraian",
        (h) => h.includes("ket") || h.includes("desc") || h.includes("berita") || h.includes("uraian"),
      ]);
      const debCol = findColIdx(hdr, [(h) => h.startsWith("debet") || h.startsWith("debit") || h === "db"]);
      const kredCol = findColIdx(hdr, [(h) => h.startsWith("kredit") || h.startsWith("credit") || h === "cr"]);
      const masukCol = findColIdx(hdr, [(h) => h === "masuk" || h.includes("uang masuk")]);
      const keluarCol = findColIdx(hdr, [(h) => h === "keluar" || h.includes("uang keluar")]);

      if (ketCol !== -1 && (debCol !== -1 || kredCol !== -1 || masukCol !== -1 || keluarCol !== -1)) {
        chosenName = name;
        matrix = m;
        headerRowIdx = r;
        cols = {
          tgl: tglCol,
          kat: findColIdx(hdr, [(h) => h === "kategori" || h === "category"]),
          ket: ketCol,
          deb: debCol,
          kred: kredCol,
          masuk: masukCol,
          keluar: keluarCol,
          saldo: findColIdx(hdr, [(h) => h === "saldo" || h === "total" || h === "balance"]),
          rek: findColIdx(hdr, [(h) => h.includes("rekening") || h === "bank" || h === "akun"]),
        };
        break;
      }
    }
    if (cols) break;
  }

  if (!cols) {
    return { sheetName: "", mode: "UNKNOWN", rows: [], totalMasuk: 0, totalKeluar: 0 };
  }

  // Deteksi konvensi kolom Debet/Kredit dari bukti matematis kolom Saldo
  let bukuKasVotes = 0;
  let bankVotes = 0;
  if (cols.saldo !== -1 && cols.deb !== -1 && cols.kred !== -1) {
    let prevSaldo = null;
    for (let r = headerRowIdx + 1; r < Math.min(matrix.length, headerRowIdx + 40); r++) {
      const row = matrix[r] || [];
      const sal = parseNumberId(row[cols.saldo]);
      const deb = parseNumberId(row[cols.deb]);
      const kred = parseNumberId(row[cols.kred]);
      const hasSal = String(row[cols.saldo] ?? "").trim() !== "";
      if (!hasSal) continue;
      if (prevSaldo !== null && (deb > 0 || kred > 0)) {
        if (Math.abs((prevSaldo + deb - kred) - sal) <= 1) bukuKasVotes++;
        if (Math.abs((prevSaldo + kred - deb) - sal) <= 1) bankVotes++;
      }
      prevSaldo = sal;
    }
  }

  const sheetLower = chosenName.trim().toLowerCase();
  const isBukuKas =
    bukuKasVotes > bankVotes ||
    (bukuKasVotes === bankVotes &&
      (cols.kat !== -1 ||
        sheetLower.includes("cashflow") ||
        sheetLower.includes("cash flow") ||
        Boolean(MONTH_MAP[sheetLower.replace(/[^a-z]/g, "")])));

  const BANK_ADMIN_FEE_RE =
    /biaya\s*adm|adm\s*bulanan|biaya\s*transfer|bi-?fast|rtgs|skn|pajak\s*bunga|bunga\s*bank|\bfee\b|\badmin\b/i;

  const rows = [];
  let lastValidDate = "";
  for (let r = headerRowIdx + 1; r < matrix.length; r++) {
    const row = matrix[r] || [];
    const tglRaw = cols.tgl !== -1 ? row[cols.tgl] : "";
    const isoDate = excelDateToIso(tglRaw);
    if (isoDate) lastValidDate = isoDate;
    const katRaw = cols.kat !== -1 ? String(row[cols.kat] ?? "").trim().replace(/\s+/g, " ") : "";
    const ketRaw = String(row[cols.ket] ?? "").trim().replace(/\s+/g, " ");
    const tglStr = String(tglRaw ?? "").trim();

    // Hentikan pembacaan begitu menyentuh baris TOTAL penutup tabel buku kas / seksi NOTE di bagian bawah
    if (!isoDate && !katRaw && /^(total|grand total|jumlah total)\s*$/i.test(ketRaw)) {
      break;
    }
    if (!isoDate && /^note\s*:?$/i.test(tglStr)) {
      break;
    }

    if (!ketRaw && !katRaw) continue;

    const isSummaryRow =
      /^(total|grand total|sisa dana|deviden owner|margin bersih|saving bulan|total saving|total pemakaian|subtotal)$/i.test(
        ketRaw
      );
    if (isSummaryRow) continue;

    const isBankAdminFee = BANK_ADMIN_FEE_RE.test(`${katRaw} ${ketRaw}`);

    // Hitung nominal dulu agar baris biaya admin bank tanpa tanggal (mewarisi tanggal baris atasnya) TIDAK PERNAH terlewat
    let masuk = 0;
    let keluar = 0;
    if (cols.masuk !== -1 || cols.keluar !== -1) {
      masuk = cols.masuk !== -1 ? parseNumberId(row[cols.masuk]) : 0;
      keluar = cols.keluar !== -1 ? parseNumberId(row[cols.keluar]) : 0;
    } else {
      const deb = cols.deb !== -1 ? parseNumberId(row[cols.deb]) : 0;
      const kred = cols.kred !== -1 ? parseNumberId(row[cols.kred]) : 0;
      if (isBukuKas) {
        masuk = deb;
        keluar = kred;
      } else {
        masuk = kred;
        keluar = deb;
      }
    }

    if (masuk <= 0 && keluar <= 0) continue;

    // Jika tidak bertanggal: izinkan baris biaya admin bank / baris transaksi valid yang mewarisi lastValidDate
    const effectiveDate = isoDate || (isBankAdminFee && lastValidDate ? lastValidDate : "");
    if (cols.tgl !== -1 && !effectiveDate) continue;

    // Auto-petakan biaya admin bank ke kategori BIAYA ADMIN BANK bila kategori kosong atau generik ("ADMIN"/"BIAYA")
    const normalizedKat =
      isBankAdminFee && (!katRaw || /^(admin|biaya|bank|lain-lain|operasional)$/i.test(katRaw))
        ? "BIAYA ADMIN BANK"
        : katRaw;

    const rek = cols.rek !== -1 ? String(row[cols.rek] ?? "").trim() : "";
    rows.push({
      tanggal: effectiveDate || new Date().toISOString().slice(0, 10),
      kategori: normalizedKat,
      keterangan: ketRaw || normalizedKat || "-",
      debet: Math.round(masuk),
      kredit: Math.round(keluar),
      ...(rek ? { rekening: rek } : {}),
    });
  }

  return {
    sheetName: chosenName,
    mode: isBukuKas ? "BUKU_KAS" : "REKENING_KORAN",
    rows,
    totalMasuk: rows.reduce((s, x) => s + x.debet, 0),
    totalKeluar: rows.reduce((s, x) => s + x.kredit, 0),
  };
}

/**
 * Menghitung SHA-256 hex fingerprint file Excel (untuk Idempotency / Anti Double-Import).
 */
export async function computeBufferSha256(buffer) {
  const u8 = buffer instanceof Uint8Array ? buffer : new Uint8Array(buffer);
  if (globalThis.crypto?.subtle) {
    const digest = await globalThis.crypto.subtle.digest("SHA-256", u8);
    return Array.from(new Uint8Array(digest))
      .map((b) => b.toString(16).padStart(2, "0"))
      .join("");
  }
  const { createHash } = await import(/* @vite-ignore */ "node:crypto");
  return createHash("sha256").update(u8).digest("hex");
}

function parsePiutangSheet(XLSX, workbook) {
  const sheetName =
    workbook.SheetNames.find((n) => n.trim().toLowerCase() === "piutang") ||
    workbook.SheetNames.find((n) => n.trim().toLowerCase().includes("piutang"));
  if (!sheetName) return { sheetName: "", customers: [], openInvoices: [], allCount: 0, totalSisaPiutang: 0 };

  const matrix = toMatrix(XLSX, workbook.Sheets[sheetName]);
  let headerIdx = -1;
  let cols = null;
  for (let r = 0; r < Math.min(25, matrix.length); r++) {
    const hdr = (matrix[r] || []).map(normHeader);
    const custCol = findColIdx(hdr, [(h) => h === "customer" || h.includes("pelanggan") || h.includes("customer")]);
    const sisaCol = findColIdx(hdr, [(h) => h.includes("sisa piutang") || h === "sisa" || h.includes("sisa tagihan")]);
    if (custCol !== -1 && sisaCol !== -1) {
      headerIdx = r;
      cols = {
        tgl: findColIdx(hdr, [(h) => h === "tanggal" || h === "tgl"]),
        cust: custCol,
        noInv: findColIdx(hdr, [(h) => h.includes("no.invoice") || h.includes("no invoice") || h.includes("invoice")]),
        noPo: findColIdx(hdr, [(h) => h.includes("no po") || h === "po"]),
        total: findColIdx(hdr, [(h) => h.includes("total tagihan") || h === "total"]),
        sudahBayar: findColIdx(hdr, [(h) => h.includes("sudah bayar") || h === "dp"]),
        sisa: sisaCol,
        jatuhTempo: findColIdx(hdr, [(h) => h.includes("jatuh tempo")]),
        status: findColIdx(hdr, [(h) => h === "status"]),
        rekening: findColIdx(hdr, [(h) => h.includes("rekening") || h.includes("atas nama")]),
      };
      break;
    }
  }
  if (!cols) return { sheetName, customers: [], openInvoices: [], allCount: 0, totalSisaPiutang: 0 };

  const custMap = new Map();
  const openInvoices = [];
  let allCount = 0;

  for (let r = headerIdx + 1; r < matrix.length; r++) {
    const row = matrix[r] || [];
    const custName = String(row[cols.cust] ?? "").trim().replace(/\s+/g, " ");
    const noInv = cols.noInv !== -1 ? String(row[cols.noInv] ?? "").trim() : "";
    if (!custName && !noInv) continue;
    if (/^(total|grand total|subtotal)$/i.test(custName) || /^(total|grand total)$/i.test(noInv)) break;

    allCount += 1;
    const custKey = custName.toLowerCase();
    const custId = `CUST-${slugToken(custName) || allCount}`;
    if (custName && !custMap.has(custKey)) {
      custMap.set(custKey, {
        id: custId,
        name: custName,
        namaCustomer: custName,
        businessName: "",
        phone: "",
        address: "",
        terminDefault: "dp",
        batasKredit: 0,
        bolehTanpaDp: false,
      });
    }

    const totalTag = cols.total !== -1 ? Math.round(parseNumberId(row[cols.total])) : 0;
    const sudahBayar = cols.sudahBayar !== -1 ? Math.round(parseNumberId(row[cols.sudahBayar])) : 0;
    const sisa = Math.round(parseNumberId(row[cols.sisa]));
    if (sisa > 0) {
      const invId = noInv ? noInv.replace(/[/\\#?]+/g, "-") : `INV-OPEN-${r + 1}`;
      const invTotal = totalTag || sudahBayar + sisa;
      openInvoices.push({
        id: invId,
        nomorInvoice: noInv || invId,
        tanggal: excelDateToIso(cols.tgl !== -1 ? row[cols.tgl] : "") || new Date().toISOString().slice(0, 10),
        customerId: custId,
        customerName: custName,
        noPo: cols.noPo !== -1 ? String(row[cols.noPo] ?? "").trim() : "",
        items: [
          {
            id: `${invId}-OPEN-AR`,
            sku: "SALDO-AWAL-PIUTANG",
            kode: "SALDO-AWAL-PIUTANG",
            name: `Saldo Awal Piutang${noInv ? ` (${noInv})` : ""}`,
            qty: 1,
            quantity: 1,
            unit: "Paket",
            price: invTotal,
            subtotal: invTotal,
            printSablon: "Polos",
            bypassProduksi: true,
            routingProduksi: "SIAP_KIRIM",
          },
        ],
        totalAmount: invTotal,
        totalAkhir: invTotal,
        downPayment: sudahBayar,
        dpAmount: sudahBayar,
        jumlahBayar: sudahBayar,
        sisaTagihan: sisa,
        remainingAmount: sisa,
        dueDate: cols.jatuhTempo !== -1 ? excelDateToIso(row[cols.jatuhTempo]) : "",
        statusPesanan: "Menunggu Pelunasan",
        status: sudahBayar > 0 ? "partial" : "unpaid",
        namaRekening: cols.rekening !== -1 ? String(row[cols.rekening] ?? "").trim() : "",
        skipStockDeduction: true,
        stockDeducted: true,
        source: "Impor Pembukaan Piutang",
      });
    }
  }

  return {
    sheetName,
    customers: Array.from(custMap.values()),
    openInvoices,
    allCount,
    totalSisaPiutang: openInvoices.reduce((s, x) => s + x.sisaTagihan, 0),
  };
}

function parseHutangSheet(XLSX, workbook) {
  const sheetName =
    workbook.SheetNames.find((n) => n.trim().toLowerCase() === "hutang") ||
    workbook.SheetNames.find((n) => n.trim().toLowerCase().includes("hutang"));
  if (!sheetName) return { sheetName: "", suppliers: [], openHutang: [], allCount: 0, totalSisaHutang: 0 };

  const matrix = toMatrix(XLSX, workbook.Sheets[sheetName]);
  let headerIdx = -1;
  let cols = null;
  for (let r = 0; r < Math.min(25, matrix.length); r++) {
    const hdr = (matrix[r] || []).map(normHeader);
    const supCol = findColIdx(hdr, [(h) => h === "supplier" || h.includes("pemasok") || h.includes("vendor")]);
    const sisaCol = findColIdx(hdr, [(h) => h.includes("sisa hutang") || h === "sisa" || h.includes("sisa utang")]);
    if (supCol !== -1 && sisaCol !== -1) {
      headerIdx = r;
      cols = {
        tgl: findColIdx(hdr, [(h) => h === "tanggal" || h === "tgl"]),
        sup: supCol,
        noInv: findColIdx(hdr, [(h) => h.includes("no.invoice") || h.includes("no invoice") || h.includes("faktur")]),
        total: findColIdx(hdr, [(h) => h.includes("total hutang") || h === "total"]),
        sudahBayar: findColIdx(hdr, [(h) => h.includes("sudah dibayar") || h.includes("dibayar")]),
        sisa: sisaCol,
        jatuhTempo: findColIdx(hdr, [(h) => h.includes("jatuh tempo")]),
        status: findColIdx(hdr, [(h) => h === "status"]),
      };
      break;
    }
  }
  if (!cols) return { sheetName, suppliers: [], openHutang: [], allCount: 0, totalSisaHutang: 0 };

  const supMap = new Map();
  const openHutang = [];
  let allCount = 0;

  for (let r = headerIdx + 1; r < matrix.length; r++) {
    const row = matrix[r] || [];
    const supName = String(row[cols.sup] ?? "").trim().replace(/\s+/g, " ");
    const noInv = cols.noInv !== -1 ? String(row[cols.noInv] ?? "").trim() : "";
    if (!supName && !noInv) continue;
    if (/^(total|grand total|subtotal)$/i.test(supName)) break;

    allCount += 1;
    const supKey = supName.toLowerCase();
    const supId = `SUP-${slugToken(supName) || allCount}`;
    if (supName && !supMap.has(supKey)) {
      supMap.set(supKey, {
        id: supId,
        name: supName,
        nama: supName,
        kategoriPemasok: "Bahan Cup Polos",
        terminDefault: "tempo14",
        terminHari: 14,
      });
    }

    const totalHut = cols.total !== -1 ? Math.round(parseNumberId(row[cols.total])) : 0;
    const sudahBayar = cols.sudahBayar !== -1 ? Math.round(parseNumberId(row[cols.sudahBayar])) : 0;
    const sisa = Math.round(parseNumberId(row[cols.sisa]));
    if (sisa > 0) {
      const debtId = noInv ? `HUT-${noInv.replace(/[/\\#?]+/g, "-")}` : `HUT-OPEN-${r + 1}`;
      openHutang.push({
        id: debtId,
        tipe: "HUTANG",
        pihak: supName,
        pihakId: supId,
        nomorFaktur: noInv || debtId,
        keterangan: `Utang Pembukaan Supplier ${supName} (${noInv || "-"})`,
        total: totalHut || sudahBayar + sisa,
        nominal: sisa,
        sudahBayar,
        sisa,
        sisaHutang: sisa,
        tanggal: excelDateToIso(cols.tgl !== -1 ? row[cols.tgl] : "") || new Date().toISOString().slice(0, 10),
        jatuhTempo: cols.jatuhTempo !== -1 ? String(row[cols.jatuhTempo] ?? "").trim() : "",
        status: "Belum Lunas",
      });
    }
  }

  return {
    sheetName,
    suppliers: Array.from(supMap.values()),
    openHutang,
    allCount,
    totalSisaHutang: openHutang.reduce((s, x) => s + x.sisa, 0),
  };
}

/**
 * Modul 5 — Parser Sheet Schedule / Jadwal Produksi & Note.
 * Membaca Tanggal, Mesin Rotary, Operator, Customer, Item & Qty Target, Jam Mulai-Selesai, Status, & Catatan.
 */
export function parseScheduleSheet(XLSX, workbook) {
  const sheetName =
    workbook.SheetNames.find((n) => /schedule|jadwal/i.test(n.trim())) || "";
  if (!sheetName) return { sheetName: "", rows: [], dateRange: ["", ""] };

  const matrix = toMatrix(XLSX, workbook.Sheets[sheetName]);
  let headerIdx = -1;
  let cols = null;
  for (let r = 0; r < Math.min(20, matrix.length); r++) {
    const hdr = (matrix[r] || []).map(normHeader);
    const tglCol = findColIdx(hdr, [(h) => h === "tanggal" || h === "tgl" || h.includes("tanggal")]);
    const itemOrCustCol = findColIdx(hdr, [
      (h) => h.includes("customer") || h.includes("pelanggan") || h.includes("item") || h.includes("produk") || h.includes("mesin"),
    ]);
    if (tglCol !== -1 && itemOrCustCol !== -1) {
      headerIdx = r;
      cols = {
        tgl: tglCol,
        mesin: findColIdx(hdr, [(h) => h.includes("mesin") || h.includes("rotary")]),
        operator: findColIdx(hdr, [(h) => h.includes("operator") || h.includes("pic") || h.includes("karyawan")]),
        customer: findColIdx(hdr, [(h) => h.includes("customer") || h.includes("pelanggan")]),
        item: findColIdx(hdr, [(h) => h.includes("item") || h.includes("produk") || h.includes("cup") || h.includes("pesanan")]),
        qty: findColIdx(hdr, [(h) => h.includes("qty") || h.includes("target") || h.includes("jumlah")]),
        jamMulai: findColIdx(hdr, [(h) => h.includes("mulai") || h === "start"]),
        jamSelesai: findColIdx(hdr, [(h) => h.includes("selesai") || h === "end"]),
        status: findColIdx(hdr, [(h) => h === "status"]),
        note: findColIdx(hdr, [(h) => h.includes("catatan") || h.includes("note") || h.includes("keterangan")]),
      };
      break;
    }
  }
  if (!cols) return { sheetName, rows: [], dateRange: ["", ""] };

  const rows = [];
  let lastDate = "";
  for (let r = headerIdx + 1; r < matrix.length; r++) {
    const row = matrix[r] || [];
    const iso = excelDateToIso(row[cols.tgl]) || lastDate;
    if (excelDateToIso(row[cols.tgl])) lastDate = iso;
    const customer = cols.customer !== -1 ? String(row[cols.customer] ?? "").trim() : "";
    const item = cols.item !== -1 ? String(row[cols.item] ?? "").trim() : "";
    const qty = cols.qty !== -1 ? Math.round(parseNumberId(row[cols.qty])) : 0;
    if (!iso || (!customer && !item && qty <= 0)) continue;
    rows.push({
      id: `SCH-IMP-${iso.replace(/-/g, "")}-${rows.length + 1}`,
      tanggal: iso,
      mesin: cols.mesin !== -1 ? String(row[cols.mesin] ?? "").trim() || "Mesin 1" : "Mesin 1",
      operator: cols.operator !== -1 ? String(row[cols.operator] ?? "").trim() : "",
      customer: customer || "-",
      item: item || "-",
      qtyTarget: Math.max(0, qty),
      jamMulai: cols.jamMulai !== -1 ? String(row[cols.jamMulai] ?? "").trim() : "",
      jamSelesai: cols.jamSelesai !== -1 ? String(row[cols.jamSelesai] ?? "").trim() : "",
      status: cols.status !== -1 ? String(row[cols.status] ?? "").trim() || "Terjadwal" : "Terjadwal",
      catatan: cols.note !== -1 ? String(row[cols.note] ?? "").trim() : "",
    });
  }
  const dates = rows.map((x) => x.tanggal).sort();
  return {
    sheetName,
    rows,
    dateRange: dates.length > 0 ? [dates[0], dates[dates.length - 1]] : ["", ""],
  };
}

/**
 * Mem-parse lengkap seluruh 5 modul pada workbook All-in-One PT IndoPack Lestari:
 * 1. Cashflow & Saldo Awal (`CASHFLOW`),
 * 2. Stok Gudang FIFO (`STOCK`),
 * 3. Piutang Aktif (`PIUTANG`, skipStockDeduction=true),
 * 4. Hutang (`HUTANG`),
 * 5. Schedule / Jadwal Produksi (`SCHEDULE` / `JADWAL`).
 */
export function parsePembukuanFullWorkbook(XLSX, workbook) {
  if (!workbook?.SheetNames?.length) {
    return {
      sheetsFound: [],
      cashflow: { sheetName: "", mode: "UNKNOWN", rows: [], totalMasuk: 0, totalKeluar: 0 },
      openingAccounts: [],
      piutang: { sheetName: "", customers: [], openInvoices: [], allCount: 0, totalSisaPiutang: 0 },
      hutang: { sheetName: "", suppliers: [], openHutang: [], allCount: 0, totalSisaHutang: 0 },
      stockBonus: { sheetName: "", items: [], totalPcs: 0, totalValue: 0 },
      schedule: { sheetName: "", rows: [], dateRange: ["", ""] },
    };
  }

  const cashflow = parseCashflowOrMutasiWorkbook(XLSX, workbook);
  const piutang = parsePiutangSheet(XLSX, workbook);
  const hutang = parseHutangSheet(XLSX, workbook);
  const stockBonus = parseStockWorkbook(XLSX, workbook);
  const schedule = parseScheduleSheet(XLSX, workbook);

  const openingRow = cashflow.rows.find(
    (r) => /saldo awal/i.test(r.kategori) || /saldo awal/i.test(r.keterangan)
  );
  const openingAccounts = openingRow
    ? [
        {
          id: "rek_bca_operasional_ipl",
          nama: "Bank Operasional IndoPack",
          bank: "BCA",
          nomorRekening: "",
          atasNama: "PT IndoPack Lestari",
          kodeAkun: "1102",
          saldoAwal: openingRow.debet,
          tanggalCutOff: openingRow.tanggal,
          isPrimary: true,
        },
      ]
    : [];

  return {
    sheetsFound: [...workbook.SheetNames],
    cashflow,
    openingAccounts,
    piutang,
    hutang,
    stockBonus,
    schedule,
  };
}
