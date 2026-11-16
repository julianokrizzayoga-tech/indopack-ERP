import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/laporan_excel.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('J2: rekonsiliasiLaba menjembatani Laba Master List ke Laba Rugi jurnal dengan selisih 0', () async {
    final r = IndopackRepository(AppDatabase());

    await r.saveProduct(
      const ProductEntity(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', hargaBeli: 1000),
      isNew: true,
    );
    await r.saveSupplier(
      const SupplierEntity(id: 'S-1', nama: 'CV Plastik Jaya', alamat: '-', terminHari: 30),
    );
    r.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Kopi A', bolehTanpaDp: true);

    await r.recordManualCashflow(const CashflowTransactionEntity(
      id: 'MODAL',
      tanggal: '2026-11-01',
      nominal: 10000000,
      kategori: 'Setoran Modal',
      tipe: 'MASUK',
      metodePembayaran: 'Transfer Bank',
      keterangan: 'Modal awal',
    ));

    const po = PurchaseOrderEntity(
      id: 'PO-1',
      nomorPO: 'PO/IPL/2611/001',
      supplierId: 'S-1',
      tanggalPesan: '2026-11-01',
      status: 'Dikirim Supplier',
      totalHarga: 1000000,
    );
    const poItem = PurchaseOrderItemEntity(
      id: 'PO-1-0',
      poId: 'PO-1',
      kodeBarang: 'PET12',
      namaBarang: 'PET 12 oz',
      qty: 1000,
      hargaSatuan: 1000,
      subtotal: 1000000,
    );
    await r.createPurchaseOrder(po, [poItem]);
    // 1000 pcs x Rp 1.000 + ongkir Rp 50.000 => modal FIFO Rp 1.050/pcs
    await terimaPo(
      r,
      po: po,
      supplier: 'CV Plastik Jaya',
      baris: [const BarisTerima(poItem, 1000)],
      ongkir: 50000,
      tanggal: '2026-11-02',
    );
    final htg = r.db.store.hutangPiutangs.values.firstWhere((h) => h.poId == 'PO-1');
    await r.completeSupplierInvoice(htg.id, 'FK-S1', '2026-11-03');

    // Invoice 1: terkirim di bulan yang sama, ada diskon invoice Rp 25.000 & PPN
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-1',
        nomorInvoice: 'INV-1',
        tanggal: '2026-11-05',
        customerId: 'C1',
        subtotal: 750000,
        diskonNominal: 25000,
        ppnPersen: 11.0,
        ppnTermasuk: false,
        totalAkhir: 804750,
        statusPesanan: 'Diproses',
        createdAt: 1,
      ),
      [
        const InvoiceItemEntity(
          id: 'INV-1-1',
          invoiceId: 'INV-1',
          no: 1,
          kodeBarang: 'PET12',
          namaBarang: 'PET 12 oz',
          qty: 500,
          hargaSatuan: 1500,
          subtotal: 750000,
          modalCup: 1000,
          printSablon: 'Polos',
        ),
      ],
    );
    await r.approveInvoice('INV-1');
    await r.kirimPesanan(
      invoiceId: 'INV-1',
      namaKurir: 'Kurir',
      fotoKurir: 'sj.jpg',
      tanggal: '2026-11-07',
    );

    // Invoice 2: disetujui di Nov tetapi belum dikirim (cutoff waktu Master List vs Jurnal)
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-2',
        nomorInvoice: 'INV-2',
        tanggal: '2026-11-28',
        customerId: 'C1',
        subtotal: 300000,
        totalAkhir: 300000,
        statusPesanan: 'Diproses',
        createdAt: 2,
      ),
      [
        const InvoiceItemEntity(
          id: 'INV-2-1',
          invoiceId: 'INV-2',
          no: 1,
          kodeBarang: 'PET12',
          namaBarang: 'PET 12 oz',
          qty: 200,
          hargaSatuan: 1500,
          subtotal: 300000,
          modalCup: 1000,
          printSablon: 'Polos',
        ),
      ],
    );
    await r.approveInvoice('INV-2');

    // Beban operasional Nov Rp 150.000
    await r.recordManualCashflow(const CashflowTransactionEntity(
      id: 'OP-1',
      tanggal: '2026-11-10',
      nominal: 150000,
      kategori: 'Listrik',
      tipe: 'KELUAR',
      metodePembayaran: 'Transfer Bank',
      keterangan: 'Listrik pabrik',
    ));

    await r.postingJurnal('2026-11-30');
    final rek = await r.rekonsiliasiLaba('2026-11-01', '2026-11-30');

    expect(rek.labaMasterList, greaterThan(0));
    expect(rek.labaRugiJurnal, lessThan(rek.labaMasterList));
    expect(rek.selisihFakturDanLain, closeTo(-150000, 1));
    expect(rek.koreksiWaktuDanDiskon, isNot(0));
    expect(rek.selisihAkhir.abs(), lessThan(1.0));
    expect(rek.labaMasterList + rek.totalPenyesuaian, closeTo(rek.labaRugiJurnal, 1.0));

    final bytes = await LaporanExcel.buat(r, ModulLaporan.masterlist, '2026-11-01', '2026-11-30');
    expect(bytes, isNotEmpty);
  });
}
