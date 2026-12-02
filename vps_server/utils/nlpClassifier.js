// ===== NLP INTENT CLASSIFIER & ENTITY EXTRACTOR v5 (PT INDOPACK LESTARI) =====
// Menangani bahasa sehari-hari, santai, maupun formal Indonesia dalam <5ms (tanpa menunggu cloud LLM),
// sekaligus menjadi fallback instan ketika LLM router offline/timeout.

export function parseIndonesianNumber(str) {
  if (str == null) return 0;
  const s = String(str).toLowerCase().trim();
  const jtMatch = s.match(/([\d.,]+)\s*(?:jt|juta)\b/i);
  if (jtMatch) {
    const raw = jtMatch[1].replace(/\./g, (m, offset, full) => (full.indexOf(',') > -1 ? '' : '.'));
    const n = parseFloat(raw.replace(',', '.'));
    return Number.isFinite(n) ? Math.round(n * 1_000_000) : 0;
  }
  const rbMatch = s.match(/([\d.,]+)\s*(?:rb|ribu|k)\b/i);
  if (rbMatch) {
    const n = parseFloat(rbMatch[1].replace(',', '.'));
    return Number.isFinite(n) ? Math.round(n * 1_000) : 0;
  }
  const clean = s.replace(/[^\d]/g, '');
  return parseInt(clean, 10) || 0;
}

function ekstrakNominalDariTeks(text) {
  const m = String(text || '').match(/(?:rp\.?\s*)?([\d.,]+\s*(?:jt|juta|rb|ribu|k)\b|\b\d{4,}\b|\b\d{1,3}(?:\.\d{3})+\b)/i);
  if (!m) return 0;
  return parseIndonesianNumber(m[1] || m[0]);
}

export function ekstrakDraftPenawaran(rawText) {
  const original = String(rawText || '').trim();
  if (!original) return null;
  if (/(?:kirim|cetak|download)\s+(?:file\s+)?pdf\s+invoice/i.test(original)) return null;
  const isDraftTrigger =
    /\b(?:buat\w*|bikin\w*|susun\w*|draft|draf)\s+(?:kan\s+|in\s+)?(?:penawaran|quotation|quote|invoice)\b/i.test(original) ||
    /^(?:penawaran|quotation|draft\s+invoice)\s+/i.test(original);
  if (!isDraftTrigger) return null;

  const qtyMatch = original.match(/([\d.,]+\s*(?:jt|juta|rb|ribu|k)?)\s*(?:pcs|cup|pack|biji|buah)\b/i);
  const priceMatch =
    original.match(/@\s*(?:rp\.?\s*)?([\d.,]+\s*(?:rb|ribu|k)?)/i) ||
    original.match(/\b(?:harga|hrg)\s*(?:@|rp\.?\s*)?([\d.,]+\s*(?:rb|ribu|k)?)/i);

  const qty = qtyMatch ? parseIndonesianNumber(qtyMatch[1]) : 0;
  const hargaSatuan = priceMatch ? parseIndonesianNumber(priceMatch[1]) : 0;
  if (qty <= 0 || hargaSatuan <= 0) return null;

  let body = original
    .replace(/^.*?\b(?:penawaran|quotation|quote|draft\s+invoice|invoice)\b\s*(?:harga|untuk|ke|buat)?\s*/i, '')
    .trim();
  if (priceMatch) {
    body = body.replace(priceMatch[0], ' ').trim();
  }
  let customer = 'Customer Prospek';
  let produk = 'Cup Sablon Custom';
  const idxQty = qtyMatch ? body.toLowerCase().indexOf(qtyMatch[0].toLowerCase()) : -1;
  if (idxQty >= 0) {
    const sebelumQty = body.slice(0, idxQty).replace(/\b(untuk|ke|buat|a\.?n\.?)\b$/i, '').trim();
    let sesudahAngka = body
      .slice(idxQty + qtyMatch[1].length)
      .replace(/^\s*pcs\b/i, '')
      .replace(/\s+/g, ' ')
      .trim();
    if (sebelumQty.length >= 2) {
      customer = sebelumQty;
    } else {
      const utkM = sesudahAngka.match(/\b(?:untuk|ke|buat|a\.?n\.?)\s+(.+)$/i);
      if (utkM) {
        customer = utkM[1].trim();
        sesudahAngka = sesudahAngka.slice(0, utkM.index).trim();
      }
    }
    if (sesudahAngka.length >= 2) produk = sesudahAngka;
  }

  const subtotal = Math.round(qty * hargaSatuan);
  const dp50 = Math.round(subtotal * 0.5);
  return {
    customer,
    produk,
    qty,
    hargaSatuan,
    subtotal,
    dp50,
  };
}

export function isPertanyaanStrategiAtauKonten(rawText) {
  const t = String(rawText || '').toLowerCase().trim();
  if (!t) return false;
  return /\b(strategi|data\s*mining|insight|tren\s*(?:penjualan|pasar|kafe|produk)|sosmed|instagram|\big\b|tiktok|canva|konten|caption|reels|kampanye|ide\s*(?:marketing|jualan|konten|desain|promo)|copywriting|sales\s*(?:script|pitch|reply)|balas\s*(?:chat|dm)|kenapa\s+ai)\b/i.test(t);
}

function ekstrakSetelahKataKunci(text, regexPrefix) {
  return String(text || '')
    .replace(regexPrefix, '')
    .replace(/\b(dong|ya|kah|tolong|coba|please|nih|sih|mas|pak|bu|bro)\b/gi, '')
    .replace(/[?!.]+$/g, '')
    .trim();
}

export function detectIntent(rawText) {
  const original = String(rawText || '').trim();
  const text = original.toLowerCase();
  const words = text.split(/[\s,?.!;:_+\-/\\()]+/).filter(Boolean);

  if (!text) return { intent: 'UNKNOWN', confidence: 0 };

  // 0. MENU BANTUAN & GREETING CEPAT (hanya jika murni tanya fitur/sapaan singkat)
  if (/^\/?(start|help|menu|bantuan)\b/i.test(text) || /^(kamu bisa apa|bisa apa aja|fitur apa aja|apa aja command|list perintah|panduan|\?)$/i.test(text)) {
    return { intent: 'HELP_MENU', confidence: 0.96 };
  }
  if (/^(halo|hai|pagi|siang|sore|malam|assalamualaikum|tes|test|ping)[\s!.,]*$/i.test(text)) {
    return { intent: 'GREETING', confidence: 0.96 };
  }

  // 0b. MANAJEMEN KATEGORI KAS & EDIT MUTASI MASSAL
  if (/^(?:daftar|list|cek|lihat)\s+kategori(?:\s+kas)?$/i.test(text)) {
    return { intent: 'KATEGORI_LIST', confidence: 0.96 };
  }
  const addKatM = original.match(/^tambah\s+kategori(?:\s+(masuk|keluar|debit|kredit))?\s+(.+)$/i);
  if (addKatM) {
    const rawTipe = (addKatM[1] || '').toUpperCase();
    const tipe = rawTipe === 'MASUK' || rawTipe === 'KREDIT' ? 'MASUK' : 'KELUAR';
    return { intent: 'KATEGORI_ADD', tipe, nama: addKatM[2].trim(), confidence: 0.96 };
  }
  const delKatM = original.match(/^hapus\s+kategori(?:\s+(masuk|keluar))?\s+(.+)$/i);
  if (delKatM) {
    return { intent: 'KATEGORI_DELETE', tipe: (delKatM[1] || '').toUpperCase(), nama: delKatM[2].trim(), confidence: 0.96 };
  }
  const editBarisM = original.match(/^(?:ubah|ganti|set)\s+kategori\s+baris\s+(\d+)\s+(?:ke\s+|jadi\s+)?(.+)$/i);
  if (editBarisM) {
    return { intent: 'MUTASI_EDIT_BARIS', rowNumber: parseInt(editBarisM[1], 10), kategori: editBarisM[2].trim(), confidence: 0.96 };
  }

  // 0c. INPUT MASSAL STRUK / TRANSAKSI MULTI-BARIS
  const nonEmptyLines = original.split(/\r?\n|;/).map((s) => s.trim()).filter(Boolean);
  const linesWithAmounts = nonEmptyLines.filter((l) => ekstrakNominalDariTeks(l) > 0);
  if (/^(?:batch\s*struk|input\s*struk|struk\s*massal)/i.test(text) || linesWithAmounts.length >= 2) {
    return { intent: 'BATCH_STRUK', rawText: original, confidence: 0.95 };
  }

  // 0d. BUAT DRAFT PENAWARAN / INVOICE NATURAL CHAT (dengan Approval Gate)
  const draftPenawaran = ekstrakDraftPenawaran(original);
  if (draftPenawaran) {
    return { intent: 'DRAFT_PENAWARAN', ...draftPenawaran, confidence: 0.95 };
  }

  // 0d2. DATA MINING RFM CUSTOMER CLUSTERING (CHAMPION / LOYAL / AT_RISK_CHURN / DORMANT)
  if (/\b(rfm|segmentasi\s*(?:pelanggan|customer)|pelanggan\s*(?:pasif|churn|loyal|terbaik|prioritas)|customer\s*(?:terbaik|champion|pasif|churn|dormant))\b/i.test(text)) {
    const filterSegmen = /churn|pasif/i.test(text)
      ? 'AT_RISK_CHURN'
      : (/dormant/i.test(text) ? 'DORMANT' : (/champion|terbaik/i.test(text) ? 'CHAMPION' : ''));
    return { intent: 'RFM_SEGMENTASI', filterSegmen, confidence: 0.95 };
  }

  // 0d3. GENERATE GAMBAR / FOTO PRODUK / MOCKUP CUP (Gemini 3.1 Flash Image)
  if (/\b(?:buat\w*|bikin\w*|generate|desain\w*|render)\s+(?:kan\s+|in\s+)?(?:gambar|foto|mockup|ilustrasi|poster|visual)\b/i.test(text)) {
    return { intent: 'GENERATE_GAMBAR_PRODUK', confidence: 0.94, promptGambar: original };
  }

  // 0e. KONSULTASI BEBAS: STRATEGI BISNIS, DATA MINING, KONTEN SOSMED / IG / CANVA / SALES SCRIPT
  if (isPertanyaanStrategiAtauKonten(original)) {
    return { intent: 'FREE_FORM_STRATEGY', confidence: 0.92 };
  }

  // 1. SKILL BARU SAP / ODOO (prioritas spesifik)
  // 1a. 3-Way Matching PO vs Terima vs Faktur Supplier
  if (/\b(3[\s-]*way|three[\s-]*way|cocok\w*\s+po|faktur\s+supplier|selisih\s+po)\b/i.test(text)) {
    const rawQ = ekstrakSetelahKataKunci(original, /.*(?:3[\s-]*way(?:\s*match(?:ing)?)?|cocok\w*\s+po|faktur\s+supplier|selisih\s+po)\s*/i);
    const q = rawQ.replace(/^(?:supplier|semua|yang\s+ada)$/i, '').trim();
    return { intent: 'THREE_WAY_MATCH', query: q, confidence: 0.95 };
  }

  // 1b. Customer Statement of Account / Kartu Piutang
  if (/\b(kartu\s+piutang|statement(?:\s+of\s+account)?|rekap\s+tagihan\s+customer|rekap\s+order\s+(?:kafe|customer|toko))\b/i.test(text) || /rekap\s+tagihan\s+[a-z]/i.test(text)) {
    const q = ekstrakSetelahKataKunci(original, /.*(?:kartu\s+piutang|statement(?:\s+of\s+account)?|rekap\s+tagihan(?:\s+customer)?|rekap\s+order)\s*/i);
    return { intent: 'CUSTOMER_STATEMENT', customer: q, confidence: 0.95 };
  }

  // 1c. Umur Pakai Screen / Cylinder Rotary
  if (/\b(umur\s+screen|masa\s+pakai\s+screen|screen\s+(?:aus|rotary|master)|afdruk\s+ulang|cylinder\s+life)\b/i.test(text)) {
    const q = ekstrakSetelahKataKunci(original, /.*(?:umur\s+screen|masa\s+pakai\s+screen|screen\s+(?:rotary|master)|afdruk\s+ulang)\s*/i);
    return { intent: 'SCREEN_LIFE', query: q, confidence: 0.95 };
  }

  // 1d. Credit Limit Hold Check
  if (/\b(limit\s+kredit|credit\s+limit|batas\s+kredit|boleh\s+order\s+lagi|hold\s+kredit)\b/i.test(text)) {
    const q = ekstrakSetelahKataKunci(original, /.*(?:limit\s+kredit|credit\s+limit|batas\s+kredit|boleh\s+order\s+lagi|hold\s+kredit)\s*/i);
    return { intent: 'CREDIT_LIMIT_CHECK', customer: q, confidence: 0.95 };
  }

  // 1e. Pre-Close Period Audit
  if (/\b(audit\s+(?:tutup\s+buku|periode|prapenutupan)|pre[\s-]*close|siap\s+tutup\s+buku|cek\s+sebelum\s+tutup)\b/i.test(text)) {
    return { intent: 'PRE_CLOSE_AUDIT', confidence: 0.96 };
  }

  // 2. VERIFIKASI TRANSFER BANK (pelunasan 2 minggu kemudian / DP 50%)
  if (/(?:verifikasi|cocok\w*|cek)\s+(?:bukti\s+)?(?:tf|transfer)|transfer\s+masuk|trf\s+/i.test(text)) {
    const nominal = ekstrakNominalDariTeks(original);
    const pengirimMatch = original.match(/(?:dari|pengirim|a\.?n\.?)\s+([a-zA-Z0-9\s]+?)(?:\s+(?:catatan|ket|berita|utk|untuk|nominal|$))/i);
    const pengirim = pengirimMatch ? pengirimMatch[1].trim() : '';
    return { intent: 'VERIFIKASI_TRANSFER', nominal, pengirim, catatan: original, confidence: 0.93 };
  }

  // 3. GENERATE PDF INVOICE / SURAT JALAN
  if (/(?:kirim|buat\w*|cetak|download|minta)\s+(?:file\s+)?(?:pdf\s+)?(?:invoice|faktur|surat\s*jalan|sj).*(?:pdf|\b[a-z])/i.test(text) && /(?:pdf|cetak|file\s+invoice|kirim\s+invoice)/i.test(text)) {
    const jenis = /surat\s*jalan|\bsj\b/i.test(text) ? 'surat_jalan' : 'invoice';
    const idTarget = ekstrakSetelahKataKunci(original, /.*(?:invoice|faktur|surat\s*jalan|sj|pdf)\s*/i)
      .replace(/\bpdf\b/gi, '')
      .trim();
    return { intent: 'BUAT_INVOICE_PDF', jenis, id: idTarget, confidence: 0.94 };
  }

  // 4. CARI INVOICE / PENAWARAN / TAGIHAN SPESIFIK
  if (/(?:cari|cek|liat|lihat)\s+(?:invoice|inv|tagihan|penawaran|order)\b/i.test(text) || /invoice\s+(?:sisa|atas\s+nama|yang)\b/i.test(text)) {
    const nominal = ekstrakNominalDariTeks(original);
    const q = ekstrakSetelahKataKunci(original, /.*(?:cari|cek|liat|lihat)?\s*(?:invoice|inv|tagihan|penawaran|order|atas\s+nama)\s*/i)
      .replace(/(?:sisa(?:\s+tagihan)?|nominal|rp\.?)\s*[\d.,]+\s*(?:jt|juta|rb|ribu|k)?/gi, '')
      .trim();
    const status = /\bdp\b/i.test(text) ? 'DP' : (/belum\s+lunas/i.test(text) ? 'BELUM_LUNAS' : (/lunas/i.test(text) ? 'LUNAS' : ''));
    return { intent: 'CARI_INVOICE', query: q, nominal, status, confidence: 0.92 };
  }

  // 5. KAPASITAS SABLON (MRP) & KUBIKASI KARGO & CEK MARGIN
  if (/(?:kapasitas|jadwal|antrean|estimasi(?:\s+selesai)?)\s*(?:sablon|cetak|rotary|mesin)|berapa\s+hari\s+cetak/i.test(text)) {
    const qtyCup = ekstrakNominalDariTeks(original) || 10000;
    const warnaM = text.match(/(\d+)\s*warna/i);
    const warna = warnaM ? parseInt(warnaM[1], 10) : 1;
    return { intent: 'JADWAL_SABLON_MRP', qtyCup, warna, confidence: 0.93 };
  }

  if (/(?:ongkir|kubikasi|berat\s+volume|tarif\s+kargo).*(?:\bdus\b|\bkarton\b|\bpcs\b|\bcup\b|\bke\b)/i.test(text) || /estimasi\s+ongkir/i.test(text)) {
    const dusM = original.match(/([\d.,]+)\s*(?:dus|karton|koli)/i);
    const pcsM = original.match(/([\d.,]+\s*(?:rb|ribu|k|jt)?)\s*(?:pcs|cup)/i);
    const qtyDus = dusM ? parseIndonesianNumber(dusM[1]) : 0;
    const qtyPcs = !qtyDus && pcsM ? parseIndonesianNumber(pcsM[1]) : 0;
    const tujM = original.match(/\bke\s+([a-zA-Z\s]+?)(?:\s*$|\s+via|\s+pakai)/i);
    const tujuan = tujM ? tujM[1].trim() : 'Pulau Jawa';
    return { intent: 'KUBIKASI_KARGO', qtyDus: qtyDus || undefined, qtyPcs: qtyPcs || undefined, tujuan, confidence: 0.93 };
  }

  if (/(?:margin|laba\s+kotor|untung|profit).*(?:jual|pcs|cup|\d)/i.test(text) || /cek\s+margin/i.test(text)) {
    const hargaJualPerPcs = ekstrakNominalDariTeks(original) || 350;
    return { intent: 'CEK_MARGIN_HPP', hargaJualPerPcs, jenisCup: '16oz PP', confidence: 0.92 };
  }

  // 6. KASBON / PINJAMAN KARYAWAN
  if (/\b(kasbon|kas\s*bon|minjem|pinjaman)\b/i.test(text)) {
    const nominal = ekstrakNominalDariTeks(original);
    const stopWords = new Set(['kasbon', 'kas', 'bon', 'pinjam', 'pinjaman', 'minjem', 'catat', 'karyawan', 'tolong', 'sebesar', 'rp', 'buat', 'ke', 'untuk', 'si', 'mas', 'pak', 'bu', 'dong', 'yang', 'ada', 'cek', 'daftar']);
    const candidateNames = words.filter((w) => !stopWords.has(w) && !w.match(/^[\d.,]+(?:jt|juta|rb|ribu|k)?$/i));
    if (candidateNames.length > 0 && nominal > 0) {
      const nama = candidateNames[0].charAt(0).toUpperCase() + candidateNames[0].slice(1);
      return { intent: 'KASBON_CREATE', nama, nominal, confidence: 0.95 };
    }
    return { intent: 'KASBON_LIST', confidence: 0.9 };
  }

  // 7. CATAT PENGELUARAN KAS (bahasa santai/sehari-hari)
  if (/(?:catat|input|keluar|beli|isi|bayar)\s+(?:bensin|solar|tol|parkir|makan|lembur|lakban|tinta|plastik|operasional|sparepart|listrik)/i.test(text) ||
      (/\b(bensin|solar|tol|makan\s+lembur|lakban)\b/i.test(text) && ekstrakNominalDariTeks(original) > 0)) {
    const nominal = ekstrakNominalDariTeks(original);
    if (nominal > 0) {
      const rek = /bca/i.test(text) ? '1102 Bank BCA' : (/mandiri/i.test(text) ? '1103 Mandiri' : (/bni/i.test(text) ? '1104 BNI' : '1101 Kas Tunai'));
      const kat = /bensin|solar|tol|parkir/i.test(text) ? 'Bensin & Transportasi' : (/lakban|plastik|tinta/i.test(text) ? 'Perlengkapan' : 'Operasional');
      return { intent: 'CATAT_PENGELUARAN', nominal, kategori: kat, rekening: rek, catatan: original, confidence: 0.93 };
    }
  }

  // 8. PIUTANG & PENAGIHAN CUSTOMER
  if (/\b(piutang|nunggak|overdue|tagihan\s+customer)\b/i.test(text) || (text.includes('belum lunas') && !text.includes('supplier'))) {
    if (/analis[aa]|aging|detail|rekap|siapa/i.test(text)) {
      return { intent: 'PIUTANG_AGING', confidence: 0.95 };
    }
    return { intent: 'PIUTANG_LIST', confidence: 0.9 };
  }

  // 9. HUTANG SUPPLIER
  if (/\b(hutang|utang)\b/i.test(text) || (text.includes('supplier') && !text.includes('po'))) {
    return { intent: 'HUTANG_LIST', confidence: 0.95 };
  }

  // 10. GAJI & PAYROLL
  if (/\b(gaji|slip\s+gaji|payroll|upah|borongan)\b/i.test(text)) {
    const stopGaji = new Set(['gaji', 'slip', 'cetak', 'rekap', 'karyawan', 'bulan', 'ini', 'semua', 'total', 'si', 'berapa', 'ya', 'cek']);
    const nameCandidate = words.find((w) => !stopGaji.has(w) && w.length > 2);
    return { intent: 'GAJI_VIEW', queryNama: nameCandidate || '', confidence: 0.95 };
  }

  // 11. STAF & AUDIT KEAMANAN
  if (/\b(audit|riwayat\s+log|keamanan)\b/i.test(text) || text.includes('siapa yang akses')) {
    return { intent: 'AUDIT_LOG', confidence: 0.95 };
  }
  if (/\b(daftar\s+staf|list\s+staf|karyawan\s+terdaftar)\b/i.test(text)) {
    return { intent: 'STAFF_LIST', confidence: 0.95 };
  }

  // 12. DASHBOARD 360 & GRAFIK / DIAGRAM VISUAL
  if (/\b(grafik|diagram|visual|chart|neraca|ekuitas)\b/i.test(text)) {
    const jenisGrafik = /om[zs]et|penjualan/i.test(text) ? 'omzet' : (/piutang/i.test(text) ? 'piutang' : 'neraca');
    return { intent: 'GRAFIK_VISUAL', jenisGrafik, confidence: 0.95 };
  }
  if (/\b(dashboard|ringkasan\s+bisnis|overview|kpi|laporan\s+bisnis)\b/i.test(text) || /om[zs]et\s+(hari\s+ini|bulan\s+ini)/i.test(text)) {
    return { intent: 'DASHBOARD_360', confidence: 0.95 };
  }

  // 13. PENGIRIMAN & EKSPEDISI / SURAT JALAN
  if (/\b(pickup\s+dock|serah\s+terima\s+gudang|muat\s+barang)\b/i.test(text)) {
    return { intent: 'PICKUP_DOCK', confidence: 0.94 };
  }
  if (/(?:dalam\s+perjalanan|sedang\s+dikirim|kirim\s+mana)/i.test(text)) {
    return { intent: 'PENGIRIMAN_LIST', confidence: 0.92 };
  }
  if (/(?:lacak|track|sampai\s+mana|\bresi\b)/i.test(text)) {
    const matchInv = original.match(/IN[V\/][^\s?]+/i) || original.match(/\b\d{4,}\b/);
    const cleanQ = matchInv
      ? matchInv[0]
      : ekstrakSetelahKataKunci(original, /.*(?:lacak|track|order|paket|resi)\s*/i).replace(/\s*(?:udah|sudah)?\s*sampai\s*mana.*/i, '').trim();
    return { intent: 'TRACKING_DETAIL', query: cleanQ, confidence: 0.92 };
  }

  // 14. RESTOCK, REPEAT ORDER, PO, RINGKASAN PAGI
  if (/ringkasan\s+pagi|pagi\s+ini\s+ada\s+apa/i.test(text)) {
    return { intent: 'RINGKASAN_PAGI', confidence: 0.95 };
  }
  if (/\b(restock|mau\s+habis|stok\s+kritis|perlu\s+beli)\b/i.test(text)) {
    return { intent: 'RESTOCK_CHECK', confidence: 0.95 };
  }
  if (/\b(repeat|reorder|langganan)\b/i.test(text)) {
    const q = ekstrakSetelahKataKunci(original, /.*(?:repeat(?:\s*order)?|reorder)\s*/i);
    return { intent: 'REPEAT_ORDER', customer: q, confidence: 0.94 };
  }
  if (/\bpo\b|purchase\s+order/i.test(text)) {
    return { intent: 'PO_LIST', confidence: 0.9 };
  }

  // 15. KONFIGURASI / SETTING
  if (/\b(config|konfigurasi)\b/i.test(text)) {
    return { intent: 'CONFIG_VIEW', confidence: 0.92 };
  }

  // 16. STOK PRODUK (ekstrak kata kunci bersih bahkan dari kalimat panjang sehari-hari)
  if (/\b(stok|sisa|gudang|cup|lid|tutup|kardus|dus|box|sedotan|oval|flat|pp|pet)\b/i.test(text)) {
    let cleanQuery = original
      .replace(/\b(tolong|coba|cek(?:in)?|lihat(?:in)?|liat(?:in)?|hitung(?:in)?|berapa|brp|ada|masih|tinggal|yang|di|gudang|sekarang|dong|ya|sih|nih|ka|mas|pak|bu|stok|sisa|tersedia|fisik)\b/gi, ' ')
      .replace(/\s+/g, ' ')
      .replace(/[?!.]+$/g, '')
      .trim();
    // Normalisasi '16oz' <-> '16' bila perlu tetap biarkan token rapi
    return { intent: 'STOK_SEARCH', query: cleanQuery, confidence: 0.9 };
  }

  return { intent: 'UNKNOWN', confidence: 0.2 };
}
