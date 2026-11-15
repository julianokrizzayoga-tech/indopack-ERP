import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  group('H6 (P2-6): ambilStokFifo eksplisit defisit', () {
    test('permintaan 100 pcs dari batch 80 pcs mengembalikan defisit 20 dan peringatan', () async {
      final r = IndopackRepository(AppDatabase());

      await r.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-H6',
          namaBarang: 'Cup H6',
          hargaBeli: 1000.0,
          hargaJual: 1500.0,
          stockQty: 0,
        ),
        isNew: true,
      );

      // Catat batch dengan sisa 80 pcs @ 900
      r.db.stockBatches.add(
        const StockBatchEntity(
          id: 'BATCH-H6-01',
          kodeBarang: 'CUP-H6',
          qtyMasuk: 80,
          qtyTersisa: 80,
          hargaBeliPabrik: 900.0,
          tanggalMasuk: 1730419200000,
        ),
      );

      final hasil = await r.ambilStokFifo('CUP-H6', 100);

      expect(hasil.defisit, 20, reason: 'Kekurangan stok 20 pcs harus tercatat eksplisit');
      expect(hasil.rincian.length, 1, reason: 'Hanya 1 batch yang terpakai');
      expect(hasil.rincian.first.qty, 80, reason: 'Batch hanya diambil 80 pcs');
      expect(hasil.asal.contains('DEFISIT'), isTrue,
          reason: 'Keterangan asal harus mencantumkan peringatan DEFISIT');
      expect(r.db.stockBatches.first.qtyTersisa, 0,
          reason: 'Sisa batch harus menjadi 0');
    });
  });
}
