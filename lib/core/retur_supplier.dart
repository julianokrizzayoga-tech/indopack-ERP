// Retur barang ke supplier (Odoo: return + vendor credit note). Keputusan owner 2026-11-08: nilai retur
// (modal FIFO) memotong hutang pembelian ke supplier itu, yang terlama dulu. Kalau hutangnya sudah lunas
// atau kurang, sisanya jadi piutang ke supplier (minta refund atau potong tagihan berikutnya).
import 'dart:math' as math;

import 'entities.dart';
import 'helpers.dart';
import 'indopack_repository.dart';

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
          if (h.tipe != 'HUTANG') return false;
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

  /// Catat retur ke [supplier]: stok & batch FIFO keluar, lalu nilainya memotong hutang. Mengembalikan nilai retur.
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

    var sisa = nilai;
    for (final h in hutangPembelianTerbuka(supplier)) {
      if (sisa <= 0.5) break;
      final bisa = sisaHutangPiutang(h);
      final potong = math.min(sisa, bisa);
      db.store.hutangPiutangs[h.id] = h.copyWith(
        nominal: h.nominal - potong,
        status: bisa - potong <= 0.5 ? 'Lunas' : 'Belum Lunas',
        keterangan: '${h.keterangan} • Dipotong retur ${Formatters.formatRupiah(potong)} ($ref)',
      );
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
      );
    }
    return nilai;
  }
}
