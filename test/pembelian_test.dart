import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/alert_service.dart';
import 'package:gudangku/core/pembelian.dart';
import 'package:gudangku/core/retur_supplier.dart';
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

  test('hargaBeli.faktur: harga beli master ikut harga bersih faktur dan ongkir hanya jika penerimaan terbaru', () async {
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)], ongkir: 50000, tanggal: '2026-10-20');
    expect(r.getProductByKode('PET12')!.hargaBeli, closeTo(1050, 0.01));

    // Faktur PO-1 dilengkapi: harga bersih (950) + ongkir (50) = 1000.
    final h1 = r.db.store.hutangPiutangs.values.single;
    await r.completeSupplierInvoice(h1.id, 'FK-B2', '2026-11-05', baris: const [BarisFaktur('PET12', 1000, diskonPersen: 5)]);
    expect(r.getProductByKode('PET12')!.hargaBeli, closeTo(1000, 0.01));
    expect(r.db.priceHistories.last.sumber, 'Faktur FK-B2');
    expect(r.db.priceHistories.last.hargaLama, closeTo(1050, 0.01));
    expect(r.db.priceHistories.last.hargaBaru, closeTo(1000, 0.01));

    // Penerimaan PO-2 berikutnya masuk dengan harga 1200.
    const po2 = PurchaseOrderEntity(id: 'PO-2', nomorPO: 'PO/IPL/2610/002', supplierId: 'S-1', tanggalPesan: '2026-10-25', status: 'Dikirim Supplier', totalHarga: 1200000);
    const item2 = PurchaseOrderItemEntity(id: 'PO-2-0', poId: 'PO-2', kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 1000, hargaSatuan: 1200, subtotal: 1200000);
    await r.createPurchaseOrder(po2, [item2]);
    await terimaPo(r, po: po2, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item2, 1000)], tanggal: '2026-10-25');
    expect(r.getProductByKode('PET12')!.hargaBeli, closeTo(1200, 0.01));

    // Jika ada hutang penerimaan lama (sebelum PO-2) yang baru dilengkapi faktur, harga beli master tidak boleh tertimpa.
    final hLama = HutangPiutangEntity(
      id: 'HTG-LAMA',
      tipe: 'HUTANG',
      pihak: 'CV Plastik Jaya',
      keterangan: 'Pembelian barang (Ref: PO/IPL/2610/001)',
      nominal: 1000000,
      tanggal: '2026-10-20',
      statusFaktur: 'MENUNGGU',
      poId: 'PO-1',
    );
    r.db.store.hutangPiutangs[hLama.id] = hLama;
    await r.completeSupplierInvoice(hLama.id, 'FK-LAMA', '2026-11-06', baris: const [BarisFaktur('PET12', 800)]);
    expect(r.getProductByKode('PET12')!.hargaBeli, closeTo(1200, 0.01), reason: 'harga tetap dari penerimaan terbaru PO-2');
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

  test('selisihFaktur.baca_asal_batch: baca pcs dari asalBatch biasa dan kiriman sebagian tanpa tutup bundel', () {
    const label = 'PO/IPL/2610/001 · CV Plastik Jaya · 2026-10-20';
    final biasa = bacaAsalBatch('$label × 400; PO-LAIN × 600 | Tutup LID1: $label × 400', label);
    expect(biasa.total, 400);
    expect(biasa.perKiriman, isEmpty);

    final sebagian = bacaAsalBatch('Kirim 1: $label × 250 | Kirim 2: $label × 150', label);
    expect(sebagian.total, 400);
    expect(sebagian.perKiriman, {1: 250, 2: 150});
  });

  test('selisihFaktur.ke_invoice: diskon faktur menurunkan hppFifoPerPcs invoice dan tidak mendobel HPP di jurnal', () async {
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)], tanggal: '2026-10-20');
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-SF',
        nomorInvoice: 'INV/IPL/10/26/0099',
        tanggal: '2026-10-21',
        customerId: 'C-1',
        subtotal: 600000,
        diskonPersen: 0,
        diskonNominal: 0,
        downPayment: 600000,
        totalAkhir: 600000,
        statusPesanan: 'Siap Kirim',
        statusApproval: 'Disetujui',
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-SF',
          invoiceId: 'INV-SF',
          no: 1,
          kodeBarang: 'PET12',
          namaBarang: 'PET 12 oz',
          qty: 400,
          hargaSatuan: 1500,
          subtotal: 600000,
          printSablon: 'Polos',
        ),
      ],
      buktiDpPath: 'dp.jpg',
      catatKeCashflow: true,
      rekeningSumber: 'Kas Tunai',
    );
    await r.approveInvoice('INV-SF');
    await r.kirimPesanan(invoiceId: 'INV-SF', namaKurir: 'Kurir', fotoKurir: 'sj.jpg', tanggal: '2026-10-21');
    expect(r.db.store.invoiceItems['IT-SF']!.hppFifoPerPcs, closeTo(1000, 0.01));

    // Faktur datang dengan diskon 5% (-Rp50/pcs, total selisih -Rp50.000).
    final h = r.db.store.hutangPiutangs.values.single;
    await r.completeSupplierInvoice(h.id, 'FK-10', '2026-11-05', baris: const [BarisFaktur('PET12', 1000, diskonPersen: 5)]);

    // (1) hppFifoPerPcs baris invoice turun sebesar selisih (-50 -> jadi 950), laba per pesanan ikut naik.
    expect(r.db.store.invoiceItems['IT-SF']!.hppFifoPerPcs, closeTo(950, 0.01));
    expect((await r.labaPesanan('INV-SF'))!.hppBarang, closeTo(380000, 0.5));

    // Bagian yang sudah pindah ke invoice tidak lagi dicatat sebagai mutasi SUDAH_KELUAR.
    final sudahKeluar = r.db.stockMovements.where((m) => m.tipe == tipeSelisihHarga && m.kategoriKeluarManual == selisihSudahKeluar);
    expect(sudahKeluar, isEmpty);

    // (2) Total saldo akun HPP (5100) = 380.000, Persediaan (1300) = 570.000, Kliring (2150) = 0 (sama dengan sebelum perubahan, tidak dobel).
    await r.postingJurnal('2026-11-06');
    final lap = (await r.laporanJurnal('2026-01-01', '2026-12-31'))!;
    final saldo = {for (final s in lap.laporan.neracaSaldo) s.akun: s.saldo};
    expect(saldo[Akun.HPP], closeTo(380000, 0.5));
    expect(saldo[Akun.PERSEDIAAN], closeTo(570000, 0.5));
    expect(saldo[Akun.PEMBELIAN_BELUM_DITAGIH] ?? 0, closeTo(0, 0.5));
  });

  test('selisihFaktur.sisa_tak_terpetakan: bagian keluar ke invoice pindah ke invoice, sisa opname/manual tetap SUDAH_KELUAR', () async {
    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)], tanggal: '2026-10-20');
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-SF2',
        nomorInvoice: 'INV/IPL/10/26/0100',
        tanggal: '2026-10-21',
        customerId: 'C-1',
        subtotal: 600000,
        diskonPersen: 0,
        diskonNominal: 0,
        downPayment: 600000,
        totalAkhir: 600000,
        statusPesanan: 'Siap Kirim',
        statusApproval: 'Disetujui',
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-SF2',
          invoiceId: 'INV-SF2',
          no: 1,
          kodeBarang: 'PET12',
          namaBarang: 'PET 12 oz',
          qty: 400,
          hargaSatuan: 1500,
          subtotal: 600000,
          printSablon: 'Polos',
        ),
      ],
      buktiDpPath: 'dp.jpg',
      catatKeCashflow: true,
      rekeningSumber: 'Kas Tunai',
    );
    await r.approveInvoice('INV-SF2');
    await r.kirimSebagian(invoiceId: 'INV-SF2', qty: const {'IT-SF2': 400}, namaKurir: 'Kurir', fotoKurir: 'sj.jpg', tanggal: '2026-10-21');
    // 100 pcs lagi keluar tanpa invoice (opname / pemakaian) -> tidak terpetakan ke invoice.
    await r.ambilStokFifo('PET12', 100);

    final h = r.db.store.hutangPiutangs.values.single;
    await r.completeSupplierInvoice(h.id, 'FK-11', '2026-11-05', baris: const [BarisFaktur('PET12', 1000, diskonPersen: 5)]);

    expect(r.db.store.invoiceItems['IT-SF2']!.hppFifoPerPcs, closeTo(950, 0.01));
    expect(r.db.store.suratJalans['SJ-INV-SF2-K1']!.hppKirim, closeTo(380000, 0.5));
    // (3) Hanya 100 pcs yang tidak terpetakan yang menjadi SUDAH_KELUAR (100 * -50 = -5.000).
    final sudahKeluar = r.db.stockMovements.where((m) => m.tipe == tipeSelisihHarga && m.kategoriKeluarManual == selisihSudahKeluar);
    expect(sudahKeluar.single.hargaSatuan, closeTo(-5000, 0.5));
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

  test('penawaran.po_terima: tanpa penawaran berlaku otomatis dibuat dari harga PO', () async {
    const tglUji = '2026-10-20';
    expect(r.penawaranBerlaku('CV Plastik Jaya', 'PET12', hariIni: tglUji), isNull);

    await terimaPo(r, po: po, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(item, 1000)], tanggal: tglUji);

    final pnw = r.penawaranBerlaku('CV Plastik Jaya', 'PET12', hariIni: tglUji);
    expect(pnw, isNotNull);
    expect(pnw!.harga, closeTo(1000, 0.01));
    expect(pnw.supplier, 'CV Plastik Jaya');
  });

  test('penawaran.po_terima: kenaikan harga PO dapat memperbarui penawaran berlaku jika disetujui', () async {
    await r.simpanPenawaran(const PenawaranSupplierEntity(
      id: 'PNW-1',
      supplier: 'CV Plastik Jaya',
      kodeBarang: 'PET12',
      harga: 1000,
      berlakuSampai: '2026-12-31',
      tanggal: '2026-10-01',
    ));
    expect(r.penawaranBerlaku('CV Plastik Jaya', 'PET12', hariIni: '2026-10-20')!.harga, closeTo(1000, 0.01));

    // PO datang dengan harga 1100 (kenaikan harga), tapi perbaruiPenawaran = false
    const poNaik = PurchaseOrderEntity(id: 'PO-N', nomorPO: 'PO/IPL/2610/099', supplierId: 'S-1', tanggalPesan: '2026-10-22', status: 'Dikirim Supplier', totalHarga: 1100000);
    const itemNaik = PurchaseOrderItemEntity(id: 'PO-N-0', poId: 'PO-N', kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 1000, hargaSatuan: 1100, subtotal: 1100000);
    await r.createPurchaseOrder(poNaik, [itemNaik]);
    await terimaPo(r, po: poNaik, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(itemNaik, 1000, perbaruiPenawaran: false)], tanggal: '2026-10-22');
    expect(r.penawaranBerlaku('CV Plastik Jaya', 'PET12', hariIni: '2026-10-22')!.harga, closeTo(1000, 0.01), reason: 'tidak diperbarui jika tidak disetujui');

    // PO datang berikutnya dengan harga 1200 dan perbaruiPenawaran = true
    const poNaik2 = PurchaseOrderEntity(id: 'PO-N2', nomorPO: 'PO/IPL/2610/100', supplierId: 'S-1', tanggalPesan: '2026-10-23', status: 'Dikirim Supplier', totalHarga: 1200000);
    const itemNaik2 = PurchaseOrderItemEntity(id: 'PO-N2-0', poId: 'PO-N2', kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 1000, hargaSatuan: 1200, subtotal: 1200000);
    await r.createPurchaseOrder(poNaik2, [itemNaik2]);
    await terimaPo(r, po: poNaik2, supplier: 'CV Plastik Jaya', baris: [const BarisTerima(itemNaik2, 1000, perbaruiPenawaran: true)], tanggal: '2026-10-23');
    expect(r.penawaranBerlaku('CV Plastik Jaya', 'PET12', hariIni: '2026-10-23')!.harga, closeTo(1200, 0.01), reason: 'diperbarui mengikuti kenaikan harga PO');
  });

  test('supplier.id: ganti nama supplier tetap tersambung ke termin, retur, penawaran, dan riwayat harga', () async {
    const sup = SupplierEntity(
      id: 'SUP-TEST-1',
      nama: 'PT Lama Jaya',
      alamat: 'Jl. Lama No. 1',
      terminHari: 45,
    );
    r.db.store.suppliers[sup.id] = sup;
    r.db.store.products['PET12'] = const ProductEntity(
      kodeBarang: 'PET12',
      namaBarang: 'PET 12 oz',
      hargaBeli: 1000,
      stockQty: 1000,
      material: 'PET',
      ukuran: '12 oz',
    );

    const po1 = PurchaseOrderEntity(
      id: 'PO-TEST-1',
      nomorPO: 'PO/TEST/001',
      supplierId: 'SUP-TEST-1',
      tanggalPesan: '2026-10-01',
      status: 'Dikirim Supplier',
      totalHarga: 1000000,
    );
    const it1 = PurchaseOrderItemEntity(
      id: 'PO-TEST-1-1',
      poId: 'PO-TEST-1',
      kodeBarang: 'PET12',
      namaBarang: 'PET 12 oz',
      qty: 1000,
      hargaSatuan: 1000,
      subtotal: 1000000,
    );
    await r.createPurchaseOrder(po1, [it1]);
    await terimaPo(r, po: po1, supplier: 'PT Lama Jaya', baris: [const BarisTerima(it1, 1000)], tanggal: '2026-10-05');

    final batch = r.db.stockBatches.firstWhere((b) => b.noPoPabrik == po1.nomorPO);
    expect(batch.supplierId, 'SUP-TEST-1');
    final htg = r.db.store.hutangPiutangs.values.firstWhere((h) => h.poId == po1.id);
    expect(htg.pihakId, 'SUP-TEST-1');
    expect(htg.jatuhTempo, '2026-11-19');

    await r.simpanPenawaran(const PenawaranSupplierEntity(
      id: 'PNW-TEST-1',
      supplier: 'PT Lama Jaya',
      kodeBarang: 'PET12',
      harga: 950,
      berlakuSampai: '2026-12-31',
      tanggal: '2026-10-01',
    ));
    expect(r.db.store.penawaranSuppliers['PNW-TEST-1']!.supplierId, 'SUP-TEST-1');

    // Ganti nama supplier di master
    final supBaru = sup.copyWith(nama: 'PT Baru Makmur');
    r.db.store.suppliers[sup.id] = supBaru;

    // 1. Penawaran tetap tersambung dengan nama baru
    expect(r.penawaranBerlaku('PT Baru Makmur', 'PET12', hariIni: '2026-10-10')?.harga, 950);

    // 2. Termin tetap 45 hari saat melengkapi faktur
    await r.completeSupplierInvoice(htg.id, 'FK-TEST-99', '2026-10-10');
    expect(r.db.store.hutangPiutangs[htg.id]!.jatuhTempo, '2026-11-24');

    // 3. Retur ke supplier dengan nama baru tetap membuat dokumen kredit tertaut ke hutang nama lama
    final potong = await r.returKeSupplier(kodeBarang: 'PET12', qty: 100, supplier: 'PT Baru Makmur', alasan: 'Cacat');
    expect(potong, 100000);
    expect(r.db.store.hutangPiutangs[htg.id]!.nominal, 1000000, reason: 'nominal hutang asal tidak diubah');
    expect(r.sisaHutangPiutang(r.db.store.hutangPiutangs[htg.id]!), 900000);
    final notaKredit = r.db.store.hutangPiutangs.values.firstWhere((x) => x.id.startsWith('HTG-RETURSUP-'));
    expect(notaKredit.nominal, -100000);

    // 4. Banding harga mencari lewat ID & menampilkan nama baru
    final banding = await r.bandingHargaSupplier('PET12');
    final entry = banding.firstWhere((b) => b.supplier == 'PT Baru Makmur');
    expect(entry.hargaBeli, 950);

    // 5. Skor supplier tetap menghitung PO yang selesai
    final skor = r.skorSupplier(supBaru);
    expect(skor.poDiterima, 1);
  });

  test('ongkir.proporsionalNilai: alokasi ongkir pabrik menurut nilai barang (Landed Cost Voucher Amount)', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'MURAH', namaBarang: 'Barang Murah', hargaBeli: 1000), isNew: true);
    await r.saveProduct(const ProductEntity(kodeBarang: 'MAHAL', namaBarang: 'Barang Mahal', hargaBeli: 90000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-MULTI', nama: 'CV Multi Barang', terminHari: 30));

    const poMulti = PurchaseOrderEntity(
      id: 'PO-M',
      nomorPO: 'PO/IPL/2610/999',
      supplierId: 'S-MULTI',
      tanggalPesan: '2026-10-25',
      status: 'Dipesan',
      totalHarga: 1000000,
    );
    const itemA = PurchaseOrderItemEntity(
      id: 'PO-M-1',
      poId: 'PO-M',
      kodeBarang: 'MURAH',
      namaBarang: 'Barang Murah',
      qty: 100,
      hargaSatuan: 1000,
      subtotal: 100000,
    );
    const itemB = PurchaseOrderItemEntity(
      id: 'PO-M-2',
      poId: 'PO-M',
      kodeBarang: 'MAHAL',
      namaBarang: 'Barang Mahal',
      qty: 10,
      hargaSatuan: 90000,
      subtotal: 900000,
    );
    await r.createPurchaseOrder(poMulti, [itemA, itemB]);

    // Ongkir 100.000 untuk total nilai 1.000.000 (10% dari nilai).
    // Murah: 100 pcs @ 1.000 = 100.000 (10% nilai). Ongkir per pcs = 10% * 1.000 = Rp 100. Modal = 1.100.
    // Mahal: 10 pcs @ 90.000 = 900.000 (90% nilai). Ongkir per pcs = 10% * 90.000 = Rp 9.000. Modal = 99.000.
    await terimaPo(
      r,
      po: poMulti,
      supplier: 'CV Multi Barang',
      baris: const [
        BarisTerima(itemA, 100),
        BarisTerima(itemB, 10),
      ],
      ongkir: 100000,
      ongkirRataPerPcs: false,
    );

    expect(r.getProductByKode('MURAH')!.hargaBeli, closeTo(1100, 0.01));
    expect(r.getProductByKode('MAHAL')!.hargaBeli, closeTo(99000, 0.01));
    final batchA = r.getBatchesForProduct('MURAH').single;
    final batchB = r.getBatchesForProduct('MAHAL').single;
    expect(batchA.hargaBeliPabrik, closeTo(1100, 0.01));
    expect(batchB.hargaBeliPabrik, closeTo(99000, 0.01));
  });

  test('ongkir.rataPerPcs: alokasi ongkir pabrik dibagi rata per pcs jika opsi dipilih', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'MURAH2', namaBarang: 'Barang Murah 2', hargaBeli: 1000), isNew: true);
    await r.saveProduct(const ProductEntity(kodeBarang: 'MAHAL2', namaBarang: 'Barang Mahal 2', hargaBeli: 90000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-MULTI2', nama: 'CV Multi Barang 2', terminHari: 30));

    const poMulti = PurchaseOrderEntity(
      id: 'PO-M2',
      nomorPO: 'PO/IPL/2610/998',
      supplierId: 'S-MULTI2',
      tanggalPesan: '2026-10-25',
      status: 'Dipesan',
      totalHarga: 1000000,
    );
    const itemA = PurchaseOrderItemEntity(
      id: 'PO-M2-1',
      poId: 'PO-M2',
      kodeBarang: 'MURAH2',
      namaBarang: 'Barang Murah 2',
      qty: 100,
      hargaSatuan: 1000,
      subtotal: 100000,
    );
    const itemB = PurchaseOrderItemEntity(
      id: 'PO-M2-2',
      poId: 'PO-M2',
      kodeBarang: 'MAHAL2',
      namaBarang: 'Barang Mahal 2',
      qty: 10,
      hargaSatuan: 90000,
      subtotal: 900000,
    );
    await r.createPurchaseOrder(poMulti, [itemA, itemB]);

    // Total pcs = 110. Ongkir = 110.000 => per pcs = 1.000.
    // Murah: modal = 1.000 + 1.000 = 2.000.
    // Mahal: modal = 90.000 + 1.000 = 91.000.
    await terimaPo(
      r,
      po: poMulti,
      supplier: 'CV Multi Barang 2',
      baris: const [
        BarisTerima(itemA, 100),
        BarisTerima(itemB, 10),
      ],
      ongkir: 110000,
      ongkirRataPerPcs: true,
    );

    expect(r.getProductByKode('MURAH2')!.hargaBeli, closeTo(2000, 0.01));
    expect(r.getProductByKode('MAHAL2')!.hargaBeli, closeTo(91000, 0.01));
  });

  test('returSupplier.notaKredit: retur membuat dokumen kredit tertaut PO tanpa ubah nominal lama dan saldo 2100/2150 seimbang', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'CUP-RET', namaBarang: 'Cup Retur', hargaBeli: 2000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-RET', nama: 'PT Pabrik Retur', terminHari: 30));

    const poRet = PurchaseOrderEntity(
      id: 'PO-RET-01',
      nomorPO: 'PO/IPL/2610/888',
      supplierId: 'S-RET',
      tanggalPesan: '2026-10-25',
      status: 'Dipesan',
      totalHarga: 2000000,
    );
    const itemRet = PurchaseOrderItemEntity(
      id: 'PO-RET-IT',
      poId: 'PO-RET-01',
      kodeBarang: 'CUP-RET',
      namaBarang: 'Cup Retur',
      qty: 1000,
      hargaSatuan: 2000,
      subtotal: 2000000,
    );
    await r.createPurchaseOrder(poRet, [itemRet]);
    await terimaPo(r, po: poRet, supplier: 'PT Pabrik Retur', baris: const [BarisTerima(itemRet, 1000)], tanggal: '2026-10-25');

    final hAwal = r.db.store.hutangPiutangs.values.singleWhere((h) => h.poId == 'PO-RET-01');
    expect(hAwal.nominal, 2000000);
    expect(r.sisaHutangPiutang(hAwal), 2000000);

    // Retur 200 pcs (nilai 400.000)
    final nilaiRetur = await r.returKeSupplier(
      kodeBarang: 'CUP-RET',
      qty: 200,
      supplier: 'PT Pabrik Retur',
      alasan: 'Bibir cup sompel',
      referensiDoc: 'RET-PO-01',
    );
    expect(nilaiRetur, 400000);

    // 1. Dokumen hutang lama nominalnya TIDAK diubah
    final hSetelah = r.db.store.hutangPiutangs[hAwal.id]!;
    expect(hSetelah.nominal, 2000000);
    expect(r.sisaHutangPiutang(hSetelah), 1600000);

    // 2. Dokumen kredit (hutang negatif) tertaut ke PO asal
    final kredit = r.db.store.hutangPiutangs.values.firstWhere((x) => x.id.startsWith('HTG-RETURSUP-'));
    expect(kredit.nominal, -400000);
    expect(kredit.poId, 'PO-RET-01');
    expect(kredit.tipe, 'HUTANG');

    // 3. Jurnal seimbang dan saldo 2100 & 2150 tepat
    await r.postingJurnal(Formatters.getCurrentDateStr());
    final lap = await r.laporanJurnal('2026-01-01', '2026-12-31');
    final saldo = {for (final b in lap!.laporan.neracaSaldo) b.akun: b.saldo};

    // Akun 2150 (Pembelian Belum Ditagih) kliring harus 0
    expect(saldo[Akun.PEMBELIAN_BELUM_DITAGIH] ?? 0.0, closeTo(0, 0.01));

    // Cek konsistensi jurnal vs data
    final cek = {for (final c in lap.cek) c.nama: c};
    expect(cek['Kliring pembelian']!.menurutJurnal, closeTo(0, 0.5));
    expect(cek['Utang Usaha vs sisa utang']!.menurutJurnal, closeTo(1600000, 0.5));
    expect(cek['Utang Usaha vs sisa utang']!.menurutData, closeTo(1600000, 0.5));
    expect(cek['Persediaan vs nilai FIFO']!.menurutJurnal, closeTo(1600000, 0.5));
    expect(cek['Persediaan vs nilai FIFO']!.menurutData, closeTo(1600000, 0.5));
  });

  test('returSupplier.poAsal.batchHabis: barang dari PO-A lama sudah habis dan PO-B sisa maka retur tertaut PO-B', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'CUP-FIFO', namaBarang: 'Cup FIFO', hargaBeli: 1000, stockQty: 100), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-SUP', nama: 'PT Supplier Maju', terminHari: 30));

    // PO-A (lama, stok habis) dan PO-B (baru, sisa 100)
    r.db.stockBatches.add(const StockBatchEntity(
      id: 'BATCH-PO-A',
      kodeBarang: 'CUP-FIFO',
      qtyMasuk: 100,
      qtyTersisa: 0, // Sudah habis
      hargaBeliPabrik: 1000,
      tanggalMasuk: 1000000,
      noPoPabrik: 'PO-A',
      supplierId: 'S-SUP',
    ));
    r.db.stockBatches.add(const StockBatchEntity(
      id: 'BATCH-PO-B',
      kodeBarang: 'CUP-FIFO',
      qtyMasuk: 100,
      qtyTersisa: 100, // Masih ada sisa
      hargaBeliPabrik: 1200,
      tanggalMasuk: 2000000,
      noPoPabrik: 'PO-B',
      supplierId: 'S-SUP',
    ));

    // Buat hutang terbuka tanpa poId eksplisit
    await r.recordSupplierDebtOnReceipt('PT Supplier Maju', 120000, '2026-10-25', 'REF-PEMBELIAN');

    // Retur 50 pcs
    await r.returKeSupplier(
      kodeBarang: 'CUP-FIFO',
      qty: 50,
      supplier: 'PT Supplier Maju',
      alasan: 'Cacat produksi',
    );

    final kredit = r.db.store.hutangPiutangs.values.firstWhere((x) => x.id.startsWith('HTG-RETURSUP-'));
    expect(kredit.poId, 'PO-B', reason: 'Harus tertaut ke PO-B karena batch PO-A sudah habis');
  });

  test('returSupplier.poAsal.tidakUrutTanggal: db stockBatches tidak urut tanggal tetap tertaut PO FIFO yang benar', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'CUP-SORT', namaBarang: 'Cup Sort', hargaBeli: 1000, stockQty: 200), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-SUP', nama: 'PT Supplier Maju', terminHari: 30));

    // Masukkan ke stockBatches dengan urutan terbalik (tanggal baru di index 0, tanggal lama di index 1)
    r.db.stockBatches.add(const StockBatchEntity(
      id: 'BATCH-LATER',
      kodeBarang: 'CUP-SORT',
      qtyMasuk: 100,
      qtyTersisa: 100,
      hargaBeliPabrik: 1500,
      tanggalMasuk: 9000000, // Tanggal lebih baru
      noPoPabrik: 'PO-LATER',
      supplierId: 'S-SUP',
    ));
    r.db.stockBatches.add(const StockBatchEntity(
      id: 'BATCH-EARLIER',
      kodeBarang: 'CUP-SORT',
      qtyMasuk: 100,
      qtyTersisa: 100,
      hargaBeliPabrik: 1000,
      tanggalMasuk: 1000000, // Tanggal lebih lama (FIFO tertua)
      noPoPabrik: 'PO-EARLIER',
      supplierId: 'S-SUP',
    ));

    await r.recordSupplierDebtOnReceipt('PT Supplier Maju', 200000, '2026-10-25', 'REF-PEMBELIAN');

    await r.returKeSupplier(
      kodeBarang: 'CUP-SORT',
      qty: 50,
      supplier: 'PT Supplier Maju',
      alasan: 'Cacat cup',
    );

    final kredit = r.db.store.hutangPiutangs.values.firstWhere((x) => x.id.startsWith('HTG-RETURSUP-'));
    expect(kredit.poId, 'PO-EARLIER', reason: 'Harus tertaut ke PO-EARLIER sesuai urutan tanggalMasuk FIFO');
  });

  test('returSupplier.poAsal.multiPo: retur memakai lebih dari satu PO tertaut ke PO qty terbesar dan sebut semua PO di keterangan', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'CUP-MULTI', namaBarang: 'Cup Multi', hargaBeli: 1000, stockQty: 100), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-SUP', nama: 'PT Supplier Maju', terminHari: 30));

    // PO-1 (20 pcs tersisa) dan PO-2 (80 pcs tersisa)
    r.db.stockBatches.add(const StockBatchEntity(
      id: 'BATCH-PO-1',
      kodeBarang: 'CUP-MULTI',
      qtyMasuk: 20,
      qtyTersisa: 20,
      hargaBeliPabrik: 1000,
      tanggalMasuk: 1000000,
      noPoPabrik: 'PO-1',
      supplierId: 'S-SUP',
    ));
    r.db.stockBatches.add(const StockBatchEntity(
      id: 'BATCH-PO-2',
      kodeBarang: 'CUP-MULTI',
      qtyMasuk: 80,
      qtyTersisa: 80,
      hargaBeliPabrik: 1000,
      tanggalMasuk: 2000000,
      noPoPabrik: 'PO-2',
      supplierId: 'S-SUP',
    ));

    await r.recordSupplierDebtOnReceipt('PT Supplier Maju', 100000, '2026-10-25', 'REF-PEMBELIAN');

    // Retur 50 pcs (20 pcs dari PO-1, 30 pcs dari PO-2 -> PO-2 terbesar)
    await r.returKeSupplier(
      kodeBarang: 'CUP-MULTI',
      qty: 50,
      supplier: 'PT Supplier Maju',
      alasan: 'Bocor',
    );

    final kredit = r.db.store.hutangPiutangs.values.firstWhere((x) => x.id.startsWith('HTG-RETURSUP-'));
    expect(kredit.poId, 'PO-2', reason: 'Harus tertaut ke PO-2 dengan qty konsumsi terbesar (30 pcs vs 20 pcs)');
    expect(kredit.keterangan, contains('PO-1'));
    expect(kredit.keterangan, contains('PO-2'));
  });

  test('terimaPo.atomik.barangTidakAda: barang belum terdaftar ditolak sebelum menulis, stok dan hutang tetap nol', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'BARANG-ADA', namaBarang: 'Barang Ada', hargaBeli: 1000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-ATOM', nama: 'CV Atomik Jaya', terminHari: 30));

    const poAtom = PurchaseOrderEntity(
      id: 'PO-ATOM-1',
      nomorPO: 'PO/IPL/2610/777',
      supplierId: 'S-ATOM',
      tanggalPesan: '2026-10-25',
      status: 'Dipesan',
      totalHarga: 200000,
    );
    const itemAda = PurchaseOrderItemEntity(
      id: 'PO-ATOM-IT1',
      poId: 'PO-ATOM-1',
      kodeBarang: 'BARANG-ADA',
      namaBarang: 'Barang Ada',
      qty: 100,
      hargaSatuan: 1000,
      subtotal: 100000,
    );
    const itemGaib = PurchaseOrderItemEntity(
      id: 'PO-ATOM-IT2',
      poId: 'PO-ATOM-1',
      kodeBarang: 'BARANG-GAIB',
      namaBarang: 'Barang Gaib',
      qty: 100,
      hargaSatuan: 1000,
      subtotal: 100000,
    );
    await r.createPurchaseOrder(poAtom, [itemAda, itemGaib]);

    final stokAwal = r.getProductByKode('BARANG-ADA')!.stockQty;
    final movementAwal = r.db.stockMovements.length;
    final hutangAwal = r.db.store.hutangPiutangs.length;

    await expectLater(
      terimaPo(
        r,
        po: poAtom,
        supplier: 'CV Atomik Jaya',
        baris: const [
          BarisTerima(itemAda, 100),
          BarisTerima(itemGaib, 100),
        ],
      ),
      throwsArgumentError,
    );

    // Stok tidak bertambah, tidak ada pergerakan stok tanpa hutang
    expect(r.getProductByKode('BARANG-ADA')!.stockQty, stokAwal);
    expect(r.db.stockMovements.length, movementAwal);
    expect(r.db.store.hutangPiutangs.length, hutangAwal);
    expect(r.db.store.purchaseOrders['PO-ATOM-1']!.status, 'Dipesan');
  });

  test('terimaPo.atomik.periodeTutupBuku: tanggal pada periode tutup buku ditolak tanpa meninggalkan stok', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'BARANG-TB', namaBarang: 'Barang Tutup', hargaBeli: 1000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-TB', nama: 'CV Tutup Buku', terminHari: 30));
    await r.tutupBuku('2026-10-31');

    const poTb = PurchaseOrderEntity(
      id: 'PO-TB-1',
      nomorPO: 'PO/IPL/2610/776',
      supplierId: 'S-TB',
      tanggalPesan: '2026-10-20',
      status: 'Dipesan',
      totalHarga: 100000,
    );
    const itemTb = PurchaseOrderItemEntity(
      id: 'PO-TB-IT1',
      poId: 'PO-TB-1',
      kodeBarang: 'BARANG-TB',
      namaBarang: 'Barang Tutup',
      qty: 100,
      hargaSatuan: 1000,
      subtotal: 100000,
    );
    await r.createPurchaseOrder(poTb, [itemTb]);

    final stokAwal = r.getProductByKode('BARANG-TB')!.stockQty;
    final movementAwal = r.db.stockMovements.length;
    final hutangAwal = r.db.store.hutangPiutangs.length;

    await expectLater(
      terimaPo(
        r,
        po: poTb,
        supplier: 'CV Tutup Buku',
        baris: const [BarisTerima(itemTb, 100)],
        tanggal: '2026-10-25', // Di dalam periode yang sudah dikunci
      ),
      throwsStateError,
    );

    expect(r.getProductByKode('BARANG-TB')!.stockQty, stokAwal);
    expect(r.db.stockMovements.length, movementAwal);
    expect(r.db.store.hutangPiutangs.length, hutangAwal);
    expect(r.db.store.purchaseOrders['PO-TB-1']!.status, 'Dipesan');
  });

  test('terimaPo.atomik.gagalDiTengah: jika gagal saat pencatatan hutang/kas, stok yang sempat ditulis di-rollback', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'ROLLBACK-1', namaBarang: 'Barang Rollback', hargaBeli: 1000), isNew: true);
    await r.saveSupplier(const SupplierEntity(id: 'S-RB', nama: 'CV Rollback', terminHari: 30));

    // PO dengan hargaSatuan 0: barang masuk stok diproses, tapi recordSupplierDebtOnReceipt melempar error (nominal <= 0)
    const poRb = PurchaseOrderEntity(
      id: 'PO-RB-1',
      nomorPO: 'PO/IPL/2610/775',
      supplierId: 'S-RB',
      tanggalPesan: '2026-10-25',
      status: 'Dipesan',
      totalHarga: 0,
    );
    const itemRb = PurchaseOrderItemEntity(
      id: 'PO-RB-IT1',
      poId: 'PO-RB-1',
      kodeBarang: 'ROLLBACK-1',
      namaBarang: 'Barang Rollback',
      qty: 100,
      hargaSatuan: 0,
      subtotal: 0,
    );
    await r.createPurchaseOrder(poRb, [itemRb]);

    final stokAwal = r.getProductByKode('ROLLBACK-1')!.stockQty;
    final movementAwal = r.db.stockMovements.length;
    final batchAwal = r.db.stockBatches.length;

    await expectLater(
      terimaPo(
        r,
        po: poRb,
        supplier: 'CV Rollback',
        baris: const [BarisTerima(itemRb, 100)],
        tempo: true,
      ),
      throwsArgumentError,
    );

    // Pastikan stok dan batch di-rollback sempurna (tidak ada stok tanpa hutang)
    expect(r.getProductByKode('ROLLBACK-1')!.stockQty, stokAwal);
    expect(r.db.stockMovements.length, movementAwal);
    expect(r.db.stockBatches.length, batchAwal);
    expect(r.db.store.hutangPiutangs.values.where((h) => h.poId == 'PO-RB-1'), isEmpty);
    expect(r.db.store.purchaseOrders['PO-RB-1']!.status, 'Dipesan');
  });
}
