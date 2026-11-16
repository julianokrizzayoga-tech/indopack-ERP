import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('J3: bandingHargaSupplier mengurutkan harga bersih terendah dan menghitung tanggal datang vs tanggal butuh', () async {
    final r = IndopackRepository(AppDatabase());

    await r.saveProduct(
      const ProductEntity(kodeBarang: 'CUP-14', namaBarang: 'Cup 14oz', hargaBeli: 200),
      isNew: true,
    );
    await r.saveSupplier(const SupplierEntity(id: 'SUP-A', nama: 'Supplier A'));
    await r.saveSupplier(const SupplierEntity(id: 'SUP-B', nama: 'Supplier B'));

    // Riwayat PO Supplier B: pesan tgl 1, terima tgl 4 => lead time 3 hari
    await r.createPurchaseOrder(
      const PurchaseOrderEntity(
        id: 'PO-B0',
        nomorPO: 'PO/B0',
        supplierId: 'SUP-B',
        tanggalPesan: '2026-10-01',
        diterimaTanggal: '2026-10-04',
        status: 'Diterima',
        totalHarga: 200000,
      ),
      [
        const PurchaseOrderItemEntity(
          id: 'POI-B0',
          poId: 'PO-B0',
          kodeBarang: 'CUP-14',
          namaBarang: 'Cup 14oz',
          qty: 1000,
          hargaSatuan: 210,
        ),
      ],
    );

    // Supplier A: Rp 200 tanpa diskon, lead time penawaran 10 hari (akan telat)
    await r.simpanPenawaran(const PenawaranSupplierEntity(
      id: 'PNW-A',
      supplierId: 'SUP-A',
      supplier: 'Supplier A',
      kodeBarang: 'CUP-14',
      harga: 200,
      diskonPersen: 0,
      berlakuSampai: '2026-12-31',
      tanggal: '2026-11-01',
      leadTimeHari: 10,
    ));

    // Supplier B: Rp 210 dengan diskon 10% => hargaBersih Rp 189, lead time 3 hari
    await r.simpanPenawaran(const PenawaranSupplierEntity(
      id: 'PNW-B',
      supplierId: 'SUP-B',
      supplier: 'Supplier B',
      kodeBarang: 'CUP-14',
      harga: 210,
      diskonPersen: 10,
      berlakuSampai: '2026-12-31',
      tanggal: '2026-11-01',
      leadTimeHari: 5,
    ));

    final hasil = await r.bandingHargaSupplier(
      'CUP-14',
      tanggalButuh: '2026-11-15',
      hariIni: '2026-11-10',
    );

    expect(hasil.length, 2);
    expect(hasil[0].supplier, 'Supplier B');
    expect(hasil[0].supplierId, 'SUP-B');
    expect(hasil[0].hargaBersih, closeTo(189.0, 0.01));
    expect(hasil[0].leadTimeHari, 3);
    expect(hasil[0].tanggalDatang, '2026-11-13');
    expect(hasil[0].tanggalButuh, '2026-11-15');
    expect(hasil[0].terlambatDariButuh, isFalse);

    expect(hasil[1].supplier, 'Supplier A');
    expect(hasil[1].supplierId, 'SUP-A');
    expect(hasil[1].hargaBersih, closeTo(200.0, 0.01));
    expect(hasil[1].leadTimeHari, 10);
    expect(hasil[1].tanggalDatang, '2026-11-20');
    expect(hasil[1].terlambatDariButuh, isTrue);
  });
}
