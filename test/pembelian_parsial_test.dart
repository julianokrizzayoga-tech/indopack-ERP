import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;
  const po = PurchaseOrderEntity(
    id: 'PO-PAR-1',
    nomorPO: 'PO/IPL/2611/099',
    supplierId: 'S-1',
    tanggalPesan: '2026-11-26',
    status: 'Dikirim Supplier',
    totalHarga: 2500000,
  );
  const item = PurchaseOrderItemEntity(
    id: 'PO-PAR-1-0',
    poId: 'PO-PAR-1',
    kodeBarang: 'PP16',
    namaBarang: 'Cup PP 16oz',
    qty: 10000,
    hargaSatuan: 250,
    subtotal: 2500000,
  );

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    await r.saveProduct(
      const ProductEntity(kodeBarang: 'PP16', namaBarang: 'Cup PP 16oz', hargaBeli: 250),
      isNew: true,
    );
    await r.saveSupplier(
      const SupplierEntity(id: 'S-1', nama: 'PT Sumber Kemasan Multi', alamat: 'Tangerang', terminHari: 14),
    );
    await r.createPurchaseOrder(po, [item]);
  });

  test('Penerimaan PO bertahap: tahap 1 -> Parsial (4.000 pcs), tahap 2 -> Diterima (10.000 pcs)', () async {
    // Tahap 1: terima 4.000 dari 10.000 pcs
    await terimaPo(
      r,
      po: po,
      supplier: 'PT Sumber Kemasan Multi',
      baris: const [BarisTerima(item, 4000)],
      ongkir: 100000,
      tanggal: '2026-11-26',
    );

    final poTahap1 = r.db.store.purchaseOrders['PO-PAR-1']!;
    expect(poTahap1.status, 'Parsial');
    expect(poTahap1.ongkir, 100000);
    expect(r.getProductByKode('PP16')!.stockQty, 4000);
    expect(qtyDiterimaPo(r, poTahap1)['PP16'], 4000);

    // Tahap 2: terima sisa 6.000 pcs -> lunas jumlah pesanan
    await terimaPo(
      r,
      po: poTahap1,
      supplier: 'PT Sumber Kemasan Multi',
      baris: const [BarisTerima(item, 6000)],
      ongkir: 150000,
      tanggal: '2026-11-27',
    );

    final poTahap2 = r.db.store.purchaseOrders['PO-PAR-1']!;
    expect(poTahap2.status, 'Diterima');
    expect(poTahap2.ongkir, 250000);
    expect(r.getProductByKode('PP16')!.stockQty, 10000);
    expect(qtyDiterimaPo(r, poTahap2)['PP16'], 10000);
    expect(r.db.store.hutangPiutangs.values.where((h) => h.poId == 'PO-PAR-1').length, 2);
  });
}
