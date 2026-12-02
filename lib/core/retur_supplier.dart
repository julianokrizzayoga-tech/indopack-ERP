// Retur barang ke supplier (Odoo: return + vendor credit note). Keputusan owner 2026-11-08: nilai retur
// memotong hutang pembelian ke supplier itu, yang terlama dulu. Kalau hutangnya sudah lunas
// atau kurang, sisanya jadi piutang ke supplier (minta refund atau potong tagihan berikutnya).
// E3: Nilai nota kredit memakai harga beli supplier, bukan modal FIFO (ongkir tidak dikembalikan).
import 'dart:math' as math;

import 'akuntansi.dart';
import 'entities.dart';
import 'helpers.dart';
import 'indopack_repository.dart';

export 'akuntansi.dart' show prefixHutangReturSupplier, prefixPiutangReturSupplier;

/// Satu baris barang pada retur ke supplier multi-SKU dalam 1 nomor dokumen retur.
class BarisReturSupplier {
  const BarisReturSupplier({
    required this.kodeBarang,
    required this.qty,
    this.alasan,
  });

  final String kodeBarang;
  final int qty;
  final String? alasan;
}

extension ReturSupplier on IndopackRepository {
  /// Hutang pembelian (dari barang masuk / PO) ke [supplier] yang masih bersisa, terlama dulu.
  List<HutangPiutangEntity> hutangPembelianTerbuka(String supplier, {String? supplierId}) {
    final supId = (supplierId != null && supplierId.isNotEmpty) ? supplierId : idSupplierDari(supplier);
    final nama = supplier.trim().toLowerCase();
    final supNama = db.store.suppliers[supId]?.nama.trim().toLowerCase() ?? nama;
    return db.store.hutangPiutangs.values
        .where((h) {
          if (h.tipe != 'HUTANG' || h.nominal <= 0) return false;
          final hSupId = idSupplierDari(h.pihakId ?? h.pihak);
          final cocok = (supId.isNotEmpty && (h.pihakId == supId || hSupId == supId)) ||
              h.pihak.trim().toLowerCase() == nama ||
              h.pihak.trim().toLowerCase() == supNama;
          if (!cocok) return false;
          return (h.statusFaktur != null || h.poId != null || h.id.startsWith('HTG-PO-')) &&
              sisaHutangPiutang(h) > 0.5;
        })
        .toList()
      ..sort((a, b) => a.tanggal.compareTo(b.tanggal));
  }

  /// Catat retur ke [supplier]: stok & batch FIFO keluar, lalu nilainya membuat dokumen kredit (T30).
  /// Mengembalikan nilai retur (nilai nota kredit).
  Future<double> returKeSupplier({
    required String kodeBarang,
    required int qty,
    required String supplier,
    String? supplierId,
    required String alasan,
    String referensiDoc = '',
    String? poId,
  }) async {
    final supId = (supplierId != null && supplierId.isNotEmpty) ? supplierId : idSupplierDari(supplier);
    final supNama = db.store.suppliers[supId]?.nama ?? supplier.trim();
    if (supplier.trim().isEmpty && supNama.isEmpty) throw ArgumentError('Pilih supplier tujuan retur.');

    final fifo = await recordReturBarang(
      kodeBarang: kodeBarang,
      qty: qty,
      isCustomerRetur: false,
      alasan: alasan,
      referensiDoc: referensiDoc,
    );
    final mutasi = db.stockMovements.last;

    final poQty = <String, int>{};
    final poList = <String>[];
    double totalNilaiBeli = 0.0;
    int totalPcsBeli = 0;

    final rincian = fifo?.rincian;
    if (rincian != null) {
      for (final r in rincian) {
        final b = r.batch;
        final take = r.qty;
        final rawPo = (b.noPoPabrik ?? '').trim();
        PurchaseOrderEntity? po;
        if (rawPo.isNotEmpty) {
          po = db.store.purchaseOrders[rawPo] ??
              db.store.purchaseOrders.values.where((p) => p.nomorPO == rawPo).firstOrNull;
          final poId = po?.id ?? rawPo;
          final poNomor = po?.nomorPO ?? rawPo;
          poQty[poId] = (poQty[poId] ?? 0) + take;
          if (!poList.contains(poNomor)) poList.add(poNomor);
        }

        final hargaBeli = _hargaBeliSupplierBatch(b, po, kodeBarang);
        totalNilaiBeli += take * hargaBeli;
        totalPcsBeli += take;
      }
    }

    final sisaPcs = qty - totalPcsBeli;
    if (sisaPcs > 0) {
      totalNilaiBeli += sisaPcs * mutasi.hargaSatuan;
    }

    String? poBatchId;
    if (poQty.isNotEmpty) {
      // Tautkan ke PO dengan qty terbesar
      poBatchId = poQty.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    }

    final nilai = totalNilaiBeli.roundToDouble();
    final baseRef = referensiDoc.trim().isEmpty ? 'retur ${mutasi.qty} pcs $kodeBarang' : referensiDoc.trim();
    final ref = poList.length > 1 ? '$baseRef · PO: ${poList.join(', ')}' : baseRef;

    // Urutan cadangan tetap: poId parameter -> PO batch terpakai -> referensiDoc
    String? poAsalId;
    if (poId != null && poId.trim().isNotEmpty) {
      final t = poId.trim();
      final po = db.store.purchaseOrders[t] ??
          db.store.purchaseOrders.values.where((p) => p.nomorPO == t).firstOrNull;
      poAsalId = po?.id ?? t;
    }
    poAsalId ??= poBatchId;
    if (poAsalId == null && referensiDoc.isNotEmpty) {
      final po = db.store.purchaseOrders[referensiDoc] ??
          db.store.purchaseOrders.values.where((p) => p.nomorPO == referensiDoc).firstOrNull;
      if (po != null) poAsalId = po.id;
    }

    final kandidat = hutangPembelianTerbuka(supplier, supplierId: supId);
    if (poAsalId != null) {
      kandidat.sort((a, b) {
        final aCocok = a.poId == poAsalId ? 0 : 1;
        final bCocok = b.poId == poAsalId ? 0 : 1;
        if (aCocok != bCocok) return aCocok - bCocok;
        return a.tanggal.compareTo(b.tanggal);
      });
    }

    var sisa = nilai;
    for (final h in kandidat) {
      if (sisa <= 0.5) break;
      final bisa = sisaHutangPiutang(h);
      if (bisa <= 0.5) continue;
      final potong = math.min(sisa, bisa);
      final kreditId = '$prefixHutangReturSupplier${h.id}-${mutasi.id}';
      final itemSupNama = db.store.suppliers[supId]?.nama ?? h.pihak;
      final targetPoId = h.poId ?? poAsalId;

      // Audit T30 (D4): retur membuat dokumen kredit tertaut PO asal barang, bukan mengubah nominal hutang lama.
      await saveHutangPiutang(HutangPiutangEntity(
        id: kreditId,
        tipe: 'HUTANG',
        pihak: itemSupNama,
        pihakId: supId,
        keterangan: 'Nota kredit retur ${mutasi.qty} pcs $kodeBarang ($ref)',
        nominal: -potong,
        tanggal: Formatters.getCurrentDateStr(),
        status: 'Lunas',
        poId: targetPoId,
        statusFaktur: h.statusFaktur,
      ));
      if (bisa - potong <= 0.5) {
        await saveHutangPiutang(h.copyWith(status: 'Lunas'));
      }
      sisa -= potong;
    }
    if (sisa > 0.5) {
      final id = '$prefixPiutangReturSupplier${mutasi.id}';
      await saveHutangPiutang(HutangPiutangEntity(
        id: id,
        tipe: 'PIUTANG',
        pihak: supNama,
        pihakId: supId,
        keterangan: 'Retur ke supplier ($ref): minta refund atau potong tagihan berikutnya',
        nominal: sisa,
        tanggal: Formatters.getCurrentDateStr(),
        poId: poAsalId,
      ));
    }
    return nilai;
  }

  /// Retur multi-SKU ke [supplier] dalam 1 nomor dokumen retur (Vendor Credit Note ala Odoo).
  Future<({String nomorDokumen, double totalNilai, int jumlahBaris})> returMultiSkuKeSupplier({
    required List<BarisReturSupplier> baris,
    required String supplier,
    String? supplierId,
    required String alasanUmum,
    String referensiDoc = '',
    String? poId,
  }) async {
    final valid = baris.where((b) => b.qty > 0).toList();
    if (valid.isEmpty) throw ArgumentError('Isi minimal 1 barang dengan jumlah retur > 0.');
    if (alasanUmum.trim().isEmpty && valid.any((b) => (b.alasan ?? '').trim().isEmpty)) {
      throw ArgumentError('Isi alasan retur.');
    }
    final nomorDok = referensiDoc.trim().isNotEmpty
        ? referensiDoc.trim()
        : 'RTR-SUP-${DateTime.now().millisecondsSinceEpoch}';
    var total = 0.0;
    for (final b in valid) {
      final alasanItem = (b.alasan ?? '').trim().isNotEmpty ? b.alasan!.trim() : alasanUmum.trim();
      total += await returKeSupplier(
        kodeBarang: b.kodeBarang,
        qty: b.qty,
        supplier: supplier,
        supplierId: supplierId,
        alasan: alasanItem,
        referensiDoc: nomorDok,
        poId: poId,
      );
    }
    return (nomorDokumen: nomorDok, totalNilai: total, jumlahBaris: valid.length);
  }

  /// Harga beli supplier untuk satu batch yang dikonsumsi (E3):
  /// - ada PO: harga faktur bila hutang PO sudah lengkap fakturnya (TERBIT), selain itu hargaSatuan item PO;
  /// - tanpa PO: modal FIFO batch (perilaku lama).
  double _hargaBeliSupplierBatch(StockBatchEntity b, PurchaseOrderEntity? po, String kodeBarang) {
    if (po == null) {
      return b.hargaBeliPabrik > 0 ? b.hargaBeliPabrik : (db.store.products[kodeBarang]?.hargaBeli ?? 0.0);
    }
    final itemPo = db.store.purchaseOrderItems.values
        .where((i) => i.poId == po.id && i.kodeBarang == kodeBarang)
        .firstOrNull;
    if (itemPo == null) {
      return b.hargaBeliPabrik > 0 ? b.hargaBeliPabrik : (db.store.products[kodeBarang]?.hargaBeli ?? 0.0);
    }

    final hutangPo = db.store.hutangPiutangs.values
        .where((h) => h.poId == po.id && h.tipe == 'HUTANG' && h.nominal > 0)
        .firstOrNull;
    if (hutangPo != null && hutangPo.statusFaktur == 'TERBIT') {
      final rawPo = (b.noPoPabrik ?? '').trim();
      final masuk = db.stockMovements
          .where((m) =>
              m.tipe == 'MASUK' &&
              m.kodeBarang == kodeBarang &&
              ((m.catatan ?? '').contains('Ref: ${po.nomorPO}') ||
                  (rawPo.isNotEmpty && (m.catatan ?? '').contains('Ref: $rawPo')) ||
                  (m.catatan ?? '').contains(po.nomorPO)))
          .firstOrNull;
      if (masuk != null) {
        final selisih = b.hargaBeliPabrik - masuk.hargaSatuan;
        return itemPo.hargaSatuan + selisih;
      }
      return itemPo.hargaSatuan;
    }

    return itemPo.hargaSatuan;
  }
}
