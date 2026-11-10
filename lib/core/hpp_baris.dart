// Modal per baris invoice saat konfirmasi (audit 2026-11 H1). Dulu modal tutup diambil dari HPP customer
// (kodeTutup) atau HPP standar, bukan dari tutup yang benar-benar dipilih di baris pesanan.
import 'entities.dart';
import 'helpers.dart' show Formatters;

/// Modal tutup per pcs cup untuk baris [it]: hanya tutup yang dibundel di baris ini (pairedKodeBarang +
/// qtyTutup). Tutup yang dijual sebagai baris sendiri ([tutupTerpisah]) menanggung modalnya sendiri.
double modalTutupPerPcs(InvoiceItemEntity it, {required bool tutupTerpisah, required double hargaTutup}) {
  if (tutupTerpisah || it.pairedKodeBarang == null || it.qtyTutup <= 0 || it.qty <= 0) return 0.0;
  return hargaTutup * it.qtyTutup / it.qty;
}

/// Fee marketing per pcs untuk snapshot (audit H8): persen tabel owner dari nilai pesanan × harga baris, hanya kalau
/// invoice punya marketing. Sama dengan fee nyata (subtotal × persen) yang dicatat saat lunas; dulu angka manual HPP.
double feeMarketingPerPcs(InvoiceItemEntity it, {required String? marketing, required double subtotalPesanan}) {
  if ((marketing ?? '').trim().isEmpty) return 0.0;
  return it.hargaSatuan * Formatters.feeMarketingPersen(subtotalPesanan) / 100.0;
}
