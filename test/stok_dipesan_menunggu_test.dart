import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', hargaBeli: 1000, stockQty: 5000), isNew: true);
    r.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Kopi A', bolehTanpaDp: false);
  });

  InvoiceEntity inv(String id) => InvoiceEntity(
      id: id, nomorInvoice: id, tanggal: '2026-11-09', customerId: 'C1', subtotal: 6000000, diskonPersen: 20, diskonNominal: 0,
      downPayment: 0, totalAkhir: 4800000, statusPesanan: 'Diproses', createdAt: 1);
  InvoiceItemEntity baris(String id) => InvoiceItemEntity(
      id: '$id-1', invoiceId: id, no: 1, kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 4000, hargaSatuan: 1500, subtotal: 6000000, printSablon: 'Sablon 1 Warna');

  test('stokDipesan.menunggu: invoice menunggu ACC ikut memesan stok, jadi invoice kedua tidak menjual cup yang sama', () async {
    await r.createInvoiceAtomic(inv('A'), [baris('A')]);
    expect(r.db.store.invoices['A']!.statusApproval, 'Menunggu Persetujuan', reason: 'diskon 20% perlu ACC');
    expect((await r.stokDipesan())['PET12'], 4000, reason: 'pesanan menunggu ACC sudah memesan stok');
    await expectLater(r.pastikanStokCukup({'PET12': 4000}), throwsArgumentError);
    await r.pastikanStokCukup({'PET12': 1000});
  });

  test('stokDipesan.draft: invoice Draft tidak memesan stok', () async {
    await r.createInvoiceAtomic(inv('B'), [baris('B')]);
    r.db.store.invoices['B'] = r.db.store.invoices['B']!.copyWith(statusApproval: 'Draft');
    expect((await r.stokDipesan())['PET12'], isNull);
  });
}
