import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/firestore_sync_manager.dart';
import 'package:gudangku/core/indopack_repository.dart'
    show AppDatabase, IndopackRepository;
import 'package:gudangku/core/stock_repository.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.onSyncWrite = null;
  });

  tearDown(() {
    FirestoreSyncManager.onSyncWrite = null;
  });

  test('I2: StockRepository extension menangani mutasi stok, FIFO, & opname', () async {
    final repo = IndopackRepository(AppDatabase());
    await repo.saveProduct(
      const ProductEntity(
        kodeBarang: 'CUP16',
        namaBarang: 'Cup 16oz',
        stockQty: 0,
        hargaBeli: 200,
      ),
      isNew: true,
    );

    await repo.recordManualStockMovement(
      kodeBarang: 'CUP16',
      qty: 100,
      tipe: 'MASUK',
      referensi: 'Restock Uji',
      hargaSatuan: 210,
      tanggal: '2026-11-01',
    );
    expect(repo.db.store.products['CUP16']?.stockQty, 100);
    expect(repo.getBatchesForProduct('CUP16').length, 1);

    final fifo = await repo.ambilStokFifo('CUP16', 40);
    expect(fifo.hpp, 210);
    expect(fifo.defisit, 0);
    expect(repo.getBatchesForProduct('CUP16').first.qtyTersisa, 60);

    final selaras = await repo.selaraskanBatch('CUP16');
    expect(selaras, 1);

    await repo.performStockOpname('CUP16', 90, 'Opname I2');
    expect(repo.db.store.products['CUP16']?.stockQty, 90);
    expect(repo.getBatchesForProduct('CUP16').fold<int>(0, (s, b) => s + b.qtyTersisa), 90);

    final sesi = await repo.terapkanSesiOpname({'CUP16': 85}, 'Sesi I2');
    expect(sesi, 1);
    expect(repo.db.store.products['CUP16']?.stockQty, 85);

    final lambat = await repo.stokLambatLaku(30, '2026-12-15');
    expect(lambat.any((e) => e.kodeBarang == 'CUP16'), isTrue);
  });
}
