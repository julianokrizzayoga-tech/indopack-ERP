import 'dart:io';
import 'package:archive/archive.dart';
import 'package:gudangku/core/helpers.dart' show ImporMutasiBank;
import 'package:gudangku/core/xlsx.dart' as xls;
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';

import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/excel_service.dart';
import 'package:gudangku/core/indopack_repository.dart';

void main() {
  group('ExcelExportTest (Port dari ExcelExportTest.kt)', () {
    test('testExportMasterKatalogBarang generates valid xlsx bytes with correct headers', () async {
      final products = [
        const ProductEntity(
          kodeBarang: 'TEST01',
          namaBarang: 'Cup 12oz Indopack',
          kategori: 'CUP',
          merk: 'Indopack',
          material: 'PP',
          bottomType: 'Flat',
          model: 'Standard',
          ukuran: '12oz',
          warna: 'Bening',
          hargaBeli: 300,
          hargaJual: 500,
          stockQty: 10000,
          reorderPoint: 1000,
        ),
      ];

      final bytes = await ExcelService.exportMasterKatalogBarang(products);
      expect(bytes.isNotEmpty, isTrue);
      // Valid zip/xlsx magic header: PK (0x50, 0x4B, 0x03, 0x04)
      expect(bytes[0], equals(0x50));
      expect(bytes[1], equals(0x4B));
    });

    test('exportAkuntanWorkbook multi-sheet generation works cleanly', () async {
      final db = AppDatabase();
      final repo = IndopackRepository(db);

      // Seed dummy transactions & jurnals
      db.store.jurnals['J-1'] = JurnalEntity(
        id: 'J-1',
        kunci: 'kunci-1',
        versi: 1,
        tanggal: '2026-10-22',
        referensi: 'INV/IPL/10/26/001',
        keterangan: 'Penjualan Cup',
        sidikJari: 'fingerprint-1',
      );
      db.store.jurnalBaris.add(JurnalBarisEntity(
        id: 'JB-1',
        jurnalId: 'J-1',
        akun: '1-10001 Kas BCA',
        debit: 1500000,
        kredit: 0,
      ));
      db.store.jurnalBaris.add(JurnalBarisEntity(
        id: 'JB-2',
        jurnalId: 'J-1',
        akun: '4-10001 Pendapatan Penjualan',
        debit: 0,
        kredit: 1500000,
      ));

      final bytes = await ExcelService.exportAkuntanWorkbook(
        repo: repo,
        dariIso: '2026-10-01',
        sampaiIso: '2026-10-31',
        sheets: const {
          'jurnal',
          'buku_besar',
          'buku_kas',
          'laba_rugi_neraca',
          'neraca_saldo',
          'fifo',
        },
      );

      expect(bytes.isNotEmpty, isTrue);
      Directory("build").createSync(recursive: true);
      File("build/cek_akuntan.xlsx").writeAsBytesSync(bytes);
      expect(bytes[0], equals(0x50));
      expect(bytes[1], equals(0x4B));
      // Setiap sheet yang dicentang harus benar-benar ada (dulu "Buku besar" diam-diam tidak dibuat).
      final wb = ZipDecoder().decodeBytes(bytes).files.firstWhere((f) => f.name == 'xl/workbook.xml');
      final xml = utf8.decode(wb.content as List<int>);
      for (final nama in ['Jurnal Umum', 'Buku Besar', 'Buku Kas']) {
        expect(xml, contains('name="$nama"'));
      }
    });
  });

  group('ImporMasterList Tests', () {
    test('bacaCustomer parses CSV format with Customer and Lokasi headers', () {
      const csv = '''
No,Customer,Lokasi,Telepon
1,Frans Pigome,Jakarta,08123456789
2,Kopi Kenangan,Tangerang,08198765432
3,frans pigome,Jakarta Barat,08123456789
''';

      final bytes = Uint8List.fromList(utf8.encode(csv));
      final customers = ImporMasterList.bacaCustomer(bytes);

      // Should deduplicate 'Frans Pigome' (case-insensitive)
      expect(customers.length, equals(2));
      expect(customers[0].nama, equals('Frans Pigome'));
      expect(customers[0].lokasi, equals('Jakarta'));
      expect(customers[1].nama, equals('Kopi Kenangan'));
      expect(customers[1].lokasi, equals('Tangerang'));
    });
  });

  test('impor mutasi bank dari .xlsx: kolom Debet/Kredit dibaca seperti CSV', () {
    final wb = xls.Workbook();
    final sh = wb.worksheets[0];
    final data = [
      ['Tanggal', 'Keterangan', 'Debet', 'Kredit'],
      ['21/10/2026', 'TRSF E-BANKING CR KUMINTANG', '', '3250000'],
      ['22/10/2026', 'BYR CV PLASTIK JAYA', '1900000', ''],
    ];
    for (var r = 0; r < data.length; r++) {
      for (var c = 0; c < 4; c++) {
        sh.getRangeByIndex(r + 1, c + 1).setText(data[r][c]);
      }
    }
    final baris = ImporMutasiBank.parseBaris(xls.bacaBarisXlsx(wb.saveAsStream()));
    expect(baris.length, 2);
    expect(baris[0].masuk, isTrue);
    expect(baris[0].nominal, 3250000);
    expect(baris[1].masuk, isFalse);
    expect(baris[1].tanggal, '2026-10-22');
  });
}
