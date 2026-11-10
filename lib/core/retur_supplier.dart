// Retur barang ke supplier (Odoo: return + vendor credit note). Keputusan owner 2026-11-08: nilai retur
// (modal FIFO) memotong hutang pembelian ke supplier itu, yang terlama dulu. Kalau hutangnya sudah lunas
// atau kurang, sisanya jadi piutang ke supplier (minta refund atau potong tagihan berikutnya).
import 'dart:math' as math;

import 'entities.dart';
import 'helpers.dart';
import 'indopack_repository.dart';

/// Awalan id dokumen retur ke supplier; jurnalnya Utang Usaha / Pembelian belum ditagih.
const prefixHutangReturSupplier = 'HTG-RETURSUP-';
/// Awalan id piutang ke supplier dari retur; jurnalnya Piutang lain / Pembelian belum ditagih.
const prefixPiutangReturSupplier = 'PTG-RETURSUP-';

extension ReturSupplier on IndopackRepository {
  /// Hutang pembelian (dari barang masuk / PO) ke [supplier] yang masih bersisa, terlama dulu.
  List<HutangPiutangEntity> hutangPembelianTerbuka(String supplier) {
    final supId = idSupplierDari(supplier);
    final nama = supplier.trim().toLowerCase();
    final supNama = db.store.suppliers[supId]?.nama.trim().toLowerCase() ?? nama;
    return db.store.hutangPiutangs.values
        .where((h) {
          if (h.tipe != 'HUTANG' || h.nominal <= 0) return false;
          final hSupId = idSupplierDari(h.supplierId ?? h.pihakId ?? h.pihak);
          final cocok = hSupId == supId ||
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
  /// Mengembalikan nilai retur.
  Future<double> returKeSupplier({
    required String kodeBarang,
    required int qty,
    required String supplier,
    required String alasan,
    String referensiDoc = '',
  }) async {
    if (supplier.trim().isEmpty) throw ArgumentError('Pilih supplier tujuan retur.');
    await recordReturBarang(kodeBarang: kodeBarang, qty: qty, isCustomerRetur: false, alasan: alasan, referensiDoc: referensiDoc);
    final mutasi = db.stockMovements.last;
    final nilai = (mutasi.qty * mutasi.hargaSatuan).roundToDouble();
    final ref = referensiDoc.trim().isEmpty ? 'retur ${mutasi.qty} pcs $kodeBarang' : referensiDoc.trim();

    String? poAsalId;
    final batchesBarang = db.stockBatches.where((b) => b.kodeBarang == kodeBarang).toList();
    for (final b in batchesBarang) {
      if ((b.noPoPabrik ?? '').isNotEmpty) {
        final po = db.store.purchaseOrders[b.noPoPabrik] ??
            db.store.purchaseOrders.values.where((p) => p.nomorPO == b.noPoPabrik).firstOrNull;
        poAsalId = po?.id ?? b.noPoPabrik;
        break;
      }
    }
    if (poAsalId == null && referensiDoc.isNotEmpty) {
      final po = db.store.purchaseOrders[referensiDoc] ??
          db.store.purchaseOrders.values.where((p) => p.nomorPO == referensiDoc).firstOrNull;
      if (po != null) poAsalId = po.id;
    }

    var sisa = nilai;
    for (final h in hutangPembelianTerbuka(supplier)) {
      if (sisa <= 0.5) break;
      final bisa = sisaHutangPiutang(h);
      if (bisa <= 0.5) continue;
      final potong = math.min(sisa, bisa);
      final kreditId = '$prefixHutangReturSupplier${h.id}-${mutasi.id}';
      final supId = idSupplierDari(supplier);
      final supNama = db.store.suppliers[supId]?.nama ?? h.pihak;
      final targetPoId = h.poId ?? poAsalId;

      // Audit T30 (D4): retur membuat dokumen kredit tertaut PO asal barang, bukan mengubah nominal hutang lama.
      db.store.hutangPiutangs[kreditId] = HutangPiutangEntity(
        id: kreditId,
        tipe: 'HUTANG',
        pihak: supNama,
        pihakId: supId,
        supplierId: supId,
        keterangan: 'Nota kredit retur ${mutasi.qty} pcs $kodeBarang ($ref)',
        nominal: -potong,
        tanggal: Formatters.getCurrentDateStr(),
        status: 'Lunas',
        poId: targetPoId,
        statusFaktur: h.statusFaktur,
      );
      if (bisa - potong <= 0.5) {
        db.store.hutangPiutangs[h.id] = h.copyWith(status: 'Lunas');
      }
      sisa -= potong;
    }
    if (sisa > 0.5) {
      final id = '$prefixPiutangReturSupplier${mutasi.id}';
      final supId = idSupplierDari(supplier);
      final supNama = db.store.suppliers[supId]?.nama ?? supplier.trim();
      db.store.hutangPiutangs[id] = HutangPiutangEntity(
        id: id,
        tipe: 'PIUTANG',
        pihak: supNama,
        pihakId: supId,
        supplierId: supId,
        keterangan: 'Retur ke supplier ($ref): minta refund atau potong tagihan berikutnya',
        nominal: sisa,
        tanggal: Formatters.getCurrentDateStr(),
        poId: poAsalId,
      );
    }
    return nilai;
  }
}
