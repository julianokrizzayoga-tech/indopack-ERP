// Terima barang dari PO: urutan sama dengan RestockScreen.kt (konfirmasi masuk).
import 'dart:math' as math;
import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'firestore_sync_manager.dart';
import 'helpers.dart' show Formatters;
import 'indopack_repository.dart';
import 'payment_methods.dart';
import 'tutup_buku.dart' show pastikanPeriodeTerbuka;

class BarisTerima {
  const BarisTerima(
    this.item,
    this.baik, {
    this.reject = 0,
    this.alasanReject = const [],
    this.perbaruiPenawaran = false,
    this.ongkirManual,
  });
  final PurchaseOrderItemEntity item;
  final int baik;
  final int reject;
  final List<String> alasanReject;
  final bool perbaruiPenawaran;
  final double? ongkirManual;
}

/// Alokasi ongkir per baris barang:
/// - Jika [manual] atau `b.ongkirManual` diisi, memakai angka manual per baris dan memvalidasi totalnya = [ongkir].
/// - Jika tidak, memakai metode sisa terbesar (Largest Remainder Method / Hare-Niemeyer)
///   secara proporsional nilai barang (atau rata per pcs jika [rataPerPcs] true).
List<double> alokasiOngkirBaris(
  List<BarisTerima> baris,
  double ongkir, {
  bool rataPerPcs = false,
  List<double>? manual,
}) {
  if (baris.isEmpty || ongkir <= 0) {
    return List<double>.filled(baris.length, 0.0);
  }
  final pakaiManual = manual != null || baris.any((b) => b.ongkirManual != null);
  if (pakaiManual) {
    final m = manual ?? [for (final b in baris) b.ongkirManual ?? 0.0];
    if (m.length != baris.length) {
      throw ArgumentError('Jumlah alokasi ongkir manual (${m.length}) harus sama dengan jumlah baris (${baris.length}).');
    }
    final hasil = <double>[
      for (var i = 0; i < baris.length; i++)
        if (m[i] < 0)
          throw ArgumentError('Ongkir manual tidak boleh negatif')
        else
          baris[i].baik > 0 ? m[i].roundToDouble() : 0.0,
    ];
    final jumlahManual = hasil.fold<double>(0.0, (a, b) => a + b);
    if ((jumlahManual - ongkir.roundToDouble()).abs() > 1.0) {
      throw ArgumentError(
        'Total ongkir manual ($jumlahManual) harus sama dengan ongkir PO (${ongkir.roundToDouble()}).',
      );
    }
    return hasil;
  }
  final nilai = baris.fold<double>(0.0, (a, b) => a + (b.baik > 0 ? b.baik * b.item.hargaSatuan : 0.0));
  final bobot = <double>[
    for (final b in baris)
      if (b.baik <= 0)
        0.0
      else if (rataPerPcs || nilai <= 0)
        b.baik.toDouble()
      else
        b.baik * b.item.hargaSatuan,
  ];
  final totalBobot = bobot.fold<double>(0.0, (a, b) => a + b);
  if (totalBobot <= 0) {
    return List<double>.filled(baris.length, 0.0);
  }

  final totalBulat = ongkir.round();
  final dasar = List<int>.filled(baris.length, 0);
  final sisaPecahan = List<double>.filled(baris.length, 0.0);
  final indeksAktif = <int>[];
  var terpakai = 0;

  for (var i = 0; i < baris.length; i++) {
    if (bobot[i] <= 0) continue;
    final kuota = (totalBulat * bobot[i]) / totalBobot;
    final lantai = kuota.floor();
    dasar[i] = lantai;
    sisaPecahan[i] = kuota - lantai;
    terpakai += lantai;
    indeksAktif.add(i);
  }

  final sisaRupiah = totalBulat - terpakai;
  indeksAktif.sort((a, b) {
    final cmp = sisaPecahan[b].compareTo(sisaPecahan[a]);
    return cmp != 0 ? cmp : a.compareTo(b);
  });
  for (var i = 0; i < sisaRupiah && i < indeksAktif.length; i++) {
    dasar[indeksAktif[i]] += 1;
  }

  return [for (final x in dasar) x.toDouble()];
}

/// Total qty yang sudah diproses diterima (baik + reject QC) per kodeBarang untuk PO tertentu.
Map<String, int> qtyDiterimaPo(IndopackRepository r, PurchaseOrderEntity po) {
  final hasil = <String, int>{};
  final ref = 'Ref: ${po.nomorPO}';
  final rejRe = RegExp(r'Reject QC (\d+)');
  for (final m in r.db.stockMovements) {
    if (m.tipe == 'MASUK' && (m.catatan ?? '').contains(ref)) {
      final rejMatch = rejRe.firstMatch(m.catatan ?? '');
      final rej = int.tryParse(rejMatch?.group(1) ?? '') ?? 0;
      hasil[m.kodeBarang] = (hasil[m.kodeBarang] ?? 0) + m.qty + rej;
    }
  }
  return hasil;
}

/// 1) barang baik masuk stok (catatan "Ref: nomor PO", modal = harga + ongkir pabrik per pcs),
/// 2) tempo → hutang "Menunggu Faktur" (langsung lengkap bila [nomorFaktur] diisi); tunai → kas keluar,
/// 3) ongkir pabrik → kas keluar sendiri (dibayar ke ekspedisi, bukan supplier), 4) PO jadi Parsial / Diterima.
Future<void> terimaPo(
  IndopackRepository r, {
  required PurchaseOrderEntity po,
  required String supplier,
  required List<BarisTerima> baris,
  double ongkir = 0,
  bool ongkirRataPerPcs = false,
  bool tempo = true,
  bool prepaid = false,
  String? nomorFaktur,
  String? perkiraanFaktur,
  PaymentMethod? rekening,
  String? penerima,
  String? foto,
  String? tanggal,
  double ppn = 0,
}) async {
  final tgl = tanggal ?? Formatters.getCurrentDateStr();
  final totalBaik = baris.fold(0, (a, b) => a + b.baik);
  if (totalBaik <= 0) throw ArgumentError('Isi jumlah barang yang diterima.');

  // Validasi atomik T31 (D5) SEBELUM menulis apa pun:
  // 1. Periode tutup buku
  pastikanPeriodeTerbuka(tgl, await r.tanggalTutupBuku());

  // 2. Supplier
  final supId = r.idSupplierDari(po.supplierId.isNotEmpty ? po.supplierId : supplier);
  final supNama = r.db.store.suppliers[supId]?.nama ?? supplier;
  if (supNama.trim().isEmpty) throw ArgumentError('Pilih supplier untuk PO ini.');

  // 3. Faktur ganda
  if (!prepaid && tempo && (nomorFaktur ?? '').isNotEmpty) {
    r.pastikanFakturBelumAda(supId, nomorFaktur!);
  }

  // 4. Barang ada di master
  for (final b in baris.where((b) => b.baik > 0)) {
    if (!r.db.store.products.containsKey(b.item.kodeBarang)) {
      throw ArgumentError('Barang dengan kode "${b.item.kodeBarang}" tidak ditemukan di master.');
    }
  }

  final nilai = baris.fold(0.0, (a, b) => a + b.baik * b.item.hargaSatuan);
  final now = DateTime.now().millisecondsSinceEpoch;
  final tunai = rekening?.tunai ?? false;

  if (!prepaid && tempo && (nilai + ppn) <= 0.0) {
    throw ArgumentError('Nominal utang harus lebih dari 0');
  }

  // H9 (P2-9): Alokasi ongkir pabrik per baris memakai Largest Remainder Method agar jumlah alokasi tepat = ongkir.
  final alokasiOngkir = alokasiOngkirBaris(baris, ongkir, rataPerPcs: ongkirRataPerPcs);

  final productsToCommit = <ProductEntity>[];
  final batchesToCommit = <StockBatchEntity>[];
  final movementsToCommit = <StockMovementEntity>[];
  final priceHistoriesToCommit = <PriceHistoryEntity>[];
  final penawaranToCommit = <PenawaranSupplierEntity>[];

  final nowDt = DateTime.now();
  final tglDt = DateTime.tryParse(normalTanggal(tgl));
  final waktu = tglDt == null ? nowDt : DateTime(tglDt.year, tglDt.month, tglDt.day, nowDt.hour, nowDt.minute, nowDt.second);
  final waktuStr = tglDt == null
      ? Formatters.getCurrentDateTimeStr()
      : '${normalTanggal(tgl)} ${nowDt.hour.toString().padLeft(2, '0')}:${nowDt.minute.toString().padLeft(2, '0')}:${nowDt.second.toString().padLeft(2, '0')}';

  var nextMovementId = r.db.nextMovementId();

  for (var idx = 0; idx < baris.length; idx++) {
    final b = baris[idx];
    if (b.baik <= 0) continue;
    final p = r.db.store.products[b.item.kodeBarang]!;
    final perPcs = alokasiOngkir[idx] / b.baik;
    final finalHarga = b.item.hargaSatuan + perPcs;
    final newStock = p.stockQty + b.baik;
    final baru = finalHarga;
    final gantiHargaBeli = baru > 0 && (p.hargaBeli - baru).abs() >= 0.01;
    final newHargaBeli = gantiHargaBeli ? baru : p.hargaBeli;

    final updatedP = p.copyWith(
      stockQty: newStock,
      hargaBeli: newHargaBeli,
      updatedAt: now,
    );
    productsToCommit.add(updatedP);

    if (gantiHargaBeli) {
      priceHistoriesToCommit.add(PriceHistoryEntity(
        id: r.db.priceHistories.length + priceHistoriesToCommit.length + 1,
        kodeBarang: p.kodeBarang,
        jenis: 'BELI',
        hargaLama: p.hargaBeli,
        hargaBaru: baru,
        tanggal: tgl,
        sumber: 'PO ${po.nomorPO}',
      ));
    }

    final catatan = [
      'Restock Masuk',
      'Supplier: $supNama',
      'Ref: ${po.nomorPO}',
      if (penerima != null) 'Penerima: $penerima',
      if (b.reject > 0) 'Reject QC ${b.reject}${b.alasanReject.isEmpty ? '' : ' (${b.alasanReject.join(', ')})'}',
    ].join(' | ');

    movementsToCommit.add(StockMovementEntity(
      id: nextMovementId++,
      tanggal: waktuStr,
      kodeBarang: b.item.kodeBarang,
      tipe: 'MASUK',
      qty: b.baik,
      referensi: 'Restock Manual',
      saldoSetelah: newStock,
      catatan: catatan,
      supplierId: supId,
      hargaSatuan: finalHarga,
      fotoLampiranPath: foto,
    ));

    final batchId = 'BATCH-$now-${IndopackRepository.nextSeq()}';
    batchesToCommit.add(StockBatchEntity(
      id: batchId,
      kodeBarang: b.item.kodeBarang,
      noPoPabrik: po.nomorPO,
      supplierId: supId,
      tanggalMasuk: waktu.millisecondsSinceEpoch,
      qtyMasuk: b.baik,
      qtyTersisa: b.baik,
      tersisaTersinkron: b.baik,
      hargaBeliPabrik: finalHarga,
    ));

    final pnw = r.penawaranBerlaku(supId, b.item.kodeBarang, qty: b.item.qty, hariIni: tgl) ??
        r.penawaranBerlaku(supId, b.item.kodeBarang, hariIni: tgl);
    if (pnw == null || (b.perbaruiPenawaran && (pnw.harga - b.item.hargaSatuan).abs() >= 0.01)) {
      final lama = r.db.store.penawaranSuppliers.values
          .where((p) {
            final pSupId = p.supplierId.isNotEmpty ? p.supplierId : r.idSupplierDari(p.supplier);
            return (pSupId == supId || p.supplier.trim().toLowerCase() == supNama.trim().toLowerCase()) &&
                p.kodeBarang == b.item.kodeBarang;
          })
          .fold<PenawaranSupplierEntity?>(null, (a, p) => a == null || p.berlakuSampai.compareTo(a.berlakuSampai) > 0 ? p : a);
      final sampai = DateTime.parse(normalTanggal(tgl)).add(const Duration(days: 30));
      final berlaku = lama != null && lama.berlakuSampai.compareTo(tgl) >= 0 ? lama.berlakuSampai : IndopackRepository.isoTanggal(sampai);
      penawaranToCommit.add(PenawaranSupplierEntity(
        id: lama?.id ?? 'PNW-$now-${b.item.kodeBarang}',
        supplierId: supId,
        supplier: supNama,
        kodeBarang: b.item.kodeBarang,
        harga: b.item.hargaSatuan,
        minQty: lama?.minQty ?? 0,
        berlakuSampai: berlaku,
        catatan: [if ((lama?.catatan ?? '').isNotEmpty) lama!.catatan!, 'Harga dari barang masuk $tgl'].join(' · '),
        tanggal: tgl,
        leadTimeHari: lama?.leadTimeHari ?? 0,
      ));
    }
  }

  HutangPiutangEntity? hutangToCommit;
  if (!prepaid && tempo) {
    final termin = r.db.store.suppliers[supId]?.terminHari ?? 30;
    var h = HutangPiutangEntity(
      id: 'HTG-$now-${IndopackRepository.nextSeq()}',
      tipe: 'HUTANG',
      pihak: supNama,
      pihakId: supId,
      keterangan: 'Pembelian barang (Ref: ${po.nomorPO.trim().isEmpty ? "-" : po.nomorPO})',
      nominal: nilai + ppn,
      tanggal: tgl,
      jatuhTempo: r.hitungJatuhTempo(perkiraanFaktur ?? tgl, termin),
      status: 'Belum Lunas',
      statusFaktur: 'MENUNGGU',
      perkiraanFaktur: perkiraanFaktur,
      poId: po.id,
      ppn: ppn > 0 ? ppn : 0.0,
    );
    if (nomorFaktur != null && nomorFaktur.isNotEmpty) {
      h = h.copyWith(
        nomorFaktur: nomorFaktur.trim(),
        tanggalFaktur: tgl,
        jatuhTempo: r.hitungJatuhTempo(tgl, termin),
        statusFaktur: 'LENGKAP',
      );
    }
    hutangToCommit = h;
  }

  CashflowTransactionEntity? cashflowBeliToCommit;
  if (!prepaid && !tempo) {
    cashflowBeliToCommit = CashflowTransactionEntity(
      id: 'CSH-BELI-${po.id}-$now',
      tanggal: tgl,
      timestamp: now,
      nominal: nilai + ppn,
      ppn: ppn,
      kategori: 'Pembelian Stok / Kulakan',
      tipe: 'KELUAR',
      metodePembayaran: tunai ? 'Kas Tunai' : 'Transfer Bank',
      sumberDana: rekening?.nama,
      keterangan: 'Pembelian Stok: $supNama (Ref: ${po.nomorPO})',
      referensiTransaksi: po.nomorPO,
      createdAt: now,
    );
  }

  CashflowTransactionEntity? cashflowOngkirToCommit;
  if (ongkir > 0) {
    cashflowOngkirToCommit = CashflowTransactionEntity(
      id: 'CSH-ONGKIRPO-${po.id}-$now',
      tanggal: tgl,
      timestamp: now,
      nominal: ongkir,
      kategori: 'Ongkir Pembelian',
      tipe: 'KELUAR',
      metodePembayaran: tunai ? 'Kas Tunai' : 'Transfer Bank',
      sumberDana: rekening?.nama,
      keterangan: 'Ongkir ekspedisi barang masuk (Ref: ${po.nomorPO})',
      referensiTransaksi: po.nomorPO,
      createdAt: now,
    );
  }

  final poItems = r.db.store.getPoItems(po.id);
  final sudahMasuk = qtyDiterimaPo(r, po);
  for (final b in baris) {
    if (b.baik > 0 || b.reject > 0) {
      sudahMasuk[b.item.kodeBarang] = (sudahMasuk[b.item.kodeBarang] ?? 0) + b.baik + b.reject;
    }
  }
  final semuaLengkap = poItems.isEmpty ||
      poItems.every((it) => (sudahMasuk[it.kodeBarang] ?? 0) >= it.qty);

  final updatedPo = po.copyWith(
    status: semuaLengkap ? 'Diterima' : 'Parsial',
    diterimaTanggal: Formatters.getCurrentDateTimeStr(),
    ongkir: po.ongkir + math.max(0.0, ongkir),
  );

  // Tulis semua entitas sekaligus lewat satu WriteBatch ke Firestore
  await FirestoreSyncManager.commitBatch(
    products: productsToCommit,
    batches: batchesToCommit,
    hutang: hutangToCommit,
    cashflowBeli: cashflowBeliToCommit,
    cashflowOngkir: cashflowOngkirToCommit,
    po: updatedPo,
    poItems: poItems,
  );

  // Terapkan ke memori lokal setelah WriteBatch berhasil
  for (final p in productsToCommit) {
    r.db.store.products[p.kodeBarang] = p;
    r.logActivity(
      tipe: 'PRODUCT',
      judul: 'Stok Diperbarui via PO',
      deskripsi: 'Kode: ${p.kodeBarang} - ${p.namaBarang} (Stok: ${p.stockQty})',
      refId: p.kodeBarang,
    );
  }
  r.db.stockBatches.addAll(batchesToCommit);
  r.db.stockMovements.addAll(movementsToCommit);
  r.db.priceHistories.addAll(priceHistoriesToCommit);
  for (final pnw in penawaranToCommit) {
    r.db.store.penawaranSuppliers[pnw.id] = pnw;
  }
  if (hutangToCommit != null) {
    r.db.store.hutangPiutangs[hutangToCommit.id] = hutangToCommit;
  }
  if (cashflowBeliToCommit != null) {
    r.db.store.cashflowTransactions[cashflowBeliToCommit.id] = cashflowBeliToCommit;
  }
  if (cashflowOngkirToCommit != null) {
    r.db.store.cashflowTransactions[cashflowOngkirToCommit.id] = cashflowOngkirToCommit;
  }
  r.db.store.purchaseOrders[po.id] = updatedPo;
  final oldHutangId = 'HTG-PO-${po.id}';
  if (r.db.store.hutangPiutangs.containsKey(oldHutangId) &&
      r.getPaidForHutangPiutang(oldHutangId) <= 0.0) {
    r.db.store.hutangPiutangs.remove(oldHutangId);
  }
}

/// Satu baris barang masuk tanpa PO.
class BarisMasuk {
  const BarisMasuk(this.kodeBarang, this.qty, this.harga, {this.perbaruiHargaBeli = false, this.perbaruiPenawaran = false});
  final String kodeBarang;
  final int qty;
  final double harga;
  final bool perbaruiHargaBeli;

  /// Opsi: harga nota ini jadi penawaran terbaru supplier (dipakai otomatis di PO berikutnya).
  final bool perbaruiPenawaran;
}

/// Barang masuk tanpa PO: port restockBatchDetailed + recordRestockFinancials di Kotlin.
/// [pembayaran]: 'TEMPO' = hutang supplier menunggu faktur, 'TUNAI' = kas keluar Pembelian Stok,
/// 'NONE' = hanya stok fisik (sampel, retur pengganti, konsinyasi).
Future<void> barangMasukManual(
  IndopackRepository r, {
  required List<BarisMasuk> baris,
  String supplier = '',
  String pembayaran = 'NONE',
  PaymentMethod? rekening,
  String referensi = '',
  String? foto,
  String? tanggal,
  double ppn = 0,
}) async {
  final isi = baris.where((b) => b.qty > 0).toList();
  if (isi.isEmpty) throw ArgumentError('Isi jumlah barang yang masuk.');
  final nama = supplier.trim();
  if (pembayaran == 'TEMPO' && nama.isEmpty) throw ArgumentError('Pilih supplier untuk dicatat sebagai hutang.');
  final supId = r.idSupplierDari(nama);
  final supNama = r.db.store.suppliers[supId]?.nama ?? nama;
  final tgl = tanggal ?? Formatters.getCurrentDateStr();
  final now = DateTime.now().millisecondsSinceEpoch;
  final ref = referensi.trim().isEmpty ? 'MASUK-$now' : referensi.trim();

  for (final b in isi) {
    await r.restockManual(
      kodeBarang: b.kodeBarang,
      qty: b.qty,
      tanggal: tgl,
      catatan: [
        'Barang masuk tanpa PO',
        if (supNama.isNotEmpty) 'Supplier: $supNama',
        'Ref: $ref',
        if (pembayaran == 'PREPAID') 'Sudah dibayar (Prepaid)',
        if (pembayaran == 'NONE') 'Tanpa pencatatan keuangan',
      ].join(' | '),
      hargaSatuan: b.harga,
      fotoLampiranPath: foto,
      supplierId: nama.isEmpty ? null : supId,
    );
    final p = r.db.store.products[b.kodeBarang];
    if (b.perbaruiHargaBeli && b.harga > 0 && p != null && p.hargaBeli != b.harga) {
      await r.saveProduct(p.copyWith(hargaBeli: b.harga), isNew: false);
    }
    if (b.perbaruiPenawaran && nama.isNotEmpty) await r.perbaruiPenawaranDariMasuk(supId, b.kodeBarang, b.harga, hariIni: tgl);
  }

  final nilai = isi.fold(0.0, (a, b) => a + b.qty * b.harga);
  if (nilai <= 0) return;
  if (pembayaran == 'TEMPO') {
    final h = await r.recordSupplierDebtOnReceipt(supId, nilai + ppn, tgl, ref);
    if (ppn > 0) await r.saveHutangPiutang(h.copyWith(ppn: ppn));
  } else if (pembayaran == 'TUNAI') {
    await r.recordManualCashflow(CashflowTransactionEntity(
      id: 'CSH-BELI-MANUAL-$now',
      tanggal: tgl,
      timestamp: now,
      nominal: nilai + ppn,
      ppn: ppn,
      kategori: 'Pembelian Stok / Kulakan',
      tipe: 'KELUAR',
      metodePembayaran: (rekening?.tunai ?? false) ? 'Kas Tunai' : 'Transfer Bank',
      sumberDana: rekening?.nama,
      keterangan: 'Pembelian Stok: ${supNama.isEmpty ? 'Supplier' : supNama} (Ref: $ref)',
      referensiTransaksi: ref,
      createdAt: now,
    ));
  }
}

/// Satu kedatangan barang untuk riwayat restock: mutasi MASUK dengan referensi, supplier, dan menit yang sama.
class PenerimaanBarang {
  PenerimaanBarang(this.waktu, this.referensi, this.supplierId, this.baris);
  final DateTime waktu;
  final String referensi;
  final String? supplierId;
  final List<StockMovementEntity> baris;

  int get totalQty => baris.fold(0, (a, m) => a + m.qty);
  double get nilai => baris.fold(0.0, (a, m) => a + m.qty * m.hargaSatuan);
  String? get foto => baris.map((m) => m.fotoLampiranPath ?? '').where((f) => f.isNotEmpty).firstOrNull;
}

/// Kelompokkan mutasi MASUK per kedatangan, terbaru dulu.
List<PenerimaanBarang> kelompokPenerimaan(Iterable<StockMovementEntity> mutasi) {
  DateTime waktu(StockMovementEntity m) =>
      m.timestamp > 0 ? DateTime.fromMillisecondsSinceEpoch(m.timestamp) : (DateTime.tryParse(m.tanggal.trim().replaceFirst(' ', 'T')) ?? DateTime(2000));
  final grup = <String, List<StockMovementEntity>>{};
  for (final m in mutasi.where((m) => m.tipe == 'MASUK')) {
    grup.putIfAbsent('${m.referensi}|${m.supplierId ?? ''}|${waktu(m).millisecondsSinceEpoch ~/ 60000}', () => []).add(m);
  }
  return [for (final l in grup.values) PenerimaanBarang(waktu(l.first), l.first.referensi, l.first.supplierId, l)]
    ..sort((a, b) => b.waktu.compareTo(a.waktu));
}
