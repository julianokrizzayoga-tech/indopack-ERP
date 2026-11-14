import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/retur_supplier.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('retur.supplier: ganti nama supplier, retur tetap memotong hutang supplier itu lewat supplierId', () async {
    final r = IndopackRepository(AppDatabase());

    // 1. Setup supplier awal
    r.db.store.suppliers['SUP-1'] = const SupplierEntity(
      id: 'SUP-1',
      nama: 'Pabrik Plastik Lama',
    );
    r.db.store.products['CUP'] = const ProductEntity(
      kodeBarang: 'CUP',
      namaBarang: 'Cup 16oz',
      hargaBeli: 200,
      harga: 300,
      stockQty: 500,
    );

    // 2. Ada batch stok dan hutang pembelian ke supplier itu
    await r.recordIncomingStockBatch(
      kodeBarang: 'CUP',
      qty: 500,
      hppSatuan: 200,
      noPoOrRef: 'PO-001',
      supplierId: 'SUP-1',
    );
    final hutangAwal = HutangPiutangEntity(
      id: 'HTG-PO-001',
      tipe: 'HUTANG',
      pihak: 'Pabrik Plastik Lama',
      pihakId: 'SUP-1',
      keterangan: 'Hutang pembelian PO-001',
      nominal: 100000,
      tanggal: '2026-11-01',
      statusFaktur: 'TERBIT',
    );
    r.db.store.hutangPiutangs['HTG-PO-001'] = hutangAwal;

    // Pastikan hutang terbuka terdeteksi
    expect(r.hutangPembelianTerbuka('Pabrik Plastik Lama').length, 1);

    // 3. Supplier diganti namanya
    r.db.store.suppliers['SUP-1'] = const SupplierEntity(
      id: 'SUP-1',
      nama: 'PT Mitra Plastik Baru',
    );

    // 4. Retur 100 pcs barang ke supplier dengan supplierId 'SUP-1'
    final nilai = await r.returKeSupplier(
      kodeBarang: 'CUP',
      qty: 100,
      supplier: 'PT Mitra Plastik Baru',
      supplierId: 'SUP-1',
      alasan: 'Cacat produksi',
    );

    expect(nilai, 20000);

    // 5. Hutang harus terpotong dari 100.000 menjadi 80.000 (bukan jadi piutang baru)
    final sisa = r.sisaHutangPiutang(r.db.store.hutangPiutangs['HTG-PO-001']!);
    expect(sisa, 80000, reason: 'retur ke supplier tetap memotong hutang walaupun nama supplier sudah diganti');

    // Tidak boleh ada piutang baru yang salah terbit
    final adaPiutang = r.db.store.hutangPiutangs.values.any((h) => h.tipe == 'PIUTANG');
    expect(adaPiutang, isFalse, reason: 'karena hutang masih cukup, tidak boleh jadi piutang');
  });
}
