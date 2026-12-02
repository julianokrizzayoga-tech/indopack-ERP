import 'entities.dart';
import 'helpers.dart';

/// Jumlah slot yang sudah dipakai pembayaran positif; kredit retur tidak memakai slot.
int slotPembayaranTerpakai(Iterable<PaymentEntity> pembayaran) => pembayaran
    .where((p) => p.metode != METODE_KREDIT_RETUR && p.jumlah > 0)
    .length;

/// Refund dan kredit retur tidak memakai slot pembayaran tunai/bank.
void validasiSlotPembayaran({
  required InvoiceEntity invoice,
  required Iterable<PaymentEntity> pembayaran,
  required double jumlah,
  required double sisa,
}) {
  final terpakai = slotPembayaranTerpakai(pembayaran);
  if (terpakai >= MAKS_PEMBAYARAN_INVOICE) {
    throw StateError(
      'Invoice ${invoice.nomorInvoice} sudah $MAKS_PEMBAYARAN_INVOICE kali dibayar. '
      'Periksa sisa tagihan dan riwayat refund sebelum mencatat pelunasan.',
    );
  }
  if (terpakai == MAKS_PEMBAYARAN_INVOICE - 1 && jumlah < sisa - 0.5) {
    throw StateError(
      'Pembayaran ke-$MAKS_PEMBAYARAN_INVOICE harus melunasi sisa ${Formatters.formatRupiah(sisa)}.',
    );
  }
}
