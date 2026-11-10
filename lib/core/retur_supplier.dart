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
          final hSupId = idSupplierDari(h.pihakId ?? h.pihak);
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

    // Tentukan batch FIFO yang benar-benar dikonsumsi SEBELUM stok dikurangi (E1).
    final batchesFifo = db.stockBatches
        .where((b) => b.kodeBarang == kodeBarang && b.qtyTersisa > 0)
        .toList()
      ..sort((a, b) => a.tanggalMasuk.compareTo(b.tanggalMasuk));

    final poQty = <String, int>{};
    final poList = <String>[];
    var sisaFifo = qty;
    for (final b in batchesFifo) {
      if (sisaFifo <= 0) break;
      final take = math.min(b.qtyTersisa, sisaFifo);
      sisaFifo -= take;
      final rawPo = (b.noPoPabrik ?? '').trim();
      if (rawPo.isNotEmpty) {
        final po = db.store.purchaseOrders[rawPo] ??
            db.store.purchaseOrders.values.where((p) => p.nomorPO == rawPo).firstOrNull;
        final poId = po?.id ?? rawPo;
        final poNomor = po?.nomorPO ?? rawPo;
        poQty[poId] = (poQty[poId] ?? 0) + take;
        if (!poList.contains(poNomor)) poList.add(poNomor);
      }
    }

    String? poBatchId;
    if (poQty.isNotEmpty) {
      // Tautkan ke PO dengan qty terbesar
      poBatchId = poQty.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    }

    await recordReturBarang(kodeBarang: kodeBarang, qty: qty, isCustomerRetur: false, alasan: alasan, referensiDoc: referensiDoc);
    final mutasi = db.stockMovements.last;
    final nilai = (mutasi.qty * mutasi.hargaSatuan).roundToDouble();
    final baseRef = referensiDoc.trim().isEmpty ? 'retur ${mutasi.qty} pcs $kodeBarang' : referensiDoc.trim();
    final ref = poList.length > 1 ? '$baseRef · PO: ${poList.join(', ')}' : baseRef;

    // Urutan cadangan tetap: h.poId -> PO batch terpakai -> referensiDoc
    String? poAsalId = poBatchId;
    if (poAsalId == null && referensiDoc.isNotEmpty) {
      final po = db.store.purchaseOrders[referensiDoc] ??
          db.store.purchaseOrders.values.where((p) => p.nomorPO == referensiDoc).firstOrNull;
      if (po != null) {
        poAsalId = po.id;
      } else if (referensiDoc.startsWith('PO-') || referensiDoc.startsWith('PO/')) {
        poAsalId = referensiDoc;
      }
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
        keterangan: 'Retur ke supplier ($ref): minta refund atau potong tagihan berikutnya',
        nominal: sisa,
        tanggal: Formatters.getCurrentDateStr(),
        poId: poAsalId,
      );
    }
    return nilai;
  }
}
