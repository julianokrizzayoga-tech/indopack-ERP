import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/alert_service.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/core/selisih_faktur.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;
  const po = PurchaseOrderEntity(id: 'PO-1', nomorPO: 'PO/IPL/2610/001', supplierId: 'S-1', tanggalPesan: '2026-10-20', status: 'Dikirim Supplier', totalHarga: 1000000);
  const item = PurchaseOrderItemEntity(id: 'PO-1-0', poId: 'PO-1', kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 1000, hargaSatuan: 1000, subtotal: 1000000);

  test('stok habis atau kurang dari MOQ tidak bisa dipilih; invoice tidak terbit melebihi stok tersedia', () async {
    expect(alasanBarangTidakBisaDipilih(0, 0, 1000), 'Barang habis');
    expect(alasanBarangTidakBisaDipilih(1000, 1000, 0), 'Barang habis');
    expect(alasanBarangTidakBisaDipilih(400, 0, 1000), contains('kurang dari MOQ'));
    expect(alasanBarangTidakBisaDipilih(1000, 0, 1000), isNull);
    r.db.store.products['K'] = const ProductEntity(kodeBarang: 'K', namaBarang: 'Cup', stockQty: 500);
    await r.pastikanStokCukup({'K': 500});
    await expectLater(r.pastikanStokCukup({'K': 501}), throwsArgumentError);
  });

  test('barang yang sudah selesai produksi tetap muncul walau tutupnya belum ada stok atau tugas lain belum selesai', () {
    const inv = InvoiceEntity(id: 'I', nomorInvoice: 'INV', tanggal: '2026-11-07', customerId: 'C', subtotal: 1, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 1, statusPesanan: 'Diproses', statusApproval: 'Disetujui');
    r.db.store.invoices['I'] = inv;
    r.db.store.products['T'] = const ProductEntity(kodeBarang: 'T', namaBarang: 'Tutup', stockQty: 0, kategori: 'TUTUP');
    r.db.store.invoiceItems['A'] = const InvoiceItemEntity(id: 'A', invoiceId: 'I', no: 1, kodeBarang: 'K', namaBarang: 'Cup', qty: 1000, hargaSatuan: 1, subtotal: 1000, printSablon: 'Sablon 1 Warna');
    r.db.store.invoiceItems['B'] = const InvoiceItemEntity(id: 'B', invoiceId: 'I', no: 2, kodeBarang: 'T', namaBarang: 'Tutup', qty: 1000, hargaSatuan: 1, subtotal: 1000, printSablon: 'Polos', itemType: 'TUTUP');
    r.db.store.productionTasks['P'] = const ProductionTaskEntity(id: 'P', nomorTask: 'PRD', kodeBarang: 'K', namaBarang: 'Cup', qtyTarget: 1000, deadlineTanggal: '2026-11-07', status: 'Selesai');
    r.db.taskInvoiceRefs.add(ProductionTaskInvoiceCrossRef(taskId: 'P', invoiceId: 'I', qtyDefisit: 0));
    expect(r.siapDikirim(inv), isFalse, reason: 'tutup belum ada, pesanan belum utuh');
    expect(r.siapSebagian(inv), isTrue);
    expect(r.qtySiapKirim(inv), {'A': 1000});
    r.db.store.products['T'] = const ProductEntity(kodeBarang: 'T', namaBarang: 'Tutup', stockQty: 1000, kategori: 'TUTUP');
    expect(r.siapDikirim(inv), isTrue);
    expect(r.siapSebagian(inv), isFalse, reason: 'sudah utuh, tampil sekali saja');
  });

  test('kirim.qty_siap_kirim: pesanan Siap Kirim tanpa tugas dan pesanan sablon dengan tugas berjalan', () {
    const inv = InvoiceEntity(
      id: 'IK',
      nomorInvoice: 'INV-K',
      tanggal: '2026-11-07',
      customerId: 'C',
      subtotal: 2000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 0,
      totalAkhir: 2000,
      statusPesanan: 'Siap Kirim',
      statusApproval: 'Disetujui',
    );
    r.db.store.invoices['IK'] = inv;
    r.db.store.products['POLOS'] = const ProductEntity(kodeBarang: 'POLOS', namaBarang: 'Cup Polos', stockQty: 600);
    r.db.store.products['SABLON'] = const ProductEntity(kodeBarang: 'SABLON', namaBarang: 'Cup Sablon', stockQty: 1000);
    r.db.store.invoiceItems['IP'] = const InvoiceItemEntity(
      id: 'IP',
      invoiceId: 'IK',
      no: 1,
      kodeBarang: 'POLOS',
      namaBarang: 'Cup Polos',
      qty: 1000,
      hargaSatuan: 1,
      subtotal: 1000,
      printSablon: 'Polos',
    );
    r.db.store.invoiceItems['IS'] = const InvoiceItemEntity(
      id: 'IS',
      invoiceId: 'IK',
      no: 2,
      kodeBarang: 'SABLON',
      namaBarang: 'Cup Sablon',
      qty: 1000,
      hargaSatuan: 1,
      subtotal: 1000,
      printSablon: 'Sablon 1 Warna',
    );

    // (a) polos tanpa tugas -> sisa pesanan sebatas stok (600); (b) sablon Siap Kirim tanpa tugas -> qty pesanan (1000).
    expect(r.qtySiapKirim(inv), {'IP': 600, 'IS': 1000});

    // (c) sablon dengan tugas belum selesai -> tetap mengikuti qtyJadi (400).
    r.db.store.productionTasks['TS'] = const ProductionTaskEntity(
      id: 'TS',
      nomorTask: 'PRD-S',
      kodeBarang: 'SABLON',
      namaBarang: 'Cup Sablon',
      qtyTarget: 1000,
      qtyJadi: 400,
      deadlineTanggal: '2026-11-08',
      status: 'Proses',
    );
    r.db.taskInvoiceRefs.add(ProductionTaskInvoiceCrossRef(taskId: 'TS', invoiceId: 'IK', qtyDefisit: 0));
    expect(r.qtySiapKirim(inv), {'IP': 600, 'IS': 400});
  });

  test('faktur menyusul: jatuh tempo dari perkiraan faktur, dan ada pengingat kalau lewat', () async {
    final h = await r.recordSupplierDebtOnReceipt('Supplier A', 100000, '2026-11-07', 'PO-1', 'P1', '2026-11-10');
    expect(h.perkiraanFaktur, '2026-11-10');
    expect(normalTanggal(h.jatuhTempo!), '2026-12-10');
    final alerts = IndopackAlertService(r);
    await alerts.scanAlerts(sekarang: DateTime(2026, 11, 9));
    expect(alerts.alerts.any((a) => a.id.startsWith('faktur_telat')), isFalse);
    await alerts.scanAlerts(sekarang: DateTime(2026, 11, 10));
    expect(alerts.alerts.any((a) => a.id.startsWith('faktur_telat')), isTrue);
  });

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', hargaBeli: 1000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-1', nama: 'CV Plastik Jaya', alamat: '-', terminHari: 30));
    await r.createPurchaseOrder(po, [item]);
  });

  test('tempo: stok masuk dengan ongkir dibagi ke modal, hutang Menunggu Faktur, ongkir kas keluar, PO diterima', () async {
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 980, reject: 20)], ongkir: 49000);

    expect(r.getProductByKode('PET12')!.stockQty, 980);
    final batch = r.getBatchesForProduct('PET12').single;
    expect(batch.hargaBeliPabrik, closeTo(1050, 0.01), reason: 'modal = harga PO + ongkir 49.000 / 980 pcs');
    final hutang = r.db.store.hutangPiutangs.values.single;
    expect(hutang.nominal, 980000, reason: 'hutang dari barang yang benar-benar diterima');
    expect(hutang.statusFaktur, 'MENUNGGU');
    expect(hutang.poId, 'PO-1');
    final kas = r.db.store.cashflowTransactions.values.toList();
    expect(kas.single.kategori, 'Ongkir Pembelian');
    expect(kas.single.nominal, 49000);
    expect(r.db.store.purchaseOrders['PO-1']!.status, 'Diterima');
    expect(r.db.stockMovements.single.catatan, contains('Ref: PO/IPL/2610/001'));
    expect(r.db.stockMovements.single.catatan, contains('Reject QC 20'));
  });

  test('ongkir.jurnal: ongkir pabrik sekali saja di Persediaan, kliring pembelian kembali nol', () async {
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)], ongkir: 50000);
    await r.postingJurnal('2026-11-09');
    final cek = {for (final c in (await r.laporanJurnal('2026-01-01', '2026-12-31'))!.cek) c.nama: c};
    expect(cek['Persediaan vs nilai FIFO']!.menurutJurnal, closeTo(1050000, 0.5));
    expect(cek['Persediaan vs nilai FIFO']!.menurutData, closeTo(1050000, 0.5));
    expect(cek['Kliring pembelian']!.menurutJurnal, closeTo(0, 0.5));
  });

  test('hargaBeli.po: harga beli master ikut modal barang PO yang diterima, dengan riwayat', () async {
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)], ongkir: 50000);
    expect(r.getProductByKode('PET12')!.hargaBeli, closeTo(1050, 0.01));
    expect(r.db.priceHistories.last.sumber, 'PO PO/IPL/2610/001');
    expect((await r.rincianHpp(null, 'PET12')).modalCup, closeTo(1050, 0.01));
  });

  test('tanggalTerima: mutasi dan batch FIFO memakai tanggal barang datang', () async {
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)], tanggal: '25/10/2026');
    expect(r.db.stockMovements.single.tanggal, startsWith('2026-10-25'));
    final masuk = DateTime.fromMillisecondsSinceEpoch(r.getBatchesForProduct('PET12').single.tanggalMasuk);
    expect((masuk.year, masuk.month, masuk.day), (2026, 10, 25));
  });

  test('fakturPerBarang: diskon 5% di faktur menurunkan hutang, modal batch, dan HPP bagian terjual', () async {
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)]);
    await r.ambilStokFifo('PET12', 400); // 400 pcs sudah keluar sebelum faktur datang
    final h = r.db.store.hutangPiutangs.values.single;
    await r.completeSupplierInvoice(h.id, 'FK-9', '2026-11-05', baris: const [BarisFaktur('PET12', 1000, diskonPersen: 5)]);
    expect(r.db.store.hutangPiutangs[h.id]!.nominal, closeTo(950000, 0.5));
    expect(r.getBatchesForProduct('PET12').single.hargaBeliPabrik, closeTo(950, 0.01));
    final sudahKeluar = r.db.stockMovements.where((m) => m.tipe == tipeSelisihHarga && m.kategoriKeluarManual == selisihSudahKeluar);
    expect(sudahKeluar.single.hargaSatuan, closeTo(-20000, 0.5), reason: '400 pcs × −Rp50 ke HPP');
  });

  test('tunai: kas keluar pembelian, tanpa hutang', () async {
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)], tempo: false);
    expect(r.db.store.hutangPiutangs, isEmpty);
    final kas = r.db.store.cashflowTransactions.values.single;
    expect(kas.kategori, 'Pembelian Stok / Kulakan');
    expect(kas.nominal, 1000000);
  });

  group('barang masuk tanpa PO', () {
    test('tanpa pencatatan: hanya stok fisik, kas dan hutang tidak berubah', () async {
      await barangMasukManual(r, baris: const [BarisMasuk('PET12', 300, 900)], referensi: 'SAMPEL-1');
      expect(r.getProductByKode('PET12')!.stockQty, 300);
      expect(r.db.store.hutangPiutangs, isEmpty);
      expect(r.db.store.cashflowTransactions, isEmpty);
      expect(r.getProductByKode('PET12')!.hargaBeli, 1000, reason: 'harga master tidak diubah tanpa centang');
    });

    test('hutang supplier: Menunggu Faktur senilai barang, harga master diperbarui + riwayat', () async {
      await barangMasukManual(r,
          baris: const [BarisMasuk('PET12', 500, 1100, perbaruiHargaBeli: true)], supplier: 'CV Plastik Jaya', pembayaran: 'TEMPO', referensi: 'SJ-77');
      final h = r.db.store.hutangPiutangs.values.single;
      expect((h.tipe, h.nominal), ('HUTANG', 550000));
      expect(r.getProductByKode('PET12')!.hargaBeli, 1100);
      expect(r.db.priceHistories.where((x) => x.kodeBarang == 'PET12' && x.jenis == 'BELI').single.hargaBaru, 1100);
    });

    test('bayar sekarang: kas keluar Pembelian Stok; hutang wajib pakai supplier', () async {
      await barangMasukManual(r, baris: const [BarisMasuk('PET12', 100, 1000)], pembayaran: 'TUNAI');
      final k = r.db.store.cashflowTransactions.values.single;
      expect((k.tipe, k.kategori, k.nominal), ('KELUAR', 'Pembelian Stok / Kulakan', 100000));
      await expectLater(barangMasukManual(r, baris: const [BarisMasuk('PET12', 1, 1)], pembayaran: 'TEMPO'), throwsArgumentError);
      await expectLater(barangMasukManual(r, baris: const [BarisMasuk('PET12', 0, 1)]), throwsArgumentError);
    });
  });

  test('riwayat restock: satu kedatangan per referensi + supplier + menit, terbaru dulu, foto ikut', () {
    final t = DateTime(2026, 10, 28, 9, 15).millisecondsSinceEpoch;
    StockMovementEntity m(int id, String kode, int qty, int ts, String ref, {String? foto, String tipe = 'MASUK'}) => StockMovementEntity(
        id: id, tanggal: '2026-10-28', timestamp: ts, kodeBarang: kode, tipe: tipe, qty: qty, referensi: ref, saldoSetelah: 0,
        supplierId: 'S-1', hargaSatuan: 1000, fotoLampiranPath: foto);
    final hasil = kelompokPenerimaan([
      m(1, 'PET12', 500, t, 'SJ-1', foto: 'sj1.jpg'),
      m(2, 'PET16', 300, t + 20000, 'SJ-1'),
      m(3, 'PET12', 100, t + 3600000, 'SJ-2'),
      m(4, 'PET12', 50, t + 7200000, 'INV-9', tipe: 'KELUAR'),
    ]);
    expect(hasil.length, 2);
    expect(hasil.first.referensi, 'SJ-2');
    expect(hasil.last.totalQty, 800);
    expect(hasil.last.nilai, 800000);
    expect(hasil.last.foto, 'sj1.jpg');
  });

  group('id supplier di PO', () {
    PurchaseOrderEntity poBaru(String id, String supplier) =>
        PurchaseOrderEntity(id: id, nomorPO: id, supplierId: supplier, tanggalPesan: '2026-11-05', status: 'Dipesan', totalHarga: 0);

    test('nama supplier di master disimpan sebagai id', () async {
      await r.createPurchaseOrder(poBaru('PO-N', ' cv plastik jaya '), const []);
      expect(r.db.store.purchaseOrders['PO-N']!.supplierId, 'S-1');
    });

    test('supplier di luar master tetap teks, tanpa gagal', () async {
      await r.createPurchaseOrder(poBaru('PO-X', 'Toko Dadakan'), const []);
      expect(r.db.store.purchaseOrders['PO-X']!.supplierId, 'Toko Dadakan');
    });

    test('PO dari saran restock menyimpan id', () async {
      const saran = SaranRestock(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', stok: 0, masukPo: 0, min: 10, maks: 20, qtySaran: 10, supplier: 'CV Plastik Jaya', kodeBeli: 'PET12', hargaBeli: 1000);
      final nomor = await r.buatPoDariSaran('CV Plastik Jaya', const [saran]);
      expect(r.db.store.purchaseOrders.values.singleWhere((p) => p.nomorPO == nomor).supplierId, 'S-1');
    });
  });

  group('faktur supplier ganda', () {
    Future<void> terimaDenganFaktur(String nomor) =>
        terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 100)], nomorFaktur: nomor);

    test('nomor sama ditolak sebelum stok masuk', () async {
      await terimaDenganFaktur('FK-01');
      final stok = r.getProductByKode('PET12')!.stockQty;
      final hutang = r.db.store.hutangPiutangs.length;
      await expectLater(terimaDenganFaktur(' fk-01 '), throwsArgumentError);
      expect(r.getProductByKode('PET12')!.stockQty, stok, reason: 'stok tidak berubah');
      expect(r.db.store.hutangPiutangs.length, hutang, reason: 'hutang tidak bertambah');
    });

    test('melengkapi faktur belakangan juga diperiksa', () async {
      await terimaDenganFaktur('FK-01');
      final kedua = await r.recordSupplierDebtOnReceipt('CV Plastik Jaya', 500000, '2026-11-05', 'PO-2', 'PO-2');
      await expectLater(r.completeSupplierInvoice(kedua.id, 'FK-01', '2026-11-05'), throwsArgumentError);
      await r.completeSupplierInvoice(kedua.id, 'FK-02', '2026-11-05');
      expect(r.db.store.hutangPiutangs[kedua.id]!.nomorFaktur, 'FK-02');
    });

    test('nomor sama dari supplier lain boleh', () async {
      await terimaDenganFaktur('FK-01');
      final lain = await r.recordSupplierDebtOnReceipt('PT Lain', 500000, '2026-11-05', 'PO-3', 'PO-3');
      await r.completeSupplierInvoice(lain.id, 'FK-01', '2026-11-05');
      expect(r.db.store.hutangPiutangs[lain.id]!.nomorFaktur, 'FK-01');
    });
  });
}
