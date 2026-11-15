import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  group('H5 (P2-5): tambahBarangPesanan validasi stok', () {
    test('tambah barang melebihi stok tersedia melempar exception dan baris pesanan tidak bertambah', () async {
      final r = IndopackRepository(AppDatabase());

      // Setup produk dengan stockQty: 100
      await r.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-H5',
          namaBarang: 'Cup H5',
          material: 'PP',
          ukuran: '16 oz',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          kategori: 'BODY',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 100,
        ),
        isNew: true,
      );
      r.db.store.customers['CUST-H5'] = const CustomerEntity(
        id: 'CUST-H5',
        namaCustomer: 'PT Tester H5',
      );

      // Buat invoice dengan 50 pcs sudah ada
      final invoice = InvoiceEntity(
        id: 'INV-H5',
        nomorInvoice: 'INV/H5/01',
        customerId: 'CUST-H5',
        tanggal: '2026-11-15',
        subtotal: 250000.0,
        totalAkhir: 250000.0,
        downPayment: 0,
        remainingAmount: 250000.0,
        statusApproval: 'Disetujui',
        statusPesanan: 'Diproses',
      );
      final itemA = const InvoiceItemEntity(
        id: 'IT-H5-A',
        invoiceId: 'INV-H5',
        no: 1,
        kodeBarang: 'CUP-H5',
        namaBarang: 'Cup H5',
        qty: 50,
        hargaSatuan: 5000,
        subtotal: 250000.0,
        totalModalPerPcs: 300.0,
      );
      await r.createInvoiceAtomic(
        invoice,
        [itemA],
        catatKeCashflow: false,
        rekeningSumber: 'Kas Tunai',
      );

      // Coba tambah 60 pcs lagi (total mau 110, tapi stok hanya 100)
      final itemB = InvoiceItemEntity(
        id: 'IT-H5-B',
        invoiceId: 'INV-H5',
        no: 2,
        kodeBarang: 'CUP-H5',
        namaBarang: 'Cup H5',
        qty: 60,
        hargaSatuan: 5000,
        subtotal: 300000.0,
        totalModalPerPcs: 300.0,
      );

      // Harus melempar exception dan invoice item tidak bertambah
      await expectLater(
        r.tambahBarangPesanan('INV-H5', itemB),
        throwsA(isA<ArgumentError>()),
        reason: 'Menambah barang melebihi stok harus melempar exception',
      );

      // Verifikasi: baris pesanan tidak bertambah (masih hanya 1 baris)
      final itemsSetelah = r.db.store.invoiceItems.values
          .where((i) => i.invoiceId == 'INV-H5')
          .toList();
      expect(itemsSetelah.length, 1,
          reason: 'Baris pesanan tidak boleh bertambah saat stok tidak cukup');
    });
  });
}