// Tugas yang cupnya kurang (audit 2026-11 S2). Dulu otomatis Urgent dan ditaruh paling depan walau cupnya belum
// ada. Sekarang menunggu barang: dijadwalkan sejak perkiraan datang PO (Odoo: status komponen MO), tanpa PO di belakang.
import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'indopack_repository.dart';
import 'jadwal_produksi.dart';

extension MenungguBarang on IndopackRepository {
  /// Perkiraan datang paling awal [kodeBarang] dari PO yang masih jalan (Dipesan / Dikirim Supplier), jam mulai kerja.
  DateTime? perkiraanDatang(String kodeBarang, JadwalAturan a) {
    DateTime? hasil;
    for (final po in db.store.purchaseOrders.values.where((p) => p.status == 'Dipesan' || p.status == 'Dikirim Supplier')) {
      final est = DateTime.tryParse(normalTanggal(po.estimasiTerima ?? ''));
      if (est == null || !db.store.purchaseOrderItems.values.any((i) => i.poId == po.id && i.kodeBarang == kodeBarang)) continue;
      final w = DateTime(est.year, est.month, est.day, a.jamMulai.floor(), ((a.jamMulai - a.jamMulai.floor()) * 60).round());
      if (hasil == null || w.isBefore(hasil)) hasil = w;
    }
    return hasil;
  }

  /// Tugas yang cupnya kurang menurut urutan [antrean]: id → perkiraan datang (null = belum ada PO).
  /// Tugas yang sedang dikerjakan tidak ikut (cupnya sudah di mesin).
  Map<String, DateTime?> tugasMenungguBarang(List<ProductionTaskEntity> antrean, JadwalAturan a) {
    final kurang = kekuranganStokTugas(antrean);
    return {
      for (final t in antrean)
        if (kurang.containsKey(t.id) && t.status.toLowerCase() != 'proses') t.id: perkiraanDatang(t.kodeBarang, a),
    };
  }
}
