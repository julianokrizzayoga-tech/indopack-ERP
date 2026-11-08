// Kunci periode (Odoo: lock date). Keputusan owner 2026-11-08: kas, pembayaran, refund, transfer, dan
// bayar hutang/piutang bertanggal sampai tanggal tutup buku ditolak, supaya laporan bulan yang sudah
// ditutup (jurnal maupun Excel) tidak berubah lagi.
import 'akuntansi.dart' show normalTanggal;

/// [tutupSampai] = tanggal tutup buku terakhir (yyyy-MM-dd) atau null kalau belum pernah tutup buku.
void pastikanPeriodeTerbuka(String tanggal, String? tutupSampai) {
  if (tutupSampai == null || tanggal.trim().isEmpty) return;
  if (normalTanggal(tanggal).compareTo(tutupSampai) <= 0) {
    throw StateError('Buku sudah ditutup sampai $tutupSampai. Pakai tanggal sesudahnya.');
  }
}
