import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.onSyncWrite = null;
  });
  tearDown(() {
    FirestoreSyncManager.onSyncWrite = null;
  });

  test('terimaPo.atomik: kegagalan disuntik di tengah tidak meninggalkan stok di antrean server', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PO-ITEM-1', namaBarang: 'Item 1', hargaBeli: 1000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'SUP-ATOMIK', nama: 'CV Atomik', terminHari: 30));

    // PO dengan hargaSatuan 0: restockManual berhasil menulis stok & batch (dan men-sync ke awan),
    // tapi saat mencatat hutang tempo (recordSupplierDebtOnReceipt), melempar ArgumentError('Nominal hutang harus > 0').
    const po = PurchaseOrderEntity(
      id: 'PO-TEST-1',
      nomorPO: 'PO/IPL/2611/001',
      supplierId: 'SUP-ATOMIK',
      tanggalPesan: '2026-11-10',
      status: 'Dipesan',
      totalHarga: 0,
    );
    const item = PurchaseOrderItemEntity(
      id: 'PO-TEST-IT1',
      poId: 'PO-TEST-1',
      kodeBarang: 'PO-ITEM-1',
      namaBarang: 'Item 1',
      qty: 100,
      hargaSatuan: 0,
      subtotal: 0,
    );
    await r.createPurchaseOrder(po, [item]);

    final syncedCollections = <String>[];
    FirestoreSyncManager.onSyncWrite = (collection, id, data) {
      syncedCollections.add(collection);
    };

    await expectLater(
      terimaPo(
        r,
        po: po,
        supplier: 'CV Atomik',
        baris: const [BarisTerima(item, 100)],
        tempo: true,
      ),
      throwsArgumentError,
    );

    // Kritis: Tidak boleh ada 'stock_batches' atau 'products' terkirim/terantre ke server
    // jika transaksi terimaPo gagal di tengah jalan (mis. hutang gagal dicatat)!
    expect(
      syncedCollections.where((c) => c == 'stock_batches' || c == 'products'),
      isEmpty,
      reason: 'tidak ada stok tanpa hutang di antrean server saat terimaPo gagal di tengah',
    );
  });
}
