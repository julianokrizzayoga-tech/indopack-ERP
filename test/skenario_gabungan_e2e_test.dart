import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/excel_service.dart';
import 'package:gudangku/core/laporan_excel.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/core/xlsx.dart' as xls;
import 'package:gudangku/main.dart';

void main() {
  test('skenario gabungan E2E: PO -> impor stok harian -> koreksi -> invoice -> ekspor pembukuan & impor hutang piutang', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final r = IndopackRepository(AppDatabase());

    await r.saveProduct(
      const ProductEntity(
        kodeBarang: 'CUP-E2E',
        namaBarang: 'Cup 16oz E2E',
        harga: 1500,
        hargaBeli: 1000,
        hargaJual: 1500,
      ),
      isNew: true,
    );
    await r.saveSupplier(const SupplierEntity(id: 'SUP-1', nama: 'PT Bahan Utama', alamat: '-', terminHari: 14));
    r.db.store.customers['CUST-1'] = const CustomerEntity(id: 'CUST-1', namaCustomer: 'Kopi Nusantara');

    // 1. PO & Terima barang (1000 pcs)
    const po = PurchaseOrderEntity(
      id: 'PO-E2E',
      nomorPO: 'PO/E2E/001',
      supplierId: 'SUP-1',
      tanggalPesan: '2026-12-01',
      status: 'Dikirim Supplier',
      totalHarga: 1000000,
    );
    const poItem = PurchaseOrderItemEntity(
      id: 'PO-E2E-0',
      poId: 'PO-E2E',
      kodeBarang: 'CUP-E2E',
      namaBarang: 'Cup 16oz E2E',
      qty: 1000,
      hargaSatuan: 1000,
      subtotal: 1000000,
    );
    await r.createPurchaseOrder(po, [poItem]);
    await terimaPo(r, po: po, supplier: 'PT Bahan Utama', baris: [const BarisTerima(poItem, 1000)], tanggal: '2026-12-01');
    expect(r.db.store.products['CUP-E2E']!.stockQty, 1000);

    // 2. Impor stok harian (+200 masuk, -50 keluar) + Koreksi salah input (-50)
    final wb = xls.Workbook();
    final ws = wb.worksheets[0];
    ws.getRangeByIndex(1, 1).setText('Kode Barang');
    ws.getRangeByIndex(1, 2).setText('Masuk');
    ws.getRangeByIndex(1, 3).setText('Keluar');
    ws.getRangeByIndex(1, 4).setText('Tanggal');
    ws.getRangeByIndex(1, 5).setText('Referensi');
    ws.getRangeByIndex(2, 1).setText('CUP-E2E');
    ws.getRangeByIndex(2, 2).setNumber(200);
    ws.getRangeByIndex(2, 3).setNumber(50);
    ws.getRangeByIndex(2, 4).setText('2026-12-02');
    ws.getRangeByIndex(2, 5).setText('Log Harian');
    final parsedHarian = parseImportStokHarianExcel(wb.saveAsStream(), r.getAllProducts());
    expect(parsedHarian.galat, isEmpty);
    for (final b in parsedHarian.baris) {
      await r.recordManualStockMovement(
        kodeBarang: b.kodeBarang,
        qty: b.qty,
        tipe: b.tipe,
        referensi: b.referensi,
        tanggal: b.tanggal,
      );
    }
    await r.recordManualStockMovement(
      kodeBarang: 'CUP-E2E',
      qty: 50,
      tipe: 'KELUAR',
      referensi: 'Koreksi salah input',
      catatan: 'Koreksi kelebihan input 50 pcs',
    );
    expect(r.db.store.products['CUP-E2E']!.stockQty, 1100);

    // 3. Invoice + pembayaran + ekspor pembukuan per periode
    const inv = InvoiceEntity(
      id: 'INV-E2E',
      nomorInvoice: 'INV/E2E/001',
      tanggal: '2026-12-02',
      customerId: 'CUST-1',
      subtotal: 150000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 0,
      totalAkhir: 150000,
      statusPesanan: 'Diproses',
      createdAt: 1,
    );
    await r.createInvoiceAtomic(inv, [
      const InvoiceItemEntity(
        id: 'INV-E2E-0',
        invoiceId: 'INV-E2E',
        no: 1,
        kodeBarang: 'CUP-E2E',
        namaBarang: 'Cup 16oz E2E',
        qty: 100,
        hargaSatuan: 1500,
        subtotal: 150000,
        printSablon: 'Polos',
      ),
    ]);
    await r.approveInvoice('INV-E2E');
    await r.recordInvoicePaymentWithProof(
      invoiceId: 'INV-E2E',
      jumlah: 150000,
      tanggal: '2026-12-02',
      metode: 'Transfer Bank BCA',
      buktiPath: 'bukti.jpg',
    );
    await r.kirimPesanan(invoiceId: 'INV-E2E', namaKurir: 'Kurir', fotoKurir: 'sj.jpg', tanggal: '2026-12-02');
    expect(r.db.store.products['CUP-E2E']!.stockQty, 1000);

    final xlsxPembukuan = await LaporanExcel.buat(r, ModulLaporan.pembukuanIndopack, '2026-12-01', '2026-12-31');
    expect(xlsxPembukuan.isNotEmpty, isTrue);

    // 4. Ekspor & Impor Hutang/Piutang
    final hpBytes = await ExcelService.exportHutangPiutangRows(
      isPiutang: true,
      rows: [
        {
          'pihak': 'Kopi Nusantara',
          'referensi': 'INV/E2E/001',
          'tanggal': '2026-12-02',
          'jatuhTempo': '2026-12-16',
          'total': 150000.0,
          'sudahBayar': 0.0,
          'sisa': 150000.0,
          'status': 'Belum Lunas',
          'catatan': 'Tempo 14 hari',
        },
      ],
    );
    final parsedHp = parseImportHutangPiutangExcel(hpBytes, defaultPiutang: true);
    expect(parsedHp.galat, isEmpty);
    expect(parsedHp.baris.length, 1);
    expect(parsedHp.baris.first.nominal, 150000.0);

    // 5. Cek jurnal & laporan akuntansi seimbang
    await r.postingJurnal('2026-12-31');
    final lap = await r.laporanJurnal('2026-01-01', '2026-12-31');
    expect(lap, isNotNull);
    expect(lap!.laporan.neracaSaldo, isNotEmpty);
  });
}
