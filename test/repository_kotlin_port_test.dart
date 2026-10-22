// Port 1:1 dari app/src/test/.../RepositoryIntegrationTest.kt (app Kotlin). Nama tes = nama fungsi Kotlin.
// Bila tes ini gagal, perbaiki kode Dart, bukan tesnya: perilaku Kotlin adalah acuan.
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

late AppDatabase db;
late IndopackRepository repo;

InvoiceEntity invoice(String id, {double total = 1000000, double dp = 0, double diskon = 0, String terms = 'TEMPO_7'}) => InvoiceEntity(
      id: id,
      nomorInvoice: 'INV/TEST/$id',
      tanggal: '01/10/2026',
      customerId: 'C1',
      subtotal: total,
      totalAkhir: total,
      downPayment: dp,
      diskonPersen: diskon,
      diskonNominal: 0,
      statusPesanan: 'Diproses',
      paymentTerms: terms,
    );

InvoiceItemEntity item(String invId, int qty, {String kode = 'CUP', String? warnaTutup, int qtyTutup = 0}) => InvoiceItemEntity(
      id: '$invId-$kode',
      invoiceId: invId,
      no: 1,
      kodeBarang: kode,
      namaBarang: kode,
      qty: qty,
      hargaSatuan: 1000,
      subtotal: qty * 1000,
      warnaTutup: warnaTutup,
      qtyTutup: qtyTutup,
    );

int stock(String kode) => db.store.products[kode]!.stockQty;

/// Odoo: stok keluar & penjualan diakui saat surat jalan berangkat (kurir diisi), diproses mesin.
Future<void> kirim(String id, [String tanggal = '2026-10-01']) async {
  var sj = await repo.getSuratJalanByInvoice(id);
  if (sj == null) {
    sj = SuratJalanEntity(id: 'SJ-$id', nomorSuratJalan: 'SJ/$id', invoiceId: id, tanggal: tanggal);
    await repo.createSuratJalan(sj);
  }
  await repo.updateSuratJalanKurir(sj.id, 'Kurir Test');
  await repo.keluarkanStokTerkirim(tanggal);
}

List<InvoiceItemEntity> itemsOf(String inv) => db.store.invoiceItems.values.where((i) => i.invoiceId == inv).toList();
List<PaymentEntity> paymentsOf(String inv) => db.store.payments.values.where((p) => p.invoiceId == inv).toList();

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    db = AppDatabase();
    repo = IndopackRepository(db);
    // C1 diizinkan produksi tanpa DP supaya skenario produksi lama tetap teruji; alur tunggu DP diuji terpisah
    db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Toko A', alamat: '', bolehTanpaDp: true);
    db.store.products['CUP'] = const ProductEntity(kodeBarang: 'CUP', namaBarang: 'Cup 16oz', stockQty: 5000, hargaBeli: 100);
    db.store.products['LID-BENING'] = const ProductEntity(kodeBarang: 'LID-BENING', namaBarang: 'Tutup Bening', kategori: 'TUTUP', warna: 'BENING', stockQty: 5000, hargaBeli: 50);
  });

  test('updatingProductKeepsItsStockHistory', () async {
    await repo.recordManualStockMovement(kodeBarang: 'CUP', qty: 1000, tipe: 'MASUK', referensi: 'PO-1');
    expect(repo.getStockMovementsByProduct('CUP').length, 1);
    // Sama seperti listener Firestore / edit produk: upsert produk yang sudah ada
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(namaBarang: 'Cup 16oz baru');
    expect(repo.getStockMovementsByProduct('CUP').length, 1);
    expect(repo.getBatchesForProduct('CUP').where((b) => b.qtyTersisa > 0).length, 1);
  });

  test('updatingInvoiceKeepsItemsPaymentsAndSuratJalan', () async {
    await repo.createInvoiceAtomic(invoice('I1', dp: 100000), [item('I1', 1000)], buktiDpPath: 'bukti.jpg', catatKeCashflow: true);
    db.store.invoices['I1'] = db.store.invoices['I1']!.copyWith(catatan: 'edit dari device lain');
    expect(itemsOf('I1').length, 1);
    expect(paymentsOf('I1').length, 1);
    expect(await repo.getSuratJalanByInvoice('I1'), isNotNull);
  });

  test('sufficientStockIsNotFlaggedAsDeficit', () async {
    // Stok 5000, pesan 3000 -> cukup, tidak boleh Urgent/MTO
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 3000)]);
    await kirim('I1');
    final task = repo.getActiveProductionTasks().single;
    expect(task.isAutoMTO, isFalse);
    expect(stock('CUP'), 2000);
  });

  test('pairedLidLineDeductsStockButIsNotAProductionTask', () async {
    // Kartu barang baru: tutup jadi baris sendiri, body menunjuk ke kodenya
    final body = item('I1', 1000).copyWith(pairedKodeBarang: 'LID-BENING');
    final lid = item('I1', 1000, kode: 'LID-BENING').copyWith(no: 2, itemType: 'TUTUP');
    await repo.createInvoiceAtomic(invoice('I1'), [body, lid]);
    await kirim('I1');
    expect(repo.getActiveProductionTasks().single.kodeBarang, 'CUP');
    expect(stock('CUP'), 4000);
    expect(stock('LID-BENING'), 4000);
  });

  test('lowMarginWaitsForOwnerThenStoresActualFifoCost', () async {
    // Batch lama Rp 100, batch baru Rp 150 (harga naik)
    db.stockBatches.add(const StockBatchEntity(id: 'B1', kodeBarang: 'CUP', noPoPabrik: 'PO-1', tanggalMasuk: 1, qtyMasuk: 1000, qtyTersisa: 1000, hargaBeliPabrik: 100));
    db.stockBatches.add(const StockBatchEntity(id: 'B2', kodeBarang: 'CUP', noPoPabrik: 'PO-2', tanggalMasuk: 2, qtyMasuk: 4000, qtyTersisa: 4000, hargaBeliPabrik: 150));
    // Jual Rp 105, modal (harga beli terakhir) Rp 100 -> margin 4,8% < 10%
    final murah = item('I1', 2000).copyWith(hargaSatuan: 105, subtotal: 2000 * 105);
    await repo.createInvoiceAtomic(invoice('I1', total: murah.subtotal), [murah]);
    expect(db.store.invoices['I1']!.statusApproval, 'Menunggu Persetujuan');
    expect(stock('CUP'), 5000); // stok belum dipotong sebelum ACC

    await repo.approveInvoice('I1');
    await kirim('I1');
    final saved = itemsOf('I1').single;
    expect(stock('CUP'), 3000);
    expect(saved.totalModalPerPcs, closeTo(100, 0.001)); // estimasi saat jual
    expect(saved.hppFifoPerPcs, closeTo(125, 0.001)); // aktual FIFO: 1000 x 100 + 1000 x 150
    expect(saved.modalAktualPerPcs(), closeTo(125, 0.001));
  });

  test('healthyMarginIsApprovedImmediately', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]); // jual 1000, modal 100
    expect(db.store.invoices['I1']!.statusApproval, 'Disetujui');
  });

  test('transferWithoutProofIsRejectedButCashIsNot', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await expectLater(repo.recordPayment('I1', 100000, '05/10/2026', 'Transfer Bank BCA', null), throwsArgumentError);
    await repo.recordPayment('I1', 100000, '05/10/2026', 'Kas Tunai', null);
    expect(paymentsOf('I1').length, 1);
  });

  test('invoiceAcceptsAtMostThreePaymentsAndTheThirdMustSettle', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]); // total 1.000.000
    await repo.recordPayment('I1', 300000, '05/10/2026', 'Kas Tunai', 'DP');
    await repo.recordPayment('I1', 300000, '06/10/2026', 'Kas Tunai', 'Cicilan');
    await expectLater(repo.recordPayment('I1', 100000, '07/10/2026', 'Kas Tunai', null), throwsA(isA<StateError>())); // sisa 400.000
    await repo.recordPayment('I1', 400000, '07/10/2026', 'Kas Tunai', 'Pelunasan');
    expect(db.store.invoices['I1']!.remainingAmount, closeTo(0, 0.01));
  });

  test('cancelAfterSablonScrapsPrintedCupsAndCountsTheLoss', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]); // modal Rp 100 (harga beli)
    await kirim('I1');
    expect(stock('CUP'), 4000);
    await repo.cancelInvoice('I1', qtyDisablon: {'CUP': 300});
    expect(stock('CUP'), 4700); // hanya 700 yang belum disablon kembali
    final scrap = db.stockMovements.where((m) => m.invoiceId == 'I1').singleWhere((m) => m.tipe == 'SCRAP');
    expect(scrap.qty, 300);
    expect(scrap.hargaSatuan, closeTo(100, 0.001));
    // Invoice batal tidak dihitung; kerugian scrap 300 x 100 mengurangi laba
    expect((await repo.getDashboardMetrics()).totalProfitAccrual, closeTo(-30000, 0.01));
  });

  test('rejectOnCompletingTaskCutsStockOnceAndCountsTheLoss', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    final task = repo.getActiveProductionTasks().single;
    await repo.updateProductionTaskStatus(task.id, 'Selesai', qtyReject: 50);
    await repo.updateProductionTaskStatus(task.id, 'Selesai', qtyReject: 50); // simpan ulang tidak memotong lagi
    expect(stock('CUP'), 3950);
    expect(repo.getStockMovementsByProduct('CUP').singleWhere((m) => m.tipe == 'REJECT').qty, 50);
    // laba: 1000 x (1000 - 100) - 50 x 100 (FIFO fallback harga beli)
    expect((await repo.getDashboardMetrics()).totalProfitAccrual, closeTo(895000, 0.01));
  });

  test('lastPurchasePricePerItemShowsPreviousPriceForTrend', () {
    PurchaseOrderEntity po(String id, String tgl) => PurchaseOrderEntity(id: id, nomorPO: id, supplierId: 'S1', tanggalPesan: tgl);
    PurchaseOrderItemEntity itm(String po, String kode, double harga) =>
        PurchaseOrderItemEntity(id: '$po-$kode', poId: po, kodeBarang: kode, namaBarang: kode, qty: 1000, hargaSatuan: harga);
    final hasil = hargaTerakhirPerBarang([
      // terbaru dulu
      (po('PO3', '2026-10-10'), [itm('PO3', 'CUP', 120)]),
      (po('PO2', '2026-09-10'), [itm('PO2', 'CUP', 100), itm('PO2', 'LID', 50)]),
      (po('PO1', '2026-08-10'), [itm('PO1', 'CUP', 90)]),
    ]);
    final cup = hasil.singleWhere((h) => h.kodeBarang == 'CUP');
    expect(cup.hargaTerakhir, 120);
    expect(cup.hargaSebelumnya, 100);
    expect(cup.tanggal, '2026-10-10');
    expect(hasil.singleWhere((h) => h.kodeBarang == 'LID').hargaSebelumnya, isNull);
  });

  test('extraDeliveryAddressIsSavedOnceAndUsedByTheOrder', () async {
    db.store.customers['C2'] = const CustomerEntity(id: 'C2', namaCustomer: 'Toko B', alamat: 'Jl. Utama 1');
    await repo.addCustomerAddress('C2', '  Gudang Cabang, Jl. Dua 2 ');
    await repo.addCustomerAddress('C2', 'Gudang Cabang, Jl. Dua 2'); // duplikat diabaikan
    await repo.addCustomerAddress('C2', 'Jl. Utama 1'); // sama dengan alamat utama
    final cust = db.store.customers['C2']!;
    expect(cust.semuaAlamat(), ['Jl. Utama 1', 'Gudang Cabang, Jl. Dua 2']);
    final inv = invoice('I1').copyWith(customerId: 'C2', alamatKirim: 'Gudang Cabang, Jl. Dua 2');
    expect(inv.alamatTujuan(cust), 'Gudang Cabang, Jl. Dua 2');
    expect(inv.copyWith(alamatKirim: null).alamatTujuan(cust), 'Jl. Utama 1');
  });

  test('belowMoqNeedsOwnerApprovalButLidWithoutMoqDoesNot', () async {
    db.store.products['LID-BENING'] = db.store.products['LID-BENING']!.copyWith(moq: 0);
    // Cup 1000 (MOQ 1000) + tutup 500 (tanpa MOQ) -> langsung disetujui
    final body = item('I1', 1000).copyWith(pairedKodeBarang: 'LID-BENING');
    final lid = item('I1', 500, kode: 'LID-BENING').copyWith(no: 2, itemType: 'TUTUP');
    await repo.createInvoiceAtomic(invoice('I1', total: 1500000), [body, lid]);
    expect(db.store.invoices['I1']!.statusApproval, 'Disetujui');
    // Cup 500 < MOQ 1000 -> tidak ditolak, tapi menunggu ACC Owner dan alasannya jelas
    await repo.createInvoiceAtomic(invoice('I2', total: 500000), [item('I2', 500)]);
    expect(db.store.invoices['I2']!.statusApproval, 'Menunggu Persetujuan');
    expect((await repo.alasanPerluApproval('I2')).single, contains('MOQ 1.000'));
  });

  test('productionWaitsForDpUnlessOwnerAllowsTheCustomer', () async {
    db.store.customers['C3'] = const CustomerEntity(id: 'C3', namaCustomer: 'Toko Baru', alamat: '');
    await repo.createInvoiceAtomic(invoice('I1').copyWith(customerId: 'C3'), [item('I1', 1000)]);
    expect(stock('CUP'), 5000); // Odoo: konfirmasi hanya memesan stok
    expect((await repo.stokDipesan())['CUP'], 1000);
    expect(repo.getActiveProductionTasks(), isEmpty); // produksi menunggu DP
    await repo.recordPayment('I1', 500000, '05/10/2026', 'Kas Tunai', 'DP');
    expect(repo.getActiveProductionTasks().length, 1); // DP masuk -> antre produksi
    await repo.recordPayment('I1', 500000, '06/10/2026', 'Kas Tunai', 'Pelunasan');
    expect(repo.getActiveProductionTasks().length, 1); // tidak dobel
    // Izin Owner: pesanan customer ini yang masih menunggu langsung masuk antrean
    await repo.createInvoiceAtomic(invoice('I2').copyWith(customerId: 'C3'), [item('I2', 1000)]);
    expect(repo.getActiveProductionTasks().length, 1);
    await repo.setBolehTanpaDp('C3', true);
    expect(repo.getActiveProductionTasks().length, 2);
  });

  test('supplierCompareRanksBySameTypeLandedCost', () async {
    // Jenis sama (PP, 16oz, Flat, BENING, BODY), beda vendor/kode
    final cupA = db.store.products['CUP']!;
    db.store.products['CUP-B'] = cupA.copyWith(kodeBarang: 'CUP-B', namaBarang: 'Cup 16oz Pabrik B', merk: 'Pabrik B');
    db.store.suppliers['SA'] = const SupplierEntity(id: 'SA', nama: 'Pabrik A', alamat: '');
    db.store.suppliers['SB'] = const SupplierEntity(id: 'SB', nama: 'Pabrik B', alamat: '');
    // A: Rp 900 + ongkir 100.000 / 5.000 pcs = Rp 920 ; B: Rp 880 + ongkir 300.000 / 5.000 = Rp 940
    db.store.purchaseOrders['PA'] = const PurchaseOrderEntity(id: 'PA', nomorPO: 'PO-A', supplierId: 'SA', tanggalPesan: '2026-10-01', status: 'Diterima', ongkir: 100000);
    db.store.purchaseOrderItems['PA1'] = const PurchaseOrderItemEntity(id: 'PA1', poId: 'PA', kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qty: 5000, hargaSatuan: 900);
    db.store.purchaseOrders['PB'] = const PurchaseOrderEntity(id: 'PB', nomorPO: 'PO-B', supplierId: 'SB', tanggalPesan: '2026-10-02', status: 'Diterima', ongkir: 300000);
    db.store.purchaseOrderItems['PB1'] = const PurchaseOrderItemEntity(id: 'PB1', poId: 'PB', kodeBarang: 'CUP-B', namaBarang: 'Cup 16oz Pabrik B', qty: 5000, hargaSatuan: 880);
    final banding = await repo.bandingHargaSupplier('CUP-B');
    expect(banding.map((b) => b.supplier), ['Pabrik A', 'Pabrik B']);
    expect(banding.first.hargaSampaiGudang, closeTo(920, 0.001));
    expect(banding.last.hargaSampaiGudang, closeTo(940, 0.001));
    expect((await repo.bandingHargaSupplier('LID-BENING')).where((b) => b.kodeBarang.startsWith('CUP')), isEmpty); // tutup bukan jenis yang sama
    // PO dari dialog Buat PO menyimpan NAMA supplier di supplierId: tetap muncul di Detail Vendor
    db.store.purchaseOrders['PA2'] = const PurchaseOrderEntity(id: 'PA2', nomorPO: 'PO-A2', supplierId: 'Pabrik A', tanggalPesan: '2026-10-05');
    expect((await repo.getVendorSummary(db.store.suppliers['SA']!)).pos.length, 2);
  });

  test('finishedTaskCreatesSablonDebtOnceAndReopenCancelsIt', () async {
    db.store.suppliers['IQ'] = const SupplierEntity(id: 'IQ', nama: 'Iqbal', alamat: '', tarifSablonPerPcs: 35, terminHari: 7);
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    final task = repo.getActiveProductionTasks().single;
    await repo.updateProductionTaskStatus(task.id, 'Selesai', qtyReject: 20);
    await repo.updateProductionTaskStatus(task.id, 'Selesai'); // simpan ulang tidak dobel
    final utang = db.store.hutangPiutangs['HTG-SABLON-${task.id}']!;
    expect(utang.pihak, 'Iqbal');
    expect(utang.nominal, closeTo(1020 * 35.0, 0.01)); // reject ikut dicetak
    await repo.updateProductionTaskStatus(task.id, 'Proses'); // dibuka lagi, belum dibayar -> batal
    expect(db.store.hutangPiutangs['HTG-SABLON-${task.id}'], isNull);
  });

  test('marketingFeeIsRecordedOnceWhenInvoiceIsPaidInFull', () async {
    // Harga jual Rp 4 jt -> tingkat 2,5-5 jt = 5% = Rp 200.000
    final inv = invoice('I1', total: 4000000).copyWith(marketing: 'Muslim');
    await repo.createInvoiceAtomic(inv, [item('I1', 4000)]);
    expect(db.store.hutangPiutangs['HTG-FEE-I1'], isNull); // belum lunas
    await repo.recordPayment('I1', 2000000, '05/10/2026', 'Kas Tunai', 'DP');
    expect(db.store.hutangPiutangs['HTG-FEE-I1'], isNull);
    await repo.recordPayment('I1', 2000000, '06/10/2026', 'Kas Tunai', 'Pelunasan');
    final fee = db.store.hutangPiutangs['HTG-FEE-I1']!;
    expect(fee.pihak, 'Muslim');
    expect(fee.nominal, closeTo(200000, 0.01));
  });

  test('marketingFeeTiersFollowTheSheet', () {
    expect(Formatters.feeMarketingPersen(2000000), 6.0);
    expect(Formatters.feeMarketingPersen(2500000), 5.0);
    expect(Formatters.feeMarketingPersen(5000001), 4.0);
    expect(Formatters.feeMarketingPersen(25000000), 3.0);
    expect(Formatters.feeMarketingPersen(30000000), 2.0);
  });
}
