import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

/// H3 (P2-3): Produk dengan modal <= 0 otomatis menjadi alasan penahanan ACC: "Modal barang belum diisi".
void main() {
  test('Invoice dengan produk berhargaBeli 0 otomatis memerlukan ACC dengan alasan "Modal barang belum diisi"', () async {
    final r = IndopackRepository(AppDatabase());

    // Setup produk dengan hargaBeli 0
    await r.saveProduct(
      const ProductEntity(
        kodeBarang: 'CUP-NOL',
        namaBarang: 'Cup Nol Modal',
        stockQty: 5000,
        hargaBeli: 0.0,
      ),
      isNew: true,
    );
    r.db.store.customers['CUST-H3'] = const CustomerEntity(
      id: 'CUST-H3',
      namaCustomer: 'PT Tester H3',
    );

    final invoice = InvoiceEntity(
      id: 'INV-H3',
      nomorInvoice: 'INV/H3/01',
      customerId: 'CUST-H3',
      tanggal: '2026-11-15',
      subtotal: 5000000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 0,
      totalAkhir: 5000000,
      statusApproval: 'Draft',
      statusPesanan: 'Diproses',
    );
    final item = const InvoiceItemEntity(
      id: 'IT-H3',
      invoiceId: 'INV-H3',
      no: 1,
      kodeBarang: 'CUP-NOL',
      namaBarang: 'Cup Nol Modal',
      qty: 1000,
      hargaSatuan: 5000,
      subtotal: 5000000,
      totalModalPerPcs: 0.0,
    );

    await r.createInvoiceAtomic(
      invoice,
      [item],
      catatKeCashflow: false,
      rekeningSumber: 'Kas Tunai',
    );

    final invSaved = r.db.store.invoices['INV-H3']!;
    expect(invSaved.statusApproval, 'Menunggu Persetujuan',
        reason: 'Invoice dengan modal 0 harus berstatus Menunggu Persetujuan');

    final alasan = await r.alasanPerluApproval('INV-H3');
    expect(alasan, contains('Modal barang belum diisi'),
        reason: 'Alasan penahanan ACC harus mencakup "Modal barang belum diisi"');
  });
}
