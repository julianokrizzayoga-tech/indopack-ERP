import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/firestore_sync_manager.dart'
    show FirestoreSyncManager;
import 'package:gudangku/core/indopack_repository.dart'
    show AppDatabase, IndopackRepository, LedgerRepository;
import 'package:gudangku/core/sync_service.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.serviceOverride = null;
  });

  tearDown(() {
    FirestoreSyncManager.serviceOverride = null;
  });

  test('I3: MockSyncService mencatat semua operasi sinkron secara lokal tanpa Firebase', () async {
    final mock = MockSyncService();
    expect(mock, isA<SyncService>());

    await mock.syncProduct(
      const ProductEntity(kodeBarang: 'P1', namaBarang: 'Cup 14oz', stockQty: 50),
      10,
    );
    await mock.syncInvoice(
      const InvoiceEntity(
        id: 'INV-1',
        nomorInvoice: 'INV/01',
        tanggal: '2026-11-16',
        customerId: 'C1',
      ),
    );
    await mock.syncTutupBuku('2026-10-31');
    final no1 = await mock.ambilUrutanNomor('inv_202611', 1);
    final no2 = await mock.ambilUrutanNomor('inv_202611', 1);

    expect(no1, 1);
    expect(no2, 2);
    expect(mock.ops.map((e) => e.op), containsAll(['syncProduct', 'syncInvoice', 'syncTutupBuku']));
    expect(mock.ops.first.data['deltaStok'], 10);
  });

  test('I3: FirestoreSyncManager.serviceOverride dan IndopackRepository.sync mengarahkan domain ke SyncService', () async {
    final mock = MockSyncService();
    FirestoreSyncManager.serviceOverride = mock;
    final repo = IndopackRepository(AppDatabase(), mock);
    expect(repo.sync, same(mock));

    await repo.saveProduct(
      const ProductEntity(kodeBarang: 'P2', namaBarang: 'Tutup Datar', stockQty: 20),
      isNew: true,
    );
    await repo.tutupBuku('2026-10-31', '2026-11-10');

    expect(mock.ops.any((e) => e.collection == 'system' && e.id == 'tutup_buku'), isTrue);
  });
}
