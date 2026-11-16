import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('J10: ProductEntity menyimpan List<ResepBahan> terstruktur dan kompatibel data lama', () {
    const prod = ProductEntity(
      kodeBarang: 'CUP-16',
      namaBarang: 'Cup 16oz Sablon',
      resepBahan: [
        ResepBahan(kodeBahan: 'TINTA-HTM', namaBahan: 'Tinta Hitam', qtyPerPcs: 0.5, satuan: 'GR'),
        ResepBahan(kodeBahan: 'PACK-OPP', namaBahan: 'Plastik OPP', qtyPerPcs: 0.02, satuan: 'PCS'),
      ],
    );

    final fromJson = productEntityFromJson(prod.toJson());
    expect(fromJson.resepBahan.length, 2);
    expect(fromJson.resepBahan[0].kodeBahan, 'TINTA-HTM');
    expect(fromJson.resepBahan[0].qtyPerPcs, 0.5);
    expect(fromJson.resepBahan[1].satuan, 'PCS');

    final fromFs = ProductEntity.fromFirestore('CUP-16', prod.toFirestoreMap());
    expect(fromFs.resepBahan.length, 2);
    expect(fromFs.resepBahan[0], prod.resepBahan[0]);

    // Data lama tanpa key 'resepBahan' tetap bisa dibaca dan memakai cadangan catatan lama
    final legacyJson = Map<String, dynamic>.from(prod.toJson())..remove('resepBahan');
    final legacy = productEntityFromJson(legacyJson);
    expect(legacy.resepBahan, isEmpty);

    final fallback = legacy.resepDenganCadangan('Info BOM [BAHAN:TINTA-MRH=0.25;SOLVENT=0.1]');
    expect(fallback.length, 2);
    expect(fallback[0].kodeBahan, 'TINTA-MRH');
    expect(fallback[0].qtyPerPcs, 0.25);
    expect(fallback[1].kodeBahan, 'SOLVENT');
    expect(fallback[1].qtyPerPcs, 0.1);
  });

  test('J10: produksi selesai memotong stok bahan dari ProductEntity.resepBahan terstruktur dan cadangan catatan BOM', () async {
    final r = IndopackRepository(AppDatabase());

    await r.saveProduct(
      const ProductEntity(
        kodeBarang: 'TINTA-A',
        namaBarang: 'Tinta A',
        kategori: 'BAHAN',
        stockQty: 1000,
        hargaBeli: 100,
      ),
      isNew: true,
    );
    await r.saveProduct(
      const ProductEntity(
        kodeBarang: 'CUP-S',
        namaBarang: 'Cup Sablon Terstruktur',
        stockQty: 500,
        hargaBeli: 200,
        resepBahan: [
          ResepBahan(kodeBahan: 'TINTA-A', namaBahan: 'Tinta A', qtyPerPcs: 0.5, satuan: 'GR'),
        ],
      ),
      isNew: true,
    );
    await r.saveProductionTask(const ProductionTaskEntity(
      id: 'TSK-BOM-1',
      nomorTask: 'SPK-BOM-1',
      kodeBarang: 'CUP-S',
      namaBarang: 'Cup Sablon Terstruktur',
      qtyTarget: 100,
      deadlineTanggal: '2026-11-20',
      status: 'Proses',
    ));

    await r.updateProductionTaskStatus('TSK-BOM-1', 'Selesai', qtyReject: 0);

    // 100 pcs x 0.5 = 50 terpakai -> stok TINTA-A menjadi 950
    expect(r.db.store.products['TINTA-A']!.stockQty, 950);
  });
}
