import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  test('kredit.batas: invoice yang membuat piutang melewati batas kredit perlu ACC Owner', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', hargaBeli: 1000, stockQty: 50000), isNew: true);
    r.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Kopi A', batasKredit: 3000000, bolehTanpaDp: true);
    InvoiceEntity inv(String id) => InvoiceEntity(
        id: id, nomorInvoice: id, tanggal: '2026-11-09', customerId: 'C1', subtotal: 2000000, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 2000000, remainingAmount: 2000000, statusPesanan: 'Diproses', createdAt: 1);
    InvoiceItemEntity item(String id) => InvoiceItemEntity(id: '$id-1', invoiceId: id, no: 1, kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 1000, hargaSatuan: 2000, subtotal: 2000000, printSablon: 'Sablon 1 Warna');
    await r.createInvoiceAtomic(inv('A'), [item('A')]);
    expect(r.db.store.invoices['A']!.statusApproval, 'Disetujui', reason: '2 jt < batas 3 jt');
    await r.createInvoiceAtomic(inv('B'), [item('B')]);
    expect(r.db.store.invoices['B']!.statusApproval, 'Menunggu Persetujuan', reason: 'piutang 2 jt + 2 jt > batas 3 jt');
  });
}
