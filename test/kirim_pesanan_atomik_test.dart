import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('kirimPesanan.atomik: kegagalan di stok keluar membatalkan surat jalan (tidak tersimpan)', () async {
    final r = IndopackRepository(AppDatabase());

    r.db.store.customers['C1'] = const CustomerEntity(
      id: 'C1',
      namaCustomer: 'Toko Segar',
      phone: '0812345678',
    );
    r.db.store.invoices['INV-1'] = const InvoiceEntity(
      id: 'INV-1',
      nomorInvoice: 'INV-2026-001',
      tanggal: '2026-11-01',
      customerId: 'C1',
      subtotal: 1000000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 1000000,
      totalAkhir: 1000000,
      remainingAmount: 0,
      statusPesanan: 'Siap Kirim',
      statusApproval: 'Disetujui',
    );
    // InvoiceItem dengan kodeBarang yang TIDAK ADA di master produk
    // sehingga stok keluar (_deductStockForInvoice) akan melempar ArgumentError
    r.db.store.invoiceItems['INV-1-1'] = const InvoiceItemEntity(
      id: 'INV-1-1',
      invoiceId: 'INV-1',
      kodeBarang: 'KODE-TIDAK-ADA',
      namaBarang: 'Barang Gaib',
      qty: 100,
      hargaSatuan: 10000,
    );

    // Pastikan surat jalan belum ada
    expect(r.db.store.suratJalans['SJ-INV-1'], isNull);

    // Jalankan kirimPesanan -> harus melempar error karena barang tidak ditemukan di stok
    await expectLater(
      r.kirimPesanan(
        invoiceId: 'INV-1',
        namaKurir: 'Pak Budi',
        fotoKurir: 'foto.jpg',
      ),
      throwsA(isA<ArgumentError>()),
    );

    // Kritis: Surat jalan TIDAK BOLEH tersimpan jika stok keluar gagal!
    expect(r.db.store.suratJalans['SJ-INV-1'], isNull,
        reason: 'kegagalan disuntik di stok keluar tidak boleh meninggalkan surat jalan tersimpan');
    expect(r.db.store.invoices['INV-1']!.tanggalKirim, isNull);
  });
}
