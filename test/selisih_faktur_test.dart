import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/laporan_excel.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/core/selisih_faktur.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('J11: selisih faktur supplier memperbarui HPP batch terjual pada labaPesanan, rekonsiliasiLaba, dan Master List', () async {
    final r = IndopackRepository(AppDatabase());

    await r.saveProduct(
      const ProductEntity(kodeBarang: 'CUP-100', namaBarang: 'Cup 100', hargaBeli: 100, harga: 200),
      isNew: true,
    );
    await r.saveProduct(
      const ProductEntity(kodeBarang: 'TUTUP-100', namaBarang: 'Tutup Datar', kategori: 'TUTUP', hargaBeli: 100, harga: 200),
      isNew: true,
    );
    await r.saveSupplier(const SupplierEntity(id: 'SUP-1', nama: 'PT Supplier', terminHari: 30));
    r.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Toko C1', bolehTanpaDp: true);

    const po = PurchaseOrderEntity(
      id: 'PO-J11',
      nomorPO: 'PO/J11/001',
      supplierId: 'SUP-1',
      tanggalPesan: '2026-11-01',
      status: 'Dipesan',
      totalHarga: 200000,
    );
    const itCup = PurchaseOrderItemEntity(
      id: 'POI-CUP',
      poId: 'PO-J11',
      kodeBarang: 'CUP-100',
      namaBarang: 'Cup 100',
      qty: 1000,
      hargaSatuan: 100,
      subtotal: 100000,
    );
    const itLid = PurchaseOrderItemEntity(
      id: 'POI-LID',
      poId: 'PO-J11',
      kodeBarang: 'TUTUP-100',
      namaBarang: 'Tutup Datar',
      qty: 1000,
      hargaSatuan: 100,
      subtotal: 100000,
    );
    await r.createPurchaseOrder(po, [itCup, itLid]);
    await terimaPo(
      r,
      po: po,
      supplier: 'PT Supplier',
      baris: const [BarisTerima(itCup, 1000), BarisTerima(itLid, 1000)],
      tanggal: '2026-11-02',
    );

    // Jual semua batch saat harga masih Rp 100 (termasuk tutup berdiri sendiri dengan hppFifoPerPcs terisi,
    // dan cup yang baru punya snapshot modalCup=100 sebelum hppFifo terisi penuh / terbarui)
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-J11',
        nomorInvoice: 'INV/J11/001',
        tanggal: '2026-11-05',
        customerId: 'C1',
        subtotal: 400000,
        totalAkhir: 400000,
        statusPesanan: 'Diproses',
        createdAt: 1,
      ),
      const [
        InvoiceItemEntity(
          id: 'INI-CUP',
          invoiceId: 'INV-J11',
          no: 1,
          kodeBarang: 'CUP-100',
          namaBarang: 'Cup 100',
          qty: 1000,
          hargaSatuan: 200,
          subtotal: 200000,
          modalCup: 100,
          totalModalPerPcs: 100,
          printSablon: 'Polos',
        ),
        InvoiceItemEntity(
          id: 'INI-LID',
          invoiceId: 'INV-J11',
          no: 2,
          itemType: 'TUTUP',
          kodeBarang: 'TUTUP-100',
          namaBarang: 'Tutup Datar',
          qty: 1000,
          hargaSatuan: 200,
          subtotal: 200000,
          modalCup: 100,
          totalModalPerPcs: 100,
          printSablon: 'Polos',
        ),
      ],
    );
    await r.approveInvoice('INV-J11');
    await r.kirimPesanan(
      invoiceId: 'INV-J11',
      namaKurir: 'Kurir',
      fotoKurir: 'sj.jpg',
      tanggal: '2026-11-06',
    );

    // Faktur supplier datang belakangan dengan harga turun menjadi Rp 95/pcs
    final htg = r.db.store.hutangPiutangs.values.firstWhere((h) => h.poId == 'PO-J11');
    await r.completeSupplierInvoice(
      htg.id,
      'FK-J11',
      '2026-11-08',
      baris: const [BarisFaktur('CUP-100', 95), BarisFaktur('TUTUP-100', 95)],
    );

    final cupItem = r.db.store.invoiceItems['INI-CUP']!;
    final lidItem = r.db.store.invoiceItems['INI-LID']!;
    expect(cupItem.hppFifoPerPcs, closeTo(95.0, 0.01));
    expect(lidItem.hppFifoPerPcs, closeTo(95.0, 0.01));

    // labaPesanan harus mencerminkan total HPP baru 2000 x 95 = 190.000 (bukan 200.000)
    final laba = await r.labaPesanan('INV-J11');
    expect(laba!.hppBarang, closeTo(190000.0, 1.0));

    // rekonsiliasiLaba dan Master List (gHpp = labaMasterList comparator) juga memakai HPP 190.000 (laba 210.000)
    await r.postingJurnal('2026-11-30');
    final rek = await r.rekonsiliasiLaba('2026-11-01', '2026-11-30');
    expect(rek.labaMasterList, closeTo(210000.0, 1.0));
    expect(rek.selisihAkhir.abs(), lessThan(1.0));

    final bytes = await LaporanExcel.buat(r, ModulLaporan.masterlist, '2026-11-01', '2026-11-30');
    expect(bytes, isNotEmpty);
  });
}
