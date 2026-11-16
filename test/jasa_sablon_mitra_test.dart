import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.serviceOverride = null;
  });

  test('I7: _catatJasaSablon memilih mitraId spesifik pada ProductionTaskEntity & fallback bila null', () async {
    final repo = IndopackRepository(AppDatabase());
    repo.db.store.suppliers['SUP-A'] = const SupplierEntity(
      id: 'SUP-A',
      nama: 'Mitra Alpha',
      tarifSablonPerPcs: 300,
      terminHari: 14,
    );
    repo.db.store.suppliers['SUP-B'] = const SupplierEntity(
      id: 'SUP-B',
      nama: 'Mitra Beta',
      tarifSablonPerPcs: 500,
      terminHari: 30,
    );

    const taskKhusus = ProductionTaskEntity(
      id: 'TSK-1',
      nomorTask: 'SPK-001',
      kodeBarang: 'CUP14',
      namaBarang: 'Cup 14oz',
      qtyTarget: 1000,
      deadlineTanggal: '2026-11-20',
      operator: 'Mitra Beta',
      mitraId: 'SUP-B',
    );
    expect(taskKhusus.mitraId, 'SUP-B');
    expect(
      ProductionTaskEntity.fromFirestore('TSK-1', taskKhusus.toFirestoreMap()).mitraId,
      'SUP-B',
    );
    expect(
      productionTaskEntityFromJson(taskKhusus.toJson()).mitraId,
      'SUP-B',
    );
    expect(taskKhusus.copyWith(mitraId: null).mitraId, isNull);

    repo.db.store.productionTasks['TSK-1'] = taskKhusus;
    await repo.updateProductionTaskStatus('TSK-1', 'Selesai', qtyReject: 20);

    final hp1 = repo.db.store.hutangPiutangs['HTG-SABLON-TSK-1'];
    expect(hp1, isNotNull);
    expect(hp1!.pihak, 'Mitra Beta');
    expect(hp1.pihakId, 'SUP-B');
    expect(hp1.nominal, 1020 * 500.0);

    // Task tanpa mitraId tetap fallback ke supplier pertama yang memiliki tarifSablonPerPcs > 0
    const taskFallback = ProductionTaskEntity(
      id: 'TSK-2',
      nomorTask: 'SPK-002',
      kodeBarang: 'CUP14',
      namaBarang: 'Cup 14oz',
      qtyTarget: 1000,
      deadlineTanggal: '2026-11-20',
      operator: 'Sablon Luar',
    );
    repo.db.store.productionTasks['TSK-2'] = taskFallback;
    await repo.updateProductionTaskStatus('TSK-2', 'Selesai');

    final hp2 = repo.db.store.hutangPiutangs['HTG-SABLON-TSK-2'];
    expect(hp2, isNotNull);
    expect(hp2!.pihak, 'Mitra Alpha');
    expect(hp2.pihakId, 'SUP-A');
    expect(hp2.nominal, 1000 * 300.0);
  });
}
