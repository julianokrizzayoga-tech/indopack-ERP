import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository repo;

  setUp(() {
    repo = IndopackRepository(AppDatabase());
  });

  test('harga_customer.simpan_satu_sumber: saveCustomerSpecialPrice menyimpan ke HPP customer hargaJual', () async {
    await repo.saveCustomerSpecialPrice('CUST-1', 'CUP-12OZ', 850.0);

    // Tersimpan di HPP customer
    final hpp = repo.db.store.hppCustomers['CUST-1|CUP-12OZ'];
    expect(hpp, isNotNull);
    expect(hpp!.hargaJual, 850.0);
    expect(hpp.customerId, 'CUST-1');
    expect(hpp.kodeBarang, 'CUP-12OZ');

    // Data juga tersimpan di specialPrices untuk kompatibilitas data lama
    final sp = repo.db.specialPrices['SP-CUST-1-CUP-12OZ'];
    expect(sp, isNotNull);
    expect(sp!.hargaKhusus, 850.0);

    // Terbaca lewat getCustomerPriceForProduct
    final harga = await repo.getCustomerPriceForProduct('CUST-1', 'CUP-12OZ');
    expect(harga, 850.0);
  });

  test('harga_customer.update_hpp_ada: update harga customer mempertahankan rincian resep HPP yang ada', () async {
    // Siapkan HPP customer yang sudah punya resep modal & target margin
    const hppAwal = HppCustomerEntity(
      id: 'CUST-2|CUP-16OZ',
      customerId: 'CUST-2',
      kodeBarang: 'CUP-16OZ',
      modalSablon: 120.0,
      targetMargin: 25.0,
      catatan: 'Desain khusus',
      hargaJual: 900.0,
    );
    await repo.simpanHppCustomer(hppAwal);

    // Layar harga khusus mengubah harga
    await repo.saveCustomerSpecialPrice('CUST-2', 'CUP-16OZ', 950.0);

    final hppUpdate = repo.db.store.hppCustomers['CUST-2|CUP-16OZ'];
    expect(hppUpdate, isNotNull);
    expect(hppUpdate!.hargaJual, 950.0);
    // Rincian resep tidak hilang
    expect(hppUpdate.modalSablon, 120.0);
    expect(hppUpdate.targetMargin, 25.0);
    expect(hppUpdate.catatan, 'Desain khusus');
  });

  test('harga_customer.fallback_data_lama: data lama hanya di specialPrices tetap terbaca', () async {
    // Simulasi data lama yang hanya ada di specialPrices (belum pernah dibuat HPP customer)
    const spLama = CustomerSpecialPriceEntity(
      id: 'SP-CUST-LAMA-BOWL-500',
      customerId: 'CUST-LAMA',
      kodeBarang: 'BOWL-500',
      hargaKhusus: 1100.0,
    );
    repo.db.specialPrices[spLama.id] = spLama;

    // Pastikan tidak ada di hppCustomers
    expect(repo.db.store.hppCustomers.containsKey('CUST-LAMA|BOWL-500'), isFalse);

    // Tetap terbaca dengan hargaKhusus lama
    final harga = await repo.getCustomerPriceForProduct('CUST-LAMA', 'BOWL-500');
    expect(harga, 1100.0);

    // Muncul di daftarHargaKhususCustomer
    final daftar = repo.daftarHargaKhususCustomer('CUST-LAMA');
    expect(daftar.length, 1);
    expect(daftar.first.kodeBarang, 'BOWL-500');
    expect(daftar.first.hargaKhusus, 1100.0);
  });

  test('harga_customer.daftar: menyatukan HPP customer dan data lama tanpa duplikasi', () {
    // 1. Barang dari HPP Customer (hargaJual: 800)
    repo.db.store.hppCustomers['CUST-3|ITEM-A'] = const HppCustomerEntity(
      id: 'CUST-3|ITEM-A',
      customerId: 'CUST-3',
      kodeBarang: 'ITEM-A',
      hargaJual: 800.0,
    );
    // Data lama di specialPrices untuk ITEM-A (misal harga lama 750)
    repo.db.specialPrices['SP-CUST-3-ITEM-A'] = const CustomerSpecialPriceEntity(
      id: 'SP-CUST-3-ITEM-A',
      customerId: 'CUST-3',
      kodeBarang: 'ITEM-A',
      hargaKhusus: 750.0,
    );

    // 2. Barang yang hanya ada di data lama specialPrices (ITEM-B)
    repo.db.specialPrices['SP-CUST-3-ITEM-B'] = const CustomerSpecialPriceEntity(
      id: 'SP-CUST-3-ITEM-B',
      customerId: 'CUST-3',
      kodeBarang: 'ITEM-B',
      hargaKhusus: 600.0,
    );

    final list = repo.daftarHargaKhususCustomer('CUST-3');
    expect(list.length, 2);

    // ITEM-A mengambil harga dari HPP customer (800, bukan 750)
    final itemA = list.firstWhere((x) => x.kodeBarang == 'ITEM-A');
    expect(itemA.hargaKhusus, 800.0);

    // ITEM-B mengambil harga dari data lama specialPrices (600)
    final itemB = list.firstWhere((x) => x.kodeBarang == 'ITEM-B');
    expect(itemB.hargaKhusus, 600.0);
  });
}
