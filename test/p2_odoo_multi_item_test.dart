import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/pembayaran_batch.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/core/retur_supplier.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.onSyncWrite = null;
  });

  test('P2-1 Retur ke Supplier Multi-SKU memotong stok FIFO 2 SKU dalam 1 dokumen dan mengurangi hutang supplier', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(
      const ProductEntity(kodeBarang: 'CUP16', namaBarang: 'Cup 16oz PP', hargaBeli: 250),
      isNew: true,
    );
    await r.saveProduct(
      const ProductEntity(kodeBarang: 'LID92', namaBarang: 'Lid Flat 92', hargaBeli: 100),
      isNew: true,
    );
    await r.saveSupplier(
      const SupplierEntity(id: 'SUP-M', nama: 'PT Kemasan Multi', alamat: 'Tangerang', terminHari: 14),
    );

    const po = PurchaseOrderEntity(
      id: 'PO-M1',
      nomorPO: 'PO/IPL/2611/101',
      supplierId: 'SUP-M',
      tanggalPesan: '2026-11-20',
      status: 'Dikirim Supplier',
      totalHarga: 350000,
    );
    const itCup = PurchaseOrderItemEntity(
      id: 'PO-M1-0',
      poId: 'PO-M1',
      kodeBarang: 'CUP16',
      namaBarang: 'Cup 16oz PP',
      qty: 1000,
      hargaSatuan: 250,
      subtotal: 250000,
    );
    const itLid = PurchaseOrderItemEntity(
      id: 'PO-M1-1',
      poId: 'PO-M1',
      kodeBarang: 'LID92',
      namaBarang: 'Lid Flat 92',
      qty: 1000,
      hargaSatuan: 100,
      subtotal: 100000,
    );
    await r.createPurchaseOrder(po, [itCup, itLid]);
    await terimaPo(
      r,
      po: po,
      supplier: 'PT Kemasan Multi',
      baris: const [BarisTerima(itCup, 1000), BarisTerima(itLid, 1000)],
      tanggal: '2026-11-21',
    );

    final hasil = await r.returMultiSkuKeSupplier(
      baris: const [
        BarisReturSupplier(kodeBarang: 'CUP16', qty: 200),
        BarisReturSupplier(kodeBarang: 'LID92', qty: 100),
      ],
      supplier: 'PT Kemasan Multi',
      alasanUmum: 'Bibir cup retak & lid penyok',
      referensiDoc: 'RTR-MULTI-01',
    );

    expect(hasil.nomorDokumen, 'RTR-MULTI-01');
    expect(hasil.jumlahBaris, 2);
    expect(hasil.totalNilai, 200 * 250 + 100 * 100);
    expect(r.getProductByKode('CUP16')!.stockQty, 800);
    expect(r.getProductByKode('LID92')!.stockQty, 900);

    final returMutasi = r.db.stockMovements.where((m) => m.referensi == 'RTR-MULTI-01').toList();
    expect(returMutasi.length, 2);

    final sisaHutang = r.hutangPembelianTerbuka('PT Kemasan Multi').fold<double>(0.0, (s, h) => s + r.sisaHutangPiutang(h));
    expect(sisaHutang, closeTo(350000 - 60000, 0.5));
  });

  test('P2-2 Batch Payment 1 transfer bank dialokasikan waterfall ke multi-invoice dan melunasi keduanya', () async {
    final alokasi = hitungAlokasiWaterfall(800000, [
      (invoiceId: 'INV-1', sisa: 500000),
      (invoiceId: 'INV-2', sisa: 300000),
    ]);
    expect(alokasi.length, 2);
    expect(alokasi[0].invoiceId, 'INV-1');
    expect(alokasi[0].jumlah, 500000);
    expect(alokasi[1].invoiceId, 'INV-2');
    expect(alokasi[1].jumlah, 300000);

    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(
      const ProductEntity(kodeBarang: 'CUP', namaBarang: 'Cup 14oz', stockQty: 5000, hargaBeli: 100),
      isNew: true,
    );
    await r.saveCustomer(const CustomerEntity(id: 'C-B', namaCustomer: 'Kopi Batch'));
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-1',
        nomorInvoice: 'INV/B/1',
        tanggal: '2026-11-10',
        customerId: 'C-B',
        subtotal: 500000,
        totalAkhir: 500000,
        statusApproval: 'Disetujui',
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-1',
          invoiceId: 'INV-1',
          kodeBarang: 'CUP',
          namaBarang: 'Cup 14oz',
          qty: 1000,
          hargaSatuan: 500,
          subtotal: 500000,
          totalModalPerPcs: 100,
        ),
      ],
    );
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-2',
        nomorInvoice: 'INV/B/2',
        tanggal: '2026-11-12',
        customerId: 'C-B',
        subtotal: 300000,
        totalAkhir: 300000,
        statusApproval: 'Disetujui',
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-2',
          invoiceId: 'INV-2',
          kodeBarang: 'CUP',
          namaBarang: 'Cup 14oz',
          qty: 1000,
          hargaSatuan: 300,
          subtotal: 300000,
          totalModalPerPcs: 100,
        ),
      ],
    );

    final hasil = await catatBayarMultiInvoice(
      r,
      alokasi: alokasi,
      tanggal: '2026-11-26',
      metode: 'Transfer Bank BCA',
      buktiPath: 'https://storage.indopack.test/bukti_batch.jpg',
      sumberDana: 'BCA',
      batchRequestId: 'BATCH-REQ-1',
    );

    expect(hasil.jumlahInvoice, 2);
    expect(hasil.totalDicatat, 800000);
    expect(r.db.store.invoices['INV-1']!.remainingAmount, closeTo(0, 0.5));
    expect(r.db.store.invoices['INV-2']!.remainingAmount, closeTo(0, 0.5));
  });
}
