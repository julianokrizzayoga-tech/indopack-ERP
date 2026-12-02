import { computeLiveCashflowBalance } from '../routes/transactions.js';

/**
 * Modul Analitik Bisnis IndoPack ERP
 * Menangani Aging Piutang, Perhitungan Run-Rate Restock, dan Pengurai Tanggal Alami.
 */

/// Mengurai string tanggal alami Indonesia (contoh: "kamis", "jumat depan", "besok", "25 nov") menjadi YYYY-MM-DD
export function uraiTanggalAlami(teks, basisTanggal = new Date()) {
  const t = String(teks || '').toLowerCase().trim();
  const d = new Date(basisTanggal);

  if (/besok/i.test(t)) {
    d.setDate(d.getDate() + 1);
    return d.toISOString().split('T')[0];
  }
  if (/lusa/i.test(t)) {
    d.setDate(d.getDate() + 2);
    return d.toISOString().split('T')[0];
  }

  const hariMap = {
    minggu: 0,
    senin: 1,
    selasa: 2,
    rabu: 3,
    kamis: 4,
    jumat: 5,
    sabtu: 6,
  };

  for (const [namaHari, targetIdx] of Object.entries(hariMap)) {
    if (t.includes(namaHari)) {
      const currentIdx = d.getDay();
      let diff = targetIdx - currentIdx;
      if (diff <= 0) diff += 7; // Hari terdekat berikutnya
      d.setDate(d.getDate() + diff);
      return d.toISOString().split('T')[0];
    }
  }

  // Format spesifik: 25 nov atau 25-11-2026 atau 2026-11-25
  const matchIso = t.match(/\b\d{4}-\d{2}-\d{2}\b/);
  if (matchIso) return matchIso[0];

  const matchTglBln = t.match(/(\d{1,2})\s*(jan|feb|mar|apr|mei|jun|jul|ags|agu|sep|okt|nov|des)/i);
  if (matchTglBln) {
    const tgl = parseInt(matchTglBln[1], 10);
    const blnStr = matchTglBln[2].toLowerCase();
    const bulanIndexMap = {
      jan: 0, feb: 1, mar: 2, apr: 3, mei: 4, jun: 5,
      jul: 6, ags: 7, agu: 7, sep: 8, okt: 9, nov: 10, des: 11
    };
    const bln = bulanIndexMap[blnStr] ?? d.getMonth();
    const thn = d.getFullYear();
    const target = new Date(thn, bln, tgl);
    return target.toISOString().split('T')[0];
  }

  // Default jika tidak terbaca: besok
  d.setDate(d.getDate() + 1);
  return d.toISOString().split('T')[0];
}

/// Menghitung Aging Piutang dari daftar invoice
export function hitungAgingPiutang(invoices = [], tglAcuan = new Date().toISOString().split('T')[0]) {
  const acuanMs = new Date(tglAcuan).getTime();
  let totalPiutang = 0;
  let totalMacet = 0;
  let jumlahBelumLunas = 0;
  let jumlahMacet = 0;

  const aging = {
    lancar: { count: 0, nominal: 0, items: [] },
    overdue1_14: { count: 0, nominal: 0, items: [] },
    overdue15_30: { count: 0, nominal: 0, items: [] },
    overdue30Plus: { count: 0, nominal: 0, items: [] },
  };

  const perCustomer = {};

  for (const inv of invoices) {
    const sisa = Number(inv.sisaPiutang ?? (Number(inv.total || 0) - Number(inv.dibayar || 0)));
    if (sisa <= 0) continue;

    totalPiutang += sisa;
    jumlahBelumLunas++;

    const tempo = inv.jatuhTempo || inv.tanggalJatuhTempo;
    let telatHari = 0;

    if (tempo) {
      const tempoMs = new Date(tempo).getTime();
      if (!isNaN(tempoMs) && acuanMs > tempoMs) {
        telatHari = Math.floor((acuanMs - tempoMs) / (1000 * 60 * 60 * 24));
      }
    }

    const itemData = {
      id: inv.id || inv.nomorInvoice,
      nomorInvoice: inv.nomorInvoice || inv.id,
      customer: inv.customer || inv.namaCustomer || 'Customer Umum',
      phone: inv.phone || inv.nomorWa || '',
      sisaPiutang: sisa,
      jatuhTempo: tempo || '-',
      telatHari,
    };

    const custKey = itemData.customer;
    if (!perCustomer[custKey]) {
      perCustomer[custKey] = { customer: custKey, phone: itemData.phone, totalSisa: 0, maxTelat: 0, invoiceCount: 0 };
    }
    perCustomer[custKey].totalSisa += sisa;
    perCustomer[custKey].invoiceCount++;
    if (telatHari > perCustomer[custKey].maxTelat) {
      perCustomer[custKey].maxTelat = telatHari;
    }

    if (telatHari <= 0) {
      aging.lancar.count++;
      aging.lancar.nominal += sisa;
      aging.lancar.items.push(itemData);
    } else {
      totalMacet += sisa;
      jumlahMacet++;
      if (telatHari <= 14) {
        aging.overdue1_14.count++;
        aging.overdue1_14.nominal += sisa;
        aging.overdue1_14.items.push(itemData);
      } else if (telatHari <= 30) {
        aging.overdue15_30.count++;
        aging.overdue15_30.nominal += sisa;
        aging.overdue15_30.items.push(itemData);
      } else {
        aging.overdue30Plus.count++;
        aging.overdue30Plus.nominal += sisa;
        aging.overdue30Plus.items.push(itemData);
      }
    }
  }

  // Ranking customer dengan piutang macet terbesar
  const topDebtors = Object.values(perCustomer)
    .sort((a, b) => b.totalSisa - a.totalSisa)
    .slice(0, 10);

  return {
    tglAcuan,
    totalPiutang,
    totalMacet,
    jumlahBelumLunas,
    jumlahMacet,
    aging,
    topDebtors,
  };
}

/// Menghitung Rekomendasi Restock Berdasarkan Kecepatan Penjualan
export function hitungRekomendasiRestock(products = [], approvedOrders = [], purchaseOrders = [], leadTimeHari = 3) {
  const rekomendasi = [];

  for (const p of products) {
    const fisik = Number(p.stokFisik ?? p.stok ?? 0);
    const minStok = Number(p.minStok ?? 500);

    // Hitung pesanan aktif yang menunggu dikirim (reservasi)
    const pendingOrders = approvedOrders.filter((o) => o.sku === p.sku || o.productId === p.id);
    const totalReservasi = pendingOrders.reduce((sum, o) => sum + Number(o.qty ?? 0), 0);
    const tersedia = fisik - totalReservasi;

    // Hitung PO yang sedang dalam perjalanan dari supplier
    const incomingPo = purchaseOrders.filter((po) => (po.sku === p.sku || po.productId === p.id) && po.status !== 'Diterima' && po.status !== 'Batal');
    const totalIncoming = incomingPo.reduce((sum, po) => sum + Number(po.qty ?? 0), 0);

    // Kebutuhan restock jika stok tersedia + incoming < batas aman
    if (tersedia + totalIncoming < minStok) {
      const kurang = Math.max(0, minStok - (tersedia + totalIncoming));
      // Dibulatkan ke kelipatan dus / kelipatan 500 pcs
      const isiDus = Number(p.isiPerDus || 500);
      const saranPo = Math.ceil(kurang / isiDus) * isiDus;

      rekomendasi.push({
        sku: p.sku || p.id,
        nama: p.nama || p.namaBarang,
        stokFisik: fisik,
        reservasi: totalReservasi,
        tersedia,
        sedangDipesan: totalIncoming,
        minStok,
        saranPo: saranPo > 0 ? saranPo : isiDus,
        urgensi: tersedia <= 0 ? 'KRITIS' : 'WASPADA',
      });
    }
  }

  return rekomendasi.sort((a, b) => (a.urgensi === 'KRITIS' ? -1 : 1));
}

/// Menghitung Dashboard 360° Eksekutif Lengkap (Bukan cuma piutang!)
export function hitungDashboardSemua({
  products = [],
  invoices = [],
  transactions = [],
  purchaseOrders = [],
  suratJalan = [],
  approvedOrders = [],
  rekening = [],
} = {}) {
  const now = new Date();
  const tglHariIni = now.toISOString().split('T')[0];
  const blnIniPrefix = tglHariIni.slice(0, 7); // YYYY-MM

  // 1. KEUANGAN & PENJUALAN
  let omzetBulanIni = 0;
  let omzetHariIni = 0;
  let countInvoiceBulanIni = 0;

  for (const inv of invoices) {
    const tgl = (inv.tanggal || inv.createdAt || '').slice(0, 10);
    const total = Number(inv.total || inv.grandTotal || 0);
    if (tgl.startsWith(blnIniPrefix)) {
      omzetBulanIni += total;
      countInvoiceBulanIni++;
    }
    if (tgl === tglHariIni) {
      omzetHariIni += total;
    }
  }

  // Aging Piutang
  const agingPiutang = hitungAgingPiutang(invoices, tglHariIni);

  // Hutang Supplier
  let totalHutang = 0;
  let hutangJatuhTempo = 0;
  for (const po of purchaseOrders) {
    if (po.status !== 'Batal' && po.status !== 'Lunas') {
      const sisa = Number(po.sisaHutang ?? (Number(po.totalHarga || po.total || 0) - Number(po.dibayar || 0)));
      if (sisa > 0) {
        totalHutang += sisa;
        const tempo = po.jatuhTempo || po.estimasiTerima;
        if (tempo && tempo < tglHariIni) {
          hutangJatuhTempo += sisa;
        }
      }
    }
  }

  // Kas & Rekening Bank (Single Source of Truth identik dengan Dashboard & Cashflow)
  let totalSaldoKasBank = 0;
  if (Array.isArray(transactions) && transactions.length > 0) {
    const liveCash = computeLiveCashflowBalance(transactions, rekening);
    totalSaldoKasBank = liveCash.summary.totalSaldoAktual;
  } else {
    for (const rek of rekening) {
      totalSaldoKasBank += Number(rek.saldo || rek.balance || 0);
    }
  }

  // 2. GUDANG & INVENTORI
  let nilaiAsetStok = 0;
  let skuHabis = 0;
  let skuTipis = 0;
  const stokKritisList = [];

  for (const p of products) {
    const fisik = Number(p.stokFisik ?? p.stok ?? 0);
    const hargaModal = Number(p.hargaBeli || p.hpp || p.modal || 0);
    nilaiAsetStok += fisik * hargaModal;

    const minStok = Number(p.minStok ?? 500);
    if (fisik <= 0) {
      skuHabis++;
      stokKritisList.push({ nama: p.nama || p.sku, fisik, status: 'HABIS' });
    } else if (fisik < minStok) {
      skuTipis++;
      stokKritisList.push({ nama: p.nama || p.sku, fisik, status: 'MENIPIS' });
    }
  }

  // Rekomendasi Restock
  const rekomendasiRestock = hitungRekomendasiRestock(products, approvedOrders, purchaseOrders);

  // 3. LOGISTIK & SURAT JALAN (PENGIRIMAN)
  let sjSiapKirim = 0;
  let sjDalamPerjalanan = 0;
  let sjTerkirimHariIni = 0;

  for (const sj of suratJalan) {
    const st = String(sj.status || '').toUpperCase();
    if (st === 'SIAP_KIRIM' || st === 'DIPROSES') sjSiapKirim++;
    else if (st === 'DIKIRIM' || st === 'DALAM_PERJALANAN') sjDalamPerjalanan++;
    else if (st === 'TERKIRIM' || st === 'SELESAI') {
      const updateTgl = (sj.updatedAt || sj.tanggal || '').slice(0, 10);
      if (updateTgl === tglHariIni) sjTerkirimHariIni++;
    }
  }

  // 4. PESANAN BARU MENUNGGU APPROVAL
  const pendingOrdersCount = approvedOrders.filter((o) => o.status === 'MENUNGGU_APPROVAL' || o.status === 'DRAFT').length;

  return {
    tanggal: tglHariIni,
    keuangan: {
      omzetBulanIni,
      omzetHariIni,
      invoiceBulanIni: countInvoiceBulanIni,
      saldoKasBank: totalSaldoKasBank,
      piutangTotal: agingPiutang.totalPiutang,
      piutangMacet: agingPiutang.totalMacet,
      invoiceMacetCount: agingPiutang.jumlahMacet,
      hutangTotal: totalHutang,
      hutangJatuhTempo,
    },
    gudang: {
      totalSku: products.length,
      nilaiAsetStok,
      skuHabis,
      skuTipis,
      stokKritisList: stokKritisList.slice(0, 5),
      rekomendasiRestockCount: rekomendasiRestock.length,
    },
    logistik: {
      siapKirim: sjSiapKirim,
      dalamPerjalanan: sjDalamPerjalanan,
      terkirimHariIni: sjTerkirimHariIni,
    },
    approval: {
      pendingOrders: pendingOrdersCount,
    },
  };
}

/// Menghitung Neraca Lengkap & Total Ekuitas IndoPack
export function hitungNeracaEkuitas({
  products = [],
  invoices = [],
  purchaseOrders = [],
  rekening = [],
} = {}) {
  // 1. Invoices Lunas vs Belum Lunas
  let invLunasCount = 0;
  let invLunasNominal = 0;
  let invBelumLunasCount = 0;
  let totalPiutang = 0;

  for (const inv of invoices) {
    const total = Number(inv.total || inv.grandTotal || 0);
    const dibayar = Number(inv.dibayar || 0);
    const sisa = Number(inv.sisaPiutang ?? (total - dibayar));

    if (sisa <= 0 && total > 0) {
      invLunasCount++;
      invLunasNominal += total;
    } else if (sisa > 0) {
      invBelumLunasCount++;
      totalPiutang += sisa;
    }
  }

  // 2. Nilai Stok (Bisa breakdown per kategori: KARDUS, CUP/TUTUP, LAINNYA)
  let nilaiStokKardus = 0;
  let nilaiStokCup = 0;
  let nilaiStokLainnya = 0;
  let totalNilaiStok = 0;

  for (const p of products) {
    const fisik = Number(p.stokFisik ?? p.stok ?? 0);
    const modal = Number(p.hargaBeli || p.hpp || p.modal || 0);
    const totalItem = fisik * modal;
    totalNilaiStok += totalItem;

    const kat = String(p.kategori || p.nama || '').toLowerCase();
    if (kat.includes('cup') || kat.includes('tutup')) {
      nilaiStokCup += totalItem;
    } else if (kat.includes('kardus') || kat.includes('box') || kat.includes('karton')) {
      nilaiStokKardus += totalItem;
    } else {
      nilaiStokLainnya += totalItem;
    }
  }

  // 3. Saldo Kas & Bank
  let totalKasBank = 0;
  for (const rek of rekening) {
    totalKasBank += Number(rek.saldo || rek.balance || 0);
  }

  // 4. Hutang Supplier
  let totalHutang = 0;
  for (const po of purchaseOrders) {
    if (po.status !== 'Batal' && po.status !== 'Lunas') {
      const sisa = Number(po.sisaHutang ?? (Number(po.totalHarga || po.total || 0) - Number(po.dibayar || 0)));
      if (sisa > 0) totalHutang += sisa;
    }
  }

  // 5. Total Aset & Total Ekuitas Bersih
  const totalAset = totalKasBank + totalPiutang + totalNilaiStok;
  const totalEkuitas = totalAset - totalHutang;

  return {
    invoices: {
      lunasCount: invLunasCount,
      lunasNominal: invLunasNominal,
      belumLunasCount: invBelumLunasCount,
      totalPiutang,
    },
    stok: {
      totalNilaiStok,
      nilaiStokKardus,
      nilaiStokCup,
      nilaiStokLainnya,
      totalSku: products.length,
    },
    kasBank: {
      totalKasBank,
    },
    hutang: {
      totalHutang,
    },
    neraca: {
      totalAset,
      totalHutang,
      totalEkuitas,
    },
  };
}

/// Menghasilkan URL gambar grafik visual Neraca Keuangan menggunakan QuickChart
export function buatUrlGrafikNeraca(neracaData) {
  const asetJt = Math.round(neracaData.neraca.totalAset / 1000000);
  const hutangJt = Math.round(neracaData.neraca.totalHutang / 1000000);
  const ekuitasJt = Math.round(neracaData.neraca.totalEkuitas / 1000000);

  const chartConfig = {
    type: 'bar',
    data: {
      labels: ['Total Aset', 'Hutang Supplier', 'Total Ekuitas Bersih'],
      datasets: [{
        label: 'Nilai (Juta Rupiah)',
        data: [asetJt, hutangJt, ekuitasJt],
        backgroundColor: ['#2563eb', '#dc2626', '#16a34a'],
        borderWidth: 1,
      }],
    },
    options: {
      title: {
        display: true,
        text: 'NERACA & EKUITAS INDOPACK LESTARI (JUTA RP)',
        fontSize: 16,
      },
      legend: { display: false },
      scales: {
        yAxes: [{
          ticks: { beginAtZero: true },
        }],
      },
    },
  };

  return 'https://quickchart.io/chart?c=' + encodeURIComponent(JSON.stringify(chartConfig)) + '&w=650&h=380&bkg=white';
}

/// Data Mining RFM Customer Clustering (Recency, Frequency, Monetary) dari riwayat invoice.
export function analisisRfmCustomer(invoices = [], nowIso = new Date().toISOString().slice(0, 10)) {
  const nowMs = Date.parse(String(nowIso || '').slice(0, 10)) || Date.now();
  const byCust = new Map();

  for (const inv of invoices || []) {
    if (String(inv.statusPesanan || inv.status || '').toLowerCase() === 'batal') continue;
    const customer = String(inv.customer || inv.customerName || inv.customer?.name || 'Customer Umum').trim();
    const key = customer.toLowerCase();
    const tglStr = String(inv.tanggal || inv.createdAt || nowIso).slice(0, 10);
    const tglMs = Date.parse(tglStr) || nowMs;
    const nilai = Number(inv.total || inv.totalTagihan || inv.totalAmount || inv.grandTotal || 0);

    const prev = byCust.get(key) || {
      customer,
      telepon: String(inv.telepon || inv.phone || inv.customer?.phone || '').trim(),
      frequency: 0,
      monetary: 0,
      lastOrderMs: 0,
      lastOrderDate: tglStr,
    };
    prev.frequency += 1;
    prev.monetary += nilai;
    if (!prev.telepon && (inv.telepon || inv.phone)) {
      prev.telepon = String(inv.telepon || inv.phone).trim();
    }
    if (tglMs >= prev.lastOrderMs) {
      prev.lastOrderMs = tglMs;
      prev.lastOrderDate = tglStr;
    }
    byCust.set(key, prev);
  }

  const customers = [...byCust.values()].map((c) => {
    const recencyHari = Math.max(0, Math.floor((nowMs - c.lastOrderMs) / 86400000));
    let segmen = 'LOYAL';
    if (recencyHari > 60) {
      segmen = 'DORMANT';
    } else if (recencyHari > 30) {
      segmen = 'AT_RISK_CHURN';
    } else if (c.frequency >= 3 || c.monetary >= 15_000_000) {
      segmen = 'CHAMPION';
    }
    const butuhFollowUp = segmen === 'AT_RISK_CHURN' || segmen === 'DORMANT';
    const drafFollowUpWa = butuhFollowUp
      ? `Halo kak tim ${c.customer}, dari PT IndoPack Lestari. Stok cup sablon terakhir order ${c.lastOrderDate} (${recencyHari} hari lalu) — apakah minggu ini perlu kami jadwalkan cetak ulang?`
      : null;

    return {
      customer: c.customer,
      telepon: c.telepon || '-',
      recencyHari,
      frequency: c.frequency,
      monetary: c.monetary,
      lastOrderDate: c.lastOrderDate,
      segmen,
      drafFollowUpWa,
    };
  });

  customers.sort((a, b) => b.monetary - a.monetary);
  const ringkasanSegmen = {
    CHAMPION: customers.filter((c) => c.segmen === 'CHAMPION').length,
    LOYAL: customers.filter((c) => c.segmen === 'LOYAL').length,
    AT_RISK_CHURN: customers.filter((c) => c.segmen === 'AT_RISK_CHURN').length,
    DORMANT: customers.filter((c) => c.segmen === 'DORMANT').length,
  };

  return {
    tanggalAcuan: String(nowIso).slice(0, 10),
    totalCustomer: customers.length,
    ringkasanSegmen,
    customers,
  };
}


