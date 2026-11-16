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

  test('J8: alokasi ongkir proporsional nilai barang dan opsi manual per baris pada terimaPo', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'A1', namaBarang: 'Item A', hargaBeli: 1000), isNew: true);
    await r.saveProduct(const ProductEntity(kodeBarang: 'B1', namaBarang: 'Item B', hargaBeli: 3000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'SUP-J8', nama: 'PT Delapan', terminHari: 30));

    // Item A senilai 1.000.000, Item B senilai 3.000.000; ongkir 400.000 -> 100.000 dan 300.000
    const poProp = PurchaseOrderEntity(
      id: 'PO-J8-PROP',
      nomorPO: 'PO/J8/001',
      supplierId: 'SUP-J8',
      tanggalPesan: '2026-11-10',
      status: 'Dipesan',
      totalHarga: 4000000,
    );
    const itA = PurchaseOrderItemEntity(id: 'IT-J8-A', poId: 'PO-J8-PROP', kodeBarang: 'A1', namaBarang: 'Item A', qty: 1000, hargaSatuan: 1000, subtotal: 1000000);
    const itB = PurchaseOrderItemEntity(id: 'IT-J8-B', poId: 'PO-J8-PROP', kodeBarang: 'B1', namaBarang: 'Item B', qty: 1000, hargaSatuan: 3000, subtotal: 3000000);
    await r.createPurchaseOrder(poProp, const [itA, itB]);

    await terimaPo(
      r,
      po: poProp,
      supplier: 'PT Delapan',
      baris: const [BarisTerima(itA, 1000), BarisTerima(itB, 1000)],
      ongkir: 400000,
      tanggal: '2026-11-10',
    );

    final bA = r.db.stockBatches.firstWhere((b) => b.noPoPabrik == 'PO/J8/001' && b.kodeBarang == 'A1');
    final bB = r.db.stockBatches.firstWhere((b) => b.noPoPabrik == 'PO/J8/001' && b.kodeBarang == 'B1');
    expect(bA.hargaBeliPabrik, closeTo(1100.0, 0.01)); // 1000 + 100.000/1000
    expect(bB.hargaBeliPabrik, closeTo(3300.0, 0.01)); // 3000 + 300.000/1000

    // Opsi manual per baris via BarisTerima.ongkirManual
    const poMan = PurchaseOrderEntity(
      id: 'PO-J8-MAN',
      nomorPO: 'PO/J8/002',
      supplierId: 'SUP-J8',
      tanggalPesan: '2026-11-11',
      status: 'Dipesan',
      totalHarga: 4000000,
    );
    const itA2 = PurchaseOrderItemEntity(id: 'IT-J8-A2', poId: 'PO-J8-MAN', kodeBarang: 'A1', namaBarang: 'Item A', qty: 1000, hargaSatuan: 1000, subtotal: 1000000);
    const itB2 = PurchaseOrderItemEntity(id: 'IT-J8-B2', poId: 'PO-J8-MAN', kodeBarang: 'B1', namaBarang: 'Item B', qty: 1000, hargaSatuan: 3000, subtotal: 3000000);
    await r.createPurchaseOrder(poMan, const [itA2, itB2]);

    await terimaPo(
      r,
      po: poMan,
      supplier: 'PT Delapan',
      baris: const [
        BarisTerima(itA2, 1000, ongkirManual: 150000),
        BarisTerima(itB2, 1000, ongkirManual: 250000),
      ],
      ongkir: 400000,
      tanggal: '2026-11-11',
    );

    final bA2 = r.db.stockBatches.firstWhere((b) => b.noPoPabrik == 'PO/J8/002' && b.kodeBarang == 'A1');
    final bB2 = r.db.stockBatches.firstWhere((b) => b.noPoPabrik == 'PO/J8/002' && b.kodeBarang == 'B1');
    expect(bA2.hargaBeliPabrik, closeTo(1150.0, 0.01)); // 1000 + 150.000/1000
    expect(bB2.hargaBeliPabrik, closeTo(3250.0, 0.01)); // 3000 + 250.000/1000

    // Validasi bila jumlah ongkir manual tidak sama dengan total ongkir
    expect(
      () => alokasiOngkirBaris(
        const [
          BarisTerima(itA2, 1000, ongkirManual: 100000),
          BarisTerima(itB2, 1000, ongkirManual: 200000),
        ],
        400000,
      ),
      throwsArgumentError,
    );
  });
}
