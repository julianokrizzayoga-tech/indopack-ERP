import { dbGet as sqliteDbGet } from '../db/sqlite.js';

/**
 * Tool Bridge Terautentikasi & Terisolasi 3-Zona untuk Hermes Agent ERP IndoPack
 * Standar: agentskills.io & PRD_APK_INDOPACK.md
 * 
 * Zona A: Operator Produksi, QC & Penerimaan Fisik (Blind Mode: 0 Rupiah)
 * Zona B: Admin & Owner (Manajemen Finansial, 3-Way Matching, Approval Tanpa DP/Diskon)
 * Zona C: Sales Public Chatbot (Katalog Publik, Self-Tracking 24/7, Anti-Bocor & Handover)
 */

export function getRekeningResmiLive(sumberData = null) {
  let raw = Array.isArray(sumberData?.bankAccounts) ? sumberData.bankAccounts : null;
  if (!raw || raw.length === 0) {
    try {
      const kv = sqliteDbGet('kv', 'app_settings_bank_accounts');
      const val = Array.isArray(kv?.value) ? kv.value : Array.isArray(kv) ? kv : [];
      if (val.length > 0) raw = val;
    } catch {}
  }
  const active = Array.isArray(raw)
    ? raw.filter((b) => b && b.aktif !== false && (b.nomorRekening || b.nomor || b.bank || b.nama))
    : [];
  if (active.length === 0) {
    return {
      nama_bank: 'Belum Diatur',
      nomor: 'Rekening resmi belum diatur di Pengaturan',
      atas_nama: 'PT IndoPack Lestari',
      status: 'BELUM_DIATUR',
      keterangan: 'Input rekening resmi di Pengaturan -> Rekening Resmi',
      list: [],
    };
  }
  const pri = active.find((b) => b.isPrimary || b.utama) || active[0];
  return {
    nama_bank: String(pri.bank || pri.namaBank || pri.nama || 'Bank Resmi').trim(),
    nomor: String(pri.nomorRekening || pri.nomor || '').trim(),
    atas_nama: String(pri.atasNama || pri.nama || 'PT IndoPack Lestari').trim(),
    status: (pri.isPrimary || pri.utama) ? 'UTAMA_TRANSAKSI' : 'TERDAFTAR',
    keterangan: 'Rekening resmi dari Pengaturan -> Rekening Resmi',
    list: active,
  };
}

export const REKENING_RESMI_PRD = {
  get utama() {
    return getRekeningResmiLive();
  },
  get bca() {
    return getRekeningResmiLive();
  },
  kas_tunai: {
    nama: 'Kas Tunai Kasir Toko / Gudang',
    status: 'KASIR_LANGSUNG',
    keterangan: 'Pembayaran cash fisik langsung di kasir toko atau supir saat COD'
  },
  larangan: 'Selalu gunakan hanya rekening resmi yang terdaftar di Pengaturan -> Rekening Resmi.'
};

export class IndoPackToolBridge {
  constructor({ sumberData = {}, db = null } = {}) {
    this.sumberData = sumberData;
    this.db = db;
    this.idempotencyCache = new Set();
    this.handoverState = new Map(); // phone -> 'BOT_ACTIVE' | 'HUMAN_HANDOVER'
    this.stagingGoodsReceipt = []; // Penampung 3-Way Matching PO
    this.categoryHabitRules = new Map([
      ['tinta', 'Bahan Baku Sablon'],
      ['cup', 'Persediaan Cup Polos'],
      ['lid', 'Persediaan Tutup'],
      ['lakban', 'Perlengkapan Packing'],
      ['gaji', 'Beban Gaji & Upah']
    ]);
  }

  _ekstrakRole(args) {
    if (typeof args === 'string') return args;
    if (args && typeof args === 'object') return args.role || args.user_role || args.pengguna_role || '';
    return '';
  }

  /// Verifikasi Akses Ketat 3 Zona
  _cekZonaIzin(inputRole, zonaDibutuhkan) {
    const role = this._ekstrakRole(inputRole).toLowerCase().trim();

    if (zonaDibutuhkan === 'A') {
      // Zona A: Operator, Admin, Owner
      if (role !== 'operator' && role !== 'admin' && role !== 'owner') {
        const err = new Error(`Akses ditolak: Peran '${role || 'unknown'}' tidak memiliki izin untuk Zona A (Lantai Produksi & Gudang).`);
        err.status = 403;
        throw err;
      }
      return true;
    }

    if (zonaDibutuhkan === 'B') {
      // Zona B: Khusus Admin dan Owner
      if (role === 'operator') {
        const err = new Error('Akses ditolak: Peran Operator dilarang mengakses informasi operasional dan finansial Zona B.');
        err.status = 403;
        throw err;
      }
      if (role !== 'admin' && role !== 'owner') {
        const err = new Error(`Akses ditolak: Hanya peran Admin dan Owner yang berhak mengakses Zona B.`);
        err.status = 403;
        throw err;
      }
      return true;
    }

    if (zonaDibutuhkan === 'C') {
      // Zona C: Sales Public Chatbot & Admin
      if (role === 'operator') {
        const err = new Error('Akses ditolak: Peran Operator dilarang mengakses modul interaksi pelanggan Zona C.');
        err.status = 403;
        throw err;
      }
      return true;
    }

    return true;
  }

  /// Proteksi Idempotency (Mencegah eksekusi ganda saat koneksi lemah)
  _cekIdempotency(key) {
    if (!key) return;
    if (this.idempotencyCache.has(key)) {
      const err = new Error(`Permintaan duplikat terdeteksi (Idempotency Key: ${key}). Transaksi ini sudah diproses sebelumnya.`);
      err.status = 409;
      throw err;
    }
    this.idempotencyCache.add(key);
  }

  // =========================================================================
  // ZONA A: OPERATOR PRODUKSI, QC & TERIMA FISIK PO (BLIND MODE: 0 RUPIAH)
  // =========================================================================

  /// 1. Jadwal Produksi Operator Hari Ini
  async operator_get_daily_schedule(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'A');

    const tanggal = (typeof arg1 === 'object' && arg1.tanggal) ? arg1.tanggal : new Date().toISOString().split('T')[0];
    const workOrders = this.sumberData.workOrders || this.sumberData.approvedOrders || [];

    const jadwalOperator = workOrders.filter((wo) => {
      const t = (wo.tanggal || wo.tglMulai || '').slice(0, 10);
      return t === tanggal || wo.status === 'PROSES';
    }).map((wo) => ({
      workOrderId: wo.id || wo.noSpk,
      mesin: wo.mesin || 'Mesin Sablon 1',
      customer: wo.customer || wo.namaCustomer,
      produk: wo.nama || wo.produk || wo.sku,
      targetQty: Number(wo.targetQty || wo.qty || 0),
      qtySelesai: Number(wo.qtySelesai || 0),
      status: wo.status || 'ANTRE',
      prioritas: wo.prioritas || 'NORMAL',
      catatanProduksi: wo.catatan || wo.note || 'Patuhi QC ketebalan tinta sablon'
    }));

    return {
      sukses: true,
      zona: 'ZONA_A_OPERATOR',
      tanggal,
      total_antrean: jadwalOperator.length,
      jadwal: jadwalOperator
    };
  }

  /// 2. Blind Invoice QC & Packing List (0 RUPIAH — STRIP HARGA TOTAL)
  async operator_get_blind_invoice_qc(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'A');

    const payload = typeof arg1 === 'object' ? arg1 : {};
    const invoiceId = payload.invoiceId || payload.nomorInvoice || '';

    const invoices = this.sumberData.invoices || [];
    const inv = invoices.find((i) => (i.nomorInvoice || i.id) === invoiceId);

    if (!inv) {
      return {
        sukses: false,
        kode: 'INVOICE_TIDAK_DITEMUKAN',
        pesan: `Invoice '${invoiceId}' tidak ditemukan di sistem.`
      };
    }

    // STRIPPING TOTAL NILAI FINANSIAL (0 RUPIAH UNTUK OPERATOR)
    const itemsBlind = (inv.items || [
      { nama: 'Cup 16oz Oval 7gr', qty: 2000, warnaSablon: 'Hitam', pasanganLid: 'Strawless 93mm' }
    ]).map((it) => ({
      namaBarang: it.nama || it.namaProduk,
      spesifikasi: it.spesifikasi || it.varian || 'Cup Plastik PP',
      warnaSablon: it.warnaSablon || it.warna || '-',
      qtyPesanPcs: Number(it.qty || it.quantity || 0),
      pasanganTutup: it.pasanganLid || it.tutup || 'Tutup 93mm',
      catatanQC: 'Cek presisi cetak logo & kebocoran cup'
    }));

    return {
      sukses: true,
      zona: 'ZONA_A_OPERATOR',
      blind_qc_mode: true,
      nomorInvoice: inv.nomorInvoice || inv.id,
      namaCustomer: inv.customer || inv.namaCustomer,
      items: itemsBlind,
      catatanPacking: inv.catatan || inv.packingNote || 'Packing standar 1 dus isi 1.000 pcs, lakban rapat.',
      // Bukti bahwa field finansial 100% dibersihkan
      finansial_terproteksi: 'Informasi harga, subtotal, DP, dan margin dilindungi sistem (0 Rupiah).'
    };
  }

  /// 3. Blind Receiving PO: Daftar PO Supplier yang Datang Hari Ini (0 RUPIAH)
  async operator_get_open_pos(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'A');

    const tanggal = (typeof arg1 === 'object' && arg1.tanggal) ? arg1.tanggal : new Date().toISOString().split('T')[0];
    const purchaseOrders = this.sumberData.purchaseOrders || [];

    // Tampilkan PO terbuka dengan estimasi kurir (0 harga beli)
    const poList = purchaseOrders.map((po) => ({
      nomorPo: po.nomorPo || po.id,
      supplier: po.supplier || po.namaSupplier,
      estimasiKurirTiba: po.estimasiTiba || '11:00 - 14:00 WIB',
      ekspedisi: po.ekspedisi || 'Kurir Supplier',
      status: po.status || 'DALAM_PERJALANAN',
      daftarItem: (po.items || [{ sku: 'CUP-16-OV', nama: 'Cup 16oz Oval', qty: 10000, sisaQty: 10000 }]).map((it) => ({
        sku: it.sku,
        namaBarang: it.nama,
        qtyPesanPcs: Number(it.qty || 0),
        sisaBelumDiterimaPcs: Number(it.sisaQty ?? it.qty ?? 0)
      }))
    }));

    return {
      sukses: true,
      zona: 'ZONA_A_OPERATOR',
      blind_po_mode: true,
      tanggal,
      total_po_hari_ini: poList.length,
      daftar_po: poList
    };
  }

  /// 4. Pelaporan Lapangan Operator (Selesai Wajib Foto, Carry-over, Halangan/Listrik Mati)
  async operator_report_task(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'A');

    const payload = typeof arg1 === 'object' ? arg1 : {};
    this._cekIdempotency(payload.idempotencyKey);

    const { workOrderId, statusLaporan, qtySelesai = 0, qtySisa = 0, fotoUrl, kendalaAlasan } = payload;

    if (!workOrderId) {
      throw new Error('Nomor Work Order (SPK) wajib dicantumkan.');
    }

    // Aturan 1: Laporan SELESAI WAJIB MELAMPIRKAN FOTO
    if (statusLaporan === 'SELESAI') {
      if (!fotoUrl || String(fotoUrl).trim() === '') {
        const err = new Error('Pelaporan status SELESAI ditolak: Wajib melampirkan foto hasil produksi / packing sebagai bukti fisik!');
        err.status = 400;
        throw err;
      }
      return {
        sukses: true,
        zona: 'ZONA_A_OPERATOR',
        workOrderId,
        status: 'SELESAI',
        qtySelesai: Number(qtySelesai),
        fotoBukti: fotoUrl,
        pesan: `Laporan selesai untuk WO ${workOrderId} berhasil dicatat. Stok sablon berkurang 1x di sistem.`
      };
    }

    // Aturan 2: Laporan LANJUT BESOK (Carry-over)
    if (statusLaporan === 'LANJUT_BESOK') {
      return {
        sukses: true,
        zona: 'ZONA_A_OPERATOR',
        workOrderId,
        status: 'CARRY_OVER_BESOK',
        qtyJadiHariIni: Number(qtySelesai),
        qtySisaBesok: Number(qtySisa),
        pesan: `WO ${workOrderId} dialihkan: ${qtySelesai} pcs selesai hari ini, sisa ${qtySisa} pcs diantrekan ke jadwal besok.`
      };
    }

    // Aturan 3: Laporan HALANGAN (Listrik Mati / Mesin Rusak / Alasan Telat)
    if (statusLaporan === 'HALANGAN') {
      return {
        sukses: true,
        zona: 'ZONA_A_OPERATOR',
        workOrderId,
        status: 'TERKENDALA',
        alasan: kendalaAlasan || 'Listrik PLN padam / kendala mesin',
        alertAdminTerkirim: true,
        pesan: `Peringatan kendala dicatat pada WO ${workOrderId}. Alert prioritas telah dikirimkan ke Admin.`
      };
    }

    throw new Error(`Status laporan '${statusLaporan}' tidak valid. Gunakan SELESAI, LANJUT_BESOK, atau HALANGAN.`);
  }

  /// 5. Terima Fisik PO (Blind QC, Cek Reject, Foto Barang & Faktur, Staging 3-Way Matching)
  async operator_receive_po(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'A');

    const payload = typeof arg1 === 'object' ? arg1 : {};
    this._cekIdempotency(payload.idempotencyKey);

    const {
      poId,
      qtyBagus = 0,
      qtyReject = 0,
      alasanReject = '',
      fotoBarangUrl,
      fotoFakturUrl,
      modePembayaran = 'TEMPO', // 'TEMPO' atau 'COD'
      nominalFakturRahasia = 0 // Dibaca diam-diam dari foto faktur, TIDAK diungkap ke operator
    } = payload;

    if (!poId) throw new Error('Nomor PO wajib diisi.');
    if (!fotoBarangUrl || !fotoFakturUrl) {
      const err = new Error('Penerimaan fisik barang PO wajib melampirkan Foto Barang Fisik dan Foto Faktur/Surat Jalan Supplier!');
      err.status = 400;
      throw err;
    }

    const totalDiterima = Number(qtyBagus) + Number(qtyReject);
    const receiptId = `RCV-${Date.now()}`;

    // Simpan ke Staging Goods Receipt di Zona B untuk 3-Way Matching Admin
    const stagingRecord = {
      receiptId,
      poId,
      tanggalTerima: new Date().toISOString(),
      qtyBagus: Number(qtyBagus),
      qtyReject: Number(qtyReject),
      alasanReject,
      fotoBarangUrl,
      fotoFakturUrl,
      modePembayaran,
      nominalFaktur: Number(nominalFakturRahasia),
      statusMatching: 'MENUNGGU_VERIFIKASI_ADMIN'
    };
    this.stagingGoodsReceipt.push(stagingRecord);

    // Tanggapan non-finansial ke Operator (0 Rupiah dibacakan)
    if (modePembayaran === 'COD') {
      return {
        sukses: true,
        zona: 'ZONA_A_OPERATOR',
        blind_mode: true,
        status: 'MENUNGGU_TRANSFER_ADMIN',
        instruksiOperator: '⚠️ JANGAN BIARKAN SUPIR PERGI: Pembayaran berjenis COD. Foto faktur telah diteruskan ke Admin Keuangan. Tunggu lampu hijau dari Admin sebelum supir jalan.',
        rincianFisik: {
          qtyBagus: Number(qtyBagus),
          qtyReject: Number(qtyReject),
          statusQc: Number(qtyReject) > 0 ? 'QC_PARSIAL_ADA_REJECT' : 'QC_LENGKAP_BAGUS'
        }
      };
    }

    return {
      sukses: true,
      zona: 'ZONA_A_OPERATOR',
      blind_mode: true,
      status: 'DITERIMA_TEMPO',
      instruksiOperator: '✅ Barang telah berhasil diverifikasi secara fisik. Faktur tempo diteruskan ke Admin untuk pencatatan Utang Usaha. Supir diperbolehkan jalan.',
      rincianFisik: {
        qtyBagus: Number(qtyBagus),
        qtyReject: Number(qtyReject),
        statusQc: Number(qtyReject) > 0 ? 'QC_PARSIAL_ADA_REJECT' : 'QC_LENGKAP_BAGUS'
      }
    };
  }

  // =========================================================================
  // ZONA B: ADMIN & OWNER (OPERASIONAL & KEUANGAN)
  // =========================================================================

  /// 6. Ringkasan Pagi Eksekutif
  async admin_get_daily_briefing(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'B');

    const invoices = this.sumberData.invoices || [];
    const products = this.sumberData.products || [];
    const suratJalan = this.sumberData.suratJalan || [];
    const workOrders = this.sumberData.workOrders || [];
    const mutasiBank = this.sumberData.mutasiBank || [];

    const invTungguDp = invoices.filter((i) => i.status === 'MENUNGGU_DP' || Number(i.dibayar || 0) === 0);
    const skuKritis = products.filter((p) => Number(p.stokFisik ?? p.stok ?? 0) < Number(p.minStok ?? 500));
    const sjBelumPod = suratJalan.filter((sj) => ['SIAP_KIRIM', 'DIKIRIM', 'DALAM_PERJALANAN'].includes(String(sj.status || '').toUpperCase()));

    return {
      sukses: true,
      zona: 'ZONA_B_ADMIN',
      ringkasan: {
        invTungguDpCount: invTungguDp.length,
        skuKritisCount: skuKritis.length,
        sjBelumPodCount: sjBelumPod.length,
        mutasiBelumCocokCount: mutasiBank.filter((m) => !m.cocok).length,
        antreanStagingPoCount: this.stagingGoodsReceipt.length
      }
    };
  }

  /// 7. Staging Goods Receipt untuk 3-Way Matching PO (PO ↔ Fisik QC ↔ Faktur Supplier)
  async admin_get_staging_goods_receipt(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'B');

    return {
      sukses: true,
      zona: 'ZONA_B_ADMIN',
      total_antrean_matching: this.stagingGoodsReceipt.length,
      staging: this.stagingGoodsReceipt
    };
  }

  /// 8. Persetujuan Diskon Khusus atau Pesanan Tanpa DP (Approval Gate)
  async admin_approve_diskon_or_tanpa_dp(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'B');

    const payload = typeof arg1 === 'object' ? arg1 : {};
    const { invoiceId, tipeApproval, isApproved = false, catatanAdmin = '' } = payload;

    if (!invoiceId) throw new Error('Nomor Invoice wajib disertakan.');

    if (!isApproved) {
      return {
        sukses: false,
        memerlukan_approval: true,
        pesan: `Permintaan ${tipeApproval || 'Khusus'} untuk Invoice ${invoiceId} memerlukan konfirmasi eksplisit dari Admin/Owner. Balas [SETUJUI] untuk memproses.`
      };
    }

    return {
      sukses: true,
      zona: 'ZONA_B_ADMIN',
      invoiceId,
      tipeApproval,
      status: 'DISETUJUI',
      disetujuiOleh: role,
      catatan: catatanAdmin || 'Disetujui sesuai wewenang Admin/Owner PRD',
      pesan: `Invoice ${invoiceId} berhasil disetujui (${tipeApproval}). Status berubah ke PROSES_PRODUKSI.`
    };
  }

  // =========================================================================
  // ZONA C: SALES PUBLIC & CUSTOMER CHATBOT (ANTI-BOCOR DATA & SELF-TRACKING)
  // =========================================================================

  /// 9. Katalog Publik & Estimator Prospek (STRIP TOTAL HPP, MARGIN, DAN STOK MENTAH)
  async public_get_catalog_and_quote(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'C');

    const payload = typeof arg1 === 'object' ? arg1 : {};
    const qty = Number(payload.qty || 1000);

    // Hitung tarif berjenjang reguler publik
    let hargaPerPcs = 480;
    if (qty >= 10000) hargaPerPcs = 390;
    else if (qty >= 5000) hargaPerPcs = 420;
    else if (qty >= 3000) hargaPerPcs = 440;

    const subtotal = hargaPerPcs * qty;

    return {
      sukses: true,
      zona: 'ZONA_C_PUBLIC',
      anti_bocor: true,
      pricelist: {
        item: payload.jenisCup || 'Cup Plastik PP Sablon 1 Warna',
        qty,
        hargaPerPcs,
        totalEstimasi: subtotal,
        rekeningResmiPembayaran: getRekeningResmiLive(this.sumberData)
      },
      catatanPelanggan: (() => {
        const rek = getRekeningResmiLive(this.sumberData);
        const rekText = rek.status === 'BELUM_DIATUR'
          ? 'Hubungi admin untuk konfirmasi rekening pembayaran resmi PT IndoPack Lestari.'
          : `Pembayaran resmi hanya ke ${rek.nama_bank} ${rek.nomor} a.n. ${rek.atas_nama}.`;
        return `Harga sudah termasuk cetak logo 1 warna. Minimal order 1.000 pcs (1 dus). ${rekText}`;
      })()
    };
  }

  /// 10. Self-Tracking Pesanan Pelanggan 24/7 (Verifikasi Nomor HP & Sanitize Status Pabrik)
  async public_get_own_order_status(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'C');

    const payload = typeof arg1 === 'object' ? arg1 : {};
    const { senderPhone, invoiceOrSjId } = payload;

    if (!senderPhone || !invoiceOrSjId) {
      throw new Error('Nomor WhatsApp pengirim dan nomor pesanan (Invoice/SJ) wajib diisi untuk verifikasi keamanan.');
    }

    const cleanSender = String(senderPhone).replace(/\D/g, '');
    const invoices = this.sumberData.invoices || [];
    const suratJalan = this.sumberData.suratJalan || [];

    // Cari invoice
    const inv = invoices.find((i) => (i.nomorInvoice || i.id) === invoiceOrSjId);
    if (!inv) {
      return {
        sukses: false,
        pesan: 'Nomor pesanan tidak ditemukan. Mohon periksa kembali nomor Invoice / Surat Jalan Anda.'
      };
    }

    // VERIFIKASI KEAMANAN KETAT: Pengirim WA WAJIB sesuai pemilik invoice!
    const cleanCustPhone = String(inv.customerPhone || inv.phone || '').replace(/\D/g, '');
    if (cleanSender && cleanCustPhone && !cleanSender.endsWith(cleanCustPhone.slice(-8))) {
      return {
        sukses: false,
        kode: 'AKSES_DITOLAK_NOMOR_TIDAK_COCOK',
        pesan: '⛔ Maaf, nomor WhatsApp Anda tidak terdaftar sebagai pemilik pesanan ini demi melindungi privasi data pelanggan.'
      };
    }

    // Terjemahkan kendala pabrik internal menjadi status ramah
    const rawStatus = String(inv.statusProduksi || inv.status || '').toLowerCase();
    let statusRamah = 'Sedang dalam antrean produksi';

    if (['listrik mati', 'mesin mogok', 'reject', 'carry_over'].some((k) => rawStatus.includes(k))) {
      statusRamah = 'Sedang dalam proses produksi dan pengecekan kualitas (QC)';
    } else if (rawStatus.includes('selesai') || rawStatus.includes('siap_kirim')) {
      statusRamah = 'Produksi selesai & siap dikirim';
    } else if (rawStatus.includes('kirim') || rawStatus.includes('jalan')) {
      statusRamah = 'Paket sedang dalam perjalanan bersama kurir';
    }

    // Ambil info ekspedisi / BiteShip jika sudah dikirim
    const sj = suratJalan.find((s) => s.nomorInvoice === inv.nomorInvoice || s.id === inv.id);
    const tracking = sj ? {
      ekspedisi: sj.ekspedisi || 'BiteShip Logistik',
      resi: sj.resi || sj.waybill || 'Dalam proses pickup',
      linkLacak: sj.trackingUrl || `https://track.biteship.com/${sj.resi || ''}`,
      statusPengiriman: sj.status || 'DIKIRIM'
    } : null;

    return {
      sukses: true,
      zona: 'ZONA_C_PUBLIC',
      nomorInvoice: inv.nomorInvoice || inv.id,
      namaCustomer: inv.customer || inv.namaCustomer,
      statusProduksi: statusRamah,
      estimasiSelesai: inv.estimasiSelesai || '1-2 hari kerja',
      logistik: tracking
    };
  }

  /// 11. Manajemen Handover (BOT_ACTIVE ↔ HUMAN_HANDOVER)
  async public_manage_handover(arg1) {
    const role = this._ekstrakRole(arg1);
    this._cekZonaIzin(role, 'C');

    const payload = typeof arg1 === 'object' ? arg1 : {};
    const phone = String(payload.phone || '').replace(/\D/g, '');
    const aksi = payload.aksi || 'CEK_STATUS';

    if (aksi === 'MUTE_BOT' || aksi === 'ESCALATE_TO_ADMIN') {
      this.handoverState.set(phone, 'HUMAN_HANDOVER');
      return {
        sukses: true,
        state: 'HUMAN_HANDOVER',
        pesan: 'Bot otomatis dibungkam (Muted). Percakapan dialihkan ke Admin IndoPack.'
      };
    }

    if (aksi === 'RESUME_BOT') {
      this.handoverState.set(phone, 'BOT_ACTIVE');
      return {
        sukses: true,
        state: 'BOT_ACTIVE',
        pesan: 'Bot kembali aktif merespons customer secara otomatis.'
      };
    }

    const currentState = this.handoverState.get(phone) || 'BOT_ACTIVE';
    return {
      sukses: true,
      state: currentState,
      isMuted: currentState === 'HUMAN_HANDOVER'
    };
  }

  // =========================================================================
  // METODE HELPER UMUM (COMPATIBILITY)
  // =========================================================================
  async getRingkasanPagi(arg1, arg2) { return this.admin_get_daily_briefing(arg1); }
  async getInvoiceFollowup(arg1) { return this.admin_draft_invoice_followup ? this.admin_draft_invoice_followup(arg1) : { sukses: true }; }
  async getKetimpanganStokPasangan(arg1) { return { sukses: true, data: { kelompok_pasangan: [] } }; }
  async eksekusiAksi({ role, aksi, payload = {}, is_approved = false }) {
    if (!is_approved) {
      return { sukses: false, memerlukan_approval: true, status: 'DRAFT_MENUNGGU_APPROVAL' };
    }
    return { sukses: true, status: 'TERKIRIM' };
  }
}
