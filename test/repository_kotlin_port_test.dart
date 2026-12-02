// Port 1:1 dari app/src/test/.../RepositoryIntegrationTest.kt (app Kotlin). Nama tes = nama fungsi Kotlin.
// Bila tes ini gagal, perbaiki kode Dart, bukan tesnya: perilaku Kotlin adalah acuan.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/analitik.dart';
import 'package:gudangku/core/excel_service.dart';
import 'package:gudangku/core/laporan_excel.dart';
import 'package:gudangku/core/ongkir.dart';
import 'package:gudangku/core/xlsx.dart' show bacaBarisXlsx;
import 'package:gudangku/core/kemas.dart';
import 'package:gudangku/core/pdf_service.dart';
import 'package:gudangku/core/diskon.dart';
import 'package:gudangku/core/harga_supplier.dart';
import 'package:gudangku/core/retur_supplier.dart';
import 'package:gudangku/core/selisih_faktur.dart';
import 'package:gudangku/core/status_pesanan.dart';
import 'package:gudangku/main.dart';
import 'package:xml/xml.dart';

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
    await repo.updateProductionTaskStatus(repo.getActiveProductionTasks().single.id, 'Selesai');
    await repo.kirimPesanan(invoiceId: 'I1', namaKurir: 'Dodi', fotoKurir: 'kurir.jpg');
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
    // Simulasikan retry setelah hari produksi, tanpa menunggu jam perangkat.
    final selesaiAwal = DateTime(2026, 11, 19, 23, 58).millisecondsSinceEpoch;
    db.store.productionTasks[task.id] =
        db.store.productionTasks[task.id]!.copyWith(selesaiTimestamp: selesaiAwal);
    await repo.updateProductionTaskStatus(task.id, 'Selesai', qtyReject: 50); // simpan ulang tidak memotong lagi
    expect(db.store.productionTasks[task.id]!.selesaiTimestamp, selesaiAwal);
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
    final pelanggan = db.store.customers['C3']!;
    await repo.saveCustomer(pelanggan.copyWith(bolehTanpaDp: true));
    expect(repo.getActiveProductionTasks().length, 2);
  });

  test('tanpa DP: produksi selesai sebelum tiga pembayaran', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    expect(paymentsOf('I1'), isEmpty);
    expect(repo.sisaPiutang(db.store.invoices['I1']!), 1000000);

    final task = repo.getActiveProductionTasks().single;
    await repo.updateProductionTaskStatus(task.id, 'Selesai');
    expect(paymentsOf('I1'), isEmpty);
    await kirim('I1', '2026-10-07');
    expect(db.store.invoices['I1']!.tanggalKirim, isNotNull);

    Future<void> bayar(double nominal, String requestId) =>
        repo.recordInvoicePaymentWithProof(
          invoiceId: 'I1',
          jumlah: nominal,
          tanggal: '2026-10-08',
          metode: 'Kas Tunai',
          requestId: requestId,
        );

    await bayar(200000, 'satu');
    await bayar(300000, 'dua');
    await expectLater(bayar(100000, 'kurang'), throwsStateError);
    expect(paymentsOf('I1'), hasLength(2));
    expect(repo.sisaPiutang(db.store.invoices['I1']!), 500000);

    await bayar(500000, 'tiga');
    await expectLater(bayar(1000, 'empat'), throwsStateError);
    expect(paymentsOf('I1'), hasLength(3));
    expect(repo.sisaPiutang(db.store.invoices['I1']!), 0);
    final kas = db.store.cashflowTransactions.values.where((tx) => tx.invoiceId == 'I1');
    expect(kas, hasLength(3));
    expect(kas.fold<double>(0, (total, tx) => total + tx.nominal), 1000000);
    await repo.postingJurnal('2026-10-31');
    final laporan = (await repo.laporanJurnal('2026-10-01', '2026-10-31'))!;
    final piutang = laporan.laporan.neracaSaldo
        .where((baris) => baris.akun == Akun.PIUTANG_USAHA)
        .fold<double>(0, (total, baris) => total + baris.saldo);
    expect(piutang, closeTo(0, 0.5));
  });

  test('tanpa DP: pembayaran pertama boleh langsung lunas', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    expect(paymentsOf('I1'), isEmpty);

    await repo.recordPayment('I1', 1000000, '2026-10-08', 'Kas Tunai', 'Pelunasan');
    expect(paymentsOf('I1'), hasLength(1));
    expect(repo.sisaPiutang(db.store.invoices['I1']!), 0);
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
    expect(utang.tanggal, Formatters.getCurrentDateStr()); // tanggal selesai, bukan tanggal invoice
    expect(utang.jatuhTempo, isNot(utang.tanggal));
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

  List<CashflowTransactionEntity> kasInvoice(String id) => db.store.cashflowTransactions.values.where((t) => t.invoiceId == id).toList();

  test('ownerCapitalIsNotCountedAsProfit', () async {
    final sebelum = await repo.getDashboardMetrics();
    await repo.recordManualCashflow(const CashflowTransactionEntity(id: 'M1', tanggal: '2026-10-01', nominal: 5000000, kategori: 'Setoran Modal', tipe: 'MASUK', keterangan: 'Modal Andre', metodePembayaran: 'Transfer Bank'));
    await repo.recordManualCashflow(const CashflowTransactionEntity(id: 'M2', tanggal: '2026-10-02', nominal: 1000000, kategori: 'Pengembalian Modal / Dividen', tipe: 'KELUAR', keterangan: 'Bagi hasil Andre', metodePembayaran: 'Transfer Bank'));
    await repo.recordManualCashflow(const CashflowTransactionEntity(id: 'B1', tanggal: '2026-10-03', nominal: 100000, kategori: 'Biaya Operasional', tipe: 'KELUAR', keterangan: 'Listrik', metodePembayaran: 'Kas Tunai'));
    // Hanya biaya operasional yang mengurangi laba kas; modal masuk/keluar tidak
    expect((await repo.getDashboardMetrics()).labaCashBasis, closeTo(sebelum.labaCashBasis - 100000, 0.01));
  });

  test('dueSummaryCountsDebtsDueSoonAndOverdueReceivables', () async {
    db.store.hutangPiutangs['H1'] = const HutangPiutangEntity(id: 'H1', tipe: 'HUTANG', pihak: 'Pabrik A', nominal: 1000000, tanggal: '2026-10-01', jatuhTempo: '2026-10-17');
    db.store.hutangPiutangs['H2'] = const HutangPiutangEntity(id: 'H2', tipe: 'HUTANG', pihak: 'Pabrik B', nominal: 500000, tanggal: '2026-10-01', jatuhTempo: '2026-11-30'); // masih lama
    db.store.hutangPiutangs['P1'] = const HutangPiutangEntity(id: 'P1', tipe: 'PIUTANG', pihak: 'Toko X', nominal: 300000, tanggal: '2026-09-01', jatuhTempo: '2026-10-10');
    await repo.createInvoiceAtomic(invoice('I1').copyWith(dueDate: 1), [item('I1', 1000)]); // tempo sudah lewat, belum bayar
    final jt = await repo.ringkasanJatuhTempo('2026-10-16', 2);
    expect(jt.hutangJumlah, 1);
    expect(jt.hutangTotal, closeTo(1000000, 0.01));
    expect(jt.piutangJumlah, 2);
    expect(jt.piutangTotal, closeTo(1300000, 0.01));
  });

  test('returnCreditCanPayTheNextOrderWithoutCash', () async {
    // Kredit retur Rp 300.000 untuk customer Toko A
    db.store.hutangPiutangs['HTG-RETUR-R1'] = const HutangPiutangEntity(id: 'HTG-RETUR-R1', tipe: 'HUTANG', pihak: 'Toko A', nominal: 300000, tanggal: '2026-10-01');
    await repo.createInvoiceAtomic(invoice('I2'), [item('I2', 1000)]); // tagihan Rp 1.000.000
    final kasSebelum = db.store.cashflowTransactions.length;
    expect(await repo.kreditReturCustomer('C1'), closeTo(300000, 0.01));
    expect(await repo.pakaiKreditRetur('I2'), closeTo(300000, 0.01));
    expect(db.store.invoices['I2']!.remainingAmount, closeTo(700000, 0.01));
    expect(await repo.kreditReturCustomer('C1'), closeTo(0, 0.01));
    expect(db.store.hutangPiutangs['HTG-RETUR-R1']!.status, 'Lunas');
    expect(db.store.cashflowTransactions.length, kasSebelum); // tidak ada uang masuk/keluar
    // Kredit tidak memakan jatah 3 kali bayar
    await repo.recordPayment('I2', 200000, '05/10/2026', 'Kas Tunai', null);
    await repo.recordPayment('I2', 200000, '06/10/2026', 'Kas Tunai', null);
    await repo.recordPayment('I2', 300000, '07/10/2026', 'Kas Tunai', null);
    expect(db.store.invoices['I2']!.remainingAmount, closeTo(0, 0.01));
  });

  test('stockChangeIsMarkedSentAsADeltaOnce', () async {
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(stokTersinkron: 5000);
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    final cup = db.store.products['CUP']!;
    expect(cup.stockQty, 4000);
    expect(cup.stokTersinkron, 4000); // selisih -1.000 sudah dikirim, tidak akan dikirim ulang
  });

  test('overpaymentBecomesCustomerCredit', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]); // tagihan Rp 1.000.000
    await repo.recordPayment('I1', 1200000, '05/10/2026', 'Kas Tunai', null);
    expect(db.store.invoices['I1']!.remainingAmount, closeTo(0, 0.01));
    expect(paymentsOf('I1').fold(0.0, (a, p) => a + p.jumlah), closeTo(1000000, 0.01));
    expect(await repo.kreditReturCustomer('C1'), closeTo(200000, 0.01)); // kelebihan jadi kredit, kas tetap 1,2 jt
    expect(kasInvoice('I1').fold(0.0, (a, t) => a + t.nominal), closeTo(1200000, 0.01));
  });

  test('dpForPendingOrderIsCashAndBecomesCreditWhenRejected', () async {
    await repo.saveCompanyProfile(const CompanyProfileEntity(id: 1, thresholdApprovalDiskonPersen: 15));
    // Diskon 20% >= batas 15% -> menunggu ACC; DP 300 rb transfer dengan bukti
    await repo.createInvoiceAtomic(invoice('I1', dp: 300000, diskon: 20), [item('I1', 1000)], buktiDpPath: 'b.jpg', catatKeCashflow: true);
    expect(kasInvoice('I1').fold(0.0, (a, t) => a + t.nominal), closeTo(300000, 0.01));
    await repo.rejectInvoice('I1', 'Harga tidak masuk');
    expect(await repo.kreditReturCustomer('C1'), closeTo(300000, 0.01)); // bisa di-refund atau dipotong ke pesanan lain
  });

  test('stockCountShortageConsumesFifoAndIsALoss', () async {
    db.stockBatches.add(const StockBatchEntity(id: 'B1', kodeBarang: 'CUP', noPoPabrik: 'PO-1', tanggalMasuk: 1, qtyMasuk: 5000, qtyTersisa: 5000, hargaBeliPabrik: 120));
    final labaSebelum = (await repo.getDashboardMetrics()).totalProfitAccrual;
    await repo.performStockOpname('CUP', 4900); // hilang 100 pcs
    expect(repo.getBatchesForProduct('CUP').fold(0, (a, b) => a + b.qtyTersisa), 4900);
    expect((await repo.getDashboardMetrics()).totalProfitAccrual, closeTo(labaSebelum - 100 * 120.0, 0.01));
  });

  test('printedReturnIsScrapNotStock', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    await repo.saveReturBarang(const ReturBarangEntity(id: 'R9', kodeBarang: 'CUP', qty: 100, tanggal: '2026-10-03', alasan: 'Cetakan miring', invoiceIdAsal: 'I1', status: 'Selesai', bisaDijual: false));
    expect(stock('CUP'), 4000); // tidak kembali ke stok jual
    expect(db.stockMovements.where((m) => m.invoiceId == 'I1').singleWhere((m) => m.tipe == 'SCRAP').qty, 100);
  });

  test('cancelledStockReturnsAtItsOriginalFifoCost', () async {
    db.stockBatches.add(const StockBatchEntity(id: 'B1', kodeBarang: 'CUP', noPoPabrik: 'PO-1', tanggalMasuk: 1, qtyMasuk: 5000, qtyTersisa: 5000, hargaBeliPabrik: 90));
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]); // keluar @ Rp 90 FIFO, harga beli master Rp 100
    await kirim('I1');
    await repo.cancelInvoice('I1');
    final kembali = repo.getBatchesForProduct('CUP').singleWhere((b) => b.noPoPabrik == 'BATAL INV/TEST/I1');
    expect(kembali.hargaBeliPabrik, closeTo(90, 0.001));
  });

  test('returnReducesUnpaidMarketingFee', () async {
    final inv = invoice('I1', total: 4000000).copyWith(marketing: 'Muslim');
    await repo.createInvoiceAtomic(inv, [item('I1', 4000)]);
    await kirim('I1');
    await repo.recordPayment('I1', 4000000, '05/10/2026', 'Kas Tunai', null); // lunas -> fee 5% = 200.000
    await repo.saveReturBarang(const ReturBarangEntity(id: 'R2', kodeBarang: 'CUP', qty: 1000, tanggal: '2026-10-06', alasan: 'Rusak', invoiceIdAsal: 'I1', status: 'Selesai', bisaDijual: false));
    // retur 1.000 x Rp 1.000 = Rp 1 jt -> fee berkurang 5% x 1 jt = 50.000
    expect(db.store.hutangPiutangs['HTG-FEE-I1']!.nominal, closeTo(150000, 0.01));
  });

  test('batal setelah fee marketing dibayar: fee jadi piutang ke marketing', () async {
    final inv = invoice('I1').copyWith(marketing: 'Muslim');
    await repo.createInvoiceAtomic(inv, [item('I1', 1000)]);
    await repo.recordPayment('I1', 1000000, '2026-10-05', 'Kas Tunai', null); // lunas -> fee 6% = 60.000
    await repo.recordHutangPiutangPayment(id: 'HTG-FEE-I1', jumlah: 60000, tanggal: '2026-10-06', metode: 'Kas Tunai');
    await repo.recordInvoiceRefund(invoiceId: 'I1', jumlah: 1000000, tanggal: '2026-10-07', metode: 'Kas Tunai');
    expect(db.store.hutangPiutangs.keys.where((k) => k.startsWith('PTG-FEE-')), isEmpty); // refund saja belum
    await repo.cancelInvoice('I1');
    final ptg = db.store.hutangPiutangs['PTG-FEE-BATAL-I1']!;
    expect(ptg.tipe, 'PIUTANG');
    expect(ptg.pihak, 'Muslim');
    expect(ptg.nominal, closeTo(60000, 0.01));
    await repo.cancelInvoice('I1'); // batal dua kali tidak dobel
    expect(db.store.hutangPiutangs.keys.where((k) => k.startsWith('PTG-FEE-')).length, 1);
  });

  test('deliveryCostIsLinkedToTheOrder', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await repo.catatOngkirPesanan('I1', 75000, 'BCA');
    await repo.catatOngkirPesanan('I1', 25000, 'Kas Tunai');
    expect(await repo.totalOngkirPesanan('I1'), closeTo(100000, 0.01));
  });

  test('orderProfitUsesRealCosts', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await repo.catatOngkirPesanan('I1', 75000, 'BCA');
    final l = (await repo.labaPesanan('I1'))!;
    expect(l.pendapatan, closeTo(1000000, 0.01));
    expect(l.hppBarang, closeTo(100000, 0.01)); // 1.000 x Rp 100
    expect(l.ongkirKirim, closeTo(75000, 0.01));
    expect(l.laba, closeTo(825000, 0.01));
  });

  test('balanceSheetBalances', () async {
    await repo.recordManualCashflow(const CashflowTransactionEntity(id: 'M1', tanggal: '2026-10-01', nominal: 5000000, kategori: 'Setoran Modal', tipe: 'MASUK', keterangan: 'Modal', metodePembayaran: 'Transfer Bank'));
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await repo.recordPayment('I1', 400000, '05/10/2026', 'Kas Tunai', null);
    final n = await repo.neraca();
    expect(n.kas, closeTo(5400000, 0.01));
    expect(n.piutang, closeTo(600000, 0.01));
    expect(n.modalDisetor, closeTo(5000000, 0.01));
    expect(n.totalAset, closeTo(n.utang + n.modalDisetor + n.labaDitahan, 0.01));
  });

  Map<String, double> saldoJurnal() {
    final m = <String, double>{};
    for (final b in db.store.jurnalBaris) {
      m.update(b.akun, (v) => v + b.debit - b.kredit, ifAbsent: () => b.debit - b.kredit);
    }
    return m;
  }

  test('journalsBalanceAndFollowTheOrder', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    await repo.recordPayment('I1', 400000, '05/10/2026', 'Kas Tunai', null);
    expect(await repo.postingJurnal('2026-10-06'), greaterThan(0));
    final s = saldoJurnal();
    expect(s.values.fold(0.0, (a, b) => a + b), closeTo(0, 0.01)); // debit = kredit
    expect(s[Akun.KAS] ?? 0, closeTo(400000, 0.01));
    expect(s[Akun.PIUTANG_USAHA] ?? 0, closeTo(600000, 0.01));
    expect(s[Akun.PENJUALAN] ?? 0, closeTo(-1000000, 0.01));
    expect(s[Akun.HPP] ?? 0, closeTo(100000, 0.01)); // 1.000 x Rp 100
    expect(await repo.postingJurnal('2026-10-06'), 0); // tidak dobel
  });

  test('bundledLidCostIsPartOfCostOfGoods', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000, warnaTutup: 'BENING', qtyTutup: 1000)]);
    await kirim('I1');
    await repo.postingJurnal('2026-10-06');
    // cup 1.000 x Rp 100 + tutup 1.000 x Rp 50
    expect(saldoJurnal()[Akun.HPP] ?? 0, closeTo(150000, 0.01));
    expect((await repo.labaPesanan('I1'))!.hppBarang, closeTo(150000, 0.01));
  });

  test('masterListRowsUseRealCostsFromOrderJournals', () async {
    final cup = item('I1', 1000).copyWith(pairedKodeBarang: 'LID-BENING');
    final lid = item('I1', 1000, kode: 'LID-BENING').copyWith(itemType: 'TUTUP', hargaSatuan: 150, subtotal: 150000);
    await repo.createInvoiceAtomic(invoice('I1', total: 1150000), [cup, lid]);
    await kirim('I1');
    await repo.catatOngkirPesanan('I1', 50000, 'Kas Tunai');
    await repo.postingJurnal('2026-10-06');
    final baris = gabungTutupKeCup(itemsOf('I1'));
    expect(baris.length, 1); // tutup digabung ke baris cup
    expect(baris.single.hargaSatuan, closeTo(1150, 0.01));
    final b = (await repo.biayaNyataPerBaris(['I1']))[cup.id]!;
    expect(b.cup, closeTo(100, 0.01));
    expect(b.tutup, closeTo(50, 0.01));
    expect(b.ongkir, closeTo(50, 0.01)); // 50.000 / 1.000 pcs dari jurnal bertanda pesanan
    expect(b.sablon, isNull); // belum ada jasa sablon -> laporan pakai estimasi
  });

  test('financialReportsComeFromJournals', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    await repo.recordPayment('I1', 400000, '05/10/2026', 'Kas Tunai', null);
    await repo.postingJurnal('2026-10-06');
    final lj = (await repo.laporanJurnal('2026-10-01', '2026-10-31'))!;
    final l = lj.laporan;
    expect(l.labaPeriode, closeTo(900000, 0.01)); // 1 jt - HPP 100 rb
    expect(l.aset, closeTo(l.kewajiban + l.ekuitas + l.labaDitahan, 0.01));
    expect(lj.cek[0].cocok, isTrue); // debit = kredit
    expect(lj.cek[1].cocok, isTrue); // kas jurnal = cashflow
    expect((await repo.laporanJurnal('2026-11-01', '2026-11-30'))!.jurnal.firstOrNull, isNull);
  });

  test('closedPeriodKeepsItsReports', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    await repo.tutupBuku('2026-10-31', '2026-11-05');
    final oktober = (await repo.laporanJurnal('2026-10-01', '2026-10-31'))!.laporan.labaPeriode;
    // Kas, pembayaran, refund, transfer, bayar hutang bertanggal Oktober ditolak setelah tutup buku
    const m9 = CashflowTransactionEntity(id: 'M9', tanggal: '2026-10-20', nominal: 50000, kategori: 'Listrik', tipe: 'KELUAR', keterangan: 'PLN', metodePembayaran: 'Tunai');
    await expectLater(repo.recordManualCashflow(m9), throwsStateError);
    await expectLater(repo.recordPayment('I1', 1000, '20/10/2026', 'Kas Tunai', null), throwsStateError);
    await expectLater(repo.recordInternalTransfer('BCA', 'Kas Tunai', 1000, '2026-10-31'), throwsStateError);
    await repo.recordManualCashflow(m9.copyWith(tanggal: '2026-11-01'));
    await repo.postingJurnal('2026-11-05');
    expect((await repo.laporanJurnal('2026-10-01', '2026-10-31'))!.laporan.labaPeriode, closeTo(oktober, 0.01));
    expect(db.store.jurnals.values.singleWhere((j) => j.kunci == 'KAS-M9').tanggal, '2026-11-01');
    await expectLater(repo.tutupBuku('2026-10-15', '2026-11-05'), throwsArgumentError); // tidak boleh mundur
  });

  test('assetsAreDepreciatedMonthly', () async {
    CashflowTransactionEntity aset(String id, double nominal, String ket) =>
        CashflowTransactionEntity(id: id, tanggal: '2026-01-10', nominal: nominal, kategori: 'Biaya Aset', tipe: 'KELUAR', keterangan: ket, metodePembayaran: 'Tunai');
    await repo.recordManualCashflow(aset('A1', 1200000, 'Mesin press'));
    await repo.recordManualCashflow(aset('A2', 600000, 'Screen sablon 2 pcs'));
    await repo.recordManualCashflow(aset('A3', 157000, 'Kalkir'));
    await repo.postingJurnal('2026-03-15');
    final s = saldoJurnal();
    expect(s[Akun.ASET_TETAP] ?? 0, closeTo(1800000, 0.01)); // kalkir di bawah batas -> biaya
    expect(s[Akun.BIAYA_OPERASIONAL] ?? 0, closeTo(157000, 0.01));
    // Jan + Feb: mesin 1,2 jt / 48 = 25 rb, screen 600 rb / 12 = 50 rb
    expect(s[Akun.PENYUSUTAN] ?? 0, closeTo(150000, 0.01));
    expect(s[Akun.AKUMULASI_PENYUSUTAN] ?? 0, closeTo(-150000, 0.01));
  });

  test('homeListsOrdersWaitingForDp', () async {
    db.store.customers['C2'] = const CustomerEntity(id: 'C2', namaCustomer: 'Toko B', alamat: '');
    await repo.createInvoiceAtomic(invoice('I2').copyWith(customerId: 'C2'), [item('I2', 1000)]);
    expect((await repo.perluTindakan('2026-10-02')).singleWhere((t) => t.judul == 'Pesanan menunggu DP').jumlah, 1);
    await repo.recordPayment('I2', 500000, '02/10/2026', 'Kas Tunai', null);
    expect((await repo.perluTindakan('2026-10-02')).where((t) => t.judul == 'Pesanan menunggu DP'), isEmpty);
  });

  test('restockSuggestionCountsOpenPurchaseOrders', () async {
    expect(qtyRestock(1500, 1000, 3000, 1000), 0);
    expect(qtyRestock(800, 1000, 3000, 1000), 3000); // 2.200 -> 3 dus
    expect(qtyRestock(500, 1000, 0, 500), 1500); // maks = 2x min
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(stockQty: 500, reorderPoint: 1000, stokMaks: 3000);
    final saran = (await repo.saranRestock()).singleWhere((s) => s.kodeBarang == 'CUP');
    expect(saran.qtySaran, 3000);
    await repo.buatPoDariSaran('CV Plastik', [saran]);
    expect((await repo.saranRestock()).where((s) => s.kodeBarang == 'CUP'), isEmpty); // PO berjalan dihitung
  });

  test('finishingTaskStoresQcResult', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    final taskId = db.taskInvoiceRefs.singleWhere((r) => r.invoiceId == 'I1').taskId;
    await repo.updateProductionTaskStatus(taskId, 'Selesai', hasilQc: 'QC lulus (4/4)');
    expect(db.store.productionTasks[taskId]!.catatan, endsWith('QC lulus (4/4)'));
  });

  test('designGalleryKeepsNewestCopyOfEachFile', () {
    final a = invoice('A').copyWith(desainPath: 'logo.png', createdAt: 1);
    final b = invoice('B').copyWith(desainPath: 'logo.png', createdAt: 2);
    final c = invoice('C').copyWith(desainPath: null, createdAt: 3);
    expect(galeriDesain([a, b, c], const [], const {}).map((d) => d.invoiceId), ['B']);
  });

  test('logoBiggerThanPrintAreaIsFlagged', () {
    expect(parseUkuranCm('6,5 x 4'), (6.5, 4.0));
    expect(parseUkuranCm('besar'), isNull);
    expect(cekAreaCetak('6x4', '8x6'), isNull);
    expect(cekAreaCetak('9x4', '8x6'), contains('lebih besar'));
    expect(cekAreaCetak('9x4', null), isNull); // area cup belum diisi
  });

  test('monthlyOrderProfitListSkipsCancelledOrders', () async {
    await repo.createInvoiceAtomic(invoice('I1').copyWith(tanggal: '2026-10-05'), [item('I1', 1000)]);
    await repo.createInvoiceAtomic(invoice('I2').copyWith(tanggal: '2026-10-06'), [item('I2', 500)]);
    await repo.cancelInvoice('I2');
    final daftar = await repo.labaPesananPeriode('2026-10-01', '2026-10-31');
    expect(daftar.map((d) => d.$1.id), ['I1']);
    expect(daftar.single.$2.laba, closeTo(900000, 0.01));
  });

  test('prospectBecomesCustomerAndShowsFollowUp', () async {
    await repo.simpanProspek(const ProspekEntity(id: 'P1', nama: 'Kopi Senja', wa: '0812', lokasi: 'Bekasi', followUp: '2026-10-01'));
    expect((await repo.perluTindakan('2026-10-02')).singleWhere((t) => t.judul == 'Follow-up prospek').jumlah, 1);
    final waktu = (await repo.perluTindakan('2026-10-02')).map((t) => t.waktu).toList();
    expect(waktu, [...waktu]..sort()); // pagi → siang → sore
    final custId = await repo.jadikanCustomer(db.store.prospeks.values.single);
    expect(db.store.customers[custId]!.namaCustomer, 'Kopi Senja');
    expect(db.store.prospeks.values.single.tahap, 'Deal');
    expect((await repo.perluTindakan('2026-10-02')).where((t) => t.judul == 'Follow-up prospek'), isEmpty);
  });

  test('oldMasterListImportsOnlyNewCustomers', () async {
    // Kotlin membaca .xlsx (Apache POI); di sini CSV dengan isi sama (bacaCustomer menerima keduanya).
    const csv = 'Judul laporan\nNomor Order,Customer,Lokasi\nIN/1,Empat Coffee,Cilegon\nIN/2,empat coffee,Cilegon\nIN/3,Toko A,\n';
    final daftar = ImporMasterList.bacaCustomer(Uint8List.fromList(csv.codeUnits));
    expect(daftar.map((c) => c.nama), ['Empat Coffee', 'Toko A']);
    expect(await repo.imporCustomerLama(daftar), 1); // Toko A sudah ada (C1)
    expect(db.store.customers.values.singleWhere((c) => c.namaCustomer == 'Empat Coffee').lokasi, 'Cilegon');
  });

  test('countSessionAdjustsOnlyChangedProducts', () async {
    expect(await repo.terapkanSesiOpname({'CUP': 4900, 'LID-BENING': 5000}, 'Sesi opname'), 1);
    expect(stock('CUP'), 4900);
    expect(stock('LID-BENING'), 5000);
  });

  test('bukuKasExportHasAccountantStatements', () async {
    // Kotlin: ExcelReportExporter.exportBukuKas. Flutter: modul Buku Kas & Laporan Keuangan (sheet & angka laba sama).
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    await repo.recordPayment('I1', 400000, '05/10/2026', 'Kas Tunai', null);
    await repo.postingJurnal('2026-10-06');
    final bytes = await LaporanExcel.buat(repo, ModulLaporan.bukuKas, '2026-10-01', '2026-10-31');
    final arsip = ZipDecoder().decodeBytes(bytes);
    final wb = utf8.decode(arsip.findFile('xl/workbook.xml')!.content as List<int>);
    for (final s in ['Jurnal Umum', 'Buku Besar', 'Neraca Saldo', 'Laba Rugi', 'Neraca']) {
      expect(wb, contains('name="$s"'));
    }
    final semua = arsip.files.where((f) => f.name.contains('sharedStrings') || f.name.startsWith('xl/worksheets/')).map((f) => utf8.decode(f.content as List<int>)).join();
    expect(semua, contains('LABA (RUGI) BERSIH'));
    expect(semua, contains('<v>900000.0</v>'));
  });

  test('kop Excel Master List memberi jarak logo dan judul', () async {
    final png = File('assets/images/logo_indopack_circle.png').readAsBytesSync();
    final bytes = await LaporanExcel.buat(
        repo, ModulLaporan.masterlist, '2026-10-01', '2026-10-31', logo: png);
    final zip = ZipDecoder().decodeBytes(bytes);
    XmlDocument xml(String nama) =>
        XmlDocument.parse(utf8.decode(zip.findFile(nama)!.content as List<int>));
    final styles = xml('xl/styles.xml').findAllElements('cellXfs').single.childElements.toList();
    for (var i = 1; i <= 7; i++) {
      final sheet = xml('xl/worksheets/sheet$i.xml');
      final row = sheet.findAllElements('row').first;
      final cells = row.findElements('c');
      final judul = cells.singleWhere((cell) => cell.getAttribute('r') == 'B1');
      expect(judul.findAllElements('t').single.innerText, contains('INDOPACK LESTARI'));
      final alignment = styles[int.parse(judul.getAttribute('s')!)].getElement('alignment');
      expect(alignment?.getAttribute('indent'), '1');
      expect(double.parse(row.getAttribute('ht')!), 46);
      final pertama = sheet.findAllElements('col').first;
      expect(double.parse(pertama.getAttribute('width')!) * 7, greaterThan(58));
      final gambar = xml('xl/drawings/drawing$i.xml');
      final ext = gambar.findAllElements('xdr:ext').first;
      const sisi = 34 * 9525;
      expect(ext.getAttribute('cx'), '$sisi');
      expect(ext.getAttribute('cy'), '$sisi');
    }
  });

  test('masterlist periode kosong tidak memiliki rumus total sirkular', () async {
    final bytes = await LaporanExcel.buat(
        repo, ModulLaporan.masterlist, '2026-10-01', '2026-10-31');
    final zip = ZipDecoder().decodeBytes(bytes);
    final xml = utf8.decode(zip.findFile('xl/worksheets/sheet2.xml')!.content as List<int>);
    final sheet = XmlDocument.parse(xml);
    for (final alamat in ['N3', 'X3', 'Y3', 'Z3', 'AC3', 'AD3', 'AE3', 'AF3']) {
      final total = sheet.findAllElements('c').singleWhere((c) => c.getAttribute('r') == alamat);
      expect(total.getElement('f')?.innerText, '0', reason: alamat);
    }
  });

  test('laporanExcelAllModulesMatchKotlinTemplate', () async {
    // Kotlin: ReportsViewModel.exportReport (8 modul). Nama sheet & header baris 2 sama dengan template Kotlin.
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    await repo.recordPayment('I1', 400000, '05/10/2026', 'Kas Tunai', null);
    await repo.postingJurnal('2026-10-06');
    final harap = {
      ModulLaporan.masterKatalog: (['Master Katalog Barang'], 'Rasio UOM (Dus:Pcs)'),
      ModulLaporan.rekapMutasi: (['Rekap Mutasi Stok'], 'Potensi Margin'),
      ModulLaporan.kartuStok: (['Kartu Stok'], 'Saldo Berjalan'),
      ModulLaporan.bukuKas: (['Laba Rugi', 'Neraca', 'Neraca Saldo', 'Jurnal Umum', 'Buku Besar', 'Cek Konsistensi', 'Persediaan FIFO', 'Rekap Tahunan', 'Oktober 2026'], 'Akun Lawan'),
      ModulLaporan.masterlist: (['Ringkasan Bisnis &amp; Piutang', 'Master List of Customer', 'Audit &amp; Kontrol Margin Kritis'], 'Pembayaran 1'),
      ModulLaporan.restockMasuk: (['Restock Barang Masuk'], 'Sumber Dana Kas'),
      ModulLaporan.stockOpname: (['Stock Opname'], 'Dampak Finansial (Rp)'),
      ModulLaporan.kinerjaOperator: (['Kinerja Operator'], 'Alasan Telat'),
    };
    final logo = File('assets/logo_ipl.png').readAsBytesSync();
    for (final e in harap.entries) {
      final bytes = await LaporanExcel.buat(repo, e.key, '2026-10-01', '2026-10-31', logo: logo);
      File('build/tampilan/excel_${e.key.name}.xlsx')..createSync(recursive: true)..writeAsBytesSync(bytes);
      final arsip = ZipDecoder().decodeBytes(bytes);
      // Semua bagian XML harus valid (Excel menolak file bila satu saja rusak).
      for (final f in arsip.files.where((f) => f.name.endsWith('.xml') || f.name.endsWith('.rels'))) {
        expect(() => XmlDocument.parse(utf8.decode(f.content as List<int>)), returnsNormally, reason: '${e.key} ${f.name}');
      }
      // Tabel bergaya file Indopack: logo di baris judul.
      expect(arsip.files.any((f) => f.name.startsWith('xl/media/')), isTrue, reason: '${e.key} logo');
      final wb = utf8.decode(arsip.findFile('xl/workbook.xml')!.content as List<int>);
      for (final s in e.value.$1) {
        expect(wb, contains('name="$s"'), reason: '${e.key} sheet $s');
      }
      final teks = arsip.files.where((f) => f.name.contains('sharedStrings') || f.name.startsWith('xl/worksheets/')).map((f) => utf8.decode(f.content as List<int>)).join();
      expect(teks, contains(e.value.$2), reason: '${e.key} header');
    }
  });

  test('activityLogTracksWhoChangedWhatOldToNew', () async {
    // Owner 2026-10-28: riwayat spesifik (Odoo chatter): siapa, kapan, nilai lama → baru, per dokumen.
    repo.pelaku = 'admin@indopack.id';
    await repo.saveProduct(db.store.products['CUP']!.copyWith(hargaBeli: 120, hargaJual: 950), isNew: false);
    final logProduk = repo.riwayatDokumen(['CUP']).first;
    expect(logProduk.pelaku, 'admin@indopack.id');
    expect(logProduk.perubahan, contains('Harga beli: Rp 100 → Rp 120'));

    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await repo.recordPayment('I1', 1000000, '05/10/2026', 'Kas Tunai', null);
    final riwayat = repo.riwayatDokumen(['I1']);
    expect(riwayat.any((l) => l.tipe == 'PAYMENT' && l.judul.contains('dicatat')), isTrue);
    expect(riwayat.any((l) => (l.perubahan ?? '').contains('Status:') && (l.perubahan ?? '').contains('→ Lunas')), isTrue);

    // Perubahan stok saja tidak dicatat (dicatat lewat mutasi stok); data dari cloud tidak dicatat.
    final n = db.activityLogs.length;
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(stockQty: 1);
    expect(db.activityLogs.length, n);
  });

  test('dashboardChartsComparePeriodsAndMatchBalanceSheet', () async {
    // Owner 2026-10-28: kartu dashboard bisa dibuka jadi grafik + filter, dibanding periode sebelumnya.
    final now = DateTime(2026, 11, 20);
    InvoiceEntity inv(String id, String tgl, double total) => invoice(id, total: total).copyWith(tanggal: tgl);
    await repo.createInvoiceAtomic(inv('A', '2026-11-18', 300000), [item('A', 300)]);
    await repo.createInvoiceAtomic(inv('B', '2026-11-10', 200000), [item('B', 200)]);
    await repo.createInvoiceAtomic(inv('C', '2026-11-05', 100000), [item('C', 100)]); // periode 7 hari sebelumnya
    for (final id in ['A', 'B', 'C']) {
      db.store.invoices[id] = db.store.invoices[id]!.copyWith(statusApproval: 'Disetujui');
    }
    final pj = hitungGrafik(repo, JenisGrafik.penjualan, PeriodeGrafik.hari7, sekarang: now);
    expect(pj.label.length, 7);
    expect(pj.total, 300000);
    expect(pj.totalSebelum, 200000);
    expect(pj.perubahan, closeTo(0.5, 1e-9));
    expect(hitungGrafik(repo, JenisGrafik.penjualan, PeriodeGrafik.bulan12, sekarang: now).label.length, 12);

    // Umur piutang: invoice A belum dibayar, umur 2 hari -> kelompok 0-30.
    final pt = hitungGrafik(repo, JenisGrafik.piutang, PeriodeGrafik.hari30, sekarang: now);
    expect(pt.nilai[0], 600000);
    expect(pt.rincian.first.$1, 'Toko A');

    // Nilai stok FIFO = Persediaan di Neraca.
    await repo.recordManualStockMovement(kodeBarang: 'CUP', qty: 1000, tipe: 'MASUK', referensi: 'PO-1');
    final ns = hitungGrafik(repo, JenisGrafik.nilaiStok, PeriodeGrafik.hari30, sekarang: now);
    expect(ns.total, closeTo((await repo.neraca()).persediaan, 0.01));
    expect(ns.total, greaterThan(0));
  });

  test('expenseCategoriesMapToAccountGroupsFromNovember', () async {
    // Owner 2026-10-28: kategori beban bisa diatur, tiap kategori masuk kelompok akun (Odoo: akun beban per jenis).
    await repo.simpanKategoriBeban({...repo.kategoriBeban, 'Sewa gudang': 'Umum & Administrasi'});
    expect(repo.kategoriBeban['Sewa gudang'], 'Umum & Administrasi');
    CashflowTransactionEntity kas(String id, String tgl, String kat) => CashflowTransactionEntity(
        id: id, tanggal: tgl, timestamp: 0, nominal: 100000, kategori: kat, tipe: 'KELUAR', metodePembayaran: 'Kas Tunai', keterangan: kat, createdAt: 0);
    await repo.recordManualCashflow(kas('K1', '2026-10-30', 'Listrik'));
    await repo.recordManualCashflow(kas('K2', '2026-11-02', 'Listrik'));
    await repo.recordManualCashflow(kas('K3', '2026-11-02', 'Sewa gudang'));
    await repo.recordManualCashflow(kas('K4', '2026-11-02', 'Kategori tak dikenal'));
    await repo.postingJurnal('2026-11-03');
    String akunDebit(String txId) {
      final j = db.store.jurnals.values.firstWhere((j) => j.kunci == 'KAS-$txId');
      return db.store.jurnalBaris.firstWhere((b) => b.jurnalId == j.id && b.debit > 0).akun;
    }

    expect(akunDebit('K1'), Akun.BIAYA_OPERASIONAL); // sebelum 1 Nov tetap 6300
    expect(akunDebit('K2'), Akun.BEBAN_PRODUKSI);
    expect(akunDebit('K3'), Akun.BEBAN_UMUM);
    expect(akunDebit('K4'), Akun.BIAYA_OPERASIONAL);
  });

  test('bankStatementImportBecomesBulkCashEntries', () async {
    // Owner 2026-10-28: impor mutasi = input kas massal; yang sudah tercatat tidak dobel; pelunasan disarankan.
    await repo.createInvoiceAtomic(invoice('I1', total: 750000), [item('I1', 1000)]);
    final n = await repo.imporMutasiBank(const [
      BarisMutasiBank(tanggal: '2026-11-03', nominal: 250000, masuk: false, keterangan: 'TRSF E-BANKING DB PLN 5512'),
      BarisMutasiBank(tanggal: '2026-11-03', nominal: 15000, masuk: false, keterangan: 'BIAYA ADM'),
      BarisMutasiBank(tanggal: '2026-11-04', nominal: 750000, masuk: true, keterangan: 'TRSF CR TOKO A'),
    ], rekening: 'BCA Utama');
    expect(n, 3);
    final m = db.bankMutations;
    expect(m.every((x) => x.rekening == 'BCA Utama'), isTrue);
    expect(IndopackRepository.kataKunciMutasi(m[0].keterangan), 'PLN');
    expect(repo.saranKategoriMutasi(m[0]), 'Listrik');
    expect(repo.saranKategoriMutasi(m[1]), 'Biaya bank');
    expect(repo.saranPelunasanMutasi(m[2])?.id, 'I1');

    final dicatat = await repo.catatMutasiKeKas([
      (mutasiId: m[0].id, kategori: 'Listrik', keterangan: 'Listrik gudang November'),
      (mutasiId: m[1].id, kategori: 'Biaya bank', keterangan: ''),
    ]);
    expect(dicatat, 2);
    expect(db.bankMutations.where((x) => x.isMatched).length, 2);
    final tx = db.store.cashflowTransactions.values.firstWhere((t) => t.referensiTransaksi == 'MUTASI-${m[0].id}');
    expect(tx.sumberDana, 'BCA Utama');
    expect(tx.keterangan, 'Listrik gudang November');
    // Catat ulang / impor ulang tidak membuat dobel.
    expect(await repo.catatMutasiKeKas([(mutasiId: m[0].id, kategori: 'Listrik', keterangan: '')]), 0);
    expect(await repo.imporMutasiBank(const [BarisMutasiBank(tanggal: '2026-11-03', nominal: 15000, masuk: false, keterangan: 'BIAYA ADM')], rekening: 'BCA Utama'), 0);
  });

  test('dua transaksi kembar yang sah di satu file tetap masuk dua; impor ulang tidak dobel', () async {
    const baris = [
      BarisMutasiBank(tanggal: '2026-11-05', nominal: 50000, masuk: true, keterangan: 'QRIS PEMBAYARAN'),
      BarisMutasiBank(tanggal: '2026-11-05', nominal: 50000, masuk: true, keterangan: 'QRIS PEMBAYARAN'),
    ];
    expect(await repo.imporMutasiBank(baris, rekening: 'BCA'), 2);
    expect(await repo.imporMutasiBank(baris, rekening: 'BCA'), 0);
    // File berikutnya ada 3 yang sama: hanya 1 yang baru.
    expect(await repo.imporMutasiBank([...baris, baris.first], rekening: 'BCA'), 1);
  });

  test('mutasi yang sudah dicatat dari HP lain dikenali, tidak dicatat dua kali', () async {
    // HP lain mengimpor & mencatat mutasi ini; di HP ini hanya kasnya yang masuk lewat sinkron.
    db.store.cashflowTransactions['CSH-MUT-LAIN'] = const CashflowTransactionEntity(id: 'CSH-MUT-LAIN', tanggal: '2026-11-03', nominal: 250000, kategori: 'Listrik', tipe: 'KELUAR',
        metodePembayaran: 'Transfer Bank', sumberDana: 'BCA', keterangan: 'Listrik', referensiTransaksi: 'MUTASI-BM-HPLAIN-0', statusApproval: 'Disetujui');
    await repo.imporMutasiBank(const [BarisMutasiBank(tanggal: '2026-11-03', nominal: 250000, masuk: false, keterangan: 'TRSF DB PLN')], rekening: 'BCA');
    expect(db.bankMutations.single.matchedTransactionId, 'CSH-MUT-LAIN');
  });

  test('polosOrderSkipsProductionAndShipsFromStock', () async {
    // Owner 2026-10-28: cup/tutup polos diambil dari stok, tidak masuk antrean sablon; SJ baru terbit saat dikirim.
    await repo.createInvoiceAtomic(invoice('P1'), [item('P1', 1000).copyWith(printSablon: 'Polos')]);
    expect(db.taskInvoiceRefs.where((r) => r.invoiceId == 'P1'), isEmpty);
    expect(repo.siapDikirim(db.store.invoices['P1']!), isTrue);
    expect(db.store.suratJalans.values.where((s) => s.invoiceId == 'P1'), isEmpty);
    final sj = await repo.kirimPesanan(invoiceId: 'P1', namaKurir: 'Dodi', fotoKurir: 'kurir.jpg', tanggal: '2026-10-02');
    expect(sj.invoiceId, 'P1');
    expect(stock('CUP'), 4000);
  });

  test('orderLineRecordsFifoBatchOriginForSupplierClaims', () async {
    // Odoo lot tracing: baris pesanan mencatat batch (PO, supplier) yang terpakai saat stok keluar.
    db.stockBatches.clear();
    await repo.restockManual(
      kodeBarang: 'CUP',
      qty: 2000,
      tanggal: '2026-10-01',
      catatan: 'Restock Masuk | Supplier: Sumber | Ref: PO-77',
      hargaSatuan: 300,
      supplierId: 'Sumber',
    );
    final b = db.stockBatches.lastWhere((b) => b.kodeBarang == 'CUP');
    expect(b.noPoPabrik, 'PO-77');
    expect(b.supplierId, 'Sumber');
    await repo.createInvoiceAtomic(invoice('B1'), [item('B1', 1000)]);
    await kirim('B1');
    final asal = db.store.invoiceItems.values.firstWhere((i) => i.invoiceId == 'B1').asalBatch ?? '';
    expect(asal, contains('Sumber'));
    expect(asal, contains('× 1000'));
    // Arah sebaliknya: batch → pesanan yang memakainya.
    final pakai = repo.pemakaianBatch(b);
    expect(pakai.single.$1.id, 'B1');
    expect(pakai.single.$2, 1000);
  });

  test('ppnOffByDefaultAndSplitsOutputInputTaxWhenPkp', () async {
    // Owner 2026-10-28: PPN disiapkan, mati sampai PKP.
    expect(const CompanyProfileEntity().pkp, isFalse);
    final inv = invoice('T1').copyWith(
        subtotal: 1000000, totalAkhir: 1110000, remainingAmount: 1110000, ppnPersen: 11, statusApproval: 'Disetujui', tanggalKirim: '2026-10-05');
    expect(inv.ppnNominal, 110000);
    expect(inv.dpp, 1000000);
    List<(String, double, double)> baris(RencanaJurnal j) => [for (final b in j.baris) (b.akun, b.debit, b.kredit)];
    expect(baris(jurnalInvoice(inv, const [], hargaBeli: (_) => 0).first),
        [(Akun.PIUTANG_USAHA, 1110000.0, 0.0), (Akun.PENJUALAN, 0.0, 1000000.0), (Akun.PPN_KELUARAN, 0.0, 110000.0)]);
    // Tanpa PPN jurnal tetap dua baris (jurnal lama tidak dibalik).
    expect(jurnalInvoice(inv.copyWith(ppnPersen: 0), const [], hargaBeli: (_) => 0).first.baris.length, 2);
    const hp = HutangPiutangEntity(id: 'HTG-PO-1', tipe: 'HUTANG', pihak: 'S', nominal: 555000, tanggal: '2026-10-03', poId: 'PO1', ppn: 55000);
    expect(baris(jurnalHutangPiutang(hp)!),
        [(Akun.PEMBELIAN_BELUM_DITAGIH, 500000.0, 0.0), (Akun.PPN_MASUKAN, 55000.0, 0.0), (Akun.UTANG_USAHA, 0.0, 555000.0)]);
    db.store.invoices['T1'] = inv;
    db.store.hutangPiutangs[hp.id] = hp;
    final r = repo.rekapPpn('2026-10');
    expect(r.keluaran, 110000);
    expect(r.masukan, 55000);
    expect(repo.ppnTerutang(), 55000);
    // Harga termasuk PPN: margin dihitung dari DPP.
    expect(inv.copyWith(ppnTermasuk: true).faktorDpp, closeTo(100 / 111, 1e-9));
  });

  test('fifoBatchesSyncAsDeltasAndReconcileWithStock', () async {
    db.stockBatches.clear();
    await repo.restockManual(kodeBarang: 'CUP', qty: 2000, tanggal: '2026-10-01', hargaSatuan: 300);
    expect(db.stockBatches.single.tersisaTersinkron, 2000); // batch baru terkirim utuh
    await repo.ambilStokFifo('CUP', 500);
    expect(db.stockBatches.single.tersisaTersinkron, 1500); // pemakaian terkirim sebagai selisih
    // HP lain memakai 100: cloud 1400, HP ini tidak punya pemakaian tertunda.
    expect(gabungStok(remote: 1400, lokal: 1500, lokalTersinkron: 1500), 1400);
    final stok = db.store.products['CUP']!.stockQty;
    expect(await repo.selaraskanBatch('CUP'), 1);
    expect(db.stockBatches.where((b) => b.kodeBarang == 'CUP').fold(0, (s, b) => s + b.qtyTersisa), stok);
    expect(await repo.selaraskanBatch('CUP'), 0);
  });

  test('recurringExpensesBudgetAndStockValueAtDate', () async {
    // Odoo: recurring entries, budget, inventory valuation at date.
    const sewa = BebanRutin('Sewa gudang', 'Sewa', 3000000, 5);
    await repo.simpanBebanRutin([sewa, const BebanRutin('Gaji', 'Gaji', 6000000, 31)]);
    expect(repo.bebanRutin.length, 2);
    // Tgl 10 Okt: sewa (tgl 5) jatuh tempo, gaji (tgl 31) belum.
    expect(repo.bebanRutinBelumDicatat('2026-10-10').map((b) => b.nama), ['Sewa gudang']);
    await repo.catatBebanRutin(sewa, tanggal: '2026-10-10');
    expect(repo.bebanRutinBelumDicatat('2026-10-10'), isEmpty);
    // Februari: tanggal 31 jatuh ke akhir bulan.
    expect(repo.bebanRutinBelumDicatat('2027-02-28').length, 2);

    await repo.simpanAnggaran({Akun.BEBAN_UMUM: 2000000, Akun.BEBAN_LAIN: 0});
    expect(repo.anggaranBeban, {Akun.BEBAN_UMUM: 2000000.0});

    final awal = repo.stokPadaTanggal('2000-01-01');
    expect(awal.barang, isEmpty);
    final kini = repo.stokPadaTanggal('2099-12-31');
    final cup = kini.barang.where((x) => x.p.kodeBarang == 'CUP').firstOrNull;
    if (cup != null) expect(cup.qty, db.store.products['CUP']!.stockQty);
  });

  test('payrollPieceRateDailyFixedWithAdvanceDeduction', () async {
    // Borongan: pcs dari tugas produksi Selesai atas nama operator.
    await repo.createInvoiceAtomic(invoice('G1'), [item('G1', 1000)]);
    final tid = db.taskInvoiceRefs.firstWhere((r) => r.invoiceId == 'G1').taskId;
    db.store.productionTasks[tid] =
        db.store.productionTasks[tid]!.copyWith(status: 'Selesai', operator: 'Dodi', selesaiTimestamp: DateTime(2026, 10, 5).millisecondsSinceEpoch);
    const dodi = KaryawanEntity(id: 'K1', nama: 'Dodi', skema: 'BORONGAN', tarifPcs: 40);
    await repo.simpanKaryawan(dodi);
    await repo.beriKasbon(dodi, 15000, tanggal: '2026-10-03');
    expect(repo.sisaKasbon(dodi), 15000);
    final r = repo.hitungGaji(dodi, DateTime(2026, 10, 1), DateTime(2026, 10, 31), label: 'Okt 2026', bonus: 5000);
    expect(r.pokok, 40000);
    expect(r.bruto, 45000);
    expect(r.kasbon, 15000);
    expect(r.dibayar, 30000);
    await repo.bayarGaji(r, tanggal: '2026-10-31');
    expect(repo.keteranganGaji(r), contains('diterima'));
    expect(repo.sisaKasbon(dodi), 0);
    await expectLater(repo.bayarGaji(r), throwsA(isA<StateError>()));
    // Kas bersih keluar = kasbon 15.000 + gaji diterima 30.000.
    final kas = db.store.cashflowTransactions.values.where((t) => t.keterangan.contains('Dodi') || t.referensiTransaksi == r.ref);
    expect(kas.fold(0.0, (s, t) => s + (t.tipe == 'MASUK' ? t.nominal : -t.nominal)), -45000);
    // Kasbon tidak dijurnal dua kali.
    expect(jurnalHutangPiutang(repo.kasbonTerbuka(dodi).firstOrNull ?? db.store.hutangPiutangs.values.firstWhere((h) => h.id.startsWith('PTG-KASBON-'))), isNull);

    // Harian: Okt 2026 punya 22 hari kerja Senin–Jumat.
    const harian = KaryawanEntity(id: 'K2', nama: 'Sari', skema: 'HARIAN', upahHarian: 100000);
    expect(repo.hitungGaji(harian, DateTime(2026, 10, 1), DateTime(2026, 10, 31)).pokok, 2200000);
    const tetap = KaryawanEntity(id: 'K3', nama: 'Andi', gajiPokok: 3000000, tunjangan: 200000, tarifLembur: 20000);
    expect(repo.hitungGaji(tetap, DateTime(2026, 10, 1), DateTime(2026, 10, 31), jamLembur: 5).bruto, 3300000);
  });

  test('threeWayMatchComparesOrderedReceivedBilled', () async {
    const po = PurchaseOrderEntity(id: 'PO1', nomorPO: 'PO/2026/10/001', supplierId: 'Sumber', tanggalPesan: '2026-10-01');
    db.store.purchaseOrders[po.id] = po;
    db.store.purchaseOrderItems['POI1'] = const PurchaseOrderItemEntity(id: 'POI1', poId: 'PO1', kodeBarang: 'CUP', namaBarang: 'Cup', qty: 2000, hargaSatuan: 300);
    await repo.restockManual(
        kodeBarang: 'CUP', qty: 1900, tanggal: '2026-10-02', catatan: 'Restock Masuk | Ref: PO/2026/10/001 | Reject QC 100 (penyok)', hargaSatuan: 300);
    // Nomor PO lain yang diawali sama tidak ikut terhitung.
    await repo.restockManual(kodeBarang: 'CUP', qty: 50, tanggal: '2026-10-02', catatan: 'Restock Masuk | Ref: PO/2026/10/0012', hargaSatuan: 300);
    final c = repo.cocokPo(po).single;
    expect((c.item.qty, c.diterima, c.reject), (2000, 1900, 100));
  });

  test('stockMovementsTaskLinksAndSpecialPricesTravelBetweenPhones', () async {
    IndopackRepository.kodePerangkat = 'AA';
    addTearDown(() => IndopackRepository.kodePerangkat = 'XX');
    await repo.restockManual(kodeBarang: 'CUP', qty: 10, tanggal: '2026-10-01', hargaSatuan: 300);
    await repo.unggahMutasiTertunda();
    final m = db.stockMovements.last;
    expect(m.uid, startsWith('AA-${m.id}-'));
    // Mutasi milik HP ini tetap memakai kunci jurnal lama (tidak memicu posting ulang).
    expect(jurnalMutasiStok(m, null, 'AA')?.kunci, 'STK-${m.id}');
    final n = db.stockMovements.length;
    final data = m.toJson()..remove('id');
    repo.terimaMutasi('BB-7-123', {...data, 'uid': 'BB-7-123'});
    repo.terimaMutasi('BB-7-123', {...data, 'uid': 'BB-7-123'});
    repo.terimaMutasi(m.uid!, {...data, 'uid': m.uid}); // gema dari HP ini sendiri
    expect(db.stockMovements.length, n + 1);
    expect(jurnalMutasiStok(db.stockMovements.last, null, 'AA')?.kunci, 'STK-BB-7-123');

    repo.terimaTautanTugas('T9__I9', {'taskId': 'T9', 'invoiceId': 'I9', 'qtyDefisit': 100});
    repo.terimaTautanTugas('T9__I9', {'taskId': 'T9', 'invoiceId': 'I9', 'qtyDefisit': 100});
    expect(db.taskInvoiceRefs.where((r) => r.taskId == 'T9').length, 1);
    repo.terimaHargaKhusus('SP-C1-CUP', {'customerId': 'C1', 'kodeBarang': 'CUP', 'hargaKhusus': 900});
    expect(db.specialPrices['SP-C1-CUP']!.hargaKhusus, 900);
  });

  test('supplierComparisonUsesEffectivePriceWithReceivingReject', () async {
    // Murah Rp 400 tapi reject QC 5 % → efektif Rp 421; Bagus Rp 410 tanpa reject → terbaik.
    for (final (id, sup, harga) in [('PA', 'Murah', 400.0), ('PB', 'Bagus', 410.0)]) {
      db.store.purchaseOrders[id] = PurchaseOrderEntity(id: id, nomorPO: 'PO/$id', supplierId: sup, tanggalPesan: '2026-10-01');
      db.store.purchaseOrderItems['I$id'] = PurchaseOrderItemEntity(id: 'I$id', poId: id, kodeBarang: 'CUP', namaBarang: 'Cup', qty: 2000, hargaSatuan: harga);
    }
    await repo.restockManual(kodeBarang: 'CUP', qty: 1900, tanggal: '2026-10-02', catatan: 'Restock Masuk | Ref: PO/PA | Reject QC 100', hargaSatuan: 400, supplierId: 'Murah');
    await repo.restockManual(kodeBarang: 'CUP', qty: 2000, tanggal: '2026-10-02', catatan: 'Restock Masuk | Ref: PO/PB', hargaSatuan: 410, supplierId: 'Bagus');
    final list = await repo.bandingHargaSupplier('CUP');
    final murah = list.firstWhere((h) => h.supplier == 'Murah');
    expect(murah.rejectPersen, closeTo(5, 0.01));
    expect(murah.hargaEfektif, closeTo(421.05, 0.01));
    expect(list.first.supplier, 'Bagus');
  });

  test('supplierQuotesJoinPriceComparisonAndPoDefaults', () async {
    // Odoo vendor pricelist: penawaran berlaku ikut perbandingan walau belum pernah PO.
    await repo.simpanPenawaran(const PenawaranSupplierEntity(
        id: 'Q1', supplier: 'Baru', kodeBarang: 'CUP', harga: 380, minQty: 5000, berlakuSampai: '2099-12-31', tanggal: '2026-10-30'));
    await repo.simpanPenawaran(const PenawaranSupplierEntity(
        id: 'Q2', supplier: 'Lama', kodeBarang: 'CUP', harga: 300, berlakuSampai: '2020-01-01', tanggal: '2019-12-01'));
    final list = await repo.bandingHargaSupplier('CUP');
    expect(list.first.supplier, 'Baru');
    expect(list.first.penawaranSampai, '2099-12-31');
    expect(list.any((h) => h.supplier == 'Lama'), isFalse, reason: 'penawaran kedaluwarsa tidak dipakai');
    expect(repo.penawaranBerlaku('Baru', 'CUP', qty: 6000)?.harga, 380);
    expect(repo.penawaranBerlaku('Baru', 'CUP', qty: 1000), isNull, reason: 'di bawah minimal qty');
    await repo.hapusPenawaran('Q1');
    expect(repo.penawaranBerlaku('Baru', 'CUP', qty: 6000), isNull);
  });

  test('priceAdjustmentsListCustomersBelowTargetAfterHppRises', () async {
    // Harga khusus Toko A Rp 120 untuk cup dengan HPP Rp 100: margin 16,7 % di bawah target.
    await repo.saveCustomerSpecialPrice('C1', 'CUP', 120);
    final r = await repo.rincianHpp('C1', 'CUP');
    final l = await repo.penyesuaianHarga();
    final p = l.singleWhere((x) => x.customerId == 'C1' && x.kodeBarang == 'CUP');
    expect(p.hpp, r.total);
    expect(p.hargaSaran, r.hargaSaran);
    expect(p.marginPersen, lessThan(p.target));
    await repo.pakaiHargaSaran(p);
    expect(await repo.getCustomerPriceForProduct('C1', 'CUP'), r.hargaSaran);
    expect((await repo.penyesuaianHarga()).where((x) => x.customerId == 'C1' && x.kodeBarang == 'CUP'), isEmpty);
  });

  test('supplierScoreCountsOnTimeReceiptsAndReceivingReject', () async {
    const sup = SupplierEntity(id: 'S9', nama: 'Plastik Jaya', alamat: '');
    db.store.suppliers[sup.id] = sup;
    db.store.purchaseOrders['P1'] = const PurchaseOrderEntity(
        id: 'P1', nomorPO: 'PO/1', supplierId: 'S9', tanggalPesan: '2026-10-01', estimasiTerima: '2026-10-05', status: 'Diterima', diterimaTanggal: '2026-10-04');
    db.store.purchaseOrders['P2'] = const PurchaseOrderEntity(
        id: 'P2', nomorPO: 'PO/2', supplierId: 'S9', tanggalPesan: '2026-10-10', estimasiTerima: '2026-10-12', status: 'Diterima', diterimaTanggal: '2026-10-15');
    await repo.restockManual(kodeBarang: 'CUP', qty: 950, tanggal: '2026-10-04', catatan: 'Ref: PO/1 | Reject QC 50', hargaSatuan: 100, supplierId: 'Plastik Jaya');
    final k = repo.skorSupplier(sup);
    expect(k.poDiterima, 2);
    expect(k.tepatWaktuPersen, 50);
    expect(k.rejectPersen, closeTo(5, 0.01));
    expect(k.ringkas, contains('50% tepat waktu'));
  });

  test('productDataCompletenessListsMissingFields', () async {
    db.store.products['BARU'] = const ProductEntity(kodeBarang: 'BARU', namaBarang: 'Cup baru', kategori: 'BODY', hargaBeli: 0);
    final m = repo.kelengkapanBarang();
    expect(m['Harga beli']!.map((p) => p.kodeBarang), contains('BARU'));
    expect(m['Area cetak']!.map((p) => p.kodeBarang), contains('BARU'));
    expect(m['MOQ']!.map((p) => p.kodeBarang), contains('BARU'));
    db.store.products['BARU'] = const ProductEntity(
        kodeBarang: 'BARU', namaBarang: 'Cup baru', kategori: 'BODY', hargaBeli: 300, hargaJual: 500, moq: 1000, stokMaks: 20000, uomDusToPcs: 1000, areaCetak: '7x6', gramasi: '9', dusPanjang: 60, dusLebar: 40, dusTinggi: 45, dusBerat: 8, diameterAtas: 93, tinggiCup: 155);
    expect(repo.kelengkapanBarang().values.expand((l) => l).map((p) => p.kodeBarang), isNot(contains('BARU')));
  });

  test('queueOrdersByLeastSlackAndColoursDoubleDuration', () async {
    // Owner 2026-10-30: tugas besar deadline lusa harus mulai sebelum tugas kecil deadline besok bila waktunya lebih mepet.
    ProductionTaskEntity t(String id, int qty, String deadline) =>
        ProductionTaskEntity(id: id, nomorTask: id, kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qtyTarget: qty, deadlineTanggal: deadline, logoBaru: false);
    final a = repo.aturanJadwal(db.store.companyProfile);
    final rabu = DateTime(2026, 10, 21, 9);
    final kecil = t('KECIL', 1000, '2026-10-22'), besar = t('BESAR', 12000, '2026-10-23');
    expect(repo.urutkanAntrean([kecil, besar], a, rabu).map((x) => x.id), ['BESAR', 'KECIL']);
    expect(repo.urutkanAntrean([kecil, besar]).map((x) => x.id), ['KECIL', 'BESAR'], reason: 'tanpa aturan: deadline saja');

    // 2 warna = 2 kali cetak.
    final it = item('W1', 1000).copyWith(warnaSablon: 'Hitam', warnaSablon2: 'Merah');
    db.store.invoiceItems[it.id] = it;
    db.taskInvoiceRefs.add(ProductionTaskInvoiceCrossRef(taskId: 'KECIL', invoiceId: 'W1', qtyDefisit: 0));
    expect(repo.jumlahWarnaTugas(kecil), 2);
    expect(repo.jamTask(kecil, a), closeTo(1 + 2000 / a.pcsPerJamCup, 1e-9));
  });

  test('actualPrintSpeedFromStartFinishTimes', () async {
    final a = repo.aturanJadwal(db.store.companyProfile);
    final mulai = DateTime(2026, 10, 21, 9).millisecondsSinceEpoch, selesai = DateTime(2026, 10, 21, 12).millisecondsSinceEpoch;
    db.store.productionTasks['A1'] = ProductionTaskEntity(id: 'A1', nomorTask: 'A1', kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qtyTarget: 1600, qtyJadi: 1600, deadlineTanggal: '2026-10-22',
        status: 'Selesai', logoBaru: false, mulaiTimestamp: mulai, selesaiTimestamp: selesai);
    // 3 jam kerja - 1 jam screen = 2 jam untuk 1.600 cup = 800 / jam.
    final k = repo.kecepatanAktual(a);
    expect((k.cup, k.nCup, k.bowl), (800, 1, null));
  });

  test('stockIsAllocatedToTasksInQueueOrder', () async {
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(stockQty: 5000);
    ProductionTaskEntity t(String id, int qty) =>
        ProductionTaskEntity(id: id, nomorTask: id, kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qtyTarget: qty, deadlineTanggal: '2026-10-30', logoBaru: false);
    // 5.000 cup: tugas pertama 3.000 kebagian, kedua 3.000 kurang 1.000, ketiga 500 kurang semua.
    expect(repo.kekuranganStokTugas([t('A', 3000), t('B', 3000), t('C', 500)]), {'B': 1000, 'C': 500});
  });

  test('nationalHolidaysFromIcsBecomeDaysOff', () async {
    const ics = 'BEGIN:VEVENT\r\nDTSTART;VALUE=DATE:20261225\r\nDESCRIPTION:Hari libur nasional\r\nSUMMARY:Hari Raya Natal\r\nEND:VEVENT\r\n'
        'BEGIN:VEVENT\r\nDTSTART;VALUE=DATE:20260219\r\nDESCRIPTION:Perayaan\r\nSUMMARY:1 Ramadan\r\nEND:VEVENT\r\n';
    final libur = JadwalProduksi.bacaLiburIcs(ics);
    expect(libur.length, 1);
    expect(libur.single.$1, LocalDate.parse('2026-12-25'));
    expect(libur.single.$2, 'Hari Raya Natal');
    await repo.aturJamKerjaTanggal(LocalDate.parse('2026-12-24'), 10); // lembur yang sudah diatur tidak ditimpa
    expect(await repo.terapkanLiburNasional([...libur, (LocalDate.parse('2026-12-24'), 'Cuti bersama')]), 1);
    expect(repo.aturanJadwal(db.store.companyProfile).jamKhusus[LocalDate.parse('2026-12-25')], 0);
    expect(repo.aturanJadwal(db.store.companyProfile).jamKhusus[LocalDate.parse('2026-12-24')], 10);
  });

  test('customerStockTaskBecomesThatCustomersLeftoverPrints', () async {
    final c = db.store.customers.values.first;
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(stockQty: 5000);
    await repo.simpanTugasManual(ProductionTaskEntity(
        id: 'SC1', nomorTask: 'SC1', kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qtyTarget: 1000, deadlineTanggal: '2026-10-30',
        logoBaru: false, sumber: 'STOK_CUSTOMER', customerId: c.id));
    await repo.updateProductionTaskStatus('SC1', 'Selesai');
    final sisa = await repo.sisaSablonCustomer(c.id);
    expect(sisa.single.qty, 1000);
    expect(db.store.products['CUP']!.stockQty, 4000, reason: 'cup polos berubah jadi sablon milik customer');
  });

  test('manualTaskAddedToRunningOrder', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await repo.simpanTugasManual(const ProductionTaskEntity(
        id: 'TAMBAH', nomorTask: 'TAMBAH', kodeBarang: 'CUP', namaBarang: 'Tutup tambahan', qtyTarget: 500, deadlineTanggal: '2026-10-30', sumber: 'PESANAN'), invoiceId: 'I1');
    expect(db.taskInvoiceRefs.any((r) => r.taskId == 'TAMBAH' && r.invoiceId == 'I1'), isTrue);
  });

  test('plainItemsWaitForStockInOrderSequence', () async {
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(stockQty: 1500);
    InvoiceItemEntity polos(String inv, int qty) => item(inv, qty).copyWith(printSablon: 'Polos');
    await repo.createInvoiceAtomic(invoice('P1').copyWith(createdAt: 1), [polos('P1', 1000)]);
    await repo.createInvoiceAtomic(invoice('P2').copyWith(createdAt: 2), [polos('P2', 1000)]);
    db.store.invoices['P1'] = db.store.invoices['P1']!.copyWith(statusApproval: 'Disetujui');
    db.store.invoices['P2'] = db.store.invoices['P2']!.copyWith(statusApproval: 'Disetujui');
    // Stok 1.500: pesanan pertama kebagian, kedua kurang 500 dan belum siap kirim.
    expect(repo.kurangStokPolos(db.store.invoices['P1']!), isEmpty);
    expect(repo.kurangStokPolos(db.store.invoices['P2']!), {'CUP': 500});
    expect(repo.siapDikirim(db.store.invoices['P2']!), isFalse);
  });

  test('itemAddedToRunningOrderUpdatesTotalsAndCreatesTask', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    final sebelum = db.store.invoices['I1']!;
    await repo.tambahBarangPesanan('I1', item('I1', 500).copyWith(printSablon: 'Sablon 1 sisi', warnaSablon: 'Hitam'));
    final sesudah = db.store.invoices['I1']!;
    expect(sesudah.totalAkhir - sebelum.totalAkhir, 500000);
    expect(sesudah.remainingAmount - sebelum.remainingAmount, 500000);
    expect(db.store.invoiceItems.values.where((i) => i.invoiceId == 'I1').length, 2);
    final tugas = db.taskInvoiceRefs.where((r) => r.invoiceId == 'I1').map((r) => db.store.productionTasks[r.taskId]).whereType<ProductionTaskEntity>();
    expect(tugas.any((t) => t.qtyTarget == 500 && t.sumber == 'PESANAN'), isTrue);
  });

  test('lb1.tambah_barang: invoice disetujui tanpa bayar tambah barang belum ada tugas catat DP buat tugas semua baris', () async {
    db.store.products['CUP2'] = const ProductEntity(kodeBarang: 'CUP2', namaBarang: 'Cup 2', stockQty: 5000, hargaBeli: 100, moq: 500);
    db.store.customers['C_NORMAL'] = const CustomerEntity(id: 'C_NORMAL', namaCustomer: 'Toko Normal', alamat: '', bolehTanpaDp: false);
    final inv = invoice('INV-LB1').copyWith(customerId: 'C_NORMAL', statusApproval: 'Disetujui');
    final it1 = item('INV-LB1', 1000).copyWith(id: 'IT1', printSablon: 'Sablon 1 sisi', warnaSablon: 'Hitam');
    await repo.createInvoiceAtomic(inv, [it1]);

    // Belum bayar DP dan customer tidak bebas DP: belum ada tugas produksi
    expect(db.taskInvoiceRefs.where((r) => r.invoiceId == 'INV-LB1'), isEmpty);

    // Tambah barang kedua
    final it2 = item('INV-LB1', 500, kode: 'CUP2').copyWith(id: 'IT2', printSablon: 'Sablon 1 sisi', warnaSablon: 'Merah');
    await repo.tambahBarangPesanan('INV-LB1', it2);

    // Karena pesanan belum punya tugas, tambahBarangPesanan tidak boleh langsung membuat tugas
    expect(db.taskInvoiceRefs.where((r) => r.invoiceId == 'INV-LB1'), isEmpty,
        reason: 'Sebelum DP, belum boleh ada tugas produksi untuk pesanan');

    // Sekarang customer membayar DP
    await repo.recordInvoicePaymentWithProof(invoiceId: 'INV-LB1', jumlah: 300000, metode: 'Kas Tunai', tanggal: '2026-11-11');

    // Setelah DP dicatat, _mulaiProduksiJikaSiap harus membuat tugas untuk SEMUA baris (IT1 dan IT2)
    final taskRefs = db.taskInvoiceRefs.where((r) => r.invoiceId == 'INV-LB1').toList();
    expect(taskRefs.length, 2, reason: 'Harus ada tugas untuk kedua baris barang');
    final tasks = taskRefs.map((r) => db.store.productionTasks[r.taskId]).whereType<ProductionTaskEntity>().toList();
    expect(tasks.any((t) => t.qtyTarget == 1000), isTrue, reason: 'Baris asli (1000 pcs) harus dibuatkan tugas');
    expect(tasks.any((t) => t.qtyTarget == 500), isTrue, reason: 'Baris tambahan (500 pcs) harus dibuatkan tugas');
  });

  test('partialShipmentsShareOneInvoiceAndPostJournalsPerShipment', () async {
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(stockQty: 50000);
    await repo.createInvoiceAtomic(invoice('B1').copyWith(subtotal: 5000000, totalAkhir: 5000000), [item('B1', 5000).copyWith(printSablon: 'Sablon 1 sisi')]);
    db.store.invoices['B1'] = db.store.invoices['B1']!.copyWith(statusApproval: 'Disetujui');
    final it = itemsOf('B1').single;
    // Pakai tugas yang dibuat otomatis untuk pesanan ini (customer tes boleh tanpa DP), atau buat bila belum ada.
    final ada = db.taskInvoiceRefs.where((r) => r.invoiceId == 'B1').map((r) => r.taskId).toList();
    final tb = ada.isNotEmpty ? ada.first : 'TB';
    db.store.productionTasks[tb] = (db.store.productionTasks[tb] ??
            const ProductionTaskEntity(id: 'TB', nomorTask: 'TB', kodeBarang: 'CUP', namaBarang: 'Cup', qtyTarget: 5000, deadlineTanggal: '2026-10-30'))
        .copyWith(qtyJadi: 1700, status: 'Proses');
    if (ada.isEmpty) db.taskInvoiceRefs.add(ProductionTaskInvoiceCrossRef(taskId: 'TB', invoiceId: 'B1', qtyDefisit: 5000));
    // 1.700 sudah dicetak: boleh dikirim 1.700, tidak lebih.
    expect(repo.qtySiapKirim(db.store.invoices['B1']!), {it.id: 1700});
    await expectLater(repo.kirimSebagian(invoiceId: 'B1', qty: {it.id: 2000}, namaKurir: 'K', fotoKurir: 'f'), throwsStateError);
    await repo.kirimSebagian(invoiceId: 'B1', qty: {it.id: 1700}, namaKurir: 'K', fotoKurir: 'f', tanggal: '2026-10-10');
    expect(db.store.invoices['B1']!.tanggalKirim, isNull, reason: 'masih ada sisa');
    expect(db.store.products['CUP']!.stockQty, 48300);
    // Produksi selesai: kirim sisanya lewat tombol Kirim biasa → kiriman terakhir.
    db.store.productionTasks[tb] = db.store.productionTasks[tb]!.copyWith(status: 'Selesai', qtyJadi: 5000);
    await repo.kirimPesanan(invoiceId: 'B1', namaKurir: 'K', fotoKurir: 'f', tanggal: '2026-11-02');
    expect(db.store.invoices['B1']!.tanggalKirim, '2026-11-02');
    expect(db.store.products['CUP']!.stockQty, 45000);
    final kiriman = repo.kirimanSebagian('B1');
    expect(kiriman.map((s) => s.rincian![it.id]), [1700, 3300]);
    expect(kiriman.fold<double>(0, (a, s) => a + s.nilaiKirim!), db.store.invoices['B1']!.totalAkhir);
    // Jurnal per kiriman, masing-masing di tanggal kirimnya (Oktober & November).
    final j = jurnalInvoice(db.store.invoices['B1']!, itemsOf('B1'), hargaBeli: (_) => 0, kiriman: kiriman);
    expect(j.where((x) => x.kunci.startsWith('INV-B1-')).map((x) => x.tanggal), ['2026-10-10', '2026-11-02']);
  });

  test('closingRemainderAfterPartialShipment', () async {
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(stockQty: 50000);
    await repo.createInvoiceAtomic(invoice('C9').copyWith(subtotal: 5000000, totalAkhir: 5000000), [item('C9', 5000).copyWith(printSablon: 'Sablon 1 sisi')]);
    db.store.invoices['C9'] = db.store.invoices['C9']!.copyWith(statusApproval: 'Disetujui');
    final it = itemsOf('C9').single;
    final ada = db.taskInvoiceRefs.where((r) => r.invoiceId == 'C9').map((r) => r.taskId).toList();
    final tb = ada.isNotEmpty ? ada.first : 'TC';
    db.store.productionTasks[tb] = (db.store.productionTasks[tb] ??
            const ProductionTaskEntity(id: 'TC', nomorTask: 'TC', kodeBarang: 'CUP', namaBarang: 'Cup', qtyTarget: 5000, deadlineTanggal: '2026-10-30'))
        .copyWith(qtyJadi: 2000, status: 'Proses');
    if (ada.isEmpty) db.taskInvoiceRefs.add(ProductionTaskInvoiceCrossRef(taskId: 'TC', invoiceId: 'C9', qtyDefisit: 5000));
    await repo.kirimSebagian(invoiceId: 'C9', qty: {it.id: 1700}, namaKurir: 'K', fotoKurir: 'f', tanggal: '2026-10-10');
    await repo.tutupSisaPesanan('C9');
    final inv = db.store.invoices['C9']!;
    expect((inv.totalAkhir, inv.tanggalKirim), (1700000.0, '2026-10-10'));
    expect(itemsOf('C9').single.qty, 1700);
    // 2.000 dicetak, 1.700 dikirim: 300 jadi sisa sablon customer.
    expect((await repo.sisaSablonCustomer(inv.customerId)).fold(0, (a, s) => a + s.qty), 300);
  });

  test('inHouseOperatorIsPaidByPayrollNotPartnerHutang', () async {
    db.store.karyawans['K1'] = const KaryawanEntity(id: 'K1', nama: 'Iqbal', skema: 'BORONGAN', tarifPcs: 50, email: 'iqbal@gmail.com');
    expect(repo.operatorKaryawan('iqbal'), isTrue);
    expect(repo.operatorKaryawan('Mitra Luar'), isFalse);
    expect(repo.karyawanUntukEmail(' Iqbal@gmail.com ')?.nama, 'Iqbal');
    // Borongan dibayar dari pcs lolos QC: jadi + lebih, reject tidak dihitung.
    final t = DateTime(2026, 10, 21, 12).millisecondsSinceEpoch;
    db.store.productionTasks['B1'] = ProductionTaskEntity(id: 'B1', nomorTask: 'B1', kodeBarang: 'CUP', namaBarang: 'Cup', qtyTarget: 1000, qtyLebih: 20,
        qtyReject: 30, deadlineTanggal: '2026-10-21', status: 'Selesai', operator: 'Iqbal', selesaiTimestamp: t);
    expect(repo.pcsBorongan(db.store.karyawans['K1']!, DateTime(2026, 10, 1), DateTime(2026, 10, 31)), 1020);
  });

  test('twoMachinesShareTheQueueAndTwoColourMachineRunsOnce', () async {
    final a = repo.aturanJadwal(db.store.companyProfile);
    const m1 = Mesin('M1', 'Mesin 1'), m2 = Mesin('M2', 'Mesin 2 warna', warna: 2);
    expect((m1.jalan(2), m2.jalan(2), m2.jalan(3)), (2, 1, 2));
    expect(Mesin.baca(Mesin.tulis([m1, m2])).map((m) => (m.id, m.warna)), [('M1', 1), ('M2', 2)]);
    await repo.simpanMesin([m1, m2]);
    ProductionTaskEntity t(String id) =>
        ProductionTaskEntity(id: id, nomorTask: id, kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qtyTarget: 7000, deadlineTanggal: '2026-10-30', logoBaru: false);
    db.store.productionTasks['A'] = t('A');
    db.store.productionTasks['B'] = t('B');
    final h = repo.susunJadwal([db.store.productionTasks['A']!, db.store.productionTasks['B']!], db.store.companyProfile, LocalDate.parse('2026-10-21'));
    // Dua tugas 8 jam dibagi ke dua mesin, bukan antre di satu mesin.
    expect(h.tugas.map((x) => x.mesin).toSet(), {'Mesin 1', 'Mesin 2 warna'});
    expect(h.kapasitas(LocalDate.parse('2026-10-21')), closeTo(a.jamKerjaPerHari * 2, 1e-9));
  });

  test('oeeFromRunTimeDowntimeAndQuality', () async {
    // Rabu 09.00–12.00 = 3 jam kerja, screen 1 jam → 2 jam; berhenti 10.00–10.30 di dalamnya → jalan 1,5 jam.
    final mulai = DateTime(2026, 10, 21, 9), selesai = DateTime(2026, 10, 21, 12);
    db.store.productionTasks['O1'] = ProductionTaskEntity(id: 'O1', nomorTask: 'O1', kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qtyTarget: 900, qtyReject: 100,
        deadlineTanggal: '2026-10-21', status: 'Selesai', logoBaru: false, mulaiTimestamp: mulai.millisecondsSinceEpoch, selesaiTimestamp: selesai.millisecondsSinceEpoch);
    await repo.catatBerhenti('', DateTime(2026, 10, 21, 10), DateTime(2026, 10, 21, 10, 30), 'Tinta habis');
    final o = repo.oee(DateTime(2026, 10, 21), DateTime(2026, 10, 21)).single;
    expect(o.ketersediaan, closeTo(1.5 / 2.0, 1e-9));
    expect(o.kinerja, closeTo(1.0 / 1.5, 1e-9)); // 1.000 cetak ÷ 1.000/jam = 1 jam ideal
    expect(o.kualitas, closeTo(0.9, 1e-9));
    expect(o.oee, closeTo(0.75 * (1 / 1.5) * 0.9, 1e-9));
    expect(o.alasan.keys, ['Tinta habis']);
  });

  test('sameDesignTasksSuggestedToMergeAndSkipScreen', () async {
    final c = db.store.customers.values.first;
    ProductionTaskEntity t(String id, String deadline) => ProductionTaskEntity(id: id, nomorTask: id, kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qtyTarget: 1000,
        deadlineTanggal: deadline, logoBaru: true, sumber: 'STOK_CUSTOMER', customerId: c.id, desainPath: 'logo-a.png');
    db.store.productionTasks['G1'] = t('G1', '2026-10-21');
    db.store.productionTasks['G2'] = t('G2', '2026-10-29');
    final a = repo.aturanJadwal(db.store.companyProfile);
    final saran = repo.saranGabung(LocalDate.parse('2026-10-21'));
    expect(saran.single.ikut.id, 'G2');
    expect(saran.single.hematJam, a.jamScreenBaru);
    final sebelum = repo.jamTask(db.store.productionTasks['G2']!, a);
    await repo.gabungTugas('G2', 'G1');
    expect(repo.jamTask(db.store.productionTasks['G2']!, a), closeTo(sebelum - a.jamScreenBaru, 1e-9));
    final urut = repo.urutkanAntrean(db.store.productionTasks.values.toList()).map((x) => x.id).toList();
    expect(urut.indexOf('G2'), urut.indexOf('G1') + 1);
    await repo.gabungTugas('G2', null);
    expect(db.store.productionTasks['G2']!.ikutTugas, isNull);
  });

  test('cartonsWeightAndVolumePerOrder', () async {
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(uomDusToPcs: 1000, dusPanjang: 60, dusLebar: 40, dusTinggi: 45, dusBerat: 8);
    await repo.createInvoiceAtomic(invoice('K1'), [item('K1', 2500)]);
    final k = repo.kardusPesanan('K1').single;
    expect(k.koli, 3); // 2.500 pcs ÷ 1.000 per dus = 3 dus (dus terakhir 500)
    expect(k.beratKg, closeTo(20, 1e-9));
    expect(k.volumeCm3, 60 * 40 * 45 * 3);
    expect(repo.kardusPesanan('K1', qtyPerBaris: {itemsOf('K1').single.id: 1000}).single.koli, 1, reason: 'kirim sebagian');
  });

  test('packsShipLooseWhenCheaperThanAnotherCarton', () async {
    // Data owner: 1 dus = 40 pack x 50 pcs, dus 60x37x37 cm 4,9 kg, pack 33x7x7 cm 100 gr, pembagi 6000.
    final p = db.store.products['CUP']!.copyWith(uomDusToPcs: 2000, dusPanjang: 60, dusLebar: 37, dusTinggi: 37, dusBerat: 4.9,
        packIsi: 50, packPanjang: 33, packLebar: 7, packTinggi: 7, packBerat: 0.1);
    expect(beratTagih(4.9), 5);
    expect(beratTagih(13.69), 14);
    final satuDus = repo.susunKoli(p, 2000);
    expect((satuDus.koli, satuDus.pack, satuDus.beratTertagih), (1, 0, 14));
    final dusPlusPack = repo.susunKoli(p, 2200); // 1 dus + 4 pack (4 x 269 gr volume = 1,08 -> 1 kg)
    expect((dusPlusPack.koli, dusPlusPack.pack, dusPlusPack.beratTertagih), (1, 4, 15));
    final sedikit = repo.susunKoli(p, 200);
    expect((sedikit.koli, sedikit.pack, sedikit.beratTertagih), (0, 4, 1));
    final hampirPenuh = repo.susunKoli(p, 3900); // sisa 1.900 = 38 pack ~10 kg < 14 kg 1 dus
    expect((hampirPenuh.koli, hampirPenuh.pack), (1, 38));
    final items = itemBiteshipKoli(koliDariBarang([dusPlusPack]));
    expect(items.map((i) => (i['quantity'], i['weight'], i['length'], i['height'])), [(1, 4900, 60, 37), (1, 400, 33, 28)]);
    expect(kodePosDari('Jl. Raya Pasar Kemis No.5, Tangerang 15560'), '15560');
  });

  test('carrierCostOnDeliveryNoteGoesToCashOnceAndToActionList', () async {
    await repo.createInvoiceAtomic(invoice('E1'), [item('E1', 1000)]);
    await kirim('E1');
    final sj = db.store.suratJalans.values.firstWhere((s) => s.invoiceId == 'E1');
    await repo.simpanEkspedisiSj(sj.id, ekspedisi: 'J&T Cargo', layanan: 'Standar', ongkir: 85000, resi: 'JTC123');
    expect((await repo.perluTindakan()).any((t) => t.judul == 'Ongkir ekspedisi belum dicatat'), isTrue);
    await repo.bayarOngkirSj(sj.id, 'Kas Tunai');
    await repo.bayarOngkirSj(sj.id, 'Kas Tunai');
    expect(await repo.totalOngkirPesanan('E1'), 85000, reason: 'ongkir masuk biaya pesanan');
    final kas = db.store.cashflowTransactions.values.where((t) => t.kategori == kategoriOngkirKirim).toList();
    expect((kas.length, kas.single.nominal, kas.single.tipe), (1, 85000, 'KELUAR'));
    expect(jurnalKas(kas.single, null, null)!.baris.any((b) => b.akun == Akun.ONGKIR_KIRIM && b.debit == 85000), isTrue);
    expect((await repo.perluTindakan()).any((t) => t.judul == 'Ongkir ekspedisi belum dicatat'), isFalse);
    expect(kodeKurirDari('J&T Cargo'), 'jntcargo');
    const w = (id: 'X', kecamatan: 'Pasar Kemis', kota: 'Tangerang', provinsi: 'Banten', kodePos: '15560');
    final alamat = gabungAlamat('Jl. Raya No. 5\nCikupa, Tangerang, Banten 15710', w);
    expect(alamat, 'Jl. Raya No. 5\nPasar Kemis, Tangerang, Banten 15560', reason: 'baris wilayah lama diganti');
    expect(kodePosDari(alamat), '15560');
    expect(kodeKurirDari('JNE YES'), 'jne');
    // Ongkir luar pulau ditagihkan ke customer: kas keluar + piutang, beban ongkir impas di jurnal.
    await repo.createInvoiceAtomic(invoice('E2'), [item('E2', 1000)]);
    await kirim('E2');
    final sj2 = db.store.suratJalans.values.firstWhere((s) => s.invoiceId == 'E2');
    await repo.simpanEkspedisiSj(sj2.id, ekspedisi: 'Sentral Cargo', ongkir: 120000);
    await repo.bayarOngkirSj(sj2.id, 'Kas Tunai', tagihCustomer: true);
    final ptg = db.store.hutangPiutangs['PTG-ONGKIR-${sj2.id}']!;
    expect((ptg.tipe, ptg.nominal, repo.ongkirDitagih(sj2.id)), ('PIUTANG', 120000, true));
    // Ongkir dibayar penerima saat tiba: tanpa kas & tanpa pengingat, bisa dibatalkan.
    await repo.createInvoiceAtomic(invoice('E3'), [item('E3', 1000)]);
    await kirim('E3');
    final sj3 = db.store.suratJalans.values.firstWhere((s) => s.invoiceId == 'E3');
    await repo.ongkirDibayarPenerima(sj3.id, true);
    await repo.simpanEkspedisiSj(sj3.id, ekspedisi: 'J&T Cargo', ongkir: 90000);
    expect(db.store.suratJalans[sj3.id]!.kasOngkirId, 'CUSTOMER');
    expect((await repo.perluTindakan()).any((t) => t.judul == 'Ongkir ekspedisi belum dicatat'), isFalse);
    await repo.ongkirDibayarPenerima(sj3.id, false);
    expect((await repo.perluTindakan()).any((t) => t.judul == 'Ongkir ekspedisi belum dicatat'), isTrue);
    // Aturan ongkir per provinsi: tujuan luar Jawa otomatis dibayar penerima saat surat jalan dibuat.
    expect(provinsiDari('Jl. Gatot Subroto 1\nMedan Kota, Medan, Sumatera Utara 20212'), 'Sumatera Utara');
    expect(provinsiDari('Jl. tanpa wilayah'), isNull);
    expect((provinsiSama('Yogyakarta', 'DI Yogyakarta'), provinsiSama('Jakarta', 'DKI Jakarta'), provinsiSama('Papua', 'Papua Barat')), (true, true, false));
    await repo.createInvoiceAtomic(invoice('E4'), [item('E4', 1000)]);
    final inv4 = db.store.invoices['E4']!;
    db.store.invoices['E4'] = inv4.copyWith(alamatKirim: 'Jl. Gatot Subroto 1\nMedan Kota, Medan, Sumatera Utara 20212');
    await kirim('E4');
    final sj4 = db.store.suratJalans.values.firstWhere((s) => s.invoiceId == 'E4');
    expect(db.store.suratJalans[sj4.id]!.kasOngkirId, 'CUSTOMER');
    expect(repo.provinsiOngkirGratis('Jawa Barat'), isTrue);
    // Laporan biaya kirim: E1 85.000 gratis (J&T Cargo); E2 120.000 dibayar lalu ditagihkan.
    final lap = repo.laporanBiayaKirim('2000-01-01', '2100-12-31');
    expect((lap.ongkir, lap.ditagih), (205000, 120000));
    expect(lap.dibayarPenerima, greaterThanOrEqualTo(1));
    expect(lap.perEkspedisi.firstWhere((b) => b.nama == 'J&T Cargo').ongkir, 85000);
    // Pickup: tanpa ongkir walau tujuan luar Jawa.
    await repo.updateSuratJalanKurir(sj4.id, 'Diambil sendiri');
    expect(db.store.suratJalans[sj4.id]!.kasOngkirId, '');
    expect(IndopackRepository.diambilSendiri(db.store.suratJalans[sj4.id]!), isTrue);
    final j = jurnalHutangPiutang(ptg)!;
    expect(j.baris.any((b) => b.akun == Akun.ONGKIR_KIRIM && b.kredit == 120000), isTrue);
    final orang = [(nama: 'Bu Rina', jabatan: 'Keuangan', wa: '0812', email: 'rina@x.id'), (nama: 'Pak A|B', jabatan: 'Owner', wa: '', email: '')];
    final teks = tulisOrangKontak(orang);
    expect(bacaOrangKontak(teks), [orang.first, (nama: 'Pak A/B', jabatan: 'Owner', wa: '', email: '')]);
    final cust = db.store.customers.values.first;
    await repo.saveCustomer(cust.copyWith(kontakLain: teks, npwp: '01.234'));
    expect((db.store.customers[cust.id]!.kontakLain, db.store.customers[cust.id]!.npwp), (teks, '01.234'));
  });

  test('carrierRankingUsesPriceSpeedAndOwnOnTimeHistory', () async {
    expect((hariMaks('2 - 4 Days'), hariMaks('1 - 1 days'), hariMaks('6 - 8 hours'), hariMaks('')), (4, 1, 1, null));
    const tarif = <TarifKurir>[
      (kurir: 'Sentral Cargo', kode: 'sentralcargo', layanan: 'Land', kodeLayanan: 'land', harga: 159800, estimasi: '1 - 3 Days'),
      (kurir: 'JNE', kode: 'jne', layanan: 'JNE Trucking', kodeLayanan: 'jtr', harga: 310500, estimasi: '3 - 4 days'),
      (kurir: 'JNE', kode: 'jne', layanan: 'YES', kodeLayanan: 'yes', harga: 616000, estimasi: '1 - 1 days'),
    ];
    final r = rangkingTarif(tarif, {});
    expect(r.first.tarif.layanan, 'Land');
    expect(r.first.label, containsAll(['Rekomendasi', 'Termurah']));
    expect(r.firstWhere((p) => p.tarif.layanan == 'YES').label, contains('Tercepat'));
    // Riwayat: Sentral Cargo sering telat -> turun; JNE Trucking selalu tepat -> naik.
    final buruk = {
      kunciKurir('Sentral Cargo', 'Land'): (kirim: 5, rataHari: 6.0, tepatWaktu: 0.0),
      kunciKurir('JNE', 'JNE Trucking'): (kirim: 5, rataHari: 3.0, tepatWaktu: 1.0),
    };
    final r2 = rangkingTarif(tarif, buruk, BobotOngkir.cepat);
    expect(r2.firstWhere((p) => p.tarif.layanan == 'JNE Trucking').label, contains('Paling tepat waktu'));
    expect(r2.indexWhere((p) => p.tarif.layanan == 'Land'), greaterThan(0));

    await repo.createInvoiceAtomic(invoice('R1'), [item('R1', 1000)]);
    await kirim('R1');
    final sj = db.store.suratJalans.values.firstWhere((s) => s.invoiceId == 'R1');
    await repo.simpanEkspedisiSj(sj.id, ekspedisi: 'JNE', layanan: 'JNE Trucking', ongkir: 40000, estimasiHari: 4);
    final mulai = sj.createdAt > 0 ? sj.createdAt : DateTime.parse(normalTanggal(sj.tanggal)).millisecondsSinceEpoch;
    db.store.suratJalans[sj.id] = db.store.suratJalans[sj.id]!.copyWith(diterimaTanggal: mulai + 3 * 86400000);
    final k = repo.kinerjaEkspedisi()[kunciKurir('JNE', 'JNE Trucking')]!;
    expect((k.kirim, k.rataHari, k.tepatWaktu), (1, 3.0, 1.0));
  });

  test('cartonLabelPdfForCounterHasAllKoliPlusSummary', () async {
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(uomDusToPcs: 2000, dusPanjang: 60, dusLebar: 37, dusTinggi: 37, dusBerat: 4.9,
        packIsi: 50, packPanjang: 33, packLebar: 7, packTinggi: 7, packBerat: 0.1);
    await repo.createInvoiceAtomic(invoice('L1'), [item('L1', 2200)]);
    final koli = repo.kardusPesanan('L1');
    final inv = db.store.invoices['L1']!;
    final bytes = await PdfService.labelDusPdf(invoice: inv, customer: db.store.customers[inv.customerId], koli: koliDariBarang(koli), nomorSj: 'SJ-UJI');
    File('build/tampilan/label_dus.pdf')..createSync(recursive: true)..writeAsBytesSync(bytes);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(RegExp(r'/Type\s*/Page[^s]').allMatches(latin1.decode(bytes)).length, 3, reason: '1 dus + 1 paket pack + rekap');
  });

  test('packageTypeGivesExactWeightForFullPartialAndPacks', () async {
    // Foto owner: 2 gr/pcs, dus 60x37x37 isi 2000 penuh 4,9 kg (kosong 0,9 kg), pack 50 pcs 33x7x7 100 gr.
    const k = (id: 'KMS-1', nama: 'Dus Cup Ulir 16oz', isiDus: 2000, p: 60.0, l: 37.0, t: 37.0, kosong: 0.9, isiPack: 50, pp: 33.0, pl: 7.0, pt: 7.0, kosongPack: 0.0, maxKg: 20.0, penuh: 0.0);
    await repo.simpanKemasan([k]);
    expect(repo.kemasan(), [k]);
    await repo.pasangKemasan('KMS-1', ['CUP'], beratPerPcs: 2);
    final cup = db.store.products['CUP']!;
    expect((cup.kemasanId, cup.uomDusToPcs, cup.beratPerPcs), ('KMS-1', 2000, 2.0));
    final e = repo.produkKirim(cup);
    expect(e.dusBerat, closeTo(4.9, 1e-9));
    expect(e.packBerat, closeTo(0.1, 1e-9));
    expect(repo.susunKoli(e, 2000).beratTertagih, 14);
    // Dus sisa 1.000 pcs: 0,9 + 1.000 x 2 gr = 2,9 kg (bukan 2,45 proporsional).
    final sisa = KoliBarang(e, 1000, 1);
    expect(sisa.beratKg, closeTo(2.9, 1e-9));
    expect(sisa.beratSatuDus(1000), closeTo(2.9, 1e-9));
    final campur = repo.susunKoli(e, 2200);
    expect((campur.koli, campur.pack), (1, 4));
    expect(campur.beratKg, closeTo(5.3, 1e-9));
    expect(bacaKemasan(tulisKemasan([k])), [k]);
  });

  test('weighedFullCartonOverridesGramaturForLabelWeight', () async {
    // Gramatur brosur 2 gr, timbangan: dus penuh 2000 pcs = 5,1 kg, kosong 0,9 kg -> 2,1 gr/pcs nyata.
    const k = (id: 'KMS-1', nama: 'Dus Cup Ulir 16oz', isiDus: 2000, p: 60.0, l: 37.0, t: 37.0, kosong: 0.9, isiPack: 0, pp: 0.0, pl: 0.0, pt: 0.0, kosongPack: 0.0, maxKg: 0.0, penuh: 5.1);
    await repo.simpanKemasan([k]);
    expect(bacaKemasan(tulisKemasan([k])), [k]);
    await repo.pasangKemasan('KMS-1', ['CUP'], beratPerPcs: 2);
    final cup = db.store.products['CUP']!;
    expect(repo.beratDitimbang(cup), isTrue);
    final e = repo.produkKirim(cup);
    expect(e.dusBerat, closeTo(5.1, 1e-9));
    expect(KoliBarang(e, 1000, 1).beratKg, closeTo(0.9 + 1000 * 0.0021, 1e-9), reason: 'dus sisa ikut gramatur hasil timbang');
    await repo.simpanKemasan([(id: k.id, nama: k.nama, isiDus: 2000, p: 60.0, l: 37.0, t: 37.0, kosong: 0.9, isiPack: 0, pp: 0.0, pl: 0.0, pt: 0.0, kosongPack: 0.0, maxKg: 0.0, penuh: 0.0)]);
    expect(repo.beratDitimbang(cup), isFalse);
    expect(repo.produkKirim(cup).dusBerat, closeTo(4.9, 1e-9));
    await repo.createInvoiceAtomic(invoice('W1'), [item('W1', 1000)]);
    expect(repo.beratPerkiraan('W1').map((p) => p.kodeBarang), ['CUP']);
    expect(repo.kemasanBelumDitimbang().map((k) => k.id), ['KMS-1']);
    expect((await repo.perluTindakan()).map((t) => t.judul), contains('Kemasan belum ditimbang'));
    // Tanda per koli: dari kemasan ditimbang, ikut gabungan, dan tersimpan di surat jalan.
    final kol = koliDariBarang([KoliBarang(e, 2000, 1)], ditimbang: {'CUP'});
    expect(kol.single.timbang, isTrue);
    expect(bacaKoli(tulisKoli(kol)).single.timbang, isTrue);
    expect(koliDariBarang([KoliBarang(e, 2000, 1)]).single.timbang, isFalse);
    expect(bacaKoli('x|60|37|37|4.9|0.9|0').single.timbang, isFalse, reason: 'baris lama tanpa kolom timbang');
    expect(repo.kelengkapanBarang()['Berat dus penuh (timbang)']!.map((p) => p.kodeBarang), contains('CUP'));
  });

  test('packingMergeRulesAccuracyAndExcelImport', () async {
    const k = (id: 'KMS-1', nama: 'Dus Cup Ulir 16oz', isiDus: 2000, p: 60.0, l: 37.0, t: 37.0, kosong: 0.9, isiPack: 50, pp: 33.0, pl: 7.0, pt: 7.0, kosongPack: 0.0, maxKg: 20.0, penuh: 0.0);
    await repo.simpanKemasan([k]);
    await repo.pasangKemasan('KMS-1', ['CUP'], beratPerPcs: 2);
    await repo.createInvoiceAtomic(invoice('M1'), [item('M1', 3000)]);
    await kirim('M1');
    final sj = db.store.suratJalans.values.firstWhere((s) => s.invoiceId == 'M1');
    // Usulan: 1 dus penuh (4,9 kg) + paket 20 pack (1.000 x 2 gr = 2 kg) karena lebih ringan dari dus kedua.
    final usul = repo.koliSj(sj);
    expect(usul.length, 2);
    expect(usul.fold(0.0, (a, x) => a + x.kg), closeTo(6.9, 1e-9));
    // Admin gabung jadi 1 dus 60x37x37: berat = isi 6 kg + 1 kardus 0,9 kg; ditagih 14 kg (bukan 14 + 6).
    final g = gabungKoli(usul, p: 60, l: 37, t: 37, kosongBaru: 0.9);
    expect(g.kg, closeTo(6.9, 1e-9));
    final a6000 = repo.aturanUntukEkspedisi(null);
    expect((tagihTotal(usul, a6000), tagihKoli(g, a6000)), (20, 14)); // 14 + paket 5,39 -> 6
    await repo.simpanKemasSj(sj.id, [g]);
    expect(repo.koliSj(db.store.suratJalans[sj.id]!), [g]);
    await repo.simpanKemasSj(sj.id, null);
    expect(repo.koliSj(db.store.suratJalans[sj.id]!).length, 2, reason: 'kembali ke usulan');
    // Aturan per ekspedisi: J&T Cargo /4000 -> dus 60x37x37 = 20,54 kg -> 21 kg.
    await repo.simpanAturanEkspedisi([(kata: '', pembagi: 6000, toleransi: .3), (kata: 'j&t cargo', pembagi: 4000, toleransi: .3)]);
    const dus = (isi: 'x', p: 60.0, l: 37.0, t: 37.0, kg: 4.9, kosong: 0.9, nilai: 0.0, timbang: false);
    expect(tagihKoli(dus, repo.aturanUntukEkspedisi('J&T Cargo')), 21);
    expect(tagihKoli(dus, repo.aturanUntukEkspedisi('JNE')), 14);
    // Akurasi: resi 10% lebih berat dari label.
    await repo.simpanEkspedisiSj(sj.id, ekspedisi: 'JNE', beratResi: 20 * 1.1);
    expect(repo.akurasiKemasan()['KMS-1']!.selisihPersen, closeTo(10, 1e-6));
    // Impor Excel: kemasan baru + berat per pcs; kode tak dikenal dilewati.
    final h = parseImporKemasan([
      kolomKemasan,
      ['CUP', 'Cup', '2,5', 'Dus Baru', '1000', '50', '30', '30', '0,5', '', '', '', '', ''],
      ['TIDAKADA', 'x', '', '', '', '', '', '', '', '', '', '', '', ''],
    ], repo.kemasan(), db.store.products.keys.toSet());
    expect(h.galat.length, 1);
    expect(h.kemasan.map((x) => x.nama), containsAll(['Dus Cup Ulir 16oz', 'Dus Baru']));
    await repo.terapkanImporKemasan(h);
    final cup = db.store.products['CUP']!;
    expect((cup.beratPerPcs, cup.uomDusToPcs), (2.5, 1000));
    expect(repo.produkKirim(cup).dusBerat, closeTo(3.0, 1e-9));
    expect(bacaBarisXlsx(templateKemasan(repo.getAllProducts(), repo.kemasan())).first, kolomKemasan);
  });

  test('stockCardExportPerProductHasRunningBalance', () async {
    await repo.createInvoiceAtomic(invoice('KS1'), [item('KS1', 1000)]);
    await kirim('KS1');
    final bytes = LaporanExcel.kartuStokBarang(repo, 'CUP');
    final baris = bacaBarisXlsx(bytes);
    expect(baris.any((r) => r.contains('Saldo Berjalan')), isTrue);
    expect(baris.where((r) => r.contains('CUP')).length, greaterThanOrEqualTo(1));
  });

  test('stockAssetSummaryUsesFifoBatchValue', () async {
    final awal = repo.ringkasanAsetStok();
    expect(awal.pcs, db.store.products.values.where((p) => !p.isArchived && p.stockQty > 0).fold(0, (a, p) => a + p.stockQty));
    expect(awal.modal, greaterThan(0));
    expect(awal.jual, greaterThanOrEqualTo(0));
  });

  test('productionWithoutDpPerInvoiceNeedsOwnerApproval', () async {
    db.store.customers['C1'] = db.store.customers['C1']!.copyWith(bolehTanpaDp: false);
    await repo.createInvoiceAtomic(invoice('TD1').copyWith(produksiTanpaDp: true), [item('TD1', 1000)]);
    var inv = db.store.invoices['TD1']!;
    expect(inv.statusApproval, 'Menunggu Persetujuan');
    expect(await repo.alasanPerluApproval('TD1'), contains('Produksi tanpa DP (belum ada pembayaran)'));
    expect(db.taskInvoiceRefs.any((r) => r.invoiceId == 'TD1'), isFalse);
    await repo.approveInvoice('TD1');
    expect(db.taskInvoiceRefs.any((r) => r.invoiceId == 'TD1'), isTrue, reason: 'disetujui Owner -> produksi tanpa DP');
    // Invoice yang menunggu DP: Admin minta ACC, Owner izinkan langsung.
    await repo.createInvoiceAtomic(invoice('TD2'), [item('TD2', 1000)]);
    expect(db.taskInvoiceRefs.any((r) => r.invoiceId == 'TD2'), isFalse);
    await repo.izinProduksiTanpaDp('TD2', owner: false);
    inv = db.store.invoices['TD2']!;
    expect((inv.statusApproval, inv.produksiTanpaDp), ('Menunggu Persetujuan', true));
    await repo.izinProduksiTanpaDp('TD2', owner: true);
    expect(db.taskInvoiceRefs.any((r) => r.invoiceId == 'TD2'), isTrue);
  });

  test('izinProduksiTanpaDpOwnerTidakMengAccAlasanLainDiam2', () async {
    db.store.customers['C1'] = db.store.customers['C1']!.copyWith(bolehTanpaDp: false);
    await repo.createInvoiceAtomic(invoice('TD3', diskon: 20), [item('TD3', 1000)]);
    expect(db.store.invoices['TD3']!.statusApproval, 'Menunggu Persetujuan');
    await repo.izinProduksiTanpaDp('TD3', owner: true);
    final inv = db.store.invoices['TD3']!;
    expect(inv.produksiTanpaDp, isTrue, reason: 'izin tanpa DP tercatat');
    expect(inv.statusApproval, 'Menunggu Persetujuan', reason: 'alasan diskon 20% belum di-ACC, jangan ikut disetujui diam-diam');
    expect(db.taskInvoiceRefs.any((r) => r.invoiceId == 'TD3'), isFalse);
    expect(await repo.alasanPerluApproval('TD3'), contains('Diskon 20% ≥ batas 15%'));
    await repo.approveInvoice('TD3');
    expect(db.taskInvoiceRefs.any((r) => r.invoiceId == 'TD3'), isTrue, reason: 'ACC biasa oleh owner melihat alasan, lalu produksi mulai');
  });

  test('specsCopiedToSameModelSkus', () async {
    final a = db.store.products['CUP']!.copyWith(diameterAtas: 93, diameterBawah: 60, tinggiCup: 155, beratPerPcs: 13.5);
    db.store.products['CUP2'] = db.store.products['CUP']!.copyWith(kodeBarang: 'CUP2', namaBarang: 'Cup hitam', warna: 'HITAM');
    expect(repo.skuSejenis(a).map((x) => x.kodeBarang), contains('CUP2'));
    await repo.terapkanSpesifikasi(a, ['CUP2']);
    final b = db.store.products['CUP2']!;
    expect((b.diameterAtas, b.diameterBawah, b.tinggiCup, b.beratPerPcs), (93.0, 60.0, 155.0, 13.5));
    final h = parseImporKemasan([
      kolomKemasan,
      ['CUP', 'Cup', '13,5', '', '', '', '', '', '', '', '', '', '', '', '', '93', '60', '155'],
    ], repo.kemasan(), db.store.products.keys.toSet());
    expect((h.sku['CUP']!.dAtas, h.sku['CUP']!.tinggi), (93.0, 155.0));
    // Isi sekali per model: semua warna ikut, nilai kosong tidak menghapus data lama.
    await repo.isiSpesifikasiModel(['CUP', 'CUP2'], gram: 9, tinggi: 120);
    for (final k in ['CUP', 'CUP2']) {
      final p = db.store.products[k]!;
      expect((p.beratPerPcs, p.tinggiCup), (9.0, 120.0));
    }
    expect(db.store.products['CUP2']!.diameterAtas, 93.0);
  });

  test('offerLeadTimeAndPriceUpdateFromGoodsReceipt', () async {
    await repo.simpanPenawaran(const PenawaranSupplierEntity(
        id: 'PNW-1', supplier: 'Polyindo', kodeBarang: 'CUP', harga: 400, berlakuSampai: '2099-12-31', tanggal: '2026-11-01', leadTimeHari: 3));
    await repo.simpanPenawaran(const PenawaranSupplierEntity(
        id: 'PNW-2', supplier: 'Polyindo', kodeBarang: 'TUTUP', harga: 200, berlakuSampai: '2099-12-31', tanggal: '2026-11-01', leadTimeHari: 7));
    expect(repo.leadTimePenawaran('polyindo', kodeBarang: 'CUP'), 3.0);
    expect(repo.leadTimePenawaran('Polyindo', kodeBarangs: ['CUP', 'TUTUP']), 7.0, reason: 'PO lengkap saat barang terlama datang');
    expect(repo.leadTimePenawaran('Polipack'), isNull);
    // Opsi barang masuk: harga nota jadi penawaran terbaru, lead time tetap.
    await repo.perbaruiPenawaranDariMasuk('Polyindo', 'CUP', 420, hariIni: '2026-11-03');
    final p = db.store.penawaranSuppliers['PNW-1']!;
    expect((p.harga, p.leadTimeHari, p.berlakuSampai), (420.0, 3, '2099-12-31'));
    await repo.perbaruiPenawaranDariMasuk('Polipack', 'CUP', 380, hariIni: '2026-11-03');
    expect(repo.penawaranBerlaku('Polipack', 'CUP', hariIni: '2026-11-03')?.harga, 380.0);
  });

  test('monthlyInkAndPackingCostPerPieceFeedsHpp', () async {
    // Oktober: tinta Rp 1,2 jt untuk 60.000 pcs disablon = Rp 20/pcs; plastik Rp 50 rb untuk 5.000 pcs dikirim = Rp 10/pcs.
    db.store.cashflowTransactions['T-INK'] = const CashflowTransactionEntity(
        id: 'T-INK', tanggal: '2026-10-10', timestamp: 0, nominal: 1200000, kategori: 'Tinta & bahan', tipe: 'KELUAR', metodePembayaran: 'Kas Tunai');
    db.store.cashflowTransactions['T-PLS'] = const CashflowTransactionEntity(
        id: 'T-PLS', tanggal: '2026-10-12', timestamp: 0, nominal: 50000, kategori: 'Bahan kemas', tipe: 'KELUAR', metodePembayaran: 'Kas Tunai');
    db.store.cashflowTransactions['T-NOV'] = const CashflowTransactionEntity(
        id: 'T-NOV', tanggal: '2026-11-02', timestamp: 0, nominal: 999999, kategori: 'Tinta & bahan', tipe: 'KELUAR', metodePembayaran: 'Kas Tunai');
    final selesai = DateTime(2026, 10, 20).millisecondsSinceEpoch;
    db.store.productionTasks['TK-1'] = ProductionTaskEntity(
        id: 'TK-1', nomorTask: 'PRD-1', kodeBarang: 'CUP', namaBarang: 'Cup', qtyTarget: 60000, deadlineTanggal: '2026-10-20', status: 'Selesai', selesaiTimestamp: selesai);
    await repo.createInvoiceAtomic(invoice('BB1'), [item('BB1', 5000)]);
    db.store.suratJalans['SJ-BB1'] = const SuratJalanEntity(id: 'SJ-BB1', invoiceId: 'BB1', nomorSuratJalan: 'OUT/1', tanggal: '2026-10-25');
    final b = repo.biayaBahanBulanan('2026-11-03');
    expect((b.bulan, b.pcsSablon, b.pcsKirim), ('2026-10', 60000, 5000));
    expect((b.sablon, b.kemas), (20.0, 10.0));
    expect(repo.biayaBahanBulanan('2026-12-01').sablon, 0.0, reason: 'November belum ada produksi selesai');
  });

  test('testDataWipeKeepsMastersAndZeroesStock', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    db.store.cashflowTransactions['K1'] = const CashflowTransactionEntity(id: 'K1', tanggal: '2026-10-02', timestamp: 1, nominal: 250000, kategori: 'BAHAN', tipe: 'KELUAR', metodePembayaran: 'Bank', keterangan: '', statusApproval: 'Disetujui');
    db.store.hutangPiutangs['H1'] = const HutangPiutangEntity(id: 'H1', tipe: 'HUTANG', pihak: 'Supplier', keterangan: '', nominal: 500000, tanggal: '2026-10-02', status: 'Belum Lunas', createdAt: 1);
    final sebelum = await repo.getDashboardMetrics();
    expect((sebelum.totalOmset > 0, sebelum.totalUangKeluar > 0, sebelum.totalHutang > 0), (true, true, true));
    expect(db.store.invoices, isNotEmpty);
    expect(db.stockMovements, isNotEmpty);
    final customer = db.store.customers.length, barang = db.store.products.length;
    db.hapusDataUji();
    expect((db.store.invoices.length, db.store.payments.length, db.stockMovements.length, db.stockBatches.length, db.store.jurnals.length), (0, 0, 0, 0, 0));
    expect((db.store.customers.length, db.store.products.length), (customer, barang));
    expect(db.store.products.values.every((p) => p.stockQty == 0), isTrue);
    // Ringkasan keuangan di dashboard dihitung dari data yang sudah kosong.
    final m = await repo.getDashboardMetrics();
    expect((m.totalOmset, m.totalUangMasukInvoice, m.totalUangKeluar, m.totalPiutang, m.totalHutang, m.nilaiStokGudang), (0, 0, 0, 0, 0, 0));
    db.hapusDataUji(kontak: true);
    expect(db.store.customers, isEmpty);
  });

  test('lidKeywordsCategorizeProducts', () async {
    expect(cocokTutup('CAP-16', 'Cup 16oz'), isTrue);
    expect(cocokTutup('X1', 'Tutup Dome 95'), isTrue);
    expect(cocokTutup('CAPUC', 'Cappuccino cup'), isFalse); // bukan kata utuh
    db.store.products['TD95'] = const ProductEntity(kodeBarang: 'TD95', namaBarang: 'Tutup Dome 95', kategori: 'BODY');
    expect(await repo.kategorikanUlangTutup(kataTutupBawaan), 1);
    expect(db.store.products['TD95']!.kategori, 'TUTUP');
  });

  test('mixedOrderWaitsForPrintedLines', () async {
    await repo.createInvoiceAtomic(invoice('M1'), [
      item('M1', 1000),
      item('M1', 500, kode: 'LID-BENING').copyWith(itemType: 'TUTUP'),
    ]);
    final refs = db.taskInvoiceRefs.where((r) => r.invoiceId == 'M1').toList();
    expect(refs.length, 1); // hanya baris sablon
    expect(repo.siapDikirim(db.store.invoices['M1']!), isFalse);
    await repo.updateProductionTaskStatus(refs.single.taskId, 'Selesai');
    expect(repo.siapDikirim(db.store.invoices['M1']!), isTrue);
    // Pelunasan menimpa teks status menjadi Lunas; kesiapan kirim tetap terbaca.
    db.store.invoices['M1'] = db.store.invoices['M1']!.copyWith(statusPesanan: 'Lunas');
    expect(repo.siapDikirim(db.store.invoices['M1']!), isTrue);
  });

  test('excelServiceScreenExportsMatchKotlin', () async {
    // Kotlin: ExcelService.exportBarangKeluar, exportCashflowBukuKas, exportCustomerOrderHistory.
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    await repo.recordPayment('I1', 400000, '05/10/2026', 'Kas Tunai', null);
    String isi(Uint8List bytes) {
      final arsip = ZipDecoder().decodeBytes(bytes);
      return arsip.files.where((f) => f.name.startsWith('xl/')).map((f) => utf8.decode(f.content as List<int>)).join();
    }

    final produk = {for (final p in db.store.products.values) p.kodeBarang: p};
    final keluar = repo.getAllStockMovements().where((m) => m.tipe == 'KELUAR').toList();
    final log = isi(LaporanExcel.logTransaksi(keluar, produk, basisHarga: 'JUAL'));
    expect(log, contains('name="Log Transaksi (Jual)"'));
    expect(log, contains('Harga / Pcs (Jual)'));

    final kas = isi(LaporanExcel.cashflowBukuKas(db.store.cashflowTransactions.values.toList(), 100000));
    expect(kas, contains('name="Oktober 2026"'));
    for (final s in ['name="Rekap Tahunan"', 'Jumlah mutasi &amp; saldo akhir', 'REKONSILIASI SALDO KAS', 'J7+H8-I8', '1200 Piutang Usaha']) {
      expect(kas, contains(s));
    }
    expect(kas, contains('<v>500000.0</v>')); // saldo akhir = 100.000 + 400.000

    final c = db.store.customers.values.first;
    final riwayat = isi(LaporanExcel.riwayatPesanan(c, db.store.invoices.values.toList(), {'I1': itemsOf('I1')}));
    expect(riwayat, contains('name="Riwayat Pesanan"'));
    expect(riwayat, contains('TOTAL RINGKASAN'));
    expect(riwayat, contains('1 Transaksi'));
  });

  test('cancelledOrderIsReversedNotDeleted', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    await repo.postingJurnal('2026-10-06');
    final sebelum = db.store.jurnals.length;
    await repo.cancelInvoice('I1');
    await repo.postingJurnal('2026-10-07');
    final jurnal = db.store.jurnals.values.toList();
    expect(jurnal.length, greaterThan(sebelum)); // jurnal lama tetap ada, ditambah jurnal balik
    expect(jurnal.any((j) => j.dibalikDari != null && j.tanggal == '2026-10-07'), isTrue);
    final s = saldoJurnal();
    expect(s[Akun.PIUTANG_USAHA] ?? 0, closeTo(0, 0.01));
    expect(s[Akun.PENJUALAN] ?? 0, closeTo(0, 0.01));
    expect(s[Akun.HPP] ?? 0, closeTo(0, 0.01));
  });

  test('changedSourcePostsReversalAndNewVersion', () {
    final v1 = jurnalDua('KAS-1', '05/10/2026', 'R', 'k', Akun.KAS, Akun.PENDAPATAN_LAIN, 100)!;
    final pertama = rencanaPosting([v1], const [], const {}, '2026-10-06');
    expect(pertama.single.jurnal.tanggal, '2026-10-05');
    final v2 = v1.copyWith(baris: jurnalDua('KAS-1', '05/10/2026', 'R', 'k', Akun.KAS, Akun.PENDAPATAN_LAIN, 150)!.baris);
    final kedua = rencanaPosting([v2], pertama.map((j) => j.jurnal).toList(), {for (final j in pertama) j.jurnal.id: j.baris}, '2026-10-08');
    expect(kedua.length, 2);
    expect(kedua[0].jurnal.dibalikDari, pertama.single.jurnal.id);
    expect(kedua.every((j) => j.jurnal.tanggal == '2026-10-08'), isTrue);
    expect(kedua[1].jurnal.versi, 2);
  });

  test('deficitQtyUsesStockBeforeTheSale', () async {
    // Stok 5000, pesan 7000 -> defisit 2000
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 7000)]);
    final task = repo.getActiveProductionTasks().single;
    expect(task.isAutoMTO, isTrue);
    expect(db.taskInvoiceRefs.singleWhere((r) => r.taskId == task.id).qtyDefisit, 2000);
  });

  test('cancelTwiceRestoresStockOnceIncludingLid', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000, warnaTutup: 'BENING', qtyTutup: 1000)]);
    await kirim('I1');
    expect(stock('CUP'), 4000);
    expect(stock('LID-BENING'), 4000);
    await repo.cancelInvoice('I1');
    await repo.cancelInvoice('I1');
    expect(stock('CUP'), 5000);
    expect(stock('LID-BENING'), 5000);
    // Riwayat penjualan tetap ada + entri pembalik (audit trail)
    expect(db.stockMovements.where((m) => m.invoiceId == 'I1').length, greaterThanOrEqualTo(2));
  });

  test('jatuh tempo hutang supplier juga benar untuk tanggal dd/MM/yyyy', () async {
    await repo.saveSupplier(const SupplierEntity(id: 'S2', nama: 'CV Tempo', alamat: '', terminHari: 30));
    final h = await repo.recordSupplierDebtOnReceipt('CV Tempo', 100000, '15/10/2026', 'REF-1');
    expect(h.jatuhTempo, '2026-11-14');
  });

  test('diskon rupiah besar juga menunggu ACC Owner', () async {
    await repo.saveCompanyProfile(const CompanyProfileEntity(id: 1, thresholdApprovalDiskonPersen: 15));
    // Diskon Rp 200 rb dari subtotal Rp 1 jt = 20% >= 15%
    await repo.createInvoiceAtomic(invoice('I1').copyWith(diskonNominal: 200000, totalAkhir: 800000), [item('I1', 1000)]);
    expect(db.store.invoices['I1']!.statusApproval, 'Menunggu Persetujuan');
    expect(await repo.alasanPerluApproval('I1'), contains('Diskon 20% ≥ batas 15%'));
    expect(diskonEfektifPersen(invoice('X').copyWith(diskonPersen: 5, diskonNominal: 10000), 1000000), 5);
  });

  test('cancellingPendingInvoiceDoesNotCreatePhantomStock', () async {
    await repo.saveCompanyProfile(const CompanyProfileEntity(id: 1, thresholdApprovalDiskonPersen: 15));
    // Diskon >= 15% -> Menunggu Persetujuan -> stok belum dipotong
    await repo.createInvoiceAtomic(invoice('I1', diskon: 20), [item('I1', 1000)]);
    expect(stock('CUP'), 5000);
    await repo.cancelInvoice('I1');
    expect(stock('CUP'), 5000);
  });

  test('cancelIsBlockedWhileInvoiceHasNetPayment', () async {
    await repo.createInvoiceAtomic(invoice('I1', dp: 200000), [item('I1', 1000)], buktiDpPath: 'bukti.jpg', catatKeCashflow: true);
    await kirim('I1');
    await expectLater(repo.cancelInvoice('I1'), throwsA(isA<StateError>().having((e) => e.message.toLowerCase(), 'pesan', contains('refund'))));
    expect(stock('CUP'), 4000);
    await repo.recordInvoiceRefund(invoiceId: 'I1', jumlah: 200000, tanggal: '05/10/2026', metode: 'Transfer Bank', sumberDana: 'BCA', catatan: 'Batal order');
    final keluar = db.store.cashflowTransactions.values.where((t) => t.tipe == 'KELUAR' && t.invoiceId == 'I1');
    expect(keluar.fold(0.0, (a, t) => a + t.nominal), closeTo(200000, 0.001));
    await repo.cancelInvoice('I1');
    expect(stock('CUP'), 5000);
    expect(db.store.invoices['I1']!.statusPesanan, 'Batal');
  });

  test('approvingInvoiceAlsoDeductsLidAndFifo', () async {
    await repo.saveCompanyProfile(const CompanyProfileEntity(id: 1, thresholdApprovalDiskonPersen: 15));
    await repo.recordManualStockMovement(kodeBarang: 'CUP', qty: 1000, tipe: 'MASUK', referensi: 'PO-1', hargaSatuan: 120);
    await repo.createInvoiceAtomic(invoice('I1', diskon: 20), [item('I1', 1000, warnaTutup: 'BENING', qtyTutup: 1000)]);
    await repo.approveInvoice('I1');
    await kirim('I1');
    expect(stock('CUP'), 5000);
    expect(stock('LID-BENING'), 4000);
    expect(repo.getBatchesForProduct('CUP').fold(0, (a, b) => a + b.qtyTersisa), 0);
  });

  test('paidOverdueInvoiceReleasesCreditLock', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    // jatuh tempo kemarin
    db.store.invoices['I1'] = db.store.invoices['I1']!.copyWith(deliveryReceivedDate: 0, dueDate: DateTime.now().millisecondsSinceEpoch - 86400000, statusPesanan: 'Dikirim');
    expect(await repo.checkCustomerCreditLock('C1'), isTrue);
    await repo.recordInvoicePaymentWithProof(invoiceId: 'I1', jumlah: 1000000, tanggal: '05/10/2026', metode: 'Transfer Bank', buktiPath: 'bukti.jpg');
    expect(await repo.checkCustomerCreditLock('C1'), isFalse);
  });

  test('offlineNumbersWithUserCodeKeepTheSequence', () {
    const prefix = 'PO/IPL/2610/';
    expect(urutanTerbesar(['PO/IPL/2610/014', 'PO/IPL/2610/015-J', 'PO/IPL/2609/099'], prefix), 15);
    expect(urutanTerbesar(['PO/IPL/2609/099'], prefix), 0);
  });

  test('officialNumberFallsBackToLocalWhenServerUnavailable', () async {
    db.store.invoices['OLD'] = invoice('OLD').copyWith(nomorInvoice: await repo.generateNextInvoiceNumber());
    // Kotlin di tes JVM tidak punya kode HP (akhiran kosong); di HP keduanya menambah "-<inisial><kode HP>".
    expect(await repo.ambilNomorInvoiceResmi(), matches(RegExp(r'/0002-[A-Z][A-Z0-9]{2}$')));
  });

  test('invoiceNumberRestartsEachMonth', () async {
    db.store.invoices['OLD'] = invoice('OLD').copyWith(nomorInvoice: 'INV/IPL/01/20/0042');
    expect(await repo.generateNextInvoiceNumber(), endsWith('/0001'));
  });

  test('finishingMtoTaskDoesNotCreateStock', () async {
    // Keputusan owner 2026-11-08: stok minus tetap terlihat (perlu opname), tidak ditutup stok buatan.
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 7000)]);
    await kirim('I1');
    expect(stock('CUP'), -2000);
    final task = repo.getActiveProductionTasks().single;
    await repo.updateProductionTaskStatus(task.id, 'Selesai');
    expect(stock('CUP'), -2000);
    await repo.updateProductionTaskStatus(task.id, 'Proses');
    expect(stock('CUP'), -2000);
  });

  test('draftHasNoSideEffectsUntilConfirmed', () async {
    await repo.saveDraftInvoice(invoice('D1'), [item('D1', 1000)]);
    expect(stock('CUP'), 5000);
    expect(repo.getActiveProductionTasks(), isEmpty);
    expect(await repo.getSuratJalanByInvoice('D1'), isNull);
    expect(db.store.invoices['D1']!.statusApproval, 'Draft');
    await repo.confirmDraftInvoice('D1', dpDiterima: false);
    expect(stock('CUP'), 5000); // stok baru keluar saat dikirim
    expect((await repo.stokDipesan())['CUP'], 1000);
    expect(await repo.getSuratJalanByInvoice('D1'), isNull); // SJ terbit saat dikirim, setelah produksi selesai
    expect(db.store.invoices['D1']!.statusApproval, 'Disetujui');
    await expectLater(repo.confirmDraftInvoice('D1', dpDiterima: false), throwsA(isA<StateError>()));
    expect(stock('CUP'), 5000);
    expect((await repo.stokDipesan())['CUP'], 1000);
  });

  test('draftCanBeDeletedButConfirmedOrderCannot', () async {
    await repo.saveDraftInvoice(invoice('D1'), [item('D1', 1000)]);
    await repo.deleteDraftInvoice('D1');
    expect(db.store.invoices['D1'], isNull);
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await expectLater(repo.deleteDraftInvoice('I1'), throwsA(isA<StateError>()));
  });

  test('unconfirmedDpIsNotCountedAsPaid', () async {
    await repo.createInvoiceAtomic(invoice('I1', dp: 300000), [item('I1', 1000)], catatKeCashflow: false);
    expect(paymentsOf('I1'), isEmpty);
    expect(db.store.invoices['I1']!.remainingAmount, closeTo(1000000, 0.01));
  });

  test('paymentOnDiscountedInvoiceCountsAsCashImmediately', () async {
    await repo.saveCompanyProfile(const CompanyProfileEntity(id: 1, thresholdApprovalDiskonPersen: 15));
    await repo.createInvoiceAtomic(invoice('I1', diskon: 20), [item('I1', 1000)]);
    await repo.approveInvoice('I1');
    await repo.recordInvoicePaymentWithProof(invoiceId: 'I1', jumlah: 400000, tanggal: '05/10/2026', metode: 'Transfer Bank Mandiri', buktiPath: 'bukti.jpg', sumberDana: 'Mandiri');
    final cash = kasInvoice('I1').single;
    expect(cash.statusApproval, 'Disetujui');
    expect(cash.sumberDana, 'Mandiri');
    expect(db.store.invoices['I1']!.remainingAmount, closeTo(600000, 0.01));
  });

  test('paymentOnDraftIsRejected', () async {
    await repo.saveDraftInvoice(invoice('D1'), [item('D1', 1000)]);
    await expectLater(repo.recordPayment('D1', 100000, '05/10/2026', 'Kas Tunai', null), throwsA(isA<StateError>()));
    expect(db.store.cashflowTransactions, isEmpty);
  });

  Future<void> hutang(String id, double nominal) =>
      repo.saveHutangPiutang(HutangPiutangEntity(id: id, tipe: 'HUTANG', pihak: 'PT Plastik', nominal: nominal, tanggal: '2026-10-01'));

  test('payingDebtInInstallmentsRecordsCashAndClosesIt', () async {
    await hutang('H1', 1000000);
    await repo.recordHutangPiutangPayment(id: 'H1', jumlah: 400000, tanggal: '2026-10-02', metode: 'Transfer Bank BCA', sumberDana: 'BCA');
    expect(db.store.hutangPiutangs['H1']!.status, 'Belum Lunas');
    final keluar = db.store.cashflowTransactions.values.single;
    expect(keluar.tipe, 'KELUAR');
    expect(keluar.hutangPiutangId, 'H1');
    await expectLater(repo.recordHutangPiutangPayment(id: 'H1', jumlah: 700000, tanggal: '2026-10-03', metode: 'Transfer Bank BCA', sumberDana: 'BCA'), throwsArgumentError);
    await repo.recordHutangPiutangPayment(id: 'H1', jumlah: 600000, tanggal: '2026-10-03', metode: 'Kas Tunai');
    expect(db.store.hutangPiutangs['H1']!.status, 'Lunas');
    final dibayar = db.store.cashflowTransactions.values.where((t) => t.hutangPiutangId == 'H1').fold(0.0, (a, t) => a + t.nominal);
    expect(dibayar, closeTo(1000000, 0.01));
  });

  test('debtCannotBeMarkedPaidOrDeletedWithoutCashTrail', () async {
    await hutang('H1', 500000);
    await expectLater(repo.setHutangPiutangLunas('H1', true), throwsA(isA<StateError>()));
    await repo.recordHutangPiutangPayment(id: 'H1', jumlah: 100000, tanggal: '2026-10-02', metode: 'Kas Tunai');
    await expectLater(repo.deleteHutangPiutang('H1'), throwsA(isA<StateError>()));
    // Menghapus transaksi pembayarannya membuka kembali sisa utang
    await repo.recordHutangPiutangPayment(id: 'H1', jumlah: 400000, tanggal: '2026-10-03', metode: 'Kas Tunai');
    expect(db.store.hutangPiutangs['H1']!.status, 'Lunas');
    await repo.deleteManualCashflow(db.store.cashflowTransactions.values.firstWhere((t) => t.nominal == 400000));
    expect(db.store.hutangPiutangs['H1']!.status, 'Belum Lunas');
  });

  test('internalTransferMovesBalanceWithoutCountingAsExpense', () async {
    await repo.recordInternalTransfer('BCA', 'Mandiri', 2000000, '2026-10-05');
    final txs = db.store.cashflowTransactions.values.toList();
    expect(txs.length, 2);
    expect(txs.singleWhere((t) => t.tipe == 'KELUAR').sumberDana, 'BCA');
    expect(txs.singleWhere((t) => t.tipe == 'MASUK').sumberDana, 'Mandiri');
    expect((await repo.getDashboardMetrics()).totalUangKeluar, closeTo(0, 0.01));
  });

  test('dashboardIgnoresCancelledAndDraftOrders', () async {
    await repo.createInvoiceAtomic(invoice('I1', total: 1000000), [item('I1', 1000)]);
    await repo.cancelInvoice('I1');
    await repo.saveDraftInvoice(invoice('D1', total: 2000000), [item('D1', 1000)]);
    await repo.createInvoiceAtomic(invoice('I3', total: 3000000), [item('I3', 1000)]);
    final m = await repo.getDashboardMetrics();
    expect(m.totalOmset, closeTo(3000000, 0.01));
    expect(m.totalPiutang, closeTo(3000000, 0.01));
  });

  test('editingProductCannotChangeStock', () async {
    final cup = db.store.products['CUP']!;
    await repo.saveProduct(cup.copyWith(namaBarang: 'Cup 16oz Baru', stockQty: 99999), isNew: false);
    final after = db.store.products['CUP']!;
    expect(after.namaBarang, 'Cup 16oz Baru');
    expect(after.stockQty, 5000);
  });

  test('newProductWithUsedCodeIsRejected', () async {
    await expectLater(repo.saveProduct(const ProductEntity(kodeBarang: 'CUP', namaBarang: 'Barang lain', stockQty: 1), isNew: true),
        throwsA(isA<StateError>().having((e) => e.message, 'pesan', contains('sudah dipakai'))));
    expect(db.store.products['CUP']!.namaBarang, 'Cup 16oz');
    expect(stock('CUP'), 5000);
  });

  test('newProductOpeningStockGetsFifoBatchAndOwnType', () async {
    await repo.saveProduct(const ProductEntity(kodeBarang: 'NEW', namaBarang: 'Cup 22oz', stockQty: 2000, hargaBeli: 120), isNew: true);
    expect(repo.getStockMovementsByProduct('NEW').single.tipe, 'STOK_AWAL');
    final batch = repo.getBatchesForProduct('NEW').single;
    expect(batch.qtyTersisa, 2000);
    expect(batch.hargaBeliPabrik, closeTo(120, 0.001));
  });

  test('productWithHistoryIsArchivedNotDeleted', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000, kode: 'LID-BENING')]);
    await kirim('I1');
    // stok masih ada -> harus dinolkan dulu
    await expectLater(repo.deleteProduct(db.store.products['LID-BENING']!), throwsA(isA<StateError>()));
    await repo.performStockOpname('LID-BENING', 0);
    expect(await repo.deleteProduct(db.store.products['LID-BENING']!), isTrue);
    expect(db.store.products['LID-BENING']!.isArchived, isTrue);
    expect(db.stockMovements.where((m) => m.invoiceId == 'I1'), isNotEmpty);
    expect(repo.getAllProducts().any((p) => p.kodeBarang == 'LID-BENING'), isFalse);
    await repo.restoreProduct('LID-BENING');
    expect(db.store.products['LID-BENING']!.isArchived, isFalse);
  });

  test('productWithoutHistoryIsReallyDeleted', () async {
    await repo.saveProduct(const ProductEntity(kodeBarang: 'TYPO', namaBarang: 'Salah input'), isNew: true);
    expect(await repo.deleteProduct(db.store.products['TYPO']!), isFalse);
    expect(db.store.products['TYPO'], isNull);
  });

  test('customerReturnOnPaidOrderBecomesCustomerCredit', () async {
    // Pesanan 1000 pcs x Rp1000 diskon 10% = Rp900.000, lunas
    await repo.createInvoiceAtomic(invoice('I1', total: 900000, diskon: 10), [item('I1', 1000)]);
    await kirim('I1');
    await repo.recordInvoicePaymentWithProof(invoiceId: 'I1', jumlah: 900000, tanggal: '2026-10-02', metode: 'Transfer Bank BCA', buktiPath: 'bukti.jpg');
    await repo.saveReturBarang(const ReturBarangEntity(id: 'R1', kodeBarang: 'CUP', qty: 100, tanggal: '2026-10-03', alasan: 'Penyok', invoiceIdAsal: 'I1', status: 'Selesai', bisaDijual: true));
    expect(stock('CUP'), 4100);
    expect(repo.getStockMovementsByProduct('CUP').firstWhere((m) => m.referensi.startsWith('Retur')).tipe, 'RETUR_MASUK');
    // Kredit = 100 x 1000 x 90% = 90.000 -> tagihan turun, kelebihan bayar jadi utang ke customer
    expect(db.store.invoices['I1']!.totalAkhir, closeTo(810000, 0.01));
    final kredit = db.store.hutangPiutangs['HTG-RETUR-R1']!;
    expect(kredit.tipe, 'HUTANG');
    expect(kredit.nominal, closeTo(90000, 0.01));
  });

  test('returnFinishedLaterHasSameEffectAndIsFinal', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    await repo.saveReturBarang(const ReturBarangEntity(id: 'R1', kodeBarang: 'CUP', qty: 100, tanggal: '2026-10-03', alasan: 'Salah warna', invoiceIdAsal: 'I1', status: 'Diproses', bisaDijual: true));
    expect(stock('CUP'), 4000);
    await repo.updateReturStatus('R1', 'Selesai');
    expect(stock('CUP'), 4100);
    expect(db.store.invoices['I1']!.totalAkhir, closeTo(900000, 0.01));
    await expectLater(repo.updateReturStatus('R1', 'Diproses'), throwsA(isA<StateError>()));
    await expectLater(repo.deleteReturBarang(db.store.returBarangs['R1']!), throwsA(isA<StateError>()));
  });

  test('receivingGoodsFromPoCountsStockAndDebtOnce', () async {
    const po = PurchaseOrderEntity(id: 'PO1', nomorPO: 'PO/IPL/2610/001', supplierId: 'SUP1', tanggalPesan: '2026-10-01', totalHarga: 1000000);
    await repo.createPurchaseOrder(po, const [PurchaseOrderItemEntity(id: 'POI1', poId: 'PO1', kodeBarang: 'CUP', namaBarang: 'Cup', qty: 10000, hargaSatuan: 100, subtotal: 1000000)]);
    // PO saja belum boleh membuat utang
    expect(db.store.hutangPiutangs, isEmpty);
    // Barang Masuk menarik PO: stok +9.500 (500 reject QC), lalu PO ditutup
    await repo.restockManual(kodeBarang: 'CUP', qty: 9500, tanggal: '2026-10-05', catatan: 'Tarik PO', hargaSatuan: 100);
    await repo.markPOReceived('PO1');
    expect(stock('CUP'), 5000 + 9500);
    expect(db.store.purchaseOrders['PO1']!.status, 'Diterima');
  });

  test('receivingLegacyPoRemovesItsUnpaidOrderTimeDebt', () async {
    db.store.purchaseOrders['PO2'] = const PurchaseOrderEntity(id: 'PO2', nomorPO: 'PO/IPL/2610/002', supplierId: 'SUP1', tanggalPesan: '2026-09-01', totalHarga: 500000);
    await repo.saveHutangPiutang(const HutangPiutangEntity(id: 'HTG-PO-PO2', tipe: 'HUTANG', pihak: 'Pabrik', nominal: 500000, tanggal: '2026-09-01'));
    await repo.markPOReceived('PO2');
    expect(db.store.hutangPiutangs['HTG-PO-PO2'], isNull);
  });

  test('selisih faktur supplier mengubah modal batch dan HPP; Pembelian belum ditagih tetap 0', () async {
    db.stockBatches.clear();
    await repo.restockManual(kodeBarang: 'CUP', qty: 1000, tanggal: '2026-10-01', hargaSatuan: 100, catatan: 'Restock Masuk | Ref: PO-77');
    final h = await repo.recordSupplierDebtOnReceipt('Pabrik A', 100000, '2026-10-01', 'PO-77', 'PO77');
    // 400 pcs keluar dulu (FIFO dari batch PO-77)
    await repo.consumeStockFifo('CUP', 400);
    await repo.completeSupplierInvoice(h.id, 'F-1', '2026-10-03', biayaTambahan: 15000, potongan: 5000); // selisih +10 rb = Rp 10/pcs
    final b = db.stockBatches.singleWhere((x) => x.noPoPabrik == 'PO-77');
    expect(b.hargaBeliPabrik, closeTo(110, 0.001));
    final mutasi = db.stockMovements.where((m) => m.tipe == tipeSelisihHarga).toList();
    expect(mutasi.every((m) => m.qty == 0), isTrue);
    expect(mutasi.singleWhere((m) => m.kategoriKeluarManual == null).hargaSatuan, closeTo(6000, 0.01)); // 600 pcs sisa
    expect(mutasi.singleWhere((m) => m.kategoriKeluarManual == selisihSudahKeluar).hargaSatuan, closeTo(4000, 0.01)); // 400 keluar
    await repo.postingJurnal(Formatters.getCurrentDateStr());
    expect(saldoJurnal()[Akun.PEMBELIAN_BELUM_DITAGIH] ?? 0, closeTo(0, 0.01));
    expect(stock('CUP'), 6000); // jumlah stok tidak berubah
  });

  test('supplierDebtWaitsForInvoiceThenUsesInvoiceDateAndTerms', () async {
    await repo.saveSupplier(const SupplierEntity(id: 'S1', nama: 'CV Plastik Jaya', alamat: '', terminHari: 30));
    final h = await repo.recordSupplierDebtOnReceipt('CV Plastik Jaya', 2850000, '2026-10-15', 'PO/IPL/2610/004', 'PO1');
    final saved = db.store.hutangPiutangs[h.id]!;
    expect(saved.statusFaktur, 'MENUNGGU');
    expect(saved.jatuhTempo, '2026-11-14');
    await repo.completeSupplierInvoice(h.id, 'INV-PJ/118', '2026-10-18', biayaTambahan: 75000);
    final done = db.store.hutangPiutangs[h.id]!;
    expect(done.statusFaktur, 'TERBIT');
    expect(done.nominal, closeTo(2925000, 0.01));
    expect(done.jatuhTempo, '2026-11-17');
    await expectLater(repo.completeSupplierInvoice(h.id, 'X', '2026-10-19'), throwsArgumentError);
  });

  test('stockLeavesOnlyWhenTheDeliveryDepartsLikeOdoo', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000, warnaTutup: 'BENING', qtyTutup: 1000)]);
    expect(stock('CUP'), 5000);
    expect(await repo.stokDipesan(), {'CUP': 1000, 'LID-BENING': 1000});
    await repo.postingJurnal('2026-10-01');
    expect(saldoJurnal()[Akun.PENJUALAN] ?? 0, closeTo(0, 0.01)); // belum dikirim: belum ada penjualan
    expect(await repo.keluarkanStokTerkirim('2026-10-02'), 0); // kurir belum diisi: belum berangkat
    await kirim('I1', '2026-10-02');
    expect(stock('CUP'), 4000);
    expect(stock('LID-BENING'), 4000);
    expect(await repo.stokDipesan(), isEmpty);
    expect(db.store.invoices['I1']!.tanggalKirim, '2026-10-02');
    expect(await repo.keluarkanStokTerkirim('2026-10-03'), 0); // tidak dipotong dua kali
    await repo.postingJurnal('2026-10-03');
    expect(saldoJurnal()[Akun.PENJUALAN] ?? 0, closeTo(-1000000, 0.01));
    expect(db.store.jurnals.values.where((j) => j.kunci.startsWith('INV-')).every((j) => j.tanggal == '2026-10-02'), isTrue);
  });

  test('tugas defisit lama yang dibuka lagi menarik stok PRODUKSI lamanya sekali saja', () async {
    const t = ProductionTaskEntity(id: 'T1', nomorTask: 'PRD-1', kodeBarang: 'CUP', namaBarang: 'Cup', qtyTarget: 1000, deadlineTanggal: '2026-10-05', isAutoMTO: true, status: 'Selesai');
    db.store.productionTasks['T1'] = t;
    db.taskInvoiceRefs.add(ProductionTaskInvoiceCrossRef(taskId: 'T1', invoiceId: 'I9', qtyDefisit: 300));
    // Data lama: dulu stok +300 saat selesai
    db.stockMovements.add(StockMovementEntity(id: db.nextMovementId(), tanggal: '2026-10-05', kodeBarang: 'CUP', tipe: 'PRODUKSI', qty: 300, referensi: 'Produksi PRD-1', saldoSetelah: 5000));
    await repo.updateProductionTaskStatus('T1', 'Proses');
    expect(stock('CUP'), 4700);
    await repo.updateProductionTaskStatus('T1', 'Selesai');
    expect(stock('CUP'), 4700); // tidak menambah lagi
    await repo.updateProductionTaskStatus('T1', 'Proses');
    expect(stock('CUP'), 4700); // tidak menarik dua kali
  });

  test('retur ke supplier memotong hutang pembelian, sisanya jadi piutang; GRNI tetap 0', () async {
    db.stockBatches.clear();
    await repo.restockManual(kodeBarang: 'CUP', qty: 1000, tanggal: '2026-10-01', hargaSatuan: 100, catatan: 'Ref: PO1');
    final h = await repo.recordSupplierDebtOnReceipt('Pabrik A', 100000, '2026-10-01', 'PO1', 'PO1');
    // Batch tertua dari stok awal tidak ada (dibersihkan), jadi modal retur = batch PO1 Rp 100
    final nilai = await repo.returKeSupplier(kodeBarang: 'CUP', qty: 200, supplier: 'pabrik a', alasan: 'Cacat');
    expect(nilai, closeTo(20000, 0.01));
    expect(db.store.hutangPiutangs[h.id]!.nominal, closeTo(100000, 0.01), reason: 'nominal hutang asli tidak diubah');
    expect(repo.sisaHutangPiutang(db.store.hutangPiutangs[h.id]!), closeTo(80000, 0.01));
    final notaKredit = db.store.hutangPiutangs.values.firstWhere((x) => x.id.startsWith('HTG-RETURSUP-'));
    expect(notaKredit.nominal, closeTo(-20000, 0.01));
    expect(notaKredit.poId, 'PO1');
    // Hutang tinggal 80 rb: retur 800 pcs (80 rb) melunasinya, belum ada piutang
    await repo.returKeSupplier(kodeBarang: 'CUP', qty: 800, supplier: 'Pabrik A', alasan: 'Cacat');
    expect(repo.sisaHutangPiutang(db.store.hutangPiutangs[h.id]!), closeTo(0, 0.01));
    expect(db.store.hutangPiutangs[h.id]!.status, 'Lunas');
    expect(db.store.hutangPiutangs.keys.where((k) => k.startsWith(prefixPiutangReturSupplier)), isEmpty);
    // Hutang sudah habis: retur 100 pcs lagi (modal Rp 100) jadi piutang ke supplier 10 rb
    await repo.returKeSupplier(kodeBarang: 'CUP', qty: 100, supplier: 'Pabrik A', alasan: 'Cacat');
    final piutang = db.store.hutangPiutangs.values.singleWhere((x) => x.id.startsWith(prefixPiutangReturSupplier));
    expect(piutang.tipe, 'PIUTANG');
    expect(piutang.pihak, 'Pabrik A');
    expect(piutang.nominal, closeTo(10000, 0.01));
    await repo.postingJurnal(Formatters.getCurrentDateStr());
    expect(saldoJurnal()[Akun.PEMBELIAN_BELUM_DITAGIH] ?? 0, closeTo(0, 0.01));
    await expectLater(repo.returKeSupplier(kodeBarang: 'CUP', qty: 1, supplier: ' ', alasan: 'x'), throwsArgumentError);
  });

  test('retur ke supplier memotong batch FIFO tertua dengan modal batch', () async {
    db.stockBatches.add(const StockBatchEntity(id: 'B1', kodeBarang: 'CUP', noPoPabrik: 'PO-1', tanggalMasuk: 1, qtyMasuk: 300, qtyTersisa: 300, hargaBeliPabrik: 90));
    db.stockBatches.add(const StockBatchEntity(id: 'B2', kodeBarang: 'CUP', noPoPabrik: 'PO-2', tanggalMasuk: 2, qtyMasuk: 4700, qtyTersisa: 4700, hargaBeliPabrik: 110));
    await repo.recordReturBarang(kodeBarang: 'CUP', qty: 200, isCustomerRetur: false, alasan: 'Reject pabrik');
    expect(stock('CUP'), 4800);
    expect(db.stockBatches.singleWhere((b) => b.id == 'B1').qtyTersisa, 100);
    expect(db.stockMovements.last.hargaSatuan, closeTo(90, 0.001));
    await repo.recordReturBarang(kodeBarang: 'CUP', qty: 50, isCustomerRetur: true, alasan: 'Balik');
    expect(db.stockBatches.where((b) => b.kodeBarang == 'CUP').fold<int>(0, (s, b) => s + b.qtyTersisa), 4850);
  });

  test('invoice dari HP lain dengan sisa tagihan lama diselaraskan dengan pembayaran di HP ini', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    final versiHpLain = db.store.invoices['I1']!; // sisa 1 jt, belum tahu pembayaran
    await repo.recordPayment('I1', 300000, '2026-10-05', 'Kas Tunai', null);
    db.store.upsertInvoice(versiHpLain); // HP lain menulis ulang invoice
    expect(db.store.invoices['I1']!.remainingAmount, closeTo(700000, 0.01));
    expect(db.store.invoices['I1']!.statusPesanan, 'DP');
    // Pembayaran dari HP lain masuk sesudah invoice-nya
    db.store.upsertPayment(const PaymentEntity(id: 'P-LAIN', invoiceId: 'I1', tanggal: '2026-10-06', jumlah: 700000, metode: 'Kas Tunai'));
    expect(db.store.invoices['I1']!.remainingAmount, closeTo(0, 0.01));
    expect(db.store.invoices['I1']!.statusPesanan, 'Lunas');
  });

  test('pembayaran & refund tidak menimpa status Siap Kirim / Dikirim', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    db.store.invoices['I1'] = db.store.invoices['I1']!.copyWith(statusPesanan: 'Siap Kirim');
    await repo.recordPayment('I1', 300000, '2026-10-05', 'Kas Tunai', null);
    expect(db.store.invoices['I1']!.statusPesanan, 'Siap Kirim');
    expect(db.store.invoices['I1']!.remainingAmount, closeTo(700000, 0.01));
    db.store.invoices['I1'] = db.store.invoices['I1']!.copyWith(statusPesanan: 'Dikirim');
    await repo.recordInvoiceRefund(invoiceId: 'I1', jumlah: 100000, tanggal: '2026-10-06', metode: 'Kas Tunai');
    expect(db.store.invoices['I1']!.statusPesanan, 'Dikirim');
    expect(statusSetelahBayar('DP', sisa: 0, dibayar: 1000), 'Lunas');
    expect(statusSetelahBayar('Diproses', sisa: 500, dibayar: 500), 'DP');
  });

  test('reservasi tutup bundel memakai tutup pilihan (pairedKodeBarang)', () async {
    db.store.products['LID-X'] = const ProductEntity(kodeBarang: 'LID-X', namaBarang: 'Tutup Dome 95', kategori: 'TUTUP', warna: 'HITAM', stockQty: 5000, hargaBeli: 60);
    // Layar buat invoice mengisi warnaTutup dengan NAMA tutup, bukan warnanya.
    final body = item('I1', 1000, warnaTutup: 'Tutup Dome 95', qtyTutup: 1000).copyWith(pairedKodeBarang: 'LID-X');
    await repo.createInvoiceAtomic(invoice('I1'), [body]);
    expect(await repo.stokDipesan(), {'CUP': 1000, 'LID-X': 1000});
  });

  test('cancelBeforeShippingOnlyScrapsPrintedCups', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await repo.cancelInvoice('I1', qtyDisablon: {'CUP': 300});
    expect(stock('CUP'), 4700); // 700 sisanya tidak pernah keluar
    expect(db.stockMovements.where((m) => m.invoiceId == 'I1').singleWhere((m) => m.tipe == 'SCRAP').qty, 300);
    expect(await repo.stokDipesan(), isEmpty);
  });

  test('returnBeforeShippingIsRefused', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await expectLater(
      repo.saveReturBarang(const ReturBarangEntity(id: 'R1', kodeBarang: 'CUP', qty: 100, tanggal: '2026-10-03', alasan: 'Salah', invoiceIdAsal: 'I1', status: 'Selesai')),
      throwsA(isA<StateError>()),
    );
    expect(stock('CUP'), 5000);
  });

  test('approvedWithoutOwnerApprovalIsFlagged', () async {
    // Margin aman: disetujui otomatis, tidak perlu tanda ACC
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    // Margin 4,8% tapi tersimpan "Disetujui" tanpa ACC (misal dari aplikasi lama / dimanipulasi)
    final murah = item('I2', 2000).copyWith(hargaSatuan: 105, subtotal: 2000 * 105, totalModalPerPcs: 100);
    db.store.invoices['I2'] = invoice('I2', total: murah.subtotal).copyWith(statusApproval: 'Disetujui');
    db.store.invoiceItems[murah.id] = murah;
    expect((await repo.perluTindakan('2026-10-01')).singleWhere((t) => t.judul == 'Disetujui tanpa ACC Owner').jumlah, 1);
    // Pesanan margin rendah yang lewat ACC Owner tidak ditandai
    final murah3 = item('I3', 2000).copyWith(hargaSatuan: 105, subtotal: 2000 * 105);
    await repo.createInvoiceAtomic(invoice('I3', total: murah3.subtotal), [murah3]);
    await repo.approveInvoice('I3');
    expect(db.store.invoices['I3']!.accOwner, isTrue);
    expect((await repo.perluTindakan('2026-10-01')).singleWhere((t) => t.judul == 'Disetujui tanpa ACC Owner').jumlah, 1);
  });

  test('customerCreditFollowsTheCustomerNotTheName', () async {
    // Dua toko bernama sama: kredit retur toko C1 tidak boleh dipakai toko C2
    db.store.customers['C2'] = const CustomerEntity(id: 'C2', namaCustomer: 'Toko A', alamat: '', bolehTanpaDp: true);
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1');
    await repo.recordInvoicePaymentWithProof(invoiceId: 'I1', jumlah: 1000000, tanggal: '2026-10-02', metode: 'Transfer Bank BCA', buktiPath: 'bukti.jpg');
    await repo.saveReturBarang(const ReturBarangEntity(id: 'R1', kodeBarang: 'CUP', qty: 100, tanggal: '2026-10-03', alasan: 'Penyok', invoiceIdAsal: 'I1', status: 'Selesai', bisaDijual: true));
    expect(await repo.kreditReturCustomer('C1'), closeTo(100000, 0.01));
    expect(await repo.kreditReturCustomer('C2'), closeTo(0, 0.01));
  });

  test('agedReceivablesGroupByDaysOverdue', () async {
    const hari = 24 * 60 * 60 * 1000;
    final sekarang = DateTime(2026, 12, 31).millisecondsSinceEpoch;
    // I1 jatuh tempo 45 hari lalu, I2 10 hari lalu, I3 belum jatuh tempo, I4 belum dikirim (bukan piutang)
    for (final (id, mundur) in [('I1', 45), ('I2', 10), ('I3', -5), ('I4', 90)]) {
      await repo.createInvoiceAtomic(invoice(id).copyWith(dueDate: sekarang - mundur * hari), [item(id, 1000)]);
      if (id != 'I4') await kirim(id, '2026-10-01');
    }
    await repo.recordInvoicePaymentWithProof(invoiceId: 'I2', jumlah: 400000, tanggal: '2026-12-01', metode: 'Kas Tunai');
    final c = (await repo.umurPiutang('2026-12-31')).single;
    expect(c.hariTerlamaTelat, 45);
    expect(c.telat31sd60, closeTo(1000000, 0.01));
    expect(c.telat1sd30, closeTo(600000, 0.01));
    expect(c.belumJatuhTempo, closeTo(1000000, 0.01));
    expect(c.telatLebih60, closeTo(0, 0.01));
    expect(c.tagihan.length, 3);
  });

  test('importedBankStatementMatchesTransfersOnceAndSkipsCash', () async {
    db.store.cashflowTransactions['T1'] = const CashflowTransactionEntity(id: 'T1', tanggal: '01/10/2026', nominal: 1250000, kategori: 'Penjualan', tipe: 'MASUK', metodePembayaran: 'Transfer Bank', keterangan: 'Pelunasan Kopi Senja', statusApproval: 'Disetujui');
    db.store.cashflowTransactions['T2'] = const CashflowTransactionEntity(id: 'T2', tanggal: '2026-10-02', nominal: 15000, kategori: 'Operasional', tipe: 'KELUAR', metodePembayaran: 'Kas Tunai', keterangan: 'Parkir', statusApproval: 'Disetujui');
    const baris = [
      BarisMutasiBank(tanggal: '2026-10-01', nominal: 1250000, masuk: true, keterangan: 'TRSF KOPI SENJA'),
      BarisMutasiBank(tanggal: '2026-10-02', nominal: 15000, masuk: false, keterangan: 'BIAYA ADM'),
    ];
    expect(await repo.imporMutasiBank(baris), 2);
    expect(await repo.imporMutasiBank(baris), 0); // impor ulang file yang sama tidak dobel
    final m = {for (final x in repo.getAllBankMutations()) x.nominal: x};
    expect(m[1250000.0]!.matchedTransactionId, 'T1'); // tanggal beda format tetap cocok
    expect(m[15000.0]!.isMatched, isFalse); // kas tunai tidak lewat rekening
  });

  test('hppComesFromCustomerThenStandardAndCupCostAlwaysFromStock', () async {
    // Stok: cup Rp100, tutup Rp50. Resep standar (lama) dengan modal cup ketik Rp400 -> diabaikan, pakai stok
    db.store.productBoms['CUP'] = const ProductBomEntity(kodeBarang: 'CUP', modalCup: 400, modalSablon: 35, feeMarketing: 20, totalHpp: 455);
    final standar = await repo.rincianHpp('C1', 'CUP');
    expect(standar.sumber, 'Standar');
    expect(standar.total, closeTo(155, 0.01)); // 100 + 35 + 20
    await repo.simpanHppCustomer(HppCustomerEntity(
      customerId: 'C1',
      kodeBarang: 'CUP',
      kodeTutup: 'LID-BENING',
      modalSablon: 70,
      ongkirKirim: 10,
      diskon: 5,
      hargaJual: 400,
      catatan: BomPillarHelper.encodeCustomPillars('', const [CustomBomPillar('Dus master', 15)]),
    ));
    final khusus = await repo.rincianHpp('C1', 'CUP');
    expect(khusus.sumber, 'Customer');
    expect(khusus.total, closeTo(250, 0.01)); // 100 cup + 50 tutup + 70 sablon + 10 ongkir + 15 dus + 5 diskon (aturan owner)
    expect(khusus.marginPersen, closeTo(37.5, 0.01));
    expect(await repo.getCustomerPriceForProduct('C1', 'CUP'), closeTo(400, 0.01)); // harga jual khusus jadi harga default
    expect((await repo.rincianHpp('C9', 'LID-BENING')).sumber, 'Stok');
    expect(await repo.salinHppCustomer('C1', 'C2'), 1);
    expect((await repo.rincianHpp('C2', 'CUP')).sumber, 'Customer');
  });

  test('recipeNoLongerOverwritesStockCostAndOldDataIsRepaired', () async {
    await repo.simpanHppStandar('CUP', 0, 35, 20, 10, 0, null);
    expect(db.store.products['CUP']!.hargaBeli, closeTo(100, 0.01)); // stok tetap harga cup asli
    // Data lama: harga beli tertimpa total HPP 455 dari resep dengan modal cup 400
    db.store.productBoms['CUP'] = const ProductBomEntity(kodeBarang: 'CUP', modalCup: 400, modalSablon: 35, feeMarketing: 20, totalHpp: 455);
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(hargaBeli: 455, hargaJual: 0);
    expect(await repo.perbaikiModalTercampur(), 1);
    expect(db.store.products['CUP']!.hargaBeli, closeTo(400, 0.01));
    expect(await repo.perbaikiModalTercampur(), 0); // tidak diulang
  });

  test('orderSnapshotsTheCustomersOwnHpp', () async {
    await repo.simpanHppCustomer(const HppCustomerEntity(customerId: 'C1', kodeBarang: 'CUP', modalSablon: 70, hargaJual: 1000));
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    final it1 = itemsOf('I1').single;
    expect(it1.modalSablon, closeTo(70, 0.01));
    expect(it1.totalModalPerPcs, closeTo(170, 0.01));
  });

  test('salesAnalysisPerCustomer', () async {
    db.store.customers['C2'] = const CustomerEntity(id: 'C2', namaCustomer: 'Toko B', alamat: '', bolehTanpaDp: true);
    await repo.createInvoiceAtomic(invoice('I1').copyWith(tanggal: '2026-10-01'), [item('I1', 1000)]);
    await kirim('I1', '2026-10-01');
    await repo.recordInvoicePaymentWithProof(invoiceId: 'I1', jumlah: 1000000, tanggal: '2026-10-11', metode: 'Kas Tunai');
    await repo.createInvoiceAtomic(invoice('I2').copyWith(tanggal: '2026-10-05', customerId: 'C2', totalAkhir: 500000, subtotal: 500000),
        [item('I2', 1000).copyWith(hargaSatuan: 500, subtotal: 500000)]);
    final a = await repo.analisisCustomer('2026-10-01', '2026-10-31');
    expect(a.map((x) => x.customerId), ['C1', 'C2']); // laba terbesar dulu
    final c1 = a.first;
    expect(c1.omzet, closeTo(1000000, 0.01));
    expect(c1.rataHariBayar, closeTo(10, 0.01)); // dikirim 1 Okt, lunas 11 Okt
    expect(c1.piutang, closeTo(0, 0.01));
    expect(a[1].piutang, closeTo(500000, 0.01));
  });

  test('monthlyStockCountReminderClearsAfterASession', () async {
    final bulanIni = Formatters.getCurrentDateStr().substring(0, 7); // log sesi memakai tanggal hari ini
    expect((await repo.perluTindakan('$bulanIni-10')).where((t) => t.judul == 'Stok opname bulan ini'), isEmpty); // belum tanggal 25
    expect((await repo.perluTindakan('$bulanIni-28')).any((t) => t.judul == 'Stok opname bulan ini'), isTrue);
    await repo.terapkanSesiOpname({'CUP': 5000}, 'Opname'); // semua cocok, tetap tercatat
    expect((await repo.perluTindakan('$bulanIni-28')).where((t) => t.judul == 'Stok opname bulan ini'), isEmpty);
  });

  test('productionMaterialUsageGoesToCostOfGoods', () async {
    db.store.products['CAT-MERAH'] = const ProductEntity(kodeBarang: 'CAT-MERAH', namaBarang: 'Cat sablon merah', kategori: 'Bahan Produksi', unit: 'KG', stockQty: 0, hargaBeli: 80000);
    await repo.recordManualStockMovement(kodeBarang: 'CAT-MERAH', qty: 10, tipe: 'MASUK', referensi: 'PO-CAT', hargaSatuan: 80000); // beli 10 kg -> persediaan
    await repo.catatPemakaianBahan('CAT-MERAH', 2, 'Pesanan Kopi Senja');
    await repo.performStockOpname('CAT-MERAH', 7); // hitung fisik: 1 kg lagi terpakai
    expect(stock('CAT-MERAH'), 7);
    await repo.postingJurnal('2026-10-31');
    final s = saldoJurnal();
    expect(s[Akun.HPP] ?? 0, closeTo(240000, 0.01)); // 3 kg x 80.000 jadi biaya produksi
    expect(s[Akun.KERUGIAN_PERSEDIAAN] ?? 0, closeTo(0, 0.01)); // bukan barang hilang
    await expectLater(repo.catatPemakaianBahan('CUP', 1, null), throwsArgumentError); // cup bukan bahan
  });

  test('purchaseMatchingFlagsShortDeliveryAndInvoiceDifference', () async {
    // DAO Kotlin mengisi createdAt = sekarang (nilai bawaan entity)
    db.store.purchaseOrders['PO-1'] = PurchaseOrderEntity(id: 'PO-1', nomorPO: 'PO/0001', supplierId: 'Pabrik A', tanggalPesan: '2026-10-01', status: 'Diterima', createdAt: DateTime.now().millisecondsSinceEpoch);
    db.store.purchaseOrderItems['POI-1'] = const PurchaseOrderItemEntity(id: 'POI-1', poId: 'PO-1', kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qty: 1000, hargaSatuan: 100, subtotal: 100000);
    // Barang Masuk yang menarik PO: hanya 900 pcs datang
    await repo.recordManualStockMovement(kodeBarang: 'CUP', qty: 900, tipe: 'MASUK', referensi: 'Restock Manual', catatan: 'Restock Masuk | Supplier: Pabrik A | Ref: PO/0001', hargaSatuan: 100);
    final utang = await repo.recordSupplierDebtOnReceipt('Pabrik A', 90000, '2026-10-02', 'PO/0001', 'PO-1');
    await repo.completeSupplierInvoice(utang.id, 'F-77', '2026-10-03', biayaTambahan: 10000); // faktur ditagih 100.000
    final s = (await repo.cocokPembelian()).single;
    expect(s.nomorPO, 'PO/0001');
    expect(s.masalah.any((m) => m.contains('dipesan 1.000') && m.contains('diterima 900')), isTrue);
    expect(s.masalah.any((m) => m.startsWith('Faktur')), isTrue);
    expect((await repo.perluTindakan('2026-10-05')).singleWhere((t) => t.judul == 'Pembelian tidak cocok').jumlah, 1);
  });

  test('slowMovingStockListsIdleGoods', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    await kirim('I1', '2026-10-01'); // cup keluar hari ini (tanggal mutasi = hari ini)
    final lambat = await repo.stokLambatLaku(60, Formatters.getCurrentDateStr());
    expect(lambat.map((l) => l.kodeBarang), ['LID-BENING']); // tutup tidak pernah keluar
    expect(lambat.single.nilai, closeTo(250000, 0.01)); // 5.000 x 50
    expect(lambat.single.hariDiam, isNull);
  });

  test('finishedProductionConsumesRecipeMaterialsLikeOdooBom', () async {
    // Cat dalam gram: Rp 80/gram, 0,25 gram per cup
    db.store.products['CAT'] = const ProductEntity(kodeBarang: 'CAT', namaBarang: 'Cat sablon', kategori: 'Bahan Produksi', unit: 'GRAM', stockQty: 0, hargaBeli: 80);
    await repo.recordManualStockMovement(kodeBarang: 'CAT', qty: 1000, tipe: 'MASUK', referensi: 'PO-CAT', hargaSatuan: 80);
    final resep = BomPillarHelper.encodeCustomPillars('', const [], const [BahanResep('CAT', 0.25)]);
    await repo.simpanHppCustomer(HppCustomerEntity(customerId: 'C1', kodeBarang: 'CUP', modalSablon: 35, catatan: resep));
    expect((await repo.rincianHpp('C1', 'CUP')).bahan, closeTo(20, 0.01)); // 0,25 x 80
    expect((await repo.rincianHpp('C1', 'CUP')).total, closeTo(155, 0.01)); // cup 100 + sablon 35 + cat 20
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    final task = repo.getActiveProductionTasks().single;
    await repo.updateProductionTaskStatus(task.id, 'Selesai');
    expect(stock('CAT'), 750); // 1000 pcs x 0,25 g
    await repo.postingJurnal('2026-10-31');
    expect(saldoJurnal()[Akun.HPP] ?? 0, closeTo(20000, 0.01)); // cat masuk HPP (pesanan belum dikirim)
    expect((await repo.labaPesanan('I1'))!.hppBarang - 1000 * 100.0, closeTo(20000, 0.01));
    await repo.updateProductionTaskStatus(task.id, 'Proses'); // dibuka lagi -> cat kembali
    expect(stock('CAT'), 1000);
    await repo.updateProductionTaskStatus(task.id, 'Selesai'); // selesai lagi -> dipotong sekali
    expect(stock('CAT'), 750);
  });

  test('suggestedPriceFromTargetMarginAndWarningWhenCostRises', () async {
    // HPP = cup 100 + sablon 35 = 135; target bawaan 20% -> 135 / 0,8 = 168,75 -> dibulatkan ke atas per Rp5 = 170
    await repo.simpanHppCustomer(const HppCustomerEntity(customerId: 'C1', kodeBarang: 'CUP', modalSablon: 35, hargaJual: 170));
    final r = await repo.rincianHpp('C1', 'CUP');
    expect(r.hargaSaran, closeTo(170, 0.01));
    expect(r.dibawahTarget, isFalse);
    expect((await repo.perluTindakan('2026-10-01')).where((t) => t.judul == 'Harga customer di bawah target margin'), isEmpty);
    // Harga beli cup naik ke 120 -> margin harga lama turun di bawah 20%
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(hargaBeli: 120, hargaJual: 0);
    final naik = await repo.rincianHpp('C1', 'CUP');
    expect(naik.dibawahTarget, isTrue);
    expect(naik.hargaSaran, closeTo(195, 0.01)); // 155 / 0,8 = 193,75 -> 195
    expect((await repo.perluTindakan('2026-10-01')).singleWhere((t) => t.judul == 'Harga customer di bawah target margin').jumlah, 1);
    // Target khusus customer 10%
    await repo.simpanHppCustomer(db.store.hppCustomers['C1|CUP']!.copyWith(targetMargin: 10));
    expect((await repo.rincianHpp('C1', 'CUP')).hargaSaran, closeTo(175, 0.01)); // 155 / 0,9 = 172,2 -> 175
  });

  test('productionScheduleCountsHoursAndChecksNewOrder', () async {
    // Mekanika jadwal tanpa jeda kirim ekspedisi (jeda kirim diuji di jadwal_hari_kirim_test.dart).
    await repo.saveCompanyProfile((db.store.companyProfile ?? const CompanyProfileEntity()).copyWith(hariKirim: 0));
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 3000)]);
    final t1 = repo.getActiveProductionTasks().single;
    expect(t1.logoBaru, isTrue); // customer belum pernah produksi -> screening logo baru 2 jam
    final rabu = LocalDate.parse('2026-10-21');
    expect(repo.susunJadwal([t1], db.store.companyProfile, rabu).untuk(t1.id)!.jam, closeTo(5, 1e-9));
    // Owner 2026-10-28: kerja 09-17, istirahat 12-13 = 7 jam/hari.
    // Order baru 8.000 pcs deadline Kamis 17:00: 2 + 8 = 10 jam. Rabu sisa 2 jam + Kamis 7 jam = 9 -> kurang 1 jam, selesai Jumat.
    final cek = await repo.cekJadwalPesanan([('Cup 16oz', 8000)], 'C1', '2026-10-22', dari: rabu);
    expect(cek.jamPesanan, closeTo(10, 1e-9));
    expect(cek.selesai, LocalDate.parse('2026-10-23'));
    expect(cek.telat, isTrue);
    expect(cek.jamKurang, closeTo(1, 1e-9));
    await repo.aturJamKerjaTanggal(rabu, 12); // lembur Rabu: 7 jam untuk order baru + 3 jam Kamis -> selesai Kamis 12:00
    expect((await repo.cekJadwalPesanan([('Cup 16oz', 8000)], 'C1', '2026-10-22', dari: rabu)).telat, isFalse);
    await repo.updateProductionTaskStatus(t1.id, 'Selesai');
    expect(await repo.logoBaruBawaan('C1'), isFalse); // screen customer sudah ada
  });

  test('makingATaskUrgentShowsWhichOrdersBecomeLate', () async {
    // Mekanika jadwal tanpa jeda kirim ekspedisi (jeda kirim diuji di jadwal_hari_kirim_test.dart).
    await repo.saveCompanyProfile((db.store.companyProfile ?? const CompanyProfileEntity()).copyWith(hariKirim: 0));
    ProductionTaskEntity t(String id, int qty, String deadline) =>
        ProductionTaskEntity(id: id, nomorTask: id, kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qtyTarget: qty, deadlineTanggal: deadline, logoBaru: false);
    db.store.productionTasks['T1'] = t('T1', 5000, '2026-10-21'); // 6 jam, muat Rabu (7 jam)
    db.store.productionTasks['T2'] = t('T2', 15000, '2026-10-23'); // 16 jam
    expect((await repo.dampakUrgent('T2', LocalDate.parse('2026-10-21'))).map((x) => x.id), ['T1']);
    expect((await repo.digeserUrgent('T2', LocalDate.parse('2026-10-21'))).map((x) => x.id), ['T1']);
    expect(await repo.digeserUrgent('T1', LocalDate.parse('2026-10-21')), isEmpty); // T1 sudah paling depan
  });

  test('scheduleSlotsFollowWallClockLockedSlotsAndDeadlineHour', () async {
    // Mekanika jadwal tanpa jeda kirim ekspedisi (jeda kirim diuji di jadwal_hari_kirim_test.dart).
    await repo.saveCompanyProfile((db.store.companyProfile ?? const CompanyProfileEntity()).copyWith(hariKirim: 0));
    // Owner 2026-10-28: jam paling awal = paling urgent; slot pilihan admin dikunci; istirahat 12-13.
    ProductionTaskEntity t(String id, int qty, String deadline, String jam) => ProductionTaskEntity(
        id: id, nomorTask: id, kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qtyTarget: qty, deadlineTanggal: deadline, deadlineJam: jam, logoBaru: false);
    final rabu = LocalDate.parse('2026-10-21');
    db.store.productionTasks['A'] = t('A', 2000, '2026-10-23', '10:00'); // 3 jam
    db.store.productionTasks['B'] = t('B', 1000, '2026-10-21', '15:00'); // 2 jam, paling awal dibutuhkan
    var h = repo.susunJadwal(repo.getActiveProductionTasks(), db.store.companyProfile, rabu);
    expect(h.tugas.first.task.id, 'B');
    expect(h.untuk('B')!.rencana.mulaiPada, DateTime(2026, 10, 21, 9));
    expect(h.untuk('B')!.rencana.selesaiPada, DateTime(2026, 10, 21, 11));
    // A: 11:00-12:00 lalu lanjut 13:00-15:00 (istirahat dilewati).
    expect(h.untuk('A')!.rencana.segmen.map((s) => (s.mulai.hour, s.selesai.hour)), [(11, 15)]);
    expect(h.untuk('A')!.rencana.selesaiPada, DateTime(2026, 10, 21, 15));

    // Admin menaruh A di slot Rabu 13:00 (dikunci): B tetap 09-11, A 13-16.
    await repo.kunciSlotTugas('A', DateTime(2026, 10, 21, 13));
    h = repo.susunJadwal(repo.getActiveProductionTasks(), db.store.companyProfile, rabu);
    expect(h.untuk('A')!.rencana.dikunci, isTrue);
    expect(h.untuk('A')!.rencana.mulaiPada, DateTime(2026, 10, 21, 13));
    expect(h.untuk('A')!.rencana.selesaiPada, DateTime(2026, 10, 21, 16));
    await repo.kunciSlotTugas('A', null);
    expect(db.store.productionTasks['A']!.slotKunci, isNull);

    // Label dari sisa waktu: B butuh 2 jam, deadline Rabu 15:00, dilihat Rabu 09:00 -> sisa 5 jam kerja - 2 = 3 <= 7 -> Urgent.
    final a = repo.aturanJadwal(db.store.companyProfile);
    expect(repo.labelUrgensi(h.untuk('B')!, a, sekarang: DateTime(2026, 10, 21, 9)), 'Urgent');
    expect(repo.labelUrgensi(h.untuk('A')!, a, sekarang: DateTime(2026, 10, 21, 9)), 'Segera');

    // Kendala: keluar dari jadwal, lalu dilanjutkan.
    await repo.tandaiKendala('B', 'Mesin / rakel bermasalah');
    h = repo.susunJadwal(repo.getActiveProductionTasks(), db.store.companyProfile, rabu);
    expect(h.untuk('B'), isNull);
    expect(h.untuk('A')!.rencana.mulaiPada, DateTime(2026, 10, 21, 9));
    await repo.lanjutkanTugas('B');
    expect(db.store.productionTasks['B']!.status, 'Menunggu');

    // Belum selesai: 1.200 dari 2.000 jadi -> sisa 800 pcs = 0,8 jam (tanpa screening lagi).
    await repo.catatProgresTugas('A', 1200);
    expect(repo.jamTask(db.store.productionTasks['A']!, a), closeTo(0.8, 1e-9));
    await expectLater(repo.catatProgresTugas('A', 2000), throwsArgumentError);
  });

  test('extraPrintedCupsAreKeptForTheSameCustomer', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    final t1 = repo.getActiveProductionTasks().single;
    await repo.updateProductionTaskStatus(t1.id, 'Selesai', qtyReject: 10, alasanReject: 'Cup cacat dari pabrik', qtyLebih: 200);
    expect(stock('CUP'), 4790);
    expect((await repo.sisaSablonCustomer('C1')).single.qty, 200);
    await repo.createInvoiceAtomic(invoice('I2'), [item('I2', 1000)]);
    final t2 = repo.getActiveProductionTasks().single;
    await repo.pakaiSisaSablon(t2.id, 150);
    expect(db.store.productionTasks[t2.id]!.qtyTarget, 850);
    expect(stock('CUP'), 4940); // 150 cup sablon dihitung stok lagi untuk dikirim
    expect((await repo.sisaSablonCustomer('C1')).single.qty, 50);
    await expectLater(repo.pakaiSisaSablon(t2.id, 100), throwsArgumentError);
    await repo.updateProductionTaskStatus(t1.id, 'Proses'); // dibuka lagi: hanya sisa 50 yang kembali ke stok polos
    expect(stock('CUP'), 4990);
    expect(await repo.sisaSablonCustomer('C1'), isEmpty);
  });

  test('productionReportListsLateReasonsAndRejects', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]); // deadline 1 Okt, sudah lewat
    final t = repo.getActiveProductionTasks().single;
    await repo.updateProductionTaskStatus(t.id, 'Selesai', qtyReject: 5, alasanReject: 'Salah cetak', alasanTelat: 'Tinta habis');
    final hariIni = LocalDate.now();
    final lap = await repo.laporanProduksi(hariIni, hariIni);
    expect(lap.baris.single.telat, isTrue);
    expect(lap.alasanTelat, {'Tinta habis': 1});
    expect(lap.reject, {'Salah cetak': 5});
  });

  test('openingBalancePerAccountIsCloudEquityNotProfit', () async {
    await repo.setSaldoAwalRekening('BCA', 10000000, '2026-10-01');
    await repo.setSaldoAwalRekening('Kas Tunai', 500000, '2026-10-01', tunai: true);
    await repo.setSaldoAwalRekening('BCA', 12000000, '2026-10-01'); // edit: id tetap, tidak dobel
    final sa = repo.saldoAwalPerRekening();
    expect(sa.keys.toSet(), {'BCA', 'Kas Tunai'});
    expect(sa['BCA']!.nominal, 12000000);
    expect(sa['BCA']!.id, 'SALDO-AWAL-BCA');
    expect(dihitungDiLaba(KATEGORI_SALDO_AWAL), isFalse);
    final j = jurnalKas(sa['BCA']!, null)!;
    expect(j.baris.map((b) => (b.akun, b.debit, b.kredit)), [(Akun.KAS, 12000000.0, 0.0), (Akun.EKUITAS_SALDO_AWAL, 0.0, 12000000.0)]);
    final n = await repo.neraca();
    expect(n.kas, 12500000);
    expect(n.labaDitahan, 0); // modal pembuka, bukan laba
    await repo.setSaldoAwalRekening('Kas Tunai', 0, '2026-10-01');
    expect(repo.saldoAwalPerRekening().keys, ['BCA']);
  });

  test('cashCategoriesComeFromCloudTransactions', () async {
    await repo.recordManualCashflow(const CashflowTransactionEntity(id: 'K1', tanggal: '2026-10-02', nominal: 50000, kategori: 'Sewa Gudang', tipe: 'KELUAR'));
    await repo.setSaldoAwalRekening('BCA', 1000, '2026-10-01');
    expect(repo.kategoriKasTerpakai(false), ['Sewa Gudang']);
    expect(repo.kategoriKasTerpakai(true), isEmpty);
  });

  test('rejectIsGroupedBySupplierOfLastIncomingStock', () async {
    db.store.suppliers['S1'] = const SupplierEntity(id: 'S1', nama: 'Pabrik A');
    await repo.recordManualStockMovement(kodeBarang: 'CUP', qty: 1000, tipe: 'MASUK', referensi: 'PO-1', supplierId: 'S1', hargaSatuan: 120);
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000)]);
    final t = repo.getActiveProductionTasks().single;
    await repo.updateProductionTaskStatus(t.id, 'Selesai', qtyReject: 5, alasanReject: 'Cup sobek', alasanTelat: 'Tinta habis');
    final hariIni = LocalDate.now();
    final r = (await repo.laporanProduksi(hariIni, hariIni)).rejectSupplier.single;
    expect(r.supplier, 'Pabrik A');
    expect(r.qty, 5);
    expect(r.nilai, 600);
    expect(r.alasan, {'Cup sobek': 5});
  });

  test('leadTimeIsAverageDaysFromOrderToReceipt', () {
    db.store.suppliers['S1'] = const SupplierEntity(id: 'S1', nama: 'Pabrik A');
    db.store.purchaseOrders['A'] = const PurchaseOrderEntity(id: 'A', nomorPO: 'A', supplierId: 'S1', tanggalPesan: '2026-10-01', status: 'Diterima', diterimaTanggal: '2026-10-04');
    db.store.purchaseOrders['B'] = const PurchaseOrderEntity(id: 'B', nomorPO: 'B', supplierId: 'Pabrik A', tanggalPesan: '2026-10-05', status: 'Diterima', diterimaTanggal: '2026-10-10');
    db.store.purchaseOrders['C'] = const PurchaseOrderEntity(id: 'C', nomorPO: 'C', supplierId: 'S1', tanggalPesan: '2026-10-11', status: 'Dipesan');
    expect(repo.leadTimeSupplier(), {'Pabrik A': 4.0});
  });

  test('realSpeedComesFromRecentFinishedTasks', () async {
    final mulai = DateTime(2026, 10, 21, 9).millisecondsSinceEpoch; // Rabu, jam kerja mulai 09.00
    for (var i = 0; i < 3; i++) {
      db.store.productionTasks['K$i'] = ProductionTaskEntity(
        id: 'K$i',
        nomorTask: 'K$i',
        kodeBarang: 'CUP',
        namaBarang: 'Cup 16oz',
        qtyTarget: 1000,
        deadlineTanggal: '2026-10-21',
        status: 'Selesai',
        logoBaru: false,
        mulaiTimestamp: mulai,
        selesaiTimestamp: mulai + 8100000, // 2,25 jam - 1 jam screening
      );
    }
    final k = repo.kecepatanAktual(repo.aturanJadwal(db.store.companyProfile));
    expect((k.cup, k.nCup, k.bowl), (800, 3, null));
  });

  test('invoiceDefaultsComeFromCustomerHistory', () async {
    await repo.createInvoiceAtomic(invoice('I1'), [item('I1', 1000).copyWith(hargaSatuan: 1350, printSablon: 'Sablon 1 Warna', warnaSablon: 'Putih')]);
    final k = await repo.kebiasaanCustomer('C1');
    expect(k.printSablon, 'Sablon 1 Warna');
    expect(k.warnaSablon, 'Putih');
    expect(k.hargaTerakhir['CUP'], closeTo(1350, 0.01));
    expect(k.barang, ['CUP']);
  });

  test('hppDefaultsUseSablonPartnerTariffAndCityAverageDelivery', () async {
    expect((await repo.bawaanHpp('C1')).$1, closeTo(40, 0.01));
    db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Toko A', alamat: '', lokasi: 'Tangerang', bolehTanpaDp: true);
    db.store.customers['C2'] = const CustomerEntity(id: 'C2', namaCustomer: 'Toko B', alamat: '', lokasi: 'tangerang ');
    await repo.simpanHppCustomer(const HppCustomerEntity(customerId: 'C2', kodeBarang: 'CUP', ongkirKirim: 30));
    expect((await repo.bawaanHpp('C1')).$2, closeTo(30, 0.01));
    db.store.suppliers['S1'] = const SupplierEntity(id: 'S1', nama: 'Iqbal', alamat: '', tarifSablonPerPcs: 35);
    expect((await repo.bawaanHpp('C1')).$1, closeTo(35, 0.01));
  });

  test('restock Excel: harga beli tebakan 75% tidak jadi modal barang yang sudah ada', () async {
    // Tanpa kolom harga beli: hargaBeli = 75% harga jual (tebakan). Barang lama pakai harga beli master (Rp 100).
    const tebakan = [ProductEntity(kodeBarang: 'CUP', namaBarang: 'Cup', stockQty: 100, harga: 160, hargaBeli: 120, isHargaBeliEstimasi: true)];
    await repo.processExcelRestockRows('restock.xlsx', tebakan, const []);
    expect(db.stockMovements.last.hargaSatuan, closeTo(100, 0.001));
    // Pembelian dari supplier: harga di file = harga beli, hutang tidak dipotong 25%.
    await repo.processExcelRestockRows('beli.xlsx', tebakan, const [], supplier: 'Pabrik A');
    expect(db.store.hutangPiutangs.values.single.nominal, closeTo(16000, 0.01));
    expect(db.stockBatches.last.noPoPabrik, 'beli.xlsx'); // sama dengan Ref hutang, untuk selisih faktur
  });

  test('excelImportCanBeAPurchaseFromASupplier', () async {
    const baris = [ProductEntity(kodeBarang: 'CUP', namaBarang: 'Cup 16oz', stockQty: 1000, hargaBeli: 120)];
    await repo.processExcelRestockRows('restock.xlsx', baris, const [], supplier: 'Pabrik A');
    await repo.processExcelRestockRows('awal.xlsx', baris, const []);
    expect(stock('CUP'), 7000);
    final utang = db.store.hutangPiutangs.values.where((h) => h.tipe == 'HUTANG' && h.status == 'Belum Lunas').single;
    expect(utang.pihak, 'Pabrik A');
    expect(utang.nominal, closeTo(120000, 0.01));
    expect(utang.statusFaktur, 'MENUNGGU');
    await repo.postingJurnal('2026-10-05');
    final s = saldoJurnal();
    expect(s[Akun.UTANG_USAHA] ?? 0, closeTo(-120000, 0.01)); // pembelian jadi utang supplier
    expect(s[Akun.PEMBELIAN_BELUM_DITAGIH] ?? 0, closeTo(0, 0.01));
    expect(s[Akun.EKUITAS_SALDO_AWAL] ?? 0, closeTo(-120000, 0.01)); // stok awal tetap ke ekuitas
  });

  test('supplier.harga_bersih: hitung harga bersih dengan diskon, ongkir, dan reject serta urut penawaran', () async {
    expect(
      hargaBersih(harga: 1000, diskonPersen: 5, ongkirPerPcs: 50, rejectPersen: 2),
      closeTo(1020.41, 0.01),
    );
    expect(
      hargaBersih(harga: 1000, diskonPersen: 0, ongkirPerPcs: 0, rejectPersen: null),
      closeTo(1000.0, 0.001),
    );

    // Dua penawaran supplier sama: Rp 400 diskon 10% (bersih 360) lebih murah dari Rp 380 tanpa diskon.
    await repo.simpanPenawaran(const PenawaranSupplierEntity(
      id: 'PW-A',
      supplier: 'SupDiskon',
      kodeBarang: 'CUP',
      harga: 400,
      diskonPersen: 10,
      berlakuSampai: '2099-12-31',
      tanggal: '2026-11-10',
    ));
    await repo.simpanPenawaran(const PenawaranSupplierEntity(
      id: 'PW-B',
      supplier: 'SupDiskon',
      kodeBarang: 'CUP',
      harga: 380,
      diskonPersen: 0,
      berlakuSampai: '2099-12-31',
      tanggal: '2026-11-10',
    ));
    final terbaik = repo.penawaranBerlaku('SupDiskon', 'CUP', hariIni: '2026-11-10');
    expect(terbaik?.id, 'PW-A');
    expect(terbaik?.hargaSetelahDiskon, closeTo(360, 0.01));

    await repo.simpanPenawaran(const PenawaranSupplierEntity(
      id: 'PW-C',
      supplier: 'SupTanpaDiskon',
      kodeBarang: 'CUP',
      harga: 370,
      diskonPersen: 0,
      berlakuSampai: '2099-12-31',
      tanggal: '2026-11-10',
    ));
    final banding = await repo.bandingHargaSupplier('CUP');
    expect(banding.first.supplier, 'SupDiskon');
    expect(banding.first.hargaBersih, closeTo(360, 0.01));
  });
}
