import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.onSyncWrite = null;
  });

  test('alokasiOngkirBaris.proporsionalGanjil: ongkir 100rb dibagi 3 baris sama tepat 100rb tanpa selisih', () {
    const it1 = PurchaseOrderItemEntity(id: 'I1', poId: 'PO1', kodeBarang: 'K1', namaBarang: 'B1', qty: 100, hargaSatuan: 1000, subtotal: 100000);
    const it2 = PurchaseOrderItemEntity(id: 'I2', poId: 'PO1', kodeBarang: 'K2', namaBarang: 'B2', qty: 100, hargaSatuan: 1000, subtotal: 100000);
    const it3 = PurchaseOrderItemEntity(id: 'I3', poId: 'PO1', kodeBarang: 'K3', namaBarang: 'B3', qty: 100, hargaSatuan: 1000, subtotal: 100000);
    const baris = [BarisTerima(it1, 100), BarisTerima(it2, 100), BarisTerima(it3, 100)];

    final hasil = alokasiOngkirBaris(baris, 100000);
    expect(hasil, [33334.0, 33333.0, 33333.0]);
    expect(hasil.fold<double>(0.0, (a, b) => a + b), 100000.0);
  });

  test('alokasiOngkirBaris.rataPerPcsGanjil: rata pcs 3 baris jumlah alokasi tepat 100rb', () {
    const it1 = PurchaseOrderItemEntity(id: 'I1', poId: 'PO1', kodeBarang: 'K1', namaBarang: 'B1', qty: 100, hargaSatuan: 1000, subtotal: 100000);
    const it2 = PurchaseOrderItemEntity(id: 'I2', poId: 'PO1', kodeBarang: 'K2', namaBarang: 'B2', qty: 100, hargaSatuan: 2000, subtotal: 200000);
    const it3 = PurchaseOrderItemEntity(id: 'I3', poId: 'PO1', kodeBarang: 'K3', namaBarang: 'B3', qty: 100, hargaSatuan: 3000, subtotal: 300000);
    const baris = [BarisTerima(it1, 100), BarisTerima(it2, 100), BarisTerima(it3, 100)];

    final hasil = alokasiOngkirBaris(baris, 100000, rataPerPcs: true);
    expect(hasil, [33334.0, 33333.0, 33333.0]);
    expect(hasil.fold<double>(0.0, (a, b) => a + b), 100000.0);
  });

  test('terimaPo.ongkirLargestRemainder: terima 3 baris proporsi ganjil ongkir 100rb modal batch & kliring 2150 tepat', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'G1', namaBarang: 'Cup G1', hargaBeli: 1000), isNew: true);
    await r.saveProduct(const ProductEntity(kodeBarang: 'G2', namaBarang: 'Cup G2', hargaBeli: 1000), isNew: true);
    await r.saveProduct(const ProductEntity(kodeBarang: 'G3', namaBarang: 'Cup G3', hargaBeli: 1000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'SUP-G', nama: 'PT Ganjil', terminHari: 30));

    const po = PurchaseOrderEntity(
      id: 'PO-GANJIL',
      nomorPO: 'PO/IPL/2611/099',
      supplierId: 'SUP-G',
      tanggalPesan: '2026-11-10',
      status: 'Dipesan',
      totalHarga: 300000,
    );
    const it1 = PurchaseOrderItemEntity(id: 'IT-G1', poId: 'PO-GANJIL', kodeBarang: 'G1', namaBarang: 'Cup G1', qty: 100, hargaSatuan: 1000, subtotal: 100000);
    const it2 = PurchaseOrderItemEntity(id: 'IT-G2', poId: 'PO-GANJIL', kodeBarang: 'G2', namaBarang: 'Cup G2', qty: 100, hargaSatuan: 1000, subtotal: 100000);
    const it3 = PurchaseOrderItemEntity(id: 'IT-G3', poId: 'PO-GANJIL', kodeBarang: 'G3', namaBarang: 'Cup G3', qty: 100, hargaSatuan: 1000, subtotal: 100000);
    await r.createPurchaseOrder(po, const [it1, it2, it3]);

    await terimaPo(
      r,
      po: po,
      supplier: 'PT Ganjil',
      baris: const [BarisTerima(it1, 100), BarisTerima(it2, 100), BarisTerima(it3, 100)],
      ongkir: 100000,
      tanggal: '2026-11-10',
    );

    final batches = r.db.stockBatches.where((b) => b.noPoPabrik == 'PO/IPL/2611/099').toList();
    expect(batches.length, 3);
    final totalOngkirBatch = batches.fold<int>(
      0,
      (s, b) => s + ((b.hargaBeliPabrik - 1000) * b.qtyMasuk).round(),
    );
    expect(totalOngkirBatch, 100000);

    await r.postingJurnal('2026-11-10');
    final debitPersediaan = r.db.store.jurnalBaris
        .where((b) => b.akun == Akun.PERSEDIAAN)
        .fold<double>(0.0, (s, b) => s + b.debit - b.kredit);
    expect(debitPersediaan, 400000.0);

    final saldoKliring2150 = r.db.store.jurnalBaris
        .where((b) => b.akun == Akun.PEMBELIAN_BELUM_DITAGIH)
        .fold<double>(0.0, (s, b) => s + b.kredit - b.debit);
    // 400.000 masuk stok - 100.000 kas ongkir - 300.000 utang PO = 0.0 tepat tanpa sisa Rp1!
    expect(saldoKliring2150, 0.0);
  });
}
