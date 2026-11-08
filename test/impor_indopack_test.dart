import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/impor_indopack.dart';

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
      expect(r.piutang, d.excel.piutang);
      expect(d.peringatan.any((w) => w.startsWith('PIUTANG: baris TOTAL') && w.contains('20280000')), isTrue);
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
}
