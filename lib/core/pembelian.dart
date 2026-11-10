// Terima barang dari PO: urutan sama dengan RestockScreen.kt (konfirmasi masuk).
import 'entities.dart';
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
  });
  final PurchaseOrderItemEntity item;
  final int baik;
  final int reject;
  final List<String> alasanReject;
  final bool perbaruiPenawaran;
}

/// 1) barang baik masuk stok (catatan "Ref: nomor PO", modal = harga + ongkir pabrik per pcs),
/// 2) tempo → hutang "Menunggu Faktur" (langsung lengkap bila [nomorFaktur] diisi); tunai → kas keluar,
/// 3) ongkir pabrik → kas keluar sendiri (dibayar ke ekspedisi, bukan supplier), 4) PO jadi Diterima.
Future<void> terimaPo(
  IndopackRepository r, {
  required PurchaseOrderEntity po,
  required String supplier,
  required List<BarisTerima> baris,
  double ongkir = 0,
  bool ongkirRataPerPcs = false,
  bool tempo = true,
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
  if (tempo && (nomorFaktur ?? '').isNotEmpty) {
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

  // Snapshot sebelum menulis untuk rollback jika terjadi galat di tengah jalan
  final prevMovementsLength = r.db.stockMovements.length;
  final prevBatchesLength = r.db.stockBatches.length;
  final prevProducts = <String, ProductEntity>{
    for (final b in baris.where((b) => b.baik > 0))
      b.item.kodeBarang: r.db.store.products[b.item.kodeBarang]!,
  };
  final prevPenawaranValues = Map<String, PenawaranSupplierEntity>.from(r.db.store.penawaranSuppliers);
  final prevPriceHistoriesLength = r.db.priceHistories.length;
  final prevHutangKeys = r.db.store.hutangPiutangs.keys.toSet();
  final prevCashflowKeys = r.db.store.cashflowTransactions.keys.toSet();
  final prevPo = r.db.store.purchaseOrders[po.id];

  // Alokasi ongkir pabrik ke modal per pcs (ERPNext Landed Cost Voucher: Amount vs Rata per pcs)
  double ongkirPerPcsUntuk(BarisTerima b) {
    if (ongkir <= 0 || b.baik <= 0) return 0.0;
    if (ongkirRataPerPcs || nilai <= 0) {
      return ongkir / totalBaik;
    }
    return (b.item.hargaSatuan / nilai) * ongkir;
  }

  try {
    for (final b in baris.where((b) => b.baik > 0)) {
      final perPcs = ongkirPerPcsUntuk(b);
      await r.restockManual(
        kodeBarang: b.item.kodeBarang,
        qty: b.baik,
        tanggal: tgl,
        catatan: [
          'Restock Masuk',
          'Supplier: $supNama',
          'Ref: ${po.nomorPO}',
          if (penerima != null) 'Penerima: $penerima',
          if (b.reject > 0) 'Reject QC ${b.reject}${b.alasanReject.isEmpty ? '' : ' (${b.alasanReject.join(', ')})'}',
        ].join(' | '),
        hargaSatuan: b.item.hargaSatuan + perPcs,
        fotoLampiranPath: foto,
        supplierId: supId,
      );
    }
    // Harga beli master = modal barang masuk terbaru (harga PO + ongkir per pcs), seperti standard_price Odoo.
    // Dulu tetap harga lama, sehingga HPP invoice dan ACC margin memakai harga yang sudah tidak berlaku.
    for (final b in baris.where((b) => b.baik > 0)) {
      final p = r.db.store.products[b.item.kodeBarang];
      final perPcs = ongkirPerPcsUntuk(b);
      final baru = b.item.hargaSatuan + perPcs;
      if (p != null && baru > 0 && (p.hargaBeli - baru).abs() >= 0.01) {
        await r.saveProduct(p.copyWith(hargaBeli: baru), isNew: false, sumberHarga: 'PO ${po.nomorPO}');
      }
      // Penawaran supplier cara Odoo: jika belum ada penawaran berlaku, buat otomatis dari harga PO.
      // Jika harga PO berbeda dan ditandai perbaruiPenawaran, perbarui penawaran yang berlaku ke harga PO ini.
      final pnw = r.penawaranBerlaku(supId, b.item.kodeBarang, qty: b.item.qty, hariIni: tgl) ??
          r.penawaranBerlaku(supId, b.item.kodeBarang, hariIni: tgl);
      if (pnw == null) {
        await r.perbaruiPenawaranDariMasuk(supId, b.item.kodeBarang, b.item.hargaSatuan, hariIni: tgl);
      } else if (b.perbaruiPenawaran && (pnw.harga - b.item.hargaSatuan).abs() >= 0.01) {
        await r.perbaruiPenawaranDariMasuk(supId, b.item.kodeBarang, b.item.hargaSatuan, hariIni: tgl);
      }
    }
    if (tempo) {
      // PPN Masukan dari faktur supplier PKP: masuk ke hutang, dipisah ke akun PPN Masukan di jurnal.
      var h = await r.recordSupplierDebtOnReceipt(supId, nilai + ppn, tgl, po.nomorPO, po.id, perkiraanFaktur);
      if (ppn > 0) {
        h = h.copyWith(ppn: ppn);
        await r.saveHutangPiutang(h);
      }
      if (nomorFaktur != null && nomorFaktur.isNotEmpty) await r.completeSupplierInvoice(h.id, nomorFaktur, tgl);
    } else {
      await r.recordManualCashflow(CashflowTransactionEntity(
        id: 'CSH-BELI-${po.id}-$now',
        tanggal: tgl,
        timestamp: now,
        nominal: nilai + ppn,
        ppn: ppn,
        kategori: 'Pembelian Stok / Kulakan',
        tipe: 'KELUAR',
        metodePembayaran: tunai ? 'Kas Tunai' : 'Transfer Bank',
        sumberDana: rekening?.nama,
        keterangan: 'Pembelian Stok: $supplier (Ref: ${po.nomorPO})',
        referensiTransaksi: po.nomorPO,
        createdAt: now,
      ));
    }
    if (ongkir > 0) {
      await r.recordManualCashflow(CashflowTransactionEntity(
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
      ));
    }
    await r.markPOReceived(po.id, ongkir: ongkir);
  } catch (e) {
    // Rollback atomic: tidak ada stok tanpa hutang
    if (r.db.stockMovements.length > prevMovementsLength) {
      r.db.stockMovements.length = prevMovementsLength;
    }
    if (r.db.stockBatches.length > prevBatchesLength) {
      r.db.stockBatches.length = prevBatchesLength;
    }
    for (final entry in prevProducts.entries) {
      r.db.store.products[entry.key] = entry.value;
    }
    r.db.store.penawaranSuppliers.clear();
    r.db.store.penawaranSuppliers.addAll(prevPenawaranValues);
    if (r.db.priceHistories.length > prevPriceHistoriesLength) {
      r.db.priceHistories.length = prevPriceHistoriesLength;
    }
    r.db.store.hutangPiutangs.removeWhere((k, _) => !prevHutangKeys.contains(k));
    r.db.store.cashflowTransactions.removeWhere((k, _) => !prevCashflowKeys.contains(k));
    if (prevPo != null) {
      r.db.store.purchaseOrders[po.id] = prevPo;
    }
    rethrow;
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
