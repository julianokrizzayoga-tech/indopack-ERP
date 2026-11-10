import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/mutasi_bayar.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', hargaBeli: 1000, stockQty: 5000), isNew: true);
    r.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Kopi Senja', bolehTanpaDp: true);
    const inv = InvoiceEntity(
        id: 'I', nomorInvoice: 'INV-007', tanggal: '2026-11-09', customerId: 'C1', subtotal: 2000000, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 2000000, statusPesanan: 'Diproses', createdAt: 1);
    await r.createInvoiceAtomic(inv, [
      const InvoiceItemEntity(id: 'I-1', invoiceId: 'I', no: 1, kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 1000, hargaSatuan: 2000, subtotal: 2000000, printSablon: 'Sablon 1 Warna'),
    ]);
  });

  test('mutasi.dp: transfer DP sebagian dari customer disarankan ke invoice-nya dan dicatat sebagai pembayaran', () async {
    await r.imporMutasiBank(const [BarisMutasiBank(tanggal: '2026-11-10', nominal: 1000000, masuk: true, keterangan: 'TRSF E-BANKING CR KOPI SENJA DP')], rekening: 'BCA');
    final m = r.db.bankMutations.single;
    expect(r.saranInvoiceMutasi(m)?.id, 'I');
    await r.lunasiDariMutasi(m.id, invoiceId: 'I');
    expect(r.db.store.invoices['I']!.remainingAmount, closeTo(1000000, 0.5));
    expect(r.db.bankMutations.single.isMatched, isTrue, reason: 'mutasi tertaut ke kas pembayarannya');
    final kas = r.db.store.cashflowTransactions.values.where((t) => t.invoiceId == 'I').single;
    expect(kas.kategori, isNot(startsWith('Penjualan tunai')));
  });

  test('mutasi.bukanCustomer: transfer tanpa nama customer dan nominal beda tidak disarankan', () async {
    await r.imporMutasiBank(const [BarisMutasiBank(tanggal: '2026-11-10', nominal: 750000, masuk: true, keterangan: 'TRSF E-BANKING CR BUDI')], rekening: 'BCA');
    expect(r.saranInvoiceMutasi(r.db.bankMutations.single), isNull);
  });
}
