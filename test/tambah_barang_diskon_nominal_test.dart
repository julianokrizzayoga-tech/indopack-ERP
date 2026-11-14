import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('tambahBarang.diskonNominal: tambah barang menerapkan diskon nominal secara proporsional', () async {
    final r = IndopackRepository(AppDatabase());

    r.db.store.customers['C1'] = const CustomerEntity(
      id: 'C1',
      namaCustomer: 'Toko Segar',
      phone: '0812345678',
    );
    r.db.store.products['CUP-16'] = const ProductEntity(
      kodeBarang: 'CUP-16',
      namaBarang: 'Cup 16oz',
      hargaBeli: 200,
      harga: 1000,
      stockQty: 5000,
    );
    r.db.store.products['CUP-14'] = const ProductEntity(
      kodeBarang: 'CUP-14',
      namaBarang: 'Cup 14oz',
      hargaBeli: 150,
      harga: 1000,
      stockQty: 5000,
    );

    // Invoice awal: 1.000 pcs CUP-16 @ Rp1.000 = subtotal Rp1.000.000
    // Diskon nominal Rp100.000 (10% per rupiah), totalAkhir = Rp900.000
    r.db.store.invoices['INV-1'] = const InvoiceEntity(
      id: 'INV-1',
      nomorInvoice: 'INV-2026-001',
      tanggal: '2026-11-01',
      customerId: 'C1',
      subtotal: 1000000,
      diskonPersen: 0,
      diskonNominal: 100000,
      downPayment: 0,
      totalAkhir: 900000,
      remainingAmount: 900000,
      statusPesanan: 'Diproses',
      statusApproval: 'Disetujui',
    );
    r.db.store.invoiceItems['INV-1-1'] = const InvoiceItemEntity(
      id: 'INV-1-1',
      invoiceId: 'INV-1',
      kodeBarang: 'CUP-16',
      namaBarang: 'Cup 16oz',
      qty: 1000,
      hargaSatuan: 1000,
      subtotal: 1000000,
    );

    // Tambah barang: 500 pcs CUP-14 @ Rp1.000 = subtotal Rp500.000
    await r.tambahBarangPesanan(
      'INV-1',
      const InvoiceItemEntity(
        invoiceId: 'INV-1',
        kodeBarang: 'CUP-14',
        namaBarang: 'Cup 14oz',
        qty: 500,
        hargaSatuan: 1000,
      ),
    );

    final updated = r.db.store.invoices['INV-1']!;
    expect(updated.subtotal, 1500000);

    // Dengan diskon nominal proporsional:
    // tambahan Rp500.000 dapat diskon 10% = Rp50.000 -> tambah tagihan Rp450.000
    // totalAkhir harus jadi 900.000 + 450.000 = 1.350.000, BUKAN 1.400.000
    expect(updated.totalAkhir, 1350000,
        reason: 'baris tambahan harus mengikuti diskon per rupiah yang sama dari diskonNominal');
    expect(updated.diskonNominal, 150000);
    expect(updated.remainingAmount, 1350000);
  });
}
