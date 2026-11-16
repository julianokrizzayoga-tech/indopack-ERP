import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository repo;

  setUp(() {
    repo = IndopackRepository(AppDatabase());
  });

  group('J7: Harga Kontrak Customer Tetap (Pricelist Hierarki)', () {
    test('harga kontrak di hppCustomers tidak tertimpa harga promo di invoice terakhir', () async {
      const custId = 'CUST-RESTO-A';
      const kodeBarang = 'CUP-16-OVAL';

      // 1. Master produk harga jual 900
      repo.db.store.products[kodeBarang] = const ProductEntity(
        kodeBarang: kodeBarang,
        namaBarang: 'Cup 16 oz Oval',
        kategori: 'BODY',
        hargaJual: 900.0,
      );

      // 2. Kontrak khusus customer 850
      repo.db.store.hppCustomers['$custId|$kodeBarang'] = const HppCustomerEntity(
        id: '$custId|$kodeBarang',
        customerId: custId,
        kodeBarang: kodeBarang,
        hargaJual: 850.0,
      );

      // 3. Pernah ada invoice terakhir dengan harga promo/diskon 700
      repo.db.store.invoices['INV-PROMO-1'] = const InvoiceEntity(
        id: 'INV-PROMO-1',
        nomorInvoice: 'IPL/2026/001',
        customerId: custId,
        tanggal: '2026-11-01',
        statusPesanan: 'Selesai',
      );
      repo.db.store.invoiceItems['ITEM-1'] = const InvoiceItemEntity(
        id: 'ITEM-1',
        invoiceId: 'INV-PROMO-1',
        no: 1,
        kodeBarang: kodeBarang,
        namaBarang: 'Cup 16 oz Oval',
        qty: 1000,
        hargaSatuan: 700.0,
        subtotal: 700000.0,
      );

      // Pastikan transaksi promo masuk ke kebiasaanCustomer.hargaTerakhir
      final kebiasaan = await repo.kebiasaanCustomer(custId);
      expect(kebiasaan.hargaTerakhir[kodeBarang], 700.0);

      // Hierarki Odoo (J7): harga bawaan HARUS 850 (kontrak khusus), bukan 700 (promo lalu)
      final harga = await repo.hargaBawaanCustomer(custId, kodeBarang);
      expect(harga, 850.0);
    });

    test('customer tanpa kontrak khusus menggunakan harga transaksi terakhir', () async {
      const custId = 'CUST-REGULER-B';
      const kodeBarang = 'CUP-14-FLAT';

      // 1. Master produk 650
      repo.db.store.products[kodeBarang] = const ProductEntity(
        kodeBarang: kodeBarang,
        namaBarang: 'Cup 14 oz Flat',
        kategori: 'BODY',
        hargaJual: 650.0,
      );

      // 2. Tidak ada kontrak di hppCustomers atau specialPrices

      // 3. Transaksi terakhir 620
      repo.db.store.invoices['INV-REG-1'] = const InvoiceEntity(
        id: 'INV-REG-1',
        nomorInvoice: 'IPL/2026/002',
        customerId: custId,
        tanggal: '2026-11-05',
        statusPesanan: 'Selesai',
      );
      repo.db.store.invoiceItems['ITEM-2'] = const InvoiceItemEntity(
        id: 'ITEM-2',
        invoiceId: 'INV-REG-1',
        no: 1,
        kodeBarang: kodeBarang,
        namaBarang: 'Cup 14 oz Flat',
        qty: 2000,
        hargaSatuan: 620.0,
        subtotal: 1240000.0,
      );

      // Harga bawaan mengambil transaksi terakhir 620
      final harga = await repo.hargaBawaanCustomer(custId, kodeBarang);
      expect(harga, 620.0);
    });

    test('customer baru tanpa riwayat menggunakan harga master produk', () async {
      const custId = 'CUST-BARU-C';
      const kodeBarang = 'CUP-12-FLAT';

      repo.db.store.products[kodeBarang] = const ProductEntity(
        kodeBarang: kodeBarang,
        namaBarang: 'Cup 12 oz Flat',
        kategori: 'BODY',
        hargaJual: 550.0,
      );

      final harga = await repo.hargaBawaanCustomer(custId, kodeBarang);
      expect(harga, 550.0);
    });
  });
}
