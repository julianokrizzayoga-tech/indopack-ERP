import 'entities.dart';

/// Payload untuk kontrak `POST /transactions` pada VPS.
/// ID lokal menjadi ID dan requestId remote agar retry bersifat idempoten.
Map<String, dynamic> buatPayloadCashflowVps(CashflowTransactionEntity tx) {
  final id = tx.id.trim();
  if (!RegExp(r'^[A-Za-z0-9_.:-]{1,120}$').hasMatch(id)) {
    throw ArgumentError('ID transaksi kas untuk VPS tidak valid.');
  }
  if (tx.nominal <= 0) {
    throw ArgumentError(
      'Nominal transaksi kas untuk VPS harus lebih dari nol.',
    );
  }

  final tipe = tx.tipe.trim().toUpperCase();
  if (tipe != 'MASUK' && tipe != 'KELUAR') {
    throw ArgumentError('Tipe transaksi kas untuk VPS tidak valid.');
  }

  return {
    'id': id,
    'requestId': id,
    'type': tipe == 'MASUK' ? 'in' : 'out',
    'category': tx.kategori,
    'amount': tx.nominal,
    'description': tx.keterangan,
    'rekening': tx.sumberDana?.trim().isNotEmpty == true
        ? tx.sumberDana!.trim()
        : tx.metodePembayaran,
    'date': tx.tanggal,
    'statusApproval': tx.statusApproval,
    if (tx.buktiPath?.trim().isNotEmpty == true)
      'buktiTransferUrl': tx.buktiPath!.trim(),
    if (tx.invoiceId?.trim().isNotEmpty == true) 'invoiceId': tx.invoiceId,
    if (tx.hutangPiutangId?.trim().isNotEmpty == true)
      'hutangPiutangId': tx.hutangPiutangId,
    if (tx.referensiTransaksi?.trim().isNotEmpty == true)
      'referensiTransaksi': tx.referensiTransaksi,
    if (tx.oleh?.trim().isNotEmpty == true) 'createdBy': tx.oleh,
    if (tx.ppn != 0) 'ppn': tx.ppn,
    if (tx.potongKasbon != 0) 'potongKasbon': tx.potongKasbon,
  };
}
