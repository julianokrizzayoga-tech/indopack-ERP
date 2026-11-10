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

  /// Kapan [kodeBarang] paling lambat harus ada: batas produksi tugas menunggu barang yang paling awal, dikurangi
  /// lama cetaknya (hari kerja). null = tidak ada tugas yang menunggu barang ini.
  DateTime? dibutuhkanProduksi(String kodeBarang, JadwalAturan a) {
    final antre = urutkanAntrean(getActiveProductionTasks(), a);
    final tunggu = tugasMenungguBarang(antre, a);
    DateTime? hasil;
    for (final t in antre.where((t) => t.kodeBarang == kodeBarang && tunggu.containsKey(t.id))) {
      final batas = batasProduksi(t, a);
      if (batas == null) continue;
      final hari = a.jamKerjaPerHari <= 0 ? 0 : (jamTask(t, a) / a.jamKerjaPerHari).ceil();
      final w = JadwalProduksi.mundurHariKerja(batas, hari, a);
      if (hasil == null || w.isBefore(hasil)) hasil = w;
    }
    return hasil;
  }

  /// Tanggal PO paling lambat dikirim ke supplier = dibutuhkan produksi − lead time supplier (Odoo: _get_lead_days).
  /// shortcut: lead time (hari kalender dari riwayat) dihitung sebagai hari kerja; cukup untuk lead time pendek.
  DateTime? pesanPalingLambat(String kodeBarang, double? leadTimeHari, JadwalAturan a) {
    final d = dibutuhkanProduksi(kodeBarang, a);
    return d == null ? null : JadwalProduksi.mundurHariKerja(d, (leadTimeHari ?? 1).ceil(), a);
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
