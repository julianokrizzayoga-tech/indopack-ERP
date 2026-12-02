import 'dart:io';
import 'package:archive/archive.dart';
import 'package:gudangku/core/helpers.dart' show ImporMutasiBank;
import 'package:gudangku/core/xlsx.dart' as xls;
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';

import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/excel_service.dart';
import 'package:gudangku/core/laporan_excel.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/core/firestore_sync_manager.dart';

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

      final bytes = await LaporanExcel.buat(repo, ModulLaporan.bukuKas, '2026-10-01', '2026-10-31');

      expect(bytes.isNotEmpty, isTrue);
      Directory("build").createSync(recursive: true);
      File("build/cek_akuntan.xlsx").writeAsBytesSync(bytes);
      expect(bytes[0], equals(0x50));
      expect(bytes[1], equals(0x4B));
      // Setiap sheet yang dicentang harus benar-benar ada (dulu "Buku besar" diam-diam tidak dibuat).
      final wb = ZipDecoder().decodeBytes(bytes).files.firstWhere((f) => f.name == 'xl/workbook.xml');
      final xml = utf8.decode(wb.content as List<int>);
      for (final nama in ['Jurnal Umum', 'Buku Besar', 'Rekap Tahunan']) {
        expect(xml, contains('name="$nama"'));
      }
    });
  });

  group('Sinkron profil', () {
    test('gabungBaris keeps both admins item edits and local deletes', () {
      const dasar = 'A|1\nB|1\nC|1';
      const lokal = 'A|2\nB|1'; // HP ini: ubah A, hapus C
      const awan = 'A|1\nB|9\nC|1\nD|1'; // HP lain: ubah B, tambah D
      expect(gabungBaris(dasar, lokal, awan), 'A|2\nB|9\nD|1');
      expect(gabungBaris('', 'X|1', ''), 'X|1');
      expect(gabungBaris('X|1', 'X|1', 'X|1\nY|2'), 'X|1\nY|2', reason: 'tanpa perubahan lokal: ikut awan');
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

  test('impor restock Excel: qty "1.000" = seribu, harga desimal, kolom Harga Beli dipakai apa adanya', () {
    final wb = xls.Workbook();
    final sh = wb.worksheets[0];
    final data = [
      ['Kode Barang', 'Qty', 'Harga Jual', 'Harga Beli'],
      ['CUP-A', '1.000', '450', '312.5'],
      ['CUP-B', '2000', '500', ''],
    ];
    for (var r = 0; r < data.length; r++) {
      for (var c = 0; c < 4; c++) {
        sh.getRangeByIndex(r + 1, c + 1).setText(data[r][c]);
      }
    }
    final h = parseRestockExcel(wb.saveAsStream());
    expect(h.errors, isEmpty);
    expect([for (final p in h.valid) (p.stockQty, p.hargaJual, p.hargaBeli, p.isHargaBeliEstimasi)], [(1000, 450.0, 312.5, false), (2000, 500.0, 375.0, true)]);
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

  group('Master Barang Excel Template & Import Tests', () {
    test('generateTemplateMasterBarang creates valid xlsx with sample rows', () async {
      final bytes = await ExcelService.generateTemplateMasterBarang();
      expect(bytes.isNotEmpty, isTrue);
      expect(bytes[0], equals(0x50));
      expect(bytes[1], equals(0x4B));

      final rows = xls.bacaBarisXlsx(bytes);
      expect(rows.length, greaterThanOrEqualTo(3));
      expect(rows[0][0], contains('Kode Barang'));
      expect(rows[0][1], contains('Nama Barang'));
      expect(rows[0][9], contains('Harga Beli'));
      expect(rows[0][10], contains('Harga Jual'));

      // Check sample rows
      expect(rows[1][0], equals('CUP-16-OVAL-7G'));
      expect(rows[2][0], equals('LID-DOME-95MM'));
    });

    test('parseImportMasterBarangExcel correctly parses rows and categorizes new vs updated', () async {
      final wb = xls.Workbook();
      final sh = wb.worksheets[0];
      final headers = [
        'Kode Barang (*)',
        'Nama Barang (*)',
        'Kategori (BODY/TUTUP)',
        'Merk',
        'Material',
        'Bottom Type',
        'Model',
        'Ukuran',
        'Warna',
        'Harga Beli (Rp)',
        'Harga Jual (Rp)',
        'Stok Awal (Pcs)',
        'Reorder Point (Pcs)',
      ];
      for (var c = 0; c < headers.length; c++) {
        sh.getRangeByIndex(1, c + 1).setText(headers[c]);
      }

      // Existing product
      final row1 = [
        'CUP-EXISTING-01',
        'Cup Existing',
        'BODY',
        'Indopack',
        'PP',
        'Flat',
        'Standard',
        '14oz',
        'BENING',
      ];
      for (var c = 0; c < row1.length; c++) {
        sh.getRangeByIndex(2, c + 1).setText(row1[c]);
      }
      sh.getRangeByIndex(2, 10).setNumber(400);
      sh.getRangeByIndex(2, 11).setNumber(800);
      sh.getRangeByIndex(2, 12).setNumber(2500);
      sh.getRangeByIndex(2, 13).setNumber(500);

      // Brand new product
      final row2 = [
        'LID-NEW-90MM',
        'Lid Dome 90mm',
        'TUTUP',
        'Indopack',
        'PET',
        'Dome',
        'Standard',
        '90mm',
        'BENING',
      ];
      for (var c = 0; c < row2.length; c++) {
        sh.getRangeByIndex(3, c + 1).setText(row2[c]);
      }
      sh.getRangeByIndex(3, 10).setNumber(250);
      sh.getRangeByIndex(3, 11).setNumber(450);
      sh.getRangeByIndex(3, 12).setNumber(1000);
      sh.getRangeByIndex(3, 13).setNumber(200);

      final bytes = wb.saveAsStream();
      final existingProducts = [
        const ProductEntity(
          kodeBarang: 'CUP-EXISTING-01',
          namaBarang: 'Cup Existing Old',
          kategori: 'BODY',
          harga: 750,
          hargaJual: 750,
          hargaBeli: 350,
          stockQty: 500,
        ),
      ];

      final res = ExcelService.parseImportMasterBarangExcel(bytes, existingProducts);
      expect(res.errors, isEmpty);
      expect(res.totalProcessed, equals(2));
      expect(res.updatedProducts.length, equals(1));
      expect(res.newProducts.length, equals(1));

      final updated = res.updatedProducts.first;
      expect(updated.kodeBarang, equals('CUP-EXISTING-01'));
      expect(updated.namaBarang, equals('Cup Existing'));
      expect(updated.hargaJual, equals(800));
      expect(updated.stockQty, equals(2500));

      final baru = res.newProducts.first;
      expect(baru.kodeBarang, equals('LID-NEW-90MM'));
      expect(baru.namaBarang, equals('Lid Dome 90mm'));
      expect(baru.kategori, equals('TUTUP'));
      expect(baru.hargaBeli, equals(250));
      expect(baru.hargaJual, equals(450));
      expect(baru.stockQty, equals(1000));
    });

    test('importMasterBarang saves products, stock movements, and FIFO batches', () async {
      final db = AppDatabase();
      final repo = IndopackRepository(db);

      final productsToImport = [
        const ProductEntity(
          kodeBarang: 'ITEM-TEST-01',
          namaBarang: 'Item Test 01',
          kategori: 'BODY',
          harga: 1000,
          hargaJual: 1000,
          hargaBeli: 600,
          stockQty: 3000,
        ),
      ];

      final res = await repo.importMasterBarang(productsToImport);
      expect(res.created, equals(1));
      expect(res.updated, equals(0));

      // Product in db
      final saved = repo.getProductByKode('ITEM-TEST-01');
      expect(saved, isNotNull);
      expect(saved!.stockQty, equals(3000));

      // Stock batch FIFO created
      final batches = db.stockBatches.where((b) => b.kodeBarang == 'ITEM-TEST-01').toList();
      expect(batches.length, equals(1));
      expect(batches.first.qtyMasuk, equals(3000));
      expect(batches.first.hargaBeliPabrik, equals(600));

      // Stock movement created
      final movements = db.stockMovements.where((m) => m.kodeBarang == 'ITEM-TEST-01').toList();
      expect(movements.length, equals(1));
      expect(movements.first.tipe, equals('MASUK'));
      expect(movements.first.qty, equals(3000));
    });

    test('impor master untuk barang lama: data lain tetap, sel kosong tidak menimpa, stok lewat opname, sinkron tidak dobel', () async {
      final db = AppDatabase();
      final repo = IndopackRepository(db);
      // Barang lama, stok 500 sudah tersinkron ke awan, punya MOQ & ukuran dus.
      db.store.products['CUP'] = const ProductEntity(kodeBarang: 'CUP', namaBarang: 'Cup Lama', material: 'PET', warna: 'HITAM', moq: 1000, dusPanjang: 50,
          hargaBeli: 350, stockQty: 500, stokTersinkron: 500);
      final wb = xls.Workbook();
      final sh = wb.worksheets[0];
      const data = [
        ['Kode Barang', 'Nama Barang', 'Material', 'Warna', 'Harga Beli', 'Stok'],
        ['CUP', 'Cup Baru', '', '', '', '300'],
      ];
      for (var r = 0; r < data.length; r++) {
        for (var c = 0; c < data[r].length; c++) {
          sh.getRangeByIndex(r + 1, c + 1).setText(data[r][c]);
        }
      }
      final h = ExcelService.parseImportMasterBarangExcel(wb.saveAsStream(), db.store.products.values.toList());
      await repo.importMasterBarang([...h.newProducts, ...h.updatedProducts]);
      final p = db.store.products['CUP']!;
      expect((p.namaBarang, p.material, p.warna, p.moq, p.dusPanjang, p.hargaBeli), ('Cup Baru', 'PET', 'HITAM', 1000, 50.0, 350.0));
      expect(p.stockQty, 300);
      // Penanda sinkron naik dari 500 ke 300 = yang dikirim ke awan selisih -200 (dulu penanda 0, terkirim +300).
      expect(p.stokTersinkron, 300);
      expect(db.stockMovements.single.tipe, 'OPNAME');
    });
  });

  test('update harga dari Excel: ubah beli/jual, tandai >50% & kode asing, lalu terapkan dengan riwayat IMPORT', () async {
    final wb = xls.Workbook();
    final sh = wb.worksheets[0];
    const baris = [
      ['Kode Barang', 'Nama', 'Harga Beli', 'Harga Jual'],
      ['CUP16', 'Cup 16', '550', '900'],
      ['CUP12', 'Cup 12', '400', '1500'],
      ['TIDAK-ADA', 'x', '1', '1'],
      ['LID', 'Tutup', '200', '300'],
    ];
    for (var r = 0; r < baris.length; r++) {
      for (var c = 0; c < baris[r].length; c++) {
        final v = baris[r][c];
        if (r > 0 && c >= 2) {
          sh.getRangeByIndex(r + 1, c + 1).setNumber(double.parse(v));
        } else {
          sh.getRangeByIndex(r + 1, c + 1).setText(v);
        }
      }
    }
    final bytes = wb.saveAsStream();
    final produk = [
      const ProductEntity(kodeBarang: 'CUP16', namaBarang: 'Cup 16', hargaBeli: 500, hargaJual: 900),
      const ProductEntity(kodeBarang: 'CUP12', namaBarang: 'Cup 12', hargaBeli: 400, hargaJual: 800),
      const ProductEntity(kodeBarang: 'LID', namaBarang: 'Tutup', hargaBeli: 200, hargaJual: 300),
    ];
    final h = parseUpdateHargaExcel(bytes, produk);
    expect(h.tidakDikenal, ['TIDAK-ADA']);
    expect(h.tidakBerubah, 1);
    final c16 = h.berubah.firstWhere((x) => x.kodeBarang == 'CUP16');
    expect((c16.ubahBeli, c16.beliBaru, c16.ubahJual, c16.dipilih), (true, 550.0, false, true));
    final c12 = h.berubah.firstWhere((x) => x.kodeBarang == 'CUP12');
    expect(c12.alasanMencurigakan, contains('Jual berubah 88%'));
    expect(c12.dipilih, isFalse, reason: 'perubahan >50% tidak dicentang otomatis');

    FirestoreSyncManager.disableCloudForTesting = true;
    final r = IndopackRepository(AppDatabase());
    for (final p in produk) {
      await r.saveProduct(p, isNew: true);
    }
    expect(await r.terapkanUpdateHarga(h.berubah), 1);
    expect(r.getProductByKode('CUP16')!.hargaBeli, 550);
    expect(r.getProductByKode('CUP12')!.hargaJual, 800, reason: 'yang tidak dicentang tidak diubah');
    expect(r.db.priceHistories.single.sumber, 'IMPORT');
  });
  test('Buku Kas contoh 2 bulan: saldo berantai, rekonsiliasi, arus kas per pos', () {
    var id = 0;
    CashflowTransactionEntity tx(String tgl, String kat, String tipe, double n, String ket,
            {String rek = 'BCA', String? invoice, String? ref, String? hp}) =>
        CashflowTransactionEntity(
            id: '${++id}', tanggal: tgl, kategori: kat, tipe: tipe, nominal: n, keterangan: ket, sumberDana: rek,
            invoiceId: invoice, referensiTransaksi: ref, hutangPiutangId: hp, createdAt: id);
    final hp = {
      'HP1': const HutangPiutangEntity(id: 'HP1', tipe: 'HUTANG', pihak: 'PT Triguna', nominal: 6790515, tanggal: '2026-09-02'),
    };
    final data = [
      tx('2026-09-01', 'Setoran Modal', 'MASUK', 10000000, 'Setoran modal Om Chudit'),
      tx('2026-09-02', 'Penjualan', 'MASUK', 1500000, 'DP 50% Empat Coffee 5.000 pcs PP 16oz', invoice: 'I1', ref: 'INV/IPL/09/26/0001'),
      tx('2026-09-03', 'Pembayaran Supplier', 'KELUAR', 6790515, 'Pelunasan stok cup PP 16oz 8.500 pcs', ref: 'PO/IPL/09/26/001', hp: 'HP1'),
      tx('2026-09-03', 'Ongkir Pembelian', 'KELUAR', 85000, 'Ongkir cup dari Triguna'),
      tx('2026-09-05', 'Biaya Produksi', 'KELUAR', 262500, 'Jasa sablon Iqbal 7.500 pcs', rek: 'Kas Tunai'),
      tx('2026-09-10', 'Ongkir Pengiriman', 'KELUAR', 75000, 'Lalamove kirim Empat Coffee', rek: 'Kas Tunai'),
      tx('2026-09-12', 'Penjualan', 'MASUK', 5500000, 'Pelunasan Empat Coffee', invoice: 'I1', ref: 'INV/IPL/09/26/0001'),
      tx('2026-09-15', 'Transfer Internal', 'KELUAR', 1000000, 'Isi kas tunai dari BCA'),
      tx('2026-09-15', 'Transfer Internal', 'MASUK', 1000000, 'Isi kas tunai dari BCA', rek: 'Kas Tunai'),
      tx('2026-09-20', 'Kasbon karyawan', 'KELUAR', 200000, 'Kasbon Pak Engkus', rek: 'Kas Tunai'),
      tx('2026-09-28', 'Listrik & Air', 'KELUAR', 350000, 'Token listrik gudang'),
      tx('2026-10-01', 'Gaji Karyawan', 'KELUAR', 1000000, 'Gaji Andre Oktober'),
      tx('2026-10-02', 'Penjualan', 'MASUK', 1190000, 'Pelunasan Perda 2.000 pcs', invoice: 'I2', ref: 'INV/IPL/10/26/0002'),
      tx('2026-10-04', 'Pembelian Aset', 'KELUAR', 2500000, 'Meja sablon & screen kayu', rek: 'Mandiri'),
      tx('2026-10-08', 'Marketing', 'KELUAR', 135000, 'Fee marketing Perda + Warung Gaul', rek: 'Kas Tunai'),
      tx('2026-10-15', 'Pengembalian Modal / Dividen', 'KELUAR', 2200000, 'Bagi hasil Andre', rek: 'Mandiri'),
      tx('2026-10-20', 'Penjualan', 'MASUK', 2200000, 'Pelunasan ABG Coffee 4.000 pcs', invoice: 'I3', ref: 'INV/IPL/10/26/0003', rek: 'Mandiri'),
    ];
    final bytes = LaporanExcel.cashflowBukuKas(data, 3836957, hutangPiutang: hp, dicetak: DateTime(2026, 10, 30));
    File('build/tampilan/contoh_buku_kas.xlsx')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    final arsip = ZipDecoder().decodeBytes(bytes);
    String isi(String nama) => utf8.decode(arsip.files.firstWhere((f) => f.name == nama).content as List<int>);
    final wbx = isi('xl/workbook.xml');
    expect(RegExp('<sheet name="([^"]+)"').allMatches(wbx).map((m) => m.group(1)), ['Rekap Tahunan', 'September 2026', 'Oktober 2026']);
    expect(wbx, contains('_xlnm.Print_Titles'));
    final rekap = isi('xl/worksheets/sheet1.xml');
    expect(rekap, isNot(contains('r="A3"')));
    expect(rekap, contains('r="A4"'));
    expect(rekap, contains('>Bulan</t>'));
    expect(rekap, contains('<f>SUM(C5:C6)</f>'));
    expect(rekap, contains('topLeftCell="A5"'));
    final okt = isi('xl/worksheets/sheet3.xml');
    expect(okt, contains("<f>'September 2026'!J")); // saldo awal Oktober = saldo akhir September
    expect(okt, contains('IF(ABS('));
    expect(okt, contains('&amp;RHalaman &amp;P dari &amp;N'));
    final sep = isi('xl/worksheets/sheet2.xml');
    expect(sep, contains('2100 Utang Usaha')); // pelunasan supplier ke akun utang, bukan beban
    expect(sep, contains('- Transfer antar rekening'));
  });
}
