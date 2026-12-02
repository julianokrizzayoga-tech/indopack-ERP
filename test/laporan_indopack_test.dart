import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/laporan_indopack.dart';
import 'package:gudangku/core/laporan_excel.dart';
import 'package:gudangku/core/xlsx.dart' as xls;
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

  ProductEntity cup(String k, String nama, {int stok = 0, String kategori = 'BODY', String material = 'PP'}) => ProductEntity(
      kodeBarang: k, namaBarang: nama, stockQty: stok, hargaBeli: 300, kategori: kategori, material: material, uomDusToPcs: 1000, reorderPoint: 1000, merk: 'ASB');

  StockMovementEntity m(String k, String tipe, int qty, String tgl, {String ref = 'R'}) =>
      StockMovementEntity(id: db.nextMovementId(), tanggal: tgl, kodeBarang: k, tipe: tipe, qty: qty, referensi: ref, saldoSetelah: 0);

  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    db = AppDatabase();
    repo = IndopackRepository(db);
  });

  test('ekspor PPN menghasilkan tabel Excel dan angka mengikuti rekap bulanan', () async {
    db.store.cashflowTransactions['T'] = const CashflowTransactionEntity(
      id: 'T', tanggal: '2026-11-03', nominal: 111000,
      kategori: 'Pembelian', tipe: 'KELUAR', ppn: 11000,
    );
    final bytes = await LaporanExcel.buat(
      repo, ModulLaporan.ppnBulanan, '2026-11-05', '2026-11-10', logo: [],
    );
    final zip = ZipDecoder().decodeBytes(bytes);
    XmlDocument xml(String path) => XmlDocument.parse(utf8.decode(zip.findFile(path)!.content));
    final table = xml('xl/tables/table1.xml').rootElement;
    expect(table.getAttribute('ref'), 'A4:E5');
    expect(table.getElement('autoFilter')?.getAttribute('ref'), 'A4:E5');
    expect(xml('xl/worksheets/_rels/sheet1.xml.rels').rootElement
        .getElement('Relationship')?.getAttribute('Target'), '../tables/table1.xml');
    final sel = selSheet(bytes, 1);
    expect(sel['C5']?.v, '11000.0');
    expect(sel['D5'], (f: 'B5-C5', v: '-11000.0'));
    expect(sel['E5']?.v, 'Lebih bayar');
    expect(sel['C6'], (f: 'SUM(C5:C5)', v: '11000.0'));
    final sheet = xml('xl/worksheets/sheet1.xml');
    final styles = xml('xl/styles.xml').rootElement;
    final total = sheet.findAllElements('c').singleWhere((c) => c.getAttribute('r') == 'C6');
    final xf = styles.getElement('cellXfs')!.childElements.elementAt(int.parse(total.getAttribute('s')!));
    final border = styles.getElement('borders')!.childElements.elementAt(int.parse(xf.getAttribute('borderId')!));
    expect(border.getElement('top')?.getAttribute('style'), 'medium');
    expect(border.getElement('bottom')?.getAttribute('style'), isNull);
  });

  test('periode tutup buku: tanggal 5 sampai tanggal 4 bulan berikutnya', () {
    expect(periodeIndopack(DateTime(2026, 11, 6)), ('2026-11-05', '2026-12-04'));
    expect(periodeIndopack(DateTime(2026, 11, 4)), ('2026-10-05', '2026-11-04'));
    expect(periodeIndopack(DateTime(2026, 1, 2)), ('2025-12-05', '2026-01-04'));
  });

  test('status mengikuti rumus file Indopack', () {
    expect((statusStok(0, 1000), statusStok(999, 1000), statusStok(1000, 1000)), ('HABIS', 'RESTOCK', 'AMAN'));
    expect((statusPiutang(1000, 1000), statusPiutang(1000, 500), statusPiutang(1000, 0)), ('LUNAS', 'DP 50%', 'BELUM LUNAS'));
  });

  test('kategori barang mengikuti pengelompokan stok Indopack', () {
    expect(kategoriStokIndopack(cup('A', 'PP 14 OZ')), 'CUP PP');
    expect(kategoriStokIndopack(cup('B', 'PP INJECT 12 OZ')), 'CUP PP Inject');
    expect(kategoriStokIndopack(cup('C', 'PET 14 OZ', material: 'PET')), 'CUP PET');
    expect(kategoriStokIndopack(cup('D', 'Paper Cup 8 oz', material: 'Paper')), 'CUP PAPER');
    expect(kategoriStokIndopack(cup('E', 'Sippy', kategori: 'TUTUP')), 'LID');
  });

  test('stok awal dihitung mundur, opname mengikuti selisih, mutasi di luar periode tidak masuk kolom', () {
    db.store.products['A'] = cup('A', 'PP 14 OZ', stok: 1300);
    db.stockMovements.addAll([
      m('A', 'MASUK', 9000, '2026-10-20'), // sebelum periode: sudah termasuk stok awal
      m('A', 'MASUK', 1000, '2026-11-06'),
      m('A', 'KELUAR', 500, '2026-11-07 10:00:00'),
      m('A', 'OPNAME', 200, '2026-11-08', ref: 'Stok Opname Gudang (Selisih: -200)'),
      m('A', 'KELUAR', 100, '2026-12-10'), // sesudah periode
    ]);
    final b = ringkasStokIndopack(repo, '2026-11-05', '2026-12-04').single;
    expect(b.awal, 1100, reason: '1300 + 100 + 200 + 500 - 1000');
    expect(b.masuk, {'2026-11-06': 1000});
    expect(b.keluar, {'2026-11-07': 500, '2026-11-08': 200});
    expect(b.sisa, 1400, reason: 'sisa di akhir periode, sebelum keluar tanggal 10 Des');
  });

  test('barang pesanan tercatat keluar di hari produksi selesai, dan tidak dihitung lagi saat dikirim', () {
    db.store.products['A'] = cup('A', 'PP 14 OZ', stok: 1000);
    db.store.invoices['I'] = const InvoiceEntity(id: 'I', nomorInvoice: 'INV-1', tanggal: '2026-11-05', customerId: 'C', subtotal: 1, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 1, statusPesanan: 'Diproses', statusApproval: 'Disetujui');
    db.store.productionTasks['T'] = ProductionTaskEntity(id: 'T', nomorTask: 'PRD-1', kodeBarang: 'A', namaBarang: 'PP 14 OZ', qtyTarget: 300, deadlineTanggal: '2026-11-06', status: 'Selesai', selesaiTimestamp: DateTime(2026, 11, 6, 15).millisecondsSinceEpoch);
    db.taskInvoiceRefs.add(ProductionTaskInvoiceCrossRef(taskId: 'T', invoiceId: 'I', qtyDefisit: 0));

    final belumDikirim = ringkasStokIndopack(repo, '2026-11-05', '2026-12-04').single;
    expect(belumDikirim.keluar, {'2026-11-06': 300});
    expect((belumDikirim.awal, belumDikirim.sisa), (1000, 700));

    db.store.products['A'] = cup('A', 'PP 14 OZ', stok: 700);
    db.stockMovements.add(StockMovementEntity(id: db.nextMovementId(), tanggal: '2026-11-08', kodeBarang: 'A', tipe: 'KELUAR', qty: 300, referensi: 'Invoice INV-1', saldoSetelah: 700, invoiceId: 'I'));
    final dikirim = ringkasStokIndopack(repo, '2026-11-05', '2026-12-04').single;
    expect(dikirim.keluar, {'2026-11-06': 300});
    expect((dikirim.awal, dikirim.sisa), (1000, 700));
  });

  test('bahan produksi tidak ikut stok cup', () {
    db.store.products['T'] = cup('T', 'Tinta', kategori: 'Bahan Produksi');
    expect(ringkasStokIndopack(repo, '2026-11-05', '2026-12-04'), isEmpty);
  });

  test('saldo awal kas hanya transaksi sah sebelum periode', () {
    CashflowTransactionEntity t(String id, String tgl, double n, String tipe, {String? st}) =>
        CashflowTransactionEntity(id: id, tanggal: tgl, timestamp: 1, nominal: n, kategori: 'BAHAN', tipe: tipe, metodePembayaran: 'Bank', keterangan: '', statusApproval: st ?? 'Disetujui');
    db.store.cashflowTransactions['1'] = t('1', '2026-10-01', 1000, 'MASUK');
    db.store.cashflowTransactions['2'] = t('2', '2026-10-02', 300, 'KELUAR');
    db.store.cashflowTransactions['3'] = t('3', '2026-10-03', 900, 'KELUAR', st: 'Menunggu Persetujuan');
    db.store.cashflowTransactions['4'] = t('4', '2026-11-06', 50, 'MASUK');
    expect(saldoKasSebelum(repo, '2026-11-05'), 700);
  });

  test('NOTE di CASHFLOW memakai rumus file Indopack, tanpa angka yang ditulis mati', () {
    CashflowTransactionEntity t(String id, String tgl, double n, String tipe) =>
        CashflowTransactionEntity(id: id, tanggal: tgl, timestamp: 1, nominal: n, kategori: 'PENJUALAN', tipe: tipe, metodePembayaran: 'Bank', keterangan: 'x', statusApproval: 'Disetujui');
    db.store.cashflowTransactions['0'] = t('0', '2026-11-01', 1000000, 'MASUK'); // saldo awal
    db.store.cashflowTransactions['1'] = t('1', '2026-11-05', 400000, 'KELUAR'); // tanggal tutup buku
    db.store.cashflowTransactions['2'] = t('2', '2026-11-10', 2500000, 'MASUK');
    final kas = selSheet(buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04'), 2);
    String baris(String label) => kas.entries.firstWhere((e) => e.value.v == label).key.substring(1);
    final rT = baris(' TOTAL '), rAndre = baris('TOTAL PEMAKAIAN ANDRE '), rGmei = baris('Dana Masuk Di rekening GMEI untuk Pelunasan Customer ');
    expect(rT, '11', reason: 'saldo awal baris 8, dua transaksi, lalu TOTAL');
    expect(kas['F$rT']!.f, 'D$rT-E$rT');
    expect(kas['F$rT']!.v, '3100000.0');
    expect(kas['D${baris('Total IPL seharusnya ')}']!.f, 'F$rT+D$rAndre+D$rGmei');
    expect(kas['D${baris('OMSET ')}']!.f, 'D$rT-D8');
    expect(kas['D${baris('Laba Bersih ')}']!.f, 'F$rT+D$rGmei-D8');
    expect(kas['D${baris('Saldo Awal Bulan November tgl 06')}'], (f: 'F9', v: '600000.0'), reason: 'saldo sesudah transaksi tanggal 05');
    // Semua angka di bawah TOTAL berasal dari rumus; selain itu sel isian kosong (tidak ada angka contoh).
    final angkaMati = kas.entries.where((e) => int.parse(e.key.replaceAll(RegExp('[A-Z]'), '')) > int.parse(rT) && e.value.f == null && double.tryParse(e.value.v) != null);
    expect(angkaMati.map((e) => '${e.key}=${e.value.v}'), isEmpty);

    final dash = selSheet(buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04'), 1);
    expect([dash['C14']!.f, dash['C15']!.f, dash['C16']!.f], ['CASHFLOW!D${baris('Total Saving ')}', 'CASHFLOW!D$rAndre', 'CASHFLOW!D$rGmei']);
  });

  test('Pemakaian Owner: otomatis jadi baris NOTE, bukan beban, mengurangi bagian Andre', () {
    CashflowTransactionEntity t(String id, String tgl, double n, String tipe, String kat, String ket) =>
        CashflowTransactionEntity(id: id, tanggal: tgl, timestamp: 1, nominal: n, kategori: kat, tipe: tipe, metodePembayaran: 'Bank', keterangan: ket, statusApproval: 'Disetujui');
    db.store.cashflowTransactions['1'] = t('1', '2026-11-06', 5000000, 'MASUK', 'PENJUALAN', 'DP');
    db.store.cashflowTransactions['2'] = t('2', '2026-11-08', 300000, 'KELUAR', KATEGORI_PEMAKAIAN_OWNER, 'Tarik tunai pribadi');
    db.store.cashflowTransactions['3'] = t('3', '2026-11-09', 150000, 'KELUAR', KATEGORI_PEMAKAIAN_OWNER, 'Bensin pribadi');
    final x = buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04');
    final kas = selSheet(x, 2);
    String baris(String label) => kas.entries.firstWhere((e) => e.value.v == label).key.substring(1);
    final rAndre = int.parse(baris('TOTAL PEMAKAIAN ANDRE '));
    expect([kas['C${rAndre - 3}']!.v, kas['C${rAndre - 2}']!.v], ['Tarik tunai pribadi', 'Bensin pribadi']);
    expect(kas['D${rAndre - 1}']!.v, '', reason: 'satu baris kuning kosong untuk tambahan manual');
    expect(kas['D$rAndre']!.v, '450000.0');
    expect(kas['D${baris('Andre ')}']!.f, '(D${baris('Deviden Owner')}/2)-D$rAndre');
    final dash = selSheet(x, 1);
    expect((dash['C15']!.f, dash['C15']!.v), ('CASHFLOW!D$rAndre', '450000.0'));
    expect(dihitungDiLaba(KATEGORI_PEMAKAIAN_OWNER), isFalse);
    expect(jurnalKas(db.store.cashflowTransactions['2']!, null)!.baris.any((b) => b.akun == Akun.PRIVE && b.debit == 300000), isTrue);
  });

  test('grafik PENGELUARAN: grafik Excel asli dari kategori yang ada pengeluarannya', () {
    CashflowTransactionEntity t(String id, double n, String tipe, String kat) =>
        CashflowTransactionEntity(id: id, tanggal: '2026-11-10', timestamp: 1, nominal: n, kategori: kat, tipe: tipe, metodePembayaran: 'Bank', keterangan: '', statusApproval: 'Disetujui');
    db.store.cashflowTransactions['1'] = t('1', 9000000, 'MASUK', 'PENJUALAN');
    db.store.cashflowTransactions['2'] = t('2', 700000, 'KELUAR', 'BAHAN');
    db.store.cashflowTransactions['3'] = t('3', 100000, 'KELUAR', 'ONGKIR');
    final x = buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04');
    File('build/tampilan/contoh_grafik_pengeluaran.xlsx')..createSync(recursive: true)..writeAsBytesSync(x);
    final arsip = ZipDecoder().decodeBytes(x);
    // Grafik PENGELUARAN dicari dari isinya: DASHBOARD juga punya grafik (KOMPOSISI TOTAL IPL).
    final namaChart = arsip.files.map((f) => f.name).where((n) => n.startsWith('xl/charts/chart')).firstWhere(
        (n) => utf8.decode(arsip.findFile(n)!.content as List<int>).contains('PENGELUARAN'));
    final chart = utf8.decode(arsip.findFile(namaChart)!.content as List<int>);
    for (final f in arsip.files.where((f) => f.name.endsWith('.xml') || f.name.endsWith('.rels'))) {
      expect(() => XmlDocument.parse(utf8.decode(f.content as List<int>)), returnsNormally, reason: f.name);
    }
    // SUMMARY CF: 3 kategori di baris 2-4, kepala PENGELUARAN di baris 7, isi 8-9 (BAHAN, ONGKIR; PENJUALAN tidak ikut).
    expect(chart, contains("<c:f>'SUMMARY CF'!\$A\$8:\$A\$9</c:f>"));
    expect(chart, contains("<c:f>'SUMMARY CF'!\$B\$8:\$B\$9</c:f>"));
    expect(chart, contains('<c:v>BAHAN</c:v>'));
    expect(chart, isNot(contains('PENJUALAN')));
    expect(utf8.decode(arsip.findFile('xl/drawings/_rels/drawing3.xml.rels')!.content as List<int>), contains('../charts/${namaChart.split('/').last}'));
  });

  test('total belanja customer hanya menghitung invoice di dalam periode', () {
    db.store.invoices['I1'] = const InvoiceEntity(id: 'I1', nomorInvoice: 'INV-1', tanggal: '2026-10-10', customerId: 'C', subtotal: 1, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 1000, statusPesanan: 'Diproses', statusApproval: 'Disetujui');
    db.store.invoices['I2'] = const InvoiceEntity(id: 'I2', nomorInvoice: 'INV-2', tanggal: '2026-11-06', customerId: 'C', subtotal: 1, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 500, statusPesanan: 'Diproses', statusApproval: 'Disetujui');
    final belanja = selSheet(buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04'), 10);
    expect(double.parse(belanja['D5']!.v), 500, reason: 'invoice 10 Oktober di luar periode 5 Nov - 4 Des');
    expect(double.parse(belanja['C5']!.v), 1);
  });

  test('piutang per tanggal akhir periode: cicilan sesudah periode belum dihitung dibayar', () {
    // Total 1.000; dibayar 300 di dalam periode dan 200 sesudahnya, jadi sisa hari ini 500.
    db.store.invoices['I1'] = const InvoiceEntity(id: 'I1', nomorInvoice: 'INV-1', tanggal: '2026-11-06', customerId: 'C', subtotal: 1000, diskonPersen: 0, diskonNominal: 0,
        downPayment: 0, totalAkhir: 1000, remainingAmount: 500, statusPesanan: 'Diproses', statusApproval: 'Disetujui');
    db.store.payments['P1'] = const PaymentEntity(id: 'P1', invoiceId: 'I1', tanggal: '2026-11-10', jumlah: 300, metode: 'Bank');
    db.store.payments['P2'] = const PaymentEntity(id: 'P2', invoiceId: 'I1', tanggal: '2026-12-10', jumlah: 200, metode: 'Bank');
    final x = buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04');
    final piutang = selSheet(x, 8);
    expect((double.parse(piutang['F8']!.v), double.parse(piutang['G8']!.v)), (300.0, 700.0));
    expect(double.parse(selSheet(x, 1)['C11']!.v), 700, reason: 'dashboard ikut posisi per 4 Desember');
  });

  test('tanpa data (sesudah hapus data uji) semua ringkasan dashboard bernilai 0', () {
    final dash = selSheet(buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04'), 1);
    for (final r in [10, 11, 12, 13, 14, 15, 16, 17, 18, 20]) {
      expect(double.parse(dash['C$r']!.v), 0, reason: 'C$r ${dash['B$r']?.v}');
    }
  });

  test('logo terpasang di tempat yang sama dengan file Indopack, rasio asli, satu file gambar', () {
    final logo = File('assets/logo_ipl.png').readAsBytesSync();
    db.store.products['A'] = cup('A', 'PP 14 OZ', stok: 1000);
    final stok = ZipDecoder().decodeBytes(buatStokIndopack(repo, '2026-11-05', '2026-12-04', logo: logo));
    final pembukuan = ZipDecoder().decodeBytes(buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04', logo: logo));
    List<String> gambar(Archive a) => a.files.map((f) => f.name).where((n) => n.startsWith('xl/media/')).toList();
    expect((gambar(stok).length, gambar(pembukuan).length), (1, 1));
    String? drawing(Archive a, int sheet) {
      final f = a.findFile('xl/drawings/drawing$sheet.xml');
      return f == null ? null : utf8.decode(f.content as List<int>);
    }

    // Dua sheet memakai kop yang sama dan berbagi satu aset logo.
    final d = drawing(stok, 1)!;
    expect(RegExp(r'<xdr:col>(\d+)</xdr:col>.*?<xdr:row>(\d+)</xdr:row>').firstMatch(d)!.groups([1, 2]), ['1', '1']);
    final ext = RegExp(r'<xdr:ext cx="(\d+)" cy="(\d+)"/>').firstMatch(d)!;
    expect(int.parse(ext[1]!) / int.parse(ext[2]!), closeTo(3071 / 1063, 0.01), reason: 'tidak gepeng');
    expect(drawing(stok, 2), isNotNull);
    expect([for (var i = 1; i <= 12; i++) if (drawing(pembukuan, i) != null) i], [1, 2, 4, 5, 6, 8, 9, 10]);
  });

  test('semua bagian XML di file valid (Excel menolak file bila satu saja rusak)', () {
    final logo = File('assets/logo_ipl.png').readAsBytesSync();
    db.store.products['A'] = cup('A', 'PP 14 OZ', stok: 1000);
    for (final x in [buatStokIndopack(repo, '2026-11-05', '2026-12-04', logo: logo), buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04', logo: logo)]) {
      for (final f in ZipDecoder().decodeBytes(x).files.where((f) => f.name.endsWith('.xml') || f.name.endsWith('.rels'))) {
        expect(() => XmlDocument.parse(utf8.decode(f.content as List<int>)), returnsNormally, reason: f.name);
      }
    }
  });

  test('kedua buku kerja terbentuk dan bisa dibaca', () {
    db.store.products['A'] = cup('A', 'PP 14 OZ', stok: 1000);
    final logo = File('assets/logo_ipl.png').readAsBytesSync();
    final stok = buatStokIndopack(repo, '2026-11-05', '2026-12-04', logo: logo);
    final pembukuan = buatPembukuanIndopack(repo, '2026-11-05', '2026-12-04', logo: logo);
    final baris = xls.bacaBarisXlsx(stok);
    expect(baris.expand((b) => b).contains('DASHBOARD STOCK CUP INDOPACK LESTARI - NOVEMBER'), isTrue);
    expect(xls.bacaBarisXlsx(pembukuan).expand((b) => b).contains('TOTAL /NETT ( SETELAH DIKURANGI HUTANG)'), isTrue);
    Directory('build/tampilan').createSync(recursive: true);
    File('build/tampilan/contoh_stok_indopack.xlsx').writeAsBytesSync(stok);
    File('build/tampilan/contoh_pembukuan_indopack.xlsx').writeAsBytesSync(pembukuan);
  });
}
