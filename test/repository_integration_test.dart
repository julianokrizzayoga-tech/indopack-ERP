import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  late AppDatabase db;
  late IndopackRepository repository;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    db = AppDatabase();
    repository = IndopackRepository(db);
    await repository.saveCompanyProfile(const CompanyProfileEntity(
      id: 1,
      thresholdApprovalNominal: 5000000.0,
      thresholdApprovalDiskonPersen: 15.0,
    ));
  });

  // =========================================================================
  // 1. PRODUCT & STOCK MANAGEMENT + FIFO BATCHES
  // =========================================================================
  group('1. Product, Stock & FIFO Batches', () {
    test('saveProduct inserts product and creates initial stock batch when stockQty > 0', () async {
      const prod = ProductEntity(
        kodeBarang: 'PP-16OZ-OVAL',
        namaBarang: 'Cup PP 16oz Oval',
        material: 'PP',
        ukuran: '16 oz',
        gramasi: '7gr',
        model: 'C001',
        bottomType: 'Oval',
        warna: 'Bening',
        kategori: 'BODY',
        harga: 500.0,
        hargaBeli: 300.0,
        hargaJual: 500.0,
        stockQty: 2000,
      );
      await repository.saveProduct(prod, isNew: true);

      final loaded = repository.getProductByKode('PP-16OZ-OVAL');
      expect(loaded, isNotNull);
      expect(loaded!.stockQty, 2000);
      expect(loaded.stokTersinkron, 2000);

      final batches = repository.getBatchesForProduct('PP-16OZ-OVAL');
      expect(batches.length, 1);
      expect(batches[0].qtyTersisa, 2000);
      expect(batches[0].hargaBeliPabrik, closeTo(300.0, 0.01));
    });

    test('saveProduct rejects duplicate code when isNew is true and preserves stock when isNew is false', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-DUP',
          namaBarang: 'Cup Asli',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7g',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 1500,
        ),
        isNew: true,
      );

      await expectLater(
        () => repository.saveProduct(
          const ProductEntity(
            kodeBarang: 'CUP-DUP',
            namaBarang: 'CupSalahKetik',
            material: 'PP',
            ukuran: '16 oz',
            gramasi: '7g',
            model: 'C002',
            bottomType: 'Flat',
            warna: 'Bening',
            harga: 400.0,
            stockQty: 0,
          ),
          isNew: true,
        ),
        throwsStateError,
      );

      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-DUP',
          namaBarang: 'Cup Asli Ganti Nama',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7g',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 550.0,
          hargaBeli: 300.0,
          hargaJual: 550.0,
          stockQty: 0,
        ),
        isNew: false,
      );
      final updated = repository.getProductByKode('CUP-DUP')!;
      expect(updated.namaBarang, 'Cup Asli Ganti Nama');
      expect(updated.stockQty, 1500);
    });

    test('deleteProduct archives product with history, blocks non-zero stock, and deletes product without history', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-SALAH',
          namaBarang: 'Salah Input',
          material: 'PP',
          ukuran: '12 oz',
          gramasi: '5g',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 400.0,
          stockQty: 0,
        ),
        isNew: true,
      );
      expect(await repository.deleteProduct(repository.getProductByKode('CUP-SALAH')!), isFalse);
      expect(repository.getProductByKode('CUP-SALAH'), isNull);

      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-LAMA',
          namaBarang: 'Cup Lama',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7g',
          model: 'C002',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 500.0,
          hargaBeli: 300.0,
          stockQty: 100,
        ),
        isNew: true,
      );

      await expectLater(
        () => repository.deleteProduct(repository.getProductByKode('CUP-LAMA')!),
        throwsStateError,
      );

      await repository.performStockOpname('CUP-LAMA', 0, 'Habis');
      expect(await repository.deleteProduct(repository.getProductByKode('CUP-LAMA')!), isTrue);
      expect(repository.getAllProducts().any((p) => p.kodeBarang == 'CUP-LAMA'), isFalse);
      expect(repository.getArchivedProducts().any((p) => p.kodeBarang == 'CUP-LAMA'), isTrue);

      await repository.restoreProduct('CUP-LAMA');
      expect(repository.getAllProducts().any((p) => p.kodeBarang == 'CUP-LAMA'), isTrue);
    });

    test('FIFO batch consumption drains oldest batch first and computes weighted HPP', () async {
      const prod = ProductEntity(
        kodeBarang: 'CUP-FIFO',
        namaBarang: 'Cup FIFO Test',
        material: 'PP',
        ukuran: '16 oz',
        gramasi: '7gr',
        model: 'C001',
        bottomType: 'Flat',
        warna: 'Bening',
        harga: 500.0,
        hargaBeli: 300.0,
        hargaJual: 500.0,
        stockQty: 0,
      );
      await repository.saveProduct(prod, isNew: true);

      await repository.recordIncomingStockBatch(
        kodeBarang: 'CUP-FIFO',
        qty: 1000,
        hppSatuan: 300.0,
        noPoOrRef: 'PO-001',
        tanggalMillis: 1000,
      );
      await repository.recordIncomingStockBatch(
        kodeBarang: 'CUP-FIFO',
        qty: 1000,
        hppSatuan: 400.0,
        noPoOrRef: 'PO-002',
        tanggalMillis: 2000,
      );

      final avgHpp = await repository.consumeStockFifo('CUP-FIFO', 1500);
      expect(avgHpp, closeTo(333.33, 0.05));

      final remainingBatches = repository.getBatchesForProduct('CUP-FIFO');
      expect(remainingBatches.firstWhere((b) => b.noPoPabrik == 'PO-001').qtyTersisa, 0);
      expect(remainingBatches.firstWhere((b) => b.noPoPabrik == 'PO-002').qtyTersisa, 500);
    });

    test('performStockOpname adjusts stock, FIFO batches, and records inventory loss', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-OPN',
          namaBarang: 'Cup Opname',
          material: 'PP',
          ukuran: '14 oz',
          gramasi: '6gr',
          model: 'C002',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 450.0,
          hargaBeli: 280.0,
          hargaJual: 450.0,
          stockQty: 1000,
        ),
        isNew: true,
      );

      await repository.performStockOpname('CUP-OPN', 950, 'pecah 50');
      expect(repository.getProductByKode('CUP-OPN')!.stockQty, 950);
      expect(
        repository.getBatchesForProduct('CUP-OPN').fold<int>(0, (s, b) => s + b.qtyTersisa),
        950,
      );
      expect((await repository.getDashboardMetrics()).totalProfitAccrual, closeTo(-50 * 280.0, 0.01));

      await repository.performStockOpname('CUP-OPN', 970, 'ketemu 20 di rak belakang');
      expect(repository.getProductByKode('CUP-OPN')!.stockQty, 970);
      expect(
        repository.getBatchesForProduct('CUP-OPN').fold<int>(0, (s, b) => s + b.qtyTersisa),
        970,
      );
      expect((await repository.getDashboardMetrics()).totalProfitAccrual, closeTo(-30 * 280.0, 0.01));
    });
  });

  // =========================================================================
  // 2. INVOICE ATOMIC, APPROVAL, RESERVATION, SHIPPING & CANCEL
  // =========================================================================
  group('2. Invoice Atomic, Approval, Shipping & Cancel', () {
    test('createInvoiceAtomic auto-approves normal order, reserves stock, and deducts upon shipping', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-REG',
          namaBarang: 'Cup Regular 16oz',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7gr',
          model: 'C001',
          bottomType: 'Oval',
          warna: 'Bening',
          kategori: 'BODY',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 5000,
        ),
        isNew: true,
      );
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'LID-HITAM',
          namaBarang: 'Tutup Cup 16oz Hitam',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '2gr',
          model: 'L001',
          bottomType: 'Flat',
          warna: 'Hitam',
          kategori: 'TUTUP',
          harga: 100.0,
          hargaBeli: 60.0,
          hargaJual: 100.0,
          stockQty: 5000,
        ),
        isNew: true,
      );
      await repository.saveCustomer(const CustomerEntity(id: 'CUST-1', namaCustomer: 'Kopi Nusantara'));

      const inv = InvoiceEntity(
        id: 'INV-TEST-1',
        nomorInvoice: 'INV/IPL/04/26/0001',
        customerId: 'CUST-1',
        tanggal: '2026-04-11',
        subtotal: 1000000.0,
        diskonPersen: 5.0,
        totalAkhir: 950000.0,
        downPayment: 300000.0,
        remainingAmount: 650000.0,
      );
      const items = [
        InvoiceItemEntity(
          id: 'ITEM-1',
          invoiceId: 'INV-TEST-1',
          no: 1,
          kodeBarang: 'CUP-REG',
          namaBarang: 'Cup Regular 16oz',
          qty: 2000,
          hargaSatuan: 500.0,
          subtotal: 1000000.0,
          warnaTutup: 'Hitam',
          qtyTutup: 2000,
        ),
      ];

      await repository.createInvoiceAtomic(
        inv,
        items,
        buktiDpPath: '/storage/bukti-dp.jpg',
        catatKeCashflow: true,
        rekeningSumber: 'BCA',
      );

      final savedInv = (await repository.getInvoiceWithDetails('INV-TEST-1'))!;
      expect(savedInv.invoice.statusApproval, 'Disetujui');
      expect(savedInv.totalPaid, closeTo(300000.0, 0.01));
      expect(savedInv.remainingBalance, closeTo(650000.0, 0.01));

      expect(repository.getProductByKode('CUP-REG')!.stockQty, 5000);
      expect(repository.getProductByKode('LID-HITAM')!.stockQty, 5000);
      expect((await repository.stokDipesan())['CUP-REG'], 2000);
      expect((await repository.stokDipesan())['LID-HITAM'], 2000);

      // Surat jalan belum ada sebelum produksi selesai, dan kirim ditolak.
      expect(savedInv.suratJalan, isNull);
      await expectLater(
          () => repository.kirimPesanan(invoiceId: 'INV-TEST-1', namaKurir: 'Pak Hendra', fotoKurir: 'kurir.jpg', tanggal: '2026-04-12'),
          throwsStateError);

      final tasks = repository.getActiveProductionTasks();
      expect(tasks.length, 1);
      expect(tasks[0].isAutoMTO, isFalse);
      expect(tasks[0].qtyTarget, 2000);

      await repository.updateProductionTaskStatus(tasks[0].id, 'Selesai');
      await expectLater(
          () => repository.kirimPesanan(invoiceId: 'INV-TEST-1', namaKurir: 'Pak Hendra', fotoKurir: '', tanggal: '2026-04-12'),
          throwsArgumentError);
      final sj = await repository.kirimPesanan(invoiceId: 'INV-TEST-1', namaKurir: 'Pak Hendra', fotoKurir: 'kurir.jpg', tanggal: '2026-04-12');
      expect(sj.fotoKurir, 'kurir.jpg');
      expect(sj.status, 'DALAM_PENGIRIMAN');
      expect(db.store.invoices['INV-TEST-1']!.tanggalKirim, '2026-04-12');

      expect(repository.getProductByKode('CUP-REG')!.stockQty, 3000);
      expect(repository.getProductByKode('LID-HITAM')!.stockQty, 3000);
      expect((await repository.stokDipesan())['CUP-REG'], isNull);

      await expectLater(() => repository.confirmDeliveryReceipt(suratJalanId: sj.id, namaPenerima: 'Budi'), throwsArgumentError);
      await repository.confirmDeliveryReceipt(suratJalanId: sj.id, namaPenerima: 'Budi', buktiFotoPath: 'ttd.jpg');
      expect(db.store.suratJalans[sj.id]!.status, 'DITERIMA');
    });

    test('createInvoiceAtomic triggers Make-to-Order deficit task when stock is insufficient', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-MTO',
          namaBarang: 'Cup MTO 22oz',
          material: 'PP',
          ukuran: '22 oz',
          gramasi: '9gr',
          model: 'C005',
          bottomType: 'Oval',
          warna: 'Bening',
          harga: 600.0,
          hargaBeli: 350.0,
          hargaJual: 600.0,
          stockQty: 500,
        ),
        isNew: true,
      );
      await repository.saveCustomer(
        const CustomerEntity(id: 'CUST-MTO', namaCustomer: 'Boba King', bolehTanpaDp: true),
      );

      const inv = InvoiceEntity(
        id: 'INV-MTO-1',
        nomorInvoice: 'INV/IPL/04/26/0002',
        customerId: 'CUST-MTO',
        tanggal: '2026-04-11',
        subtotal: 1200000.0,
        diskonPersen: 0.0,
        totalAkhir: 1200000.0,
        downPayment: 0.0,
        remainingAmount: 1200000.0,
      );
      const items = [
        InvoiceItemEntity(
          id: 'ITEM-MTO-1',
          invoiceId: 'INV-MTO-1',
          no: 1,
          kodeBarang: 'CUP-MTO',
          namaBarang: 'Cup MTO 22oz',
          qty: 2000,
          hargaSatuan: 600.0,
          subtotal: 1200000.0,
        ),
      ];

      await repository.createInvoiceAtomic(inv, items);

      final tasks = repository.getActiveProductionTasks();
      expect(tasks.length, 1);
      expect(tasks[0].isAutoMTO, isTrue);
      // Owner 2026-11-09: cup kurang = menunggu barang (notifikasi + restock), bukan Urgent.
      expect(tasks[0].urgency, isNot('Urgent'));
      expect(tasks[0].catatan!.contains('Defisit Stok: 1500 PCS'), isTrue);

      // Tugas defisit selesai tidak menambah stok (Indopack tidak membuat cup): saat kirim stok jadi minus.
      await repository.updateProductionTaskStatus(tasks[0].id, 'Selesai');
      expect(repository.getProductByKode('CUP-MTO')!.stockQty, 500);
      expect(db.stockMovements.any((m) => m.tipe == 'PRODUKSI'), isFalse);

      await repository.kirimPesanan(invoiceId: 'INV-MTO-1', namaKurir: 'Diambil sendiri', fotoKurir: 'ambil.jpg', tanggal: '2026-04-12');
      expect(repository.getProductByKode('CUP-MTO')!.stockQty, -1500);
    });

    test('high discount or low margin holds stock until owner approves', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-BIG',
          namaBarang: 'Cup Big Order',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7gr',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 20000,
        ),
        isNew: true,
      );
      await repository.saveCustomer(
        const CustomerEntity(id: 'CUST-BIG', namaCustomer: 'Franchise Besar'),
      );

      const inv = InvoiceEntity(
        id: 'INV-BIG-1',
        nomorInvoice: 'INV/IPL/04/26/0003',
        customerId: 'CUST-BIG',
        tanggal: '2026-04-11',
        subtotal: 6000000.0,
        diskonPersen: 15.0,
        totalAkhir: 5100000.0,
        downPayment: 1000000.0,
        remainingAmount: 4100000.0,
      );
      const items = [
        InvoiceItemEntity(
          id: 'ITEM-BIG-1',
          invoiceId: 'INV-BIG-1',
          no: 1,
          kodeBarang: 'CUP-BIG',
          namaBarang: 'Cup Big Order',
          qty: 12000,
          hargaSatuan: 500.0,
          subtotal: 6000000.0,
        ),
      ];

      await repository.createInvoiceAtomic(
        inv,
        items,
        buktiDpPath: '/storage/dp.jpg',
        catatKeCashflow: true,
      );

      final beforeApprove = (await repository.getInvoiceWithDetails('INV-BIG-1'))!;
      expect(beforeApprove.invoice.statusApproval, 'Menunggu Persetujuan');
      expect(repository.getProductByKode('CUP-BIG')!.stockQty, 20000);
      expect(repository.getActiveProductionTasks(), isEmpty);

      await repository.approveInvoice('INV-BIG-1');

      final afterApprove = (await repository.getInvoiceWithDetails('INV-BIG-1'))!;
      expect(afterApprove.invoice.statusApproval, 'Disetujui');
      expect(afterApprove.invoice.accOwner, isTrue);
      expect((await repository.stokDipesan())['CUP-BIG'], 12000);
      expect(repository.getActiveProductionTasks().length, 1);
    });

    test('cancelInvoice blocks if unrefunded payment exists, then restores stock after refund', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-CNL',
          namaBarang: 'Cup Cancel Test',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7gr',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 5000,
        ),
        isNew: true,
      );
      await repository.saveCustomer(
        const CustomerEntity(id: 'CUST-CNL', namaCustomer: 'Cancel Buyer'),
      );

      const inv = InvoiceEntity(
        id: 'INV-CNL-1',
        nomorInvoice: 'INV/IPL/04/26/0004',
        customerId: 'CUST-CNL',
        tanggal: '2026-04-11',
        subtotal: 500000.0,
        diskonPersen: 0.0,
        totalAkhir: 500000.0,
        downPayment: 100000.0,
        remainingAmount: 400000.0,
      );
      const items = [
        InvoiceItemEntity(
          id: 'ITEM-CNL-1',
          invoiceId: 'INV-CNL-1',
          no: 1,
          kodeBarang: 'CUP-CNL',
          namaBarang: 'Cup Cancel Test',
          qty: 1000,
          hargaSatuan: 500.0,
          subtotal: 500000.0,
        ),
      ];

      await repository.createInvoiceAtomic(
        inv,
        items,
        buktiDpPath: '/storage/dp.jpg',
        catatKeCashflow: true,
      );
      await repository.updateProductionTaskStatus(repository.getActiveProductionTasks().single.id, 'Selesai');
      await repository.kirimPesanan(invoiceId: 'INV-CNL-1', namaKurir: 'Kurir', fotoKurir: 'kurir.jpg', tanggal: '2026-04-11');
      expect(repository.getProductByKode('CUP-CNL')!.stockQty, 4000);

      await expectLater(() => repository.cancelInvoice('INV-CNL-1'), throwsStateError);

      await repository.recordInvoiceRefund(
        invoiceId: 'INV-CNL-1',
        jumlah: 100000.0,
        tanggal: '2026-04-12',
        metode: 'Transfer Bank BCA',
        sumberDana: 'BCA',
        catatan: 'Batal order',
      );
      await repository.cancelInvoice('INV-CNL-1');

      expect(repository.getProductByKode('CUP-CNL')!.stockQty, 5000);
      expect((await repository.getInvoiceWithDetails('INV-CNL-1'))!.invoice.statusPesanan, 'Batal');
    });
  });

  // =========================================================================
  // 3. PAYMENTS, MAX 3 INSTALLMENTS, OVERPAYMENT CREDIT & CREDIT LOCK
  // =========================================================================
  group('3. Payments, Overpayment Credit & Credit Lock', () {
    test('maksimal 3x pembayaran per invoice dan pembayaran ke-3 wajib lunas', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-3X',
          namaBarang: 'Cup 3x Bayar',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7gr',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 5000,
        ),
        isNew: true,
      );
      await repository.saveCustomer(
        const CustomerEntity(id: 'CUST-3X', namaCustomer: 'Customer Cicil'),
      );

      await repository.createInvoiceAtomic(
        const InvoiceEntity(
          id: 'INV-3X',
          nomorInvoice: 'INV/IPL/04/26/0030',
          customerId: 'CUST-3X',
          tanggal: '2026-04-11',
          subtotal: 1000000.0,
          diskonPersen: 0.0,
          totalAkhir: 1000000.0,
          downPayment: 300000.0,
          remainingAmount: 700000.0,
        ),
        const [
          InvoiceItemEntity(
            id: 'IT-3X',
            invoiceId: 'INV-3X',
            no: 1,
            kodeBarang: 'CUP-3X',
            namaBarang: 'Cup 3x Bayar',
            qty: 2000,
            hargaSatuan: 500.0,
            subtotal: 1000000.0,
          ),
        ],
        buktiDpPath: '/storage/dp.jpg',
        catatKeCashflow: true,
      );

      await repository.recordPayment('INV-3X', 300000.0, '2026-04-12', 'Kas Tunai', 'Cicilan 2');

      await expectLater(
        () => repository.recordPayment('INV-3X', 200000.0, '2026-04-13', 'Kas Tunai', 'Cicil lagi'),
        throwsStateError,
      );

      await repository.recordPayment('INV-3X', 400000.0, '2026-04-13', 'Kas Tunai', 'Pelunasan');
      expect((await repository.getInvoiceWithDetails('INV-3X'))!.invoice.statusPesanan, 'Lunas');

      await expectLater(
        () => repository.recordPayment('INV-3X', 50000.0, '2026-04-14', 'Kas Tunai', 'Ke-4'),
        throwsStateError,
      );
    });

    test('kelebihan bayar customer jadi kredit dan bisa dipotong ke pesanan berikutnya', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-LBH',
          namaBarang: 'Cup Lebih Bayar',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7gr',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 5000,
          moq: 500,
        ),
        isNew: true,
      );
      await repository.saveCustomer(
        const CustomerEntity(id: 'CUST-LBH', namaCustomer: 'Kopi Bulat'),
      );

      await repository.createInvoiceAtomic(
        const InvoiceEntity(
          id: 'INV-LBH-1',
          nomorInvoice: 'INV/IPL/04/26/0075',
          customerId: 'CUST-LBH',
          tanggal: '2026-04-11',
          subtotal: 480000.0,
          totalAkhir: 480000.0,
          remainingAmount: 480000.0,
        ),
        const [
          InvoiceItemEntity(
            id: 'IT-LBH-1',
            invoiceId: 'INV-LBH-1',
            no: 1,
            kodeBarang: 'CUP-LBH',
            namaBarang: 'Cup Lebih Bayar',
            qty: 960,
            hargaSatuan: 500.0,
            subtotal: 480000.0,
          ),
        ],
      );

      await repository.recordInvoicePaymentWithProof(
        invoiceId: 'INV-LBH-1',
        jumlah: 500000.0,
        tanggal: '2026-04-11',
        metode: 'Transfer Bank BCA',
        buktiPath: '/storage/tf.jpg',
        sumberDana: 'BCA',
      );

      final d1 = (await repository.getInvoiceWithDetails('INV-LBH-1'))!;
      expect(d1.totalPaid, closeTo(480000.0, 0.01));
      expect(d1.invoice.statusPesanan, 'Lunas');
      expect(await repository.kreditReturCustomer('CUST-LBH'), closeTo(20000.0, 0.01));

      await repository.createInvoiceAtomic(
        const InvoiceEntity(
          id: 'INV-LBH-2',
          nomorInvoice: 'INV/IPL/04/26/0076',
          customerId: 'CUST-LBH',
          tanggal: '2026-04-12',
          subtotal: 500000.0,
          totalAkhir: 500000.0,
          remainingAmount: 500000.0,
        ),
        const [
          InvoiceItemEntity(
            id: 'IT-LBH-2',
            invoiceId: 'INV-LBH-2',
            no: 1,
            kodeBarang: 'CUP-LBH',
            namaBarang: 'Cup Lebih Bayar',
            qty: 1000,
            hargaSatuan: 500.0,
            subtotal: 500000.0,
          ),
        ],
      );

      expect(await repository.pakaiKreditRetur('INV-LBH-2'), closeTo(20000.0, 0.01));
      expect(
        (await repository.getInvoiceWithDetails('INV-LBH-2'))!.invoice.remainingAmount,
        closeTo(480000.0, 0.01),
      );
    });
  });

  // =========================================================================
  // 4. DOUBLE-ENTRY ACCOUNTING JOURNAL (AKUNTANSI), NERACA & TUTUP BUKU
  // =========================================================================
  group('4. Double-Entry Accounting Journal, Neraca & Tutup Buku', () {
    test('siklus penuh pembelian, produksi sablon, pengiriman, pelunasan & cek konsistensi seimbang', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-JRN',
          namaBarang: 'Cup Jurnal',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7gr',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 1000,
        ),
        isNew: true,
      );
      await repository.saveCustomer(
        const CustomerEntity(id: 'CUST-JRN', namaCustomer: 'Kopi Buku Besar'),
      );
      await repository.saveSupplier(
        const SupplierEntity(id: 'SUP-SBL', nama: 'Iqbal Sablon', tarifSablonPerPcs: 40.0),
      );

      await repository.recordManualCashflow(
        const CashflowTransactionEntity(
          id: 'CSH-MDL',
          tanggal: '2026-04-01',
          nominal: 5000000.0,
          kategori: 'Setoran Modal',
          tipe: 'MASUK',
          metodePembayaran: 'Transfer Bank',
          sumberDana: 'BCA',
          keterangan: 'Modal awal',
        ),
      );

      await repository.createInvoiceAtomic(
        const InvoiceEntity(
          id: 'INV-JRN',
          nomorInvoice: 'INV/IPL/04/26/0090',
          customerId: 'CUST-JRN',
          tanggal: '2026-04-10',
          subtotal: 500000.0,
          totalAkhir: 500000.0,
          downPayment: 200000.0,
          remainingAmount: 300000.0,
          marketing: 'Andre',
        ),
        const [
          InvoiceItemEntity(
            id: 'IT-JRN',
            invoiceId: 'INV-JRN',
            no: 1,
            kodeBarang: 'CUP-JRN',
            namaBarang: 'Cup Jurnal',
            qty: 1000,
            hargaSatuan: 500.0,
            subtotal: 500000.0,
          ),
        ],
        buktiDpPath: '/storage/dp.jpg',
        catatKeCashflow: true,
      );

      final task = repository.getActiveProductionTasks().single;
      await repository.updateProductionTaskStatus(task.id, 'Selesai');

      await repository.kirimPesanan(invoiceId: 'INV-JRN', namaKurir: 'Kurir', fotoKurir: 'kurir.jpg', tanggal: '2026-04-11');

      await repository.recordInvoicePaymentWithProof(
        invoiceId: 'INV-JRN',
        jumlah: 300000.0,
        tanggal: '2026-04-12',
        metode: 'Transfer Bank BCA',
        buktiPath: '/storage/lunas.jpg',
        sumberDana: 'BCA',
      );

      // Hutang jasa sablon bertanggal hari tugas selesai (hari ini), jadi periode laporan sampai hari ini.
      final hariIni = Formatters.getCurrentDateStr();
      final dibuat = await repository.postingJurnal(hariIni);
      expect(dibuat, greaterThan(0));
      expect(await repository.postingJurnal(hariIni), 0);

      final hasil = (await repository.laporanJurnal('2026-04-01', hariIni))!;
      for (final c in hasil.cek) {
        expect(c.cocok, isTrue, reason: '${c.nama} selisih ${c.selisih}');
      }
      expect(hasil.laporan.penjualanBersih, closeTo(500000.0, 0.01));
      // HPP = 1000*300 (300rb) + sablon 1000*40 (40rb) = 340rb -> laba kotor 160rb - fee 6% (< 2,5 jt: 30rb) = 130rb
      expect(hasil.laporan.labaKotor, closeTo(160000.0, 0.01));
      expect(hasil.laporan.labaBersih, closeTo(130000.0, 0.01));
      expect((hasil.laporan.totalAset - (hasil.laporan.totalKewajiban + hasil.laporan.totalEkuitas)).abs(), lessThan(1.0));
    });

    test('tutupBuku mengunci periode dan menggeser jurnal mundur ke hari sesudah tutup buku', () async {
      await repository.recordManualCashflow(
        const CashflowTransactionEntity(
          id: 'CSH-MAR',
          tanggal: '2026-03-10',
          nominal: 1000000.0,
          kategori: 'Setoran Modal',
          tipe: 'MASUK',
          metodePembayaran: 'Transfer Bank',
          sumberDana: 'BCA',
          keterangan: 'Modal Maret',
        ),
      );
      await repository.tutupBuku('2026-03-31', '2026-04-05');
      expect(await repository.tanggalTutupBuku(), '2026-03-31');

      final maretSebelum = (await repository.laporanJurnal('2026-03-01', '2026-03-31'))!.laporan.totalAset;

      // Keputusan owner 2026-11-08: nota bertanggal periode tertutup ditolak.
      const telat = CashflowTransactionEntity(
        id: 'CSH-TELAT',
        tanggal: '2026-03-20',
        nominal: 100000.0,
        kategori: 'Beban Operasional',
        tipe: 'KELUAR',
        metodePembayaran: 'Kas Tunai',
        sumberDana: 'Kas Tunai',
        keterangan: 'Nota telat Maret',
      );
      await expectLater(repository.recordManualCashflow(telat), throwsStateError);
      await expectLater(repository.deleteManualCashflow(db.store.cashflowTransactions['CSH-MAR']!), throwsStateError);
      await repository.recordManualCashflow(telat.copyWith(tanggal: '2026-04-01'));
      await repository.postingJurnal('2026-04-05');

      final maretSesudah = (await repository.laporanJurnal('2026-03-01', '2026-03-31'))!.laporan.totalAset;
      expect(maretSesudah, closeTo(maretSebelum, 0.01));

      final april = (await repository.laporanJurnal('2026-04-01', '2026-04-30'))!;
      expect(april.jurnal.any((j) => j.jurnal.kunci == 'KAS-CSH-TELAT' && j.jurnal.tanggal == '2026-04-01'), isTrue);
    });
  });

  // =========================================================================
  // 5. HPP RECIPES, PRODUCTION MATERIALS, LEFTOVER SABLON & SCHEDULE
  // =========================================================================
  group('5. HPP Recipes, Production Materials, Leftover Sablon & Schedule', () {
    test('rincianHpp mengikuti urutan Customer -> Standar -> Stok dan menghitung hargaSaran', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-16',
          namaBarang: 'Cup PP 16oz',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7gr',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
        ),
        isNew: true,
      );
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'LID-95',
          namaBarang: 'Tutup 95mm',
          material: 'PP',
          ukuran: '95mm',
          gramasi: '2gr',
          model: 'L001',
          bottomType: 'Flat',
          warna: 'Bening',
          kategori: 'TUTUP',
          harga: 100.0,
          hargaBeli: 65.0,
          hargaJual: 100.0,
        ),
        isNew: true,
      );
      await repository.saveCustomer(
        const CustomerEntity(id: 'CUST-A', namaCustomer: 'Kopi A'),
      );

      final dariStok = await repository.rincianHpp('CUST-A', 'CUP-16');
      expect(dariStok.sumber, 'Stok');
      expect(dariStok.total, closeTo(300.0, 0.01));

      await repository.simpanHppStandar('CUP-16', 60.0, 40.0, 15.0, 10.0, 0.0, null);
      final dariStandar = await repository.rincianHpp('CUST-A', 'CUP-16');
      expect(dariStandar.sumber, 'Standar');
      expect(dariStandar.total, closeTo(425.0, 0.01));

      await repository.simpanHppCustomer(
        const HppCustomerEntity(
          customerId: 'CUST-A',
          kodeBarang: 'CUP-16',
          kodeTutup: 'LID-95',
          modalSablon: 40.0,
          feeMarketing: 25.0,
          ongkirKirim: 20.0,
          diskon: 10.0,
          hargaJual: 600.0,
        ),
      );
      final dariCust = await repository.rincianHpp('CUST-A', 'CUP-16');
      expect(dariCust.sumber, 'Customer');
      // 300 + 65 + 40 + 25 + 20 + 10 diskon = 460 (aturan owner: diskon menambah modal)
      expect(dariCust.total, closeTo(460.0, 0.01));
      expect(dariCust.hargaSaran, closeTo(575.0, 0.01));
    });

    test('sisa sablon berlebih disimpan per customer dan bisa dipakai pesanan berikutnya', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP-LBR',
          namaBarang: 'Cup 16oz',
          material: 'PP',
          ukuran: '16 oz',
          gramasi: '7gr',
          model: 'C001',
          bottomType: 'Flat',
          warna: 'Bening',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 5000,
        ),
        isNew: true,
      );
      await repository.saveCustomer(
        const CustomerEntity(id: 'CUST-LBR', namaCustomer: 'Kopi Lebih', bolehTanpaDp: true),
      );
      await repository.saveSupplier(
        const SupplierEntity(id: 'SUP-SBL', nama: 'Mitra Sablon', tarifSablonPerPcs: 40.0),
      );

      await repository.createInvoiceAtomic(
        const InvoiceEntity(
          id: 'INV-LBR-1',
          nomorInvoice: 'INV/IPL/04/26/0201',
          customerId: 'CUST-LBR',
          tanggal: '2026-04-10',
          subtotal: 500000.0,
          totalAkhir: 500000.0,
          remainingAmount: 500000.0,
        ),
        const [
          InvoiceItemEntity(
            id: 'IT-LBR-1',
            invoiceId: 'INV-LBR-1',
            no: 1,
            kodeBarang: 'CUP-LBR',
            namaBarang: 'Cup 16oz',
            qty: 1000,
            hargaSatuan: 500.0,
            subtotal: 500000.0,
          ),
        ],
      );

      final task1 = repository.getActiveProductionTasks().single;
      await repository.updateProductionTaskStatus(task1.id, 'Selesai', qtyLebih: 50);

      expect(repository.getProductByKode('CUP-LBR')!.stockQty, 4950);
      expect((await repository.sisaSablonCustomer('CUST-LBR')).single.qty, 50);

      await repository.createInvoiceAtomic(
        const InvoiceEntity(
          id: 'INV-LBR-2',
          nomorInvoice: 'INV/IPL/04/26/0202',
          customerId: 'CUST-LBR',
          tanggal: '2026-04-12',
          subtotal: 500000.0,
          totalAkhir: 500000.0,
          remainingAmount: 500000.0,
        ),
        const [
          InvoiceItemEntity(
            id: 'IT-LBR-2',
            invoiceId: 'INV-LBR-2',
            no: 1,
            kodeBarang: 'CUP-LBR',
            namaBarang: 'Cup 16oz',
            qty: 1000,
            hargaSatuan: 500.0,
            subtotal: 500000.0,
          ),
        ],
      );

      final task2 = repository.getActiveProductionTasks().single;
      await repository.pakaiSisaSablon(task2.id, 50);

      expect(repository.getProductionTaskById(task2.id)!.qtyTarget, 950);
      expect(repository.getProductByKode('CUP-LBR')!.stockQty, 5000);
      expect(await repository.sisaSablonCustomer('CUST-LBR'), isEmpty);
    });
  });

  // =========================================================================
  // 6. PROMPT AGY STEP 1: MISSING REPOSITORY FUNCTIONS
  // =========================================================================
  group('6. Missing Repository Functions (Step 1)', () {
    test('recordReturBarang increases stock for customer and decreases stock for supplier', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'RET-01',
          namaBarang: 'Cup Retur Test',
          material: 'PP',
          ukuran: '12oz',
          model: 'Oval',
          bottomType: 'Oval',
          warna: 'Bening',
          kategori: 'BODY',
          harga: 400.0,
          hargaBeli: 250.0,
          hargaJual: 400.0,
          stockQty: 100,
        ),
        isNew: true,
      );

      // 1. Retur Customer: stok bertambah
      await repository.recordReturBarang(
        kodeBarang: 'RET-01',
        qty: 20,
        isCustomerRetur: true,
        alasan: 'Salah sablon logo',
        referensiDoc: 'INV-RET-CUST',
      );
      expect(repository.getProductByKode('RET-01')!.stockQty, 120);
      expect(
        db.stockMovements.any((m) => m.tipe == 'RETUR_MASUK' && m.qty == 20 && m.kodeBarang == 'RET-01'),
        isTrue,
      );

      // 2. Retur Supplier: stok berkurang
      await repository.recordReturBarang(
        kodeBarang: 'RET-01',
        qty: 50,
        isCustomerRetur: false,
        alasan: 'Barang reject dari pabrik',
        referensiDoc: 'PO-RET-SUPP',
      );
      expect(repository.getProductByKode('RET-01')!.stockQty, 70);
      expect(
        db.stockMovements.any((m) => m.tipe == 'RETUR_KELUAR' && m.qty == 50 && m.kodeBarang == 'RET-01'),
        isTrue,
      );

      // 3. Retur Supplier gagal jika stok tidak cukup
      expect(
        () => repository.recordReturBarang(
          kodeBarang: 'RET-01',
          qty: 200,
          isCustomerRetur: false,
          alasan: 'Kelebihan retur',
        ),
        throwsArgumentError,
      );
    });

    test('recordExpense saves expense and retrieves from getAllExpenses', () async {
      await repository.recordExpense(
        tanggal: '2026-10-22',
        kategori: 'Operasional',
        jumlah: 150000.0,
        keterangan: 'Beli bensin operasional',
      );

      final expenses = repository.getAllExpenses();
      expect(expenses.isNotEmpty, isTrue);
      expect(expenses.any((e) => e.kategori == 'Operasional' && e.jumlah == 150000.0), isTrue);
    });

    test('updateOrderStatus updates invoice status', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'B-ST',
          namaBarang: 'Barang Status',
          material: 'PP',
          ukuran: '16oz',
          model: 'C',
          bottomType: 'Datar',
          warna: 'Bening',
          kategori: 'BODY',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 2000,
        ),
        isNew: true,
      );
      await repository.saveCustomer(const CustomerEntity(id: 'CUST-ST', namaCustomer: 'Customer Status'));
      await repository.createInvoiceAtomic(
        const InvoiceEntity(
          id: 'INV-ST-1',
          nomorInvoice: '0001/INV/26',
          tanggal: '2026-10-22',
          customerId: 'CUST-ST',
          subtotal: 500000.0,
          totalAkhir: 500000.0,
          downPayment: 0.0,
          remainingAmount: 500000.0,
          statusPesanan: 'Draft',
        ),
        const [
          InvoiceItemEntity(
            id: 'IT-ST-1',
            invoiceId: 'INV-ST-1',
            no: 1,
            kodeBarang: 'B-ST',
            namaBarang: 'Barang Status',
            qty: 1000,
            hargaSatuan: 500.0,
            subtotal: 500000.0,
          ),
        ],
      );

      await repository.updateOrderStatus('INV-ST-1', 'Diproses');
      final inv = repository.getInvoiceById('INV-ST-1');
      expect(inv!.statusPesanan, 'Diproses');
    });

    test('updateSuratJalanStatus updates catatan and logs activity', () async {
      db.store.suratJalans['SJ-TEST-1'] = const SuratJalanEntity(
        id: 'SJ-TEST-1',
        nomorSuratJalan: '001/SJ/26',
        invoiceId: 'INV-SJ-1',
        tanggal: '2026-10-22',
        catatan: 'Dalam Perjalanan',
      );

      await repository.updateSuratJalanStatus('SJ-TEST-1', 'DITERIMA');
      expect(db.store.suratJalans['SJ-TEST-1']!.catatan, 'DITERIMA');
      expect(db.activityLogs.any((a) => a.tipe == 'DELIVERY' && a.referensiId == 'SJ-TEST-1'), isTrue);
    });

    test('updateInvoiceDeadline updates deadline and dueDate', () async {
      await repository.saveProduct(
        const ProductEntity(
          kodeBarang: 'B-DL',
          namaBarang: 'Barang DL',
          material: 'PP',
          ukuran: '16oz',
          model: 'C',
          bottomType: 'Datar',
          warna: 'Bening',
          kategori: 'BODY',
          harga: 500.0,
          hargaBeli: 300.0,
          hargaJual: 500.0,
          stockQty: 2000,
        ),
        isNew: true,
      );
      await repository.saveCustomer(const CustomerEntity(id: 'CUST-DL', namaCustomer: 'Customer DL'));
      await repository.createInvoiceAtomic(
        const InvoiceEntity(
          id: 'INV-DL-1',
          nomorInvoice: '0002/INV/26',
          tanggal: '2026-10-22',
          customerId: 'CUST-DL',
          subtotal: 500000.0,
          totalAkhir: 500000.0,
          downPayment: 0.0,
          remainingAmount: 500000.0,
        ),
        const [
          InvoiceItemEntity(
            id: 'IT-DL-1',
            invoiceId: 'INV-DL-1',
            no: 1,
            kodeBarang: 'B-DL',
            namaBarang: 'Barang DL',
            qty: 1000,
            hargaSatuan: 500.0,
            subtotal: 500000.0,
          ),
        ],
      );

      await repository.updateInvoiceDeadline('INV-DL-1', '2026-11-05');
      final inv = repository.getInvoiceById('INV-DL-1');
      expect(inv!.deadlineTanggal, '2026-11-05');
      expect(inv.dueDate, isNotNull);
    });

    test('reorderProductionTasks updates orderIndex sequence', () async {
      final t1 = const ProductionTaskEntity(
        id: 'TASK-ORD-1',
        nomorTask: 'TSK-01',
        kodeBarang: 'B1',
        namaBarang: 'B1',
        qtyTarget: 1000,
        deadlineTanggal: '2026-10-25',
        orderIndex: 5,
      );
      final t2 = const ProductionTaskEntity(
        id: 'TASK-ORD-2',
        nomorTask: 'TSK-02',
        kodeBarang: 'B2',
        namaBarang: 'B2',
        qtyTarget: 1000,
        deadlineTanggal: '2026-10-26',
        orderIndex: 8,
      );
      await repository.saveProductionTask(t1);
      await repository.saveProductionTask(t2);

      await repository.reorderProductionTasks([t2, t1]);
      expect(repository.getProductionTaskById('TASK-ORD-2')!.orderIndex, 1);
      expect(repository.getProductionTaskById('TASK-ORD-1')!.orderIndex, 2);
    });

    test('updateProductionTaskUrgency changes urgency and logs activity', () async {
      final t = const ProductionTaskEntity(
        id: 'TASK-URG-1',
        nomorTask: 'TSK-URG',
        kodeBarang: 'B1',
        namaBarang: 'B1',
        qtyTarget: 1000,
        deadlineTanggal: '2026-10-25',
        urgency: 'Sedang',
      );
      await repository.saveProductionTask(t);

      await repository.updateProductionTaskUrgency('TASK-URG-1', 'Urgent');
      expect(repository.getProductionTaskById('TASK-URG-1')!.urgency, 'Urgent');
      expect(db.activityLogs.any((a) => a.tipe == 'PRODUCTION' && a.referensiId == 'TASK-URG-1'), isTrue);
    });

    test('deleteCompletedInvoice menolak invoice yang punya pembayaran/kas', () async {
      await repository.saveCustomer(const CustomerEntity(id: 'CUST-DEL', namaCustomer: 'Customer Delete'));
      await repository.createInvoiceAtomic(
        const InvoiceEntity(
          id: 'INV-DEL-1',
          nomorInvoice: '0003/INV/26',
          tanggal: '2026-10-22',
          customerId: 'CUST-DEL',
          subtotal: 200000.0,
          totalAkhir: 200000.0,
          downPayment: 100000.0,
          remainingAmount: 100000.0,
        ),
        const [
          InvoiceItemEntity(
            id: 'IT-DEL-1',
            invoiceId: 'INV-DEL-1',
            no: 1,
            kodeBarang: 'B1',
            namaBarang: 'B1',
            qty: 500,
            hargaSatuan: 400.0,
            subtotal: 200000.0,
            totalModalPerPcs: 200.0,
          ),
        ],
      );
      await repository.recordInvoicePaymentWithProof(
        invoiceId: 'INV-DEL-1',
        jumlah: 100000.0,
        tanggal: '2026-10-22',
        metode: 'Kas Tunai',
      );

      expect(repository.getInvoiceById('INV-DEL-1'), isNotNull);
      expect(db.store.invoiceItems.values.any((i) => i.invoiceId == 'INV-DEL-1'), isTrue);
      expect(db.store.payments.values.any((p) => p.invoiceId == 'INV-DEL-1'), isTrue);

      await expectLater(repository.deleteCompletedInvoice('INV-DEL-1'), throwsStateError);
      expect(repository.getInvoiceById('INV-DEL-1'), isNotNull);
      expect(db.store.payments.values.any((p) => p.invoiceId == 'INV-DEL-1'), isTrue);
      expect(db.store.cashflowTransactions.values.any((t) => t.invoiceId == 'INV-DEL-1'), isTrue);
    });

    test('deleteCompletedInvoice menghapus invoice batal tanpa pembayaran', () async {
      await repository.saveCustomer(const CustomerEntity(id: 'CUST-DEL2', namaCustomer: 'Customer Delete 2'));
      await repository.createInvoiceAtomic(
        const InvoiceEntity(
          id: 'INV-DEL-2',
          nomorInvoice: '0004/INV/26',
          tanggal: '2026-10-22',
          customerId: 'CUST-DEL2',
          subtotal: 200000.0,
          totalAkhir: 200000.0,
          remainingAmount: 200000.0,
        ),
        const [
          InvoiceItemEntity(id: 'IT-DEL-2', invoiceId: 'INV-DEL-2', no: 1, kodeBarang: 'B1', namaBarang: 'B1', qty: 500, hargaSatuan: 400.0, subtotal: 200000.0),
        ],
      );
      await repository.cancelInvoice('INV-DEL-2');
      await repository.deleteCompletedInvoice('INV-DEL-2');
      expect(repository.getInvoiceById('INV-DEL-2'), isNull);
      expect(db.store.invoiceItems.values.any((i) => i.invoiceId == 'INV-DEL-2'), isFalse);
    });

    test('ensureDefaultCategories seeds categories only once', () async {
      db.masterLookups.clear();
      await repository.ensureDefaultCategories();
      final cat1 = db.masterLookups.where((l) => l.kategori == 'KATEGORI').toList();
      expect(cat1.length, 2);
      expect(cat1.map((c) => c.nama).toSet(), {'Body Wadah', 'Tutup Lid'});

      // Calling again should not duplicate
      await repository.ensureDefaultCategories();
      final cat2 = db.masterLookups.where((l) => l.kategori == 'KATEGORI').toList();
      expect(cat2.length, 2);
    });

    test('setInitialBalance sets balance and saves to store', () async {
      await repository.setInitialBalance(50000000.0, '2026-10-01');
      final init = repository.getInitialBalance();
      expect(init, isNotNull);
      expect(init!.jumlah, 50000000.0);
      expect(init.tanggal, '2026-10-01');
      expect(db.activityLogs.any((a) => a.tipe == 'CASHFLOW' && a.referensiId == 'initial_balance'), isTrue);
    });

    test('Cashflow category management save and delete', () async {
      final cat = CashflowCategoryEntity(id: 'CAT-TEST-1', nama: 'Listrik & Air', tipe: 'KELUAR');
      await repository.saveCashflowCategory(cat);
      expect(repository.getAllCashflowCategories().any((c) => c.id == 'CAT-TEST-1'), isTrue);

      await repository.deleteCashflowCategory('CAT-TEST-1');
      expect(repository.getAllCashflowCategories().any((c) => c.id == 'CAT-TEST-1'), isFalse);
    });
  });
}
