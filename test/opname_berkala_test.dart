import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/opname.dart';
import 'package:gudangku/core/opname_berkala.dart';
import 'package:gudangku/main.dart';

void main() {
  final hariIni = DateTime(2026, 11, 5);

  ProductEntity barang(String k, {int stok = 100, String? terakhir}) =>
      ProductEntity(kodeBarang: k, namaBarang: k, stockQty: stok, hargaBeli: 100, opnameTerakhir: terakhir);

  StockMovementEntity keluar(String k, int qty, {int hariLalu = 1}) => StockMovementEntity(
        id: 0,
        tanggal: '',
        timestamp: hariIni.subtract(Duration(days: hariLalu)).millisecondsSinceEpoch,
        kodeBarang: k,
        tipe: 'KELUAR',
        qty: qty,
        referensi: '',
        saldoSetelah: 0,
      );

  test('laris: 20% teratas dari pengeluaran 30 hari, yang lebih lama tidak dihitung', () {
    final semua = [for (var i = 0; i < 10; i++) barang('B$i')];
    final laris = barangLaris(semua, [keluar('B1', 500), keluar('B2', 300), keluar('B3', 100), keluar('B4', 9999, hariLalu: 40)], hariIni);
    expect(laris, {'B1', 'B2'});
  });

  test('tanpa penjualan tidak ada yang laris', () {
    expect(barangLaris([barang('A')], const [], hariIni), isEmpty);
  });

  test('laris jatuh tempo 7 hari, biasa 30 hari', () {
    final semua = [
      barang('LARIS', terakhir: '2026-10-29'), // 7 hari lalu
      barang('LARIS2', terakhir: '2026-11-01'),
      barang('BIASA', terakhir: '2026-10-06'), // 30 hari lalu
      barang('BIASA2', terakhir: '2026-10-07'), // 29 hari lalu
      for (var i = 0; i < 6; i++) barang('X$i', terakhir: '2026-11-04'),
    ];
    final j = jadwalOpname(semua, [keluar('LARIS', 50), keluar('LARIS2', 40)], hariIni);
    expect(j.map((e) => e.produk.kodeBarang), ['LARIS', 'BIASA']);
    expect(j.first.laris, isTrue);
  });

  test('belum pernah dihitung jatuh tempo; stok kosong dilewati; urutan terlama dulu', () {
    final j = jadwalOpname([
      barang('BARU', terakhir: '2026-10-01'),
      barang('LAMA'),
      barang('KOSONG', stok: 0),
    ], const [], hariIni);
    expect(j.map((e) => e.produk.kodeBarang), ['LAMA', 'BARU']);
    expect(j.first.hariSejakDihitung, isNull);
  });

  test('tutup sesi menandai semua barang dihitung, termasuk yang menunggu ACC dan tanpa selisih', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final db = AppDatabase();
    final repo = IndopackRepository(db);
    db.store.products['A'] = barang('A');
    db.store.products['B'] = barang('B');
    db.store.products['C'] = barang('C');
    await repo.tutupSesiOpname(repo.barisOpname({'A': 100, 'B': 50}, {'A': 100, 'B': 100}), alasan: 'Rusak', oleh: 'op', batasAcc: 0, hariIni: '2026-11-05');
    expect(db.store.products['A']!.opnameTerakhir, '2026-11-05');
    expect(db.store.products['B']!.opnameTerakhir, '2026-11-05');
    expect(db.store.products['C']!.opnameTerakhir, isNull);
    expect(repo.jadwalOpnameHariIni(hariIni).map((e) => e.produk.kodeBarang), ['C']);

    await repo.tutupSesiOpname(repo.barisOpname({'C': 100}, {'C': 100}), alasan: '', oleh: 'op', batasAcc: 0);
    expect(DateTime.tryParse(db.store.products['C']!.opnameTerakhir!), isNotNull, reason: 'tanggal bawaan bisa dibaca jadwal');
  });

  test('tanggal hitung ikut tersimpan dan tersinkron', () {
    final p = barang('A', terakhir: '2026-11-05');
    expect(p.toFirestoreMap()['opnameTerakhir'], '2026-11-05');
    expect(ProductEntity.fromFirestore('A', p.toFirestoreMap()).opnameTerakhir, '2026-11-05');
    expect(productEntityFromJson(p.toJson()).opnameTerakhir, '2026-11-05');
    expect(p.copyWith(stockQty: 1).opnameTerakhir, '2026-11-05');
  });
}
