import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/akuntansi.dart' show Akun;
import 'package:gudangku/core/helpers.dart' show KATEGORI_SALDO_AWAL;
import 'package:gudangku/core/impor_indopack.dart';
import 'package:gudangku/core/indopack_repository.dart';

// Salinan asli dua file owner (PEMBUKUAN 5 Okt – 4 Nov 2026 dan STOCK CUP November), tidak diubah.
List<int> _fixture(String nama) => File('test/fixtures/$nama').readAsBytesSync();

void main() {
  group('bacaAngka & bacaTanggal', () {
    test('angka campur: mentah, teks uang, kosong', () {
      expect(bacaAngka('20884501.0'), 20884501.0);
      expect(bacaAngka('Rp 1,184,000'), 1184000);
      expect(bacaAngka('Rp1.184.000'), 1184000);
      expect(bacaAngka('1.184.000,50'), 1184000.5);
      expect(bacaAngka('92,5'), 92.5);
      expect(bacaAngka('(2.500)'), -2500);
      expect(bacaAngka(''), isNull);
      expect(bacaAngka('-'), isNull);
      expect(bacaAngka('LUNAS'), isNull);
    });

    test('tanggal: nomor seri Excel dan teks salah ketik', () {
      expect(bacaTanggal('46331'), '2026-11-05');
      expect(bacaTanggal('30/9/2026'), '2026-09-30');
      expect(bacaTanggal('19/10.2026'), '2026-10-19');
      expect(bacaTanggal('08/102026'), isNull);
      expect(bacaTanggal(''), isNull);
    });

    test('judul dicari lewat teks, bukan posisi', () {
      final rows = [
        ['', 'judul'],
        ['x', ' Kategori ', 'Item', 'STOCK AWAL '],
      ];
      final j = cariJudul(rows, ['ITEM', 'KATEGORI', 'STOCK AWAL']);
      expect(j?.baris, 1);
      expect(j?.kolom, {'ITEM': 2, 'KATEGORI': 1, 'STOCK AWAL': 3});
    });
  });

  group('customer digabung', () {
    test('nama mirip jadi satu, nama berkurung jadi nama utama', () {
      final g = kelompokCustomer(['Jamba', 'Jamba (Pak Nova)', 'Klopp (Irena)']);
      expect(g['Jamba'], 'Jamba (Pak Nova)');
      expect(g['Jamba (Pak Nova)'], 'Jamba (Pak Nova)');
      expect(g['Klopp (Irena)'], 'Klopp (Irena)');
    });
  });

  group('baca file asli Indopack', () {
    final d = bacaImporIndopack(_fixture('pembukuan_indopack.xlsx'), _fixture('stok_indopack.xlsx'));

    test('tanggal mulai dari file stok', () => expect(d.tanggalMulai, '2026-11-05'));

    test('stok: 59 barang, nilai sama dengan baris TOTAL Excel', () {
      final r = ringkasImpor(d, PilihanImpor.awal(d));
      expect(d.barang.length, 59);
      expect(d.excel.nilaiStok, 46610000);
      expect(r.nilaiStok, d.excel.nilaiStok);
      expect(d.barang.map((b) => b.kode).toSet().length, 59, reason: 'kode barang unik walau nama kembar');
      final lid = d.barang.firstWhere((b) => b.item == 'SIPPY LID 93');
      expect((lid.tutup, lid.isiDus, lid.minimum, lid.stokAwal, lid.hargaPcs), (true, 1000, 1000, 13000, 170.0));
    });

    test('kas: saldo akhir CASHFLOW ke BCA, saving & GMEI dari NOTE', () {
      expect(d.excel.kas, closeTo(8854671.99, 0.001));
      final kas = {for (final k in d.kas) k.rekening: k.nominal};
      expect(kas.keys, [REKENING_UTAMA_IMPOR, REKENING_SAVING_IMPOR, REKENING_GMEI_IMPOR]);
      expect(kas[REKENING_UTAMA_IMPOR], closeTo(8854671.99, 0.001));
      expect(kas[REKENING_SAVING_IMPOR], 8750000);
      expect(kas[REKENING_GMEI_IMPOR], 27700000);
    });

    test('piutang: hanya invoice belum lunas, total sama dengan kolom Sisa Piutang Excel', () {
      final r = ringkasImpor(d, PilihanImpor.awal(d));
      expect(d.invoice.length, 15);
      // Baris TOTAL di Excel =SUM(G8:G87) tertulis 20.280.000: dua invoice terakhir (291375, 291376) tidak ikut.
      expect(d.excel.piutang, 21700000);
      expect(d.excel.totalTertulisPiutang, 20280000);
      expect(d.excel.selisihTotalPiutang, 1420000);
      expect(r.piutang, d.excel.piutang);
      expect(d.peringatan.any((w) => w.startsWith('PIUTANG: baris TOTAL') && w.contains('20.280.000')), isTrue);
      final jamba = d.invoice.firstWhere((i) => i.nomor == 'IN/IPL/10/26/291361');
      expect((jamba.total, jamba.sudahBayar, jamba.tanggal, jamba.tanggalBayar), (1900000.0, 950000.0, '2026-10-27', '2026-10-27'));
      expect(jamba.barang.map((b) => (b.nama, b.qty, b.harga)), [('PET 12 OZ', 2000, 950.0)]);
      final sunset = d.invoice.firstWhere((i) => i.nomor.endsWith('291345'));
      expect(sunset.barang.fold<double>(0, (a, b) => a + b.subtotal), 7670000);
      expect(sunset.barang.where((b) => b.tutup).length, 2);
    });

    test('hutang: hanya yang belum lunas, total sama dengan Excel', () {
      final r = ringkasImpor(d, PilihanImpor.awal(d));
      expect(d.hutang.map((h) => h.nomor), ['INV/HSM/26/10/00895', 'INV/HSM/26/11/00903']);
      expect(d.excel.hutang, 15095000);
      expect(r.totalHutang, d.excel.hutang);
      expect(d.hutang.first.rekening, 'BCA / 7125416918 a.n. M. ANGGA HAEKAL ZARKASI');
    });

    test('customer dari PIUTANG digabung, peringatan baris yang tidak terbaca', () {
      final p = PilihanImpor.awal(d);
      expect(p.customer['Jamba (Pak Nova)'], 'Jamba (Pak Nova)');
      expect(d.customer, contains('Kopi Hari ini (Faishal)'));
      expect(d.peringatan.any((w) => w.contains('291268') && w.contains('IPL')), isTrue);
    });
  });

  group('simpan impor ke app', () {
    DataImporIndopack baca() => bacaImporIndopack(_fixture('pembukuan_indopack.xlsx'), _fixture('stok_indopack.xlsx'));
    String idInv(String akhiran) => '${ID_INVOICE_IMPOR}IN-IPL-${akhiran.substring(0, 2)}-26-${akhiran.substring(2)}';

    Future<(IndopackRepository, DataImporIndopack)> impor({void Function(DataImporIndopack, PilihanImpor)? atur}) async {
      final repo = IndopackRepository(AppDatabase());
      final d = baca();
      final p = PilihanImpor.awal(d);
      atur?.call(d, p);
      await repo.simpanImporIndopack(d, p, owner: true);
      return (repo, d);
    }

    Map<String, double> saldoAkun(IndopackRepository repo) {
      final m = <String, double>{};
      for (final b in repo.db.store.jurnalBaris) {
        m[b.akun] = (m[b.akun] ?? 0) + b.debit - b.kredit;
      }
      return m;
    }

    test('total kas, piutang, hutang, nilai stok di app = angka Excel; tanpa dobel', () async {
      final (repo, d) = await impor();
      final s = repo.db.store;

      final kas = s.cashflowTransactions.values.toList();
      expect(kas.every((t) => t.kategori == KATEGORI_SALDO_AWAL && t.tanggal == '2026-11-05'), isTrue, reason: 'hanya saldo awal, baris CASHFLOW tidak diimpor');
      expect({for (final t in kas) t.sumberDana: t.nominal}, {
        REKENING_UTAMA_IMPOR: closeTo(d.excel.kas!, 0.001),
        REKENING_SAVING_IMPOR: 8750000,
        REKENING_GMEI_IMPOR: 27700000,
      });

      final inv = s.invoices.values.toList();
      expect(inv.length, 15);
      expect(inv.fold<double>(0, (a, i) => a + i.remainingAmount), d.excel.piutang);
      final bayar = s.payments.values.toList();
      expect(bayar.length, 6, reason: 'satu pembayaran pembukaan per invoice yang sudah dibayar sebagian');
      for (final i in inv) {
        final dibayar = bayar.where((p) => p.invoiceId == i.id).fold<double>(0, (a, p) => a + p.jumlah);
        expect(i.totalAkhir - dibayar, i.remainingAmount, reason: i.nomorInvoice);
      }
      expect(kas.any((t) => t.invoiceId != null), isFalse, reason: 'pembayaran pembukaan tidak membuat transaksi kas');

      expect(s.hutangPiutangs.values.fold<double>(0, (a, h) => a + h.nominal), d.excel.hutang);
      expect(s.suppliers.values.map((x) => x.nama), ['HORECA SUKSES MANDIRI']);

      final produk = s.products.values.toList();
      expect(produk.length, 59);
      expect(produk.fold<double>(0, (a, p) => a + p.stockQty * p.hargaBeli), d.excel.nilaiStok);
      expect(produk.fold<int>(0, (a, p) => a + p.stockQty), 151000);
      expect(repo.db.stockMovements.length, 59, reason: 'satu mutasi stok awal per barang');
      expect(repo.db.stockBatches.fold<int>(0, (a, b) => a + b.qtyTersisa), 151000);
      expect(s.productionTasks, isEmpty);
      expect(s.customers.length, 55);
    });

    test('jurnal: saldo awal ke ekuitas, bukan penjualan; neraca sama dengan Excel', () async {
      final (repo, d) = await impor();
      await repo.postingJurnal('2026-11-08');
      final m = saldoAkun(repo);
      expect(m[Akun.KAS], closeTo(d.excel.kas! + 8750000 + 27700000, 0.01));
      expect(m[Akun.PIUTANG_USAHA], closeTo(d.excel.piutang!, 0.01));
      expect(m[Akun.UTANG_USAHA], closeTo(-d.excel.hutang!, 0.01));
      expect(m[Akun.PERSEDIAAN], closeTo(d.excel.nilaiStok!, 0.01));
      expect(m[Akun.PENJUALAN] ?? 0, 0);
      expect(m[Akun.HPP] ?? 0, 0);
      expect(m.values.fold<double>(0, (a, v) => a + v), closeTo(0, 0.01));
    });

    test('hanya Owner, dan tidak bisa diimpor dua kali', () async {
      final repo = IndopackRepository(AppDatabase());
      final d = baca();
      expect(() => repo.simpanImporIndopack(d, PilihanImpor.awal(d), owner: false), throwsStateError);
      expect(repo.appSudahBerisiData, isFalse);
      await repo.simpanImporIndopack(d, PilihanImpor.awal(d), owner: true);
      expect(repo.appSudahBerisiData, isTrue);
      expect(() => repo.simpanImporIndopack(baca(), PilihanImpor.awal(d), owner: true), throwsStateError);
    });

    test('status kirim: sudah diproduksi tidak memotong stok lagi, belum diproduksi menahan stok', () async {
      const kode = 'IPL-CUP-PET-STR-12-OZ-FLAT';
      final (repo, _) = await impor(atur: (d, p) {
        p.status['IN/IPL/10/26/291345'] = StatusPembukaan.diproduksi;
        p.status['IN/IPL/10/26/291361'] = StatusPembukaan.belumProduksi;
        p.tautan[PilihanImpor.kunciBaris('IN/IPL/10/26/291361', 0)] = kode;
      });
      final s = repo.db.store;
      final produksi = s.invoices[idInv('10291345')]!;
      final belum = s.invoices[idInv('10291361')]!;
      expect(repo.siapDikirim(produksi), isTrue);
      expect(produksi.tanggalKirim, isNull);
      expect(belum.tanggalKirim, isNull);
      expect(s.productionTasks.values.map((t) => (t.kodeBarang, t.qtyTarget)), [(kode, 2000)]);
      expect(await repo.stokDipesan(), {kode: 2000});

      final stokAwal = {for (final p in s.products.values) p.kodeBarang: p.stockQty};
      await repo.kirimPesanan(invoiceId: produksi.id, namaKurir: 'Kurir', fotoKurir: 'foto.jpg', tanggal: '2026-11-08');
      expect(s.invoices[produksi.id]!.tanggalKirim, '2026-11-08');
      expect({for (final p in s.products.values) p.kodeBarang: p.stockQty}, stokAwal, reason: 'stok tidak terpotong dua kali');
      expect(repo.alasanTidakBisaUbahStatus(produksi.id), ['sudah ada surat jalan']);
    });

    test('pembayaran baru invoice "Sudah dikirim" tidak membuat tugas produksi; ubah status diblok', () async {
      final (repo, _) = await impor();
      final id = idInv('10291345');
      expect(repo.alasanTidakBisaUbahStatus(id), isEmpty);
      await repo.recordPayment(id, 1000000, '2026-11-06', 'Tunai', null);
      expect(repo.db.store.productionTasks, isEmpty);
      expect(repo.db.store.invoices[id]!.remainingAmount, 6670000);
      expect(repo.alasanTidakBisaUbahStatus(id), ['sudah ada pembayaran baru']);
      expect(() => repo.ubahStatusPembukaan(id, StatusPembukaan.diproduksi), throwsStateError);
    });

    test('ubah status pembukaan: ke "Belum diproduksi" wajib barang master, lalu bisa kembali', () async {
      final (repo, _) = await impor();
      final id = idInv('10291361');
      final baris = repo.db.store.invoiceItems.values.firstWhere((i) => i.invoiceId == id);
      expect(() => repo.ubahStatusPembukaan(id, StatusPembukaan.belumProduksi), throwsArgumentError);
      await repo.ubahStatusPembukaan(id, StatusPembukaan.belumProduksi, tautan: {baris.id: 'IPL-CUP-PET-STR-12-OZ-FLAT'});
      expect(repo.db.store.productionTasks.length, 1);
      expect(bacaPenanda(repo.db.store.invoices[id]!.catatan)?.status, StatusPembukaan.belumProduksi);
      await repo.ubahStatusPembukaan(id, StatusPembukaan.dikirim);
      expect(repo.db.store.productionTasks, isEmpty);
      expect(repo.db.taskInvoiceRefs, isEmpty);
      expect(repo.db.store.invoices[id]!.tanggalKirim, '2026-10-27');
    });

    test('Batalkan impor menghapus semuanya dan jurnalnya kembali nol', () async {
      final (repo, _) = await impor();
      await repo.postingJurnal('2026-11-08');
      expect(repo.alasanTidakBisaBatal(), isEmpty);
      await repo.batalkanImporIndopack(owner: true);
      final s = repo.db.store;
      expect([s.products, s.invoices, s.invoiceItems, s.payments, s.customers, s.suppliers, s.hutangPiutangs, s.cashflowTransactions].every((m) => m.isEmpty), isTrue);
      expect(repo.sudahAdaImporPembukaan, isFalse);
      await repo.postingJurnal('2026-11-08');
      for (final e in saldoAkun(repo).entries) {
        expect(e.value, closeTo(0, 0.01), reason: 'akun ${e.key}');
      }
      // Bisa diimpor ulang sesudah dibatalkan.
      final d = baca();
      await repo.simpanImporIndopack(d, PilihanImpor.awal(d), owner: true);
      expect(s.products.length, 59);
    });

    test('Batalkan impor diblok kalau sudah ada aktivitas baru', () async {
      final (repo, _) = await impor();
      await repo.recordPayment(idInv('11291376'), 820000, '2026-11-06', 'Tunai', null);
      expect(repo.alasanTidakBisaBatal(), ['Invoice IN/IPL/11/26/291376: sudah ada pembayaran baru']);
      expect(() => repo.batalkanImporIndopack(owner: true), throwsStateError);
    });
  });
}
