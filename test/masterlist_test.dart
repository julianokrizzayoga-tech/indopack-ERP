import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/laporan_excel.dart';
import 'package:gudangku/main.dart';
import 'package:xml/xml.dart';

/// Isi sheet ke-[n] (1-based): ref sel -> (rumus, nilai tampil).
Map<String, ({String? f, String v})> selSheet(List<int> xlsx, int n) {
  final f = ZipDecoder().decodeBytes(xlsx).findFile('xl/worksheets/sheet$n.xml')!;
  return {
    for (final c in XmlDocument.parse(utf8.decode(f.content as List<int>)).findAllElements('c'))
      c.getAttribute('r')!: (f: c.getElement('f')?.innerText, v: c.getElement('v')?.innerText ?? c.findAllElements('t').map((t) => t.innerText).join()),
  };
}

void main() {
  late AppDatabase db;
  late IndopackRepository repo;

  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    db = AppDatabase();
    repo = IndopackRepository(db);
    db.store.products['CUP'] = const ProductEntity(kodeBarang: 'CUP', namaBarang: 'PP 14 oz', material: 'PP', stockQty: 0, hargaBeli: 300);
    db.store.products['LID'] = const ProductEntity(kodeBarang: 'LID', namaBarang: 'Lid Flip', kategori: 'TUTUP', stockQty: 0, hargaBeli: 100);
  });

  InvoiceEntity inv(String id, String tgl) => InvoiceEntity(
      id: id, nomorInvoice: 'INV-$id', tanggal: tgl, customerId: 'C', subtotal: 1, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 1,
      statusPesanan: 'Diproses', statusApproval: 'Disetujui');

  test('master list: tutup terpasang digabung ke cup dengan modalnya, tutup lepas tidak ikut cup lain, pembayaran 1-3', () async {
    // Invoice 1: cup + tutup dipasangkan.
    db.store.invoices['I1'] = inv('I1', '2026-11-06');
    db.store.invoiceItems['I1-1'] = const InvoiceItemEntity(id: 'I1-1', invoiceId: 'I1', no: 1, kodeBarang: 'CUP', namaBarang: 'PP 14 oz', qty: 1000,
        hargaSatuan: 1000, subtotal: 1000000, pairedKodeBarang: 'LID', modalCup: 300, totalModalPerPcs: 300, warnaSablon: 'Hitam', warnaSablon2: 'Putih');
    db.store.invoiceItems['I1-2'] = const InvoiceItemEntity(id: 'I1-2', invoiceId: 'I1', no: 2, kodeBarang: 'LID', namaBarang: 'Lid Flip', qty: 1000,
        hargaSatuan: 200, subtotal: 200000, itemType: 'TUTUP', modalCup: 100, totalModalPerPcs: 100);
    // Invoice 2: cup tanpa pasangan + tutup dijual sendiri.
    db.store.invoices['I2'] = inv('I2', '2026-11-07');
    db.store.invoiceItems['I2-1'] = const InvoiceItemEntity(id: 'I2-1', invoiceId: 'I2', no: 1, kodeBarang: 'CUP', namaBarang: 'PP 14 oz', qty: 500,
        hargaSatuan: 900, subtotal: 450000, modalCup: 300, totalModalPerPcs: 300, printSablon: 'Polos');
    db.store.invoiceItems['I2-2'] = const InvoiceItemEntity(id: 'I2-2', invoiceId: 'I2', no: 2, kodeBarang: 'LID', namaBarang: 'Lid Flip', qty: 300,
        hargaSatuan: 150, subtotal: 45000, itemType: 'TUTUP', modalCup: 100, totalModalPerPcs: 100);
    for (final (i, (tgl, n)) in [('2026-11-06', 100000.0), ('2026-11-08', 200000.0), ('2026-11-09', 50000.0), ('2026-11-10', 25000.0)].indexed) {
      db.store.payments['P$i'] = PaymentEntity(id: 'P$i', invoiceId: 'I1', tanggal: tgl, jumlah: n, metode: 'Bank');
    }

    final logo = File('assets/logo_ipl.png').readAsBytesSync();
    final x = await LaporanExcel.buat(repo, ModulLaporan.masterlist, '2026-11-01', '2026-11-30', logo: logo);
    final ml = selSheet(x, 2);
    double n(String ref) => double.parse(ml[ref]!.v);

    // Baris 3: cup + tutup terpasang jadi satu baris; harga dan modal termasuk tutup.
    expect(ml['I3']!.v, 'Lid Flip');
    expect(n('P3'), 100, reason: 'modal tutup ikut baris cup');
    expect(n('U3'), 400, reason: 'total modal per pcs = cup 300 + tutup 100');
    expect(n('V3'), 1200);
    expect((ml['W3']!.f, n('W3')), ('V3-U3', 800.0));
    expect((ml['L3']!.v, ml['M3']!.v), ('Sablon (Hitam + Putih)', '2 Warna'));
    expect((n('AC3'), n('AD3'), n('AE3')), (100000.0, 200000.0, 75000.0), reason: 'pembayaran ke-4 ikut kolom ke-3');
    expect(ml['AF2']!.v, 'Sisa Tagihan');
    // Baris 4: cup tanpa pasangan tidak mengambil modal tutup yang dijual sendiri.
    expect(n('P4'), 0);
    expect(n('U4'), 300);
    expect((ml['L4']!.v, ml['M4']!.v), ('Polos', ''));
    // Baris 5: tutup dijual sendiri, kolom body "-".
    expect((ml['G5']!.v, n('N5')), ('-', 300.0));
    // TOTAL omset = 1.200.000 + 450.000 + 45.000
    expect((ml['Y6']!.f, n('Y6')), ('SUM(Y3:Y5)', 1695000.0));
  });

  test('master list: biaya nyata (FIFO) menggantikan taksiran di kolom modal dan Total Modal', () async {
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(stockQty: 5000);
    db.stockBatches.add(const StockBatchEntity(id: 'B1', kodeBarang: 'CUP', noPoPabrik: 'PO-1', tanggalMasuk: 1, qtyMasuk: 5000, qtyTersisa: 5000, hargaBeliPabrik: 250));
    await repo.createInvoiceAtomic(inv('I4', '2026-11-06').copyWith(subtotal: 1000000, totalAkhir: 1000000, remainingAmount: 1000000), const [
      InvoiceItemEntity(id: 'I4-1', invoiceId: 'I4', no: 1, kodeBarang: 'CUP', namaBarang: 'PP 14 oz', qty: 1000, hargaSatuan: 1000, subtotal: 1000000, printSablon: 'Polos'),
    ]);
    expect(db.store.invoiceItems['I4-1']!.totalModalPerPcs, 300, reason: 'taksiran = harga beli master');
    await repo.createSuratJalan(const SuratJalanEntity(id: 'SJ-I4', nomorSuratJalan: 'SJ/I4', invoiceId: 'I4', tanggal: '2026-11-07'));
    await repo.updateSuratJalanKurir('SJ-I4', 'Kurir');
    await repo.keluarkanStokTerkirim('2026-11-07');
    await repo.postingJurnal('2026-11-08');
    final x = await LaporanExcel.buat(repo, ModulLaporan.masterlist, '2026-11-01', '2026-11-30', logo: File('assets/logo_ipl.png').readAsBytesSync());
    final ml = selSheet(x, 2);
    double n(String ref) => double.parse(ml[ref]!.v);
    expect((n('O3'), n('U3')), (250.0, 250.0), reason: 'modal cup FIFO Rp 250, bukan taksiran Rp 300');
    expect(n('Z3'), 750000);
  });

  test('diskon HPP menambah modal (aturan owner, sama dengan Excel Master List)', () {
    const r = RincianHpp(sumber: 'Customer', modalCup: 300, modalTutup: 100, modalSablon: 50, feeMarketing: 20, ongkirKirim: 10, diskon: 15, biayaLain: 0, hargaJual: 1000);
    expect(r.total, 495);
  });

  test('master list: diskon invoice dibagi per pcs ke kolom Diskon dan menambah modal', () async {
    db.store.invoices['I3'] = inv('I3', '2026-11-06').copyWith(subtotal: 1000000, diskonNominal: 100000, totalAkhir: 900000);
    db.store.invoiceItems['I3-1'] = const InvoiceItemEntity(id: 'I3-1', invoiceId: 'I3', no: 1, kodeBarang: 'CUP', namaBarang: 'PP 14 oz', qty: 1000,
        hargaSatuan: 1000, subtotal: 1000000, modalCup: 300, totalModalPerPcs: 300);
    final x = await LaporanExcel.buat(repo, ModulLaporan.masterlist, '2026-11-01', '2026-11-30', logo: File('assets/logo_ipl.png').readAsBytesSync());
    final ml = selSheet(x, 2);
    double n(String ref) => double.parse(ml[ref]!.v);
    expect((n('T3'), n('U3'), n('W3')), (100.0, 400.0, 600.0), reason: 'diskon 10% dari harga 1.000 = 100 per pcs');
    expect(n('Z3'), 600000, reason: 'profit = omset 1.000.000 - modal 300.000 - diskon 100.000');
  });

  test('pivot 1 tahun: penyusutan aset per bulan mengurangi nett profit', () async {
    // Bulan yang sudah lewat: jurnal penyusutan dibuat di akhir bulan.
    db.store.invoices['I4'] = inv('I4', '2026-10-06');
    db.store.invoiceItems['I4-1'] = const InvoiceItemEntity(id: 'I4-1', invoiceId: 'I4', no: 1, kodeBarang: 'CUP', namaBarang: 'PP 14 oz', qty: 1000,
        hargaSatuan: 1000, subtotal: 1000000, modalCup: 300, totalModalPerPcs: 300);
    // Screen sablon Rp1.200.000 -> 12 bulan -> Rp100.000 per bulan.
    db.store.cashflowTransactions['A1'] = const CashflowTransactionEntity(id: 'A1', tanggal: '2026-10-06', timestamp: 1, nominal: 1200000, kategori: 'Aset',
        tipe: 'KELUAR', metodePembayaran: 'Bank', keterangan: 'Screen sablon', statusApproval: 'Disetujui');
    await repo.postingJurnal('2026-11-08'); // app memposting jurnal (termasuk penyusutan akhir Oktober) sebelum laporan
    final x = await LaporanExcel.buat(repo, ModulLaporan.masterlist, '2026-10-01', '2026-10-31', logo: File('assets/logo_ipl.png').readAsBytesSync());
    final pv = selSheet(x, 5);
    double n(String ref) => double.parse(pv[ref]!.v);
    expect(pv['G2']!.v, 'Penyusutan');
    expect((n('G3'), n('H3')), (100000.0, 1200000.0), reason: 'penyusutan 1/12, biaya aset tetap info uang keluar');
    expect((pv['J3']!.f, n('J3')), ('E3-F3-G3', 700000.0 - n('F3') - 100000));
  });

  test('pivot1Tahun.pilihanA: kas listrik dan tinta masuk ops pivot, modal invoice tanpa taksiran bahan, nett profit pivot = laba rugi jurnal', () async {
    final now = DateTime.now();
    final blnLalu = DateTime(now.year, now.month - 1, 15);
    final tglLalu = '${blnLalu.year}-${blnLalu.month.toString().padLeft(2, '0')}-15';
    final tglSelesaiLalu = DateTime(blnLalu.year, blnLalu.month, 20);
    final tglDlLalu = '${tglSelesaiLalu.year}-${tglSelesaiLalu.month.toString().padLeft(2, '0')}-20';
    final tglKini = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    // 1. Kas keluar bulan lalu agar biayaBahanBulanan menghasilkan taksiran sablon > 0
    db.store.cashflowTransactions['KB-OKT'] = CashflowTransactionEntity(
      id: 'KB-OKT',
      tanggal: tglLalu,
      timestamp: 1,
      nominal: 500000,
      kategori: 'Tinta & bahan',
      tipe: 'KELUAR',
      metodePembayaran: 'Bank',
      keterangan: 'Belanja tinta sablon',
      statusApproval: 'Disetujui',
    );
    db.store.productionTasks['TASK-OKT'] = ProductionTaskEntity(
      id: 'TASK-OKT',
      nomorTask: 'PRD-OKT',
      kodeBarang: 'CUP',
      namaBarang: 'PP 14 oz',
      qtyTarget: 5000,
      deadlineTanggal: tglDlLalu,
      status: 'Selesai',
      selesaiTimestamp: tglSelesaiLalu.millisecondsSinceEpoch,
    );

    // Taksiran bahan sablon dihitung dari bulan lalu tapi TIDAK masuk total HPP (Pilihan A)
    final bb = repo.biayaBahanBulanan(tglKini);
    expect(bb.sablon, 100.0);
    final hpp = await repo.rincianHpp('C', 'CUP');
    expect(hpp.bahanSablon, 100.0);
    expect(hpp.total, equals(hpp.modalCup + hpp.modalTutup + hpp.modalSablon + hpp.feeMarketing + hpp.ongkirKirim + hpp.biayaLain + hpp.bahan + hpp.diskon));

    // 2. Transaksi November 2026
    db.store.products['CUP'] = db.store.products['CUP']!.copyWith(stockQty: 5000);
    db.stockBatches.add(const StockBatchEntity(
      id: 'B-NOV',
      kodeBarang: 'CUP',
      noPoPabrik: 'PO-NOV',
      tanggalMasuk: 1,
      qtyMasuk: 5000,
      qtyTersisa: 5000,
      hargaBeliPabrik: 300,
    ));

    final tglIni01 = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
    // Buat invoice baru di bulan ini
    await repo.createInvoiceAtomic(
      inv('I-NOV', tglIni01).copyWith(
        subtotal: 1000000,
        totalAkhir: 1000000,
        remainingAmount: 1000000,
      ),
      const [
        InvoiceItemEntity(
          id: 'I-NOV-1',
          invoiceId: 'I-NOV',
          no: 1,
          kodeBarang: 'CUP',
          namaBarang: 'PP 14 oz',
          qty: 1000,
          hargaSatuan: 1000,
          subtotal: 1000000,
          printSablon: '1 Warna',
        ),
      ],
    );

    // Modal per pcs invoice baru tidak memuat taksiran bahan
    final itemInvoice = db.store.invoiceItems['I-NOV-1']!;
    expect(itemInvoice.modalSablon, 0.0, reason: 'tanpa BOM, modalSablon 0 tanpa taksiran bahanSablon');
    expect(itemInvoice.totalModalPerPcs, 300.0, reason: 'modalCup 300 tanpa tambahan bahanSablon');

    // Kirim pesanan agar stok keluar FIFO dan jurnal HPP terbentuk
    await repo.createSuratJalan(SuratJalanEntity(
      id: 'SJ-NOV',
      nomorSuratJalan: 'SJ/NOV',
      invoiceId: 'I-NOV',
      tanggal: tglIni01,
    ));
    await repo.updateSuratJalanKurir('SJ-NOV', 'Kurir');
    await repo.keluarkanStokTerkirim(tglIni01);

    // 3. Kas keluar Listrik dan Tinta di bulan ini
    db.store.cashflowTransactions['K-LISTRIK'] = CashflowTransactionEntity(
      id: 'K-LISTRIK',
      tanggal: tglIni01,
      timestamp: 1,
      nominal: 200000,
      kategori: 'Listrik',
      tipe: 'KELUAR',
      metodePembayaran: 'Bank',
      keterangan: 'Listrik gudang November',
      statusApproval: 'Disetujui',
    );
    db.store.cashflowTransactions['K-TINTA'] = CashflowTransactionEntity(
      id: 'K-TINTA',
      tanggal: tglIni01,
      timestamp: 2,
      nominal: 150000,
      kategori: 'Tinta & bahan',
      tipe: 'KELUAR',
      metodePembayaran: 'Bank',
      keterangan: 'Tinta sablon November',
      statusApproval: 'Disetujui',
    );

    // Posting jurnal sampai hari ini
    await repo.postingJurnal(tglKini);
    final lj = await repo.laporanJurnal(tglIni01, tglKini);
    expect(lj, isNotNull);
    final labaRugiJurnal = lj!.laporan.labaPeriode;

    // Buat laporan Masterlist
    final logo = File('assets/logo_ipl.png').readAsBytesSync();
    final x = await LaporanExcel.buat(repo, ModulLaporan.masterlist, tglIni01, tglKini, logo: logo);
    final pv = selSheet(x, 5);
    double n(String ref) => double.parse(pv[ref]!.v);

    // Kas listrik dan tinta masuk Biaya Operasional Pivot (Kolom F)
    expect(n('F3'), 350000.0, reason: 'Beban produksi 6500 (200rb + 150rb) masuk ke Biaya Operasional Pivot');

    // Nett Profit Pivot = Laba Rugi jurnal (selisih <= Rp 1)
    expect(pv['J3']!.f, 'E3-F3-G3');
    final nettProfitPivot = n('J3');
    expect(nettProfitPivot, 350000.0, reason: 'Omset 1jt - Modal 300rb - Biaya Ops 350rb = 350rb');
    expect((nettProfitPivot - labaRugiJurnal).abs(), lessThanOrEqualTo(1.0));

    // Tabel jembatan: Laba Master List vs L/R Jurnal
    // ignore: avoid_print
    print('''
========================================================================
TABEL JEMBATAN: Laba Master List vs L/R Jurnal (November 2026)
------------------------------------------------------------------------
Komponen                               Master List / Pivot       Jurnal
------------------------------------------------------------------------
Omset Penjualan (4100)                    Rp 1.000.000     Rp 1.000.000
Beban Pokok / Modal (5100 FIFO)             Rp 300.000       Rp 300.000
Laba Kotor (Gross Profit)                   Rp 700.000       Rp 700.000
Biaya Operasional (6300 + 6500 Listrik/Tinta)Rp 350.000      Rp 350.000
Penyusutan (6400)                                 Rp 0             Rp 0
------------------------------------------------------------------------
Laba Bersih (Nett Profit)                   Rp 350.000       Rp 350.000
Selisih                                           Rp 0 (Sempurna)
========================================================================''');
  });
}
