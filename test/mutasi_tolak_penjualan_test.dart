import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IndopackRepository repo;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    repo = IndopackRepository(AppDatabase());
  });

  test('bank.tolak_penjualan: mutasi masuk 2 jt ada invoice terbuka 2 jt -> catat massal Penjualan ditolak', () async {
    // 1. Ada customer & invoice terbuka 2 jt
    repo.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Kopi Kenangan');
    repo.db.store.invoices['INV-2JT'] = const InvoiceEntity(
      id: 'INV-2JT',
      nomorInvoice: 'INV/2026/0002',
      customerId: 'C1',
      subtotal: 2000000,
      totalAkhir: 2000000,
      remainingAmount: 2000000,
      statusApproval: 'Disetujui',
      statusPesanan: 'Diproses',
      tanggal: '2026-11-10',
    );

    // 2. Ada mutasi bank masuk 2 jt
    const mutasi = BankMutationEntity(
      id: 'MUT-001',
      tanggal: '2026-11-10',
      nominal: 2000000,
      keterangan: '[MASUK] Transfer dari Kopi Kenangan',
      isMatched: false,
    );
    repo.db.bankMutations.add(mutasi);

    // 3. Catat massal sebagai Penjualan harus DITOLAK
    expect(
      () => repo.catatMutasiKeKas([
        (mutasiId: 'MUT-001', kategori: 'Penjualan', keterangan: 'Transfer customer'),
      ]),
      throwsA(isA<ArgumentError>().having(
        (e) => e.message,
        'message',
        anyOf(contains('lunasiDariMutasi'), contains('invoice terbuka')),
      )),
      reason: 'Mutasi masuk yang cocok dengan invoice terbuka tidak boleh dicatat sebagai Penjualan langsung',
    );
  });
}
