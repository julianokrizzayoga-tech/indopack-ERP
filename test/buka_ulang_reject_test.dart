import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('produksi.bukaUlang: buka ulang tugas selesai tidak menggandakan qtyReject', () async {
    final r = IndopackRepository(AppDatabase());
    r.db.store.products['CUP'] = const ProductEntity(
      kodeBarang: 'CUP', namaBarang: 'Cup 16oz', stockQty: 500,
      hargaBeli: 100, harga: 200,
    );
    r.db.store.productionTasks['T'] = const ProductionTaskEntity(
      id: 'T', nomorTask: 'PRD-BU', kodeBarang: 'CUP', namaBarang: 'Cup 16oz',
      qtyTarget: 200, deadlineTanggal: '2026-11-15', status: 'Proses',
    );

    // Selesaikan pertama kali dengan reject 50
    await r.updateProductionTaskStatus('T', 'Selesai', qtyReject: 50);
    expect(r.db.store.productionTasks['T']!.qtyReject, 50);

    // Buka ulang
    await r.updateProductionTaskStatus('T', 'Proses');

    // Selesaikan kedua kali dengan reject 50
    await r.updateProductionTaskStatus('T', 'Selesai', qtyReject: 50);

    // Harusnya total REJECT 50, bukan 100
    expect(r.db.store.productionTasks['T']!.qtyReject, 50,
        reason: 'buka ulang harus mereset qtyReject, '
            'sehingga selesai kedua kali tidak menggandakan');
  });
}
