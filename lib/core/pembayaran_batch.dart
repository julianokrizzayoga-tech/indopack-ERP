// Batch pembayaran 1 transfer bank untuk multi-invoice (Odoo Batch Payment / SAP Incoming Payment).
import 'indopack_repository.dart';

class AlokasiBayarInvoice {
  const AlokasiBayarInvoice({
    required this.invoiceId,
    required this.jumlah,
  });

  final String invoiceId;
  final double jumlah;
}

/// Membagi nominal [totalTransfer] secara waterfall ke daftar [target] invoice.
/// Invoice berurutan dilunasi hingga sisa masing-masing; kelebihan setelah invoice terakhir
/// dialokasikan ke invoice terakhir agar aturan kredit lebih-bayar tetap berjalan.
List<AlokasiBayarInvoice> hitungAlokasiWaterfall(
  double totalTransfer,
  List<({String invoiceId, double sisa})> target,
) {
  if (target.isEmpty || totalTransfer <= 0) return const [];
  var sisaDana = totalTransfer;
  final hasil = <AlokasiBayarInvoice>[];
  for (var i = 0; i < target.length; i++) {
    if (sisaDana <= 0.5) break;
    final t = target[i];
    final maxIsi = t.sisa > 0 ? t.sisa : 0.0;
    final pakai = i == target.length - 1
        ? sisaDana
        : (sisaDana > maxIsi && maxIsi > 0 ? maxIsi : sisaDana);
    if (pakai > 0) {
      hasil.add(AlokasiBayarInvoice(invoiceId: t.invoiceId, jumlah: pakai));
      sisaDana -= pakai;
    }
  }
  return hasil;
}

/// Mencatat 1 transfer bank / pembayaran masuk ke banyak invoice sekaligus secara berurutan.
Future<({int jumlahInvoice, double totalDicatat})> catatBayarMultiInvoice(
  IndopackRepository r, {
  required List<AlokasiBayarInvoice> alokasi,
  required String tanggal,
  required String metode,
  String? buktiPath,
  String? sumberDana,
  String? catatan,
  required String batchRequestId,
}) async {
  final aktif = alokasi.where((a) => a.jumlah > 0).toList();
  if (aktif.isEmpty) throw ArgumentError('Pilih minimal 1 invoice dan isi nominal > 0.');
  var total = 0.0;
  for (final a in aktif) {
    await r.recordInvoicePaymentWithProof(
      invoiceId: a.invoiceId,
      jumlah: a.jumlah,
      tanggal: tanggal,
      metode: metode,
      buktiPath: buktiPath,
      sumberDana: sumberDana,
      catatan: catatan,
      requestId: '$batchRequestId-${a.invoiceId}',
    );
    total += a.jumlah;
  }
  return (jumlahInvoice: aktif.length, totalDicatat: total);
}
