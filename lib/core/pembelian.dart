// Terima barang dari PO: urutan sama dengan RestockScreen.kt (konfirmasi masuk).
import 'entities.dart';
import 'helpers.dart' show Formatters;
import 'indopack_repository.dart';
import 'payment_methods.dart';

class BarisTerima {
  const BarisTerima(this.item, this.baik, {this.reject = 0, this.alasanReject = const []});
  final PurchaseOrderItemEntity item;
  final int baik;
  final int reject;
  final List<String> alasanReject;
}

/// 1) barang baik masuk stok (catatan "Ref: nomor PO", modal = harga + ongkir pabrik per pcs),
/// 2) tempo → hutang "Menunggu Faktur" (langsung lengkap bila [nomorFaktur] diisi); tunai → kas keluar,
/// 3) ongkir pabrik → kas keluar sendiri (dibayar ke ekspedisi, bukan supplier), 4) PO jadi Diterima.
Future<void> terimaPo(
  IndopackRepository r, {
  required PurchaseOrderEntity po,
  required String supplier,
  required List<BarisTerima> baris,
  double ongkir = 0,
  bool tempo = true,
  String? nomorFaktur,
  PaymentMethod? rekening,
  String? penerima,
  String? foto,
  String? tanggal,
}) async {
  final tgl = tanggal ?? Formatters.getCurrentDateStr();
  final totalBaik = baris.fold(0, (a, b) => a + b.baik);
  if (totalBaik <= 0) throw ArgumentError('Isi jumlah barang yang diterima.');
  final perPcs = ongkir / totalBaik;
  final nilai = baris.fold(0.0, (a, b) => a + b.baik * b.item.hargaSatuan);
  final now = DateTime.now().millisecondsSinceEpoch;
  final tunai = rekening?.tunai ?? false;

  for (final b in baris.where((b) => b.baik > 0)) {
    await r.restockManual(
      kodeBarang: b.item.kodeBarang,
      qty: b.baik,
      tanggal: tgl,
      catatan: [
        'Restock Masuk',
        'Supplier: $supplier',
        'Ref: ${po.nomorPO}',
        if (penerima != null) 'Penerima: $penerima',
        if (b.reject > 0) 'Reject QC ${b.reject}${b.alasanReject.isEmpty ? '' : ' (${b.alasanReject.join(', ')})'}',
      ].join(' | '),
      hargaSatuan: b.item.hargaSatuan + perPcs,
      fotoLampiranPath: foto,
      supplierId: supplier,
    );
  }
  if (tempo) {
    final h = await r.recordSupplierDebtOnReceipt(supplier, nilai, tgl, po.nomorPO, po.id);
    if (nomorFaktur != null && nomorFaktur.isNotEmpty) await r.completeSupplierInvoice(h.id, nomorFaktur, tgl);
  } else {
    await r.recordManualCashflow(CashflowTransactionEntity(
      id: 'CSH-BELI-${po.id}-$now',
      tanggal: tgl,
      timestamp: now,
      nominal: nilai,
      kategori: 'Pembelian Stok / Kulakan',
      tipe: 'KELUAR',
      metodePembayaran: tunai ? 'Kas Tunai' : 'Transfer Bank',
      sumberDana: rekening?.nama,
      keterangan: 'Pembelian Stok: $supplier (Ref: ${po.nomorPO})',
      referensiTransaksi: po.nomorPO,
      createdAt: now,
    ));
  }
  if (ongkir > 0) {
    await r.recordManualCashflow(CashflowTransactionEntity(
      id: 'CSH-ONGKIRPO-${po.id}-$now',
      tanggal: tgl,
      timestamp: now,
      nominal: ongkir,
      kategori: 'Ongkir Pembelian',
      tipe: 'KELUAR',
      metodePembayaran: tunai ? 'Kas Tunai' : 'Transfer Bank',
      sumberDana: rekening?.nama,
      keterangan: 'Ongkir ekspedisi barang masuk (Ref: ${po.nomorPO})',
      referensiTransaksi: po.nomorPO,
      createdAt: now,
    ));
  }
  await r.markPOReceived(po.id, ongkir: ongkir);
}
