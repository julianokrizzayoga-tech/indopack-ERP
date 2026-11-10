import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/hpp_baris.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', hargaBeli: 1000, stockQty: 5000), isNew: true);
    await r.saveProduct(const ProductEntity(kodeBarang: 'LID', namaBarang: 'Tutup PET 12', hargaBeli: 100, stockQty: 5000, kategori: 'TUTUP'), isNew: true);
    r.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Kopi A');
    r.db.store.customers['C2'] = const CustomerEntity(id: 'C2', namaCustomer: 'Kopi B');
    await r.simpanHppCustomer(const HppCustomerEntity(customerId: 'C2', kodeBarang: 'PET12', kodeTutup: 'LID', modalSablon: 35));
  });

  Future<InvoiceItemEntity> buat(String id, String cust, {required bool tutup}) async {
    final inv = InvoiceEntity(id: id, nomorInvoice: id, tanggal: '2026-11-09', customerId: cust, subtotal: 1500000, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 1500000, statusPesanan: 'Diproses', createdAt: 1);
    final it = InvoiceItemEntity(
        id: '$id-1', invoiceId: id, no: 1, kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 1000, hargaSatuan: 1500, subtotal: 1500000,
        printSablon: 'Sablon 1 Warna', pairedKodeBarang: tutup ? 'LID' : null, warnaTutup: tutup ? 'Tutup PET 12' : null, qtyTutup: tutup ? 1000 : 0);
    await r.createInvoiceAtomic(inv, [it]);
    return r.db.store.invoiceItems['$id-1']!;
  }

  test('hpp.tutupDipilih: tutup bundel ikut modal walau customer belum punya HPP', () async {
    final a = await buat('A', 'C1', tutup: true);
    expect(a.modalTutup, 100);
    expect(a.totalModalPerPcs, 1100);
  });

  test('hpp.tanpaTutup: tutup di HPP customer tidak ikut kalau pesanan tanpa tutup', () async {
    final b = await buat('B', 'C2', tutup: false);
    expect(b.modalTutup, 0);
    expect(b.totalModalPerPcs, 1035);
  });

  test('hpp.fee: fee marketing per pcs dari tabel owner, nol kalau tanpa marketing', () {
    const it = InvoiceItemEntity(id: 'x', invoiceId: 'I', no: 1, kodeBarang: 'PET12', namaBarang: 'PET', qty: 1000, hargaSatuan: 1500, subtotal: 1500000);
    expect(feeMarketingPerPcs(it, marketing: 'Muslim', subtotalPesanan: 1500000), closeTo(90, 1e-9)); // < 2,5 jt = 6%
    expect(feeMarketingPerPcs(it, marketing: 'Muslim', subtotalPesanan: 8000000), closeTo(60, 1e-9)); // 5-10 jt = 4%
    expect(feeMarketingPerPcs(it, marketing: null, subtotalPesanan: 1500000), 0);
  });

  test('hpp.tutupTerpisah: baris tutup sendiri tidak dihitung lagi di baris cup', () {
    const it = InvoiceItemEntity(id: 'x', invoiceId: 'I', no: 1, kodeBarang: 'PET12', namaBarang: 'PET', qty: 1000, hargaSatuan: 1, subtotal: 1, pairedKodeBarang: 'LID', qtyTutup: 500);
    expect(modalTutupPerPcs(it, tutupTerpisah: true, hargaTutup: 100), 0);
    expect(modalTutupPerPcs(it, tutupTerpisah: false, hargaTutup: 100), 50);
  });
}
