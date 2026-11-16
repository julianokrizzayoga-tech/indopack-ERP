// ignore_for_file: constant_identifier_names
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;

import 'akuntansi.dart';
import 'batas_kredit.dart';
import 'auth_manager.dart';
import 'change_log.dart';
import 'entities.dart';
import 'excel_service.dart' show PerubahanHarga, cocokTutup;
import 'firestore_sync_manager.dart';
import 'helpers.dart';
import 'impor_indopack.dart' show ImporIndopack, stokSudahKeluarPembukaan, tanpaProduksiPembukaan;
import 'jadwal_produksi.dart';
import 'kemas.dart';
import 'menunggu_barang.dart';
import 'catat_galat.dart';
import 'opname.dart';
import 'diskon.dart';
import 'harga_supplier.dart' as hs;
import 'hpp_baris.dart';
import 'jadwal_tentatif.dart';
export 'pecah_tugas.dart';
export 'perlu_tindakan.dart';
import 'mutasi_bank.dart';
export 'mutasi_bank.dart';
import 'selisih_faktur.dart';
import 'status_pesanan.dart';
import 'tutup_buku.dart';
import 'tindak_lanjut.dart';
import 'ongkir.dart' show Kemasan, KinerjaKurir, bacaKemasan, kunciKurir, tulisKemasan;

// ----------------------------------------------------
// DOMAIN DATA CLASSES
// ----------------------------------------------------

class RestockResult {
  final int totalProcessed;
  final int updatedCount;
  final int createdCount;
  final List<String> errorList;

  const RestockResult({
    required this.totalProcessed,
    required this.updatedCount,
    required this.createdCount,
    required this.errorList,
  });
}

class InvoiceWithDetails {
  final InvoiceEntity invoice;
  final CustomerEntity? customer;
  final List<InvoiceItemEntity> items;
  final List<PaymentEntity> payments;
  final SuratJalanEntity? suratJalan;
  final double totalPaid;
  final double remainingBalance;
  final String paymentStatus;

  const InvoiceWithDetails({
    required this.invoice,
    required this.customer,
    required this.items,
    required this.payments,
    required this.suratJalan,
    required this.totalPaid,
    required this.remainingBalance,
    required this.paymentStatus,
  });
}

class DashboardMetrics {
  final double totalOmset;
  final double omsetLunas;
  final double omsetBelumLunas;
  final int totalInvoices;
  final int totalInvoicesLunas;
  final int totalInvoicesBelumLunas;
  final int totalItemTerjual;
  final int totalCustomers;
  final List<(String, int)> topProducts;
  final List<(String, double)> topCustomers;
  final double totalUangMasukInvoice;
  final double totalDPRealMasuk;
  final double totalUangKeluar;
  final double labaCashBasis;
  final double totalPiutang;
  final double totalHutang;
  final double nilaiStokGudang;
  final double totalProfitAccrual;
  final int cupInvoicesCount;
  final int hpInvoicesCount;
  final int cupInvoicesBelumLunas;
  final int hpInvoicesBelumLunas;

  const DashboardMetrics({
    required this.totalOmset,
    required this.omsetLunas,
    required this.omsetBelumLunas,
    required this.totalInvoices,
    required this.totalInvoicesLunas,
    required this.totalInvoicesBelumLunas,
    required this.totalItemTerjual,
    required this.totalCustomers,
    required this.topProducts,
    required this.topCustomers,
    this.totalUangMasukInvoice = 0.0,
    this.totalDPRealMasuk = 0.0,
    this.totalUangKeluar = 0.0,
    this.labaCashBasis = 0.0,
    this.totalPiutang = 0.0,
    this.totalHutang = 0.0,
    this.nilaiStokGudang = 0.0,
    this.totalProfitAccrual = 0.0,
    this.cupInvoicesCount = 0,
    this.hpInvoicesCount = 0,
    this.cupInvoicesBelumLunas = 0,
    this.hpInvoicesBelumLunas = 0,
  });
}

class LabaPesanan {
  final double pendapatan;
  final double hppBarang;
  final double jasaSablon;
  final double ongkirKirim;
  final double feeMarketing;
  final double kerugian;

  const LabaPesanan({
    required this.pendapatan,
    required this.hppBarang,
    required this.jasaSablon,
    required this.ongkirKirim,
    required this.feeMarketing,
    required this.kerugian,
  });

  double get laba =>
      pendapatan - hppBarang - jasaSablon - ongkirKirim - feeMarketing - kerugian;
  double get marginPersen =>
      pendapatan > 0.0 ? laba / pendapatan * 100.0 : 0.0;
}

class Neraca {
  final double kas;
  final double piutang;
  final double persediaan;
  final double utang;
  final double modalDisetor;

  /// Aset di luar kas, piutang, dan persediaan (aset tetap bersih, PPN masukan); hanya terisi dari jurnal.
  final double asetLain;

  const Neraca({
    required this.kas,
    required this.piutang,
    required this.persediaan,
    required this.utang,
    required this.modalDisetor,
    this.asetLain = 0.0,
  });

  double get totalAset => kas + piutang + persediaan + asetLain;
  double get ekuitas => totalAset - utang;
  double get labaDitahan => ekuitas - modalDisetor;
}

class LaporanJurnal {
  final LaporanKeuangan laporan;
  final Map<String, double> saldoAwal;
  final List<JurnalBaru> jurnal;
  final List<CekKonsistensi> cek;

  const LaporanJurnal({
    required this.laporan,
    required this.saldoAwal,
    required this.jurnal,
    required this.cek,
  });
}

class Tindakan {
  final String judul;
  final String keterangan;
  final int jumlah;
  final String rute;

  const Tindakan({
    required this.judul,
    required this.keterangan,
    required this.jumlah,
    required this.rute,
  });

  /// Urutan kerja harian (Fase 11.9): 0 pagi (ACC, produksi, DP, restock), 1 siang (kirim, tagih, supplier), 2 sore (beban, data).
  int get waktu => switch (rute) {
        'approvals' || 'production' || 'tugas_saya' || 'invoices' || 'stock' || 'stock/restock' => 0,
        'surat_jalan' || 'umur_piutang' || 'hutang_piutang' || 'tindak_lanjut' || 'prospek' || 'penyesuaian_harga' || 'suppliers' || 'cocok_pembelian' => 1,
        _ => 2,
      };

  static const namaWaktu = ['Pagi', 'Siang', 'Sore'];
}

class RincianHpp {
  final String sumber;
  final double modalCup;
  final double modalTutup;
  final double modalSablon;
  final double feeMarketing;
  final double ongkirKirim;
  final double diskon;
  final double biayaLain;
  final double? hargaJual;
  final double bahan;
  final double targetMargin;

  /// Dari belanja bulan lalu (biayaBahanBulanan): tinta/cat per pcs disablon, plastik/lakban per pcs dikirim.
  final double bahanSablon, bahanKemas;

  const RincianHpp({
    required this.sumber,
    required this.modalCup,
    required this.modalTutup,
    required this.modalSablon,
    required this.feeMarketing,
    required this.ongkirKirim,
    required this.diskon,
    required this.biayaLain,
    required this.hargaJual,
    this.bahan = 0.0,
    this.targetMargin = TARGET_MARGIN_BAWAAN,
    this.bahanSablon = 0.0,
    this.bahanKemas = 0.0,
  });

  double get total =>
      // Aturan owner (sama dengan Excel Master List): diskon ke customer = biaya, jadi menambah modal.
      // Taksiran bahan sablon dan bahan kemas bulanan tidak masuk modal (ikut biaya operasional di beban produksi 6500).
      modalCup + modalTutup + modalSablon + feeMarketing + ongkirKirim + biayaLain + bahan + diskon;
  double? get marginPersen =>
      (hargaJual != null && hargaJual! > 0.0) ? (hargaJual! - total) / hargaJual! * 100.0 : null;
  double get hargaSaran => (total / (1 - targetMargin / 100.0) / 5.0).ceilToDouble() * 5.0;
  bool get dibawahTarget => marginPersen != null && marginPersen! < targetMargin - 0.05;
}

/// Harga customer yang margin-nya di bawah target karena HPP terbaru (Fase 11.4).
class PenyesuaianHarga {
  const PenyesuaianHarga({
    required this.customerId,
    required this.kodeBarang,
    required this.harga,
    required this.hpp,
    required this.target,
    required this.hargaSaran,
  });
  final String customerId, kodeBarang;
  final double harga, hpp, target, hargaSaran;

  double get marginPersen => harga > 0 ? (harga - hpp) / harga * 100 : 0;
}

/// Kinerja supplier (Odoo: vendor evaluation): tepat waktu, reject QC saat diterima, lead time.
class SkorSupplier {
  const SkorSupplier({required this.poDiterima, this.tepatWaktuPersen, this.rejectPersen, this.leadTimeHari});
  final int poDiterima;
  final double? tepatWaktuPersen, rejectPersen, leadTimeHari;

  String get ringkas => [
        if (tepatWaktuPersen != null) '${tepatWaktuPersen!.round()}% tepat waktu',
        if (rejectPersen != null) 'reject ${rejectPersen!.toStringAsFixed(1).replaceAll('.', ',')}%',
        if (leadTimeHari != null) '±${leadTimeHari!.round()} hari',
      ].join(' · ');
}

class AnalisisCustomer {
  final String customerId;
  final String nama;
  final int jumlahPesanan;
  final double omzet;
  final double laba;
  final double? rataHariBayar;
  final double piutang;

  const AnalisisCustomer({
    required this.customerId,
    required this.nama,
    required this.jumlahPesanan,
    required this.omzet,
    required this.laba,
    this.rataHariBayar,
    required this.piutang,
  });

  double? get marginPersen => omzet > 0.0 ? laba / omzet * 100.0 : null;
}

class PiutangCustomer {
  final String customerId;
  final String nama;
  final String? phone;
  final double belumJatuhTempo;
  final double telat1sd30;
  final double telat31sd60;
  final double telatLebih60;
  final int hariTerlamaTelat;
  final List<(String, String, double)> tagihan;

  const PiutangCustomer({
    required this.customerId,
    required this.nama,
    this.phone,
    required this.belumJatuhTempo,
    required this.telat1sd30,
    required this.telat31sd60,
    required this.telatLebih60,
    required this.hariTerlamaTelat,
    required this.tagihan,
  });

  double get total => belumJatuhTempo + telat1sd30 + telat31sd60 + telatLebih60;
}

class SaranRestock {
  final String kodeBarang;
  final String namaBarang;
  final int stok;
  final int masukPo;
  final int min;
  final int maks;
  final int qtySaran;
  final String? supplier;
  final String kodeBeli;
  final double hargaBeli;

  /// Rata-rata hari pesan sampai diterima dari supplier ini (null bila belum ada PO diterima).
  final double? leadTimeHari;

  /// PO paling lambat dikirim supaya cup datang sebelum produksi pesanan yang menunggu (null = tidak mendesak).
  final DateTime? pesanPalingLambat;

  const SaranRestock({
    required this.kodeBarang,
    required this.namaBarang,
    required this.stok,
    required this.masukPo,
    required this.min,
    required this.maks,
    required this.qtySaran,
    this.supplier,
    required this.kodeBeli,
    required this.hargaBeli,
    this.leadTimeHari,
    this.pesanPalingLambat,
  });
}

/// Cup reject produksi yang dibeli dari satu supplier (bahan klaim).
class RejectSupplier {
  final String supplier;
  int qty = 0;
  double nilai = 0.0;
  final Map<String, int> alasan = {};

  RejectSupplier(this.supplier);
}

class JatuhTempoRingkas {
  final int hutangJumlah;
  final double hutangTotal;
  final int piutangJumlah;
  final double piutangTotal;

  const JatuhTempoRingkas({
    required this.hutangJumlah,
    required this.hutangTotal,
    required this.piutangJumlah,
    required this.piutangTotal,
  });
}

class HargaSupplierBarang {
  final String kodeBarang;
  final String namaBarang;
  final String supplier;
  final double hargaBeli;
  final double diskonPersen;
  final double ongkirPerPcs;
  final String tanggal;
  final double? rejectPersen;

  /// Harga bersih per pcs bagus: (harga setelah diskon + ongkir/pcs) dibagi faktor lolos QC.
  final double hargaBersih;

  HargaSupplierBarang({
    required this.kodeBarang,
    required this.namaBarang,
    required this.supplier,
    required this.hargaBeli,
    this.diskonPersen = 0.0,
    required this.ongkirPerPcs,
    required this.tanggal,
    this.rejectPersen,
    this.penawaranSampai,
    double? hargaBersih,
  }) : hargaBersih = hargaBersih ??
            hs.hargaBersih(
              harga: hargaBeli,
              diskonPersen: diskonPersen,
              ongkirPerPcs: ongkirPerPcs,
              rejectPersen: rejectPersen,
            );

  /// Harga dari penawaran supplier yang berlaku sampai tanggal ini (null = dari PO / master).
  final String? penawaranSampai;

  double get hargaSampaiGudang => hargaBeli * (1 - diskonPersen / 100) + ongkirPerPcs;

  /// Biaya per pcs yang lolos QC: harga sampai gudang dibagi bagian yang tidak di-reject supplier.
  /// Rp 400 dengan reject 5 % = Rp 421, lebih mahal dari Rp 410 tanpa reject.
  double get hargaEfektif => hargaBersih;
}

class VendorSummary {
  final List<PurchaseOrderEntity> pos;
  final List<HargaBarangVendor> hargaTerakhir;
  final double totalPembelian;
  final double utangBelumLunas;

  const VendorSummary({
    required this.pos,
    required this.hargaTerakhir,
    required this.totalPembelian,
    required this.utangBelumLunas,
  });
}

class SelisihPembelian {
  final String poId;
  final String nomorPO;
  final String supplier;
  final List<String> masalah;

  const SelisihPembelian({
    required this.poId,
    required this.nomorPO,
    required this.supplier,
    required this.masalah,
  });
}

class StokLambat {
  final String kodeBarang;
  final String namaBarang;
  final int stok;
  final double nilai;
  final int? hariDiam;

  const StokLambat({
    required this.kodeBarang,
    required this.namaBarang,
    required this.stok,
    required this.nilai,
    this.hariDiam,
  });
}

class KebiasaanCustomer {
  final String? printSablon;
  final String? warnaSablon;
  final Map<String, double> hargaTerakhir;
  final List<String> barang;

  const KebiasaanCustomer({
    this.printSablon,
    this.warnaSablon,
    required this.hargaTerakhir,
    required this.barang,
  });
}

/// Satu kejadian mesin berhenti (OEE: availability loss).
class Berhenti {
  const Berhenti(this.mulai, this.selesai, this.mesin, this.alasan);
  final int mulai, selesai;
  final String mesin, alasan;
  String get teks => '$mulai|$selesai|$mesin|${alasan.replaceAll('|', '/').replaceAll('\n', ' ')}';
}

/// OEE satu mesin dalam periode; null = belum ada data untuk komponen itu.
class OeeMesin {
  const OeeMesin(this.nama, this.ketersediaan, this.kinerja, this.kualitas, this.jamBerhenti, this.alasan);
  final String nama;
  final double? ketersediaan, kinerja, kualitas;
  final double jamBerhenti;
  final Map<String, double> alasan;
  double? get oee => ketersediaan == null || kinerja == null || kualitas == null ? null : ketersediaan! * kinerja! * kualitas!;
}

/// Kardus satu barang dalam pengiriman: berapa dus, berat, volume (dari data kardus barang).
class KoliBarang {
  const KoliBarang(this.produk, this.qty, this.koli, {this.pack = 0, this.pembagi = 6000});
  final ProductEntity produk;

  /// koli = jumlah dus; pack = pack lepas di luar dus; pembagi = pembagi volumetrik ekspedisi.
  final int qty, koli, pack, pembagi;
  int get pcsPack => math.min(qty, pack * produk.packIsi);
  int get pcsDus => qty - pcsPack;

  /// Berat per pcs (kg); 0 = belum diisi, berat dihitung proporsional dari dus penuh.
  double get _g => produk.beratPerPcs / 1000;

  /// Berat kardus kosong = dus penuh - isi x berat per pcs (Odoo: package base weight).
  double? get kosongDus {
    if (_g <= 0 || produk.uomDusToPcs <= 0) return null;
    final k = produk.dusBerat - produk.uomDusToPcs * _g;
    return k >= 0 ? k : null;
  }

  double? get _kosongPack {
    if (_g <= 0 || produk.packIsi <= 0) return null;
    final k = produk.packBerat - produk.packIsi * _g;
    return k >= 0 ? k : null;
  }

  /// Berat satu dus berisi [pcs]: kardus kosong + isi (dus sisa tetap akurat).
  double beratSatuDus(int pcs) {
    if (produk.uomDusToPcs <= 0) return 0;
    final k = kosongDus;
    return k == null ? produk.dusBerat * pcs / produk.uomDusToPcs : k + pcs * _g;
  }

  double get beratDusKg {
    if (koli == 0 || produk.uomDusToPcs <= 0) return 0;
    final k = kosongDus;
    return k == null ? produk.dusBerat * pcsDus / produk.uomDusToPcs : koli * k + pcsDus * _g;
  }

  double get beratPackKg {
    final k = _kosongPack;
    return k == null ? produk.packBerat * pack : pack * k + pcsPack * _g;
  }

  double get beratKg => beratDusKg + beratPackKg;
  double get volumeCm3 => produk.volumeDusCm3 * koli + produk.volumePackCm3 * pack;

  /// Berat ditagih ekspedisi: tiap dus max(berat, volumetrik) dibulatkan; pack lepas digabung satu paket.
  int get beratTertagih =>
      (koli == 0 ? 0 : beratTagih(math.max(beratDusKg / koli, produk.volumeDusCm3 / pembagi)) * koli) +
      (pack == 0 ? 0 : beratTagih(math.max(beratPackKg, produk.volumePackCm3 * pack / pembagi)));
}

/// Pembulatan berat ekspedisi: desimal di atas 0,3 kg naik, minimal 1 kg (4,9 -> 5; 13,69 -> 14; 1,08 -> 1).
/// shortcut: toleransi 0,3 kg sama untuk semua kurir; jadikan pengaturan bila ada kurir dengan aturan lain.
int beratTagih(double kg) {
  if (kg <= 0) return 0;
  final f = kg.floor();
  return math.max(1, kg - f > 0.3 ? f + 1 : f);
}

class JadwalTask {
  final ProductionTaskEntity task;
  final double jam;
  final JadwalRencana rencana;

  /// Nama mesin (bila mesin lebih dari satu).
  final String? mesin;

  const JadwalTask(this.task, this.jam, this.rencana, {this.mesin});
}

class HasilJadwal {
  final List<JadwalTask> tugas;
  final Map<LocalDate, double> beban;
  final JadwalAturan aturan;

  /// Jumlah mesin aktif: kapasitas harian = jam kerja × jumlah mesin.
  final int jumlahMesin;

  const HasilJadwal(this.tugas, this.beban, this.aturan, {this.jumlahMesin = 1});

  JadwalTask? untuk(String taskId) {
    for (final t in tugas) {
      if (t.task.id == taskId) return t;
    }
    return null;
  }

  double kapasitas(LocalDate tgl) => JadwalProduksi.kapasitas(tgl, aturan) * jumlahMesin;
}

class CekJadwal {
  final LocalDate? selesai;
  final bool telat;
  final double jamKurang;
  final double jamPesanan;
  final List<ProductionTaskEntity> terdampak;

  const CekJadwal({
    this.selesai,
    required this.telat,
    required this.jamKurang,
    required this.jamPesanan,
    required this.terdampak,
  });
}

class SisaSablon {
  final String kodeBarang;
  final String namaBarang;
  final int qty;

  const SisaSablon(this.kodeBarang, this.namaBarang, this.qty);
}

class BarisLaporanProduksi {
  final ProductionTaskEntity task;
  final double jamRencana;
  final double? jamNyata;
  final bool telat;

  const BarisLaporanProduksi(this.task, this.jamRencana, this.jamNyata, this.telat);
}

class LaporanProduksi {
  final List<BarisLaporanProduksi> baris;
  final Map<String, int> alasanTelat;
  final Map<String, int> reject;
  final List<RejectSupplier> rejectSupplier;

  const LaporanProduksi(this.baris, this.alasanTelat, this.reject,
      [this.rejectSupplier = const []]);
}

// ----------------------------------------------------
// IN-MEMORY DATABASE (EQUIVALENT TO ROOM AppDatabase)
// ----------------------------------------------------

/// Email yang sedang login, untuk jejak pencatat transaksi. Kosong kalau belum login.
String? pencatatAktif() {
  final email = FirebaseAuthManager.getCurrentUserEmail().trim().toLowerCase();
  return email.isEmpty || email == 'guest' ? null : email;
}

class InMemorySyncStore implements LocalSyncStore {
  InMemorySyncStore([ChangeLog? log]) : log = log ?? ChangeLog();

  /// Mencatat setiap perubahan tabel (dipakai LocalDb untuk simpan ke HP & kirim ke Firestore).
  final ChangeLog log;

  static T _periksaDanNaikkanVersi<T>(
    int lamaVersi,
    int baruVersi,
    String tabel,
    T baru,
    T Function(int) denganVersi,
  ) {
    if (baruVersi < lamaVersi) {
      throw StateError(
        'Konflik versi $tabel: versi $baruVersi lebih lama dari versi aktif $lamaVersi (stale write prevented).',
      );
    }
    return baruVersi == lamaVersi ? denganVersi(lamaVersi + 1) : baru;
  }

  late final products = TrackedMap<ProductEntity>('products', log);
  late final customers = TrackedMap<CustomerEntity>('customers', log);
  late final invoices = TrackedMap<InvoiceEntity>(
    'invoices',
    log,
    saatTimpa: (lama, baru) => _periksaDanNaikkanVersi(
      lama.versi,
      baru.versi,
      'invoice ${lama.id}',
      baru,
      (v) => baru.copyWith(versi: v),
    ),
  );
  late final invoiceItems = TrackedMap<InvoiceItemEntity>('invoiceItems', log);
  /// Hutang ke supplier dan piutang ke customer menyimpan id master. Mitra sablon, kurir, dan lain-lain tetap teks.
  HutangPiutangEntity _lengkapiPihak(HutangPiutangEntity h) {
    if (h.tipe == 'HUTANG') {
      final supId = h.pihakId ?? suppliers.values.where((s) => s.nama.trim().toLowerCase() == h.pihak.trim().toLowerCase()).firstOrNull?.id;
      if (supId != null) {
        return h.copyWith(pihakId: supId);
      }
    }
    if (h.pihakId != null) return h;
    final nama = h.pihak.trim().toLowerCase();
    final id = h.tipe == 'PIUTANG'
        ? customers.values.where((c) => c.namaCustomer.trim().toLowerCase() == nama).firstOrNull?.id
        : suppliers.values.where((s) => s.nama.trim().toLowerCase() == nama).firstOrNull?.id;
    return id == null ? h : h.copyWith(pihakId: id);
  }

  late final payments = TrackedMap<PaymentEntity>('payments', log, lengkapi: (v) => v.oleh == null ? v.copyWith(oleh: pencatatAktif()) : v);
  late final suratJalans = TrackedMap<SuratJalanEntity>('suratJalans', log, lengkapi: (v) => v.oleh == null ? v.copyWith(oleh: pencatatAktif()) : v);
  late final cashflowTransactions = TrackedMap<CashflowTransactionEntity>('cashflowTransactions', log, lengkapi: (v) => v.oleh == null ? v.copyWith(oleh: pencatatAktif()) : v);
  late final hutangPiutangs = TrackedMap<HutangPiutangEntity>(
    'hutangPiutangs',
    log,
    lengkapi: _lengkapiPihak,
    saatTimpa: (lama, baru) => _periksaDanNaikkanVersi(
      lama.versi,
      baru.versi,
      'hutang/piutang ${lama.id}',
      baru,
      (v) => baru.copyWith(versi: v),
    ),
  );
  late final productionTasks = TrackedMap<ProductionTaskEntity>('productionTasks', log);
  late final suppliers = TrackedMap<SupplierEntity>('suppliers', log);
  late final purchaseOrders = TrackedMap<PurchaseOrderEntity>(
    'purchaseOrders',
    log,
    saatTimpa: (lama, baru) => _periksaDanNaikkanVersi(
      lama.versi,
      baru.versi,
      'PO ${lama.id}',
      baru,
      (v) => baru.copyWith(versi: v),
    ),
  );
  late final purchaseOrderItems = TrackedMap<PurchaseOrderItemEntity>('purchaseOrderItems', log);
  late final returBarangs = TrackedMap<ReturBarangEntity>('returBarangs', log);
  late final jurnals = TrackedMap<JurnalEntity>('jurnals', log);
  late final jurnalBaris = TrackedList<JurnalBarisEntity>('jurnalBaris', log);
  late final prospeks = TrackedMap<ProspekEntity>('prospeks', log);
  late final hppCustomers = TrackedMap<HppCustomerEntity>('hppCustomers', log);
  late final productBoms = TrackedMap<ProductBomEntity>('productBoms', log);
  late final karyawans = TrackedMap<KaryawanEntity>('karyawans', log);
  late final penawaranSuppliers = TrackedMap<PenawaranSupplierEntity>('penawaranSuppliers', log);
  late final aktivitas = TrackedMap<AktivitasEntity>('aktivitas', log);
  late final permintaanOpname = TrackedMap<PermintaanOpname>('permintaanOpname', log);
  CompanyProfileEntity? _companyProfile;
  CompanyProfileEntity? get companyProfile => _companyProfile;
  set companyProfile(CompanyProfileEntity? p) {
    _companyProfile = p;
    log.mark('companyProfile', 'profile', remove: false);
  }

  void clear() {
    products.clear();
    customers.clear();
    invoices.clear();
    invoiceItems.clear();
    payments.clear();
    suratJalans.clear();
    cashflowTransactions.clear();
    hutangPiutangs.clear();
    productionTasks.clear();
    suppliers.clear();
    purchaseOrders.clear();
    purchaseOrderItems.clear();
    returBarangs.clear();
    jurnals.clear();
    jurnalBaris.clear();
    prospeks.clear();
    hppCustomers.clear();
    productBoms.clear();
    karyawans.clear();
    penawaranSuppliers.clear();
    aktivitas.clear();
    permintaanOpname.clear();
    _companyProfile = null;
  }

  @override
  ProductEntity? getProductByKode(String kodeBarang) => products[kodeBarang];

  @override
  void upsertProduct(ProductEntity product) {
    products[product.kodeBarang] = product;
  }

  @override
  void deleteProduct(String kodeBarang) {
    products.remove(kodeBarang);
  }

  @override
  InvoiceEntity? getInvoiceById(String id) => invoices[id];

  @override
  void upsertInvoice(InvoiceEntity invoice) {
    final lama = invoices[invoice.id];
    invoices[invoice.id] = lama == null ? invoice : invoice.copyWith(versi: math.max(lama.versi, invoice.versi));
    _selaraskanSisa(invoice.id);
  }

  /// Data dari awan: sisa tagihan selalu = total − pembayaran yang sudah ada di HP ini. HP lain yang belum
  /// menerima pembayaran dari HP ini bisa mengirim sisa lama; tanpa ini sisa lama itu menimpa yang benar.
  void _selaraskanSisa(String invoiceId) {
    final inv = invoices[invoiceId];
    if (inv == null || inv.statusApproval == 'Draft') return;
    final dibayar = payments.values.where((p) => p.invoiceId == invoiceId).fold<double>(0.0, (s, p) => s + p.jumlah);
    final sisa = math.max(0.0, inv.totalAkhir - dibayar);
    if ((sisa - inv.remainingAmount).abs() < 0.5) return;
    invoices[invoiceId] = inv.copyWith(
      remainingAmount: sisa,
      statusPesanan: statusSetelahBayar(inv.statusPesanan, sisa: sisa, dibayar: dibayar),
    );
  }

  @override
  void deleteInvoice(String id) {
    invoices.remove(id);
  }

  @override
  InvoiceItemEntity? getInvoiceItemById(String id) => invoiceItems[id];

  @override
  void upsertInvoiceItems(List<InvoiceItemEntity> items) {
    for (final it in items) {
      invoiceItems[it.id] = it;
    }
  }

  @override
  void deleteItemsByInvoice(String invoiceId) {
    invoiceItems.removeWhere((_, v) => v.invoiceId == invoiceId);
  }

  @override
  void upsertPayment(PaymentEntity payment) {
    payments[payment.id] = payment;
    _selaraskanSisa(payment.invoiceId);
  }

  @override
  void upsertSuratJalan(SuratJalanEntity sj) {
    suratJalans[sj.id] = sj;
  }

  @override
  void upsertCashflowTransaction(CashflowTransactionEntity tx) {
    cashflowTransactions[tx.id] = tx;
  }

  @override
  void upsertCustomer(CustomerEntity customer) {
    customers[customer.id] = customer;
  }

  @override
  void deleteCustomer(String id) {
    customers.remove(id);
  }

  @override
  void upsertHutangPiutang(HutangPiutangEntity hp) {
    final lama = hutangPiutangs[hp.id];
    hutangPiutangs[hp.id] = lama == null ? hp : hp.copyWith(versi: math.max(lama.versi, hp.versi));
  }

  @override
  void deleteHutangPiutangById(String id) {
    hutangPiutangs.remove(id);
  }

  @override
  SupplierEntity? getSupplierById(String id) => suppliers[id];

  @override
  void upsertSupplier(SupplierEntity supplier) {
    suppliers[supplier.id] = supplier;
  }

  @override
  void deleteSupplier(String id) {
    suppliers.remove(id);
  }

  @override
  ProductionTaskEntity? getProductionTaskById(String id) => productionTasks[id];

  @override
  void upsertProductionTask(ProductionTaskEntity task) {
    productionTasks[task.id] = task;
  }

  @override
  void deleteProductionTask(String id) {
    productionTasks.remove(id);
  }

  @override
  ReturBarangEntity? getReturById(String id) => returBarangs[id];

  @override
  void upsertRetur(ReturBarangEntity retur) {
    returBarangs[retur.id] = retur;
  }

  @override
  void deleteRetur(String id) {
    returBarangs.remove(id);
  }

  @override
  void upsertJurnal(JurnalEntity jurnal, List<JurnalBarisEntity> baris) {
    jurnals[jurnal.id] = jurnal;
    jurnalBaris.removeWhere((b) => b.jurnalId == jurnal.id);
    jurnalBaris.addAll(baris);
  }

  @override
  void upsertProspek(ProspekEntity prospek) {
    prospeks[prospek.id] = prospek;
  }

  @override
  void deleteProspekById(String id) {
    prospeks.remove(id);
  }

  @override
  void upsertKaryawan(KaryawanEntity k) {
    karyawans[k.id] = k;
  }

  @override
  void deleteKaryawanById(String id) {
    karyawans.remove(id);
  }

  @override
  void upsertPenawaranSupplier(PenawaranSupplierEntity p) {
    penawaranSuppliers[p.id] = p;
  }

  @override
  void deletePenawaranSupplierById(String id) {
    penawaranSuppliers.remove(id);
  }

  @override
  void upsertAktivitas(AktivitasEntity a) {
    aktivitas[a.id] = a;
  }

  @override
  void deleteAktivitasById(String id) {
    aktivitas.remove(id);
  }

  @override
  void upsertPermintaanOpname(PermintaanOpname p) {
    permintaanOpname[p.id] = p;
  }

  @override
  void deletePermintaanOpnameById(String id) {
    permintaanOpname.remove(id);
  }

  @override
  void upsertHppCustomer(HppCustomerEntity hpp) {
    hppCustomers[hpp.id] = hpp;
  }

  @override
  void deleteHppCustomerById(String id) {
    hppCustomers.remove(id);
  }

  @override
  void upsertProductBom(ProductBomEntity bom) {
    productBoms[bom.kodeBarang] = bom;
  }

  @override
  void deleteProductBomByKode(String kodeBarang) {
    productBoms.remove(kodeBarang);
  }

  @override
  List<PurchaseOrderEntity> getAllPurchaseOrders() =>
      purchaseOrders.values.toList();

  @override
  List<PurchaseOrderItemEntity> getPoItems(String poId) =>
      purchaseOrderItems.values.where((i) => i.poId == poId).toList();

  @override
  void upsertPurchaseOrder(
    PurchaseOrderEntity po,
    List<PurchaseOrderItemEntity> items,
  ) {
    final lama = purchaseOrders[po.id];
    purchaseOrders[po.id] = lama == null ? po : po.copyWith(versi: math.max(lama.versi, po.versi));
    purchaseOrderItems.removeWhere((_, v) => v.poId == po.id);
    for (final it in items) {
      purchaseOrderItems[it.id] = it;
    }
  }

  @override
  void saveCompanyProfile(CompanyProfileEntity profile) {
    companyProfile = profile;
  }

  @override
  void purgeOperationalTables() {
    // Reset datang dari Owner lewat cloud: kosongkan di HP saja, jangan kirim penghapusan balik ke Firestore.
    final prev = log.fromRemote;
    log.fromRemote = () => true;
    try {
      _purge();
    } finally {
      log.fromRemote = prev;
    }
  }

  void _purge() {
    invoices.clear();
    invoiceItems.clear();
    payments.clear();
    suratJalans.clear();
    cashflowTransactions.clear();
    hutangPiutangs.clear();
    productionTasks.clear();
    purchaseOrders.clear();
    purchaseOrderItems.clear();
    returBarangs.clear();
    jurnals.clear();
    jurnalBaris.clear();
    prospeks.clear();
  }
}

class AppDatabase {
  final ChangeLog log = ChangeLog();
  late final InMemorySyncStore store = InMemorySyncStore(log);
  // Tabel di bawah hanya disimpan di HP (sama seperti Room di app Kotlin, tidak disinkron).
  late final stockMovements = TrackedList<StockMovementEntity>('stockMovements', log, lengkapi: (m) => m.oleh == null ? m.denganOleh(pencatatAktif()) : m);
  late final stockBatches = TrackedList<StockBatchEntity>('stockBatches', log);
  late final priceHistories = TrackedList<PriceHistoryEntity>('priceHistories', log);
  late final activityLogs = TrackedList<ActivityLogEntity>('activityLogs', log);
  late final bankMutations = TrackedList<BankMutationEntity>('bankMutations', log);
  late final specialPrices = TrackedMap<CustomerSpecialPriceEntity>('specialPrices', log);
  late final taskInvoiceRefs = TrackedList<ProductionTaskInvoiceCrossRef>('taskInvoiceRefs', log);
  late final masterLookups = TrackedList<MasterLookupEntity>('masterLookups', log);
  late final initialBalances = TrackedMap<InitialBalanceEntity>('initialBalances', log);
  late final expenses = TrackedMap<ExpenseEntity>('expenses', log);
  late final cashflowCategories = TrackedMap<CashflowCategoryEntity>('cashflowCategories', log);

  /// Kosongkan data uji di HP (cloud sudah dihapus owner): transaksi + tabel lokal, stok barang jadi 0.
  /// Tidak dikirim balik ke cloud.
  void hapusDataUji({bool kontak = false, bool barang = false}) {
    antreanKirimUlang.value = const [];
    bersihkanGalat();
    final prev = log.fromRemote;
    log.fromRemote = () => true;
    try {
      store.purgeOperationalTables();
      store.hppCustomers.clear();
      store.penawaranSuppliers.clear();
      store.aktivitas.clear();
      store.permintaanOpname.clear();
      stockMovements.clear();
      stockBatches.clear();
      priceHistories.clear();
      activityLogs.clear();
      bankMutations.clear();
      taskInvoiceRefs.clear();
      expenses.clear();
      initialBalances.clear();
      if (kontak) {
        store.customers.clear();
        store.suppliers.clear();
        specialPrices.clear();
      }
      if (barang) {
        store.products.clear();
      } else {
        for (final p in store.products.values.toList()) {
          // stokTersinkron ikut 0: kalau tertinggal, selisih lama dikirim lagi dan stok tidak benar-benar nol.
          if (p.stockQty != 0 || p.stokTersinkron != 0) store.products[p.kodeBarang] = p.copyWith(stockQty: 0, stokTersinkron: 0);
        }
      }
    } finally {
      log.fromRemote = prev;
    }
  }

  /// Lanjut dari id terbesar yang sudah ada, supaya id tidak terulang setelah app dibuka ulang.
  int nextMovementId() =>
      stockMovements.fold<int>(0, (m, e) => e.id > m ? e.id : m) + 1;
  int nextLookupId() =>
      masterLookups.fold<int>(0, (m, e) => e.id > m ? e.id : m) + 1;
}

// ----------------------------------------------------
// INDOPACK REPOSITORY (FULL PORT OF IndopackRepository.kt)
// ----------------------------------------------------

class IndopackRepository {
  final AppDatabase db;
  static int _seq = 100;
  static int _nextSeq() => _seq++;
  static int nextSeq() => _nextSeq();

  String hitungJatuhTempo(String tanggal, int days) => _addDays(tanggal, days);
  double getPaidForHutangPiutang(String hpId) => _getPaidForHutangPiutang(hpId);

  IndopackRepository([AppDatabase? database]) : db = database ?? AppDatabase() {
    db.log.onUbah = _lacakPerubahan;
  }

  // ----------------------------------------------------
  // RIWAYAT PERUBAHAN (Odoo chatter / field tracking, owner 2026-10-28)
  // ----------------------------------------------------

  /// Email akun yang sedang login; diisi app saat login, dicatat di setiap log.
  String? pelaku;

  /// Field yang dilacak per tabel → label. Perubahan field lain (mis. stok, sinkron) tidak dicatat.
  static const _fieldDilacak = <String, Map<String, String>>{
    'invoices': {
      'statusApproval': 'Persetujuan', 'statusPesanan': 'Status', 'totalAkhir': 'Total', 'diskonPersen': 'Diskon %',
      'deadlineTanggal': 'Deadline', 'jamDibutuhkan': 'Jam dibutuhkan', 'paymentTerms': 'Termin', 'catatan': 'Catatan', 'tanggalKirim': 'Tanggal kirim',
    },
    'products': {
      'namaBarang': 'Nama', 'hargaBeli': 'Harga beli', 'hargaJual': 'Harga jual', 'reorderPoint': 'Stok minimum', 'moq': 'MOQ',
      'isArchived': 'Diarsip', 'kategori': 'Kategori', 'uomDusToPcs': 'Isi per dus', 'warna': 'Warna', 'ukuran': 'Ukuran', 'material': 'Material', 'merk': 'Merk',
    },
    'customers': {
      'namaCustomer': 'Nama', 'namaBisnis': 'Nama usaha', 'phone': 'No. HP', 'alamat': 'Alamat', 'lokasi': 'Lokasi', 'bolehTanpaDp': 'Boleh tanpa DP',
    },
    'suppliers': {'nama': 'Nama', 'phone': 'No. HP', 'alamat': 'Alamat', 'terminHari': 'Termin (hari)'},
    'purchaseOrders': {'status': 'Status', 'totalHarga': 'Total'},
    'hutangPiutangs': {'status': 'Status', 'nominal': 'Nominal', 'statusFaktur': 'Faktur', 'jatuhTempo': 'Jatuh tempo'},
    'cashflowTransactions': {'statusApproval': 'Persetujuan', 'nominal': 'Nominal', 'kategori': 'Kategori', 'keterangan': 'Keterangan', 'tanggal': 'Tanggal'},
    'payments': {'jumlah': 'Jumlah', 'metode': 'Metode', 'tanggal': 'Tanggal'},
  };

  /// Tabel yang pembuatannya dicatat di sini (invoice, produk, customer sudah punya log sendiri).
  static const _catatBaru = {'suppliers', 'purchaseOrders', 'hutangPiutangs', 'cashflowTransactions', 'payments'};

  static const _uangField = {'totalAkhir', 'hargaBeli', 'hargaJual', 'totalHarga', 'nominal', 'jumlah'};

  static Map<String, Object?>? _jsonEntitas(Object? o) => switch (o) {
        InvoiceEntity x => x.toJson(),
        ProductEntity x => x.toJson(),
        CustomerEntity x => x.toJson(),
        SupplierEntity x => x.toJson(),
        PurchaseOrderEntity x => x.toJson(),
        HutangPiutangEntity x => x.toJson(),
        CashflowTransactionEntity x => x.toJson(),
        PaymentEntity x => x.toJson(),
        _ => null,
      };

  static String _teksNilai(String field, Object? v) {
    if (v == null || (v is String && v.trim().isEmpty)) return '-';
    if (v is bool) return v ? 'Ya' : 'Tidak';
    if (v is num && _uangField.contains(field)) return Formatters.formatRupiah(v.toDouble());
    if (v is num) return v % 1 == 0 ? Formatters.formatNumber(v.toInt()) : v.toString();
    return v.toString();
  }

  /// "Label: lama → baru" per baris untuk field yang dilacak; null bila tidak ada yang berubah.
  static String? bedaData(String table, Map<String, Object?> lama, Map<String, Object?> baru) {
    final baris = <String>[
      for (final e in (_fieldDilacak[table] ?? const <String, String>{}).entries)
        if ('${lama[e.key] ?? ''}' != '${baru[e.key] ?? ''}') '${e.value}: ${_teksNilai(e.key, lama[e.key])} → ${_teksNilai(e.key, baru[e.key])}',
    ];
    return baris.isEmpty ? null : baris.join('\n');
  }

  void _lacakPerubahan(String table, Object? lama, Object? baru) {
    if (!_fieldDilacak.containsKey(table)) return;
    final jl = _jsonEntitas(lama), jb = _jsonEntitas(baru);
    final o = baru ?? lama;
    final (tipe, nama, ref) = switch (o) {
      InvoiceEntity x => ('INVOICE', 'Invoice ${x.nomorInvoice}', x.id),
      ProductEntity x => ('PRODUCT', 'Barang ${x.namaBarang}', x.kodeBarang),
      CustomerEntity x => ('CUSTOMER', 'Customer ${x.namaCustomer}', x.id),
      SupplierEntity x => ('SUPPLIER', 'Supplier ${x.nama}', x.id),
      PurchaseOrderEntity x => ('PO', 'PO ${x.nomorPO}', x.id),
      HutangPiutangEntity x => (x.tipe, '${x.tipe == 'HUTANG' ? 'Hutang ke' : 'Piutang dari'} ${x.pihak} ${Formatters.formatRupiah(x.nominal)}', x.poId ?? x.id),
      CashflowTransactionEntity x => ('CASHFLOW', 'Kas ${x.tipe == 'MASUK' ? 'masuk' : 'keluar'} ${Formatters.formatRupiah(x.nominal)} · ${x.kategori}', x.invoiceId ?? x.id),
      PaymentEntity x => ('PAYMENT', 'Pembayaran ${Formatters.formatRupiah(x.jumlah)} · ${x.metode}', x.invoiceId),
      _ => ('', '', ''),
    };
    if (tipe.isEmpty) return;
    if (jl != null && jb != null) {
      final beda = bedaData(table, jl, jb);
      if (beda == null) return;
      logActivity(tipe: tipe, judul: '$nama diubah', deskripsi: nama, refId: ref, perubahan: beda);
    } else if (jl == null && jb != null) {
      if (_catatBaru.contains(table)) logActivity(tipe: tipe, judul: '$nama dicatat', deskripsi: nama, refId: ref);
    } else if (jl != null) {
      logActivity(tipe: tipe, judul: '$nama dihapus', deskripsi: nama, refId: ref);
    }
  }

  /// Riwayat satu dokumen (invoice, produk, customer, PO...), terbaru dulu.
  List<ActivityLogEntity> riwayatDokumen(Iterable<String> refIds) {
    final ids = refIds.toSet();
    return db.activityLogs.where((l) => l.referensiId != null && ids.contains(l.referensiId)).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  // ----------------------------------------------------
  // 1. MASTER DATA BARANG & STOK
  // ----------------------------------------------------

  List<ProductEntity> getAllProducts({bool includeArchived = false}) {
    final list = db.store.products.values
        .where((p) => includeArchived || !p.isArchived)
        .toList();
    list.sort((a, b) => a.namaBarang.compareTo(b.namaBarang));
    return list;
  }

  List<ProductEntity> getArchivedProducts() {
    return db.store.products.values.where((p) => p.isArchived).toList();
  }

  ProductEntity? getProductByKode(String kode) => db.store.products[kode];

  Future<String> generateNextModelNumber(
    String material,
    String ukuran,
    String kategori,
  ) async {
    final prefix = kategori.toUpperCase() == 'TUTUP' ? 'L' : 'C';
    final existing = db.store.products.values
        .where((p) =>
            p.material.toLowerCase() == material.toLowerCase() &&
            p.ukuran.toLowerCase() == ukuran.toLowerCase() &&
            p.kategori.toLowerCase() == kategori.toLowerCase())
        .map((p) => p.model)
        .toList();
    int maxNum = 0;
    for (final m in existing) {
      final digits = m.replaceAll(RegExp(r'[^0-9]'), '');
      final v = int.tryParse(digits) ?? 0;
      if (v > maxNum) maxNum = v;
    }
    final nextNum = maxNum + 1;
    return '$prefix${nextNum.toString().padLeft(3, '0')}';
  }

  Future<void> _syncProductByKodeSafely(String kodeBarang) async {
    try {
      final p = db.store.products[kodeBarang];
      if (p == null) return;
      final d = p.stockQty - p.stokTersinkron;
      if (d != 0) {
        db.store.products[kodeBarang] =
            p.copyWith(stokTersinkron: p.stokTersinkron + d);
      }
      final kirim = db.store.products[kodeBarang]!;
      await kirimBaris('products', kodeBarang, delta: d, () => FirestoreSyncManager.syncProduct(kirim, d));
    } catch (e) {
      catatGalat('repo.syncProduct', e);
    }
  }

  /// Terapkan update harga dari Excel (batchUpdatePricesFromExcel Kotlin); riwayat harga bersumber IMPORT.
  Future<int> terapkanUpdateHarga(List<PerubahanHarga> daftar) async {
    var n = 0;
    for (final x in daftar.where((x) => x.dipilih)) {
      final p = db.store.products[x.kodeBarang];
      if (p == null) continue;
      await saveProduct(
        p.copyWith(
          hargaBeli: x.ubahBeli ? x.beliBaru : p.hargaBeli,
          hargaJual: x.ubahJual ? x.jualBaru : p.hargaJual,
          harga: x.ubahJual ? x.jualBaru : p.harga,
        ),
        isNew: false,
        sumberHarga: 'IMPORT',
      );
      n++;
    }
    return n;
  }

  Future<void> saveProduct(ProductEntity product, {required bool isNew, String sumberHarga = 'MANUAL'}) async {
    if (isNew) {
      final existing = db.store.products[product.kodeBarang];
      if (existing != null) {
        throw StateError(
          existing.isArchived
              ? 'Kode ${product.kodeBarang} dipakai barang yang diarsip (${existing.namaBarang}). Pulihkan dari kategori Barang Diarsip.'
              : 'Kode ${product.kodeBarang} sudah dipakai oleh ${existing.namaBarang}.',
        );
      }
      db.store.products[product.kodeBarang] = product;
      if (product.stockQty > 0) {
        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: Formatters.getCurrentDateTimeStr(),
          kodeBarang: product.kodeBarang,
          tipe: 'STOK_AWAL',
          qty: product.stockQty,
          referensi: 'Stok Awal Master Barang',
          saldoSetelah: product.stockQty,
          catatan: 'Barang baru dibuat',
          hargaSatuan: product.hargaBeli,
        ));
        await recordIncomingStockBatch(
          kodeBarang: product.kodeBarang,
          qty: product.stockQty,
          hppSatuan: product.hargaBeli,
          noPoOrRef: 'STOK AWAL',
        );
      }
      logActivity(
        tipe: 'PRODUCT',
        judul: 'Barang Baru Ditambahkan',
        deskripsi:
            'Kode: ${product.kodeBarang} - ${product.namaBarang} (Stok: ${product.stockQty})',
        refId: product.kodeBarang,
      );
    } else {
      final oldProd = db.store.products[product.kodeBarang];
      if (oldProd != null) {
        final today = Formatters.getCurrentDateStr();
        if (product.hargaBeli != oldProd.hargaBeli) {
          db.priceHistories.add(PriceHistoryEntity(
            id: db.priceHistories.length + 1,
            kodeBarang: product.kodeBarang,
            jenis: 'BELI',
            hargaLama: oldProd.hargaBeli,
            hargaBaru: product.hargaBeli,
            tanggal: today,
            sumber: sumberHarga,
          ));
        }
        final oldJual = oldProd.hargaJual > 0 ? oldProd.hargaJual : oldProd.harga;
        final newJual = product.hargaJual > 0 ? product.hargaJual : product.harga;
        if (newJual != oldJual) {
          db.priceHistories.add(PriceHistoryEntity(
            id: db.priceHistories.length + 1,
            kodeBarang: product.kodeBarang,
            jenis: 'JUAL',
            hargaLama: oldJual,
            hargaBaru: newJual,
            tanggal: today,
            sumber: sumberHarga,
          ));
        }
      }
      db.store.products[product.kodeBarang] = product.copyWith(
        stockQty: oldProd?.stockQty ?? product.stockQty,
        stokTersinkron: oldProd?.stokTersinkron ?? product.stokTersinkron,
        isArchived: oldProd?.isArchived ?? false,
      );
    }
    await _syncProductByKodeSafely(product.kodeBarang);
  }

  Future<bool> deleteProduct(ProductEntity product) async {
    final current = db.store.products[product.kodeBarang];
    if (current == null) return false;
    final hasHistory =
        db.stockMovements.any((m) => m.kodeBarang == current.kodeBarang) ||
            db.store.invoiceItems.values.any((i) => i.kodeBarang == current.kodeBarang);
    if (!hasHistory) {
      db.store.products.remove(current.kodeBarang);
      logActivity(
        tipe: 'PRODUCT',
        judul: 'Barang Dihapus',
        deskripsi: 'Kode: ${current.kodeBarang} - ${current.namaBarang}',
        refId: current.kodeBarang,
      );
      try {
        await FirestoreSyncManager.deleteProductFromCloud(product.kodeBarang);
      } catch (e) {
        catatGalat('repo.deleteProductFromCloud', e);
      }
      return false;
    }
    if (current.stockQty != 0) {
      throw StateError(
        'Stok ${current.namaBarang} masih ${current.stockQty}. Nolkan dulu lewat Stok Opname sebelum diarsip.',
      );
    }
    db.store.products[current.kodeBarang] = current.copyWith(isArchived: true);
    logActivity(
      tipe: 'PRODUCT',
      judul: 'Barang Diarsip',
      deskripsi:
          'Kode: ${current.kodeBarang} - ${current.namaBarang} (riwayat tetap tersimpan)',
      refId: current.kodeBarang,
    );
    await _syncProductByKodeSafely(product.kodeBarang);
    return true;
  }

  Future<void> restoreProduct(String kodeBarang) async {
    final p = db.store.products[kodeBarang];
    if (p == null) return;
    db.store.products[kodeBarang] = p.copyWith(isArchived: false);
    logActivity(
      tipe: 'PRODUCT',
      judul: 'Barang Dipulihkan',
      deskripsi: 'Kode: $kodeBarang',
      refId: kodeBarang,
    );
    await _syncProductByKodeSafely(kodeBarang);
  }

  // ----------------------------------------------------
  // 1B. BILL OF MATERIALS (BOM) & HPP MODULAR
  // ----------------------------------------------------

  ProductBomEntity? getBomByProduct(String kodeBarang) =>
      db.store.productBoms[kodeBarang];

  Future<(double, double)> estimateModal(
    String kodeBarang, [
    String? customerId,
  ]) async {
    final r = await rincianHpp(customerId, kodeBarang);
    return (r.total, r.modalTutup);
  }

  Future<RincianHpp> rincianHpp(String? customerId, String kodeBarang) async {
    final cup = db.store.products[kodeBarang]?.hargaBeli ?? 0.0;
    double biayaKustom(String? catatan) => BomPillarHelper.parseCustomPillars(catatan)
        .pillars
        .fold<double>(0.0, (a, b) => a + b.amount);
    double biayaBahan(String? catatan) => BomPillarHelper.parseBahan(catatan)
        .fold<double>(
            0.0,
            (a, b) =>
                a + b.perPcs * (db.store.products[b.kode]?.hargaBeli ?? 0.0));
    final bb = biayaBahanBulanan();

    if (customerId != null) {
      final h = db.store.hppCustomers['$customerId|$kodeBarang'] ??
          db.store.hppCustomers.values
              .where((x) =>
                  x.customerId == customerId && x.kodeBarang == kodeBarang)
              .firstOrNull;
      if (h != null) {
        final tutup = h.kodeTutup != null
            ? (db.store.products[h.kodeTutup!]?.hargaBeli ?? 0.0)
            : 0.0;
        return RincianHpp(
          sumber: 'Customer',
          modalCup: cup,
          modalTutup: tutup,
          modalSablon: h.modalSablon,
          feeMarketing: h.feeMarketing,
          ongkirKirim: h.ongkirKirim,
          diskon: h.diskon,
          biayaLain: biayaKustom(h.catatan),
          hargaJual: h.hargaJual > 0.0 ? h.hargaJual : null,
          bahan: biayaBahan(h.catatan),
          targetMargin: h.targetMargin > 0.0 ? h.targetMargin : TARGET_MARGIN_BAWAAN,
          bahanSablon: bb.sablon,
          bahanKemas: bb.kemas,
        );
      }
    }
    final b = db.store.productBoms[kodeBarang];
    if (b != null) {
      return RincianHpp(
        sumber: 'Standar',
        modalCup: cup,
        modalTutup: b.modalTutup,
        modalSablon: b.modalSablon,
        feeMarketing: b.feeMarketing,
        ongkirKirim: b.ongkirEst,
        diskon: b.diskon,
        biayaLain: biayaKustom(b.catatan),
        hargaJual: null,
        bahan: biayaBahan(b.catatan),
        bahanSablon: bb.sablon,
        bahanKemas: bb.kemas,
      );
    }
    return RincianHpp(
      sumber: 'Stok',
      modalCup: cup,
      modalTutup: 0.0,
      modalSablon: 0.0,
      feeMarketing: 0.0,
      ongkirKirim: 0.0,
      diskon: 0.0,
      biayaLain: 0.0,
      hargaJual: null,
      bahanSablon: bb.sablon,
      bahanKemas: bb.kemas,
    );
  }

  /// Biaya bahan per pcs dari belanja bulan lalu (tanpa menimbang): kas keluar berkategori tinta/cat/sablon dibagi
  /// pcs yang selesai disablon; berkategori kemas/plastik/lakban dibagi pcs yang dikirim. Kardus pakai ulang = Rp 0.
  ({double sablon, double kemas, double belanjaSablon, double belanjaKemas, int pcsSablon, int pcsKirim, String bulan})
      biayaBahanBulanan([String? hariIni]) {
    final t = DateTime.parse(normalTanggal(hariIni ?? Formatters.getCurrentDateStr()));
    final awal = DateTime(t.year, t.month - 1), akhir = DateTime(t.year, t.month);
    final bulan = isoTanggal(awal).substring(0, 7);
    bool diBulan(String tgl) => normalTanggal(tgl).startsWith(bulan);
    final reSablon = RegExp(r'tinta|\bcat\b|sablon', caseSensitive: false), reKemas = RegExp(r'kemas|plastik|lakban', caseSensitive: false);
    var bs = 0.0, bk = 0.0;
    for (final tx in db.store.cashflowTransactions.values) {
      if (tx.tipe != 'KELUAR' || !diBulan(tx.tanggal)) continue;
      if (const {'Ditolak', 'REJECTED', 'Menunggu Persetujuan', 'PENDING'}.contains(tx.statusApproval)) continue;
      if (reSablon.hasMatch(tx.kategori)) {
        bs += tx.nominal;
      } else if (reKemas.hasMatch(tx.kategori)) {
        bk += tx.nominal;
      }
    }
    var pcsSablon = 0;
    for (final task in db.store.productionTasks.values) {
      final s = task.selesaiTimestamp;
      if (task.status != 'Selesai' || s == null) continue;
      if (s < awal.millisecondsSinceEpoch || s >= akhir.millisecondsSinceEpoch) continue;
      pcsSablon += task.qtyJadi > 0 ? task.qtyJadi : task.qtyTarget;
    }
    var pcsKirim = 0;
    for (final sj in db.store.suratJalans.values.where((s) => diBulan(s.tanggal))) {
      final r = sj.rincian;
      pcsKirim += r != null
          ? r.values.fold(0, (a, q) => a + q)
          : db.store.invoiceItems.values.where((i) => i.invoiceId == sj.invoiceId).fold(0, (a, i) => a + i.qty);
    }
    return (
      sablon: pcsSablon > 0 ? bs / pcsSablon : 0.0,
      kemas: pcsKirim > 0 ? bk / pcsKirim : 0.0,
      belanjaSablon: bs,
      belanjaKemas: bk,
      pcsSablon: pcsSablon,
      pcsKirim: pcsKirim,
      bulan: bulan,
    );
  }

  Future<void> simpanHppCustomer(HppCustomerEntity h) async {
    final bersih = HppCustomerEntity(
      id: '${h.customerId}|${h.kodeBarang}',
      customerId: h.customerId,
      kodeBarang: h.kodeBarang,
      kodeTutup: h.kodeTutup,
      modalSablon: h.modalSablon,
      feeMarketing: h.feeMarketing,
      ongkirKirim: h.ongkirKirim,
      diskon: h.diskon,
      hargaJual: h.hargaJual,
      targetMargin: h.targetMargin,
      catatan: h.catatan,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    db.store.hppCustomers[bersih.id] = bersih;
    if (bersih.hargaJual > 0.0) {
      final id = 'SP-${bersih.customerId}-${bersih.kodeBarang}';
      final sp = CustomerSpecialPriceEntity(
        id: id,
        customerId: bersih.customerId,
        kodeBarang: bersih.kodeBarang,
        hargaKhusus: bersih.hargaJual,
      );
      db.specialPrices[id] = sp;
      await FirestoreSyncManager.syncDoc('harga_khusus', id, sp.toJson());
    }
    try {
      await FirestoreSyncManager.syncHppCustomer(bersih);
    } catch (e) {
      catatGalat('repo.syncHppCustomer', e);
    }
    logActivity(
      tipe: 'PRODUCT',
      judul: 'HPP Customer Disimpan',
      deskripsi: '${bersih.kodeBarang} untuk customer ${bersih.customerId}',
      refId: bersih.id,
    );
  }

  Future<void> hapusHppCustomer(String id) async {
    db.store.hppCustomers.remove(id);
    try {
      await FirestoreSyncManager.deleteHppCustomerFromCloud(id);
    } catch (e) {
      catatGalat('repo.deleteHppCustomerFromCloud', e);
    }
  }

  Future<int> salinHppCustomer(String dariCustomerId, String keCustomerId) async {
    final sumber = db.store.hppCustomers.values
        .where((h) => h.customerId == dariCustomerId)
        .toList();
    for (final s in sumber) {
      await simpanHppCustomer(HppCustomerEntity(
        id: '$keCustomerId|${s.kodeBarang}',
        customerId: keCustomerId,
        kodeBarang: s.kodeBarang,
        kodeTutup: s.kodeTutup,
        modalSablon: s.modalSablon,
        feeMarketing: s.feeMarketing,
        ongkirKirim: s.ongkirKirim,
        diskon: s.diskon,
        hargaJual: s.hargaJual,
        targetMargin: s.targetMargin,
        catatan: s.catatan,
      ));
    }
    return sumber.length;
  }

  Future<void> simpanHppStandar(
    String kodeBarang,
    double modalTutup,
    double modalSablon,
    double feeMarketing,
    double ongkir,
    double diskon,
    String? catatan,
  ) async {
    final cup = db.store.products[kodeBarang]?.hargaBeli ?? 0.0;
    final kustom = BomPillarHelper.parseCustomPillars(catatan)
        .pillars
        .fold<double>(0.0, (a, b) => a + b.amount);
    await saveProductBom(ProductBomEntity(
      kodeBarang: kodeBarang,
      modalCup: cup,
      modalTutup: modalTutup,
      modalSablon: modalSablon,
      feeMarketing: feeMarketing,
      ongkirEst: ongkir,
      diskon: diskon,
      totalHpp: cup + modalTutup + modalSablon + feeMarketing + ongkir + kustom + diskon,
      catatan: catatan,
    ));
  }

  Future<int> perbaikiModalTercampur() async {
    int n = 0;
    for (final b in db.store.productBoms.values.toList()) {
      final p = db.store.products[b.kodeBarang];
      if (p == null) continue;
      if (b.modalCup <= 0.0 ||
          (b.totalHpp - b.modalCup).abs() < 0.5 ||
          (p.hargaBeli - b.totalHpp).abs() >= 0.5) {
        continue;
      }
      db.store.products[p.kodeBarang] = p.copyWith(hargaBeli: b.modalCup);
      db.priceHistories.add(PriceHistoryEntity(
        id: db.priceHistories.length + 1,
        kodeBarang: p.kodeBarang,
        jenis: 'BELI',
        hargaLama: p.hargaBeli,
        hargaBaru: b.modalCup,
        tanggal: Formatters.getCurrentDateStr(),
        sumber: 'PERBAIKAN_HPP',
      ));
      await _syncProductByKodeSafely(p.kodeBarang);
      n++;
    }
    return n;
  }

  /// Barang BODY yang kode/namanya berisi kata kunci tutup dipindah ke kategori TUTUP. Mengembalikan jumlahnya.
  Future<int> kategorikanUlangTutup(List<String> kata) async {
    final kena = db.store.products.values
        .where((p) => !p.isArchived && p.kategori.toUpperCase() == 'BODY' && cocokTutup(p.kodeBarang, p.namaBarang, kata))
        .toList();
    for (final p in kena) {
      await saveProduct(p.copyWith(kategori: 'TUTUP', updatedAt: DateTime.now().millisecondsSinceEpoch), isNew: false);
    }
    return kena.length;
  }

  Future<void> saveProductBom(ProductBomEntity bom) async {
    db.store.productBoms[bom.kodeBarang] = bom;
    try {
      await FirestoreSyncManager.syncHppStandar(bom);
    } catch (e) {
      catatGalat('repo.syncHppStandar', e);
    }
    logActivity(
      tipe: 'PRODUCT',
      judul: 'Update Resep BOM / HPP',
      deskripsi: 'BOM ${bom.kodeBarang} diatur: Total HPP Rp ${bom.totalHpp}/pcs',
      refId: bom.kodeBarang,
    );
  }

  Future<void> deleteProductBom(String kodeBarang) async {
    db.store.productBoms.remove(kodeBarang);
    try {
      await FirestoreSyncManager.deleteHppStandarFromCloud(kodeBarang);
    } catch (e) {
      catatGalat('repo.deleteHppStandarFromCloud', e);
    }
  }

  // ----------------------------------------------------
  // 2. MANAJEMEN STOCK & MUTASI
  // ----------------------------------------------------

  List<StockMovementEntity> getAllStockMovements() =>
      List.unmodifiable(db.stockMovements);

  List<StockMovementEntity> getStockMovementsByProduct(String kode) =>
      db.stockMovements.where((m) => m.kodeBarang == kode).toList();

  Future<void> recordManualStockMovement({
    required String kodeBarang,
    required int qty,
    required String tipe,
    required String referensi,
    String? catatan,
    String? supplierId,
    String? kategoriKeluarManual,
    String? tujuanManual,
    double? hargaSatuan,
    String? fotoLampiranPath,
    String? tanggal,
  }) async {
    final prod = db.store.products[kodeBarang];
    if (prod == null) {
      throw ArgumentError('Barang dengan kode $kodeBarang tidak ditemukan!');
    }
    // Tanggal barang benar-benar datang (audit P3): dulu selalu hari input, sehingga laporan stok dan FIFO bergeser.
    final now = DateTime.now();
    final tgl = tanggal == null ? null : DateTime.tryParse(normalTanggal(tanggal));
    final waktu = tgl == null ? now : DateTime(tgl.year, tgl.month, tgl.day, now.hour, now.minute, now.second);
    final waktuStr = tgl == null
        ? Formatters.getCurrentDateTimeStr()
        : '${normalTanggal(tanggal!)} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final newStock = switch (tipe) {
      'MASUK' || 'RETUR' => prod.stockQty + qty,
      'KELUAR' => prod.stockQty - qty,
      _ => prod.stockQty,
    };
    db.store.products[kodeBarang] = prod.copyWith(stockQty: newStock);
    final finalHarga = hargaSatuan ?? prod.hargaBeli;
    db.stockMovements.add(StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: waktuStr,
      kodeBarang: kodeBarang,
      tipe: tipe,
      qty: qty,
      referensi: referensi,
      saldoSetelah: newStock,
      catatan: catatan,
      supplierId: supplierId,
      kategoriKeluarManual: kategoriKeluarManual,
      tujuanManual: tujuanManual,
      hargaSatuan: finalHarga,
      fotoLampiranPath: fotoLampiranPath,
    ));
    if (tipe == 'MASUK' && qty > 0) {
      await recordIncomingStockBatch(
        kodeBarang: kodeBarang,
        qty: qty,
        hppSatuan: finalHarga,
        // Batch menyimpan no PO ("Ref: PO-..." di catatan) dan supplier, untuk lacak asal stok.
        noPoOrRef: RegExp(r'Ref: ([^|]+)').firstMatch(catatan ?? '')?.group(1)?.trim() ?? referensi,
        supplierId: supplierId,
        tanggalMillis: waktu.millisecondsSinceEpoch,
      );
    }
    logActivity(
      tipe: 'STOCK',
      judul: 'Pergerakan Stok ($tipe)',
      deskripsi:
          '$kodeBarang (${prod.namaBarang}) sejumlah $qty PCS. Saldo: $newStock PCS. Ref: $referensi',
      refId: kodeBarang,
    );
    await _syncProductByKodeSafely(kodeBarang);
  }

  /// Barang masuk dari supplier / stok manual (port restockManual Kotlin). [catatan] berisi "Ref: nomorPO" untuk cocok pembelian.
  Future<void> restockManual({
    required String kodeBarang,
    required int qty,
    required String tanggal,
    String? catatan,
    double? hargaSatuan,
    String? fotoLampiranPath,
    String? supplierId,
  }) =>
      recordManualStockMovement(
        kodeBarang: kodeBarang,
        qty: qty,
        tipe: 'MASUK',
        referensi: 'Restock Manual',
        catatan: catatan,
        supplierId: supplierId,
        hargaSatuan: hargaSatuan,
        fotoLampiranPath: fotoLampiranPath,
        tanggal: tanggal,
      );

  /// Restock / pembelian dari file Excel (processExcelRestockRows di Kotlin). Dengan [supplier], totalnya jadi hutang.
  Future<RestockResult> processExcelRestockRows(String fileName, List<ProductEntity> rows, List<String> errorRows, {String? supplier}) async {
    final pembelian = supplier?.trim().isNotEmpty == true ? supplier!.trim() : null;
    final referensi = pembelian != null ? 'Pembelian Excel ($pembelian): $fileName' : 'Import Excel: $fileName';
    var totalBeli = 0.0, updated = 0, created = 0;
    final errors = [...errorRows];
    for (final item in rows) {
      try {
        final existing = db.store.products[item.kodeBarang];
        // Harga beli hasil tebakan (75% harga jual) tidak dipakai sebagai modal: pembelian memakai harga di file,
        // restock biasa memakai harga beli master. Dulu hutang & modal FIFO jadi 25% terlalu kecil.
        final cost = !item.isHargaBeliEstimasi && item.hargaBeli > 0
            ? item.hargaBeli
            : (pembelian != null && item.harga > 0 ? item.harga : (existing?.hargaBeli ?? item.hargaBeli));
        final saldo = (existing?.stockQty ?? 0) + item.stockQty;
        db.store.products[item.kodeBarang] = existing != null ? existing.copyWith(stockQty: saldo) : item;
        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: Formatters.getCurrentDateTimeStr(),
          kodeBarang: item.kodeBarang,
          tipe: 'MASUK',
          qty: item.stockQty,
          referensi: referensi,
          saldoSetelah: saldo,
          catatan: existing != null ? 'Restock otomatis via import excel' : 'Barang baru otomatis dibuat via import excel',
          hargaSatuan: cost,
        ));
        // Pembelian: ref batch = ref hutang (nama file), supaya selisih faktur bisa menemukan barangnya.
        await recordIncomingStockBatch(kodeBarang: item.kodeBarang, qty: item.stockQty, hppSatuan: cost, noPoOrRef: pembelian != null ? fileName : 'Import $fileName');
        totalBeli += item.stockQty * cost;
        existing != null ? updated++ : created++;
      } catch (e) {
        errors.add('Gagal memproses ${item.kodeBarang}: $e');
      }
    }
    if (pembelian != null && totalBeli > 0) {
      await recordSupplierDebtOnReceipt(pembelian, totalBeli, Formatters.getCurrentDateStr(), fileName);
    }
    return RestockResult(totalProcessed: rows.length, updatedCount: updated, createdCount: created, errorList: errors);
  }

  /// Impor Master Barang dari Excel
  /// Menyimpan produk baru atau memperbarui produk yang sudah ada, serta mencatat batch FIFO jika stok awal > 0.
  Future<({int created, int updated})> importMasterBarang(
    List<ProductEntity> products, {
    bool recordStockMovements = true,
  }) async {
    var created = 0;
    var updated = 0;
    final nowStr = Formatters.getCurrentDateTimeStr();

    for (final p in products) {
      final existing = db.store.products[p.kodeBarang];
      if (existing != null) {
        // Stok & penanda sinkron tetap milik barang lama: dulu penanda ikut 0, jadi seluruh stok Excel
        // terkirim sebagai tambahan ke awan (stok di HP lain jadi dobel). Selisih stok lewat opname (naik & turun,
        // dengan FIFO & jurnal); dulu stok yang turun diganti diam-diam tanpa catatan.
        db.store.products[p.kodeBarang] = p.copyWith(stockQty: existing.stockQty, stokTersinkron: existing.stokTersinkron);
        updated++;
        if (p.stockQty != existing.stockQty) {
          if (recordStockMovements) {
            await performStockOpname(p.kodeBarang, p.stockQty, 'Stok dari impor master barang');
          } else {
            db.store.products[p.kodeBarang] = db.store.products[p.kodeBarang]!.copyWith(stockQty: p.stockQty);
          }
        }
        continue;
      }
      db.store.products[p.kodeBarang] = p;
      created++;
      if (recordStockMovements && p.stockQty > 0) {
        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: nowStr,
          kodeBarang: p.kodeBarang,
          tipe: 'MASUK',
          qty: p.stockQty,
          // Awalan "Import Excel" = stok awal (jurnal ke ekuitas saldo awal, bukan pembelian tanpa hutang).
          referensi: 'Import Excel: master barang',
          saldoSetelah: p.stockQty,
          catatan: 'Stok awal master barang via impor Excel',
          hargaSatuan: p.hargaBeli,
        ));
        await recordIncomingStockBatch(
          kodeBarang: p.kodeBarang,
          qty: p.stockQty,
          hppSatuan: p.hargaBeli,
          noPoOrRef: 'Impor Master Barang',
        );
      }
    }
    return (created: created, updated: updated);
  }

  Future<void> recordIncomingStockBatch({
    required String kodeBarang,
    required int qty,
    required double hppSatuan,
    required String noPoOrRef,
    int? tanggalMillis,
    String? supplierId,
  }) async {
    if (qty <= 0) return;
    final idSup = supplierId != null && supplierId.isNotEmpty ? idSupplierDari(supplierId) : null;
    final batch = StockBatchEntity(
      id: 'BATCH-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}',
      kodeBarang: kodeBarang,
      noPoPabrik: noPoOrRef,
      supplierId: idSup,
      tanggalMasuk: tanggalMillis ?? DateTime.now().millisecondsSinceEpoch,
      qtyMasuk: qty,
      qtyTersisa: qty,
      hargaBeliPabrik: hppSatuan,
    );
    db.stockBatches.add(batch);
    await _syncBatch(batch.id);
  }

  /// Kirim satu batch ke cloud: belum pernah terkirim → utuh, sesudahnya hanya selisih sisa.
  Future<void> _syncBatch(String id) async {
    final i = db.stockBatches.indexWhere((b) => b.id == id);
    if (i < 0) return;
    final b = db.stockBatches[i];
    final lama = b.tersisaTersinkron;
    if (lama == b.qtyTersisa) return;
    db.stockBatches[i] = b.copyWith(tersisaTersinkron: b.qtyTersisa);
    await FirestoreSyncManager.syncBatch(db.stockBatches[i], lama == null ? null : b.qtyTersisa - lama);
  }

  /// Unggah batch yang belum pernah terkirim (batch lama sebelum sinkron batch ada). Dipanggil saat login.
  Future<void> unggahBatchTertunda() async {
    for (final b in db.stockBatches.where((b) => b.tersisaTersinkron == null).toList()) {
      await _syncBatch(b.id);
    }
  }

  /// Samakan sisa batch dengan stok barang (Odoo: quant = on hand). Kelebihan batch dipakai FIFO,
  /// kekurangan jadi batch "Penyesuaian stok" dengan harga beli master. Hasil: jumlah barang yang disesuaikan.
  Future<int> selaraskanBatch([String? kodeBarang]) async {
    var n = 0;
    for (final p in db.store.products.values.where((p) => kodeBarang == null || p.kodeBarang == kodeBarang).toList()) {
      final sisa = db.stockBatches.where((b) => b.kodeBarang == p.kodeBarang).fold(0, (s, b) => s + b.qtyTersisa);
      final stok = math.max(0, p.stockQty);
      if (sisa == stok) continue;
      if (sisa > stok) {
        await ambilStokFifo(p.kodeBarang, sisa - stok);
      } else {
        await recordIncomingStockBatch(kodeBarang: p.kodeBarang, qty: stok - sisa, hppSatuan: p.hargaBeli, noPoOrRef: 'Penyesuaian stok');
      }
      n++;
    }
    return n;
  }

  Future<double> consumeStockFifo(String kodeBarang, int qtyNeeded) async =>
      (await ambilStokFifo(kodeBarang, qtyNeeded)).hpp;

  /// Asal satu batch: "PO-0012 · Sumber Plastik · 2026-10-12".
  String labelBatch(StockBatchEntity b) => [
        b.noPoPabrik,
        if (b.supplierId != null) db.store.suppliers[b.supplierId]?.nama ?? b.supplierId,
        DateTime.fromMillisecondsSinceEpoch(b.tanggalMasuk).toIso8601String().substring(0, 10),
      ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');

  /// Pesanan yang memakai batch [b] (lacak batch ke customer untuk klaim/recall): (invoice, qty).
  /// Dibaca dari `asalBatch` baris invoice: "label × qty; ..." lalu " | Tutup KODE: ..." untuk tutup.
  List<(InvoiceEntity, int)> pemakaianBatch(StockBatchEntity b) {
    final awalan = '${labelBatch(b)} × ';
    final out = <(InvoiceEntity, int)>[];
    for (final it in db.store.invoiceItems.values) {
      final asal = it.asalBatch ?? '';
      if (asal.isEmpty) continue;
      var qty = 0;
      for (final (i, bagian) in asal.split(' | ').indexed) {
        var kode = it.kodeBarang, isi = bagian;
        if (i > 0) {
          final m = RegExp(r'^Tutup (\S+): (.*)$').firstMatch(bagian);
          if (m == null) continue;
          kode = m.group(1)!;
          isi = m.group(2)!;
        }
        if (kode != b.kodeBarang) continue;
        for (final e in isi.split('; ')) {
          if (e.startsWith(awalan)) qty += int.tryParse(e.substring(awalan.length)) ?? 0;
        }
      }
      final inv = db.store.invoices[it.invoiceId];
      if (qty > 0 && inv != null) out.add((inv, qty));
    }
    return out;
  }

  /// Ambil stok FIFO: modal rata-rata per pcs + batch yang terpakai (lacak batch ala Odoo).
  /// [defisit] mencatat sisa kebutuhan yang tidak tercukupi oleh batch fisik yang tersedia.
  Future<({double hpp, String asal, List<({StockBatchEntity batch, int qty})> rincian, int defisit})> ambilStokFifo(
    String kodeBarang,
    int qtyNeeded, {
    bool izinkanTanpaBatch = false,
  }) async {
    if (qtyNeeded <= 0) {
      return (
        hpp: 0.0,
        asal: '',
        rincian: const <({StockBatchEntity batch, int qty})>[],
        defisit: 0,
      );
    }
    final asal = <String>[];
    final rincian = <({StockBatchEntity batch, int qty})>[];
    final batches = db.stockBatches
        .where((b) => b.kodeBarang == kodeBarang && b.qtyTersisa > 0)
        .toList()
      ..sort((a, b) => a.tanggalMasuk.compareTo(b.tanggalMasuk));
    int remainingToConsume = qtyNeeded;
    double totalCost = 0.0;
    int consumedCount = 0;

    for (final batch in batches) {
      if (remainingToConsume <= 0) break;
      final take = math.min(batch.qtyTersisa, remainingToConsume);
      final idx = db.stockBatches.indexWhere((x) => x.id == batch.id);
      if (idx >= 0) {
        db.stockBatches[idx] =
            batch.copyWith(qtyTersisa: batch.qtyTersisa - take);
        await _syncBatch(batch.id);
      }
      totalCost += take * batch.hargaBeliPabrik;
      consumedCount += take;
      remainingToConsume -= take;
      if (take > 0) {
        asal.add('${labelBatch(batch)} × $take');
        rincian.add((batch: batch, qty: take));
      }
    }

    final defisit = remainingToConsume;
    if (remainingToConsume > 0) {
      final prod = db.store.products[kodeBarang];
      final fallbackHpp = prod?.hargaBeli ?? 0.0;
      totalCost += remainingToConsume * fallbackHpp;
      consumedCount += remainingToConsume;
      asal.add('DEFISIT: tanpa batch × $remainingToConsume');
    }
    return (
      hpp: consumedCount > 0 ? totalCost / consumedCount : 0.0,
      asal: asal.join('; '),
      rincian: rincian,
      defisit: defisit,
    );
  }

  List<StockBatchEntity> getBatchesForProduct(String kodeBarang) {
    final list = db.stockBatches
        .where((b) => b.kodeBarang == kodeBarang)
        .toList();
    list.sort((a, b) => a.tanggalMasuk.compareTo(b.tanggalMasuk));
    return list;
  }

  Future<void> performStockOpname(
    String kodeBarang,
    int stokFisik, [
    String? catatan,
  ]) async {
    final prod = db.store.products[kodeBarang];
    if (prod == null) throw ArgumentError('Barang tidak ditemukan!');
    final selisih = stokFisik - prod.stockQty;
    if (selisih == 0) return;

    db.store.products[kodeBarang] = prod.copyWith(stockQty: stokFisik);
    final double nilaiPerPcs;
    if (selisih < 0) {
      nilaiPerPcs = await consumeStockFifo(kodeBarang, -selisih);
    } else {
      await recordIncomingStockBatch(
        kodeBarang: kodeBarang,
        qty: selisih,
        hppSatuan: prod.hargaBeli,
        noPoOrRef: 'OPNAME',
      );
      nilaiPerPcs = prod.hargaBeli;
    }

    final pemakaian = prod.kategori.toLowerCase().contains('bahan') && selisih < 0;
    db.stockMovements.add(StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: Formatters.getCurrentDateTimeStr(),
      kodeBarang: kodeBarang,
      tipe: pemakaian ? 'KELUAR' : 'OPNAME',
      qty: selisih.abs(),
      referensi: pemakaian
          ? 'Pemakaian produksi (opname)'
          : 'Stok Opname Gudang (Selisih: $selisih)',
      saldoSetelah: stokFisik,
      catatan: catatan ?? 'Penyesuaian stok sistem ke fisik',
      kategoriKeluarManual: pemakaian ? KELUAR_PEMAKAIAN_PRODUKSI : null,
      hargaSatuan: nilaiPerPcs,
    ));
    logActivity(
      tipe: 'OPNAME',
      judul: 'Stok Opname: $kodeBarang',
      deskripsi:
          'Sistem: ${prod.stockQty} -> Fisik: $stokFisik (Selisih: $selisih)',
      refId: kodeBarang,
    );
    await _syncProductByKodeSafely(kodeBarang);
  }

  Future<void> catatPemakaianBahan(
    String kodeBarang,
    int qty,
    String? catatan,
  ) async {
    if (qty <= 0) throw ArgumentError('Jumlah pemakaian harus lebih dari 0');
    final prod = db.store.products[kodeBarang];
    if (prod == null) throw ArgumentError('Barang tidak ditemukan');
    if (!prod.kategori.toLowerCase().contains('bahan')) {
      throw ArgumentError('${prod.namaBarang} bukan bahan produksi');
    }
    final sisa = prod.stockQty - qty;
    db.store.products[kodeBarang] = prod.copyWith(stockQty: sisa);
    final fifo = await consumeStockFifo(kodeBarang, qty);
    final modal = fifo > 0.0 ? fifo : prod.hargaBeli;
    db.stockMovements.add(StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: Formatters.getCurrentDateTimeStr(),
      kodeBarang: kodeBarang,
      tipe: 'KELUAR',
      qty: qty,
      referensi: 'Pemakaian produksi',
      saldoSetelah: sisa,
      catatan: (catatan != null && catatan.trim().isNotEmpty) ? catatan : null,
      kategoriKeluarManual: KELUAR_PEMAKAIAN_PRODUKSI,
      hargaSatuan: modal,
    ));
    await _syncProductByKodeSafely(kodeBarang);
  }

  Future<List<SelisihPembelian>> cocokPembelian() async {
    final batas = DateTime.now().millisecondsSinceEpoch - 90 * 24 * 60 * 60 * 1000;
    final masuk = db.stockMovements.where((m) => m.tipe == 'MASUK').toList();
    final utangPerPo = <String, List<HutangPiutangEntity>>{};
    for (final hp in db.store.hutangPiutangs.values) {
      if (hp.poId != null) {
        utangPerPo.putIfAbsent(hp.poId!, () => []).add(hp);
      }
    }
    final out = <SelisihPembelian>[];
    for (final po in db.store.purchaseOrders.values) {
      if (po.status != 'Diterima' || po.createdAt < batas) continue;
      final items = db.store.purchaseOrderItems.values
          .where((i) => i.poId == po.id)
          .toList();
      final terima = masuk
          .where((m) => m.catatan?.contains('Ref: ${po.nomorPO}') == true)
          .toList();
      final qtyTerima = items.fold<int>(
        0,
        (acc, i) =>
            acc +
            terima
                .where((m) => m.kodeBarang == i.kodeBarang)
                .fold<int>(0, (s, m) => s + m.qty),
      );
      final ongkirPerPcs = qtyTerima > 0 ? po.ongkir / qtyTerima : 0.0;
      final masalah = <String>[];
      for (final i in items) {
        final t = terima.where((m) => m.kodeBarang == i.kodeBarang).toList();
        final q = t.fold<int>(0, (s, m) => s + m.qty);
        if (q != i.qty) {
          masalah.add(
              '${i.namaBarang}: dipesan ${Formatters.formatNumber(i.qty)}, diterima ${Formatters.formatNumber(q)}');
        }
        if (q > 0 && i.hargaSatuan > 0.0) {
          final hargaTerima =
              t.fold<double>(0.0, (s, m) => s + m.qty * m.hargaSatuan) / q -
                  ongkirPerPcs;
          if ((hargaTerima - i.hargaSatuan).abs() >
              math.max(0.5, i.hargaSatuan * 0.01)) {
            masalah.add(
                '${i.namaBarang}: harga PO ${Formatters.formatRupiah(i.hargaSatuan)}, dicatat ${Formatters.formatRupiah(hargaTerima)}');
          }
        }
      }
      final nilaiTerima = items.fold<double>(
        0.0,
        (acc, i) =>
            acc +
            terima
                    .where((m) => m.kodeBarang == i.kodeBarang)
                    .fold<int>(0, (s, m) => s + m.qty) *
                i.hargaSatuan,
      );
      final faktur = (utangPerPo[po.id] ?? const [])
          .where((h) => h.statusFaktur == 'TERBIT')
          .fold<double>(0.0, (s, h) => s + h.nominal);
      if (faktur > 0.0 &&
          (faktur - nilaiTerima).abs() > math.max(1000.0, nilaiTerima * 0.01)) {
        masalah.add(
            'Faktur ${Formatters.formatRupiah(faktur)}, nilai barang diterima ${Formatters.formatRupiah(nilaiTerima)} (selisih ${Formatters.formatRupiah(faktur - nilaiTerima)})');
      }
      if (masalah.isNotEmpty) {
        out.add(SelisihPembelian(
          poId: po.id,
          nomorPO: po.nomorPO,
          supplier: db.store.suppliers[po.supplierId]?.nama ?? po.supplierId,
          masalah: masalah,
        ));
      }
    }
    return out;
  }

  Future<List<StokLambat>> stokLambatLaku(
    int hari, [
    String? hariIni,
  ]) async {
    final acuan = LocalDate.parse(normalTanggal(hariIni ?? Formatters.getCurrentDateStr()));
    final terakhirKeluar = <String, String>{};
    for (final m in db.stockMovements.where((m) => m.tipe == 'KELUAR')) {
      final tgl = normalTanggal(m.tanggal);
      final cur = terakhirKeluar[m.kodeBarang];
      if (cur == null || tgl.compareTo(cur) > 0) {
        terakhirKeluar[m.kodeBarang] = tgl;
      }
    }
    final out = <StokLambat>[];
    for (final p in db.store.products.values) {
      if (p.isArchived || p.stockQty <= 0) continue;
      int? diam;
      final lastStr = terakhirKeluar[p.kodeBarang];
      if (lastStr != null) {
        try {
          final lastDt = LocalDate.parse(lastStr).toDateTime();
          diam = acuan.toDateTime().difference(lastDt).inDays;
        } catch (_) {
          // Tanggal rusak dilewati: hanya memengaruhi statistik, bukan data.
        }
      }
      if (diam != null && diam < hari) continue;
      out.add(StokLambat(
        kodeBarang: p.kodeBarang,
        namaBarang: p.namaBarang,
        stok: p.stockQty,
        nilai: p.stockQty * p.hargaBeli,
        hariDiam: diam,
      ));
    }
    out.sort((a, b) => b.nilai.compareTo(a.nilai));
    return out;
  }

  Future<int> terapkanSesiOpname(
    Map<String, int> hitungan,
    String catatan,
  ) async {
    int berubah = 0;
    for (final entry in hitungan.entries) {
      final p = db.store.products[entry.key];
      if (p == null || p.stockQty == entry.value) continue;
      await performStockOpname(entry.key, entry.value, catatan);
      berubah++;
    }
    logActivity(
      tipe: 'OPNAME_SESI',
      judul: 'Sesi Stok Opname',
      deskripsi: '${hitungan.length} barang dihitung, $berubah disesuaikan',
    );
    return berubah;
  }

  // ----------------------------------------------------
  // 3. CUSTOMER MASTER DATA & RIWAYAT
  // ----------------------------------------------------

  List<CustomerEntity> getAllCustomers() {
    final list = db.store.customers.values.toList();
    list.sort((a, b) => a.namaCustomer.compareTo(b.namaCustomer));
    return list;
  }

  CustomerEntity? getCustomerById(String id) => db.store.customers[id];

  Future<void> saveCustomer(CustomerEntity customer) async {
    final baru = !db.store.customers.containsKey(customer.id);
    db.store.customers[customer.id] = customer;
    // Ubah customer dicatat lewat field tracking (nilai lama → baru).
    if (baru) {
      logActivity(
        tipe: 'CUSTOMER',
        judul: 'Customer Baru',
        deskripsi: '${customer.namaCustomer} (${customer.namaBisnis ?? "-"})',
        refId: customer.id,
      );
    }
    try {
      await FirestoreSyncManager.syncCustomer(customer);
    } catch (e) {
      catatGalat('repo.syncCustomer', e);
    }
  }

  Future<int> imporCustomerLama(List<CustomerLama> daftar) async {
    final ada = db.store.customers.values
        .map((c) => c.namaCustomer.trim().toLowerCase())
        .toSet();
    int baru = 0;
    for (int i = 0; i < daftar.length; i++) {
      final c = daftar[i];
      if (!ada.add(c.nama.trim().toLowerCase())) continue;
      await saveCustomer(CustomerEntity(
        id: 'CUST-${DateTime.now().millisecondsSinceEpoch}-$i',
        namaCustomer: c.nama.trim(),
        lokasi: c.lokasi,
      ));
      baru++;
    }
    return baru;
  }

  Future<void> simpanProspek(ProspekEntity p) async {
    final baru = p.copyWith(updatedAt: DateTime.now().millisecondsSinceEpoch);
    db.store.prospeks[baru.id] = baru;
    try {
      await FirestoreSyncManager.syncProspek(baru);
    } catch (e) {
      catatGalat('repo.syncProspek', e);
    }
  }

  Future<void> hapusProspek(ProspekEntity p) async {
    db.store.prospeks.remove(p.id);
    try {
      await FirestoreSyncManager.deleteProspekFromCloud(p.id);
    } catch (e) {
      catatGalat('repo.deleteProspekFromCloud', e);
    }
  }

  Future<String> jadikanCustomer(ProspekEntity p) async {
    if (p.customerId != null) return p.customerId!;
    final customer = CustomerEntity(
      id: 'CUST-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}',
      namaCustomer: p.nama,
      phone: p.wa,
      lokasi: p.lokasi,
    );
    await saveCustomer(customer);
    await simpanProspek(p.copyWith(tahap: 'Deal', customerId: customer.id));
    return customer.id;
  }

  Future<double?> getCustomerPriceForProduct(
    String customerId,
    String kodeBarang,
  ) async {
    final hpp = db.store.hppCustomers['$customerId|$kodeBarang'];
    if (hpp != null && hpp.hargaJual > 0.0) return hpp.hargaJual;
    return db.specialPrices['SP-$customerId-$kodeBarang']?.hargaKhusus;
  }

  /// Satukan harga customer ke satu tempat (HPP Customer hargaJual).
  /// Menyimpan juga ke specialPrices agar sinkronisasi dan data lama tetap konsisten.
  Future<void> saveCustomerSpecialPrice(
    String customerId,
    String kodeBarang,
    double harga,
  ) async {
    final hppKey = '$customerId|$kodeBarang';
    final adaHpp = db.store.hppCustomers[hppKey];
    final sekarang = DateTime.now().millisecondsSinceEpoch;
    final hppBaru = adaHpp != null
        ? adaHpp.copyWith(hargaJual: harga, updatedAt: sekarang)
        : HppCustomerEntity(
            id: hppKey,
            customerId: customerId,
            kodeBarang: kodeBarang,
            hargaJual: harga,
            updatedAt: sekarang,
          );
    db.store.hppCustomers[hppKey] = hppBaru;
    try {
      await FirestoreSyncManager.syncHppCustomer(hppBaru);
    } catch (e) {
      catatGalat('repo.syncHppCustomer', e);
    }

    final id = 'SP-$customerId-$kodeBarang';
    final sp = CustomerSpecialPriceEntity(
      id: id,
      customerId: customerId,
      kodeBarang: kodeBarang,
      hargaKhusus: harga,
    );
    db.specialPrices[id] = sp;
    await FirestoreSyncManager.syncDoc('harga_khusus', id, sp.toJson());
  }

  /// Daftar harga khusus customer dari HPP customer (sumber utama) dan data lama specialPrices.
  List<CustomerSpecialPriceEntity> daftarHargaKhususCustomer(String customerId) {
    final hasil = <String, CustomerSpecialPriceEntity>{};
    // 1. Baca dari HPP customer (satu sumber)
    for (final h in db.store.hppCustomers.values.where((x) => x.customerId == customerId && x.hargaJual > 0)) {
      hasil[h.kodeBarang] = CustomerSpecialPriceEntity(
        id: 'SP-${h.customerId}-${h.kodeBarang}',
        customerId: h.customerId,
        kodeBarang: h.kodeBarang,
        hargaKhusus: h.hargaJual,
      );
    }
    // 2. Baca dari data lama specialPrices bila belum ada di HPP customer
    for (final sp in db.specialPrices.values.where((x) => x.customerId == customerId && x.hargaKhusus > 0)) {
      if (!hasil.containsKey(sp.kodeBarang)) {
        hasil[sp.kodeBarang] = sp;
      }
    }
    return hasil.values.toList();
  }

  Future<KebiasaanCustomer> kebiasaanCustomer(String customerId) async {
    final invs = db.store.invoices.values
        .where((i) =>
            i.customerId == customerId &&
            i.statusPesanan.toLowerCase() != 'batal')
        .toList()
      ..sort((a, b) => normalTanggal(b.tanggal).compareTo(normalTanggal(a.tanggal)));
    final items = <InvoiceItemEntity>[];
    for (final inv in invs) {
      items.addAll(db.store.invoiceItems.values
          .where((it) =>
              it.invoiceId == inv.id &&
              it.itemType.toUpperCase() != 'TUTUP'));
    }
    final cetak = items.where((it) =>
        it.printSablon != null &&
        it.printSablon!.trim().isNotEmpty &&
        it.printSablon != 'Polos').firstOrNull;
    final hargaTerakhir = <String, double>{};
    final barang = <String>[];
    for (final it in items) {
      if (it.hargaSatuan > 0.0 && !hargaTerakhir.containsKey(it.kodeBarang)) {
        hargaTerakhir[it.kodeBarang] = it.hargaSatuan;
      }
      if (!barang.contains(it.kodeBarang)) {
        barang.add(it.kodeBarang);
      }
    }
    return KebiasaanCustomer(
      printSablon: cetak?.printSablon,
      warnaSablon: (cetak?.warnaSablon != null &&
              cetak!.warnaSablon!.trim().isNotEmpty &&
              cetak.warnaSablon != '-')
          ? cetak.warnaSablon
          : null,
      hargaTerakhir: hargaTerakhir,
      barang: barang,
    );
  }

  Future<(double, double?)> bawaanHpp(String? customerId) async {
    final mitra = db.store.suppliers.values
        .where((s) => s.tarifSablonPerPcs > 0)
        .firstOrNull;
    final sablon = mitra?.tarifSablonPerPcs ?? MODAL_SABLON_BAWAAN;
    final kota = customerId != null
        ? db.store.customers[customerId]?.lokasi?.trim().toLowerCase()
        : null;
    double? ongkir;
    if (kota != null && kota.isNotEmpty) {
      final sekota = db.store.customers.values
          .where((c) => c.lokasi?.trim().toLowerCase() == kota)
          .map((c) => c.id)
          .toSet();
      final list = db.store.hppCustomers.values
          .where((h) => sekota.contains(h.customerId) && h.ongkirKirim > 0.0)
          .map((h) => h.ongkirKirim)
          .toList();
      if (list.isNotEmpty) {
        ongkir = list.fold<double>(0.0, (a, b) => a + b) / list.length;
      }
    }
    return (sablon, ongkir);
  }

  Future<CustomerEntity?> addCustomerAddress(
    String customerId,
    String alamat,
  ) async {
    final cust = db.store.customers[customerId];
    if (cust == null) return null;
    final bersih = alamat.trim();
    if (bersih.isEmpty || cust.semuaAlamat().contains(bersih)) return cust;
    final lines = [
      ...(cust.alamatLain ?? '')
          .split(RegExp(r'\r?\n'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty),
      bersih,
    ];
    final updated = cust.copyWith(
      alamatLain: lines.join('\n'),
    );
    db.store.customers[customerId] = updated;
    return updated;
  }

  /// Hapus alamat kirim tambahan. Alamat utama tidak bisa dihapus (ubah di data customer).
  Future<CustomerEntity?> hapusAlamatCustomer(String customerId, String alamat) async {
    final cust = db.store.customers[customerId];
    if (cust == null) return null;
    if (alamat.trim() == cust.alamat.trim()) throw ArgumentError('Alamat utama tidak bisa dihapus. Ubah di data customer.');
    final sisa = (cust.alamatLain ?? '')
        .split(RegExp(r'\r?\n'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && s != alamat.trim())
        .join('\n');
    final updated = cust.copyWith(alamatLain: sisa);
    db.store.customers[customerId] = updated;
    return updated;
  }

  // ----------------------------------------------------
  // 4. INVOICE & MAKE-TO-ORDER ATOMIC CREATION
  // ----------------------------------------------------

  List<InvoiceEntity> getAllInvoices() => db.store.invoices.values.toList();

  Future<ProductEntity?> resolveMatchingLid(
    ProductEntity cupProduct,
    String warnaTutup,
  ) async {
    if (warnaTutup.trim().isEmpty || warnaTutup == '-') return null;
    final allProducts =
        db.store.products.values.where((p) => !p.isArchived).toList();
    final lidProducts = allProducts.where((it) {
      final kat = it.kategori.toLowerCase();
      final kode = it.kodeBarang.toLowerCase();
      final nama = it.namaBarang.toLowerCase();
      return kat == 'tutup' ||
          kat == 'tutup lid' ||
          kode.startsWith('lid-') ||
          kode.startsWith('cap-') ||
          nama.contains('tutup') ||
          nama.contains('lid');
    }).toList();
    if (lidProducts.isEmpty) return null;

    final wt = warnaTutup.toLowerCase();
    final colorMatches = lidProducts.where((it) =>
        it.warna.toLowerCase().contains(wt) ||
        it.namaBarang.toLowerCase().contains(wt) ||
        it.kodeBarang.toLowerCase().contains(wt)).toList();
    final candidates = colorMatches.isNotEmpty ? colorMatches : lidProducts;

    final cupUkuran = cupProduct.ukuran.trim().toLowerCase();
    if (cupUkuran.isNotEmpty && cupUkuran != '-') {
      final sizeMatch = candidates
          .where((it) =>
              it.ukuran.toLowerCase().contains(cupUkuran) ||
              it.namaBarang.toLowerCase().contains(cupUkuran))
          .firstOrNull;
      if (sizeMatch != null) return sizeMatch;
    }
    return candidates.firstOrNull;
  }

  void _validateMoq(List<InvoiceItemEntity> items) {
    if (items.isEmpty) {
      throw ArgumentError('Pilih minimal 1 barang untuk pesanan ini!');
    }
    for (final it in items) {
      if (it.qty <= 0) {
        throw ArgumentError('Qty ${it.namaBarang} harus lebih dari 0.');
      }
    }
  }

  /// H15 (P2-15): Hitung timestamp jatuh tempo berdasarkan tanggal transaksi + termin hari kerja.
  int? hitungDueDateTermin(
    String tanggal,
    String paymentTerms, {
    CustomerEntity? customer,
  }) {
    final hari = switch (paymentTerms) {
      'CASH' || 'DP_COD' || 'lunas' || 'dp' || 'dp30' || 'dp50' => 0,
      'TEMPO_7' || 'tempo7' => 7,
      'TEMPO_14' || 'tempo14' => 14,
      'TEMPO_30' || 'tempo30' => 30,
      final s when s.startsWith('TEMPO_') => int.tryParse(s.substring(6)) ?? 0,
      final s when s.startsWith('tempo') => int.tryParse(s.substring(5)) ?? 0,
      _ => customer?.terminHari ?? 0,
    };
    if (hari <= 0) return null;
    final dt = DateTime.tryParse(normalTanggal(tanggal));
    if (dt == null) return null;
    return JadwalProduksi.majuHariKerja(dt, hari, aturanJadwal(db.store.companyProfile)).millisecondsSinceEpoch;
  }

  ({String paymentTerms, int? dueDate}) _terapkanTerminBawaan(InvoiceEntity invoice) {
    final cust = db.store.customers[invoice.customerId];
    final effectiveTerms = ((invoice.paymentTerms == 'CASH' || invoice.paymentTerms == 'DP_COD') &&
            cust?.kodeTerminDefault != null &&
            cust!.terminHari > 0)
        ? cust.kodeTerminDefault!
        : invoice.paymentTerms;
    final autoDueDate = invoice.dueDate ?? hitungDueDateTermin(invoice.tanggal, effectiveTerms, customer: cust);
    return (paymentTerms: effectiveTerms, dueDate: autoDueDate);
  }

  Future<void> saveDraftInvoice(
    InvoiceEntity invoice,
    List<InvoiceItemEntity> items,
  ) async {
    _validateMoq(items);
    final termin = _terapkanTerminBawaan(invoice);
    db.store.invoices[invoice.id] = invoice.copyWith(
      statusApproval: 'Draft',
      statusPesanan: 'Draft',
      remainingAmount: invoice.totalAkhir,
      paymentTerms: termin.paymentTerms,
      dueDate: termin.dueDate,
    );
    for (final it in items) {
      db.store.invoiceItems[it.id] = it;
    }
    logActivity(
      tipe: 'INVOICE',
      judul: 'Draft Pesanan: ${invoice.nomorInvoice}',
      deskripsi:
          'Total ${Formatters.formatRupiah(invoice.totalAkhir)} • belum memotong stok',
      refId: invoice.id,
    );
  }

  Future<void> confirmDraftInvoice(
    String invoiceId, {
    required bool dpDiterima,
    String rekeningSumber = 'BCA',
    String? buktiDpPath,
  }) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) throw ArgumentError('Pesanan tidak ditemukan');
    if (inv.statusApproval != 'Draft') {
      throw StateError('Pesanan ${inv.nomorInvoice} sudah dikonfirmasi.');
    }
    final items = db.store.invoiceItems.values
        .where((i) => i.invoiceId == invoiceId)
        .toList();
    _validateMoq(items);
    await _confirmInvoiceInTransaction(
      inv.copyWith(statusPesanan: 'Diproses'),
      items,
      buktiDpPath,
      dpDiterima,
      rekeningSumber,
    );
  }

  Future<void> deleteDraftInvoice(String invoiceId) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) return;
    if (inv.statusApproval != 'Draft') {
      throw StateError(
          'Hanya pesanan Draft yang boleh dihapus. Gunakan Batalkan Pesanan.');
    }
    db.store.invoiceItems.removeWhere((_, v) => v.invoiceId == invoiceId);
    db.store.invoices.remove(invoiceId);
  }

  Future<void> createInvoiceAtomic(
    InvoiceEntity invoice,
    List<InvoiceItemEntity> items, {
    String? buktiDpPath,
    bool catatKeCashflow = false,
    String rekeningSumber = 'BCA',
  }) async {
    _validateMoq(items);
    await _confirmInvoiceInTransaction(
      invoice,
      items,
      buktiDpPath,
      catatKeCashflow,
      rekeningSumber,
    );
  }

  bool perluAccOwner(InvoiceEntity invoice, List<InvoiceItemEntity> items) =>
      _perluAccOwner(invoice, items);

  bool _perluAccOwner(InvoiceEntity invoice, List<InvoiceItemEntity> items) {
    final thresholdDiskon =
        db.store.companyProfile?.thresholdApprovalDiskonPersen ?? 15.0;
    final sub = items.fold<double>(0.0, (s, i) => s + i.subtotal);
    final diskon = diskonEfektifPersen(invoice, sub);
    final pendapatan = sub * (1 - diskon / 100.0) * invoice.faktorDpp;
    final totalModal =
        items.fold<double>(0.0, (s, i) => s + i.totalModalPerPcs * i.qty);
    final margin = Formatters.marginPersen(pendapatan, totalModal);
    final marginRendah =
        margin != null && margin < Formatters.MARGIN_MIN_PERSEN;
    final dibawahMoq = items.any((item) {
      final p = db.store.products[item.kodeBarang];
      return p != null && p.moq > 0 && item.qty < p.moq;
    });
    final tanpaDp = invoice.produksiTanpaDp && db.store.customers[invoice.customerId]?.bolehTanpaDp != true;
    // Batas kredit customer terlampaui (audit M1): perlu ACC seperti margin/MOQ.
    final lewatKredit = melewatiBatasKredit(invoice);
    // H3 (P2-3): Modal <= 0 otomatis tahan ACC ("Modal barang belum diisi")
    final modalBelumDiisi = items.any((item) {
      if (item.totalModalPerPcs <= 0.0) return true;
      final p = db.store.products[item.kodeBarang];
      if (p != null && p.hargaBeli <= 0.0) return true;
      return false;
    });
    return diskon >= thresholdDiskon || marginRendah || dibawahMoq || tanpaDp || lewatKredit || modalBelumDiisi;
  }

  void _requireBuktiTransfer(String metodeAtauRekening, String? buktiPath) {
    final lower = metodeAtauRekening.toLowerCase();
    final tunai = lower.contains('tunai') || lower.contains('cash');
    if (!tunai && (buktiPath == null || buktiPath.trim().isEmpty)) {
      throw ArgumentError(
          'Pembayaran transfer wajib melampirkan foto bukti transfer.');
    }
  }

  Future<void> _confirmInvoiceInTransaction(
    InvoiceEntity invoice,
    List<InvoiceItemEntity> items,
    String? buktiDpPath,
    bool catatKeCashflow,
    String rekeningSumber,
  ) async {
    final enrichedItems = <InvoiceItemEntity>[];
    for (final it in items) {
      if (it.totalModalPerPcs <= 0.0) {
        final h = await rincianHpp(invoice.customerId, it.kodeBarang);
        final tutupTerpisah = it.pairedKodeBarang != null &&
            items.any((l) =>
                l.kodeBarang == it.pairedKodeBarang &&
                l.itemType.toUpperCase() == 'TUTUP');
        final tutup = modalTutupPerPcs(it, tutupTerpisah: tutupTerpisah, hargaTutup: db.store.products[it.pairedKodeBarang ?? '']?.hargaBeli ?? 0.0);
        final fee = feeMarketingPerPcs(it, marketing: invoice.marketing, subtotalPesanan: invoice.subtotal);
        enrichedItems.add(it.copyWith(
          modalCup: h.modalCup,
          modalTutup: tutup,
          modalSablon: h.modalSablon,
          feeMarketing: fee,
          ongkirKirim: h.ongkirKirim,
          diskonItem: h.diskon,
          totalModalPerPcs: h.total - h.modalTutup + tutup - h.feeMarketing + fee,
        ));
      } else {
        enrichedItems.add(it);
      }
    }

    final approvalStatus = _perluAccOwner(invoice, enrichedItems)
        ? 'Menunggu Persetujuan'
        : 'Disetujui';
    if (catatKeCashflow && invoice.downPayment > 0) {
      _requireBuktiTransfer(rekeningSumber, buktiDpPath);
      _cekPeriode(invoice.tanggal);
    }
    final dpDiterima = catatKeCashflow ? invoice.downPayment : 0.0;
    final calculatedRemaining =
        (invoice.totalAkhir - dpDiterima).clamp(0.0, double.infinity);
    // H2 (P2-2): Gunakan statusSetelahBayar agar konsisten dengan alur bayar biasa
    // dan tidak menimpa status tahap kirim (Siap Kirim, Dikirim, Selesai, Batal).
    final initialStatusPesanan = statusSetelahBayar(
      invoice.statusPesanan,
      sisa: calculatedRemaining,
      dibayar: dpDiterima,
    );

    final termin = _terapkanTerminBawaan(invoice);
    final invoiceToSave = invoice.copyWith(
      statusApproval: approvalStatus,
      remainingAmount: calculatedRemaining,
      statusPesanan: initialStatusPesanan,
      paymentTerms: termin.paymentTerms,
      dueDate: termin.dueDate,
    );
    db.store.invoices[invoice.id] = invoiceToSave;
    for (final it in enrichedItems) {
      db.store.invoiceItems[it.id] = it;
    }

    if (invoice.downPayment > 0 && catatKeCashflow) {
      final isTunai = rekeningSumber.toLowerCase().contains('tunai');
      final payment = PaymentEntity(
        id: 'PAY-${invoice.id}-DP',
        invoiceId: invoice.id,
        tanggal: invoice.tanggal,
        jumlah: invoice.downPayment,
        metode: isTunai ? 'Kas Tunai' : 'Transfer Bank $rekeningSumber',
        catatan: 'Down Payment (DP) Invoice ${invoice.nomorInvoice}',
        buktiPath: buktiDpPath,
      );
      db.store.payments[payment.id] = payment;

      final cashflow = CashflowTransactionEntity(
        id: 'CSH-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}',
        tanggal: invoice.tanggal,
        nominal: invoice.downPayment,
        kategori: 'Penjualan',
        tipe: 'MASUK',
        metodePembayaran: isTunai ? 'Kas Tunai' : 'Transfer Bank',
        sumberDana: rekeningSumber,
        keterangan: 'DP Invoice ${invoice.nomorInvoice}',
        buktiPath: buktiDpPath,
        invoiceId: invoice.id,
        statusApproval: 'Disetujui',
        referensiTransaksi: invoice.nomorInvoice,
      );
      db.store.cashflowTransactions[cashflow.id] = cashflow;
    }

    await _mulaiProduksiJikaSiap(invoice.id);
    _catatFeeMarketing(invoice.id);
    // Surat jalan tidak terbit di sini: baru dibuat lewat [kirimPesanan] setelah produksi selesai.
  }

  /// Baris yang masuk antrean sablon. Tutup dan cup polos diambil langsung dari stok.
  static bool perluProduksi(InvoiceItemEntity it) =>
      it.itemType.toUpperCase() != 'TUTUP' && (it.printSablon ?? '').trim() != 'Polos';

  /// Satu fungsi standar sisa piutang sebuah invoice:
  /// totalAkhir − semua pembayaran (termasuk DP dan kredit retur) − kredit retur terbuka yang dialokasikan ke invoice ini.
  double sisaPiutang(InvoiceEntity invoice) {
    if (invoice.statusPesanan.toLowerCase() == 'batal') return 0.0;
    final dibayar = db.store.payments.values
        .where((p) => p.invoiceId == invoice.id)
        .fold<double>(0.0, (s, p) => s + p.jumlah);
    final kreditHp = db.store.hutangPiutangs.values
        .where((h) =>
            h.tipe == 'HUTANG' &&
            h.status == 'Belum Lunas' &&
            PREFIX_KREDIT_CUSTOMER.any((p) => h.id.startsWith(p)) &&
            h.keterangan.contains(invoice.nomorInvoice))
        .fold<double>(0.0, (s, h) => s + (h.nominal - _getPaidForHutangPiutang(h.id)));
    return math.max(0.0, invoice.totalAkhir - dibayar - kreditHp);
  }

  /// Pesanan boleh dikirim (Odoo: delivery order "Ready"): disetujui, belum dikirim, dan semua
  /// tugas sablonnya selesai, atau tidak punya baris sablon (polos/tutup) dan sudah boleh jalan (DP / tanpa DP).
  /// Dihitung, bukan dari teks status, karena pembayaran menimpa status menjadi DP/Lunas.
  bool siapDikirim(InvoiceEntity inv) {
    if (inv.statusApproval != 'Disetujui' || inv.tanggalKirim != null) return false;
    if (stokSudahKeluarPembukaan(inv)) return inv.statusPesanan.toLowerCase() != 'batal';
    // Make-to-stock (Odoo: delivery "Waiting" sampai stok tersedia): barang polos/tutup harus ada di gudang.
    if (kurangStokPolos(inv).isNotEmpty) return false;
    final st = inv.statusPesanan.toLowerCase();
    if (st == 'batal' || st == 'dibatalkan' || st == 'draft') return false;
    if (inv.statusPesanan == 'Siap Kirim') return true;
    final tugas = db.taskInvoiceRefs
        .where((r) => r.invoiceId == inv.id)
        .map((r) => db.store.productionTasks[r.taskId])
        .whereType<ProductionTaskEntity>()
        .toList();
    if (tugas.isNotEmpty) return tugas.every((t) => t.status.toLowerCase() == 'selesai');
    final items = db.store.invoiceItems.values.where((i) => i.invoiceId == inv.id).toList();
    if (items.isEmpty || items.any(perluProduksi)) return false;
    final sudahBayar = db.store.payments.values.any((p) => p.invoiceId == inv.id && p.jumlah > 0);
    return sudahBayar || inv.produksiTanpaDp || db.store.customers[inv.customerId]?.bolehTanpaDp == true;
  }

  /// Sebagian hasil produksi sudah jadi tapi pesanan belum utuh siap: tugas lain belum selesai, atau tutup/polos-nya
  /// belum ada stok. Tetap tampil di surat jalan supaya barang yang sudah jadi tidak terasa hilang.
  bool siapSebagian(InvoiceEntity inv) {
    if (siapDikirim(inv) || qtySiapKirim(inv).isEmpty) return false;
    return db.taskInvoiceRefs.where((r) => r.invoiceId == inv.id).map((r) => db.store.productionTasks[r.taskId]).whereType<ProductionTaskEntity>().any((t) => t.status.toLowerCase() == 'selesai' || t.qtyJadi > 0);
  }

  /// Barang polos/tutup (tanpa sablon) yang stoknya belum cukup untuk pesanan ini → kurang berapa pcs.
  /// Stok dibagi menurut urutan pesanan: pesanan disetujui yang lebih dulu dibuat dan belum dikirim didahulukan.
  /// shortcut: tutup yang dibundel di baris cup (qtyTutup) belum ikut dicek; baris tutup terpisah sudah.
  Map<String, int> kurangStokPolos(InvoiceEntity inv) {
    if (stokSudahKeluarPembukaan(inv)) return {};
    final terkirimIni = qtyTerkirim(inv);
    final milik = db.store.invoiceItems.values
        .where((i) => i.invoiceId == inv.id && !perluProduksi(i) && i.qty - (terkirimIni[i.id] ?? 0) > 0)
        .map((i) => i.copyWith(qty: i.qty - (terkirimIni[i.id] ?? 0)))
        .toList();
    if (milik.isEmpty) return const {};
    bool lebihDulu(InvoiceEntity o) => o.createdAt < inv.createdAt || (o.createdAt == inv.createdAt && o.id.compareTo(inv.id) < 0);
    final antre = {
      for (final o in db.store.invoices.values)
        if (o.id != inv.id && o.statusApproval == 'Disetujui' && o.tanggalKirim == null && o.statusPesanan.toLowerCase() != 'batal' && lebihDulu(o)) o.id,
    };
    final dipakai = <String, int>{};
    final terkirimLain = {for (final id in antre) id: qtyTerkirim(db.store.invoices[id]!)};
    for (final it in db.store.invoiceItems.values.where((i) => antre.contains(i.invoiceId) && !perluProduksi(i))) {
      dipakai[it.kodeBarang] = (dipakai[it.kodeBarang] ?? 0) + it.qty - (terkirimLain[it.invoiceId]![it.id] ?? 0);
    }
    final kurang = <String, int>{};
    for (final it in milik) {
      final ada = (db.store.products[it.kodeBarang]?.stockQty ?? 0) - (dipakai[it.kodeBarang] ?? 0);
      if (ada < it.qty) kurang[it.kodeBarang] = (kurang[it.kodeBarang] ?? 0) + it.qty - math.max(0, ada);
      dipakai[it.kodeBarang] = (dipakai[it.kodeBarang] ?? 0) + it.qty;
    }
    return kurang;
  }

  /// Tambah barang ke pesanan yang sedang berjalan (Odoo: baris baru di sales order yang sudah dikonfirmasi).
  /// Tetap satu invoice: total, sisa tagihan, dan ACC margin dihitung ulang. Barang sablon → tugas produksi
  /// tertaut ke pesanan; polos/tutup → diambil dari stok (make-to-stock). Jurnal ikut saat pesanan dikirim.
  Future<void> tambahBarangPesanan(String invoiceId, InvoiceItemEntity item) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) throw ArgumentError('Pesanan tidak ditemukan.');
    if (inv.tanggalKirim != null) throw StateError('Pesanan ${inv.nomorInvoice} sudah dikirim. Buat invoice baru untuk tambahan.');
    if (inv.statusPesanan.toLowerCase() == 'batal') throw StateError('Pesanan sudah dibatalkan.');
    _validateMoq([item]);
    final lama = db.store.invoiceItems.values.where((i) => i.invoiceId == invoiceId).toList();
    // H5 (P2-5): Validasi ketersediaan stok fisik vs dipesan sebelum barang ditambahkan
    final diminta = <String, int>{};
    for (final it in [...lama, item]) {
      diminta[it.kodeBarang] = (diminta[it.kodeBarang] ?? 0) + it.qty;
      final tutup = it.pairedKodeBarang;
      if (tutup != null && it.qtyTutup > 0) diminta[tutup] = (diminta[tutup] ?? 0) + it.qtyTutup;
    }
    await pastikanStokCukup(diminta, kecuali: invoiceId);
    final no = lama.fold<int>(0, (m, i) => math.max(m, i.no)) + 1;
    final h = await rincianHpp(inv.customerId, item.kodeBarang);
    final tutup = modalTutupPerPcs(item, tutupTerpisah: false, hargaTutup: db.store.products[item.pairedKodeBarang ?? '']?.hargaBeli ?? 0.0);
    final fee = feeMarketingPerPcs(item, marketing: inv.marketing, subtotalPesanan: inv.subtotal + item.qty * item.hargaSatuan);
    final baris = item.copyWith(
      id: '$invoiceId-TAMBAH-$no',
      invoiceId: invoiceId,
      no: no,
      subtotal: item.qty * item.hargaSatuan,
      modalCup: h.modalCup,
      modalTutup: tutup,
      modalSablon: perluProduksi(item) ? h.modalSablon : 0.0,
      feeMarketing: fee,
      ongkirKirim: h.ongkirKirim,
      diskonItem: h.diskon,
      totalModalPerPcs: h.total - h.modalTutup + tutup - h.feeMarketing + fee - (perluProduksi(item) ? 0.0 : h.modalSablon),
    );
    // Total ikut aturan invoice: diskon persen, diskon nominal proporsional, dan PPN (bila tidak termasuk harga).
    final rasioDiskonNominal = (inv.subtotal > 0 && inv.diskonNominal > 0)
        ? inv.diskonNominal / inv.subtotal
        : 0.0;
    final diskonNominalTambah =
        (baris.subtotal * (1 - inv.diskonPersen / 100) * rasioDiskonNominal).roundToDouble();
    final kenaPpn = inv.ppnPersen > 0 && !inv.ppnTermasuk ? 1 + inv.ppnPersen / 100 : 1.0;
    final tambah =
        ((baris.subtotal * (1 - inv.diskonPersen / 100) - diskonNominalTambah) * kenaPpn)
            .roundToDouble();
    final acc = _perluAccOwner(inv, [...lama, baris]);
    db.store.invoiceItems[baris.id] = baris;
    db.store.invoices[invoiceId] = inv.copyWith(
      subtotal: inv.subtotal + baris.subtotal,
      diskonNominal: inv.diskonNominal + diskonNominalTambah,
      totalAkhir: inv.totalAkhir + tambah,
      remainingAmount: inv.remainingAmount + tambah,
      statusPesanan: inv.statusPesanan == 'Lunas' ? 'Diproses' : inv.statusPesanan,
      statusApproval: acc ? 'Menunggu Persetujuan' : inv.statusApproval,
    );
    logActivity(tipe: 'INVOICE', judul: 'Barang ditambahkan', deskripsi: '${inv.nomorInvoice}: ${baris.namaBarang} × ${baris.qty}', refId: invoiceId);
    final sudahPunyaTugas = db.taskInvoiceRefs.any((r) => r.invoiceId == invoiceId);
    if (sudahPunyaTugas && perluProduksi(baris)) {
      final t = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      await simpanTugasManual(
        ProductionTaskEntity(
          id: 'TASK-${t.millisecondsSinceEpoch}-${_nextSeq()}-$no',
          nomorTask: 'PRD-${two(t.year % 100)}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}-$no',
          kodeBarang: baris.kodeBarang,
          namaBarang: baris.namaBarang,
          qtyTarget: baris.qty,
          deadlineTanggal: inv.deadlineTanggal ?? Formatters.getCurrentDateStr(),
          deadlineJam: inv.jamDibutuhkan ?? '17:00',
          catatan: 'Tambahan pesanan ${inv.nomorInvoice} • ${baris.qty} ${baris.unit}${(baris.warnaSablon ?? '').isEmpty ? '' : ' • Sablon: ${baris.warnaSablon}'}',
          logoBaru: await logoBaruBawaan(inv.customerId),
          createdAt: t.millisecondsSinceEpoch,
          sumber: 'PESANAN',
        ),
        invoiceId: invoiceId,
      );
    }
  }

  /// Customer tidak jadi mengambil sisa pesanan yang sudah dikirim sebagian (Odoo: "no backorder").
  /// Pesanan ditutup sebesar yang sudah terkirim: baris & total disesuaikan, tugas yang belum jalan dihapus,
  /// cup yang sudah dicetak tapi tidak dikirim jadi sisa sablon customer, kelebihan bayar jadi kredit customer.
  Future<void> tutupSisaPesanan(String invoiceId) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) throw ArgumentError('Pesanan tidak ditemukan.');
    final kiriman = kirimanSebagian(invoiceId);
    if (kiriman.isEmpty || inv.tanggalKirim != null) throw StateError('Hanya untuk pesanan yang sudah dikirim sebagian.');
    final terkirim = qtyTerkirim(inv);
    final items = db.store.invoiceItems.values.where((i) => i.invoiceId == invoiceId).toList();
    var subtotal = 0.0;
    for (final it in items) {
      final q = terkirim[it.id] ?? 0;
      if (q <= 0) {
        db.store.invoiceItems.remove(it.id);
      } else {
        db.store.invoiceItems[it.id] = it.copyWith(qty: q, subtotal: q * it.hargaSatuan, qtyTutup: it.qty > 0 ? (it.qtyTutup * q / it.qty).round() : 0);
        subtotal += q * it.hargaSatuan;
      }
    }
    final terkirimPerKode = <String, int>{};
    for (final it in items) {
      terkirimPerKode[it.kodeBarang] = (terkirimPerKode[it.kodeBarang] ?? 0) + (terkirim[it.id] ?? 0);
    }
    for (final r in db.taskInvoiceRefs.where((r) => r.invoiceId == invoiceId).toList()) {
      final t = db.store.productionTasks[r.taskId];
      if (t == null) continue;
      final dicetak = t.status.toLowerCase() == 'selesai' ? t.qtyTarget : t.qtyJadi;
      final dikirim = math.min(dicetak, terkirimPerKode[t.kodeBarang] ?? 0);
      terkirimPerKode[t.kodeBarang] = (terkirimPerKode[t.kodeBarang] ?? 0) - dikirim;
      if (dicetak <= 0) {
        db.store.productionTasks.remove(t.id);
        db.taskInvoiceRefs.removeWhere((x) => x.taskId == t.id);
        continue;
      }
      final lebih = dicetak - dikirim;
      final selesai = t.copyWith(status: 'Selesai', qtyTarget: dikirim, qtyJadi: dicetak, qtyLebih: t.qtyLebih + lebih, selesaiTimestamp: t.selesaiTimestamp ?? DateTime.now().millisecondsSinceEpoch);
      db.store.productionTasks[t.id] = selesai;
      if (lebih > 0) await _catatSablonLebih(selesai, lebih);
    }
    final total = kiriman.fold<double>(0.0, (a, s) => a + (s.nilaiKirim ?? 0.0));
    final dibayar = db.store.payments.values.where((p) => p.invoiceId == invoiceId).fold<double>(0.0, (a, p) => a + p.jumlah);
    final tglTerakhir = kiriman.last.tanggal;
    db.store.invoices[invoiceId] = inv.copyWith(
      subtotal: subtotal,
      totalAkhir: total,
      remainingAmount: math.max(0.0, total - dibayar),
      tanggalKirim: tglTerakhir,
      statusPesanan: dibayar >= total - 0.5 ? 'Lunas' : inv.statusPesanan,
      catatan: [if ((inv.catatan ?? '').trim().isNotEmpty) inv.catatan!.trim(), 'Sisa pesanan ditutup (customer tidak mengambil sisa).'].join('\n'),
    );
    if (dibayar - total > 0.5) {
      final id = 'HTG-LEBIH-TUTUP-$invoiceId';
      db.store.hutangPiutangs[id] = HutangPiutangEntity(
        id: id,
        tipe: 'HUTANG',
        pihakId: inv.customerId,
        pihak: db.store.customers[inv.customerId]?.namaCustomer ?? 'Customer',
        keterangan: 'Kelebihan bayar ${inv.nomorInvoice} setelah sisa pesanan ditutup (refund atau potong ke pesanan berikutnya)',
        nominal: dibayar - total,
        tanggal: tglTerakhir,
      );
    }
    logActivity(tipe: 'INVOICE', judul: 'Sisa pesanan ditutup', deskripsi: '${inv.nomorInvoice}: ditutup sebesar ${Formatters.formatRupiah(total)}', refId: invoiceId);
  }

  /// Kiriman bertahap (SJ dengan rincian) sebuah pesanan, urut waktu.
  List<SuratJalanEntity> kirimanSebagian(String invoiceId) =>
      db.store.suratJalans.values.where((s) => s.invoiceId == invoiceId && s.rincian != null).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  /// Pcs yang sudah dikirim per baris invoice (id baris → pcs).
  Map<String, int> qtyTerkirim(InvoiceEntity inv) {
    final hasil = <String, int>{};
    final bertahap = kirimanSebagian(inv.id);
    if (bertahap.isEmpty) {
      if (inv.tanggalKirim == null) return hasil;
      for (final it in db.store.invoiceItems.values.where((i) => i.invoiceId == inv.id)) {
        hasil[it.id] = it.qty;
      }
      return hasil;
    }
    for (final sj in bertahap) {
      for (final e in sj.rincian!.entries) {
        hasil[e.key] = (hasil[e.key] ?? 0) + e.value;
      }
    }
    return hasil;
  }

  /// Pcs yang bisa dikirim sekarang per baris: barang sablon = hasil cetak tugasnya (selesai = target, berjalan =
  /// jumlah jadi) dikurangi yang sudah dikirim; polos/tutup = sisa pesanan sebatas stok gudang.
  Map<String, int> qtySiapKirim(InvoiceEntity inv) {
    if (inv.statusApproval != 'Disetujui' || inv.tanggalKirim != null || inv.statusPesanan.toLowerCase() == 'batal') return const {};
    final sudah = qtyTerkirim(inv);
    final jadi = <String, int>{};
    for (final r in db.taskInvoiceRefs.where((r) => r.invoiceId == inv.id)) {
      final t = db.store.productionTasks[r.taskId];
      if (t == null) continue;
      jadi[t.kodeBarang] = (jadi[t.kodeBarang] ?? 0) + (t.status.toLowerCase() == 'selesai' ? t.qtyTarget : t.qtyJadi);
    }
    final stok = <String, int>{};
    final hasil = <String, int>{};
    final sudahJadi = stokSudahKeluarPembukaan(inv) ||
        (inv.statusPesanan == 'Siap Kirim' && !db.taskInvoiceRefs.any((r) => r.invoiceId == inv.id));
    final items = db.store.invoiceItems.values.where((i) => i.invoiceId == inv.id).toList()..sort((a, b) => a.no.compareTo(b.no));
    for (final it in items) {
      final sisa = it.qty - (sudah[it.id] ?? 0);
      if (sisa <= 0) continue;
      int bisa;
      if (perluProduksi(it)) {
        final dicetak = sudahJadi ? it.qty : math.min(it.qty, jadi[it.kodeBarang] ?? 0);
        if (!sudahJadi) jadi[it.kodeBarang] = (jadi[it.kodeBarang] ?? 0) - dicetak;
        bisa = math.max(0, dicetak - (sudah[it.id] ?? 0));
      } else {
        final ada = stok[it.kodeBarang] ?? (db.store.products[it.kodeBarang]?.stockQty ?? 0);
        bisa = math.max(0, math.min(sisa, ada));
        stok[it.kodeBarang] = ada - bisa;
      }
      if (bisa > 0) hasil[it.id] = math.min(bisa, sisa);
    }
    return hasil;
  }

  /// Kirim sebagian (Odoo: delivery bertahap + backorder): satu invoice, beberapa surat jalan. Stok keluar dan
  /// jurnal penjualan/HPP per kiriman; kiriman yang menuntaskan semua baris menandai pesanan dikirim.
  Future<SuratJalanEntity> kirimSebagian({
    required String invoiceId,
    required Map<String, int> qty,
    required String namaKurir,
    required String fotoKurir,
    String? tanggal,
  }) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) throw ArgumentError('Pesanan $invoiceId tidak ditemukan.');
    if (inv.tanggalKirim != null) throw StateError('Pesanan ${inv.nomorInvoice} sudah terkirim semua.');
    if (inv.statusApproval != 'Disetujui') throw StateError('Pesanan ${inv.nomorInvoice} belum disetujui.');
    final kurir = namaKurir.trim();
    if (kurir.isEmpty) throw ArgumentError('Nama kurir wajib diisi.');
    if (fotoKurir.trim().isEmpty) throw ArgumentError('Foto kurir dan barang wajib diambil.');
    final pilih = {for (final e in qty.entries) if (e.value > 0) e.key: e.value};
    if (pilih.isEmpty) throw ArgumentError('Isi jumlah barang yang dikirim.');
    final siap = qtySiapKirim(inv);
    final items = {for (final i in db.store.invoiceItems.values.where((i) => i.invoiceId == invoiceId)) i.id: i};
    for (final e in pilih.entries) {
      final it = items[e.key];
      if (it == null) throw ArgumentError('Baris ${e.key} bukan bagian pesanan ini.');
      if (e.value > (siap[e.key] ?? 0)) {
        throw StateError('${it.namaBarang}: ${e.value} pcs melebihi yang siap dikirim (${siap[e.key] ?? 0} pcs).');
      }
    }
    final sudah = qtyTerkirim(inv);
    final lama = kirimanSebagian(invoiceId);
    final ke = lama.length + 1;
    final now = DateTime.now();
    final tgl = tanggal ?? Formatters.getCurrentDateStr();
    final jam = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    var hpp = 0.0, nilai = 0.0;
    for (final e in pilih.entries) {
      final it = items[e.key]!;
      final q = e.value;
      if (stokSudahKeluarPembukaan(inv)) {
        nilai += q * it.hargaSatuan;
        continue;
      }
      final prod = db.store.products[it.kodeBarang];
      if (prod == null) throw ArgumentError('Barang ${it.kodeBarang} tidak ada di master.');
      final saldo = prod.stockQty - q;
      db.store.products[it.kodeBarang] = prod.copyWith(stockQty: saldo);
      final fifo = await ambilStokFifo(it.kodeBarang, q);
      hpp += fifo.hpp * q;
      final dulu = sudah[it.id] ?? 0;
      db.store.invoiceItems[it.id] = it.copyWith(
        hppFifoPerPcs: (it.hppFifoPerPcs * dulu + fifo.hpp * q) / (dulu + q),
        asalBatch: [if ((it.asalBatch ?? '').isNotEmpty) it.asalBatch!, 'Kirim $ke: ${fifo.asal}'].join(' | '),
      );
      db.stockMovements.add(StockMovementEntity(
        id: db.nextMovementId(),
        tanggal: Formatters.getCurrentDateTimeStr(),
        kodeBarang: it.kodeBarang,
        tipe: 'KELUAR',
        qty: q,
        referensi: 'Invoice ${inv.nomorInvoice} kiriman ke-$ke',
        saldoSetelah: saldo,
        catatan: 'Penjualan, kirim sebagian (FIFO)',
        invoiceId: inv.id,
        hargaSatuan: it.hargaSatuan,
      ));
      // Tutup yang dibundel ikut keluar sebanding.
      final lidQ = it.qty > 0 ? (it.qtyTutup * q / it.qty).round() : 0;
      final warnaTutup = it.warnaTutup?.trim() ?? '-';
      if (lidQ > 0 && warnaTutup.isNotEmpty && warnaTutup != '-') {
        final lid = (it.pairedKodeBarang == null ? null : db.store.products[it.pairedKodeBarang!]) ?? await resolveMatchingLid(prod, warnaTutup);
        if (lid != null) {
          final cur = db.store.products[lid.kodeBarang]!;
          db.store.products[lid.kodeBarang] = cur.copyWith(stockQty: cur.stockQty - lidQ);
          final f = await ambilStokFifo(lid.kodeBarang, lidQ);
          hpp += f.hpp * lidQ;
          db.stockMovements.add(StockMovementEntity(
            id: db.nextMovementId(),
            tanggal: Formatters.getCurrentDateTimeStr(),
            kodeBarang: lid.kodeBarang,
            tipe: 'KELUAR',
            qty: lidQ,
            referensi: 'Invoice ${inv.nomorInvoice} kiriman ke-$ke $REF_TUTUP_BUNDLING',
            saldoSetelah: cur.stockQty - lidQ,
            catatan: 'Penjualan bundling tutup, kirim sebagian',
            invoiceId: inv.id,
            hargaSatuan: cur.hargaBeli,
          ));
        }
      }
      nilai += q * it.hargaSatuan;
      await _syncProductByKodeSafely(it.kodeBarang);
    }
    final kenaPpn = inv.ppnPersen > 0 && !inv.ppnTermasuk ? 1 + inv.ppnPersen / 100 : 1.0;
    nilai = (nilai * (1 - inv.diskonPersen / 100) * kenaPpn).roundToDouble();
    final tuntas = items.values.every((it) => (sudah[it.id] ?? 0) + (pilih[it.id] ?? 0) >= it.qty);
    // Kiriman terakhir menutup selisih pembulatan supaya total penjualan = total invoice.
    if (tuntas) nilai = inv.totalAkhir - lama.fold<double>(0.0, (a, s) => a + (s.nilaiKirim ?? 0.0));
    final sj = SuratJalanEntity(
      id: 'SJ-$invoiceId-K$ke',
      nomorSuratJalan: await generateNextSuratJalanNumber(),
      invoiceId: invoiceId,
      tanggal: tgl,
      createdAt: now.millisecondsSinceEpoch,
      namaKurir: kurir,
      jamKeluar: jam,
      fotoKurir: fotoKurir,
      catatan: 'Kiriman ke-$ke${tuntas ? ' (terakhir)' : ''}',
      status: 'DALAM_PENGIRIMAN',
      rincian: pilih,
      nilaiKirim: nilai,
      hppKirim: hpp,
    );
    db.store.suratJalans[sj.id] = sj;
    _ongkirOtomatis(sj.id);
    if (tuntas) db.store.invoices[invoiceId] = db.store.invoices[invoiceId]!.copyWith(tanggalKirim: tgl);
    logActivity(
      tipe: 'DELIVERY',
      judul: tuntas ? 'Kiriman terakhir' : 'Kirim sebagian',
      deskripsi: '${inv.nomorInvoice} · SJ ${sj.nomorSuratJalan} · ${pilih.values.fold(0, (a, b) => a + b)} pcs · $kurir',
      refId: sj.id,
    );
    return sj;
  }

  /// Serahkan pesanan ke kurir (Odoo: validasi delivery order). Surat jalan terbit di sini,
  /// foto kurir + barang wajib, stok keluar dan reservasi dilepas.
  Future<SuratJalanEntity> kirimPesanan({
    required String invoiceId,
    required String namaKurir,
    required String fotoKurir,
    String? tanggal,
  }) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) throw ArgumentError('Pesanan $invoiceId tidak ditemukan.');
    if (inv.tanggalKirim != null) throw StateError('Pesanan ${inv.nomorInvoice} sudah dikirim.');
    if (!siapDikirim(inv)) {
      throw StateError('Pesanan ${inv.nomorInvoice} belum selesai produksi. Surat jalan dibuat setelah produksi selesai.');
    }
    if (kirimanSebagian(invoiceId).isNotEmpty) {
      final sudah = qtyTerkirim(inv);
      return kirimSebagian(
        invoiceId: invoiceId,
        qty: {
          for (final it in db.store.invoiceItems.values.where((i) => i.invoiceId == invoiceId))
            if (it.qty - (sudah[it.id] ?? 0) > 0) it.id: it.qty - (sudah[it.id] ?? 0),
        },
        namaKurir: namaKurir,
        fotoKurir: fotoKurir,
        tanggal: tanggal,
      );
    }
    final kurir = namaKurir.trim();
    if (kurir.isEmpty) throw ArgumentError('Nama kurir wajib diisi.');
    if (fotoKurir.trim().isEmpty) throw ArgumentError('Foto kurir dan barang wajib diambil.');
    final now = DateTime.now();
    final jam = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    var sj = db.store.suratJalans.values.where((x) => x.invoiceId == invoiceId).firstOrNull;
    sj ??= SuratJalanEntity(
      id: 'SJ-$invoiceId',
      nomorSuratJalan: await generateNextSuratJalanNumber(),
      invoiceId: invoiceId,
      tanggal: tanggal ?? Formatters.getCurrentDateStr(),
      createdAt: now.millisecondsSinceEpoch,
    );
    sj = sj.copyWith(
      namaKurir: kurir,
      jamKeluar: jam,
      fotoKurir: fotoKurir,
      catatan: 'Siap Muat',
      status: 'DALAM_PENGIRIMAN',
    );
    final tgl = tanggal ?? Formatters.getCurrentDateStr();
    final items = db.store.invoiceItems.values
        .where((i) => i.invoiceId == invoiceId)
        .toList();

    // Snapshot state untuk atomisitas & rollback bila ada kegagalan di stok
    final prevSj = db.store.suratJalans[sj.id];
    final prevInv = db.store.invoices[invoiceId];
    final prevMovementsLength = db.stockMovements.length;
    final prevBatchesLength = db.stockBatches.length;
    final prevProducts = {
      for (final it in items)
        if (db.store.products.containsKey(it.kodeBarang))
          it.kodeBarang: db.store.products[it.kodeBarang]!,
    };

    try {
      if (!stokSudahKeluarPembukaan(inv)) {
        await _deductStockForInvoice(inv, items);
      }
      db.store.invoices[invoiceId] = inv.copyWith(tanggalKirim: tgl);
      for (final it in items) {
        await _syncProductByKodeSafely(it.kodeBarang);
      }
      db.store.suratJalans[sj.id] = sj;
      _ongkirOtomatis(sj.id);
      logActivity(
        tipe: 'DELIVERY',
        judul: 'Pesanan dikirim',
        deskripsi: '${inv.nomorInvoice} · SJ ${sj.nomorSuratJalan} · $kurir · jam $jam',
        refId: sj.id,
      );
      return db.store.suratJalans[sj.id]!;
    } catch (e) {
      if (prevSj != null) {
        db.store.suratJalans[sj.id] = prevSj;
      } else {
        db.store.suratJalans.remove(sj.id);
      }
      if (prevInv != null) {
        final curVersi = db.store.invoices[invoiceId]?.versi ?? prevInv.versi;
        db.store.invoices[invoiceId] = prevInv.copyWith(versi: math.max(curVersi, prevInv.versi));
      }
      if (db.stockMovements.length > prevMovementsLength) {
        db.stockMovements.length = prevMovementsLength;
      }
      if (db.stockBatches.length > prevBatchesLength) {
        db.stockBatches.length = prevBatchesLength;
      }
      for (final entry in prevProducts.entries) {
        db.store.products[entry.key] = entry.value;
      }
      rethrow;
    }
  }

  Future<void> _mulaiProduksiJikaSiap(String invoiceId) async {
    final invoice = db.store.invoices[invoiceId];
    if (invoice == null) return;
    if (invoice.statusApproval != 'Disetujui' ||
        invoice.statusPesanan.toLowerCase() == 'batal') {
      return;
    }
    if (db.taskInvoiceRefs.any((r) => r.invoiceId == invoiceId)) return;
    if (tanpaProduksiPembukaan(invoice)) return;

    final sudahBayar = db.store.payments.values
            .where((p) => p.invoiceId == invoiceId)
            .fold<double>(0.0, (s, p) => s + p.jumlah) >
        0.0;
    final bolehTanpaDp =
        db.store.customers[invoice.customerId]?.bolehTanpaDp == true;
    if (!sudahBayar && !bolehTanpaDp && !invoice.produksiTanpaDp) return;

    final items = db.store.invoiceItems.values
        .where((i) => i.invoiceId == invoiceId)
        .toList();
    if (items.isNotEmpty && !items.any(perluProduksi)) {
      // Semua polos/tutup: tidak ada tugas sablon, langsung siap dikirim dari stok.
      if (invoice.tanggalKirim == null) {
        db.store.invoices[invoiceId] = invoice.copyWith(statusPesanan: 'Siap Kirim');
      }
      return;
    }
    final dipesanLain = await stokDipesan(kecuali: invoiceId, termasukMenunggu: false);
    final logoBaru = await logoBaruBawaan(invoice.customerId);
    final sudahKeluar = invoice.tanggalKirim != null;

    final availableStock = <String, int>{};
    final byKode = <String, List<InvoiceItemEntity>>{};
    for (final it in items) {
      byKode.putIfAbsent(it.kodeBarang, () => []).add(it);
    }
    for (final entry in byKode.entries) {
      final kode = entry.key;
      final list = entry.value;
      availableStock[kode] = (db.store.products[kode]?.stockQty ?? 0) -
          (dipesanLain[kode] ?? 0) +
          (sudahKeluar ? list.fold<int>(0, (s, i) => s + i.qty) : 0);
    }

    for (final it in items) {
      final int available = availableStock[it.kodeBarang] ?? 0;
      final int defisitQty = math.max<int>(0, it.qty - math.max<int>(0, available));
      final isDefisit = defisitQty > 0;
      availableStock[it.kodeBarang] = available - it.qty;
      if (!perluProduksi(it)) continue;

      final taskId =
          'TASK-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}-${it.no}';
      // Sama dengan app Kotlin: PRD-yyMMdd-HHmm-<no baris>, tidak terulang setelah app dibuka ulang.
      final t = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final taskNumber = 'PRD-${two(t.year % 100)}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}-${it.no}';
      // Cup kurang tidak lagi Urgent: tugas menunggu barang di jadwal (menunggu_barang.dart).
      final urgencyLevel = (invoice.deadlineTanggal != null &&
                  invoice.deadlineTanggal == invoice.tanggal
              ? 'Tinggi'
              : 'Sedang');

      final sb = StringBuffer('Pesanan Inv ${invoice.nomorInvoice} • ${it.qty} ${it.unit}');
      if (it.warnaSablon != null && it.warnaSablon!.trim().isNotEmpty) {
        sb.write(' • Sablon: ${it.warnaSablon}');
      }
      if (it.printSablon != null && it.printSablon!.trim().isNotEmpty) {
        sb.write(' • ${it.printSablon}');
      }
      if (it.ukuranLogo != null && it.ukuranLogo!.trim().isNotEmpty) {
        sb.write(' • Logo ${it.ukuranLogo} cm');
      }
      if (isDefisit) {
        sb.write(' • (Defisit Stok: $defisitQty PCS)');
      }

      final newTask = ProductionTaskEntity(
        id: taskId,
        nomorTask: taskNumber,
        kodeBarang: it.kodeBarang,
        namaBarang: it.namaBarang,
        qtyTarget: it.qty,
        deadlineTanggal: invoice.deadlineTanggal ??
            (invoice.tanggal.trim().isNotEmpty
                ? invoice.tanggal
                : Formatters.getCurrentDateStr()),
        deadlineJam: invoice.jamDibutuhkan ?? '17:00',
        urgency: urgencyLevel,
        isAutoMTO: isDefisit,
        status: 'Menunggu',
        catatan: sb.toString(),
        desainPath: invoice.desainPath,
        logoBaru: logoBaru,
      );
      db.store.productionTasks[newTask.id] = newTask;
      final ref = ProductionTaskInvoiceCrossRef(
        taskId: taskId,
        invoiceId: invoice.id,
        qtyDefisit: isDefisit ? defisitQty : it.qty,
      );
      db.taskInvoiceRefs.add(ref);
      await FirestoreSyncManager.syncDoc('task_invoice_refs', '${ref.taskId}__${ref.invoiceId}', ref.toJson());
    }
  }

  /// Produksi tanpa DP untuk satu invoice. Owner: langsung berlaku dan produksi dimulai.
  /// Admin: invoice kembali menunggu ACC Owner (pembayaran ditahan sampai disetujui).
  Future<void> izinProduksiTanpaDp(String invoiceId, {required bool owner}) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null || inv.statusPesanan.toLowerCase() == 'batal') return;
    if (owner) {
      // Izin ini hanya soal DP. Alasan ACC lain (margin, MOQ, diskon, kredit) tidak ikut disetujui diam-diam.
      final items = db.store.invoiceItems.values.where((i) => i.invoiceId == invoiceId).toList();
      final alasanLain = _perluAccOwner(inv.copyWith(produksiTanpaDp: false), items);
      if (inv.statusApproval != 'Disetujui' && alasanLain) {
        db.store.invoices[invoiceId] = inv.copyWith(produksiTanpaDp: true, accOwner: false, statusApproval: 'Menunggu Persetujuan');
        return;
      }
      db.store.invoices[invoiceId] = inv.copyWith(produksiTanpaDp: true, accOwner: true, statusApproval: 'Disetujui');
      await _mulaiProduksiJikaSiap(invoiceId);
    } else {
      db.store.invoices[invoiceId] = inv.copyWith(produksiTanpaDp: true, accOwner: false, statusApproval: 'Menunggu Persetujuan');
    }
  }

  /// Salin spesifikasi (diameter, tinggi, gramatur, area cetak, kemasan) ke SKU sejenis (beda warna).
  Future<int> terapkanSpesifikasi(ProductEntity sumber, List<String> kodeBarang) async {
    var n = 0;
    final adaKemasan = (sumber.kemasanId ?? '').isNotEmpty;
    for (final kode in kodeBarang) {
      final p = db.store.products[kode];
      if (p == null || kode == sumber.kodeBarang) continue;
      await saveProduct(
          p.copyWith(
            diameterAtas: sumber.diameterAtas,
            diameterBawah: sumber.diameterBawah,
            tinggiCup: sumber.tinggiCup,
            beratPerPcs: sumber.beratPerPcs,
            areaCetak: sumber.areaCetak,
            kemasanId: adaKemasan ? sumber.kemasanId : null,
            uomDusToPcs: adaKemasan ? sumber.uomDusToPcs : null,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
          isNew: false);
      n++;
    }
    return n;
  }

  /// Model = kategori, material, ukuran, dan bentuk sama (SKU satu model biasanya hanya beda warna).
  String kunciModel(ProductEntity p) => [p.kategori, p.material, p.ukuran, p.bottomType].map((x) => x.trim().toLowerCase()).join('|');

  /// SKU sejenis = satu model dengan [p].
  List<ProductEntity> skuSejenis(ProductEntity p) {
    final k = kunciModel(p);
    return db.store.products.values.where((x) => x.kodeBarang != p.kodeBarang && !x.isArchived && kunciModel(x) == k).toList();
  }

  /// Isi data kirim & spesifikasi sekali untuk semua SKU satu model. Nilai 0 / kosong tidak mengubah data lama.
  Future<int> isiSpesifikasiModel(List<String> kodeBarang,
      {String kemasanId = '', double gram = 0, double dAtas = 0, double dBawah = 0, double tinggi = 0}) async {
    final k = kemasanId.isEmpty ? null : kemasan().where((x) => x.id == kemasanId).firstOrNull;
    var n = 0;
    for (final kode in kodeBarang) {
      final p = db.store.products[kode];
      if (p == null) continue;
      await saveProduct(
          p.copyWith(
            kemasanId: k?.id,
            uomDusToPcs: k?.isiDus,
            beratPerPcs: gram > 0 ? gram : null,
            diameterAtas: dAtas > 0 ? dAtas : null,
            diameterBawah: dBawah > 0 ? dBawah : null,
            tinggiCup: tinggi > 0 ? tinggi : null,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
          isNew: false);
      n++;
    }
    return n;
  }

  Future<void> setBolehTanpaDp(String customerId, bool boleh) async {
    final cust = db.store.customers[customerId];
    if (cust == null) return;
    final updated = cust.copyWith(bolehTanpaDp: boleh);
    db.store.customers[customerId] = updated;
    if (boleh) {
      for (final inv in db.store.invoices.values
          .where((i) => i.customerId == customerId)) {
        await _mulaiProduksiJikaSiap(inv.id);
      }
    }
  }

  Future<void> _deductStockForInvoice(
    InvoiceEntity invoice,
    List<InvoiceItemEntity> items,
  ) async {
    final nowStr = Formatters.getCurrentDateTimeStr();
    for (final it in items) {
      final prod = db.store.products[it.kodeBarang];
      if (prod == null) {
        throw ArgumentError(
            'Barang dengan kode ${it.kodeBarang} tidak ditemukan di master!');
      }
      final newStock = prod.stockQty - it.qty;
      db.store.products[it.kodeBarang] = prod.copyWith(stockQty: newStock);
      final fifo = await ambilStokFifo(it.kodeBarang, it.qty);
      db.store.invoiceItems[it.id] = it.copyWith(hppFifoPerPcs: fifo.hpp, asalBatch: fifo.asal);

      db.stockMovements.add(StockMovementEntity(
        id: db.nextMovementId(),
        tanggal: nowStr,
        kodeBarang: it.kodeBarang,
        tipe: 'KELUAR',
        qty: it.qty,
        referensi: 'Invoice ${invoice.nomorInvoice}',
        saldoSetelah: newStock,
        catatan: newStock < 0
            ? 'MINUS! Make-to-Order dipicu untuk menutupi defisit'
            : 'Penjualan Invoice (FIFO)',
        invoiceId: invoice.id,
        hargaSatuan: it.hargaSatuan,
      ));

      final lidColor = it.warnaTutup?.trim() ?? '-';
      if (lidColor.isEmpty || lidColor == '-' || it.qtyTutup <= 0) continue;
      final lidProduct = (it.pairedKodeBarang == null ? null : db.store.products[it.pairedKodeBarang!]) ??
          await resolveMatchingLid(prod, lidColor);
      if (lidProduct == null) continue;
      final curLid = db.store.products[lidProduct.kodeBarang]!;
      final newLidStock = curLid.stockQty - it.qtyTutup;
      db.store.products[lidProduct.kodeBarang] =
          curLid.copyWith(stockQty: newLidStock);
      final fifoTutup = await ambilStokFifo(lidProduct.kodeBarang, it.qtyTutup);
      final baris = db.store.invoiceItems[it.id]!;
      db.store.invoiceItems[it.id] = baris.copyWith(asalBatch: '${baris.asalBatch} | Tutup ${lidProduct.kodeBarang}: ${fifoTutup.asal}');

      db.stockMovements.add(StockMovementEntity(
        id: db.nextMovementId(),
        tanggal: nowStr,
        kodeBarang: lidProduct.kodeBarang,
        tipe: 'KELUAR',
        qty: it.qtyTutup,
        referensi: 'Invoice ${invoice.nomorInvoice} $REF_TUTUP_BUNDLING',
        saldoSetelah: newLidStock,
        catatan: 'Penjualan Bundling Tutup (${it.qtyTutup} pcs)',
        invoiceId: invoice.id,
        hargaSatuan: curLid.hargaBeli,
      ));
    }
  }

  /// Invoice tidak boleh terbit melebihi stok tersedia (stok fisik − dipesan pesanan lain).
  Future<void> pastikanStokCukup(Map<String, int> diminta, {String? kecuali}) async {
    final dipesan = await stokDipesan(kecuali: kecuali);
    final kurang = <String>[];
    for (final e in diminta.entries) {
      final p = db.store.products[e.key];
      final tersedia = (p?.stockQty ?? 0) - (dipesan[e.key] ?? 0);
      if (e.value > tersedia) kurang.add('${p?.namaBarang ?? e.key}: tersedia ${Formatters.formatNumber(math.max(0, tersedia))}, diminta ${Formatters.formatNumber(e.value)}');
    }
    if (kurang.isNotEmpty) throw ArgumentError('Stok kurang, invoice tidak bisa diterbitkan. ${kurang.join('; ')}');
  }

  /// Sama dengan [pastikanStokCukup] untuk draft yang akan dikonfirmasi: cup dan tutup bundelnya.
  Future<void> pastikanStokInvoice(String invoiceId) async {
    final diminta = <String, int>{};
    for (final it in db.store.invoiceItems.values.where((i) => i.invoiceId == invoiceId)) {
      diminta[it.kodeBarang] = (diminta[it.kodeBarang] ?? 0) + it.qty;
      final tutup = it.pairedKodeBarang;
      if (tutup != null && it.qtyTutup > 0) diminta[tutup] = (diminta[tutup] ?? 0) + it.qtyTutup;
    }
    await pastikanStokCukup(diminta, kecuali: invoiceId);
  }

  /// Stok yang sudah dipesan pesanan belum terkirim. Pesanan menunggu ACC ikut memesan ([termasukMenunggu]), supaya dua
  /// invoice tidak menjual cup yang sama. Perencanaan produksi dan saran restock memakai hanya yang sudah disetujui.
  Future<Map<String, int>> stokDipesan({String? kecuali, bool termasukMenunggu = true}) async {
    final hasil = <String, int>{};
    for (final inv in db.store.invoices.values) {
      if (inv.id == kecuali ||
          !(inv.statusApproval == 'Disetujui' || (termasukMenunggu && inv.statusApproval == 'Menunggu Persetujuan')) ||
          inv.tanggalKirim != null ||
          inv.statusPesanan.toLowerCase() == 'batal' ||
          stokSudahKeluarPembukaan(inv)) {
        continue;
      }
      final items = db.store.invoiceItems.values
          .where((i) => i.invoiceId == inv.id)
          .toList();
      final terkirim = qtyTerkirim(inv);
      for (final it in items) {
        hasil[it.kodeBarang] = (hasil[it.kodeBarang] ?? 0) + it.qty - (terkirim[it.id] ?? 0);
        final lidColor = it.warnaTutup?.trim() ?? '-';
        if (lidColor.isEmpty || lidColor == '-' || it.qtyTutup <= 0) continue;
        final prod = db.store.products[it.kodeBarang];
        if (prod == null) continue;
        // Sama dengan pemotongan stok: tutup pilihan di baris dulu, baru tebakan dari warna.
        final lid = (it.pairedKodeBarang == null ? null : db.store.products[it.pairedKodeBarang!]) ??
            await resolveMatchingLid(prod, lidColor);
        if (lid != null) {
          hasil[lid.kodeBarang] = (hasil[lid.kodeBarang] ?? 0) + it.qtyTutup;
        }
      }
    }
    return hasil;
  }

  bool _sudahBerangkat(SuratJalanEntity sj) {
    return (sj.namaKurir != null &&
            sj.namaKurir!.trim().isNotEmpty &&
            sj.catatan != 'Kurir Belum Diisi') ||
        (sj.namaPenerima != null && sj.namaPenerima!.trim().isNotEmpty);
  }

  Future<int> keluarkanStokTerkirim([String? hariIni]) async {
    final tgl = hariIni ?? Formatters.getCurrentDateStr();
    final siap = db.store.invoices.values.where((it) {
      if (it.statusApproval != 'Disetujui' ||
          it.tanggalKirim != null ||
          it.statusPesanan.toLowerCase() == 'batal') {
        return false;
      }
      if (kirimanSebagian(it.id).isNotEmpty) return false; // stok keluar per kiriman
      final sj = db.store.suratJalans.values
          .where((s) => s.invoiceId == it.id)
          .firstOrNull;
      return sj != null && _sudahBerangkat(sj);
    }).toList();

    for (final inv in siap) {
      final segar = db.store.invoices[inv.id];
      if (segar == null || segar.tanggalKirim != null) continue;
      final items = db.store.invoiceItems.values
          .where((i) => i.invoiceId == segar.id)
          .toList();
      if (!stokSudahKeluarPembukaan(segar)) await _deductStockForInvoice(segar, items);
      db.store.invoices[segar.id] = segar.copyWith(tanggalKirim: tgl);
      for (final it in items) {
        await _syncProductByKodeSafely(it.kodeBarang);
      }
    }
    return siap.length;
  }

  Future<InvoiceWithDetails?> getInvoiceWithDetails(String invoiceId) async {
    final invoice = db.store.invoices[invoiceId] ??
        db.store.invoices.values
            .where((i) => i.nomorInvoice == invoiceId)
            .firstOrNull;
    if (invoice == null) return null;
    final customer = db.store.customers[invoice.customerId];
    final items = db.store.invoiceItems.values
        .where((i) => i.invoiceId == invoice.id)
        .toList();
    final payments = db.store.payments.values
        .where((p) => p.invoiceId == invoice.id)
        .toList();
    final suratJalan = (db.store.suratJalans.values.where((s) => s.invoiceId == invoice.id).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)))
        .firstOrNull;

    final totalPaid = payments.fold<double>(0.0, (s, p) => s + p.jumlah);
    final remaining =
        (invoice.totalAkhir - totalPaid).clamp(0.0, double.infinity);
    final status = (totalPaid >= invoice.totalAkhir && invoice.totalAkhir > 0)
        ? 'Lunas'
        : (totalPaid > 0 ? 'DP' : 'Belum Bayar');

    return InvoiceWithDetails(
      invoice: invoice,
      customer: customer,
      items: items,
      payments: payments,
      suratJalan: suratJalan,
      totalPaid: totalPaid,
      remainingBalance: remaining,
      paymentStatus: status,
    );
  }

  Future<void> recordInvoicePaymentWithProof({
    required String invoiceId,
    required double jumlah,
    required String tanggal,
    required String metode,
    String? buktiPath,
    String? sumberDana = 'BCA',
    String? catatan,
    String? requestId,
  }) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) throw ArgumentError('Invoice tidak ditemukan!');
    if (jumlah <= 0.0) {
      throw ArgumentError('Nominal pembayaran harus lebih dari 0');
    }

    final payId = (requestId != null && requestId.trim().isNotEmpty)
        ? 'PAY-$invoiceId-${requestId.trim()}'
        : 'PAY-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}';

    // Idempotensi: jika ID pembayaran ini sudah pernah dicatat, jangan lakukan duplikasi
    if (db.store.payments.containsKey(payId)) {
      return;
    }

    if (inv.statusApproval == 'Draft') {
      throw StateError(
          'Pesanan ${inv.nomorInvoice} masih Draft. Konfirmasi pesanan dulu sebelum mencatat pembayaran.');
    }
    if (inv.statusPesanan.toLowerCase() == 'batal') {
      throw StateError('Pesanan ${inv.nomorInvoice} sudah dibatalkan.');
    }
    if (inv.statusApproval.toLowerCase() == 'menunggu persetujuan') {
      throw StateError(
          'Invoice ${inv.nomorInvoice} masih Menunggu Persetujuan Owner! Pembayaran & Cashflow tidak dapat dicatat sebelum disetujui.');
    }
    _requireBuktiTransfer(metode, buktiPath);
    _cekPeriode(tanggal);

    final sudahBayar = db.store.payments.values
        .where((p) => p.invoiceId == invoiceId)
        .toList();
    final slotTerpakai =
        sudahBayar.where((p) => p.metode != METODE_KREDIT_RETUR && p.jumlah > 0).length;
    if (slotTerpakai >= MAKS_PEMBAYARAN_INVOICE) {
      throw StateError(
          'Invoice ${inv.nomorInvoice} sudah ${MAKS_PEMBAYARAN_INVOICE}x dibayar (maksimal $MAKS_PEMBAYARAN_INVOICE).');
    }
    final sisa = inv.totalAkhir -
        sudahBayar.fold<double>(0.0, (s, p) => s + p.jumlah);
    if (slotTerpakai == MAKS_PEMBAYARAN_INVOICE - 1 && jumlah < sisa - 0.5) {
      throw StateError(
          'Pembayaran ke-$MAKS_PEMBAYARAN_INVOICE harus melunasi sisa ${Formatters.formatRupiah(sisa)}.');
    }

    final dipakaiTagihan = math.min(jumlah, math.max(0.0, sisa));
    final kelebihan = jumlah - dipakaiTagihan;
    final oleh = pencatatAktif();
    final payment = PaymentEntity(
      id: payId,
      invoiceId: invoiceId,
      tanggal: tanggal,
      jumlah: dipakaiTagihan,
      metode: metode,
      catatan: catatan,
      buktiPath: buktiPath,
      oleh: oleh,
    );
    final hp = kelebihan > 0.5
        ? HutangPiutangEntity(
            id: 'HTG-LEBIH-${payment.id}',
            tipe: 'HUTANG',
            pihakId: inv.customerId,
            pihak: db.store.customers[inv.customerId]?.namaCustomer ?? 'Customer',
            keterangan:
                'Kelebihan bayar ${inv.nomorInvoice} (refund atau potong ke pesanan berikutnya)',
            nominal: kelebihan,
            tanggal: tanggal,
          )
        : null;

    final cshId = (requestId != null && requestId.trim().isNotEmpty)
        ? 'CSH-$invoiceId-${requestId.trim()}'
        : 'CSH-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}';
    final cashflow = CashflowTransactionEntity(
      id: cshId,
      tanggal: tanggal,
      nominal: jumlah,
      kategori: 'Penjualan',
      tipe: 'MASUK',
      metodePembayaran: metode,
      sumberDana: sumberDana,
      keterangan:
          'Pelunasan/Pembayaran Invoice ${inv.nomorInvoice}${catatan != null ? ' ($catatan)' : ''}',
      buktiPath: buktiPath,
      invoiceId: invoiceId,
      statusApproval: 'Disetujui',
      referensiTransaksi: inv.nomorInvoice,
      oleh: oleh,
    );

    final totalPaid = sudahBayar.fold<double>(0.0, (s, p) => s + p.jumlah) + dipakaiTagihan;
    final preRemaining = (inv.totalAkhir - totalPaid).clamp(0.0, double.infinity);
    final preStatus = statusSetelahBayar(inv.statusPesanan, sisa: preRemaining, dibayar: totalPaid);
    final invoiceForBatch = inv.copyWith(
      remainingAmount: preRemaining,
      statusPesanan: preStatus,
      versi: inv.versi + 1,
    );

    // H13 (P2-13): Tulis payment, kas, invoice, dan hutang lebih bayar secara atomik sebelum mengubah state lokal.
    final committedToCloud = await FirestoreSyncManager.commitPaymentBatch(
      payment: dipakaiTagihan > 0.0 ? payment : null,
      cashflow: cashflow,
      invoice: invoiceForBatch,
      hutangLebihBayar: hp,
    );

    if (dipakaiTagihan > 0.0) {
      db.store.payments[payment.id] = payment;
    }
    if (hp != null) {
      db.store.hutangPiutangs[hp.id] = hp;
    }
    await _mulaiProduksiJikaSiap(invoiceId);
    db.store.cashflowTransactions[cashflow.id] = cashflow;

    final currentInv = db.store.invoices[invoiceId] ?? inv;
    final newRemaining =
        (currentInv.totalAkhir - totalPaid).clamp(0.0, double.infinity);
    final newStatus = statusSetelahBayar(currentInv.statusPesanan, sisa: newRemaining, dibayar: totalPaid);

    db.store.invoices[invoiceId] = currentInv.copyWith(
      remainingAmount: newRemaining,
      statusPesanan: newStatus,
    );
    if (committedToCloud) {
      db.log.upsert['payments']?.remove(payment.id);
      db.log.upsert['cashflowTransactions']?.remove(cashflow.id);
      if (hp != null) db.log.upsert['hutangPiutangs']?.remove(hp.id);
      if (newStatus == invoiceForBatch.statusPesanan) {
        db.log.upsert['invoices']?.remove(invoiceId);
      }
    }
    _catatFeeMarketing(invoiceId);

    final remainingOverdue = getCustomerOverdueInvoices(inv.customerId);
    if (remainingOverdue.isEmpty) {
      for (final ci in db.store.invoices.values
          .where((i) => i.customerId == inv.customerId)
          .toList()) {
        db.store.invoices[ci.id] = ci.copyWith(isCreditLocked: false);
      }
    }
  }

  Future<void> recordPayment(
    String invoiceId,
    double jumlah,
    String tanggal,
    String metode,
    String? catatan,
  ) =>
      recordInvoicePaymentWithProof(
        invoiceId: invoiceId,
        jumlah: jumlah,
        tanggal: tanggal.isEmpty ? Formatters.getCurrentDateStr() : tanggal,
        metode: metode,
        buktiPath: null,
        sumberDana: sumberDanaFromMetode(metode),
        catatan: catatan,
      );

  String? sumberDanaFromMetode(String metode) {
    final lower = metode.toLowerCase();
    if (lower.contains('tunai') || lower.contains('cash')) return null;
    final stripped = metode.replaceFirst('Transfer Bank', '').trim();
    return stripped.isEmpty ? 'BCA' : stripped;
  }

  Future<void> recordInvoiceRefund({
    required String invoiceId,
    required double jumlah,
    required String tanggal,
    required String metode,
    String? sumberDana,
    String? catatan,
  }) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) throw ArgumentError('Invoice tidak ditemukan!');
    final totalPaid = db.store.payments.values
        .where((p) => p.invoiceId == invoiceId)
        .fold<double>(0.0, (s, p) => s + p.jumlah);
    if (jumlah <= 0.0) throw ArgumentError('Nominal refund harus lebih dari 0');
    _cekPeriode(tanggal);
    if (jumlah > totalPaid + 0.01) {
      throw ArgumentError(
          'Refund ${Formatters.formatRupiah(jumlah)} melebihi total dibayar ${Formatters.formatRupiah(totalPaid)}');
    }

    final payment = PaymentEntity(
      id: 'PAY-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}-RF',
      invoiceId: invoiceId,
      tanggal: tanggal,
      jumlah: -jumlah,
      metode: metode,
      catatan: 'Refund${catatan != null ? ': $catatan' : ''}',
    );
    db.store.payments[payment.id] = payment;

    final cashflow = CashflowTransactionEntity(
      id: 'CSH-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}',
      tanggal: tanggal,
      nominal: jumlah,
      kategori: 'Refund Penjualan',
      tipe: 'KELUAR',
      metodePembayaran: metode,
      sumberDana: sumberDana,
      keterangan:
          'Refund Invoice ${inv.nomorInvoice}${catatan != null ? ' ($catatan)' : ''}',
      invoiceId: invoiceId,
      statusApproval: 'Disetujui',
      referensiTransaksi: inv.nomorInvoice,
    );
    db.store.cashflowTransactions[cashflow.id] = cashflow;

    final newPaid = totalPaid - jumlah;
    final newRem = (inv.totalAkhir - newPaid).clamp(0.0, double.infinity);
    db.store.invoices[invoiceId] = inv.copyWith(
      remainingAmount: newRem,
      statusPesanan: statusSetelahBayar(inv.statusPesanan, sisa: math.max(1.0, newRem), dibayar: newPaid),
    );
  }

  Future<List<String>> alasanPerluApproval(String invoiceId) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) return const [];
    final items = db.store.invoiceItems.values
        .where((i) => i.invoiceId == invoiceId)
        .toList();
    final threshold =
        db.store.companyProfile?.thresholdApprovalDiskonPersen ?? 15.0;
    final out = <String>[];
    final sub = items.fold<double>(0.0, (s, i) => s + i.subtotal);
    final diskon = diskonEfektifPersen(inv, sub);
    if (diskon >= threshold) {
      out.add('Diskon ${diskon.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')}% ≥ batas ${threshold.toInt()}%');
    }
    final margin = Formatters.marginPersen(
      sub * (1 - diskon / 100.0) * inv.faktorDpp,
      items.fold<double>(0.0, (s, i) => s + i.totalModalPerPcs * i.qty),
    );
    if (margin != null && margin < Formatters.MARGIN_MIN_PERSEN) {
      out.add(
          'Margin ${margin.toStringAsFixed(1).replaceAll('.', ',')}% < ${Formatters.MARGIN_MIN_PERSEN.toInt()}%');
    }
    for (final item in items) {
      final p = db.store.products[item.kodeBarang];
      if (p != null && p.moq > 0 && item.qty < p.moq) {
        out.add(
            '${item.namaBarang}: ${Formatters.formatNumber(item.qty)} pcs < MOQ ${Formatters.formatNumber(p.moq)}');
      }
    }
    // H3 (P2-3): Alasan penahanan modal barang belum diisi
    final modalBelumDiisi = items.any((item) {
      if (item.totalModalPerPcs <= 0.0) return true;
      final p = db.store.products[item.kodeBarang];
      if (p != null && p.hargaBeli <= 0.0) return true;
      return false;
    });
    if (modalBelumDiisi) {
      out.add('Modal barang belum diisi');
    }
    if (inv.produksiTanpaDp && db.store.customers[inv.customerId]?.bolehTanpaDp != true) {
      out.add('Produksi tanpa DP (belum ada pembayaran)');
    }
    return out;
  }

  Future<bool> isProduksiDimulai(String invoiceId) async {
    final taskIds = db.taskInvoiceRefs
        .where((r) => r.invoiceId == invoiceId)
        .map((r) => r.taskId)
        .toSet();
    return taskIds
        .map((id) => db.store.productionTasks[id])
        .whereType<ProductionTaskEntity>()
        .any((t) => t.status.toLowerCase() != 'menunggu');
  }

  Future<void> cancelInvoice(
    String invoiceId, {
    Map<String, int> qtyDisablon = const {},
  }) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null || inv.statusPesanan.toLowerCase() == 'batal') return;
    if (kirimanSebagian(invoiceId).isNotEmpty) {
      throw StateError('Pesanan ${inv.nomorInvoice} sudah dikirim sebagian. Barang yang terkirim dikembalikan lewat Retur.');
    }

    final netPaid = db.store.payments.values
        .where((p) => p.invoiceId == invoiceId)
        .fold<double>(0.0, (s, p) => s + p.jumlah);
    if (netPaid > 0.5) {
      throw StateError(
          'Invoice ${inv.nomorInvoice} masih memiliki pembayaran ${Formatters.formatRupiah(netPaid)}. Catat refund dulu sebelum membatalkan.');
    }

    var keluar = db.stockMovements
        .where((m) => m.invoiceId == invoiceId && m.tipe == 'KELUAR')
        .map((m) => (m.kodeBarang, m.qty))
        .toList();
    if (keluar.isEmpty &&
        inv.statusApproval == 'Disetujui' &&
        inv.tanggalKirim != null) {
      keluar = db.store.invoiceItems.values
          .where((i) => i.invoiceId == invoiceId)
          .map((i) => (i.kodeBarang, i.qty))
          .toList();
    }

    final nowStr = Formatters.getCurrentDateTimeStr();
    final itemsInv = db.store.invoiceItems.values
        .where((i) => i.invoiceId == invoiceId)
        .toList();

    if (inv.statusApproval == 'Disetujui' && inv.tanggalKirim == null) {
      for (final entry in qtyDisablon.entries) {
        final kode = entry.key;
        final scrap = entry.value;
        if (scrap <= 0) continue;
        final prod = db.store.products[kode];
        if (prod == null) continue;
        final sisa = prod.stockQty - scrap;
        db.store.products[kode] = prod.copyWith(stockQty: sisa);
        final fifo = await consumeStockFifo(kode, scrap);
        final modal = fifo > 0.0 ? fifo : prod.hargaBeli;
        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: nowStr,
          kodeBarang: kode,
          tipe: 'SCRAP',
          qty: scrap,
          referensi: 'Batal Invoice ${inv.nomorInvoice}',
          saldoSetelah: sisa,
          catatan: 'Sudah disablon sebelum dikirim, tidak bisa dijual lagi',
          invoiceId: invoiceId,
          hargaSatuan: modal,
        ));
        await _syncProductByKodeSafely(kode);
      }
    }

    final sisaScrap = Map<String, int>.from(qtyDisablon);
    for (final (kode, qty) in keluar) {
      final prod = db.store.products[kode];
      if (prod == null) continue;
      final scrap = (sisaScrap[kode] ?? 0).clamp(0, qty);
      sisaScrap[kode] = (sisaScrap[kode] ?? 0) - scrap;
      final kembali = qty - scrap;
      final restoredStock = prod.stockQty + kembali;
      final itemMatch =
          itemsInv.where((i) => i.kodeBarang == kode).firstOrNull;
      final modalAsli = (itemMatch != null && itemMatch.hppFifoPerPcs > 0.0)
          ? itemMatch.hppFifoPerPcs
          : prod.hargaBeli;
      if (kembali > 0) {
        db.store.products[kode] = prod.copyWith(stockQty: restoredStock);
        await recordIncomingStockBatch(
          kodeBarang: kode,
          qty: kembali,
          hppSatuan: modalAsli,
          noPoOrRef: 'BATAL ${inv.nomorInvoice}',
        );
        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: nowStr,
          kodeBarang: kode,
          tipe: 'BATAL_INVOICE',
          qty: kembali,
          referensi: 'Batal Invoice ${inv.nomorInvoice}',
          saldoSetelah: restoredStock,
          catatan: 'Pengembalian stok karena invoice dibatalkan',
          invoiceId: invoiceId,
          hargaSatuan: modalAsli,
        ));
        await _syncProductByKodeSafely(kode);
      }
      if (scrap > 0) {
        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: nowStr,
          kodeBarang: kode,
          tipe: 'SCRAP',
          qty: scrap,
          referensi: 'Batal Invoice ${inv.nomorInvoice}',
          saldoSetelah: restoredStock,
          catatan: 'Sudah disablon, tidak bisa dijual lagi',
          invoiceId: invoiceId,
          hargaSatuan: modalAsli,
        ));
      }
    }

    final activeTasks = db.store.productionTasks.values
        .where((t) => t.status.toLowerCase() != 'selesai')
        .toList();
    for (final t in activeTasks) {
      final refs = db.taskInvoiceRefs
          .where((r) => r.taskId == t.id && r.invoiceId == invoiceId)
          .toList();
      for (final r in refs) {
        final newTarget = math.max(0, t.qtyTarget - r.qtyDefisit);
        db.taskInvoiceRefs
            .removeWhere((x) => x.taskId == t.id && x.invoiceId == invoiceId);
        if (newTarget == 0) {
          db.store.productionTasks.remove(t.id);
        } else {
          db.store.productionTasks[t.id] = t.copyWith(qtyTarget: newTarget);
        }
      }
    }

    db.store.invoices[invoiceId] = inv.copyWith(statusPesanan: 'Batal');
    final feeId = _idFeeMarketing(invoiceId);
    if (db.store.hutangPiutangs.containsKey(feeId)) {
      if (_getPaidForHutangPiutang(feeId) <= 0.0) {
        db.store.hutangPiutangs.remove(feeId);
      } else {
        // Keputusan owner 2026-11-08: fee yang sudah dibayar jadi piutang ke marketing (potong fee berikutnya).
        _koreksiFeeMarketing(inv, inv.subtotal, 'BATAL-$invoiceId');
      }
    }
  }

  // ----------------------------------------------------
  // 5. CASHFLOW TRANSACTIONS & REKONSILIASI
  // ----------------------------------------------------

  Future<void> recordManualCashflow(
    CashflowTransactionEntity transaction,
  ) async {
    _cekPeriode(transaction.tanggal);
    final lama = db.store.cashflowTransactions[transaction.id];
    if (lama != null) _cekPeriode(lama.tanggal);
    final status = (transaction.statusApproval.trim().isNotEmpty &&
            transaction.statusApproval != 'Disetujui' &&
            transaction.statusApproval != 'APPROVED')
        ? transaction.statusApproval
        : 'Disetujui';
    final finalTx = transaction.copyWith(statusApproval: status);
    db.store.cashflowTransactions[finalTx.id] = finalTx;
  }

  static String idSaldoAwal(String rekening) =>
      'SALDO-AWAL-${rekening.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '-')}';

  /// Saldo awal per rekening, cara Odoo (jurnal pembuka: Kas lawan Ekuitas Saldo Awal).
  /// Disimpan sebagai transaksi kas ber-id tetap per rekening, jadi tersinkron ke cloud dan sama di semua HP.
  /// Nominal 0 menghapusnya.
  Future<void> setSaldoAwalRekening(
    String rekening,
    double nominal,
    String tanggal, {
    bool tunai = false,
  }) async {
    final id = idSaldoAwal(rekening);
    if (nominal <= 0) {
      final lama = db.store.cashflowTransactions[id];
      if (lama != null) await deleteManualCashflow(lama);
      return;
    }
    await recordManualCashflow(CashflowTransactionEntity(
      id: id,
      tanggal: tanggal,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      nominal: nominal,
      kategori: KATEGORI_SALDO_AWAL,
      tipe: 'MASUK',
      metodePembayaran: tunai ? 'Tunai' : 'Transfer Bank',
      sumberDana: rekening,
      keterangan: 'Saldo awal $rekening',
      statusApproval: 'Disetujui',
      createdAt: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  /// Saldo awal yang sudah dicatat, per nama rekening.
  Map<String, CashflowTransactionEntity> saldoAwalPerRekening() => {
        for (final t in db.store.cashflowTransactions.values
            .where((t) => t.kategori == KATEGORI_SALDO_AWAL))
          (t.sumberDana ?? 'Kas Tunai'): t,
      };

  /// Kategori kas yang pernah dipakai (dari data cloud), di luar kategori sistem.
  /// Ganti tabel kategori lokal Kotlin: kategori buatan sendiri ikut muncul di semua HP.
  List<String> kategoriKasTerpakai(bool masuk) {
    final out = <String>{};
    for (final t in db.store.cashflowTransactions.values) {
      if ((t.tipe == 'MASUK') != masuk) continue;
      if (t.invoiceId != null || t.hutangPiutangId != null) continue;
      if (t.kategori == KATEGORI_TRANSFER_INTERNAL ||
          t.kategori == KATEGORI_SALDO_AWAL ||
          KATEGORI_EKUITAS.contains(t.kategori)) {
        continue;
      }
      if (t.kategori.trim().isNotEmpty) out.add(t.kategori.trim());
    }
    return out.toList()..sort();
  }

  Future<void> recordInternalTransfer(
    String dariRekening,
    String keRekening,
    double nominal,
    String tanggal, [
    String keterangan = '',
  ]) async {
    if (nominal <= 0.0) {
      throw ArgumentError('Nominal transfer harus lebih dari 0');
    }
    if (dariRekening == keRekening) {
      throw ArgumentError('Rekening asal dan tujuan harus berbeda');
    }
    _cekPeriode(tanggal);
    final ref = 'TRF-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}';
    CashflowTransactionEntity leg(String tipe, String rekening) {
      final isTunai = rekening.toLowerCase().contains('tunai');
      return CashflowTransactionEntity(
        id: '$ref-$tipe',
        tanggal: tanggal,
        nominal: nominal,
        kategori: KATEGORI_TRANSFER_INTERNAL,
        tipe: tipe,
        metodePembayaran: isTunai ? 'Tunai' : 'Transfer Bank',
        sumberDana: isTunai ? null : rekening,
        keterangan:
            'Pindah dana $dariRekening → $keRekening${keterangan.trim().isNotEmpty ? ' ($keterangan)' : ''}',
        statusApproval: 'Disetujui',
        referensiTransaksi: ref,
      );
    }

    db.store.cashflowTransactions['$ref-KELUAR'] = leg('KELUAR', dariRekening);
    db.store.cashflowTransactions['$ref-MASUK'] = leg('MASUK', keRekening);
  }

  Future<void> approveInvoice(String invoiceId) async {
    final invoice = db.store.invoices[invoiceId];
    if (invoice == null || invoice.statusApproval == 'Disetujui') return;

    // H1 (P2-1): Cek ulang ketersediaan stok fisik & terpesan sebelum menyetujui
    await pastikanStokInvoice(invoiceId);

    db.store.invoices[invoiceId] = invoice.copyWith(
      statusApproval: 'Disetujui',
      accOwner: true,
    );
    await _mulaiProduksiJikaSiap(invoiceId);
    _catatFeeMarketing(invoiceId);

    if (invoice.downPayment > 0) {
      final existingCashflow = db.store.cashflowTransactions.values
          .where((c) => c.invoiceId == invoiceId)
          .firstOrNull;
      if (existingCashflow == null) {
        final payments = db.store.payments.values
            .where((p) => p.invoiceId == invoiceId)
            .toList();
        final dpPayment = payments
                .where((p) => p.id == 'PAY-${invoice.id}-DP')
                .firstOrNull ??
            payments.firstOrNull;
        if (dpPayment != null) {
          final cashflow = CashflowTransactionEntity(
            id: 'CSH-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}',
            tanggal: invoice.tanggal,
            nominal: invoice.downPayment,
            kategori: 'Penjualan',
            tipe: 'MASUK',
            metodePembayaran: dpPayment.metode == 'Kas Tunai'
                ? 'Kas Tunai'
                : 'Transfer Bank',
            sumberDana: dpPayment.metode
                    .replaceFirst('Transfer Bank', '')
                    .trim()
                    .isEmpty
                ? 'BCA'
                : dpPayment.metode.replaceFirst('Transfer Bank', '').trim(),
            keterangan: 'DP Invoice ${invoice.nomorInvoice} (Disetujui)',
            buktiPath: dpPayment.buktiPath,
            invoiceId: invoice.id,
            statusApproval: 'Disetujui',
            referensiTransaksi: invoice.nomorInvoice,
          );
          db.store.cashflowTransactions[cashflow.id] = cashflow;
        }
      } else if (existingCashflow.statusApproval != 'Disetujui') {
        db.store.cashflowTransactions[existingCashflow.id] =
            existingCashflow.copyWith(statusApproval: 'Disetujui');
      }
    }
  }

  Future<void> rejectInvoice(String invoiceId, [String? alasan]) async {
    final invoice = db.store.invoices[invoiceId];
    if (invoice == null) return;
    db.store.invoices[invoiceId] = invoice.copyWith(
      statusApproval: 'Ditolak',
      alasanPenolakan: alasan,
    );
    final sudahDibayar = db.store.payments.values
        .where((p) => p.invoiceId == invoiceId)
        .fold<double>(0.0, (s, p) => s + p.jumlah);
    if (sudahDibayar > 0.5) {
      final hp = HutangPiutangEntity(
        id: 'HTG-REFUND-$invoiceId',
        tipe: 'HUTANG',
        pihakId: invoice.customerId,
        pihak:
            db.store.customers[invoice.customerId]?.namaCustomer ?? 'Customer',
        keterangan:
            'DP pesanan ${invoice.nomorInvoice} yang ditolak (refund atau potong ke pesanan lain)',
        nominal: sudahDibayar,
        tanggal: Formatters.getCurrentDateStr(),
      );
      db.store.hutangPiutangs[hp.id] = hp;
    }

    final activeTasks = db.store.productionTasks.values
        .where((t) => t.status.toLowerCase() != 'selesai')
        .toList();
    for (final t in activeTasks) {
      final refs = db.taskInvoiceRefs
          .where((r) => r.taskId == t.id && r.invoiceId == invoiceId)
          .toList();
      for (final r in refs) {
        final newTarget = math.max(0, t.qtyTarget - r.qtyDefisit);
        db.taskInvoiceRefs
            .removeWhere((x) => x.taskId == t.id && x.invoiceId == invoiceId);
        if (newTarget == 0) {
          db.store.productionTasks.remove(t.id);
        } else {
          db.store.productionTasks[t.id] = t.copyWith(qtyTarget: newTarget);
        }
      }
    }
  }

  Future<void> approveCashflow(String transactionId) async {
    final tx = db.store.cashflowTransactions[transactionId];
    if (tx != null) {
      db.store.cashflowTransactions[transactionId] =
          tx.copyWith(statusApproval: 'Disetujui');
    }
  }

  Future<void> rejectCashflow(String transactionId, [String? alasan]) async {
    final tx = db.store.cashflowTransactions[transactionId];
    if (tx != null) {
      db.store.cashflowTransactions[transactionId] =
          tx.copyWith(statusApproval: 'Ditolak');
    }
  }

  Future<void> deleteManualCashflow(
    CashflowTransactionEntity transaction,
  ) async {
    if (transaction.invoiceId != null) {
      throw StateError(
          'Transaksi kas dari invoice tidak boleh dihapus manual dari cashflow!');
    }
    _cekPeriode(db.store.cashflowTransactions[transaction.id]?.tanggal ?? transaction.tanggal);
    db.store.cashflowTransactions.remove(transaction.id);
    if (transaction.hutangPiutangId != null) {
      final hpId = transaction.hutangPiutangId!;
      final hp = db.store.hutangPiutangs[hpId];
      if (hp != null) {
        final paid = _getPaidForHutangPiutang(hpId);
        final status = (hp.nominal - paid <= 0.5) ? 'Lunas' : 'Belum Lunas';
        db.store.hutangPiutangs[hpId] = hp.copyWith(status: status);
      }
    }
  }

  // ----------------------------------------------------
  // 6. HUTANG & PIUTANG MANUAL + JURNAL & LAPORAN
  // ----------------------------------------------------

  double _getPaidForHutangPiutang(String hpId) {
    return db.store.cashflowTransactions.values
        .where((tx) =>
            tx.hutangPiutangId == hpId &&
            tx.statusApproval != 'Menunggu Persetujuan' &&
            tx.statusApproval != 'Ditolak')
        .fold<double>(0.0, (s, tx) => s + tx.nominal);
  }

  /// Sisa hutang/piutang setelah cicilan yang sah dan nota kredit retur (T30).
  double sisaHutangPiutang(HutangPiutangEntity hp) {
    if (hp.nominal <= 0) return 0.0;
    final kredit = db.store.hutangPiutangs.values
        .where((x) =>
            x.tipe == hp.tipe &&
            x.nominal < 0 &&
            ((hp.poId != null && x.poId == hp.poId) ||
                x.id.contains(hp.id) ||
                x.keterangan.contains(hp.id)))
        .fold(0.0, (s, x) => s + x.nominal.abs());
    return math.max(0.0, hp.nominal - kredit - _getPaidForHutangPiutang(hp.id));
  }

  Future<void> saveHutangPiutang(HutangPiutangEntity item) async {
    db.store.hutangPiutangs[item.id] = item;
    try {
      await FirestoreSyncManager.syncHutangPiutang(item);
    } catch (e) {
      catatGalat('repo.syncHutangPiutang', e);
    }
  }

  Future<HutangPiutangEntity> recordSupplierDebtOnReceipt(
    String supplierName,
    double nominal,
    String tanggal,
    String noReferensi, [
    String? poId,
    String? perkiraanFaktur,
  ]) async {
    if (nominal <= 0.0) {
      throw ArgumentError('Nominal utang harus lebih dari 0');
    }
    final supId = idSupplierDari(supplierName);
    final supplier = db.store.suppliers[supId] ??
        db.store.suppliers.values
            .where((s) => s.nama.toLowerCase() == supplierName.trim().toLowerCase())
            .firstOrNull;
    final pihak = supplier?.nama ?? (supplierName.trim().isEmpty ? 'Supplier Pabrik' : supplierName.trim());
    final termin = supplier?.terminHari ?? 30;
    final hutang = HutangPiutangEntity(
      id: 'HTG-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}',
      tipe: 'HUTANG',
      pihak: pihak,
      pihakId: supplier?.id ?? supId,
      keterangan:
          'Pembelian barang (Ref: ${noReferensi.trim().isEmpty ? "-" : noReferensi})',
      nominal: nominal,
      tanggal: tanggal,
      jatuhTempo: _addDays(perkiraanFaktur ?? tanggal, termin),
      status: 'Belum Lunas',
      statusFaktur: 'MENUNGGU',
      perkiraanFaktur: perkiraanFaktur,
      poId: poId,
    );
    await saveHutangPiutang(hutang);
    return hutang;
  }

  Future<void> completeSupplierInvoice(
    String hutangId,
    String nomorFaktur,
    String tanggalFaktur, {
    double biayaTambahan = 0.0,
    double potongan = 0.0,
    List<BarisFaktur> baris = const [],
  }) async {
    if (nomorFaktur.trim().isEmpty) {
      throw ArgumentError('Nomor faktur wajib diisi');
    }
    final item = db.store.hutangPiutangs[hutangId];
    if (item == null) throw ArgumentError('Utang tidak ditemukan');
    if (item.statusFaktur != 'MENUNGGU') {
      throw ArgumentError('Faktur utang ini sudah dilengkapi');
    }
    pastikanFakturBelumAda(item.pihak, nomorFaktur, kecualiHutangId: hutangId);
    // Faktur per barang (Odoo: selisih harga per baris bill): harga/diskon yang beda dari harga terima.
    final perBarang = selisihPerBarang(item, baris);
    final newNominal = item.nominal + perBarang.values.fold(0.0, (a, b) => a + b) + biayaTambahan - potongan;
    if (newNominal <= 0.0) {
      throw ArgumentError('Total faktur harus lebih dari 0');
    }
    final paid = _getPaidForHutangPiutang(hutangId);
    if (newNominal + 0.5 < paid) {
      throw ArgumentError('Total faktur lebih kecil dari yang sudah dibayar');
    }
    final supId = idSupplierDari(item.pihakId ?? item.pihak);
    final termin = db.store.suppliers[supId]?.terminHari ??
        db.store.suppliers.values
            .where((s) => s.nama.toLowerCase() == item.pihak.toLowerCase())
            .firstOrNull
            ?.terminHari ??
        30;
    final updated = item.copyWith(
      nominal: newNominal,
      nomorFaktur: nomorFaktur.trim(),
      tanggalFaktur: tanggalFaktur,
      jatuhTempo: _addDays(tanggalFaktur, termin),
      statusFaktur: 'TERBIT',
      keterangan: '${item.keterangan} • Faktur ${nomorFaktur.trim()}',
      status: (newNominal - paid <= 0.5) ? 'Lunas' : 'Belum Lunas',
    );
    db.store.hutangPiutangs[hutangId] = updated;
    for (final e in perBarang.entries) {
      await terapkanSelisihFaktur(item, e.value, nomorFaktur: nomorFaktur.trim(), kodeBarang: e.key);
    }
    await terapkanSelisihFaktur(item, biayaTambahan - potongan, nomorFaktur: nomorFaktur.trim());
    await perbaruiHargaBeliDariFaktur(item, nomorFaktur.trim(), baris);
  }

  /// Laba per pesanan dalam periode (tanggal invoice), hanya yang disetujui & tidak batal; laba terbesar dulu.
  Future<List<(InvoiceEntity, LabaPesanan)>> labaPesananPeriode(String dari, String sampai) async {
    final out = <(InvoiceEntity, LabaPesanan)>[];
    for (final inv in db.store.invoices.values) {
      final t = normalTanggal(inv.tanggal);
      if (t.compareTo(dari) < 0 || t.compareTo(sampai) > 0) continue;
      if (inv.statusApproval != 'Disetujui' || inv.statusPesanan.toLowerCase() == 'batal') continue;
      final l = await labaPesanan(inv.id);
      if (l != null) out.add((inv, l));
    }
    return out..sort((a, b) => b.$2.laba.compareTo(a.$2.laba));
  }

  Future<LabaPesanan?> labaPesanan(String invoiceId) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) return null;
    final batal = inv.statusPesanan.toLowerCase() == 'batal';
    final items = db.store.invoiceItems.values
        .where((i) => i.invoiceId == invoiceId)
        .toList();
    double hpp = 0.0;
    if (!batal && inv.statusApproval == 'Disetujui') {
      for (final it in items) {
        final perPcs = it.hppFifoPerPcs > 0.0
            ? it.hppFifoPerPcs
            : (it.modalCup > 0.0
                ? it.modalCup
                : (db.store.products[it.kodeBarang]?.hargaBeli ?? 0.0));
        hpp += it.qty * perPcs;
      }
      hpp += db.stockMovements
          .where((m) =>
              m.invoiceId == invoiceId &&
              m.referensi.contains(REF_TUTUP_BUNDLING))
          .fold<double>(0.0, (s, m) => s + m.qty * m.hargaSatuan);
    }

    final taskIds = db.taskInvoiceRefs
        .where((r) => r.invoiceId == invoiceId)
        .map((r) => r.taskId)
        .toList();
    double sablon = 0.0;
    final nomorTask = <String>[];
    for (final id in taskIds) {
      sablon += db.store.hutangPiutangs[_idJasaSablon(id)]?.nominal ?? 0.0;
      final t = db.store.productionTasks[id];
      if (t != null) nomorTask.add(t.nomorTask);
    }
    final kerugian = kerugianPersediaan([
      ...db.stockMovements
          .where((m) => m.invoiceId == invoiceId && m.tipe == 'SCRAP'),
      ...db.stockMovements.where((m) =>
          m.tipe == 'REJECT' &&
          nomorTask.any((nt) => m.referensi.endsWith(nt))),
    ]);
    double bahan = 0.0;
    for (final n in nomorTask) {
      final pakai = db.stockMovements
          .where((m) =>
              m.tipe == 'KELUAR' && m.referensi == 'Pemakaian produksi $n')
          .fold<double>(0.0, (s, m) => s + m.qty * m.hargaSatuan);
      final kembali = db.stockMovements
          .where((m) =>
              m.tipe == 'RETUR_MASUK' &&
              m.referensi == 'Batal Pemakaian produksi $n')
          .fold<double>(0.0, (s, m) => s + m.qty * m.hargaSatuan);
      bahan += pakai - kembali;
    }
    final ongkirKirim = db.store.cashflowTransactions.values
        .where((tx) =>
            tx.tipe == 'KELUAR' &&
            tx.kategori == KATEGORI_ONGKIR_KIRIM &&
            tx.referensiTransaksi == inv.nomorInvoice &&
            tx.statusApproval != 'Menunggu Persetujuan' &&
            tx.statusApproval != 'Ditolak')
        .fold<double>(0.0, (s, tx) => s + tx.nominal);

    return LabaPesanan(
      pendapatan: batal ? 0.0 : inv.dpp,
      hppBarang: hpp + bahan,
      jasaSablon: sablon,
      ongkirKirim: ongkirKirim,
      feeMarketing: db.store.hutangPiutangs[_idFeeMarketing(invoiceId)]?.nominal ?? 0.0,
      kerugian: kerugian,
    );
  }

  List<RencanaJurnal> _rencanaJurnalSemua(String hariIni) {
    final hargaBeli = {
      for (final p in db.store.products.values) p.kodeBarang: p.hargaBeli
    };
    final itemsPerInvoice = <String, List<InvoiceItemEntity>>{};
    for (final it in db.store.invoiceItems.values) {
      itemsPerInvoice.putIfAbsent(it.invoiceId, () => []).add(it);
    }
    final hpPerId = Map<String, HutangPiutangEntity>.from(db.store.hutangPiutangs);
    final mutasi = db.stockMovements;
    final tutupBundling = _biayaTutupBundling(mutasi);
    final invoices = db.store.invoices.values.toList();

    final invoicePerNomor = {
      for (final inv in invoices) inv.nomorInvoice: inv.id
    };
    final tasks = db.store.productionTasks.values.toList();
    // H8 (P2-8): Pre-indeks taskInvoiceRefs satu kali O(N) menghindari pencarian O(NxM)
    final taskRefMap = <String, String>{};
    for (final r in db.taskInvoiceRefs) {
      taskRefMap.putIfAbsent(r.taskId, () => r.invoiceId);
    }
    final invoicePerTask = <String, String?>{
      for (final t in tasks) t.id: taskRefMap[t.id]
    };
    final invoicePerNomorTask = <String, String?>{
      for (final t in tasks) t.nomorTask: taskRefMap[t.id]
    };
    final invoicePerRetur = <String, String?>{
      for (final r in db.store.returBarangs.values) r.id: r.invoiceIdAsal
    };
    final invoicePerPayment = <String, String>{
      for (final p in db.store.payments.values) p.id: p.invoiceId
    };

    String? pesananHp(HutangPiutangEntity hp) {
      // H7 (P2-7): Prioritaskan field terstruktur sebelum fallback parsing string ID
      if (hp.invoiceId != null && hp.invoiceId!.isNotEmpty) return hp.invoiceId;
      if (hp.sumberTipe == 'INVOICE' && hp.sumberId != null) return hp.sumberId;
      if (hp.sumberTipe == 'PRODUKSI' && hp.sumberId != null) return invoicePerTask[hp.sumberId];
      if (hp.sumberTipe == 'RETUR' && hp.sumberId != null) return invoicePerRetur[hp.sumberId];
      if (hp.sumberTipe == 'SURAT_JALAN' && hp.sumberId != null) return db.store.suratJalans[hp.sumberId]?.invoiceId;
      if (hp.sumberTipe == 'PAYMENT' && hp.sumberId != null) return invoicePerPayment[hp.sumberId];

      if (hp.id.startsWith('HTG-SABLON-')) {
        return invoicePerTask[hp.id.substring('HTG-SABLON-'.length)];
      }
      if (hp.id.startsWith('HTG-FEE-')) {
        return hp.id.substring('HTG-FEE-'.length);
      }
      if (hp.id.startsWith('HTG-REFUND-')) {
        return hp.id.substring('HTG-REFUND-'.length);
      }
      if (hp.id.startsWith('HTG-RETUR-')) {
        return invoicePerRetur[hp.id.substring('HTG-RETUR-'.length)];
      }
      if (hp.id.startsWith('PTG-FEE-BATAL-')) {
        return hp.id.substring('PTG-FEE-BATAL-'.length);
      }
      if (hp.id.startsWith('PTG-FEE-')) {
        return invoicePerRetur[hp.id.substring('PTG-FEE-'.length)];
      }
      if (hp.id.startsWith('PTG-ONGKIR-')) {
        return db.store.suratJalans[hp.id.substring('PTG-ONGKIR-'.length)]?.invoiceId;
      }
      if (hp.id.startsWith('HTG-LEBIH-')) {
        return invoicePerPayment[hp.id.substring('HTG-LEBIH-'.length)];
      }
      return null;
    }

    String? pesananMutasi(StockMovementEntity m) {
      // H7 (P2-7): Prioritaskan field terstruktur sebelum fallback parsing string
      if (m.invoiceId != null && m.invoiceId!.isNotEmpty) return m.invoiceId;
      if (m.sumberTipe == 'INVOICE' && m.sumberId != null) return m.sumberId;
      if (m.sumberTipe == 'PRODUKSI' && m.sumberId != null) {
        return invoicePerNomorTask[m.sumberId] ?? invoicePerTask[m.sumberId];
      }
      if (m.referensi.startsWith('Reject Produksi ')) {
        return invoicePerNomorTask[
            m.referensi.substring('Reject Produksi '.length)];
      }
      final clean = m.referensi.startsWith('Batal ')
          ? m.referensi.substring('Batal '.length)
          : m.referensi;
      if (clean.startsWith('Pemakaian produksi ')) {
        return invoicePerNomorTask[
            clean.substring('Pemakaian produksi '.length)];
      }
      return null;
    }

    final kas = db.store.cashflowTransactions.values.toList();
    final out = <RencanaJurnal>[];
    for (final inv in invoices) {
      out.addAll(jurnalInvoiceAtauPembukaan(
          inv,
          jurnalInvoice(
            inv,
            kiriman: kirimanSebagian(inv.id),
            itemsPerInvoice[inv.id] ?? const [],
            biayaTutupBundling: tutupBundling[inv.id] ?? 0.0,
            hargaBeli: (kode) => hargaBeli[kode] ?? 0.0,
          )));
    }
    final kelompokBeban = bacaKategoriBeban(db.store.companyProfile?.kategoriBeban);
    for (final tx in kas) {
      out.addAll(jurnalPenyusutan(tx, hariIni));
      final hp = tx.hutangPiutangId != null ? hpPerId[tx.hutangPiutangId!] : null;
      final pId = tx.invoiceId ??
          (tx.referensiTransaksi != null
              ? invoicePerNomor[tx.referensiTransaksi!]
              : null) ??
          (hp != null ? pesananHp(hp) : null);
      final jk = jurnalKas(tx, hp, pId, kelompokBeban);
      if (jk != null) out.add(jk);
    }
    for (final hp in hpPerId.values) {
      final jh = jurnalHutangPiutang(hp, pesananHp(hp));
      if (jh != null) out.add(jh);
    }
    for (final p in db.store.payments.values) {
      if (p.metode == METODE_KREDIT_RETUR && p.jumlah > 0) {
        final inv = db.store.invoices[p.invoiceId];
        final j = jurnalDua(
          'PAY-KREDIT-${p.id}',
          p.tanggal,
          inv?.nomorInvoice ?? p.invoiceId,
          'Pelunasan kredit retur ${inv?.nomorInvoice ?? p.invoiceId}',
          Akun.KREDIT_CUSTOMER,
          Akun.PIUTANG_USAHA,
          p.jumlah,
          p.invoiceId,
        );
        if (j != null) out.add(j);
      }
    }
    // H8 (P2-8): Pre-indeks kredit retur supplier per ID mutasi O(N)
    final kreditReturPerMutasi = <int, double>{};
    for (final hp in hpPerId.values) {
      if (hp.id.startsWith(prefixHutangReturSupplier)) {
        final lastDash = hp.id.lastIndexOf('-');
        if (lastDash >= 0) {
          final mId = int.tryParse(hp.id.substring(lastDash + 1));
          if (mId != null) {
            kreditReturPerMutasi[mId] = (kreditReturPerMutasi[mId] ?? 0.0) - hp.nominal;
          }
        }
      } else if (hp.id.startsWith(prefixPiutangReturSupplier)) {
        final mId = int.tryParse(hp.id.substring(prefixPiutangReturSupplier.length));
        if (mId != null) {
          kreditReturPerMutasi[mId] = (kreditReturPerMutasi[mId] ?? 0.0) + hp.nominal;
        }
      }
    }

    for (final m in mutasi) {
      final jm = jurnalMutasiStok(m, pesananMutasi(m), kodePerangkat);
      if (jm != null) out.add(jm);
      if (m.tipe == 'RETUR_KELUAR' || (m.tipe == 'KELUAR' && m.kategoriKeluarManual == 'RETUR_KE_SUPPLIER')) {
        final totalKredit = kreditReturPerMutasi[m.id] ?? 0.0;
        if (totalKredit > 0.005) {
          final modalFifo = (m.qty * m.hargaSatuan).roundToDouble();
          final selisih = modalFifo - totalKredit;
          final js = jurnalSelisihReturSupplier(m, selisih, pesananMutasi(m), kodePerangkat);
          if (js != null) out.add(js);
        }
      }
    }
    return out;
  }

  Map<String, double> _biayaTutupBundling(List<StockMovementEntity> mutasi) {
    final map = <String, double>{};
    for (final m in mutasi) {
      if (m.invoiceId != null && m.referensi.contains(REF_TUTUP_BUNDLING)) {
        map[m.invoiceId!] = (map[m.invoiceId!] ?? 0.0) + m.qty * m.hargaSatuan;
      }
    }
    return map;
  }

  Future<Map<String, BiayaPerPcs>> biayaNyataPerBaris(
    Iterable<String> invoiceIds,
  ) async {
    final idSet = invoiceIds.toSet();
    final jurnalPesanan = <String, Map<String, double>>{};
    for (final b in db.store.jurnalBaris) {
      if (b.pesanan != null && idSet.contains(b.pesanan)) {
        final m = jurnalPesanan.putIfAbsent(b.pesanan!, () => {});
        m[b.akun] = (m[b.akun] ?? 0.0) + (b.debit - b.kredit);
      }
    }
    final tutupBundling = _biayaTutupBundling(db.stockMovements);
    final out = <String, BiayaPerPcs>{};
    for (final id in idSet) {
      final items = db.store.invoiceItems.values
          .where((i) => i.invoiceId == id)
          .toList();
      out.addAll(biayaPerBaris(
        items,
        jurnalPesanan[id] ?? const {},
        biayaTutupBundling: tutupBundling[id] ?? 0.0,
      ));
    }
    return out;
  }

  Future<int> postingJurnal([String? hariIni, List<RencanaJurnal>? rencanaOverride]) async {
    final tgl = hariIni ?? Formatters.getCurrentDateStr();
    final rencana = rencanaOverride ?? _rencanaJurnalSemua(tgl);
    final kunciRencana = rencana.map((r) => r.kunci).toSet();
    final tandaTutup = db.store.jurnals.values
        .where((j) => j.kunci == KUNCI_TUTUP_BUKU)
        .toList();
    final ada = db.store.jurnals.values
        .where((j) => j.kunci != KUNCI_TUTUP_BUKU)
        .toList();
    final barisPerJurnal = <String, List<JurnalBarisEntity>>{};
    for (final b in db.store.jurnalBaris) {
      barisPerJurnal.putIfAbsent(b.jurnalId, () => []).add(b);
    }
    String? maxTutup;
    for (final t in tandaTutup) {
      if (maxTutup == null || t.tanggal.compareTo(maxTutup) > 0) {
        maxTutup = t.tanggal;
      }
    }
    final baru = rencanaPosting(
      rencana,
      ada,
      barisPerJurnal,
      tgl,
      janganBalikKalauHilang: (k) => k.startsWith('STK-') || k.startsWith('RETUR-SELISIH-'),
      kunciSampai: maxTutup,
    );
    final balikKarenaHilang = baru
        .where((j) =>
            j.jurnal.dibalikDari != null &&
            !kunciRencana.contains(j.jurnal.kunci))
        .length;
    if (balikKarenaHilang > 25) {
      throw StateError(
          'Posting jurnal dibatalkan: $balikKarenaHilang sumber hilang sekaligus, cek sinkron data dulu');
    }
    if (baru.isEmpty) return 0;
    for (final j in baru) {
      // P1-4 (temuan LP-5): Assert total debit = total kredit per JurnalBaru sebelum disimpan
      final totalDebit = bulatAkun(j.baris.fold<double>(0.0, (s, b) => s + b.debit));
      final totalKredit = bulatAkun(j.baris.fold<double>(0.0, (s, b) => s + b.kredit));
      if ((totalDebit - totalKredit).abs() > 0.01) {
        throw StateError(
          'Jurnal ${j.jurnal.kunci} (${j.jurnal.id}) tidak seimbang: debit=$totalDebit, kredit=$totalKredit',
        );
      }
      assert((totalDebit - totalKredit).abs() <= 0.01,
          'Jurnal ${j.jurnal.kunci} (${j.jurnal.id}) tidak seimbang: debit=$totalDebit, kredit=$totalKredit');

      db.store.jurnals[j.jurnal.id] = j.jurnal;
      db.store.jurnalBaris.addAll(j.baris);
      try {
        await FirestoreSyncManager.syncJurnal(j.jurnal, j.baris);
      } catch (e) {
        catatGalat('repo.syncJurnal', e);
      }
    }
    return baru.length;
  }

  /// H7 (P2-7): Migrasi data lama ke field terstruktur sumberTipe, sumberId, invoiceId
  Future<int> migrasiSumberTransaksiJurnal() async {
    int count = 0;
    final tasks = db.store.productionTasks.values.toList();
    final taskRefMap = <String, String>{};
    for (final r in db.taskInvoiceRefs) {
      taskRefMap.putIfAbsent(r.taskId, () => r.invoiceId);
    }
    final invoicePerTask = <String, String?>{
      for (final t in tasks) t.id: taskRefMap[t.id]
    };
    final invoicePerNomorTask = <String, String?>{
      for (final t in tasks) t.nomorTask: taskRefMap[t.id]
    };
    final invoicePerRetur = <String, String?>{
      for (final r in db.store.returBarangs.values) r.id: r.invoiceIdAsal
    };
    final invoicePerPayment = <String, String>{
      for (final p in db.store.payments.values) p.id: p.invoiceId
    };

    for (final hp in db.store.hutangPiutangs.values.toList()) {
      if (hp.sumberTipe != null && hp.invoiceId != null) continue;
      String? tipe;
      String? sId;
      String? invId = hp.invoiceId;
      if (hp.id.startsWith('HTG-SABLON-')) {
        tipe = 'PRODUKSI';
        sId = hp.id.substring('HTG-SABLON-'.length);
        invId ??= invoicePerTask[sId];
      } else if (hp.id.startsWith('HTG-FEE-')) {
        tipe = 'INVOICE';
        sId = hp.id.substring('HTG-FEE-'.length);
        invId ??= sId;
      } else if (hp.id.startsWith('HTG-REFUND-')) {
        tipe = 'INVOICE';
        sId = hp.id.substring('HTG-REFUND-'.length);
        invId ??= sId;
      } else if (hp.id.startsWith('HTG-RETUR-')) {
        tipe = 'RETUR';
        sId = hp.id.substring('HTG-RETUR-'.length);
        invId ??= invoicePerRetur[sId];
      } else if (hp.id.startsWith('PTG-FEE-BATAL-')) {
        tipe = 'INVOICE';
        sId = hp.id.substring('PTG-FEE-BATAL-'.length);
        invId ??= sId;
      } else if (hp.id.startsWith('PTG-FEE-')) {
        tipe = 'RETUR';
        sId = hp.id.substring('PTG-FEE-'.length);
        invId ??= invoicePerRetur[sId];
      } else if (hp.id.startsWith('PTG-ONGKIR-')) {
        tipe = 'SURAT_JALAN';
        sId = hp.id.substring('PTG-ONGKIR-'.length);
        invId ??= db.store.suratJalans[sId]?.invoiceId;
      } else if (hp.id.startsWith('HTG-LEBIH-')) {
        tipe = 'PAYMENT';
        sId = hp.id.substring('HTG-LEBIH-'.length);
        invId ??= invoicePerPayment[sId];
      } else if (hp.poId != null) {
        tipe = 'PO';
        sId = hp.poId;
      }
      if (tipe != null || invId != null) {
        db.store.hutangPiutangs[hp.id] = hp.copyWith(
          sumberTipe: tipe ?? hp.sumberTipe,
          sumberId: sId ?? hp.sumberId,
          invoiceId: invId ?? hp.invoiceId,
        );
        count++;
      }
    }

    for (var i = 0; i < db.stockMovements.length; i++) {
      final m = db.stockMovements[i];
      if (m.sumberTipe != null && m.invoiceId != null) continue;
      String? tipe;
      String? sId;
      String? invId = m.invoiceId;
      if (m.referensi.startsWith('Reject Produksi ')) {
        tipe = 'PRODUKSI';
        sId = m.referensi.substring('Reject Produksi '.length);
        invId ??= invoicePerNomorTask[sId];
      } else {
        final clean = m.referensi.startsWith('Batal ')
            ? m.referensi.substring('Batal '.length)
            : m.referensi;
        if (clean.startsWith('Pemakaian produksi ')) {
          tipe = 'PRODUKSI';
          sId = clean.substring('Pemakaian produksi '.length);
          invId ??= invoicePerNomorTask[sId];
        }
      }
      if (tipe != null || invId != null) {
        db.stockMovements[i] = StockMovementEntity(
          id: m.id,
          tanggal: m.tanggal,
          timestamp: m.timestamp,
          kodeBarang: m.kodeBarang,
          tipe: m.tipe,
          qty: m.qty,
          referensi: m.referensi,
          saldoSetelah: m.saldoSetelah,
          catatan: m.catatan,
          supplierId: m.supplierId,
          invoiceId: invId ?? m.invoiceId,
          kategoriKeluarManual: m.kategoriKeluarManual,
          tujuanManual: m.tujuanManual,
          hargaSatuan: m.hargaSatuan,
          fotoLampiranPath: m.fotoLampiranPath,
          uid: m.uid,
          oleh: m.oleh,
          sumberTipe: tipe ?? m.sumberTipe,
          sumberId: sId ?? m.sumberId,
        );
        count++;
      }
    }
    return count;
  }

  Future<String?> tanggalTutupBuku() async => _tutupSampai;

  String? get _tutupSampai {
    String? maxTgl;
    for (final j in db.store.jurnals.values) {
      if (j.kunci == KUNCI_TUTUP_BUKU) {
        if (maxTgl == null || j.tanggal.compareTo(maxTgl) > 0) {
          maxTgl = j.tanggal;
        }
      }
    }
    return maxTgl;
  }

  void _cekPeriode(String tanggal) => pastikanPeriodeTerbuka(tanggal, _tutupSampai);

  Future<void> tutupBuku(String sampai, [String? hariIni]) async {
    final tgl = hariIni ?? Formatters.getCurrentDateStr();
    if (sampai.compareTo(tgl) >= 0) {
      throw ArgumentError('Tutup buku hanya untuk tanggal yang sudah lewat');
    }
    final lama = await tanggalTutupBuku();
    if (lama != null && sampai.compareTo(lama) <= 0) {
      throw ArgumentError('Buku sudah ditutup sampai $lama');
    }
    await postingJurnal(tgl);
    final tanda = JurnalEntity(
      id: 'TUTUP-$sampai',
      kunci: KUNCI_TUTUP_BUKU,
      versi: 1,
      tanggal: sampai,
      referensi: 'Tutup Buku',
      keterangan: 'Periode sampai $sampai dikunci',
      dibalikDari: null,
      sidikJari: '',
    );
    db.store.jurnals[tanda.id] = tanda;
    await FirestoreSyncManager.syncTutupBuku(sampai);
  }

  Future<LaporanJurnal?> laporanJurnal(String dari, String sampai) async {
    final jurnal = db.store.jurnals.values
        .where((j) => j.kunci != KUNCI_TUTUP_BUKU)
        .toList();
    if (jurnal.isEmpty) return null;
    final baris = db.store.jurnalBaris;
    final perJurnal = <String, List<JurnalBarisEntity>>{};
    for (final b in baris) {
      perJurnal.putIfAbsent(b.jurnalId, () => []).add(b);
    }
    final semua = {
      for (final s in saldoPerAkun(jurnal, baris, '9999-12-31')) s.akun: s
    };
    double saldo(String akun) => semua[akun]?.saldo ?? 0.0;

    final kasData = db.store.cashflowTransactions.values
        .where((tx) => jurnalKas(tx, null) != null)
        .fold<double>(
            0.0,
            (s, tx) =>
                s + (tx.tipe == 'MASUK' ? tx.nominal : -tx.nominal));
    double utangData = 0.0;
    for (final hp in db.store.hutangPiutangs.values) {
      if (hp.tipe == 'HUTANG' &&
          !PREFIX_KREDIT_CUSTOMER.any((p) => hp.id.startsWith(p))) {
        utangData += hp.nominal - _getPaidForHutangPiutang(hp.id);
      }
    }
    final persediaanFifo = db.stockBatches.fold<double>(
        0.0, (s, b) => s + b.qtyTersisa * b.hargaBeliPabrik);
    double piutangData = 0.0;
    for (final inv in db.store.invoices.values) {
      if (inv.statusApproval != 'Disetujui' || inv.statusPesanan.toLowerCase() == 'batal') continue;
      if (inv.tanggalKirim != null) {
        piutangData += sisaPiutang(inv);
      } else {
        final bertahap = kirimanSebagian(inv.id);
        if (bertahap.isNotEmpty) {
          final nilaiTerkirim = bertahap.fold<double>(0.0, (s, sj) => s + (sj.nilaiKirim ?? 0.0));
          final bayar = db.store.payments.values.where((p) => p.invoiceId == inv.id).fold<double>(0.0, (s, p) => s + p.jumlah);
          piutangData += math.max(0.0, nilaiTerkirim - bayar);
        }
      }
    }
    // Penyebab selisih persediaan (audit I1/A4, ide ERPNext Stock and Account Value Comparison): barang yang stoknya
    // tidak sama dengan sisa batch FIFO (stok tanpa batch keluar memakai harga master).
    final sisaBatch = <String, int>{};
    for (final b in db.stockBatches) {
      sisaBatch[b.kodeBarang] = (sisaBatch[b.kodeBarang] ?? 0) + b.qtyTersisa;
    }
    final stokBeda = [
      for (final p in db.store.products.values)
        if (!p.isArchived && p.stockQty != (sisaBatch[p.kodeBarang] ?? 0)) '${p.kodeBarang} stok ${p.stockQty} vs batch ${sisaBatch[p.kodeBarang] ?? 0}',
    ];

    final cek = [
      CekKonsistensi(
        'Jurnal seimbang (debit = kredit)',
        semua.values.fold<double>(0.0, (s, a) => s + a.debit),
        semua.values.fold<double>(0.0, (s, a) => s + a.kredit),
        'Harus sama persis',
      ),
      CekKonsistensi(
        'Kas & Bank vs Cashflow',
        saldo(Akun.KAS),
        kasData,
        'Transaksi kas yang sah, tanpa pindah dana antar rekening',
      ),
      CekKonsistensi(
        'Utang Usaha vs sisa utang',
        -saldo(Akun.UTANG_USAHA),
        utangData,
        'Utang supplier, jasa sablon, fee & utang manual',
      ),
      CekKonsistensi(
        'Persediaan vs nilai FIFO',
        saldo(Akun.PERSEDIAAN),
        persediaanFifo,
        'Akurat di HP yang menjalankan ERP${stokBeda.isEmpty ? '' : ' · stok ≠ batch: ${stokBeda.take(3).join('; ')}${stokBeda.length > 3 ? ' (+${stokBeda.length - 3})' : ''}'}',
      ),
      CekKonsistensi(
        'Kliring pembelian',
        -saldo(Akun.PEMBELIAN_BELUM_DITAGIH),
        0.0,
        'Barang masuk yang belum ditagih/dibayar supplier',
      ),
      CekKonsistensi(
        'Piutang Usaha vs sisa invoice',
        saldo(Akun.PIUTANG_USAHA),
        piutangData,
        'Piutang invoice terkirim yang belum lunas',
      ),
    ];

    return LaporanJurnal(
      laporan: LaporanKeuangan(
        dari: dari,
        sampai: sampai,
        neracaSaldo: saldoPerAkun(jurnal, baris, sampai),
        labaRugi: saldoPerAkun(jurnal, baris, sampai, dari),
      ),
      saldoAwal: {
        for (final s in saldoPerAkun(
          jurnal.where((j) => j.tanggal.compareTo(dari) < 0).toList(),
          baris,
          '9999-12-31',
        ))
          s.akun: s.saldo
      },
      jurnal: jurnal
          .where((j) =>
              j.tanggal.compareTo(dari) >= 0 &&
              j.tanggal.compareTo(sampai) <= 0)
          .map((j) => JurnalBaru(j, perJurnal[j.id] ?? const []))
          .toList(),
      cek: cek,
    );
  }

  Future<List<AnalisisCustomer>> analisisCustomer(
    String dari,
    String sampai,
  ) async {
    final semua = db.store.invoices.values
        .where((it) =>
            it.statusApproval == 'Disetujui' &&
            it.statusPesanan.toLowerCase() != 'batal')
        .toList();
    final bayar = <String, List<PaymentEntity>>{};
    for (final p in db.store.payments.values) {
      bayar.putIfAbsent(p.invoiceId, () => []).add(p);
    }
    double sisa(InvoiceEntity inv) => math.max(
        0.0,
        inv.totalAkhir -
            (bayar[inv.id]?.fold<double>(0.0, (s, p) => s + p.jumlah) ?? 0.0));

    final inRange = semua.where((it) {
      final tgl = normalTanggal(it.tanggal);
      return tgl.compareTo(dari) >= 0 && tgl.compareTo(sampai) <= 0;
    }).toList();
    final byCust = <String, List<InvoiceEntity>>{};
    for (final inv in inRange) {
      byCust.putIfAbsent(inv.customerId, () => []).add(inv);
    }
    final out = <AnalisisCustomer>[];
    for (final entry in byCust.entries) {
      final customerId = entry.key;
      final daftar = entry.value;
      final hariBayar = <double>[];
      for (final inv in daftar) {
        if (sisa(inv) <= 0.5 && (bayar[inv.id]?.isNotEmpty ?? false)) {
          try {
            final mulai =
                LocalDate.parse(normalTanggal(inv.tanggalKirim ?? inv.tanggal))
                    .toDateTime();
            String maxPayTgl = '';
            for (final p in bayar[inv.id]!) {
              final nt = normalTanggal(p.tanggal);
              if (nt.compareTo(maxPayTgl) > 0) maxPayTgl = nt;
            }
            final lunas = LocalDate.parse(maxPayTgl).toDateTime();
            hariBayar.add(math.max(0, lunas.difference(mulai).inDays).toDouble());
          } catch (_) {
            // Tanggal rusak dilewati: hanya memengaruhi statistik, bukan data.
          }
        }
      }
      double totalLaba = 0.0;
      for (final inv in daftar) {
        totalLaba += (await labaPesanan(inv.id))?.laba ?? 0.0;
      }
      final c = db.store.customers[customerId];
      out.add(AnalisisCustomer(
        customerId: customerId,
        nama: (c?.namaBisnis != null && c!.namaBisnis!.trim().isNotEmpty)
            ? c.namaBisnis!
            : (c?.namaCustomer ?? customerId),
        jumlahPesanan: daftar.length,
        omzet: daftar.fold<double>(0.0, (s, i) => s + i.totalAkhir),
        laba: totalLaba,
        rataHariBayar: hariBayar.isEmpty
            ? null
            : hariBayar.fold<double>(0.0, (a, b) => a + b) / hariBayar.length,
        piutang: semua
            .where((i) => i.customerId == customerId)
            .fold<double>(0.0, (s, i) => s + sisa(i)),
      ));
    }
    out.sort((a, b) => b.laba.compareTo(a.laba));
    return out;
  }

  Future<Neraca> neraca() async {
    final transaksi = db.store.cashflowTransactions.values
        .where((it) => !const {
              'Menunggu Persetujuan',
              'Ditolak',
              'PENDING',
              'REJECTED'
            }.contains(it.statusApproval))
        .toList();
    final dibayarPerInvoice = <String, double>{};
    for (final p in db.store.payments.values) {
      dibayarPerInvoice[p.invoiceId] =
          (dibayarPerInvoice[p.invoiceId] ?? 0.0) + p.jumlah;
    }
    final piutangPesanan = db.store.invoices.values
        .where((it) =>
            it.statusApproval == 'Disetujui' &&
            it.statusPesanan.toLowerCase() != 'batal')
        .fold<double>(
            0.0,
            (s, it) =>
                s +
                math.max(
                    0.0, it.totalAkhir - (dibayarPerInvoice[it.id] ?? 0.0)));
    double sisa(HutangPiutangEntity hp) =>
        math.max(0.0, hp.nominal - _getPaidForHutangPiutang(hp.id));
    double piutangManual = 0.0;
    double utang = 0.0;
    for (final hp in db.store.hutangPiutangs.values) {
      if (hp.status == 'Belum Lunas') {
        if (hp.tipe == 'PIUTANG') piutangManual += sisa(hp);
        if (hp.tipe == 'HUTANG') utang += sisa(hp);
      }
    }
    return Neraca(
      kas: transaksi.fold<double>(
          0.0,
          (s, it) =>
              s + (it.tipe == 'MASUK' ? it.nominal : -it.nominal)),
      piutang: piutangPesanan + piutangManual,
      persediaan: db.stockBatches.fold<double>(
          0.0, (s, b) => s + b.qtyTersisa * b.hargaBeliPabrik),
      utang: utang + ppnTerutang(),
      // Saldo awal rekening = modal pembuka (Ekuitas Saldo Awal), bukan laba ditahan.
      modalDisetor: transaksi
              .where((t) => t.kategori == 'Setoran Modal' || t.kategori == KATEGORI_SALDO_AWAL)
              .fold<double>(0.0, (s, t) => s + t.nominal) -
          transaksi
              .where((t) => t.kategori == 'Pengembalian Modal / Dividen')
              .fold<double>(0.0, (s, t) => s + t.nominal),
    );
  }

  /// Rekap PPN satu bulan "yyyy-MM" (Odoo: Tax Report). Keluaran dari invoice yang sudah dikirim
  /// (tanggal sama dengan jurnal penjualan), masukan dari hutang/kas pembelian ber-PPN.
  ({double keluaran, double masukan}) rekapPpn(String bulan) {
    var keluaran = 0.0, masukan = 0.0;
    for (final i in db.store.invoices.values) {
      if (i.ppnPersen <= 0 || i.statusApproval != 'Disetujui' || i.statusPesanan.toLowerCase() == 'batal') continue;
      if (i.tanggalKirim != null && normalTanggal(i.tanggalKirim!).startsWith(bulan)) keluaran += i.ppnNominal;
    }
    for (final h in db.store.hutangPiutangs.values) {
      if (h.ppn > 0 && normalTanggal(h.tanggal).startsWith(bulan)) masukan += h.ppn;
    }
    for (final t in db.store.cashflowTransactions.values) {
      if (t.ppn > 0 && t.statusApproval == 'Disetujui' && normalTanggal(t.tanggal).startsWith(bulan)) masukan += t.ppn;
    }
    return (keluaran: keluaran, masukan: masukan);
  }

  // ───────── Data per HP yang disinkron (mutasi stok, tautan tugas, harga khusus) ─────────

  Set<String>? _uidMutasi;
  int _uidPanjang = -1;
  Set<String> get _uids {
    if (_uidMutasi == null || _uidPanjang != db.stockMovements.length) {
      _uidMutasi = {for (final m in db.stockMovements) ?m.uid};
      _uidPanjang = db.stockMovements.length;
    }
    return _uidMutasi!;
  }

  /// Kirim mutasi stok HP ini yang belum di cloud, supaya riwayat stok, 3-way match, laba pesanan,
  /// dan jurnal persediaan sama di semua HP.
  Future<void> unggahMutasiTertunda() async {
    for (var i = 0; i < db.stockMovements.length; i++) {
      final m = db.stockMovements[i];
      if (m.uid != null) continue;
      final baru = m.denganId(m.id, '$kodePerangkat-${m.id}-${m.timestamp}');
      db.stockMovements[i] = baru;
      _uids.add(baru.uid!);
      await FirestoreSyncManager.syncDoc('stock_movements', baru.uid!, baru.toJson()..remove('id'));
    }
  }

  /// Mutasi dari HP lain: hanya riwayat (stok barang & batch sudah tersinkron sendiri), nomor lokal baru.
  void terimaMutasi(String uid, Map<String, dynamic> data) {
    if (_uids.contains(uid)) return;
    db.stockMovements.add(stockMovementEntityFromJson({...data, 'id': db.nextMovementId(), 'uid': uid}));
    _uids.add(uid);
    _uidPanjang = db.stockMovements.length;
  }

  void terimaTautanTugas(String id, Map<String, dynamic> d) {
    final taskId = d['taskId'] as String?, invoiceId = d['invoiceId'] as String?;
    if (taskId == null || invoiceId == null) return;
    if (db.taskInvoiceRefs.any((r) => r.taskId == taskId && r.invoiceId == invoiceId)) return;
    db.taskInvoiceRefs.add(ProductionTaskInvoiceCrossRef(taskId: taskId, invoiceId: invoiceId, qtyDefisit: (d['qtyDefisit'] as num?)?.toInt() ?? 0));
  }

  void terimaHargaKhusus(String id, Map<String, dynamic> d) {
    if ((d['hargaKhusus'] as num?) == null) return;
    db.specialPrices[id] = customerSpecialPriceEntityFromJson({...d, 'id': id});
  }

  /// Saat login: unggah data lokal lama (sebelum sinkron ini ada). Aman diulang: ID dokumennya tetap.
  Future<void> unggahDataLokal() async {
    await unggahMutasiTertunda();
    for (final r in db.taskInvoiceRefs.toList()) {
      await FirestoreSyncManager.syncDoc('task_invoice_refs', '${r.taskId}__${r.invoiceId}', r.toJson());
    }
    for (final sp in db.specialPrices.values.toList()) {
      await FirestoreSyncManager.syncDoc('harga_khusus', sp.id, sp.toJson());
    }
  }

  /// Jadikan HP ini satu-satunya HP pembukuan (yang memposting jurnal otomatis).
  Future<void> jadikanHpPembukuan() async {
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(perangkatJurnal: kodePerangkat, updatedAt: DateTime.now().millisecondsSinceEpoch));
  }

  // ───────── Kelengkapan data barang ─────────

  /// Barang aktif yang datanya belum lengkap, per kolom. Data kosong membuat HPP, saran restock,
  /// cek area cetak, dan spesifikasi web memakai angka bawaan tanpa terlihat.
  Map<String, List<ProductEntity>> kelengkapanBarang() {
    final hasil = <String, List<ProductEntity>>{};
    void kurang(String kolom, ProductEntity p) => hasil.putIfAbsent(kolom, () => []).add(p);
    final aktif = db.store.products.values.where((p) => !p.isArchived && p.kategori.toUpperCase() != 'BAHAN PRODUKSI').toList()
      ..sort((a, b) => a.namaBarang.compareTo(b.namaBarang));
    for (final p in aktif) {
      final body = p.kategori.toUpperCase() == 'BODY';
      if (p.hargaBeli <= 0) kurang('Harga beli', p);
      if (p.hargaJual <= 0 && p.harga <= 0) kurang('Harga jual', p);
      if (body && !p.moqDiisi) kurang('MOQ', p);
      if (p.stokMaks <= 0) kurang('Stok maksimal', p);
      if (p.uomDusToPcs <= 1) kurang('Isi per dus', p);
      if (body && (p.areaCetak ?? '').trim().isEmpty) kurang('Area cetak', p);
      if (body && (p.gramasi ?? '').trim().isEmpty) kurang('Gramasi', p);
      if (!produkKirim(p).dusLengkap) {
        kurang('Ukuran & berat kardus', p);
      } else if ((p.kemasanId ?? '').isNotEmpty && !beratDitimbang(p)) {
        kurang('Berat dus penuh (timbang)', p);
      }
      if (body && (p.diameterAtas <= 0 || p.tinggiCup <= 0)) kurang('Spesifikasi cup (Ø, tinggi)', p);
    }
    return hasil;
  }

  // ───────── Skor supplier (Odoo: vendor evaluation) ─────────

  SkorSupplier skorSupplier(SupplierEntity s) {
    bool milik(String id) {
      final supId = idSupplierDari(id);
      return supId == s.id || id == s.id || id.trim().toLowerCase() == s.nama.trim().toLowerCase();
    }
    final diterima = db.store.purchaseOrders.values.where((p) => milik(p.supplierId) && p.status == 'Diterima' && p.diterimaTanggal != null).toList();
    final denganEstimasi = diterima.where((p) => (p.estimasiTerima ?? '').isNotEmpty).toList();
    final tepat = denganEstimasi.where((p) => normalTanggal(p.diterimaTanggal!).compareTo(normalTanggal(p.estimasiTerima!)) <= 0).length;
    var baik = 0, reject = 0;
    for (final m in db.stockMovements.where((m) => m.tipe == 'MASUK' && m.supplierId != null && milik(m.supplierId!))) {
      baik += m.qty;
      reject += int.tryParse(RegExp(r'Reject QC (\d+)').firstMatch(m.catatan ?? '')?.group(1) ?? '') ?? 0;
    }
    final lead = leadTimeSupplier();
    return SkorSupplier(
      poDiterima: diterima.length,
      tepatWaktuPersen: denganEstimasi.isEmpty ? null : tepat * 100 / denganEstimasi.length,
      rejectPersen: baik + reject == 0 ? null : reject * 100 / (baik + reject),
      leadTimeHari: lead[s.id] ?? lead[s.nama],
    );
  }

  // ───────── Penyesuaian harga customer saat HPP naik (Odoo: pricelist dihitung ulang) ─────────

  /// Harga customer (resep HPP khusus atau harga khusus terakhir) yang margin-nya di bawah target
  /// menurut HPP terbaru. Margin terendah dulu.
  Future<List<PenyesuaianHarga>> penyesuaianHarga() async {
    final hasil = <String, PenyesuaianHarga>{};
    Future<void> cek(String cust, String kode, double harga) async {
      final kunci = '$cust|$kode';
      if (harga <= 0 || hasil.containsKey(kunci) || db.store.customers[cust] == null || db.store.products[kode] == null) return;
      final r = await rincianHpp(cust, kode);
      if (r.total <= 0) return;
      final margin = (harga - r.total) / harga * 100;
      if (margin < r.targetMargin - 0.05) {
        hasil[kunci] = PenyesuaianHarga(customerId: cust, kodeBarang: kode, harga: harga, hpp: r.total, target: r.targetMargin, hargaSaran: r.hargaSaran);
      }
    }

    for (final h in db.store.hppCustomers.values) {
      await cek(h.customerId, h.kodeBarang, h.hargaJual);
    }
    for (final sp in db.specialPrices.values) {
      await cek(sp.customerId, sp.kodeBarang, sp.hargaKhusus);
    }
    return hasil.values.toList()..sort((a, b) => a.marginPersen.compareTo(b.marginPersen));
  }

  /// Pakai harga saran: harga khusus customer (dan harga di resep HPP-nya bila ada) diganti.
  Future<void> pakaiHargaSaran(PenyesuaianHarga p) async {
    final h = db.store.hppCustomers['${p.customerId}|${p.kodeBarang}'];
    if (h != null) {
      await simpanHppCustomer(h.copyWith(hargaJual: p.hargaSaran));
    } else {
      await saveCustomerSpecialPrice(p.customerId, p.kodeBarang, p.hargaSaran);
    }
  }

  // ───────── Penawaran harga supplier (Odoo: vendor pricelist) ─────────

  Future<void> simpanPenawaran(PenawaranSupplierEntity p) async {
    final supId = p.supplierId.isNotEmpty ? p.supplierId : idSupplierDari(p.supplier);
    final supNama = db.store.suppliers[supId]?.nama ?? p.supplier;
    p = p.copyWith(supplierId: supId, supplier: supNama);
    if (p.supplier.trim().isEmpty || p.kodeBarang.trim().isEmpty) throw ArgumentError('Pilih supplier dan barang');
    if (p.harga <= 0) throw ArgumentError('Harga penawaran harus lebih dari 0');
    if (normalTanggal(p.berlakuSampai).isEmpty) throw ArgumentError('Isi tanggal berlaku');
    db.store.penawaranSuppliers[p.id] = p;
  }

  Future<void> hapusPenawaran(String id) async {
    db.store.penawaranSuppliers.remove(id);
    await FirestoreSyncManager.deleteDocFromCloud('penawaran_supplier', id);
  }

  /// Penawaran supplier yang masih berlaku untuk [qty] (qty ≥ minimal), harga setelah diskon terendah.
  PenawaranSupplierEntity? penawaranBerlaku(String supplier, String kodeBarang, {int qty = 0, String? hariIni}) {
    final t = normalTanggal(hariIni ?? Formatters.getCurrentDateStr());
    final supId = idSupplierDari(supplier);
    final supNama = supplier.trim().toLowerCase();
    final l = db.store.penawaranSuppliers.values
        .where((p) {
          final pSupId = p.supplierId.isNotEmpty ? p.supplierId : idSupplierDari(p.supplier);
          final cocok = pSupId == supId || p.supplier.trim().toLowerCase() == supNama;
          return cocok &&
              p.kodeBarang == kodeBarang &&
              p.berlakuSampai.compareTo(t) >= 0 &&
              qty >= p.minQty;
        })
        .toList()
      ..sort((a, b) => a.hargaSetelahDiskon.compareTo(b.hargaSetelahDiskon));
    return l.firstOrNull;
  }

  /// Lead time janji supplier dari penawaran yang masih berlaku (hari). Dipakai bila belum ada riwayat PO diterima.
  /// Beberapa barang: ambil yang paling lama, karena PO baru lengkap saat barang terakhir datang.
  double? leadTimePenawaran(String supplier, {String? kodeBarang, Iterable<String>? kodeBarangs, String? hariIni}) {
    final t = normalTanggal(hariIni ?? Formatters.getCurrentDateStr());
    final supId = idSupplierDari(supplier);
    final supNama = supplier.trim().toLowerCase();
    final kode = {?kodeBarang, ...?kodeBarangs};
    final l = db.store.penawaranSuppliers.values
        .where((p) {
          final pSupId = p.supplierId.isNotEmpty ? p.supplierId : idSupplierDari(p.supplier);
          final cocok = pSupId == supId || p.supplier.trim().toLowerCase() == supNama;
          return cocok &&
              p.leadTimeHari > 0 &&
              p.berlakuSampai.compareTo(t) >= 0 &&
              (kode.isEmpty || kode.contains(p.kodeBarang));
        })
        .map((p) => p.leadTimeHari);
    return l.isEmpty ? null : l.reduce((a, b) => a > b ? a : b).toDouble();
  }

  /// Opsi saat barang masuk: harga di nota supplier dipakai sebagai penawaran terbaru (yang lama diganti,
  /// atau dibuat baru berlaku 30 hari). Lead time, minimal qty, dan catatan lama dipertahankan.
  Future<void> perbaruiPenawaranDariMasuk(String supplier, String kodeBarang, double harga, {String? hariIni}) async {
    if (supplier.trim().isEmpty || harga <= 0) return;
    final tgl = normalTanggal(hariIni ?? Formatters.getCurrentDateStr());
    final supId = idSupplierDari(supplier);
    final supNama = db.store.suppliers[supId]?.nama ?? supplier.trim();
    final lama = db.store.penawaranSuppliers.values
        .where((p) {
          final pSupId = p.supplierId.isNotEmpty ? p.supplierId : idSupplierDari(p.supplier);
          return (pSupId == supId || p.supplier.trim().toLowerCase() == supplier.trim().toLowerCase()) &&
              p.kodeBarang == kodeBarang;
        })
        .fold<PenawaranSupplierEntity?>(null, (a, p) => a == null || p.berlakuSampai.compareTo(a.berlakuSampai) > 0 ? p : a);
    if (lama != null && lama.harga == harga && lama.berlakuSampai.compareTo(tgl) >= 0) return;
    final sampai = DateTime.parse(tgl).add(const Duration(days: 30));
    final berlaku = lama != null && lama.berlakuSampai.compareTo(tgl) >= 0 ? lama.berlakuSampai : isoTanggal(sampai);
    await simpanPenawaran(PenawaranSupplierEntity(
      id: lama?.id ?? 'PNW-${DateTime.now().millisecondsSinceEpoch}-$kodeBarang',
      supplierId: supId,
      supplier: supNama,
      kodeBarang: kodeBarang,
      harga: harga,
      minQty: lama?.minQty ?? 0,
      berlakuSampai: berlaku,
      catatan: [if ((lama?.catatan ?? '').isNotEmpty) lama!.catatan!, 'Harga dari barang masuk $tgl'].join(' · '),
      tanggal: tgl,
      leadTimeHari: lama?.leadTimeHari ?? 0,
    ));
  }

  // ───────── 3-way match (Odoo: bill control PO · terima · faktur) ─────────

  /// Per baris PO: qty dipesan, diterima baik, dan reject, dari mutasi masuk berreferensi "Ref: nomorPO".
  List<({PurchaseOrderItemEntity item, int diterima, int reject})> cocokPo(PurchaseOrderEntity po) {
    final masuk = db.stockMovements
        .where((m) => m.tipe == 'MASUK' && (m.catatan ?? '').split(' | ').contains('Ref: ${po.nomorPO}'))
        .toList();
    return [
      for (final it in db.store.purchaseOrderItems.values.where((i) => i.poId == po.id))
        (
          item: it,
          diterima: masuk.where((m) => m.kodeBarang == it.kodeBarang).fold(0, (s, m) => s + m.qty),
          reject: masuk
              .where((m) => m.kodeBarang == it.kodeBarang)
              .fold(0, (s, m) => s + (int.tryParse(RegExp(r'Reject QC (\d+)').firstMatch(m.catatan ?? '')?.group(1) ?? '') ?? 0)),
        ),
    ];
  }

  // ───────── Payroll (Odoo: Employees + Payslip sederhana) ─────────

  Future<void> simpanKaryawan(KaryawanEntity k) async {
    if (k.nama.trim().isEmpty) throw ArgumentError('Nama karyawan wajib diisi');
    db.store.karyawans[k.id] = k;
  }

  /// Hari kerja Senin–Jumat dalam periode (jadwal owner: Sabtu/Minggu libur).
  static int hariKerja(DateTime dari, DateTime sampai) {
    var n = 0;
    for (var d = DateTime(dari.year, dari.month, dari.day); !d.isAfter(sampai); d = DateTime(d.year, d.month, d.day + 1)) {
      if (d.weekday <= DateTime.friday) n++;
    }
    return n;
  }

  /// Karyawan aktif dengan email login ini (operator yang login → namanya di tugas produksi).
  KaryawanEntity? karyawanUntukEmail(String email) {
    final e = email.trim().toLowerCase();
    if (e.isEmpty) return null;
    return db.store.karyawans.values.where((k) => k.aktif && (k.email ?? '').trim().toLowerCase() == e).firstOrNull;
  }

  /// Pcs lolos QC (jadi + lebih, tanpa reject) tugas Selesai atas nama operator dalam periode (gaji borongan).
  int pcsBorongan(KaryawanEntity k, DateTime dari, DateTime sampai) {
    final nama = k.namaTugas.trim().toLowerCase();
    final a = DateTime(dari.year, dari.month, dari.day).millisecondsSinceEpoch;
    final b = DateTime(sampai.year, sampai.month, sampai.day + 1).millisecondsSinceEpoch;
    return db.store.productionTasks.values
        .where((t) =>
            t.status == 'Selesai' &&
            (t.operator ?? '').trim().toLowerCase() == nama &&
            (t.selesaiTimestamp ?? 0) >= a &&
            (t.selesaiTimestamp ?? 0) < b)
        .fold(0, (s, t) => s + t.qtyTarget + t.qtyLebih);
  }

  /// Kasbon karyawan yang belum lunas, terlama dulu.
  List<HutangPiutangEntity> kasbonTerbuka(KaryawanEntity k) => db.store.hutangPiutangs.values
      .where((h) => h.id.startsWith('PTG-KASBON-') && h.pihak == k.nama && h.status == 'Belum Lunas')
      .toList()
    ..sort((a, b) => a.tanggal.compareTo(b.tanggal));

  double sisaKasbon(KaryawanEntity k) =>
      kasbonTerbuka(k).fold(0.0, (s, h) => s + math.max(0.0, sisaHutangPiutang(h)));

  /// Kasbon: kas keluar kategori "Kasbon karyawan" + piutang karyawan, dipotong saat gajian.
  Future<void> beriKasbon(KaryawanEntity k, double nominal, {String? tanggal, String? sumberDana, bool tunai = true}) async {
    if (nominal <= 0) throw ArgumentError('Nominal kasbon harus lebih dari 0');
    final t = normalTanggal(tanggal ?? Formatters.getCurrentDateStr());
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = 'PTG-KASBON-$now-${_nextSeq()}';
    db.store.hutangPiutangs[id] = HutangPiutangEntity(
        id: id, tipe: 'PIUTANG', pihak: k.nama, keterangan: 'Kasbon ${k.nama}', nominal: nominal, tanggal: t, createdAt: now);
    // Tanpa hutangPiutangId: kas keluar ini pemberian kasbon, bukan pelunasan.
    await recordManualCashflow(CashflowTransactionEntity(
      id: 'CSH-KASBON-$now-${_nextSeq()}',
      tanggal: t,
      timestamp: now,
      nominal: nominal,
      kategori: 'Kasbon karyawan',
      tipe: 'KELUAR',
      metodePembayaran: tunai ? 'Kas Tunai' : 'Transfer Bank',
      sumberDana: sumberDana,
      keterangan: 'Kasbon ${k.nama}',
      referensiTransaksi: id,
      createdAt: now,
    ));
  }

  RincianGaji hitungGaji(KaryawanEntity k, DateTime dari, DateTime sampai,
      {String? label, int? hariHadir, double jamLembur = 0, double bonus = 0, double potongan = 0, double? kasbon}) {
    final hari = hariHadir ?? hariKerja(dari, sampai);
    double pokok;
    String ket;
    switch (k.skema) {
      case 'HARIAN':
        pokok = hari * k.upahHarian;
        ket = '$hari hari × ${Formatters.formatRupiah(k.upahHarian)}';
      case 'BORONGAN':
        final pcs = pcsBorongan(k, dari, sampai);
        pokok = pcs * k.tarifPcs;
        ket = '${Formatters.formatNumber(pcs)} pcs × ${Formatters.formatRupiah(k.tarifPcs)}';
      default:
        pokok = k.gajiPokok;
        ket = 'gaji tetap';
    }
    final r = RincianGaji(
      karyawan: k,
      periode: '${isoTanggal(dari)}_${isoTanggal(sampai)}',
      labelPeriode: label ?? '${isoTanggal(dari)} s/d ${isoTanggal(sampai)}',
      hari: hari,
      pokok: pokok,
      ketPokok: ket,
      tunjangan: k.tunjangan,
      lembur: jamLembur * k.tarifLembur,
      bonus: bonus,
      potongan: potongan,
    );
    r.kasbon = math.max(0.0, math.min(kasbon ?? sisaKasbon(k), r.bruto));
    return r;
  }

  static String isoTanggal(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Keterangan kas gaji yang sudah dibayar untuk karyawan & periode ini (null = belum dibayar).
  String? keteranganGaji(RincianGaji r) =>
      db.store.cashflowTransactions.values.where((t) => t.referensiTransaksi == r.ref).firstOrNull?.keterangan;

  /// Bayar gaji: kas keluar kategori "Gaji" sebesar gaji bersih (setelah potong kasbon), lalu kasbon dilunasi lewat potong gaji tanpa kas masuk.
  Future<void> bayarGaji(RincianGaji r, {String? tanggal, String? sumberDana, bool tunai = false}) async {
    if (keteranganGaji(r) != null) throw StateError('Gaji ${r.karyawan.nama} periode ini sudah dibayar');
    if (r.bruto <= 0) throw ArgumentError('Total gaji ${r.karyawan.nama} masih kosong');
    if (r.kasbon > sisaKasbon(r.karyawan) + 0.5) throw ArgumentError('Potongan kasbon melebihi sisa kasbon');
    final t = normalTanggal(tanggal ?? Formatters.getCurrentDateStr());
    final now = DateTime.now().millisecondsSinceEpoch;
    await recordManualCashflow(CashflowTransactionEntity(
      id: 'CSH-GAJI-$now-${_nextSeq()}',
      tanggal: t,
      timestamp: now,
      nominal: r.dibayar,
      potongKasbon: r.kasbon,
      kategori: 'Gaji',
      tipe: 'KELUAR',
      metodePembayaran: tunai ? 'Kas Tunai' : 'Transfer Bank',
      sumberDana: sumberDana,
      keterangan: r.ringkas,
      referensiTransaksi: r.ref,
      createdAt: now,
    ));
    var sisa = r.kasbon;
    for (final h in kasbonTerbuka(r.karyawan)) {
      if (sisa <= 0.5) break;
      final sisaH = math.max(0.0, sisaHutangPiutang(h));
      final j = math.min(sisa, sisaH);
      if (j <= 0) continue;
      if (sisaH - j <= 0.5) {
        db.store.hutangPiutangs[h.id] = h.copyWith(status: 'Lunas');
      } else {
        final potonganId = 'PTG-KASBON-POTONG-${h.id}-$now-${_nextSeq()}';
        db.store.hutangPiutangs[potonganId] = HutangPiutangEntity(
          id: potonganId,
          tipe: 'PIUTANG',
          pihak: h.pihak,
          keterangan: 'Potong gaji ${r.labelPeriode} (${h.id})',
          nominal: -j,
          tanggal: t,
          status: 'Lunas',
          createdAt: now,
        );
      }
      sisa -= j;
    }
  }

  // ───────── Beban rutin & anggaran (Odoo: recurring entries, budget) ─────────

  List<BebanRutin> get bebanRutin => bacaBebanRutin(db.store.companyProfile?.bebanRutin);

  Future<void> simpanBebanRutin(List<BebanRutin> l) async {
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(bebanRutin: tulisBebanRutin(l), updatedAt: DateTime.now().millisecondsSinceEpoch));
  }

  /// Beban rutin bulan ini yang sudah jatuh tempo per [hariIni] tapi belum tercatat di kas.
  List<BebanRutin> bebanRutinBelumDicatat([String? hariIni]) {
    final t = normalTanggal(hariIni ?? Formatters.getCurrentDateStr());
    final d = DateTime.parse(t);
    final akhirBulan = DateTime(d.year, d.month + 1, 0).day;
    final sudah = {for (final x in db.store.cashflowTransactions.values) x.referensiTransaksi};
    return bebanRutin
        .where((b) => math.min(b.hari, akhirBulan) <= d.day && !sudah.contains(refBebanRutin(b, t.substring(0, 7))))
        .toList();
  }

  Future<void> catatBebanRutin(BebanRutin b, {String? tanggal, String? sumberDana, bool tunai = false}) async {
    final t = normalTanggal(tanggal ?? Formatters.getCurrentDateStr());
    final now = DateTime.now().millisecondsSinceEpoch;
    await recordManualCashflow(CashflowTransactionEntity(
      id: 'CSH-RUTIN-$now-${_nextSeq()}',
      tanggal: t,
      timestamp: now,
      nominal: b.nominal,
      kategori: b.kategori,
      tipe: 'KELUAR',
      metodePembayaran: tunai ? 'Kas Tunai' : 'Transfer Bank',
      sumberDana: sumberDana,
      keterangan: b.nama,
      referensiTransaksi: refBebanRutin(b, t.substring(0, 7)),
      createdAt: now,
    ));
  }

  Map<String, double> get anggaranBeban => bacaAnggaran(db.store.companyProfile?.anggaranBeban);

  Future<void> simpanAnggaran(Map<String, double> m) async {
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(anggaranBeban: tulisAnggaran(m), updatedAt: DateTime.now().millisecondsSinceEpoch));
  }

  /// Stok per tanggal (Odoo: Inventory Valuation at Date). Qty = saldo mutasi terakhir sampai [tanggal].
  /// Nilai per barang = qty × rata-rata modal batch yang masuk sampai tanggal itu (perkiraan);
  /// total resmi = saldo akun Persediaan di jurnal pada tanggal itu (sama dengan Neraca).
  ({List<({ProductEntity p, int qty, double nilai})> barang, double? persediaanJurnal}) stokPadaTanggal(String tanggal) {
    final t = normalTanggal(tanggal);
    final batas = DateTime.parse(t).add(const Duration(days: 1)).millisecondsSinceEpoch;
    final terakhir = <String, StockMovementEntity>{};
    for (final m in db.stockMovements) {
      if (normalTanggal(m.tanggal).compareTo(t) > 0) continue;
      final lama = terakhir[m.kodeBarang];
      if (lama == null || m.timestamp > lama.timestamp || (m.timestamp == lama.timestamp && m.id > lama.id)) terakhir[m.kodeBarang] = m;
    }
    final barang = <({ProductEntity p, int qty, double nilai})>[];
    for (final p in db.store.products.values) {
      final qty = terakhir[p.kodeBarang]?.saldoSetelah ?? 0;
      if (qty == 0) continue;
      final masuk = db.stockBatches.where((b) => b.kodeBarang == p.kodeBarang && b.tanggalMasuk < batas).toList();
      final q = masuk.fold(0, (s, b) => s + b.qtyMasuk);
      final rata = q > 0 ? masuk.fold(0.0, (s, b) => s + b.qtyMasuk * b.hargaBeliPabrik) / q : p.hargaBeli;
      barang.add((p: p, qty: qty, nilai: qty * rata));
    }
    barang.sort((a, b) => b.nilai.compareTo(a.nilai));
    final jurnal = db.store.jurnals.values.where((j) => j.kunci != KUNCI_TUTUP_BUKU).toList();
    final persediaan = jurnal.isEmpty
        ? null
        : saldoPerAkun(jurnal, db.store.jurnalBaris, t).where((s) => s.akun == Akun.PERSEDIAAN).firstOrNull?.saldo ?? 0.0;
    return (barang: barang, persediaanJurnal: persediaan);
  }

  /// PPN yang masih harus disetor (keluaran − masukan − setoran "Setor PPN"); negatif = lebih bayar.
  double ppnTerutang() {
    var n = 0.0;
    for (final i in db.store.invoices.values) {
      if (i.ppnPersen > 0 && i.statusApproval == 'Disetujui' && i.statusPesanan.toLowerCase() != 'batal' && i.tanggalKirim != null) {
        n += i.ppnNominal;
      }
    }
    for (final h in db.store.hutangPiutangs.values) {
      n -= h.ppn;
    }
    for (final t in db.store.cashflowTransactions.values.where((t) => t.statusApproval == 'Disetujui')) {
      n -= t.ppn;
      if (t.kategori == 'Setor PPN') n -= t.nominal;
    }
    return n;
  }

  Future<List<SaranRestock>> saranRestock({bool denganSupplier = true}) async {
    final poBerjalan = db.store.purchaseOrders.values
        .where((p) => p.status == 'Dipesan' || p.status == 'Dikirim Supplier')
        .toList();
    final masukPo = <String, int>{};
    for (final po in poBerjalan) {
      for (final item in db.store.purchaseOrderItems.values
          .where((i) => i.poId == po.id)) {
        masukPo[item.kodeBarang] = (masukPo[item.kodeBarang] ?? 0) + item.qty;
      }
    }
    final dipesan = await stokDipesan(termasukMenunggu: false);
    final lead = leadTimeSupplier();
    final out = <SaranRestock>[];
    for (final p in db.store.products.values.where((p) => !p.isArchived)) {
      final masuk = masukPo[p.kodeBarang] ?? 0;
      final perkiraan = p.stockQty - (dipesan[p.kodeBarang] ?? 0) + masuk;
      // Kekurangan untuk pesanan ikut disarankan walau stok minimum 0 (audit S5); dibulatkan per dus.
      final dus = p.uomDusToPcs < 1 ? 1 : p.uomDusToPcs;
      final kurangPesanan = perkiraan < 0 ? ((-perkiraan + dus - 1) ~/ dus) * dus : 0;
      final qty = math.max(qtyRestock(perkiraan, p.reorderPoint, p.stokMaks, p.uomDusToPcs), kurangPesanan);
      if (qty <= 0) continue;
      final listHarga =
          denganSupplier ? await bandingHargaSupplier(p.kodeBarang) : const <HargaSupplierBarang>[];
      final termurah = listHarga.firstOrNull;
      out.add(SaranRestock(
        kodeBarang: p.kodeBarang,
        namaBarang: p.namaBarang,
        stok: p.stockQty,
        masukPo: masuk,
        min: p.reorderPoint,
        maks: p.stokMaks > p.reorderPoint ? p.stokMaks : p.reorderPoint * 2,
        qtySaran: qty,
        supplier: termurah?.supplier,
        kodeBeli: termurah?.kodeBarang ?? p.kodeBarang,
        hargaBeli: termurah?.hargaBeli ?? p.hargaBeli,
        leadTimeHari: termurah == null ? null : lead[termurah.supplier] ?? leadTimePenawaran(termurah.supplier, kodeBarang: p.kodeBarang),
        pesanPalingLambat: pesanPalingLambat(
          p.kodeBarang,
          termurah == null ? null : lead[termurah.supplier] ?? leadTimePenawaran(termurah.supplier, kodeBarang: p.kodeBarang),
          aturanJadwal(db.store.companyProfile),
        ),
      ));
    }
    return out;
  }

  /// Rata-rata hari dari tanggal pesan sampai diterima, per supplier, dari 5 PO diterima terakhir
  /// (seperti lead time Odoo yang dihitung dari riwayat, tanpa field baru di data supplier).
  Map<String, double> leadTimeSupplier() {
    final per = <String, List<(LocalDate, int)>>{};
    for (final po in db.store.purchaseOrders.values) {
      if (po.status != 'Diterima' || po.diterimaTanggal == null) continue;
      final a = tanggalLokal(po.tanggalPesan), b = tanggalLokal(po.diterimaTanggal!);
      if (a == null || b == null) continue;
      final hari = b.toDateTimeUtc().difference(a.toDateTimeUtc()).inDays;
      if (hari < 0) continue;
      // PO dari saran restock menyimpan nama supplier, PO manual menyimpan id: samakan ke nama.
      final supId = idSupplierDari(po.supplierId);
      final nama = db.store.suppliers[supId]?.nama ?? po.supplierId;
      per.putIfAbsent(nama, () => []).add((a, hari));
    }
    return {
      for (final e in per.entries)
        e.key: () {
          final l = e.value..sort((x, y) => y.$1.compareTo(x.$1));
          final ambil = l.take(5).toList();
          return ambil.fold<int>(0, (s, x) => s + x.$2) / ambil.length;
        }(),
    };
  }

  Future<String> buatPoDariSaran(
    String supplier,
    List<SaranRestock> saran,
  ) async {
    if (saran.isEmpty) throw ArgumentError('Tidak ada barang untuk diorder');
    final poId = 'PO-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}';
    final nomor = await generateNextPONumber();
    final items = <PurchaseOrderItemEntity>[];
    for (int i = 0; i < saran.length; i++) {
      final s = saran[i];
      final nama = db.store.products[s.kodeBeli]?.namaBarang ?? s.namaBarang;
      items.add(PurchaseOrderItemEntity(
        id: 'POI-$poId-$i',
        poId: poId,
        kodeBarang: s.kodeBeli,
        namaBarang: nama,
        qty: s.qtySaran,
        hargaSatuan: s.hargaBeli,
        subtotal: s.qtySaran * s.hargaBeli,
      ));
    }
    await createPurchaseOrder(
      PurchaseOrderEntity(
        id: poId,
        nomorPO: nomor,
        supplierId: supplier,
        tanggalPesan: Formatters.getCurrentDateStr(),
        totalHarga: items.fold<double>(0.0, (s, i) => s + i.subtotal),
        catatan: 'Dari saran restock (stok di bawah minimal)',
        status: 'Dipesan',
      ),
      items,
    );
    return nomor;
  }

  Future<List<PiutangCustomer>> umurPiutang([String? hariIni]) async {
    final hari = LocalDate.parse(
      normalTanggal(hariIni ?? Formatters.getCurrentDateStr()),
    ).toDateTime();
    final dibayar = <String, double>{};
    for (final p in db.store.payments.values) {
      dibayar[p.invoiceId] = (dibayar[p.invoiceId] ?? 0.0) + p.jumlah;
    }
    final byCust = <String, List<(InvoiceEntity, double)>>{};
    for (final inv in db.store.invoices.values) {
      if (inv.statusApproval != 'Disetujui' ||
          inv.tanggalKirim == null ||
          inv.statusPesanan.toLowerCase() == 'batal') {
        continue;
      }
      final sisa = sisaPiutang(inv);
      if (sisa > 0.5) {
        byCust.putIfAbsent(inv.customerId, () => []).add((inv, sisa));
      }
    }
    final out = <PiutangCustomer>[];
    for (final entry in byCust.entries) {
      final customerId = entry.key;
      final daftar = entry.value;
      double belum = 0.0, t30 = 0.0, t60 = 0.0, lebih = 0.0;
      int terlama = 0;
      for (final (inv, sisa) in daftar) {
        final DateTime jatuhTempo;
        if (inv.dueDate != null) {
          final dt = DateTime.fromMillisecondsSinceEpoch(inv.dueDate!);
          jatuhTempo = DateTime(dt.year, dt.month, dt.day);
        } else {
          jatuhTempo =
              LocalDate.parse(normalTanggal(inv.tanggalKirim!)).toDateTime();
        }
        final telat = hari.difference(jatuhTempo).inDays;
        if (telat > terlama) terlama = telat;
        if (telat <= 0) {
          belum += sisa;
        } else if (telat <= 30) {
          t30 += sisa;
        } else if (telat <= 60) {
          t60 += sisa;
        } else {
          lebih += sisa;
        }
      }
      final c = db.store.customers[customerId];
      out.add(PiutangCustomer(
        customerId: customerId,
        nama: (c?.namaBisnis != null && c!.namaBisnis!.trim().isNotEmpty)
            ? c.namaBisnis!
            : (c?.namaCustomer ?? customerId),
        phone: c?.phone,
        belumJatuhTempo: belum,
        telat1sd30: t30,
        telat31sd60: t60,
        telatLebih60: lebih,
        hariTerlamaTelat: terlama,
        tagihan: daftar.map((e) => (e.$1.nomorInvoice, e.$1.tanggal, e.$2)).toList(),
      ));
    }
    out.sort((a, b) {
      final cmp = b.hariTerlamaTelat.compareTo(a.hariTerlamaTelat);
      return cmp != 0 ? cmp : b.total.compareTo(a.total);
    });
    return out;
  }

  Future<JatuhTempoRingkas> ringkasanJatuhTempo([
    String? hariIni,
    int? nowMillis,
  ]) async {
    final tgl = hariIni ?? Formatters.getCurrentDateStr();
    final now = nowMillis ?? DateTime.now().millisecondsSinceEpoch;
    final batasUtang = _addDays(tgl, 2);
    double sisa(HutangPiutangEntity hp) =>
        hp.nominal - _getPaidForHutangPiutang(hp.id);

    final utang = db.store.hutangPiutangs.values
        .where((h) =>
            h.tipe == 'HUTANG' &&
            h.status == 'Belum Lunas' &&
            h.jatuhTempo != null &&
            h.jatuhTempo!.trim().isNotEmpty &&
            h.jatuhTempo!.compareTo(batasUtang) <= 0)
        .map(sisa)
        .where((v) => v > 0.5)
        .toList();
    final piutangManual = db.store.hutangPiutangs.values
        .where((h) =>
            h.tipe == 'PIUTANG' &&
            h.status == 'Belum Lunas' &&
            h.jatuhTempo != null &&
            h.jatuhTempo!.trim().isNotEmpty &&
            h.jatuhTempo!.compareTo(tgl) < 0)
        .map(sisa)
        .where((v) => v > 0.5)
        .toList();
    final piutangPesanan = db.store.invoices.values
        .where((i) =>
            i.statusApproval == 'Disetujui' &&
            i.statusPesanan.toLowerCase() != 'batal' &&
            (i.dueDate ?? 0x1fffffffffffff) < now &&
            i.remainingAmount > 0.5)
        .map((i) => i.remainingAmount)
        .toList();
    final piutang = [...piutangManual, ...piutangPesanan];
    return JatuhTempoRingkas(
      hutangJumlah: utang.length,
      hutangTotal: utang.fold<double>(0.0, (a, b) => a + b),
      piutangJumlah: piutang.length,
      piutangTotal: piutang.fold<double>(0.0, (a, b) => a + b),
    );
  }

  String _addDays(String tanggal, int days) {
    try {
      // normalTanggal: "05/10/2026" dulu gagal dibaca sehingga jatuh tempo diam-diam = tanggal faktur.
      final dt = LocalDate.parse(normalTanggal(tanggal)).plusDays(days);
      return dt.toString();
    } catch (e) {
      catatGalat('hitung jatuh tempo "$tanggal"', e);
      return tanggal;
    }
  }

  Future<void> recordHutangPiutangPayment({
    required String id,
    required double jumlah,
    required String tanggal,
    required String metode,
    String? sumberDana,
    String? catatan,
    String? buktiPath,
  }) async {
    final item = db.store.hutangPiutangs[id];
    if (item == null) {
      throw ArgumentError('Catatan utang/piutang tidak ditemukan');
    }
    final sisa = item.nominal - _getPaidForHutangPiutang(id);
    if (jumlah <= 0.0) {
      throw ArgumentError('Nominal pembayaran harus lebih dari 0');
    }
    if (jumlah > sisa + 0.5) {
      throw ArgumentError(
          'Pembayaran ${Formatters.formatRupiah(jumlah)} melebihi sisa ${Formatters.formatRupiah(sisa)}');
    }
    _cekPeriode(tanggal);
    final isHutang = item.tipe == 'HUTANG';
    final cashflow = CashflowTransactionEntity(
      id: 'CSH-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}',
      tanggal: tanggal,
      nominal: jumlah,
      kategori: isHutang ? 'Pembayaran Supplier' : 'Pelunasan Piutang',
      tipe: isHutang ? 'KELUAR' : 'MASUK',
      metodePembayaran: metode,
      sumberDana: sumberDana,
      keterangan:
          '${isHutang ? "Bayar utang ke " : "Terima piutang dari "}${item.pihak}${catatan != null && catatan.trim().isNotEmpty ? " ($catatan)" : ""}',
      statusApproval: 'Disetujui',
      referensiTransaksi: item.keterangan,
      hutangPiutangId: id,
      buktiPath: buktiPath,
      oleh: pencatatAktif(),
    );
    final newStatus = (sisa - jumlah <= 0.5) ? 'Lunas' : 'Belum Lunas';

    // H13 (P2-13): Tulis mutasi kas & pembaruan status hutang/piutang dalam satu WriteBatch atomik.
    final committedToCloud = await FirestoreSyncManager.commitPaymentBatch(
      cashflow: cashflow,
      hutangPiutang: item.copyWith(status: newStatus, versi: item.versi + 1),
    );
    db.store.cashflowTransactions[cashflow.id] = cashflow;
    db.store.hutangPiutangs[id] = item.copyWith(status: newStatus);
    if (committedToCloud) {
      db.log.upsert['cashflowTransactions']?.remove(cashflow.id);
      db.log.upsert['hutangPiutangs']?.remove(id);
    }
  }

  Future<void> setHutangPiutangLunas(String id, bool isLunas) async {
    final item = db.store.hutangPiutangs[id];
    if (item == null) return;
    if (isLunas) {
      throw StateError(
          'Catat pembayarannya agar kas ikut tercatat, jangan hanya ditandai lunas.');
    }
    if (_getPaidForHutangPiutang(id) > 0.0) {
      throw StateError(
          'Sudah ada pembayaran tercatat. Hapus transaksi pembayarannya di Kas & Bank untuk membukanya kembali.');
    }
    db.store.hutangPiutangs[id] = item.copyWith(status: 'Belum Lunas');
  }

  Future<void> deleteHutangPiutang(String id) async {
    if (_getPaidForHutangPiutang(id) > 0.0) {
      throw StateError(
          'Catatan ini sudah punya pembayaran di Kas & Bank, jadi tidak bisa dihapus.');
    }
    db.store.hutangPiutangs.remove(id);
  }

  // ----------------------------------------------------
  // 7. PRODUCTION SCHEDULE (JADWAL PRODUKSI)
  // ----------------------------------------------------

  List<ProductionTaskEntity> getActiveProductionTasks() =>
      db.store.productionTasks.values
          .where((t) => t.status.toLowerCase() != 'selesai')
          .toList();

  ProductionTaskEntity? getProductionTaskById(String id) =>
      db.store.productionTasks[id];

  Future<void> saveProductionTask(ProductionTaskEntity task) async {
    db.store.productionTasks[task.id] = task;
  }

  Future<void> startProductionTask(String taskId, String operatorName, {String? mesin}) async {
    var task = db.store.productionTasks[taskId];
    if (task == null) return;
    if (mesin != null) task = task.copyWith(mesin: mesin);
    final assignedOp = operatorName.trim().isEmpty
        ? (task.operator ?? 'Operator')
        : operatorName;
    db.store.productionTasks[taskId] = task.copyWith(
      status: 'Proses',
      operator: assignedOp,
      mulaiTimestamp:
          task.mulaiTimestamp ?? DateTime.now().millisecondsSinceEpoch,
    );
    _syncInvoiceStatusToDiproses(taskId, task.nomorTask);
  }

  Future<void> updateProductionTaskStatus(
    String taskId,
    String status, {
    String? alasanKendala,
    String? buktiFotoSelesai,
    int qtyReject = 0,
    String? hasilQc,
    String? alasanTelat,
    String? alasanReject,
    int qtyLebih = 0,
  }) async {
    final task = db.store.productionTasks[taskId];
    if (task == null) return;
    final wasDone = task.status.toLowerCase() == 'selesai';
    final nowDone = status.toLowerCase() == 'selesai';
    final baruSelesai = nowDone && !wasDone;
    final catatReject = qtyReject > 0 && baruSelesai;
    // Cetak stok untuk customer langganan: seluruh hasil jadi sisa sablon customer itu (dipakai saat ia pesan).
    final lebih = baruSelesai ? math.max(0, qtyLebih + (task.sumber == 'STOK_CUSTOMER' ? task.qtyTarget : 0)) : 0;
    final tambahan = baruSelesai
        ? <String>[
            if (catatReject)
              'Reject $qtyReject pcs${alasanReject != null ? ' ($alasanReject)' : ''}',
            if (lebih > 0) 'Lebih $lebih pcs disimpan',
            if (hasilQc != null && hasilQc.trim().isNotEmpty) hasilQc,
          ]
        : const <String>[];

    int lebihKembali = 0;
    if (wasDone && !nowDone && task.qtyLebih > 0) {
      final c = await customerUntukTask(task.id);
      if (c != null) {
        final sisaList = await sisaSablonCustomer(c.id);
        final avail = sisaList
                .where((s) => s.kodeBarang == task.kodeBarang)
                .firstOrNull
                ?.qty ??
            0;
        lebihKembali = math.min(avail, task.qtyLebih);
      } else {
        lebihKembali = task.qtyLebih;
      }
    }

    final newCatatan = tambahan.isEmpty
        ? task.catatan
        : [
            if (task.catatan != null && task.catatan!.isNotEmpty) task.catatan!,
            ...tambahan
          ].join(' • ');

    final updated = task.copyWith(
      catatan: newCatatan,
      status: status,
      alasanKendala: status.toLowerCase() == 'terkendala'
          ? (alasanKendala ?? task.alasanKendala)
          : null,
      mulaiTimestamp: status.toLowerCase() == 'proses'
          ? (task.mulaiTimestamp ?? DateTime.now().millisecondsSinceEpoch)
          : task.mulaiTimestamp,
      selesaiTimestamp:
          nowDone ? DateTime.now().millisecondsSinceEpoch : null,
      buktiFotoSelesai:
          nowDone ? (buktiFotoSelesai ?? task.buktiFotoSelesai) : task.buktiFotoSelesai,
      alasanTelat: nowDone ? (alasanTelat ?? task.alasanTelat) : null,
      qtyReject: (wasDone && !nowDone) ? 0 : task.qtyReject + (catatReject ? qtyReject : 0),
      alasanReject: catatReject ? alasanReject : task.alasanReject,
      qtyLebih: (wasDone && !nowDone) ? 0 : task.qtyLebih + lebih,
    );
    db.store.productionTasks[taskId] = updated;

    if (task.isAutoMTO && wasDone != nowDone) {
      await _applyMtoProductionStock(task, produced: nowDone);
    }
    if (catatReject) {
      await _recordProductionReject(task, qtyReject, alasanReject);
    }
    if (lebih > 0) {
      await _catatSablonLebih(task, lebih);
    }
    if (wasDone != nowDone) {
      final ikutCetak = (catatReject ? qtyReject : 0) + lebih;
      if (nowDone) {
        _catatJasaSablon(task, ikutCetak);
        await _konsumsiBahanProduksi(task, ikutCetak);
      } else {
        _hapusJasaSablon(task);
        await _kembalikanBahanProduksi(task);
      }
      if (lebihKembali > 0) {
        await _batalkanSablonLebih(task, lebihKembali);
      }
    }

    if (status.toLowerCase() == 'proses') {
      _syncInvoiceStatusToDiproses(taskId, task.nomorTask);
    } else if (nowDone) {
      _syncInvoiceStatusToSiapKirimIfAllDone(taskId, task.nomorTask);
    }
  }

  String _idFeeMarketing(String invoiceId) => 'HTG-FEE-$invoiceId';

  void _catatFeeMarketing(String invoiceId) {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) return;
    final marketing = inv.marketing?.trim();
    if (marketing == null || marketing.isEmpty) return;
    if (inv.statusApproval != 'Disetujui' ||
        inv.remainingAmount > 0.5 ||
        inv.statusPesanan.toLowerCase() == 'batal') {
      return;
    }
    final feeId = _idFeeMarketing(invoiceId);
    if (db.store.hutangPiutangs.containsKey(feeId)) return;
    final persen = Formatters.feeMarketingPersen(inv.subtotal);
    final lastPayTgl = db.store.payments.values
        .where((p) => p.invoiceId == invoiceId && p.tanggal.trim().isNotEmpty)
        .map((p) => normalTanggal(p.tanggal))
        .lastOrNull;
    final tglFee = lastPayTgl ??
        (inv.tanggal.trim().isNotEmpty
            ? normalTanggal(inv.tanggal)
            : Formatters.getCurrentDateStr());
    db.store.hutangPiutangs[feeId] = HutangPiutangEntity(
      id: feeId,
      tipe: 'HUTANG',
      pihak: marketing,
      keterangan:
          'Fee marketing ${inv.nomorInvoice} • ${persen.toInt()}% x ${Formatters.formatRupiah(inv.subtotal)}',
      nominal: inv.subtotal * persen / 100.0,
      tanggal: tglFee,
    );
  }

  List<BahanResep> _bahanResepUntuk(ProductionTaskEntity task) {
    final invId = db.taskInvoiceRefs
        .where((r) => r.taskId == task.id)
        .map((r) => r.invoiceId)
        .firstOrNull;
    final customerId = invId != null ? db.store.invoices[invId]?.customerId : null;
    final catatan = (customerId != null
            ? db.store.hppCustomers['$customerId|${task.kodeBarang}']?.catatan
            : null) ??
        db.store.productBoms[task.kodeBarang]?.catatan;
    return BomPillarHelper.parseBahan(catatan);
  }

  String _refPemakaian(ProductionTaskEntity task) =>
      'Pemakaian produksi ${task.nomorTask}';

  Future<void> _konsumsiBahanProduksi(
    ProductionTaskEntity task,
    int qtyReject,
  ) async {
    final pcs = task.qtyTarget + qtyReject;
    for (final b in _bahanResepUntuk(task)) {
      final prod = db.store.products[b.kode];
      if (prod == null) continue;
      final qty = math.max(1, (b.perPcs * pcs).round());
      final sisa = prod.stockQty - qty;
      db.store.products[b.kode] = prod.copyWith(stockQty: sisa);
      final fifo = await consumeStockFifo(b.kode, qty);
      final modal = fifo > 0.0 ? fifo : prod.hargaBeli;
      db.stockMovements.add(StockMovementEntity(
        id: db.nextMovementId(),
        tanggal: Formatters.getCurrentDateTimeStr(),
        kodeBarang: b.kode,
        tipe: 'KELUAR',
        qty: qty,
        referensi: _refPemakaian(task),
        saldoSetelah: sisa,
        catatan: '${Formatters.formatNumber(pcs)} pcs x ${b.perPcs} ${prod.unit}/pcs (${task.namaBarang})',
        kategoriKeluarManual: KELUAR_PEMAKAIAN_PRODUKSI,
        hargaSatuan: modal,
      ));
    }
  }

  Future<void> _kembalikanBahanProduksi(ProductionTaskEntity task) async {
    final dipakai = db.stockMovements
        .where((m) =>
            m.tipe == 'KELUAR' && m.referensi == _refPemakaian(task))
        .toList();
    final sudahKembali = <String, int>{};
    for (final m in db.stockMovements.where((m) =>
        m.tipe == 'RETUR_MASUK' &&
        m.referensi == 'Batal ${_refPemakaian(task)}')) {
      sudahKembali[m.kodeBarang] = (sudahKembali[m.kodeBarang] ?? 0) + m.qty;
    }
    final byKode = <String, List<StockMovementEntity>>{};
    for (final m in dipakai) {
      byKode.putIfAbsent(m.kodeBarang, () => []).add(m);
    }
    for (final entry in byKode.entries) {
      final kode = entry.key;
      final daftar = entry.value;
      final totalQty = daftar.fold<int>(0, (s, m) => s + m.qty);
      final qty = totalQty - (sudahKembali[kode] ?? 0);
      if (qty <= 0) continue;
      final prod = db.store.products[kode];
      if (prod == null) continue;
      final modal = daftar.fold<double>(
              0.0, (s, m) => s + m.qty * m.hargaSatuan) /
          totalQty;
      db.store.products[kode] = prod.copyWith(stockQty: prod.stockQty + qty);
      await recordIncomingStockBatch(
        kodeBarang: kode,
        qty: qty,
        hppSatuan: modal,
        noPoOrRef: 'BATAL ${task.nomorTask}',
      );
      db.stockMovements.add(StockMovementEntity(
        id: db.nextMovementId(),
        tanggal: Formatters.getCurrentDateTimeStr(),
        kodeBarang: kode,
        tipe: 'RETUR_MASUK',
        qty: qty,
        referensi: 'Batal ${_refPemakaian(task)}',
        saldoSetelah: prod.stockQty + qty,
        catatan: 'Task produksi dibuka lagi',
        hargaSatuan: modal,
      ));
    }
  }

  String _idJasaSablon(String taskId) => 'HTG-SABLON-$taskId';

  /// Operator yang terdaftar sebagai karyawan aktif (dibayar lewat Gaji, mis. borongan per pcs).
  bool operatorKaryawan(String? operator) {
    final n = (operator ?? '').trim().toLowerCase();
    if (n.isEmpty) return false;
    return db.store.karyawans.values.any((k) =>
        k.aktif && ((k.namaOperator ?? '').trim().toLowerCase() == n || k.nama.trim().toLowerCase() == n));
  }

  void _catatJasaSablon(ProductionTaskEntity task, int qtyReject) {
    // Dicetak operator sendiri: upahnya masuk slip gaji (borongan), bukan hutang ke mitra sablon. Mencegah biaya ganda.
    if (operatorKaryawan(task.operator)) return;
    final mitra = db.store.suppliers.values
        .where((s) => s.tarifSablonPerPcs > 0)
        .firstOrNull;
    if (mitra == null) return;
    final id = _idJasaSablon(task.id);
    if (db.store.hutangPiutangs.containsKey(id)) return;
    final qty = task.qtyTarget + qtyReject;
    // Keputusan owner 2026-11-08: biaya sablon dicatat di hari tugas selesai, bukan tanggal invoice.
    final today = Formatters.getCurrentDateStr();
    db.store.hutangPiutangs[id] = HutangPiutangEntity(
      id: id,
      tipe: 'HUTANG',
      pihak: mitra.nama,
      keterangan:
          'Jasa sablon ${task.nomorTask} • ${task.namaBarang} ${Formatters.formatNumber(qty)} pcs x ${Formatters.formatRupiah(mitra.tarifSablonPerPcs)}',
      nominal: qty * mitra.tarifSablonPerPcs,
      tanggal: today,
      jatuhTempo: _addDays(today, mitra.terminHari),
    );
  }

  void _hapusJasaSablon(ProductionTaskEntity task) {
    final id = _idJasaSablon(task.id);
    if (db.store.hutangPiutangs.containsKey(id) &&
        _getPaidForHutangPiutang(id) <= 0.0) {
      db.store.hutangPiutangs.remove(id);
    }
  }

  Future<void> catatOngkirPesanan(
    String invoiceId,
    double nominal,
    String rekening, {
    String? id,
    String? keterangan,
  }) async {
    if (nominal <= 0.0) throw ArgumentError('Ongkir harus lebih dari 0');
    final inv = db.store.invoices[invoiceId];
    if (inv == null) throw ArgumentError('Pesanan tidak ditemukan');
    final tunai = rekening.toLowerCase().contains('tunai');
    await recordManualCashflow(CashflowTransactionEntity(
      id: id ?? 'CSH-ONGKIR-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}',
      tanggal: Formatters.getCurrentDateStr(),
      nominal: nominal,
      kategori: KATEGORI_ONGKIR_KIRIM,
      tipe: 'KELUAR',
      metodePembayaran: tunai ? 'Kas Tunai' : 'Transfer Bank',
      sumberDana: rekening,
      keterangan: keterangan ?? 'Ongkir kirim ${inv.nomorInvoice}',
      referensiTransaksi: inv.nomorInvoice,
    ));
  }

  Future<double> totalOngkirPesanan(String invoiceId) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) return 0.0;
    return db.store.cashflowTransactions.values
        .where((tx) =>
            tx.tipe == 'KELUAR' &&
            tx.kategori == KATEGORI_ONGKIR_KIRIM &&
            tx.referensiTransaksi == inv.nomorInvoice &&
            tx.statusApproval != 'Menunggu Persetujuan' &&
            tx.statusApproval != 'Ditolak')
        .fold<double>(0.0, (s, tx) => s + tx.nominal);
  }

  Future<void> _recordProductionReject(
    ProductionTaskEntity task,
    int qty,
    String? alasan,
  ) async {
    final prod = db.store.products[task.kodeBarang];
    if (prod == null) return;
    final newStock = prod.stockQty - qty;
    db.store.products[task.kodeBarang] = prod.copyWith(stockQty: newStock);
    final modal = await consumeStockFifo(task.kodeBarang, qty);
    db.stockMovements.add(StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: Formatters.getCurrentDateTimeStr(),
      kodeBarang: task.kodeBarang,
      tipe: 'REJECT',
      qty: qty,
      referensi: 'Reject Produksi ${task.nomorTask}',
      saldoSetelah: newStock,
      catatan: '${alasan ?? "Salah cetak"}, tidak bisa dijual',
      hargaSatuan: modal,
    ));
  }

  Future<void> _applyMtoProductionStock(
    ProductionTaskEntity task, {
    required bool produced,
  }) async {
    final qty = db.taskInvoiceRefs
        .where((r) => r.taskId == task.id)
        .fold<int>(0, (s, r) => s + r.qtyDefisit);
    if (qty <= 0) return;
    // Keputusan owner 2026-11-08: Indopack tidak membuat cup, jadi tugas yang kekurangan stok tidak
    // menambah stok (stok minus saat kirim = tanda perlu opname). Membuka lagi tugas lama yang dulu
    // sudah menambah stok tetap menarik stok itu, sekali saja.
    final ref = 'Produksi ${task.nomorTask}';
    final pernahMasuk = db.stockMovements.where((m) => m.referensi == ref && m.tipe == 'PRODUKSI').length -
        db.stockMovements.where((m) => m.referensi == ref && m.tipe == 'PRODUKSI_BATAL').length;
    if (produced || pernahMasuk <= 0) return;
    final prod = db.store.products[task.kodeBarang];
    if (prod == null) return;
    final newStock = produced ? prod.stockQty + qty : prod.stockQty - qty;
    db.store.products[task.kodeBarang] = prod.copyWith(stockQty: newStock);
    if (produced) {
      await recordIncomingStockBatch(
        kodeBarang: task.kodeBarang,
        qty: qty,
        hppSatuan: prod.hargaBeli,
        noPoOrRef: 'PRODUKSI ${task.nomorTask}',
      );
    } else {
      await consumeStockFifo(task.kodeBarang, qty);
    }
    db.stockMovements.add(StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: Formatters.getCurrentDateTimeStr(),
      kodeBarang: task.kodeBarang,
      tipe: produced ? 'PRODUKSI' : 'PRODUKSI_BATAL',
      qty: qty,
      referensi: 'Produksi ${task.nomorTask}',
      saldoSetelah: newStock,
      catatan: produced
          ? 'Hasil produksi Make-to-Order masuk gudang'
          : 'Task produksi dibuka kembali, hasil produksi ditarik',
      hargaSatuan: prod.hargaBeli,
    ));
  }

  void _syncInvoiceStatusToSiapKirimIfAllDone(
    String taskId,
    String nomorTask,
  ) {
    final invIds = db.taskInvoiceRefs
        .where((r) => r.taskId == taskId)
        .map((r) => r.invoiceId)
        .toList();
    for (final invId in invIds) {
      final inv = db.store.invoices[invId];
      if (inv == null) continue;
      final cur = inv.statusPesanan.toLowerCase();
      if (cur == 'dikirim' ||
          cur == 'selesai' ||
          cur == 'dibatalkan' ||
          cur == 'batal') {
        continue;
      }
      final tIds = db.taskInvoiceRefs
          .where((r) => r.invoiceId == invId)
          .map((r) => r.taskId)
          .toList();
      final tasks = tIds
          .map((id) => db.store.productionTasks[id])
          .whereType<ProductionTaskEntity>()
          .toList();
      if (tasks.isNotEmpty &&
          tasks.every((t) => t.status.toLowerCase() == 'selesai')) {
        db.store.invoices[invId] = inv.copyWith(statusPesanan: 'Siap Kirim');
      }
    }
  }

  void _syncInvoiceStatusToDiproses(String taskId, String nomorTask) {
    final invIds = db.taskInvoiceRefs
        .where((r) => r.taskId == taskId)
        .map((r) => r.invoiceId)
        .toList();
    for (final invId in invIds) {
      final inv = db.store.invoices[invId];
      if (inv == null) continue;
      final cur = inv.statusPesanan.toLowerCase();
      if (cur != 'diproses' &&
          cur != 'dikirim' &&
          cur != 'selesai' &&
          cur != 'dibatalkan' &&
          cur != 'batal') {
        db.store.invoices[invId] = inv.copyWith(statusPesanan: 'Diproses');
      }
    }
  }

  JadwalAturan aturanJadwal(CompanyProfileEntity? p) {
    final profil = p ?? const CompanyProfileEntity();
    // Owner 2026-10-28: jam kerja 09.00-17.00, istirahat 12.00-13.00 (bisa diubah di Aturan produksi).
    final rawJk = profil.jamKerjaHarian.trim().isNotEmpty
        ? profil.jamKerjaHarian
        : '09:00-17:00;12:00-13:00';
    final jk = JadwalAturan.bacaJamKerja(rawJk) ??
        JadwalAturan.bacaJamKerja('09:00-17:00;12:00-13:00');
    return JadwalAturan(
      jamKerjaPerHari: jk?.kapasitas ?? (profil.jamKerjaPerHari > 0 ? profil.jamKerjaPerHari : 7.0),
      jamKhusus: JadwalProduksi.bacaJamKhusus(profil.jamKerjaKhusus),
      jamScreenBaru: profil.jamScreenBaru,
      jamScreenAda: profil.jamScreenAda,
      pcsPerJamCup: profil.pcsPerJamCup,
      pcsPerJamBowl: profil.pcsPerJamBowl,
      jamMulai: jk?.mulai ?? 9.0,
      istirahatMulai: jk?.istirahatMulai ?? 12.0,
      istirahatLama: jk?.istirahatLama ?? 1.0,
      hariKirim: profil.hariKirim,
      efisiensiPersen: profil.efisiensiPersen,
    );
  }

  /// Jumlah warna sablon tugas dari item pesanannya (warna 1 & 2); tiap warna = satu kali cetak. Minimal 1.
  int jumlahWarnaTugas(ProductionTaskEntity t) {
    bool ada(String? w) => (w ?? '').trim().isNotEmpty && !(w ?? '').toLowerCase().contains('polos');
    var n = 1;
    for (final r in db.taskInvoiceRefs.where((r) => r.taskId == t.id)) {
      for (final it in db.store.invoiceItems.values.where((i) => i.invoiceId == r.invoiceId && i.kodeBarang == t.kodeBarang)) {
        n = math.max(n, (ada(it.warnaSablon) ? 1 : 0) + (ada(it.warnaSablon2) ? 1 : 0));
      }
    }
    return n;
  }

  /// Mesin aktif dari Aturan produksi (kosong = satu mesin dengan kecepatan bawaan).
  List<Mesin> mesinAktif([CompanyProfileEntity? p]) => Mesin.baca((p ?? db.store.companyProfile)?.daftarMesin).where((m) => m.aktif).toList();

  /// Ringkasan nilai aset stok: modal FIFO (sisa batch x harga beli batch; stok di luar batch pakai harga beli master),
  /// potensi nilai jual, total pcs dan setara dus.
  ({int pcs, double dus, double modal, double jual}) ringkasanAsetStok() {
    final nilaiBatch = <String, double>{};
    final qtyBatch = <String, int>{};
    for (final b in db.stockBatches.where((b) => b.qtyTersisa > 0)) {
      nilaiBatch[b.kodeBarang] = (nilaiBatch[b.kodeBarang] ?? 0) + b.qtyTersisa * b.hargaBeliPabrik;
      qtyBatch[b.kodeBarang] = (qtyBatch[b.kodeBarang] ?? 0) + b.qtyTersisa;
    }
    var pcs = 0, dus = 0.0, modal = 0.0, jual = 0.0;
    for (final p in db.store.products.values.where((p) => !p.isArchived && p.stockQty > 0)) {
      pcs += p.stockQty;
      if (p.uomDusToPcs > 0) dus += p.stockQty / p.uomDusToPcs;
      final q = qtyBatch[p.kodeBarang] ?? 0;
      final diBatch = math.min(p.stockQty, q);
      modal += (diBatch > 0 ? (nilaiBatch[p.kodeBarang] ?? 0) * diBatch / q : 0) + (p.stockQty - diBatch) * p.hargaBeli;
      jual += p.stockQty * (p.hargaJual > 0 ? p.hargaJual : p.harga);
    }
    return (pcs: pcs, dus: dus, modal: modal, jual: jual);
  }

  List<Kemasan> kemasan() => bacaKemasan(db.store.companyProfile?.daftarKemasan);

  Future<void> simpanKemasan(List<Kemasan> daftar) async {
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(daftarKemasan: tulisKemasan(daftar), updatedAt: DateTime.now().millisecondsSinceEpoch));
  }

  /// Pasang kemasan ke banyak SKU; isi per dus SKU ikut kemasan supaya konversi dus-pcs stok tetap sama.
  Future<void> pasangKemasan(String kemasanId, List<String> kodeBarang, {double? beratPerPcs}) async {
    final k = kemasan().where((x) => x.id == kemasanId).firstOrNull;
    if (k == null) return;
    for (final kode in kodeBarang) {
      final p = db.store.products[kode];
      if (p == null) continue;
      await saveProduct(p.copyWith(kemasanId: kemasanId, uomDusToPcs: k.isiDus, beratPerPcs: beratPerPcs, updatedAt: DateTime.now().millisecondsSinceEpoch),
          isNew: false);
    }
  }

  /// Koli yang dikirim di surat jalan: hasil kemas admin, atau usulan otomatis dari kemasan SKU.
  List<KoliKirim> koliSj(SuratJalanEntity s) =>
      (s.kemasanKirim ?? '').isNotEmpty
          ? bacaKoli(s.kemasanKirim)
          : koliDariBarang(kardusPesanan(s.invoiceId, qtyPerBaris: s.rincian), ditimbang: kodeDitimbang());

  /// null = kembali ke usulan otomatis.
  Future<void> simpanKemasSj(String sjId, List<KoliKirim>? koli) async {
    final s = db.store.suratJalans[sjId];
    if (s == null) return;
    db.store.suratJalans[sjId] = s.copyWith(kemasanKirim: koli == null ? '' : tulisKoli(koli));
  }

  List<AturanEkspedisi> aturanEkspedisi() => bacaAturan(db.store.companyProfile?.aturanEkspedisi);

  AturanEkspedisi aturanUntukEkspedisi(String? nama) => aturanUntuk(nama, aturanEkspedisi());

  Future<void> simpanAturanEkspedisi(List<AturanEkspedisi> daftar) async {
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(aturanEkspedisi: tulisAturan(daftar), updatedAt: DateTime.now().millisecondsSinceEpoch));
  }

  /// Akurasi data kemasan dari resi: rata-rata selisih % berat ditagih resi terhadap hitungan aplikasi.
  /// Hanya surat jalan berusulan otomatis yang semua barangnya satu kemasan.
  Map<String, ({int n, double selisihPersen})> akurasiKemasan() {
    final kumpul = <String, List<double>>{};
    for (final s in db.store.suratJalans.values) {
      final resi = s.beratResi ?? 0;
      if (resi <= 0 || (s.kemasanKirim ?? '').isNotEmpty) continue;
      final koli = kardusPesanan(s.invoiceId, qtyPerBaris: s.rincian);
      final ids = koli.map((k) => k.produk.kemasanId ?? '').toSet();
      if (ids.length != 1 || ids.first.isEmpty) continue;
      final kita = tagihTotal(koliDariBarang(koli), aturanUntukEkspedisi(s.ekspedisi));
      if (kita <= 0) continue;
      kumpul.putIfAbsent(ids.first, () => []).add((resi - kita) / kita * 100);
    }
    return {for (final e in kumpul.entries) e.key: (n: e.value.length, selisihPersen: e.value.reduce((a, b) => a + b) / e.value.length)};
  }

  /// Terapkan hasil impor Excel kemasan: simpan kemasan, pasang ke SKU, isi berat per pcs. Mengembalikan jumlah SKU diubah.
  Future<int> terapkanImporKemasan(HasilImporKemasan h) async {
    await simpanKemasan(h.kemasan);
    var n = 0;
    for (final e in h.sku.entries) {
      final p = db.store.products[e.key];
      if (p == null) continue;
      final k = h.kemasan.where((x) => x.id == e.value.kemasanId).firstOrNull;
      final v = e.value;
      await saveProduct(
          p.copyWith(
            kemasanId: v.kemasanId,
            uomDusToPcs: k?.isiDus,
            beratPerPcs: v.gram > 0 ? v.gram : null,
            diameterAtas: v.dAtas > 0 ? v.dAtas : null,
            diameterBawah: v.dBawah > 0 ? v.dBawah : null,
            tinggiCup: v.tinggi > 0 ? v.tinggi : null,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
          isNew: false);
      n++;
    }
    return n;
  }

  Kemasan? _kemasanBarang(ProductEntity p) {
    final id = p.kemasanId ?? '';
    return id.isEmpty ? null : kemasan().where((x) => x.id == id).firstOrNull;
  }

  /// Berat kirim barang ini dari timbangan dus penuh (bukan hitungan gramatur).
  bool beratDitimbang(ProductEntity p) => (_kemasanBarang(p)?.penuh ?? 0) > 0;

  /// Kode barang yang berat kirimnya dari timbangan (untuk tanda per koli).
  Set<String> kodeDitimbang() => {for (final p in db.store.products.values) if (beratDitimbang(p)) p.kodeBarang};

  /// Kemasan terpakai yang belum ditimbang (label barangnya masih perkiraan).
  List<Kemasan> kemasanBelumDitimbang() {
    final dipakai = {for (final p in db.store.products.values) if (!p.isArchived) p.kemasanId ?? ''};
    return kemasan().where((k) => k.penuh <= 0 && dipakai.contains(k.id)).toList();
  }

  /// Barang di pesanan yang berat kirimnya masih perkiraan (kemasan belum ditimbang).
  List<ProductEntity> beratPerkiraan(String invoiceId) => {
        for (final i in db.store.invoiceItems.values.where((i) => i.invoiceId == invoiceId))
          if (db.store.products[i.kodeBarang] case final p? when !beratDitimbang(p)) p.kodeBarang: p,
      }.values.toList();

  /// Barang dengan data kardus efektif untuk pengiriman: dari kemasan bila terpasang.
  /// Dus penuh = berat timbang bila ada; berat per pcs untuk dus sisa & pack = (penuh - kosong) / isi, jadi ikut timbangan.
  /// Tanpa timbangan: kosong + isi x gramatur.
  ProductEntity produkKirim(ProductEntity p) {
    final k = _kemasanBarang(p);
    if (k == null) return p;
    final dariTimbang = k.penuh > k.kosong && k.kosong > 0 ? (k.penuh - k.kosong) / k.isiDus : 0.0;
    final g = dariTimbang > 0 ? dariTimbang : p.beratPerPcs / 1000;
    return p.copyWith(
      beratPerPcs: g * 1000,
      uomDusToPcs: k.isiDus,
      dusPanjang: k.p,
      dusLebar: k.l,
      dusTinggi: k.t,
      dusBerat: k.penuh > 0 ? k.penuh : (g > 0 ? k.kosong + k.isiDus * g : 0),
      packIsi: k.isiPack,
      packPanjang: k.pp,
      packLebar: k.pl,
      packTinggi: k.pt,
      packBerat: g > 0 && k.isiPack > 0 ? k.kosongPack + k.isiPack * g : 0,
    );
  }

  Future<void> simpanMesin(List<Mesin> daftar) async {
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(daftarMesin: Mesin.tulis(daftar), updatedAt: DateTime.now().millisecondsSinceEpoch));
  }

  double jamTask(ProductionTaskEntity task, JadwalAturan a, [Mesin? m]) {
    final sisa = task.qtyTarget - task.qtyJadi;
    // Warna dicetak per jalan: 2 warna di mesin 1 warna = 2 kali; di mesin 2 warna = sekali.
    final warna = jumlahWarnaTugas(task);
    final jalan = m == null ? warna : m.jalan(warna);
    final bowl = JadwalProduksi.isBowl(task.namaBarang);
    final kecepatan = m == null
        ? JadwalProduksi.kecepatan(task.namaBarang, a)
        : (bowl ? math.max(1, (a.pcsPerJamBowl * m.pcsPerJam / math.max(1, a.pcsPerJamCup)).round()) : m.pcsPerJam);
    final jam = JadwalProduksi.jamTask(sisa * jalan, task.logoBaru, kecepatan, a);
    // Sebagian sudah dicetak, atau digabung setelah tugas berdesain sama yang belum selesai: screen sudah terpasang.
    final pemimpin = task.ikutTugas == null ? null : db.store.productionTasks[task.ikutTugas!];
    final tanpaScreen = task.qtyJadi > 0 || (pemimpin != null && pemimpin.status.toLowerCase() != 'selesai');
    return tanpaScreen ? jam - (task.logoBaru ? a.jamScreenBaru : a.jamScreenAda) : jam;
  }

  /// Kecepatan cetak nyata dari tugas selesai yang tercatat jam Mulai & Selesai (10 terakhir per jenis):
  /// (qty jadi × warna) ÷ (jam kerja di antara keduanya − waktu screen). Median, supaya satu tugas aneh tidak merusak.
  ({int? cup, int nCup, int? bowl, int nBowl}) kecepatanAktual(JadwalAturan a) {
    final cup = <(int, double)>[], bowl = <(int, double)>[];
    for (final t in db.store.productionTasks.values) {
      if (t.status.toLowerCase() != 'selesai' || t.mulaiTimestamp == null || t.selesaiTimestamp == null) continue;
      final jam = JadwalProduksi.jamKerjaAntara(DateTime.fromMillisecondsSinceEpoch(t.mulaiTimestamp!),
              DateTime.fromMillisecondsSinceEpoch(t.selesaiTimestamp!), a) -
          (t.logoBaru ? a.jamScreenBaru : a.jamScreenAda);
      // Yang benar-benar dicetak: jadi + reject + lebih.
      final qty = ((t.qtyJadi > 0 ? t.qtyJadi : t.qtyTarget) + t.qtyReject + t.qtyLebih) * jumlahWarnaTugas(t);
      if (jam < 0.25 || qty <= 0) continue;
      (JadwalProduksi.isBowl(t.namaBarang) ? bowl : cup).add((t.selesaiTimestamp!, qty / jam));
    }
    int? median(List<(int, double)> l) {
      if (l.isEmpty) return null;
      final v = (l..sort((x, y) => y.$1.compareTo(x.$1))).take(10).map((x) => x.$2).toList()..sort();
      return v[v.length ~/ 2].round();
    }

    return (cup: median(cup), nCup: math.min(cup.length, 10), bowl: median(bowl), nBowl: math.min(bowl.length, 10));
  }

  /// Deadline lengkap: tanggal + jam dibutuhkan (bawaan 17:00).
  static DateTime? deadlineWaktu(ProductionTaskEntity t) {
    final d = tanggalLokal(t.deadlineTanggal);
    if (d == null) return null;
    final p = t.deadlineJam.split(':');
    final h = int.tryParse(p.first.trim()) ?? 17, m = p.length > 1 ? int.tryParse(p[1].trim()) ?? 0 : 0;
    return DateTime(d.year, d.month, d.day, h, m);
  }

  /// Batas selesai produksi: deadline customer dikurangi hari kirim ekspedisi (hari kerja). Odoo: security lead time.
  DateTime? batasProduksi(ProductionTaskEntity t, JadwalAturan a) {
    final dl = deadlineWaktu(t);
    return dl == null || a.hariKirim <= 0 ? dl : JadwalProduksi.mundurHariKerja(dl, a.hariKirim, a);
  }

  static DateTime? slotKunciWaktu(ProductionTaskEntity t) => (t.slotKunci ?? '').isEmpty ? null : DateTime.tryParse(t.slotKunci!.replaceFirst(' ', 'T'));

  /// Sisa waktu longgar (jam kerja): jam kerja sampai deadline dikurangi jam tugas. Kecil = harus mulai duluan.
  /// Deadline sudah lewat: paling depan, yang paling lama lewat dulu. Tanpa deadline: paling belakang.
  double sisaLonggar(ProductionTaskEntity t, JadwalAturan a, DateTime sekarang) {
    final dl = batasProduksi(t, a);
    if (dl == null) return double.infinity;
    if (!dl.isAfter(sekarang)) return -1e9 + dl.millisecondsSinceEpoch / 3.6e6;
    return JadwalProduksi.jamKerjaAntara(sekarang, dl, a) - jamTask(t, a);
  }

  /// Urutan antrean (Fase 12): sedang dikerjakan tidak disela, urgent manual di depan, sisanya sisa waktu
  /// longgar terkecil dulu (jam mulai paling lambat, sama dengan dasar label Telat/Urgent/Segera).
  /// Tanpa [a] (pemanggil lama): deadline paling awal.
  List<ProductionTaskEntity> urutkanAntrean(List<ProductionTaskEntity> tasks, [JadwalAturan? a, DateTime? sekarang]) {
    final list = tasks
        .where((t) => t.status.toLowerCase() != 'selesai' && t.status != 'Terkendala')
        .toList();
    final jauh = DateTime(9999);
    final now = sekarang ?? DateTime.now();
    final longgar = a == null ? const <String, double>{} : {for (final t in list) t.id: sisaLonggar(t, a, now)};
    list.sort((a, b) {
      final pA = a.status.toLowerCase() == 'proses' ? 1 : 0;
      final pB = b.status.toLowerCase() == 'proses' ? 1 : 0;
      if (pA != pB) return pB.compareTo(pA);
      // Tugas tentatif & cek kapasitas tidak pernah mendorong tugas pasti.
      final tA = a.id.startsWith('CEK-') ? 2 : (a.id.startsWith('TENTATIF-') ? 1 : 0);
      final tB = b.id.startsWith('CEK-') ? 2 : (b.id.startsWith('TENTATIF-') ? 1 : 0);
      if (tA != tB) return tA.compareTo(tB);
      // Urgent manual selalu di depan.
      final uA = a.urgency == 'Urgent' ? 1 : 0;
      final uB = b.urgency == 'Urgent' ? 1 : 0;
      if (uA != uB) return uB.compareTo(uA);
      if (longgar.isNotEmpty) {
        final cmpL = longgar[a.id]!.compareTo(longgar[b.id]!);
        if (cmpL != 0) return cmpL;
      }
      final cmpD = (deadlineWaktu(a) ?? jauh).compareTo(deadlineWaktu(b) ?? jauh);
      if (cmpD != 0) return cmpD;
      final cmpIdx = a.orderIndex.compareTo(b.orderIndex);
      if (cmpIdx != 0) return cmpIdx;
      return a.createdAt.compareTo(b.createdAt);
    });
    // Tugas yang digabung ditaruh tepat setelah pemimpinnya (desain sama, satu kali pasang screen).
    final ikut = list.where((t) => t.ikutTugas != null && list.any((x) => x.id == t.ikutTugas)).toList();
    if (ikut.isEmpty) return list;
    final urut = list.where((t) => !ikut.contains(t)).toList();
    for (final t in ikut) {
      final i = urut.indexWhere((x) => x.id == t.ikutTugas);
      if (i < 0) {
        urut.add(t);
        continue;
      }
      var j = i + 1;
      while (j < urut.length && urut[j].ikutTugas == t.ikutTugas) {
        j++;
      }
      urut.insert(j, t);
    }
    return urut;
  }

  HasilJadwal susunJadwal(
    List<ProductionTaskEntity> tasks,
    CompanyProfileEntity? profil, [
    LocalDate? dari,
  ]) {
    final start = dari ?? LocalDate.now();
    final a = aturanJadwal(profil);
    final jamMulai = a.jamMulai.floor(), menitMulai = ((a.jamMulai - jamMulai) * 60).round();
    final urut = urutkanAntrean(tasks, a, dari == null ? DateTime.now() : DateTime(start.year, start.month, start.day, jamMulai, menitMulai));
    // Cup kurang: mulai sejak perkiraan datang PO; tanpa PO ditaruh paling belakang (audit S2).
    final tunggu = tugasMenungguBarang(urut, a);
    bool tanpaPo(ProductionTaskEntity t) => tunggu.containsKey(t.id) && tunggu[t.id] == null;
    final antrean = [...urut.where((t) => !tanpaPo(t)), ...urut.where(tanpaPo)];
    final mesin = mesinAktif(profil);
    if (mesin.length > 1) return _susunMultiMesin(antrean, mesin, a, start, dari, tunggu);
    final satu = mesin.firstOrNull;
    final jamMap = {for (final t in antrean) t.id: jamTask(t, a, satu)};
    // Jadwal hari ini mulai dari jam sekarang (jam yang sudah lewat tidak bisa dipakai).
    final mulaiOffset = dari == null ? JadwalProduksi.offsetDari(DateTime.now(), a) : 0.0;
    final h = JadwalProduksi.susun(
      antrean
          .map((t) => JadwalItem(
                id: t.id,
                jam: jamMap[t.id]!,
                deadline: tanggalLokal(t.deadlineTanggal),
                deadlineWaktu: batasProduksi(t, a),
                kunci: t.status.toLowerCase() == 'proses' ? null : slotKunciWaktu(t),
                mulaiPaling: tunggu[t.id],
              ))
          .toList(),
      start,
      a,
      mulaiOffset: mulaiOffset,
    );
    return HasilJadwal(
      antrean
          .map((t) => JadwalTask(t, jamMap[t.id]!, h.untuk(t.id)!))
          .toList(),
      h.beban,
      a,
    );
  }

  /// Lebih dari satu mesin (Odoo: work center): tiap tugas, menurut urutan prioritas, masuk ke mesin yang paling
  /// cepat menyelesaikannya (beban mesin + lama tugas di mesin itu). Tugas yang sudah dimulai tetap di mesinnya.
  HasilJadwal _susunMultiMesin(List<ProductionTaskEntity> antrean, List<Mesin> mesin, JadwalAturan a, LocalDate start, LocalDate? dari, [Map<String, DateTime?> tunggu = const {}]) {
    final beban = {for (final m in mesin) m.id: 0.0};
    final perMesin = {for (final m in mesin) m.id: <ProductionTaskEntity>[]};
    final pakai = <String, Mesin>{};
    for (final t in antrean) {
      final ikutMesin = t.ikutTugas == null ? null : pakai[t.ikutTugas];
      final kunci = ikutMesin != null ? [ikutMesin] : mesin.where((m) => m.id == t.mesin).toList();
      final pilihan = kunci.isNotEmpty ? kunci : mesin;
      final m = pilihan.reduce((x, y) => beban[x.id]! + jamTask(t, a, x) <= beban[y.id]! + jamTask(t, a, y) ? x : y);
      beban[m.id] = beban[m.id]! + jamTask(t, a, m);
      perMesin[m.id]!.add(t);
      pakai[t.id] = m;
    }
    final mulaiOffset = dari == null ? JadwalProduksi.offsetDari(DateTime.now(), a) : 0.0;
    final hasil = <String, JadwalTask>{};
    final total = <LocalDate, double>{};
    for (final m in mesin) {
      final list = perMesin[m.id]!;
      if (list.isEmpty) continue;
      final h = JadwalProduksi.susun(
        [
          for (final t in list)
            JadwalItem(
              id: t.id,
              jam: jamTask(t, a, m),
              deadline: tanggalLokal(t.deadlineTanggal),
              deadlineWaktu: batasProduksi(t, a),
              kunci: t.status.toLowerCase() == 'proses' ? null : slotKunciWaktu(t),
              mulaiPaling: tunggu[t.id],
            ),
        ],
        start,
        a,
        mulaiOffset: mulaiOffset,
      );
      for (final t in list) {
        hasil[t.id] = JadwalTask(t, jamTask(t, a, m), h.untuk(t.id)!, mesin: m.nama);
      }
      h.beban.forEach((d, v) => total[d] = (total[d] ?? 0) + v);
    }
    return HasilJadwal([for (final t in antrean) hasil[t.id]!], total, a, jumlahMesin: mesin.length);
  }

  List<Berhenti> riwayatBerhenti() => [
        for (final b in (db.store.companyProfile?.riwayatBerhenti ?? '').split('\n'))
          if (b.split('|') case [final m, final s, final id, final al] when int.tryParse(m) != null && int.tryParse(s) != null)
            Berhenti(int.parse(m), int.parse(s), id, al),
      ];

  /// Catat mesin berhenti (dari tombol Mesin berhenti → Jalan lagi). Riwayat > 120 hari dibuang.
  /// shortcut: disimpan di profil usaha; dua HP yang mencatat di detik yang sama bisa saling menimpa. Pindah ke koleksi sendiri bila sering.
  Future<void> catatBerhenti(String mesin, DateTime mulai, DateTime selesai, String alasan) async {
    if (!selesai.isAfter(mulai)) return;
    final batas = DateTime.now().subtract(const Duration(days: 120)).millisecondsSinceEpoch;
    final semua = [
      ...riwayatBerhenti().where((b) => b.mulai >= batas),
      Berhenti(mulai.millisecondsSinceEpoch, selesai.millisecondsSinceEpoch, mesin, alasan),
    ];
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(riwayatBerhenti: semua.map((b) => b.teks).join('\n'), updatedAt: DateTime.now().millisecondsSinceEpoch));
  }

  /// OEE per mesin (Odoo: work center efficiency). Ketersediaan = jalan ÷ (jalan + berhenti); kinerja = waktu ideal
  /// (pcs × jalan warna ÷ kecepatan) ÷ waktu jalan; kualitas = lolos QC ÷ total cetak. Waktu jalan dari Mulai–Selesai
  /// dikurangi screen dan berhenti yang terjadi di dalamnya; semua dihitung dalam jam kerja.
  List<OeeMesin> oee(DateTime dari, DateTime sampai) {
    final a = aturanJadwal(db.store.companyProfile);
    final mesin = mesinAktif();
    final daftar = mesin.isEmpty ? [const Mesin('', 'Mesin')] : mesin;
    final awal = DateTime(dari.year, dari.month, dari.day).millisecondsSinceEpoch;
    final akhir = DateTime(sampai.year, sampai.month, sampai.day + 1).millisecondsSinceEpoch;
    final semuaBerhenti = riwayatBerhenti().where((b) => b.mulai >= awal && b.mulai < akhir).toList();
    double jam(int x, int y) => y <= x ? 0 : JadwalProduksi.jamKerjaAntara(DateTime.fromMillisecondsSinceEpoch(x), DateTime.fromMillisecondsSinceEpoch(y), a);
    final hasil = <OeeMesin>[];
    for (final m in daftar) {
      final milikMesin = mesin.length <= 1;
      final tugas = db.store.productionTasks.values.where((t) =>
          t.status.toLowerCase() == 'selesai' &&
          t.mulaiTimestamp != null &&
          t.selesaiTimestamp != null &&
          t.selesaiTimestamp! >= awal &&
          t.selesaiTimestamp! < akhir &&
          (milikMesin || t.mesin == m.id));
      final berhenti = semuaBerhenti.where((b) => milikMesin || b.mesin == m.id).toList();
      final turun = berhenti.fold(0.0, (s, b) => s + jam(b.mulai, b.selesai));
      final alasan = <String, double>{};
      for (final b in berhenti) {
        alasan[b.alasan] = (alasan[b.alasan] ?? 0) + jam(b.mulai, b.selesai);
      }
      var waktuTugas = 0.0, turunDalam = 0.0, ideal = 0.0;
      var cetak = 0, bagus = 0;
      for (final t in tugas) {
        final w = jam(t.mulaiTimestamp!, t.selesaiTimestamp!) - (t.logoBaru ? a.jamScreenBaru : a.jamScreenAda);
        waktuTugas += math.max(0, w);
        for (final b in berhenti) {
          turunDalam += jam(math.max(b.mulai, t.mulaiTimestamp!), math.min(b.selesai, t.selesaiTimestamp!));
        }
        final p = t.qtyTarget + t.qtyLebih + t.qtyReject;
        cetak += p;
        bagus += t.qtyTarget + t.qtyLebih;
        final warna = jumlahWarnaTugas(t);
        final kecepatan = m.id.isEmpty ? JadwalProduksi.kecepatan(t.namaBarang, a) : m.pcsPerJam;
        ideal += p * (m.id.isEmpty ? warna : m.jalan(warna)) / math.max(1, kecepatan);
      }
      final jalan = math.max(0.0, waktuTugas - turunDalam);
      final rencana = jalan + turun;
      hasil.add(OeeMesin(
        m.nama,
        rencana > 0 ? jalan / rencana : null,
        jalan > 0 ? math.min(1.0, ideal / jalan) : null,
        cetak > 0 ? bagus / cetak : null,
        turun,
        alasan,
      ));
    }
    return hasil;
  }

  Future<CekJadwal> cekJadwalPesanan(
    List<(String, int)> barang,
    String? customerId,
    String? deadline, {
    String urgency = 'Sedang',
    LocalDate? dari,
  }) async {
    final start = dari ?? LocalDate.now();
    final profil = db.store.companyProfile;
    final ada = [...db.store.productionTasks.values, ...tugasTentatif()];
    final logoBaru = await logoBaruBawaan(customerId);
    final baru = <ProductionTaskEntity>[];
    final valid = barang.where((b) => b.$2 > 0).toList();
    for (int i = 0; i < valid.length; i++) {
      baru.add(ProductionTaskEntity(
        id: 'CEK-$i',
        nomorTask: '',
        kodeBarang: '',
        namaBarang: valid[i].$1,
        qtyTarget: valid[i].$2,
        deadlineTanggal: deadline ?? '',
        urgency: urgency,
        logoBaru: logoBaru,
        createdAt: 0x1fffffffffffff,
      ));
    }
    final sebelum = susunJadwal(ada, profil, start);
    final sesudah = susunJadwal([...ada, ...baru], profil, start);
    final milikBaru =
        sesudah.tugas.where((t) => t.task.id.startsWith('CEK-')).toList();
    final batas = tanggalLokal(deadline ?? '');
    LocalDate? selesai;
    if (!milikBaru.any((t) => t.rencana.selesai == null)) {
      for (final t in milikBaru) {
        if (t.rencana.selesai != null &&
            (selesai == null || t.rencana.selesai!.compareTo(selesai) > 0)) {
          selesai = t.rencana.selesai;
        }
      }
    }
    double jamKurang = 0.0;
    if (batas != null) {
      for (final t in milikBaru) {
        for (final entry in t.rencana.perHari.entries) {
          if (entry.key > batas) jamKurang += entry.value;
        }
        if (t.rencana.selesai == null) {
          final terjadwal =
              t.rencana.perHari.values.fold<double>(0.0, (a, b) => a + b);
          jamKurang += t.jam - terjadwal;
        }
      }
    }
    return CekJadwal(
      selesai: selesai,
      telat: milikBaru.any((t) => t.rencana.telat),
      jamKurang: jamKurang,
      jamPesanan: milikBaru.fold<double>(0.0, (s, t) => s + t.jam),
      terdampak: _jadiTelat(sebelum, sesudah),
    );
  }

  Future<List<ProductionTaskEntity>> dampakUrgent(
    String taskId, [
    LocalDate? dari,
  ]) async {
    final start = dari ?? LocalDate.now();
    final profil = db.store.companyProfile;
    final ada = db.store.productionTasks.values.toList();
    final diubah = ada
        .map((t) => t.id == taskId ? t.copyWith(urgency: 'Urgent') : t)
        .toList();
    return _jadiTelat(
      susunJadwal(ada, profil, start),
      susunJadwal(diubah, profil, start),
    ).where((t) => t.id != taskId).toList();
  }

  /// Tugas lain yang jadwal selesainya mundur bila [taskId] dijadikan urgent (slot dikunci tidak ikut bergeser).
  Future<List<ProductionTaskEntity>> digeserUrgent(String taskId, [LocalDate? dari]) async {
    final start = dari ?? LocalDate.now();
    final profil = db.store.companyProfile;
    final ada = db.store.productionTasks.values.toList();
    final sebelum = susunJadwal(ada, profil, start);
    final sesudah = susunJadwal([for (final t in ada) t.id == taskId ? t.copyWith(urgency: 'Urgent') : t], profil, start);
    return sesudah.tugas.where((t) {
      final lama = sebelum.untuk(t.task.id)?.rencana.selesaiPada;
      final baru = t.rencana.selesaiPada;
      return t.task.id != taskId && !t.task.id.startsWith('CEK-') && lama != null && baru != null && baru.isAfter(lama);
    }).map((t) => t.task).toList();
  }

  /// Kunci desain tugas: customer + file desain (atau warna sablon bila tanpa file). null = tidak bisa digabung.
  String? _kunciDesain(ProductionTaskEntity t) {
    final ref = db.taskInvoiceRefs.where((r) => r.taskId == t.id).firstOrNull;
    final inv = ref == null ? null : db.store.invoices[ref.invoiceId];
    final customer = inv?.customerId ?? t.customerId;
    if (customer == null || customer.isEmpty) return null;
    final desain = (t.desainPath ?? inv?.desainPath ?? '').trim();
    if (desain.isNotEmpty) return '$customer|$desain';
    final it = inv == null ? null : db.store.invoiceItems.values.where((i) => i.invoiceId == inv.id && i.kodeBarang == t.kodeBarang).firstOrNull;
    final warna = '${it?.warnaSablon ?? ''}/${it?.warnaSablon2 ?? ''}'.trim().toLowerCase();
    return warna == '/' ? '$customer|?' : '$customer|$warna';
  }

  /// Sama pasti (kunci sama) atau mungkin sama (customer sama, salah satu desainnya tidak tercatat → tanya operator).
  ({bool cocok, bool pasti}) _desainCocok(String a, String b) {
    if (a == b && !a.endsWith('|?')) return (cocok: true, pasti: true);
    final sama = a.split('|').first == b.split('|').first && (a.endsWith('|?') || b.endsWith('|?'));
    return (cocok: sama, pasti: false);
  }

  /// Saran gabung screen: tugas berdesain sama yang bisa dikerjakan tepat setelah tugas lain tanpa pasang screen
  /// ulang, dan tanpa membuat pesanan lain telat. Tidak menyentuh Urgent manual, slot dikunci, atau yang sedang jalan.
  List<({ProductionTaskEntity pemimpin, ProductionTaskEntity ikut, double hematJam, bool pasti})> saranGabung([LocalDate? dari]) {
    final profil = db.store.companyProfile;
    final a = aturanJadwal(profil);
    final aktif = getActiveProductionTasks();
    final antre = urutkanAntrean(aktif, a);
    final start = dari ?? LocalDate.now();
    final sekarang = susunJadwal(aktif, profil, start);
    final hasil = <({ProductionTaskEntity pemimpin, ProductionTaskEntity ikut, double hematJam, bool pasti})>[];
    final dipakai = <String>{};
    for (var j = 0; j < antre.length; j++) {
      final b = antre[j];
      if (b.ikutTugas != null || b.status.toLowerCase() == 'proses' || b.urgency == 'Urgent' || (b.slotKunci ?? '').isNotEmpty || b.qtyJadi > 0) continue;
      final kb = _kunciDesain(b);
      if (kb == null) continue;
      // Pemimpin = tugas yang lebih dulu di antrean; yang belakangan ditarik maju tepat setelahnya.
      for (var i = 0; i < j; i++) {
        final p = antre[i];
        final kp = _kunciDesain(p);
        if (dipakai.contains(p.id) || p.ikutTugas == b.id || kp == null) continue;
        final c = _desainCocok(kp, kb);
        if (!c.cocok) continue;
        final coba = [for (final t in aktif) t.id == b.id ? t.copyWith(ikutTugas: p.id) : t];
        // Simulasi: jamTask membaca pemimpin dari store, jadi b dipasang sementara lalu dikembalikan.
        db.store.productionTasks[b.id] = b.copyWith(ikutTugas: p.id);
        final sesudah = susunJadwal(coba, profil, start);
        db.store.productionTasks[b.id] = b;
        if (_jadiTelat(sekarang, sesudah).isNotEmpty) continue;
        hasil.add((pemimpin: p, ikut: b, hematJam: b.logoBaru ? a.jamScreenBaru : a.jamScreenAda, pasti: c.pasti));
        dipakai.add(b.id);
        break;
      }
    }
    return hasil;
  }

  /// Gabung (pemimpin != null) atau pisahkan tugas.
  Future<void> gabungTugas(String taskId, String? pemimpin) async {
    final t = db.store.productionTasks[taskId];
    if (t == null) return;
    db.store.productionTasks[taskId] = t.copyWith(ikutTugas: pemimpin);
  }

  /// Kardus untuk pesanan (atau qty kiriman sebagian [qtyPerBaris]): koli per barang, termasuk tutup yang dibundel.
  /// Barang yang ukuran kardusnya belum diisi tetap dihitung kolinya, berat/volumenya 0 (ditandai di layar).
  List<KoliBarang> kardusPesanan(String invoiceId, {Map<String, int>? qtyPerBaris, int pembagi = 6000}) {
    final perKode = <String, int>{};
    for (final it in db.store.invoiceItems.values.where((i) => i.invoiceId == invoiceId)) {
      final q = qtyPerBaris == null ? it.qty : (qtyPerBaris[it.id] ?? 0);
      if (q <= 0) continue;
      perKode[it.kodeBarang] = (perKode[it.kodeBarang] ?? 0) + q;
      final lid = it.pairedKodeBarang;
      if (lid != null && it.qtyTutup > 0 && it.qty > 0) {
        perKode[lid] = (perKode[lid] ?? 0) + (it.qtyTutup * q / it.qty).round();
      }
    }
    return [
      for (final e in perKode.entries)
        if (db.store.products[e.key] case final p?) susunKoli(produkKirim(p), e.value, pembagi),
    ];
  }

  /// Ekspedisi untuk satu surat jalan (Odoo: carrier & tracking ref di delivery order).
  Future<void> simpanEkspedisiSj(String sjId,
      {required String ekspedisi, String layanan = '', double ongkir = 0, String resi = '', int? estimasiHari, String? biteshipOrderId, double? beratResi}) async {
    final s = db.store.suratJalans[sjId];
    if (s == null) return;
    db.store.suratJalans[sjId] = s.copyWith(
        ekspedisi: ekspedisi.trim(),
        layananEkspedisi: layanan.trim(),
        ongkir: ongkir,
        noResi: resi.trim(),
        estimasiHari: estimasiHari,
        biteshipOrderId: biteshipOrderId,
        beratResi: beratResi);
  }

  /// Kinerja tiap ekspedisi + layanan dari surat jalan yang sudah diterima (Odoo: vendor rating):
  /// jumlah kiriman, rata-rata hari sampai, dan % tepat waktu dibanding janji estimasi saat dipilih.
  Map<String, KinerjaKurir> kinerjaEkspedisi() {
    final kelompok = <String, List<(int, int?)>>{};
    for (final s in db.store.suratJalans.values) {
      // Mulai = saat SJ dibuat (atau tanggal SJ untuk data lama tanpa createdAt).
      final mulai = s.createdAt > 0 ? s.createdAt : DateTime.tryParse(normalTanggal(s.tanggal))?.millisecondsSinceEpoch;
      if ((s.ekspedisi ?? '').isEmpty || s.diterimaTanggal == null || mulai == null) continue;
      final hari = math.max(1, ((s.diterimaTanggal! - mulai) / 86400000).ceil());
      kelompok.putIfAbsent(kunciKurir(s.ekspedisi!, s.layananEkspedisi ?? ''), () => []).add((hari, s.estimasiHari));
    }
    double? tepat(List<(int, int?)> l) {
      final ada = l.where((x) => x.$2 != null).toList();
      return ada.isEmpty ? null : ada.where((x) => x.$1 <= x.$2!).length / ada.length;
    }

    return {
      for (final e in kelompok.entries)
        e.key: (kirim: e.value.length, rataHari: e.value.fold(0, (a, x) => a + x.$1) / e.value.length, tepatWaktu: tepat(e.value)),
    };
  }

  /// Bayar ongkir surat jalan lewat catatOngkirPesanan (biaya pesanan + kas keluar, jurnal 6100); id tetap per SJ supaya tidak dobel.
  /// rekening null = ongkir ditanggung customer (tidak ada kas keluar).
  /// [tagihCustomer]: ongkir kita bayar lalu ditagihkan ke customer (mis. luar pulau) sebagai piutang `PTG-ONGKIR-<sj>`;
  /// jurnalnya Piutang lain / Ongkir Pengiriman, jadi biaya ongkir pesanan impas. Umumnya ongkir gratis (tanpa tagihan).
  Future<void> bayarOngkirSj(String sjId, String? rekening, {bool tagihCustomer = false}) async {
    final s = db.store.suratJalans[sjId];
    if (s == null || (s.kasOngkirId ?? '').isNotEmpty || (s.ongkir ?? 0) <= 0) return;
    if (rekening == null) {
      db.store.suratJalans[sjId] = s.copyWith(kasOngkirId: 'CUSTOMER');
      return;
    }
    final id = 'ONGKIR-$sjId';
    final ket = 'Ongkir ${s.nomorSuratJalan} · ${[s.ekspedisi, s.layananEkspedisi, s.noResi].whereType<String>().where((x) => x.isNotEmpty).join(' ')}';
    await catatOngkirPesanan(s.invoiceId, s.ongkir!, rekening, id: id, keterangan: ket);
    if (tagihCustomer) {
      final inv = db.store.invoices[s.invoiceId];
      final c = inv == null ? null : db.store.customers[inv.customerId];
      await saveHutangPiutang(HutangPiutangEntity(
        id: 'PTG-ONGKIR-$sjId',
        tipe: 'PIUTANG',
        pihak: c?.namaBisnis ?? c?.namaCustomer ?? 'Customer',
        keterangan: '$ket (${inv?.nomorInvoice ?? s.invoiceId})',
        nominal: s.ongkir!,
        tanggal: Formatters.getCurrentDateStr(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));
    }
    db.store.suratJalans[sjId] = s.copyWith(kasOngkirId: id);
  }

  /// Ongkir dibayar penerima ke ekspedisi saat barang tiba (bayar di tujuan): tanpa kas keluar, tanpa tagihan.
  /// Bisa diatur sebelum ongkir diketahui; dibatalkan selama ongkir belum dibayar dari kas.
  Future<void> ongkirDibayarPenerima(String sjId, bool ya) async {
    final s = db.store.suratJalans[sjId];
    if (s == null) return;
    final k = s.kasOngkirId ?? '';
    if (ya && k.isEmpty) db.store.suratJalans[sjId] = s.copyWith(kasOngkirId: 'CUSTOMER');
    if (!ya && k == 'CUSTOMER') db.store.suratJalans[sjId] = s.copyWith(kasOngkirId: '');
  }

  List<String> provinsiGratis() {
    final l = (db.store.companyProfile?.provinsiGratis ?? '').split('\n').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
    return l.isEmpty ? provinsiGratisBawaan : l;
  }

  Future<void> simpanProvinsiGratis(List<String> daftar) async {
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(provinsiGratis: daftar.join('\n'), updatedAt: DateTime.now().millisecondsSinceEpoch));
  }

  bool provinsiOngkirGratis(String provinsi) => provinsiGratis().any((g) => provinsiSama(g, provinsi));

  /// Provinsi tujuan pesanan dari baris wilayah alamat kirim; null bila wilayah belum dipilih.
  String? provinsiTujuan(String invoiceId) {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) return null;
    final c = db.store.customers[inv.customerId];
    return provinsiDari(inv.alamatTujuan(c) ?? c?.alamat);
  }

  /// Aturan ongkir (Odoo: delivery price rule): tujuan di luar provinsi gratis otomatis "dibayar penerima saat tiba".
  void _ongkirOtomatis(String sjId) {
    final s = db.store.suratJalans[sjId];
    if (s == null || (s.kasOngkirId ?? '').isNotEmpty || diambilSendiri(s)) return;
    final p = provinsiTujuan(s.invoiceId);
    if (p != null && !provinsiOngkirGratis(p)) db.store.suratJalans[sjId] = s.copyWith(kasOngkirId: 'CUSTOMER');
  }

  /// Laporan biaya kirim: ongkir dibayar (kas), ditagihkan ke customer, penjualan terkirim; per bulan/ekspedisi/provinsi/customer.
  LaporanOngkir laporanBiayaKirim(String dari, String sampai) {
    bool dalam(String t) {
      final x = normalTanggal(t);
      return x.compareTo(dari) >= 0 && x.compareTo(sampai) <= 0;
    }

    final grup = {for (final g in ['bulan', 'eksp', 'prov', 'cust']) g: <String, List<double>>{}};
    final invPerNomor = {for (final i in db.store.invoices.values) i.nomorInvoice: i};
    String eksp(SuratJalanEntity? s) => (s?.ekspedisi ?? '').trim().isEmpty ? 'Kurir sendiri / lainnya' : s!.ekspedisi!.trim();
    void catat(String tgl, InvoiceEntity? inv, SuratJalanEntity? sj, int i, double v) {
      final c = inv == null ? null : db.store.customers[inv.customerId];
      final t = normalTanggal(tgl);
      for (final (g, k) in [
        ('bulan', t.length >= 7 ? t.substring(0, 7) : t),
        ('eksp', eksp(sj)),
        ('prov', inv == null ? 'Belum diisi' : provinsiTujuan(inv.id) ?? 'Belum diisi'),
        ('cust', c?.namaBisnis ?? c?.namaCustomer ?? '-'),
      ]) {
        grup[g]!.putIfAbsent(k, () => [0, 0, 0, 0])[i] += v;
      }
    }

    var ongkir = 0.0, ditagih = 0.0, penjualan = 0.0;
    var kirim = 0, penerima = 0;
    for (final s in db.store.suratJalans.values) {
      if (!dalam(s.tanggal)) continue;
      final inv = db.store.invoices[s.invoiceId];
      final nilai = s.nilaiKirim ?? inv?.totalAkhir ?? 0.0;
      kirim++;
      if (s.kasOngkirId == 'CUSTOMER') penerima++;
      penjualan += nilai;
      catat(s.tanggal, inv, s, 0, 1);
      catat(s.tanggal, inv, s, 3, nilai);
    }
    for (final t in db.store.cashflowTransactions.values) {
      if (t.kategori != KATEGORI_ONGKIR_KIRIM || t.tipe != 'KELUAR' || !dalam(t.tanggal)) continue;
      if (const {'Menunggu Persetujuan', 'Ditolak', 'PENDING', 'REJECTED'}.contains(t.statusApproval)) continue;
      final sj = t.id.startsWith('ONGKIR-') ? db.store.suratJalans[t.id.substring('ONGKIR-'.length)] : null;
      final inv = sj == null ? invPerNomor[t.referensiTransaksi] : db.store.invoices[sj.invoiceId];
      ongkir += t.nominal;
      catat(t.tanggal, inv, sj, 1, t.nominal);
    }
    for (final h in db.store.hutangPiutangs.values) {
      if (!h.id.startsWith('PTG-ONGKIR-') || !dalam(h.tanggal)) continue;
      final sj = db.store.suratJalans[h.id.substring('PTG-ONGKIR-'.length)];
      ditagih += h.nominal;
      catat(h.tanggal, sj == null ? null : db.store.invoices[sj.invoiceId], sj, 2, h.nominal);
    }
    List<BarisOngkir> baris(String g, {bool menurutNama = false}) {
      final l = [
        for (final e in grup[g]!.entries) (nama: e.key, kirim: e.value[0].round(), ongkir: e.value[1], ditagih: e.value[2], penjualan: e.value[3]),
      ];
      l.sort(menurutNama ? (a, b) => a.nama.compareTo(b.nama) : (a, b) => (b.ongkir - b.ditagih).compareTo(a.ongkir - a.ditagih));
      return l;
    }

    return (
      ongkir: ongkir,
      ditagih: ditagih,
      penjualan: penjualan,
      kirim: kirim,
      dibayarPenerima: penerima,
      perBulan: baris('bulan', menurutNama: true),
      perEkspedisi: baris('eksp'),
      perProvinsi: baris('prov'),
      perCustomer: baris('cust'),
    );
  }

  /// Barang diambil sendiri oleh customer (pickup): tanpa ongkir dan ekspedisi.
  static bool diambilSendiri(SuratJalanEntity s) => (s.namaKurir ?? '').trim().toLowerCase() == 'diambil sendiri';

  /// Ongkir surat jalan ini ditagihkan ke customer (piutang)?
  bool ongkirDitagih(String sjId) => db.store.hutangPiutangs.containsKey('PTG-ONGKIR-$sjId');

  /// Dus penuh dulu; sisa dikirim per pack bila data pack lengkap dan berat tertagihnya lebih ringan dari 1 dus tambahan.
  KoliBarang susunKoli(ProductEntity p, int qty, [int pembagi = 6000]) {
    final isi = math.max(1, p.uomDusToPcs);
    final penuh = qty ~/ isi, sisa = qty - penuh * isi;
    if (sisa == 0) return KoliBarang(p, qty, penuh, pembagi: pembagi);
    final satuDus = KoliBarang(p, qty, penuh + 1, pembagi: pembagi);
    if (!p.packLengkap) return satuDus;
    final perPack = KoliBarang(p, qty, penuh, pack: (sisa / p.packIsi).ceil(), pembagi: pembagi);
    return perPack.beratTertagih < satuDus.beratTertagih ? perPack : satuDus;
  }

  List<ProductionTaskEntity> _jadiTelat(
    HasilJadwal sebelum,
    HasilJadwal sesudah,
  ) {
    return sesudah.tugas
        .where((t) =>
            !t.task.id.startsWith('CEK-') &&
            t.rencana.telat &&
            sebelum.untuk(t.task.id)?.rencana.telat == false)
        .map((t) => t.task)
        .toList();
  }

  Future<bool> logoBaruBawaan(String? customerId) async {
    if (customerId == null || customerId.trim().isEmpty) return true;
    return _tasksCustomer(customerId)
        .every((t) => t.status.toLowerCase() != 'selesai');
  }

  List<ProductionTaskEntity> _tasksCustomer(String customerId) {
    final invIds = db.store.invoices.values
        .where((i) => i.customerId == customerId)
        .map((i) => i.id)
        .toSet();
    final taskIds = db.taskInvoiceRefs
        .where((r) => invIds.contains(r.invoiceId))
        .map((r) => r.taskId)
        .toSet();
    return db.store.productionTasks.values
        .where((t) => taskIds.contains(t.id) || (t.sumber == 'STOK_CUSTOMER' && t.customerId == customerId))
        .toList();
  }

  Future<void> aturLogoBaru(String taskId, bool logoBaru) async {
    final task = db.store.productionTasks[taskId];
    if (task == null) return;
    db.store.productionTasks[taskId] = task.copyWith(logoBaru: logoBaru);
  }

  /// Libur nasional jadi 0 jam kerja. Tanggal yang sudah diatur admin (lembur/khusus) tidak ditimpa.
  /// Mengembalikan jumlah tanggal yang ditambahkan.
  Future<int> terapkanLiburNasional(List<(LocalDate, String)> libur) async {
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    final khusus = Map<LocalDate, double>.from(JadwalProduksi.bacaJamKhusus(p.jamKerjaKhusus));
    var n = 0;
    for (final (tgl, _) in libur) {
      if (khusus.containsKey(tgl)) continue;
      khusus[tgl] = 0;
      n++;
    }
    if (n > 0) await saveCompanyProfile(p.copyWith(jamKerjaKhusus: JadwalProduksi.tulisJamKhusus(khusus)));
    return n;
  }

  /// Seperti reservasi Odoo: stok cup dibagi dulu ke pesanan yang sudah selesai dicetak tapi belum dikirim
  /// (stok baru keluar saat dikirim), lalu ke tugas aktif sesuai urutan jadwal [antrean].
  /// Hasil: tugas yang tidak kebagian → jumlah pcs yang kurang.
  Map<String, int> kekuranganStokTugas(List<ProductionTaskEntity> antrean) {
    final sisa = <String, int>{};
    int ada(String kode) => sisa[kode] ?? db.store.products[kode]?.stockQty ?? 0;
    for (final t in db.store.productionTasks.values.where((t) => t.status.toLowerCase() == 'selesai')) {
      final inv = db.taskInvoiceRefs.where((r) => r.taskId == t.id).map((r) => db.store.invoices[r.invoiceId]).whereType<InvoiceEntity>().firstOrNull;
      if (inv == null || inv.tanggalKirim != null || inv.statusPesanan.toLowerCase() == 'batal') continue;
      sisa[t.kodeBarang] = ada(t.kodeBarang) - t.qtyTarget;
    }
    final kurang = <String, int>{};
    for (final t in antrean) {
      if (db.store.products[t.kodeBarang] == null) continue;
      final butuh = t.qtyTarget - t.qtyJadi;
      final punya = math.max(0, ada(t.kodeBarang));
      if (punya < butuh) kurang[t.id] = butuh - punya;
      sisa[t.kodeBarang] = punya - math.min(punya, butuh);
    }
    return kurang;
  }

  /// Tugas manual (Stok, Sampel, Stok customer, atau tambahan untuk pesanan). Bila [invoiceId] diisi, tugas
  /// ditautkan ke pesanan itu: ikut status pesanan, siap kirim menunggu tugas ini juga.
  Future<void> simpanTugasManual(ProductionTaskEntity task, {String? invoiceId}) async {
    await saveProductionTask(task);
    if (invoiceId == null) return;
    final ref = ProductionTaskInvoiceCrossRef(taskId: task.id, invoiceId: invoiceId, qtyDefisit: task.qtyTarget);
    db.taskInvoiceRefs.add(ref);
    await FirestoreSyncManager.syncDoc('task_invoice_refs', '${ref.taskId}__${ref.invoiceId}', ref.toJson());
  }

  Future<void> aturJamKerjaTanggal(LocalDate tanggal, double? jam) async {
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    final khusus = Map<LocalDate, double>.from(
      JadwalProduksi.bacaJamKhusus(p.jamKerjaKhusus),
    );
    if (jam == null) {
      khusus.remove(tanggal);
    } else {
      khusus[tanggal] = jam.clamp(0.0, 24.0);
    }
    await saveCompanyProfile(
      p.copyWith(jamKerjaKhusus: JadwalProduksi.tulisJamKhusus(khusus)),
    );
  }

  String _refSablonLebih(ProductionTaskEntity task) =>
      'Sablon lebih ${task.nomorTask}';

  Future<void> _catatSablonLebih(ProductionTaskEntity task, int qty) async {
    final prod = db.store.products[task.kodeBarang];
    if (prod == null) return;
    final sisa = prod.stockQty - qty;
    db.store.products[task.kodeBarang] = prod.copyWith(stockQty: sisa);
    final fifo = await consumeStockFifo(task.kodeBarang, qty);
    final modal = fifo > 0.0 ? fifo : prod.hargaBeli;
    db.stockMovements.add(StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: Formatters.getCurrentDateTimeStr(),
      kodeBarang: task.kodeBarang,
      tipe: TIPE_SABLON_LEBIH,
      qty: qty,
      referensi: _refSablonLebih(task),
      saldoSetelah: sisa,
      catatan: 'Tersablon lebih, disimpan untuk order customer yang sama',
      hargaSatuan: modal,
    ));
  }

  Future<void> _batalkanSablonLebih(ProductionTaskEntity task, int qty) async {
    final keluar = db.stockMovements
        .where((m) =>
            m.tipe == TIPE_SABLON_LEBIH &&
            m.referensi == _refSablonLebih(task))
        .toList();
    final modal = keluar.isEmpty
        ? (db.store.products[task.kodeBarang]?.hargaBeli ?? 0.0)
        : keluar.fold<double>(0.0, (s, m) => s + m.qty * m.hargaSatuan) /
            keluar.fold<int>(0, (s, m) => s + m.qty);
    await _kembalikanCupSablon(
      task.kodeBarang,
      qty,
      modal,
      'Batal ${_refSablonLebih(task)}',
      'Task produksi dibuka lagi',
    );
  }

  Future<void> _kembalikanCupSablon(
    String kode,
    int qty,
    double modal,
    String referensi,
    String catatan,
  ) async {
    final prod = db.store.products[kode];
    if (prod == null) return;
    db.store.products[kode] = prod.copyWith(stockQty: prod.stockQty + qty);
    await recordIncomingStockBatch(
      kodeBarang: kode,
      qty: qty,
      hppSatuan: modal,
      noPoOrRef: referensi.toUpperCase(),
    );
    db.stockMovements.add(StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: Formatters.getCurrentDateTimeStr(),
      kodeBarang: kode,
      tipe: TIPE_SABLON_PAKAI,
      qty: qty,
      referensi: referensi,
      saldoSetelah: prod.stockQty + qty,
      catatan: catatan,
      hargaSatuan: modal,
    ));
  }

  Future<List<SisaSablon>> sisaSablonCustomer(String customerId) async {
    final byKode = <String, List<ProductionTaskEntity>>{};
    for (final t in _tasksCustomer(customerId)) {
      byKode.putIfAbsent(t.kodeBarang, () => []).add(t);
    }
    final out = <SisaSablon>[];
    for (final entry in byKode.entries) {
      final list = entry.value;
      final qty = list
              .where((t) => t.status.toLowerCase() == 'selesai')
              .fold<int>(0, (s, t) => s + t.qtyLebih) -
          list.fold<int>(0, (s, t) => s + t.qtyPakaiSisa);
      if (qty > 0) {
        out.add(SisaSablon(entry.key, list.first.namaBarang, qty));
      }
    }
    return out;
  }

  Future<CustomerEntity?> customerUntukTask(String taskId) async {
    for (final r in db.taskInvoiceRefs.where((r) => r.taskId == taskId)) {
      final cid = db.store.invoices[r.invoiceId]?.customerId;
      if (cid != null) return db.store.customers[cid];
    }
    return null;
  }

  Future<void> pakaiSisaSablon(String taskId, int qty) async {
    final task = db.store.productionTasks[taskId];
    if (task == null) throw ArgumentError('Task tidak ditemukan');
    if (task.status.toLowerCase() != 'menunggu') {
      throw ArgumentError('Sisa sablon hanya bisa dipakai sebelum task mulai');
    }
    final customer = await customerUntukTask(taskId);
    if (customer == null) {
      throw StateError('Task ini tidak terhubung ke pesanan customer');
    }
    final sisaList = await sisaSablonCustomer(customer.id);
    final tersedia = sisaList
            .where((s) => s.kodeBarang == task.kodeBarang)
            .firstOrNull
            ?.qty ??
        0;
    if (qty < 1 || qty > math.min(tersedia, task.qtyTarget)) {
      throw ArgumentError(
          'Sisa sablon tersedia ${Formatters.formatNumber(tersedia)} pcs');
    }
    final lebih = db.stockMovements
        .where((m) =>
            m.tipe == TIPE_SABLON_LEBIH && m.kodeBarang == task.kodeBarang)
        .toList();
    final modal = lebih.isEmpty
        ? (db.store.products[task.kodeBarang]?.hargaBeli ?? 0.0)
        : lebih.fold<double>(0.0, (s, m) => s + m.qty * m.hargaSatuan) /
            lebih.fold<int>(0, (s, m) => s + m.qty);
    final updated = task.copyWith(
      qtyTarget: task.qtyTarget - qty,
      qtyPakaiSisa: task.qtyPakaiSisa + qty,
      catatan: [
        if (task.catatan != null && task.catatan!.isNotEmpty) task.catatan!,
        'Pakai sisa sablon ${Formatters.formatNumber(qty)} pcs',
      ].join(' • '),
    );
    db.store.productionTasks[taskId] = updated;
    await _kembalikanCupSablon(
      task.kodeBarang,
      qty,
      modal,
      'Pakai sisa sablon ${task.nomorTask}',
      'Sisa sablon ${customer.namaCustomer} dipakai',
    );
  }

  Future<LaporanProduksi> laporanProduksi(
    LocalDate dari,
    LocalDate sampai,
  ) async {
    final a = aturanJadwal(db.store.companyProfile);
    LocalDate tgl(int ms) {
      final dt = DateTime.fromMillisecondsSinceEpoch(ms);
      return LocalDate(dt.year, dt.month, dt.day);
    }

    final done = db.store.productionTasks.values
        .where((t) =>
            t.status.toLowerCase() == 'selesai' &&
            t.selesaiTimestamp != null &&
            tgl(t.selesaiTimestamp!) >= dari &&
            tgl(t.selesaiTimestamp!) <= sampai)
        .toList()
      ..sort((x, y) => x.selesaiTimestamp!.compareTo(y.selesaiTimestamp!));

    final baris = done.map((t) {
      double? nyata;
      if (t.mulaiTimestamp != null &&
          tgl(t.mulaiTimestamp!) == tgl(t.selesaiTimestamp!)) {
        nyata = (t.selesaiTimestamp! - t.mulaiTimestamp!) / 3600000.0;
      }
      final deadline = tanggalLokal(t.deadlineTanggal);
      return BarisLaporanProduksi(
        t,
        jamTask(t, a),
        nyata,
        deadline != null && tgl(t.selesaiTimestamp!) > deadline,
      );
    }).toList();

    final alasanTelat = <String, int>{};
    for (final b in baris.where((b) => b.telat)) {
      final k = (b.task.alasanTelat != null &&
              b.task.alasanTelat!.trim().isNotEmpty)
          ? b.task.alasanTelat!
          : 'Tanpa alasan';
      alasanTelat[k] = (alasanTelat[k] ?? 0) + 1;
    }
    final reject = <String, int>{};
    for (final b in baris.where((b) => b.task.qtyReject > 0)) {
      final k = (b.task.alasanReject != null &&
              b.task.alasanReject!.trim().isNotEmpty)
          ? b.task.alasanReject!
          : 'Tanpa alasan';
      reject[k] = (reject[k] ?? 0) + b.task.qtyReject;
    }
    // Supplier cup = barang masuk terakhir (dengan supplier) sebelum tugas selesai.
    final masuk = db.stockMovements
        .where((m) => m.tipe == 'MASUK' && (m.supplierId ?? '').isNotEmpty)
        .toList()
      ..sort((x, y) => y.id.compareTo(x.id)); // id naik sesuai urutan catat
    final rejectSupplier = <String, RejectSupplier>{};
    for (final b in baris.where((b) => b.task.qtyReject > 0)) {
      final selesai = tgl(b.task.selesaiTimestamp!);
      final m = masuk.where((m) {
        final t = tanggalLokal(m.tanggal);
        return m.kodeBarang == b.task.kodeBarang && t != null && t <= selesai;
      }).firstOrNull;
      final id = m?.supplierId;
      final nama = id == null
          ? 'Supplier tidak diketahui'
          : (db.store.suppliers[id]?.nama ?? id);
      final r = rejectSupplier.putIfAbsent(nama, () => RejectSupplier(nama));
      r.qty += b.task.qtyReject;
      r.nilai += b.task.qtyReject *
          (m?.hargaSatuan ??
              db.store.products[b.task.kodeBarang]?.hargaBeli ??
              0.0);
      final k = (b.task.alasanReject ?? '').trim().isEmpty
          ? 'Tanpa alasan'
          : b.task.alasanReject!;
      r.alasan[k] = (r.alasan[k] ?? 0) + b.task.qtyReject;
    }
    return LaporanProduksi(baris, alasanTelat, reject,
        rejectSupplier.values.toList()..sort((x, y) => y.qty.compareTo(x.qty)));
  }

  // ----------------------------------------------------
  // 8. PURCHASE ORDER & SUPPLIER
  // ----------------------------------------------------

  Future<void> saveSupplier(SupplierEntity supplier) async {
    db.store.suppliers[supplier.id] = supplier;
  }

  Future<void> deleteSupplier(SupplierEntity supplier) async {
    db.store.suppliers.remove(supplier.id);
  }

  Future<List<HargaSupplierBarang>> bandingHargaSupplier(
    String kodeBarang,
  ) async {
    final acuan = db.store.products[kodeBarang];
    if (acuan == null) return const [];
    String jenis(ProductEntity p) => [
          p.material,
          p.ukuran,
          p.bottomType,
          p.warna,
          p.kategori
        ].map((s) => s.trim().toLowerCase()).join('|');
    final acuanKey = jenis(acuan);
    final sejenis = {
      for (final p in db.store.products.values)
        if (!p.isArchived && jenis(p) == acuanKey) p.kodeBarang: p
    };
    final movements = db.stockMovements
        .where((m) => sejenis.containsKey(m.kodeBarang))
        .toList();
    // Reject QC saat barang diterima (cacat dari supplier), per supplier & barang.
    // Reject produksi (sablon gagal) bukan kesalahan supplier, jadi tidak dihitung.
    double? rejectPersen(String supplierKey, String kode) {
      final supId = idSupplierDari(supplierKey);
      final supNama = supplierKey.trim().toLowerCase();
      var baik = 0, reject = 0;
      for (final m in movements.where((m) => m.tipe == 'MASUK' && m.kodeBarang == kode)) {
        final mSupId = idSupplierDari(m.supplierId ?? '');
        final sup = db.store.suppliers[mSupId]?.nama ?? m.supplierId ?? '';
        final cocok = mSupId == supId ||
            sup.trim().toLowerCase() == supNama ||
            (m.supplierId ?? '').trim().toLowerCase() == supNama;
        if (!cocok) continue;
        baik += m.qty;
        reject += int.tryParse(RegExp(r'Reject QC (\d+)').firstMatch(m.catatan ?? '')?.group(1) ?? '') ?? 0;
      }
      return baik + reject == 0 ? null : reject * 100.0 / (baik + reject);
    }

    final hasil = <String, HargaSupplierBarang>{};
    final pos = db.store.purchaseOrders.values
        .where((po) => po.status.toLowerCase() != 'batal')
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    for (final po in pos) {
      final items = db.store.purchaseOrderItems.values
          .where((i) => i.poId == po.id)
          .toList();
      final totalQty = items.fold<int>(0, (s, i) => s + i.qty);
      final ongkirPerPcs = totalQty > 0 ? po.ongkir / totalQty : 0.0;
      final supId = idSupplierDari(po.supplierId);
      final supplier = db.store.suppliers[supId]?.nama ??
          (po.supplierId.trim().isEmpty ? 'Supplier' : po.supplierId);
      for (final item in items.where((i) => sejenis.containsKey(i.kodeBarang))) {
        final key = '$supId|${item.kodeBarang}';
        hasil.putIfAbsent(
          key,
          () => HargaSupplierBarang(
            kodeBarang: item.kodeBarang,
            namaBarang: item.namaBarang,
            supplier: supplier,
            hargaBeli: item.hargaSatuan,
            ongkirPerPcs: ongkirPerPcs,
            tanggal: po.tanggalPesan,
            rejectPersen: rejectPersen(supId, item.kodeBarang),
          ),
        );
      }
    }
    // Penawaran yang masih berlaku lebih baru dari harga PO lama: pakai harga bersih terendahnya.
    final hariIni = normalTanggal(Formatters.getCurrentDateStr());
    for (final pw in db.store.penawaranSuppliers.values.where((p) => sejenis.containsKey(p.kodeBarang) && p.berlakuSampai.compareTo(hariIni) >= 0 && p.harga > 0)) {
      final supId = idSupplierDari(pw.supplierId.isNotEmpty ? pw.supplierId : pw.supplier);
      final supNama = db.store.suppliers[supId]?.nama ?? pw.supplier;
      final key = '$supId|${pw.kodeBarang}';
      final lama = hasil[key];
      final baru = HargaSupplierBarang(
        kodeBarang: pw.kodeBarang,
        namaBarang: sejenis[pw.kodeBarang]!.namaBarang,
        supplier: supNama,
        hargaBeli: pw.harga,
        diskonPersen: pw.diskonPersen,
        ongkirPerPcs: lama?.ongkirPerPcs ?? 0.0,
        tanggal: pw.tanggal,
        rejectPersen: rejectPersen(supId, pw.kodeBarang),
        penawaranSampai: pw.berlakuSampai,
      );
      if (lama != null && lama.penawaranSampai != null && lama.hargaBersih <= baru.hargaBersih) continue;
      hasil[key] = baru;
    }
    final sudahAda = hasil.values.map((h) => h.kodeBarang).toSet();
    for (final p in sejenis.values) {
      final supId = idSupplierDari(p.merk);
      final supNama = db.store.suppliers[supId]?.nama ?? p.merk;
      final key = '$supId|${p.kodeBarang}';
      if (!sudahAda.contains(p.kodeBarang) && p.hargaBeli > 0) {
        hasil[key] = HargaSupplierBarang(
          kodeBarang: p.kodeBarang,
          namaBarang: p.namaBarang,
          supplier: supNama,
          hargaBeli: p.hargaBeli,
          ongkirPerPcs: 0.0,
          tanggal: 'harga master',
          rejectPersen: rejectPersen(supId, p.kodeBarang),
        );
      }
    }
    final sorted = hasil.values.toList()
      ..sort((a, b) => a.hargaBersih.compareTo(b.hargaBersih));
    return sorted;
  }

  Future<VendorSummary> getVendorSummary(SupplierEntity supplier) async {
    final pos = db.store.purchaseOrders.values
        .where((p) =>
            p.supplierId == supplier.id ||
            p.supplierId.toLowerCase() == supplier.nama.toLowerCase())
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final aktif =
        pos.where((p) => p.status.toLowerCase() != 'batal').toList();
    final utang = db.store.hutangPiutangs.values
        .where((h) =>
            h.tipe == 'HUTANG' &&
            h.status == 'Belum Lunas' &&
            h.pihak.toLowerCase() == supplier.nama.toLowerCase())
        .fold<double>(
            0.0,
            (s, h) =>
                s + math.max(0.0, h.nominal - _getPaidForHutangPiutang(h.id)));
    return VendorSummary(
      pos: pos,
      hargaTerakhir: hargaTerakhirPerBarang(
        aktif
            .map((po) => (
                  po,
                  db.store.purchaseOrderItems.values
                      .where((i) => i.poId == po.id)
                      .toList()
                ))
            .toList(),
      ),
      totalPembelian: aktif.fold<double>(0.0, (s, p) => s + p.totalHarga),
      utangBelumLunas: utang,
    );
  }

  Future<String> generateNextPONumber() async {
    final now = DateTime.now();
    final yy = (now.year % 100).toString().padLeft(2, '0');
    final mm = now.month.toString().padLeft(2, '0');
    final prefix = 'PO/IPL/$yy$mm/';
    final seq = urutanTerbesar(
          db.store.purchaseOrders.values.map((p) => p.nomorPO).toList(),
          prefix,
        ) +
        1;
    return '$prefix${seq.toString().padLeft(3, '0')}';
  }

  String _prefixInvoice() {
    final now = DateTime.now();
    return 'INV/IPL/${now.month.toString().padLeft(2, '0')}/${(now.year % 100).toString().padLeft(2, '0')}/';
  }

  String _prefixPO() {
    final now = DateTime.now();
    return 'PO/IPL/${(now.year % 100).toString().padLeft(2, '0')}${now.month.toString().padLeft(2, '0')}/';
  }

  /// Perkiraan nomor invoice untuk tampilan form; nomor resmi diambil saat simpan ([ambilNomorInvoiceResmi]).
  Future<String> generateNextInvoiceNumber() async {
    final prefix = _prefixInvoice();
    final seq = urutanTerbesar(db.store.invoices.values.map((i) => i.nomorInvoice).toList(), prefix) + 1;
    return '$prefix${seq.toString().padLeft(4, '0')}';
  }

  Future<String> ambilNomorInvoiceResmi() async {
    final prefix = _prefixInvoice();
    return _nomorResmi(prefix, 4, urutanTerbesar(db.store.invoices.values.map((i) => i.nomorInvoice).toList(), prefix));
  }

  Future<String> ambilNomorPOResmi() async {
    final prefix = _prefixPO();
    return _nomorResmi(prefix, 3, urutanTerbesar(db.store.purchaseOrders.values.map((p) => p.nomorPO).toList(), prefix));
  }

  /// Online: urutan dari server, sama untuk semua HP. Offline: urutan lokal + inisial user + kode HP
  /// (mis. "0015-JK7") supaya dua HP tidak bentrok. Nomor tidak pernah diganti (dipakai sebagai referensi di kas & stok).
  Future<String> _nomorResmi(String prefix, int digit, int lokalMax) async {
    final kunci = prefix.replaceAll('/', '_').replaceAll(RegExp(r'_+$'), '');
    final server = await FirestoreSyncManager.ambilUrutanNomor(kunci, lokalMax);
    final urut = (server ?? lokalMax + 1).toString().padLeft(digit, '0');
    return server != null ? '$prefix$urut' : '$prefix$urut${await _kodeUserOffline()}';
  }

  /// Diisi app saat mulai (kode 2 karakter acak per instalasi, tersimpan di HP).
  static String kodePerangkat = 'XX';

  Future<String> _kodeUserOffline() async {
    final email = FirebaseAuthManager.getCurrentUserEmail();
    final inisial = email.contains('@') ? email[0].toUpperCase() : 'X';
    return '-$inisial$kodePerangkat';
  }

  Future<void> createPurchaseOrder(
    PurchaseOrderEntity po,
    List<PurchaseOrderItemEntity> items,
  ) async {
    // PO selalu menyimpan id supplier kalau ada di master. PO lama berisi nama tetap terbaca di semua layar.
    po = po.copyWith(supplierId: idSupplierDari(po.supplierId));
    // Kotlin: createdAt bawaan = waktu sekarang. Tanpa ini PO dari Saran Restock dianggap lama & lolos cek pembelian.
    db.store.purchaseOrders[po.id] = po.createdAt > 0 ? po : po.copyWith(createdAt: DateTime.now().millisecondsSinceEpoch);
    for (final it in items) {
      db.store.purchaseOrderItems[it.id] = it;
    }
  }

  /// Id supplier dari id atau nama. Nama yang tidak ada di master dikembalikan apa adanya.
  String idSupplierDari(String idAtauNama) {
    if (db.store.suppliers.containsKey(idAtauNama)) return idAtauNama;
    final nama = idAtauNama.trim().toLowerCase();
    return db.store.suppliers.values.where((s) => s.nama.trim().toLowerCase() == nama).firstOrNull?.id ?? idAtauNama;
  }

  /// Nomor faktur yang sama dari supplier yang sama ditolak (Odoo: duplicated_ref_ids), supaya hutang tidak dobel.
  void pastikanFakturBelumAda(String supplier, String nomorFaktur, {String? kecualiHutangId}) {
    final nomor = nomorFaktur.trim().toLowerCase();
    final supId = idSupplierDari(supplier);
    final pihak = supplier.trim().toLowerCase();
    final ganda = db.store.hutangPiutangs.values.any((h) {
      if (h.id == kecualiHutangId || h.tipe != 'HUTANG') return false;
      if ((h.nomorFaktur ?? '').trim().toLowerCase() != nomor) return false;
      final hSupId = idSupplierDari(h.pihakId ?? h.pihak);
      return hSupId == supId || h.pihak.trim().toLowerCase() == pihak;
    });
    if (ganda) throw ArgumentError('Faktur ${nomorFaktur.trim()} dari $supplier sudah pernah dicatat.');
  }

  Future<void> markPOReceived(String poId, {double ongkir = 0.0}) async {
    final po = db.store.purchaseOrders[poId];
    if (po == null || po.status == 'Diterima') return;
    db.store.purchaseOrders[poId] = po.copyWith(
      status: 'Diterima',
      diterimaTanggal: Formatters.getCurrentDateTimeStr(),
      ongkir: math.max(0.0, ongkir),
    );
    final oldHutangId = 'HTG-PO-${po.id}';
    if (db.store.hutangPiutangs.containsKey(oldHutangId) &&
        _getPaidForHutangPiutang(oldHutangId) <= 0.0) {
      db.store.hutangPiutangs.remove(oldHutangId);
    }
  }

  Future<void> saveCompanyProfile(CompanyProfileEntity profile) async {
    db.store.companyProfile = profile;
  }

  CompanyProfileEntity? getCompanyProfile() => db.store.companyProfile;

  Future<void> simpanAturanProduksi({
    required double jamKerjaPerHari,
    String? jamKerjaHarian,
    required double jamScreenBaru,
    required double jamScreenAda,
    required int pcsPerJamCup,
    required int pcsPerJamBowl,
    required List<String> alasanTelat,
    required List<String> alasanReject,
    int? hariKirim,
    int? efisiensiPersen,
  }) async {
    if (jamKerjaPerHari < 0 || jamKerjaPerHari > 24 || pcsPerJamCup <= 0 || pcsPerJamBowl <= 0) {
      throw ArgumentError('Isian jam kerja / kecepatan tidak valid');
    }
    final jk = jamKerjaHarian == null ? null : JadwalAturan.bacaJamKerja(jamKerjaHarian);
    if (jamKerjaHarian != null && (jk == null || jk.kapasitas <= 0)) {
      throw ArgumentError('Jam kerja tidak valid (contoh 09:00-17:00, istirahat 12:00-13:00).');
    }
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    // Daftar sama dengan bawaan disimpan kosong, supaya bawaan baru ikut terpakai.
    String teks(List<String> daftar, List<String> bawaan) {
      final bersih = <String>[];
      for (final a in daftar.map((e) => e.trim())) {
        if (a.isNotEmpty && !bersih.contains(a)) bersih.add(a);
      }
      return listEquals(bersih, bawaan) ? '' : bersih.join('\n');
    }

    await saveCompanyProfile(p.copyWith(
      // jamKerjaPerHari tetap diisi (= kapasitas) supaya app lama membaca angka yang sama.
      jamKerjaPerHari: jk?.kapasitas ?? jamKerjaPerHari,
      jamKerjaHarian: jamKerjaHarian,
      jamScreenBaru: jamScreenBaru,
      jamScreenAda: jamScreenAda,
      hariKirim: hariKirim?.clamp(0, 14),
      efisiensiPersen: efisiensiPersen?.clamp(30, 150),
      pcsPerJamCup: pcsPerJamCup,
      pcsPerJamBowl: pcsPerJamBowl,
      alasanTelat: teks(alasanTelat, ALASAN_TELAT_BAWAAN),
      alasanReject: teks(alasanReject, ALASAN_REJECT_BAWAAN),
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  // ----------------------------------------------------
  // 10. METRIK DASHBOARD & SURAT JALAN
  // ----------------------------------------------------

  Future<DashboardMetrics> getDashboardMetrics() async {
    final invoices = db.store.invoices.values
        .where((it) =>
            it.statusApproval != 'Menunggu Persetujuan' &&
            it.statusApproval != 'Ditolak' &&
            it.statusApproval != 'Draft' &&
            it.statusPesanan.toLowerCase() != 'batal')
        .toList();
    final invIdSet = invoices.map((i) => i.id).toSet();
    final allPayments = db.store.payments.values.toList();
    final allCustomers = db.store.customers.values.toList();
    final allItems = db.store.invoiceItems.values
        .where((item) => invIdSet.contains(item.invoiceId))
        .toList();
    final allTransactions = db.store.cashflowTransactions.values
        .where((it) => !const {
              'Menunggu Persetujuan',
              'Ditolak',
              'PENDING',
              'REJECTED'
            }.contains(it.statusApproval))
        .toList();
    final allProducts = db.store.products.values.toList();
    final allHutangPiutang = db.store.hutangPiutangs.values.toList();

    final totalOmset = invoices.fold<double>(0.0, (s, i) => s + i.totalAkhir);
    final paymentsByInvoice = <String, List<PaymentEntity>>{};
    for (final p in allPayments) {
      paymentsByInvoice.putIfAbsent(p.invoiceId, () => []).add(p);
    }

    double omsetLunas = 0.0;
    double omsetBelumLunas = 0.0;
    int countLunas = 0;
    int countBelumLunas = 0;
    double totalSisaPiutangInvoice = 0.0;

    for (final inv in invoices) {
      final paid =
          paymentsByInvoice[inv.id]?.fold<double>(0.0, (s, p) => s + p.jumlah) ??
              0.0;
      if (paid >= inv.totalAkhir && inv.totalAkhir > 0) {
        omsetLunas += inv.totalAkhir;
        countLunas++;
      } else {
        final sisa = math.max(0.0, inv.totalAkhir - paid);
        omsetBelumLunas += sisa;
        totalSisaPiutangInvoice += sisa;
        countBelumLunas++;
      }
    }

    final totalUangMasukInvoice = totalOmset;
    final totalDPRealMasuk = allTransactions
        .where((t) =>
            t.tipe == 'MASUK' &&
            t.invoiceId != null &&
            t.invoiceId!.trim().isNotEmpty)
        .fold<double>(0.0, (s, t) => s + t.nominal);
    final totalUangKeluar = allTransactions
        .where((t) => t.tipe == 'KELUAR' && dihitungDiLaba(t.kategori))
        .fold<double>(0.0, (s, t) => s + t.nominal);
    final labaCashBasis = totalDPRealMasuk - totalUangKeluar;

    final piutangManual = allHutangPiutang
        .where((h) => h.tipe == 'PIUTANG' && h.status == 'Belum Lunas')
        .fold<double>(0.0, (s, h) => s + h.nominal);
    final totalPiutang = totalSisaPiutangInvoice + piutangManual;
    final totalHutang = allHutangPiutang
        .where((h) => h.tipe == 'HUTANG' && h.status == 'Belum Lunas')
        .fold<double>(0.0, (s, h) => s + h.nominal);
    final nilaiStokGudang = allProducts.fold<double>(
        0.0, (s, p) => s + p.stockQty * p.hargaBeli);

    final prodMap = {for (final p in allProducts) p.kodeBarang: p};
    final totalProfitAccrual = allItems.fold<double>(0.0, (s, item) {
          final mAktual = item.modalAktualPerPcs();
          final hpp = mAktual > 0.0
              ? mAktual
              : (prodMap[item.kodeBarang]?.hargaBeli ?? 0.0);
          return s + (item.hargaSatuan - hpp) * item.qty;
        }) -
        kerugianPersediaan(db.stockMovements);

    final totalItemsSold = allItems.fold<int>(0, (s, i) => s + i.qty);
    final prodQty = <String, int>{};
    for (final it in allItems) {
      prodQty[it.kodeBarang] = (prodQty[it.kodeBarang] ?? 0) + it.qty;
    }
    final topProds = prodQty.entries
        .map((e) => (e.key, e.value))
        .toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));

    final custMap = {for (final c in allCustomers) c.id: c};
    final custOmset = <String, double>{};
    for (final inv in invoices) {
      final name = custMap[inv.customerId]?.namaCustomer ?? inv.customerId;
      custOmset[name] = (custOmset[name] ?? 0.0) + inv.totalAkhir;
    }
    final topCusts = custOmset.entries
        .map((e) => (e.key, e.value))
        .toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));

    final hpInvoicesCount = allHutangPiutang.length;
    final hpBelumLunasCount = allHutangPiutang
        .where((h) => h.status.toLowerCase() == 'belum lunas')
        .length;
    final hpLunasCount =
        allHutangPiutang.where((h) => h.status.toLowerCase() == 'lunas').length;

    return DashboardMetrics(
      totalOmset: totalOmset,
      omsetLunas: omsetLunas,
      omsetBelumLunas: omsetBelumLunas,
      totalInvoices: invoices.length + hpInvoicesCount,
      totalInvoicesLunas: countLunas + hpLunasCount,
      totalInvoicesBelumLunas: countBelumLunas + hpBelumLunasCount,
      totalItemTerjual: totalItemsSold,
      totalCustomers: allCustomers.length,
      topProducts: topProds.take(5).toList(),
      topCustomers: topCusts.take(5).toList(),
      totalUangMasukInvoice: totalUangMasukInvoice,
      totalDPRealMasuk: totalDPRealMasuk,
      totalUangKeluar: totalUangKeluar,
      labaCashBasis: labaCashBasis,
      totalPiutang: totalPiutang,
      totalHutang: totalHutang,
      nilaiStokGudang: nilaiStokGudang,
      totalProfitAccrual: totalProfitAccrual,
      cupInvoicesCount: invoices.length,
      hpInvoicesCount: hpInvoicesCount,
      cupInvoicesBelumLunas: countBelumLunas,
      hpInvoicesBelumLunas: hpBelumLunasCount,
    );
  }

  Future<SuratJalanEntity?> getSuratJalanByInvoice(String invoiceId) async =>
      db.store.suratJalans.values
          .where((s) => s.invoiceId == invoiceId)
          .firstOrNull;

  Future<void> createSuratJalan(SuratJalanEntity suratJalan) async {
    final existing = await getSuratJalanByInvoice(suratJalan.invoiceId);
    final SuratJalanEntity target;
    if (existing != null) {
      target = existing.copyWith(
        namaKurir: suratJalan.namaKurir ?? existing.namaKurir,
        jamDatang: suratJalan.jamDatang ?? existing.jamDatang,
        jamKeluar: suratJalan.jamKeluar ?? existing.jamKeluar,
        catatan: (suratJalan.catatan == null ||
                suratJalan.catatan!.trim().isEmpty ||
                suratJalan.catatan == 'CLOSED' ||
                suratJalan.catatan == 'Kurir Belum Diisi')
            ? 'Siap Muat'
            : suratJalan.catatan,
        namaPenerima: suratJalan.namaPenerima ?? existing.namaPenerima,
        namaKepalaGudang:
            suratJalan.namaKepalaGudang ?? existing.namaKepalaGudang,
      );
    } else {
      target = (suratJalan.catatan == null ||
              suratJalan.catatan!.trim().isEmpty ||
              suratJalan.catatan == 'CLOSED')
          ? suratJalan.copyWith(catatan: 'Siap Muat')
          : suratJalan;
    }
    db.store.suratJalans[target.id] = target;
    _ongkirOtomatis(target.id);
  }

  Future<void> updateSuratJalanKurir(
    String id,
    String namaKurir, [
    String? catatan,
  ]) async {
    final sj = db.store.suratJalans[id];
    if (sj == null) return;
    // Ganti ke pickup: tanda "ongkir dibayar penerima" dari aturan otomatis tidak berlaku lagi.
    final pickup = namaKurir.trim().toLowerCase() == 'diambil sendiri';
    db.store.suratJalans[id] = sj.copyWith(
      kasOngkirId: pickup && sj.kasOngkirId == 'CUSTOMER' ? '' : null,
      namaKurir: namaKurir.trim(),
      catatan: catatan ??
          (sj.catatan == 'Kurir Belum Diisi' ? 'Siap Muat' : sj.catatan),
    );
  }

  List<InvoiceEntity> getCustomerOverdueInvoices(String customerId) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.store.invoices.values
        .where((i) =>
            i.customerId == customerId &&
            i.statusApproval == 'Disetujui' &&
            i.statusPesanan.toLowerCase() != 'batal' &&
            i.remainingAmount > 0.5 &&
            i.dueDate != null &&
            i.dueDate! < now)
        .toList();
  }

  Future<bool> checkCustomerCreditLock(String customerId) async {
    final overdue = getCustomerOverdueInvoices(customerId);
    final hasOverdue = overdue.isNotEmpty;
    if (hasOverdue) {
      for (final ci in db.store.invoices.values
          .where((i) => i.customerId == customerId)
          .toList()) {
        db.store.invoices[ci.id] = ci.copyWith(isCreditLocked: true);
      }
    }
    return hasOverdue;
  }

  Future<void> confirmDeliveryReceipt({
    required String suratJalanId,
    required String namaPenerima,
    String? buktiFotoPath,
    bool isCodPaid = false,
  }) async {
    final sj = db.store.suratJalans[suratJalanId];
    if (sj == null) {
      throw ArgumentError(
          'Surat Jalan dengan ID $suratJalanId tidak ditemukan!');
    }
    if ((buktiFotoPath ?? '').trim().isEmpty) {
      throw ArgumentError('Foto surat jalan bertanda tangan atau screenshot chat WA wajib dilampirkan.');
    }
    final todayMillis = DateTime.now().millisecondsSinceEpoch;
    final todayStr = Formatters.getCurrentDateStr();

    db.store.suratJalans[suratJalanId] = sj.copyWith(
      catatan: 'DITERIMA',
      status: 'DITERIMA',
      buktiFotoPath: buktiFotoPath,
      diterimaTanggal: todayMillis,
      namaPenerima: namaPenerima,
    );

    final inv = db.store.invoices[sj.invoiceId];
    if (inv != null) {
      final daysToAdd = switch (inv.paymentTerms) {
        'TEMPO_7' => 7,
        'TEMPO_14' => 14,
        'TEMPO_30' => 30,
        _ => 0,
      };
      final dueMillis =
          daysToAdd > 0 ? todayMillis + (daysToAdd * 86400000) : todayMillis;
      final finalInvoiceStatus =
          (isCodPaid || inv.remainingAmount <= 0.0) ? 'Lunas' : inv.statusPesanan;

      var updatedInv = inv.copyWith(
        deliveryReceivedDate: todayMillis,
        dueDate: dueMillis,
        statusPesanan: finalInvoiceStatus,
      );

      if (isCodPaid && inv.remainingAmount > 0.0) {
        final codAmount = inv.remainingAmount;
        final payment = PaymentEntity(
          id: 'PAY-${inv.id}-COD-$todayMillis',
          invoiceId: inv.id,
          tanggal: todayStr,
          jumlah: codAmount,
          metode: 'Cash on Delivery (COD)',
          catatan:
              'Pelunasan COD oleh kurir saat serah terima kepada $namaPenerima',
          buktiPath: buktiFotoPath,
        );
        db.store.payments[payment.id] = payment;

        final cashflow = CashflowTransactionEntity(
          id: 'CSH-$todayMillis-${_nextSeq()}',
          tanggal: todayStr,
          nominal: codAmount,
          kategori: 'Penjualan',
          tipe: 'MASUK',
          metodePembayaran: 'Cash',
          sumberDana: 'Kas Lapangan / Kurir',
          keterangan:
              'Pelunasan COD Invoice ${inv.nomorInvoice} (SJ: ${sj.nomorSuratJalan})',
          buktiPath: buktiFotoPath,
          invoiceId: inv.id,
          statusApproval: 'Disetujui',
          referensiTransaksi: inv.nomorInvoice,
        );
        db.store.cashflowTransactions[cashflow.id] = cashflow;

        updatedInv = updatedInv.copyWith(
          remainingAmount: 0.0,
          statusPesanan: 'Lunas',
        );
      } else if (inv.remainingAmount <= 0.0) {
        updatedInv = updatedInv.copyWith(
          remainingAmount: 0.0,
          statusPesanan: 'Lunas',
        );
      }
      db.store.invoices[inv.id] = updatedInv;
    }
  }

  Future<String> generateNextSuratJalanNumber() async {
    final now = DateTime.now();
    final mm = now.month.toString().padLeft(2, '0');
    final yy = (now.year % 100).toString().padLeft(2, '0');
    final prefix = 'OUT/IPL/$mm/$yy/';
    final nextSeq = urutanTerbesar(
          db.store.suratJalans.values.map((s) => s.nomorSuratJalan).toList(),
          prefix,
        ) +
        1;
    return '$prefix${nextSeq.toString().padLeft(5, '0')}';
  }

  void logActivity({
    required String tipe,
    required String judul,
    required String deskripsi,
    String? refId,
    String? perubahan,
  }) {
    final log = ActivityLogEntity(
      id: 'LOG-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}',
      timestamp: DateTime.now().millisecondsSinceEpoch,
      tanggal: Formatters.getCurrentDateTimeStr(),
      tipe: tipe,
      judul: judul,
      deskripsi: deskripsi,
      referensiId: refId,
      pelaku: pelaku,
      perubahan: perubahan,
    );
    db.activityLogs.add(log);
    FirestoreSyncManager.syncActivityLog(log);
  }

  // ----------------------------------------------------
  // 10B. RETUR BARANG & KREDIT CUSTOMER
  // ----------------------------------------------------

  Future<void> saveReturBarang(
    ReturBarangEntity retur, {
    bool kurangiTagihanInvoice = true,
  }) async {
    if (retur.status.toLowerCase() == 'selesai') _cekPeriode(retur.tanggal);
    db.store.returBarangs[retur.id] = retur;
    if (retur.status.toLowerCase() == 'selesai') {
      await _applyCustomerRetur(retur, kurangiTagihanInvoice);
    }
  }

  Future<void> updateReturStatus(String returId, String newStatus) async {
    final existing = db.store.returBarangs[returId];
    if (existing == null || existing.status == newStatus) return;
    if (existing.status.toLowerCase() == 'selesai') {
      throw StateError(
          'Retur sudah selesai diproses (stok dan tagihan sudah disesuaikan), jadi statusnya tidak bisa diubah.');
    }
    if (newStatus.toLowerCase() == 'selesai') _cekPeriode(existing.tanggal);
    final updated = existing.copyWith(status: newStatus);
    db.store.returBarangs[returId] = updated;
    if (newStatus.toLowerCase() == 'selesai') {
      await _applyCustomerRetur(existing, true);
    }
  }

  Future<void> _applyCustomerRetur(
    ReturBarangEntity retur,
    bool kurangiTagihanInvoice,
  ) async {
    final prod = db.store.products[retur.kodeBarang];
    if (prod == null) return;
    if (retur.invoiceIdAsal != null) {
      final asal = db.store.invoices[retur.invoiceIdAsal!];
      if (asal != null &&
          asal.tanggalKirim == null &&
          asal.statusApproval == 'Disetujui') {
        throw StateError(
            'Pesanan ${asal.nomorInvoice} belum dikirim, jadi belum bisa diretur. Ubah jumlah pesanan atau batalkan pesanannya.');
      }
    }
    if (!retur.bisaDijual) {
      final itemMatch = retur.invoiceIdAsal != null
          ? db.store.invoiceItems.values
              .where((i) =>
                  i.invoiceId == retur.invoiceIdAsal &&
                  i.kodeBarang == retur.kodeBarang)
              .firstOrNull
          : null;
      final modal = (itemMatch != null && itemMatch.hppFifoPerPcs > 0.0)
          ? itemMatch.hppFifoPerPcs
          : ((itemMatch != null && itemMatch.modalCup > 0.0)
              ? itemMatch.modalCup
              : prod.hargaBeli);
      db.stockMovements.add(StockMovementEntity(
        id: db.nextMovementId(),
        tanggal: retur.tanggal.isEmpty
            ? Formatters.getCurrentDateStr()
            : retur.tanggal,
        kodeBarang: retur.kodeBarang,
        tipe: 'SCRAP',
        qty: retur.qty,
        referensi: 'Retur rusak/berlogo: ${retur.alasan}',
        saldoSetelah: prod.stockQty,
        catatan: 'Barang retur tidak bisa dijual lagi',
        invoiceId: retur.invoiceIdAsal,
        hargaSatuan: modal,
      ));
    } else {
      final newStock = prod.stockQty + retur.qty;
      db.store.products[retur.kodeBarang] = prod.copyWith(stockQty: newStock);
      await recordIncomingStockBatch(
        kodeBarang: retur.kodeBarang,
        qty: retur.qty,
        hppSatuan: prod.hargaBeli,
        noPoOrRef: 'RETUR ${retur.id}',
      );
      db.stockMovements.add(StockMovementEntity(
        id: db.nextMovementId(),
        tanggal: retur.tanggal.isEmpty
            ? Formatters.getCurrentDateStr()
            : retur.tanggal,
        kodeBarang: retur.kodeBarang,
        tipe: 'RETUR_MASUK',
        qty: retur.qty,
        referensi:
            'Retur Customer: ${retur.alasan}${retur.invoiceIdAsal != null ? " (Inv: ${retur.invoiceIdAsal})" : ""}',
        saldoSetelah: newStock,
        catatan: 'Barang retur dari customer masuk kembali ke stok gudang',
        invoiceId: retur.invoiceIdAsal,
        hargaSatuan: prod.hargaBeli,
      ));
    }
    _applyReturKeTagihan(retur, prod, kurangiTagihanInvoice);
  }

  void _applyReturKeTagihan(
    ReturBarangEntity retur,
    ProductEntity prod,
    bool kurangiTagihanInvoice,
  ) {
    if (retur.invoiceIdAsal == null ||
        retur.invoiceIdAsal!.trim().isEmpty ||
        !kurangiTagihanInvoice) {
      return;
    }
    final inv = db.store.invoices[retur.invoiceIdAsal!];
    if (inv == null) return;
    final matchedItem = db.store.invoiceItems.values
        .where((i) =>
            i.invoiceId == inv.id && i.kodeBarang == retur.kodeBarang)
        .firstOrNull;
    final unitPrice = matchedItem?.hargaSatuan ??
        (prod.hargaJual > 0 ? prod.hargaJual : prod.harga);
    final rasioDiskonNominal = (inv.subtotal > 0 && inv.diskonNominal > 0)
        ? inv.diskonNominal / inv.subtotal
        : 0.0;
    final pengaliDiskon = (1 - inv.diskonPersen / 100.0) * (1 - rasioDiskonNominal);
    final credit = unitPrice *
        retur.qty *
        pengaliDiskon *
        (inv.ppnPersen > 0 && !inv.ppnTermasuk ? 1 + inv.ppnPersen / 100.0 : 1.0);
    final newTotal = math.max(0.0, inv.totalAkhir - credit);
    final totalPaid = db.store.payments.values
        .where((p) => p.invoiceId == inv.id)
        .fold<double>(0.0, (s, p) => s + p.jumlah);
    final newRem = math.max(0.0, newTotal - totalPaid);

    db.store.invoices[inv.id] = inv.copyWith(
      totalAkhir: newTotal,
      remainingAmount: newRem,
      catatan:
          '${inv.catatan != null ? "${inv.catatan}\n" : ""}[Retur ${retur.qty} ${prod.unit} ${retur.kodeBarang} -${Formatters.formatRupiah(credit)}]',
    );

    final overpaid = totalPaid - newTotal;
    if (overpaid > 0.5) {
      final customer = db.store.customers[inv.customerId];
      final hp = HutangPiutangEntity(
        id: 'HTG-RETUR-${retur.id}',
        tipe: 'HUTANG',
        pihakId: inv.customerId,
        pihak: customer?.namaCustomer ?? 'Customer',
        keterangan:
            'Kredit retur pesanan ${inv.nomorInvoice} (${retur.qty} ${prod.unit} ${retur.kodeBarang})',
        nominal: overpaid,
        tanggal: Formatters.getCurrentDateStr(),
        status: 'Belum Lunas',
      );
      db.store.hutangPiutangs[hp.id] = hp;
    }
    _koreksiFeeMarketing(inv, unitPrice * retur.qty, retur.id);
  }

  void _koreksiFeeMarketing(
    InvoiceEntity inv,
    double hargaJualDiretur,
    String returId,
  ) {
    final fee = db.store.hutangPiutangs[_idFeeMarketing(inv.id)];
    if (fee == null) return;
    final kurang =
        hargaJualDiretur * Formatters.feeMarketingPersen(inv.subtotal) / 100.0;
    final baru = math.max(0.0, fee.nominal - kurang);
    final dibayar = _getPaidForHutangPiutang(fee.id);
    if (dibayar > baru + 0.5) {
      final ptg = HutangPiutangEntity(
        id: 'PTG-FEE-$returId',
        tipe: 'PIUTANG',
        pihak: fee.pihak,
        keterangan:
            'Kelebihan fee ${inv.nomorInvoice} karena retur (potong dari fee berikutnya)',
        nominal: dibayar - baru,
        tanggal: Formatters.getCurrentDateStr(),
      );
      db.store.hutangPiutangs[ptg.id] = ptg;
    }
    final finalNom = math.max(baru, dibayar);
    db.store.hutangPiutangs[fee.id] = fee.copyWith(
      nominal: finalNom,
      keterangan:
          '${fee.keterangan} • dikoreksi retur -${Formatters.formatRupiah(kurang)}',
      status: (finalNom - dibayar <= 0.5) ? 'Lunas' : 'Belum Lunas',
    );
  }

  List<(HutangPiutangEntity, double)> _kreditReturTerbuka(String customerId) {
    final nama = db.store.customers[customerId]?.namaCustomer;
    if (nama == null) return const [];
    final invoicePerPayment = {
      for (final p in db.store.payments.values) p.id: p.invoiceId
    };
    String? pesananAsal(HutangPiutangEntity hp) {
      if (hp.id.startsWith('HTG-REFUND-')) {
        return hp.id.substring('HTG-REFUND-'.length);
      }
      if (hp.id.startsWith('HTG-RETUR-')) {
        return db
            .store.returBarangs[hp.id.substring('HTG-RETUR-'.length)]?.invoiceIdAsal;
      }
      if (hp.id.startsWith('HTG-LEBIH-')) {
        return invoicePerPayment[hp.id.substring('HTG-LEBIH-'.length)];
      }
      return null;
    }

    final out = <(HutangPiutangEntity, double)>[];
    for (final hp in db.store.hutangPiutangs.values) {
      if (hp.tipe != 'HUTANG' || hp.status != 'Belum Lunas') continue;
      if (!PREFIX_KREDIT_CUSTOMER.any((p) => hp.id.startsWith(p))) continue;
      final asalId = pesananAsal(hp);
      final asal = asalId != null ? db.store.invoices[asalId] : null;
      final match = (hp.pihakId != null && hp.pihakId!.isNotEmpty)
          ? hp.pihakId == customerId
          : (asal != null
              ? asal.customerId == customerId
              : hp.pihak.toLowerCase() == nama.toLowerCase());
      if (!match) continue;
      final sisa = hp.nominal - _getPaidForHutangPiutang(hp.id);
      if (sisa > 0.5) out.add((hp, sisa));
    }
    return out;
  }

  Future<double> kreditReturCustomer(String customerId) async {
    return _kreditReturTerbuka(customerId)
        .fold<double>(0.0, (s, x) => s + x.$2);
  }

  Future<double> pakaiKreditRetur(String invoiceId) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) throw ArgumentError('Pesanan tidak ditemukan');
    if (inv.statusApproval != 'Disetujui' ||
        inv.statusPesanan.toLowerCase() == 'batal') {
      throw ArgumentError(
          'Kredit hanya bisa dipakai untuk pesanan yang sudah disetujui');
    }
    double sisaTagihan = inv.totalAkhir -
        db.store.payments.values
            .where((p) => p.invoiceId == invoiceId)
            .fold<double>(0.0, (s, p) => s + p.jumlah);
    double dipakai = 0.0;
    for (final (kredit, sisaKredit) in _kreditReturTerbuka(inv.customerId)) {
      if (sisaTagihan <= 0.5) break;
      final pakai = math.min(sisaKredit, sisaTagihan);
      final baru = kredit.copyWith(
        nominal: kredit.nominal - pakai,
        keterangan:
            '${kredit.keterangan} • dipotong ${Formatters.formatRupiah(pakai)} ke ${inv.nomorInvoice}',
        status: (sisaKredit - pakai <= 0.5) ? 'Lunas' : kredit.status,
      );
      db.store.hutangPiutangs[baru.id] = baru;
      dipakai += pakai;
      sisaTagihan -= pakai;
    }
    if (dipakai <= 0.0) return 0.0;
    final pembayaran = PaymentEntity(
      id: 'PAY-${DateTime.now().millisecondsSinceEpoch}-${_nextSeq()}-KREDIT',
      invoiceId: invoiceId,
      tanggal: Formatters.getCurrentDateStr(),
      jumlah: dipakai,
      metode: METODE_KREDIT_RETUR,
      catatan: 'Potong kredit retur',
    );
    db.store.payments[pembayaran.id] = pembayaran;

    final totalPaid = db.store.payments.values
        .where((p) => p.invoiceId == invoiceId)
        .fold<double>(0.0, (s, p) => s + p.jumlah);
    final newRemaining = math.max(0.0, inv.totalAkhir - totalPaid);
    db.store.invoices[invoiceId] = inv.copyWith(
      remainingAmount: newRemaining,
      statusPesanan: statusSetelahBayar(inv.statusPesanan, sisa: newRemaining, dibayar: totalPaid),
    );
    await _mulaiProduksiJikaSiap(invoiceId);
    _catatFeeMarketing(invoiceId);
    return dipakai;
  }

  Future<void> deleteReturBarang(ReturBarangEntity retur) async {
    if (db.store.returBarangs[retur.id]?.status.toLowerCase() == 'selesai') {
      throw StateError(
          'Retur yang sudah selesai tidak bisa dihapus karena stok dan tagihannya sudah disesuaikan.');
    }
    db.store.returBarangs.remove(retur.id);
  }

  // ----------------------------------------------------
  // 17. REKONSILIASI BANK (PERSISTENT MUTASI BANK)
  // Dipindahkan ke lib/core/mutasi_bank.dart
  // ----------------------------------------------------

  static String? kataKunciMutasi(String keterangan) => kataKunciMutasiBank(keterangan);
  void cekPeriode(String tanggal) => _cekPeriode(tanggal);

  Map<String, String> get kategoriBeban => bacaKategoriBeban(db.store.companyProfile?.kategoriBeban);

  Future<void> simpanKategoriBeban(Map<String, String> m) async {
    if (m.keys.any((k) => k.trim().isEmpty)) throw ArgumentError('Nama kategori tidak boleh kosong.');
    final teks = tulisKategoriBeban(m);
    final p = db.store.companyProfile ?? const CompanyProfileEntity();
    await saveCompanyProfile(p.copyWith(
      kategoriBeban: teks == KATEGORI_BEBAN_BAWAAN ? '' : teks,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    ));
  }

  // ----------------------------------------------------
  // FUNGSI KOMPATIBILITAS TAMBAHAN
  // ----------------------------------------------------

  Future<({double hpp, String asal, List<({StockBatchEntity batch, int qty})> rincian, int defisit})?> recordReturBarang({
    required String kodeBarang,
    required int qty,
    required bool isCustomerRetur,
    required String alasan,
    String referensiDoc = '',
  }) async {
    final prod = db.store.products[kodeBarang];
    if (prod == null) {
      throw ArgumentError('Barang dengan kode $kodeBarang tidak ditemukan!');
    }
    final newStock = isCustomerRetur ? prod.stockQty + qty : prod.stockQty - qty;
    if (newStock < 0) {
      throw ArgumentError('Stok tidak mencukupi untuk retur ke supplier!');
    }
    db.store.products[kodeBarang] = prod.copyWith(stockQty: newStock);
    // Batch FIFO ikut berubah supaya isi batch tetap sama dengan stok (sebelumnya hanya stockQty).
    var modal = prod.hargaBeli;
    ({double hpp, String asal, List<({StockBatchEntity batch, int qty})> rincian, int defisit})? fifoResult;
    if (isCustomerRetur) {
      await recordIncomingStockBatch(kodeBarang: kodeBarang, qty: qty, hppSatuan: modal, noPoOrRef: 'RETUR CUSTOMER');
    } else {
      final fifo = await ambilStokFifo(kodeBarang, qty);
      if (fifo.hpp > 0.0) modal = fifo.hpp;
      fifoResult = fifo;
    }

    final tipeStr = isCustomerRetur ? 'RETUR_MASUK' : 'RETUR_KELUAR';
    final refStr = referensiDoc.trim().isEmpty
        ? (isCustomerRetur ? 'Retur Customer' : 'Retur Supplier')
        : referensiDoc.trim();

    final movement = StockMovementEntity(
      id: db.nextMovementId(),
      tanggal: Formatters.getCurrentDateTimeStr(),
      kodeBarang: kodeBarang,
      tipe: tipeStr,
      qty: qty,
      referensi: refStr,
      saldoSetelah: newStock,
      catatan: alasan,
      kategoriKeluarManual: !isCustomerRetur ? 'RETUR_KE_SUPPLIER' : null,
      hargaSatuan: modal,
    );
    db.stockMovements.add(movement);

    logActivity(
      tipe: 'RETUR',
      judul: isCustomerRetur ? 'Retur Masuk Customer' : 'Retur Keluar Supplier',
      deskripsi:
          '$kodeBarang (${prod.namaBarang}) sejumlah $qty PCS. Saldo: $newStock PCS. Alasan: $alasan',
      refId: kodeBarang,
    );
    return fifoResult;
  }

  Future<void> recordExpense({
    required String tanggal,
    required String kategori,
    required double jumlah,
    required String keterangan,
  }) async {
    final expense = ExpenseEntity(
      id: 'EXP-${DateTime.now().millisecondsSinceEpoch}',
      tanggal: tanggal.isEmpty ? Formatters.getCurrentDateStr() : tanggal,
      kategori: kategori,
      jumlah: jumlah,
      keterangan: keterangan,
    );
    db.expenses[expense.id] = expense;
  }

  Future<void> updateOrderStatus(String invoiceId, String status) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) return;
    db.store.invoices[invoiceId] = inv.copyWith(statusPesanan: status);
  }

  Future<void> updateSuratJalanStatus(String id, String status) async {
    final sj = db.store.suratJalans[id];
    if (sj == null) return;
    final updated = sj.copyWith(catatan: status);
    db.store.suratJalans[id] = updated;
    logActivity(
      tipe: 'DELIVERY',
      judul: 'Status SJ: $status',
      deskripsi: '${sj.nomorSuratJalan} -> $status',
      refId: id,
    );
  }

  Future<void> updateInvoiceDeadline(String invoiceId, String deadlineTanggal) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) return;
    final due = DateTime.tryParse(deadlineTanggal)?.millisecondsSinceEpoch;
    db.store.invoices[invoiceId] = inv.copyWith(
      deadlineTanggal: deadlineTanggal,
      dueDate: due,
    );
  }

  Future<void> reorderProductionTasks(List<ProductionTaskEntity> tasks) async {
    for (var i = 0; i < tasks.length; i++) {
      final t = tasks[i];
      final current = db.store.productionTasks[t.id];
      if (current != null) {
        db.store.productionTasks[t.id] = current.copyWith(orderIndex: i + 1);
      }
    }
  }

  /// Label urgensi dari sisa waktu (slack): jam kerja tersedia sampai deadline dikurangi jam kerja tugas.
  /// Telat < 0, Urgent ≤ 1 hari kerja (atau ditandai Urgent), Segera ≤ 3 hari kerja, selebihnya Normal.
  String labelUrgensi(JadwalTask j, JadwalAturan a, {DateTime? sekarang}) {
    if (j.rencana.telat) return 'Telat';
    if (j.task.urgency == 'Urgent') return 'Urgent';
    final dl = batasProduksi(j.task, a);
    if (dl == null) return 'Normal';
    final slack = JadwalProduksi.jamKerjaAntara(sekarang ?? DateTime.now(), dl, a) - j.jam;
    final hari = a.jamKerjaPerHari <= 0 ? 7.0 : a.jamKerjaPerHari;
    if (slack < 0) return 'Telat';
    if (slack <= hari) return 'Urgent';
    if (slack <= hari * 3) return 'Segera';
    return 'Normal';
  }

  /// Taruh tugas di slot pilihan admin (dikunci, tidak digeser jadwal otomatis). null = kembali ke antrean otomatis.
  Future<void> kunciSlotTugas(String taskId, DateTime? mulai) async {
    final t = db.store.productionTasks[taskId];
    if (t == null) return;
    final teks = mulai == null
        ? null
        : '${mulai.year}-${mulai.month.toString().padLeft(2, '0')}-${mulai.day.toString().padLeft(2, '0')} '
            '${mulai.hour.toString().padLeft(2, '0')}:${mulai.minute.toString().padLeft(2, '0')}';
    db.store.productionTasks[taskId] = t.copyWith(slotKunci: teks);
    logActivity(
      tipe: 'PRODUCTION',
      judul: mulai == null ? 'Slot dilepas' : 'Slot dikunci',
      deskripsi: mulai == null ? 'Task ${t.nomorTask} kembali ke antrean otomatis' : 'Task ${t.nomorTask} dijadwalkan mulai $teks',
      refId: taskId,
    );
  }

  /// Kendala (mesin rusak, emulsi belum kering, bahan belum datang): tugas keluar dari jadwal sampai dilanjutkan.
  Future<void> tandaiKendala(String taskId, String alasan) async {
    final t = db.store.productionTasks[taskId];
    if (t == null) return;
    if (alasan.trim().isEmpty) throw ArgumentError('Pilih alasan kendala.');
    db.store.productionTasks[taskId] = t.copyWith(status: 'Terkendala', alasanKendala: alasan.trim(), slotKunci: null);
    logActivity(tipe: 'PRODUCTION', judul: 'Produksi terkendala', deskripsi: '${t.nomorTask}: ${alasan.trim()}', refId: taskId);
  }

  Future<void> lanjutkanTugas(String taskId) async {
    final t = db.store.productionTasks[taskId];
    if (t == null || t.status != 'Terkendala') return;
    db.store.productionTasks[taskId] = t.copyWith(status: t.mulaiTimestamp != null ? 'Proses' : 'Menunggu');
    logActivity(tipe: 'PRODUCTION', judul: 'Produksi dilanjutkan', deskripsi: '${t.nomorTask} kembali ke antrean', refId: taskId);
  }

  /// Belum selesai hari ini: catat jumlah yang sudah jadi; sisanya dijadwalkan ulang di slot berikutnya.
  Future<void> catatProgresTugas(String taskId, int qtyJadi) async {
    final t = db.store.productionTasks[taskId];
    if (t == null) return;
    if (qtyJadi < 0 || qtyJadi >= t.qtyTarget) {
      throw ArgumentError('Jumlah jadi harus 0 sampai kurang dari ${t.qtyTarget}. Kalau sudah semua, tekan Selesai.');
    }
    db.store.productionTasks[taskId] = t.copyWith(qtyJadi: qtyJadi);
    logActivity(tipe: 'PRODUCTION', judul: 'Progres produksi', deskripsi: '${t.nomorTask}: $qtyJadi dari ${t.qtyTarget} jadi', refId: taskId);
  }

  Future<void> updateProductionTaskUrgency(String taskId, String urgency) async {
    final task = db.store.productionTasks[taskId];
    if (task == null) return;
    final updated = task.copyWith(urgency: urgency);
    db.store.productionTasks[taskId] = updated;
    logActivity(
      tipe: 'PRODUCTION',
      judul: 'Urgensi Produksi: $urgency',
      deskripsi: 'Task ${task.nomorTask} diubah urgensinya menjadi $urgency',
      refId: taskId,
    );
  }

  Future<void> deleteCompletedInvoice(String invoiceId) async {
    final inv = db.store.invoices[invoiceId];
    if (inv == null) return;
    // Riwayat uang tidak boleh hilang (Odoo: invoice terposting tidak bisa dihapus).
    if (db.store.payments.values.any((p) => p.invoiceId == invoiceId) ||
        db.store.cashflowTransactions.values.any((t) => t.invoiceId == invoiceId)) {
      throw StateError('Invoice ${inv.nomorInvoice} punya catatan pembayaran/kas, jadi tidak bisa dihapus. Simpan di arsip.');
    }
    final itemIds = db.store.invoiceItems.values
        .where((i) => i.invoiceId == invoiceId)
        .map((i) => i.id)
        .toList();
    for (final id in itemIds) {
      db.store.invoiceItems.remove(id);
    }
    final paymentIds = db.store.payments.values
        .where((p) => p.invoiceId == invoiceId)
        .map((p) => p.id)
        .toList();
    for (final id in paymentIds) {
      db.store.payments.remove(id);
    }
    final txIds = db.store.cashflowTransactions.values
        .where((t) => t.invoiceId == invoiceId)
        .map((t) => t.id)
        .toList();
    for (final id in txIds) {
      db.store.cashflowTransactions.remove(id);
    }
    db.store.invoices.remove(invoiceId);
    logActivity(
      tipe: 'INVOICE',
      judul: 'Invoice Selesai Dihapus',
      deskripsi: 'Invoice ${inv.nomorInvoice} telah dihapus permanen dari arsip.',
      refId: invoiceId,
    );
  }

  Future<void> ensureDefaultCategories() async {
    final existing = db.masterLookups.where((l) => l.kategori == 'KATEGORI').toList();
    if (existing.isEmpty) {
      db.masterLookups.add(MasterLookupEntity(
        id: db.nextLookupId(),
        kategori: 'KATEGORI',
        nama: 'Body Wadah',
      ));
      db.masterLookups.add(MasterLookupEntity(
        id: db.nextLookupId(),
        kategori: 'KATEGORI',
        nama: 'Tutup Lid',
      ));
    }
  }

  Future<void> setInitialBalance(double amount, String tanggal) async {
    final initial = InitialBalanceEntity(
      id: 1,
      tanggal: tanggal.isEmpty ? Formatters.getCurrentDateStr() : tanggal,
      jumlah: amount,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    db.initialBalances[1.toString()] = initial;
    logActivity(
      tipe: 'CASHFLOW',
      judul: 'Saldo Awal Diperbarui',
      deskripsi: 'Saldo awal kas disetel menjadi ${Formatters.formatRupiah(amount)}',
      refId: 'initial_balance',
    );
  }

  InvoiceEntity? getInvoiceById(String id) => db.store.invoices[id];

  InitialBalanceEntity? getInitialBalance() => db.initialBalances[1.toString()];

  List<ExpenseEntity> getAllExpenses() => db.expenses.values.toList()
    ..sort((a, b) => b.tanggal.compareTo(a.tanggal));

  List<CashflowCategoryEntity> getAllCashflowCategories() =>
      db.cashflowCategories.values.toList()..sort((a, b) => a.nama.compareTo(b.nama));

  Future<void> saveCashflowCategory(CashflowCategoryEntity cat) async {
    db.cashflowCategories[cat.id] = cat;
  }

  Future<void> deleteCashflowCategory(String id) async {
    db.cashflowCategories.remove(id);
  }
}

/// Rincian gaji satu karyawan satu periode (slip gaji).
class RincianGaji {
  RincianGaji({
    required this.karyawan,
    required this.periode,
    required this.labelPeriode,
    required this.hari,
    required this.pokok,
    required this.ketPokok,
    this.tunjangan = 0,
    this.lembur = 0,
    this.bonus = 0,
    this.potongan = 0,
  });

  final KaryawanEntity karyawan;
  final String periode, labelPeriode, ketPokok;
  final int hari;
  final double pokok, tunjangan, lembur, bonus, potongan;
  double kasbon = 0;

  /// Total gaji (beban usaha): pokok + tunjangan + lembur + bonus − potongan.
  double get bruto => pokok + tunjangan + lembur + bonus - potongan;

  /// Uang yang diterima karyawan setelah potong kasbon.
  double get dibayar => bruto - kasbon;

  String get ref => 'GAJI-$periode-${karyawan.id}';

  String get ringkas {
    String r(double v) => Formatters.formatRupiah(v);
    return [
      'Gaji ${karyawan.nama} $labelPeriode: pokok ${r(pokok)} ($ketPokok)',
      if (tunjangan > 0) 'tunjangan ${r(tunjangan)}',
      if (lembur > 0) 'lembur ${r(lembur)}',
      if (bonus > 0) 'bonus ${r(bonus)}',
      if (potongan > 0) 'potongan −${r(potongan)}',
      'total ${r(bruto)}',
      if (kasbon > 0) 'potong kasbon −${r(kasbon)}',
      'diterima ${r(dibayar)}',
    ].join(' · ');
  }

  String teksSlip(String namaUsaha) {
    String r(double v) => Formatters.formatRupiah(v);
    return [
      '*SLIP GAJI · $namaUsaha*',
      'Nama: ${karyawan.nama} (${karyawan.peran})',
      'Periode: $labelPeriode',
      '',
      'Pokok ($ketPokok): ${r(pokok)}',
      if (tunjangan > 0) 'Tunjangan: ${r(tunjangan)}',
      if (lembur > 0) 'Lembur: ${r(lembur)}',
      if (bonus > 0) 'Bonus: ${r(bonus)}',
      if (potongan > 0) 'Potongan: −${r(potongan)}',
      '*Total gaji: ${r(bruto)}*',
      if (kasbon > 0) 'Potong kasbon: −${r(kasbon)}',
      '*Diterima: ${r(dibayar)}*',
    ].join('\n');
  }
}
