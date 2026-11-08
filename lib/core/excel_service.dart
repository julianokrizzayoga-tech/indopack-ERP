import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'xlsx.dart' as xls;
import 'package:xml/xml.dart';

import 'entities.dart';
import 'helpers.dart' show CustomerLama, ImporMutasiBank;
import 'indopack_repository.dart';

/// ExcelStyleHelper
/// Port dari ExcelStyleHelper.kt
/// Standar seragam untuk laporan akuntan IndoPack:
/// - Header merah tua tulisan putih, sama dengan file STOCK CUP & PEMBUKUAN Indopack
/// - Format angka: Rupiah (Rp #,##0), Qty (#,##0), Persen (0.0%), Tanggal (dd/mm/yyyy)
class ExcelStyleHelper {
  static const String headerHex = '#980000';

  static void styleHeader(xls.Range range) {
    range.cellStyle.backColor = headerHex;
    range.cellStyle.fontColor = 'FFFFFF';
    range.cellStyle.bold = true;
    range.cellStyle.hAlign = xls.HAlignType.center;
    range.cellStyle.vAlign = xls.VAlignType.center;
    range.cellStyle.borders.all.lineStyle = xls.LineStyle.thin;
  }

  static void styleData(
    xls.Range range, {
    xls.HAlignType align = xls.HAlignType.left,
    String? numberFormat,
    bool bold = false,
  }) {
    range.cellStyle.hAlign = align;
    range.cellStyle.vAlign = xls.VAlignType.center;
    range.cellStyle.borders.all.lineStyle = xls.LineStyle.thin;
    if (bold) range.cellStyle.bold = true;
    if (numberFormat != null) range.cellStyle.numberFormat = numberFormat;
  }
}

class ParsedImportMasterBarang {
  final List<ProductEntity> newProducts;
  final List<ProductEntity> updatedProducts;
  final int totalProcessed;
  final List<String> errors;

  const ParsedImportMasterBarang({
    required this.newProducts,
    required this.updatedProducts,
    required this.totalProcessed,
    required this.errors,
  });
}

/// ImporMasterList
/// Port dari ImporMasterList.kt
// CustomerLama ada di helpers.dart (satu kelas, dipakai juga oleh repo.imporCustomerLama).

/// Kata kunci bawaan barang tutup (app lama owner: tutup_keywords di Pengaturan).
const kataTutupBawaan = ['tutup', 'lid', 'cap', 'dome'];

/// Kode/nama berisi salah satu kata kunci (utuh, bukan potongan kata) → kategori TUTUP.
bool cocokTutup(String kode, String nama, [List<String> kata = kataTutupBawaan]) => kata
    .map((k) => k.trim())
    .where((k) => k.isNotEmpty)
    .any((k) => RegExp('(^|[^a-z0-9])${RegExp.escape(k.toLowerCase())}(\$|[^a-z0-9])').hasMatch('$kode $nama'.toLowerCase()));

/// Baca file restock (.xlsx) seperti ExcelService.parseRestockExcel di Kotlin: kolom Kode & Qty wajib.
({List<ProductEntity> valid, List<String> errors}) parseRestockExcel(List<int> bytes, {List<String> kataTutup = kataTutupBawaan}) {
  final valid = <ProductEntity>[], errors = <String>[];
  try {
    final rows = xls.bacaBarisXlsx(bytes);
    if (rows.isEmpty) throw ArgumentError('File Excel kosong!');
    final h = rows.first.map((c) => c.trim().toLowerCase()).toList();
    int kol(bool Function(String) f) {
      for (var i = h.length - 1; i >= 0; i--) {
        if (f(h[i])) return i; // kolom terakhir yang cocok menang, sama dengan perulangan `when` di Kotlin
      }
      return -1;
    }

    final cKode = kol((x) => x.contains('kode'));
    final cQty = kol((x) => x.contains('quantity') || x.contains('qty') || x.contains('jumlah') || x.contains('stok'));
    final cNama = kol((x) => x.contains('nama')), cMerk = kol((x) => x.contains('merk')), cMat = kol((x) => x.contains('material'));
    final cBottom = kol((x) => x.contains('bottom')), cModel = kol((x) => x.contains('model')), cUkuran = kol((x) => x.contains('ukuran'));
    final cWarna = kol((x) => x.contains('warna'));
    // Kolom harga beli/modal = harga pembelian sebenarnya; kolom "Harga" biasa tetap seperti Kotlin (harga jual).
    final cBeli = kol((x) => x.contains('beli') || x.contains('modal') || x.contains('hpp'));
    final cHarga = kol((x) => x.contains('harga') && !x.contains('beli'));
    if (cKode == -1 || cQty == -1) throw ArgumentError("Kolom 'Kode Barang' atau 'Qty' tidak ditemukan di header Excel!");
    String sel(List<String> r, int c, String bawaan) => c == -1 || c >= r.length || r[c].trim().isEmpty ? bawaan : r[c].trim();
    for (var i = 1; i < rows.length; i++) {
      final r = rows[i];
      final kode = sel(r, cKode, '');
      if (kode.isEmpty) continue;
      // "1.000" = seribu, "350.5" (angka mentah .xlsx) = 350,5: sama dengan pembaca angka mutasi bank.
      final qty = (ImporMutasiBank.angka(sel(r, cQty, '0')) ?? 0).round();
      if (qty <= 0) {
        errors.add('Baris ${i + 1}: Kode $kode qty $qty tidak valid (harus > 0)');
        continue;
      }
      final harga = ImporMutasiBank.angka(sel(r, cHarga, '0')) ?? 0;
      final beli = ImporMutasiBank.angka(sel(r, cBeli, '0')) ?? 0;
      final tutup = cocokTutup(kode, sel(r, cNama, ''), kataTutup);
      valid.add(ProductEntity(
        kodeBarang: kode,
        namaBarang: sel(r, cNama, kode),
        merk: sel(r, cMerk, 'Indopack'),
        material: sel(r, cMat, 'PP'),
        bottomType: sel(r, cBottom, 'Flat'),
        model: sel(r, cModel, '-'),
        ukuran: sel(r, cUkuran, '-'),
        warna: sel(r, cWarna, 'BENING'),
        harga: harga,
        hargaJual: harga,
        hargaBeli: beli > 0 ? beli : (harga > 0 ? harga * 0.75 : 0),
        isHargaBeliEstimasi: beli <= 0,
        stockQty: qty,
        kategori: tutup ? 'TUTUP' : 'BODY',
      ));
    }
  } catch (e) {
    errors.add('Fatal Error Parser: $e');
  }
  return (valid: valid, errors: errors);
}

class ImporMasterList {
  /// Membaca customer lama dari berkas Excel (.xlsx) atau CSV.
  /// Hanya customer yang diambil; transaksi lama tidak diimpor agar jurnal & stok tidak rusak.
  static List<CustomerLama> bacaCustomer(Uint8List bytes) {
    // 1. Coba parse sebagai .xlsx via Zip archive
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final sharedStringsFile = archive.findFile('xl/sharedStrings.xml');
      final sheetFile = archive.findFile('xl/worksheets/sheet1.xml') ??
          (archive.files.any((f) => f.name.startsWith('xl/worksheets/sheet'))
              ? archive.files.firstWhere((f) => f.name.startsWith('xl/worksheets/sheet'))
              : null);

      if (sharedStringsFile != null && sheetFile != null) {
        final stringsDoc = XmlDocument.parse(utf8.decode(sharedStringsFile.content as List<int>));
        final sharedStrings = stringsDoc.findAllElements('si').map((si) {
          return si.findAllElements('t').map((t) => t.innerText).join();
        }).toList();

        final sheetDoc = XmlDocument.parse(utf8.decode(sheetFile.content as List<int>));
        final rows = sheetDoc.findAllElements('row');

        int? kNama;
        int? kLokasi;
        final hasil = <String, CustomerLama>{};

        for (final row in rows) {
          final cells = row.findAllElements('c');
          final rowMap = <int, String>{};

          for (final cell in cells) {
            final r = cell.getAttribute('r') ?? '';
            final colIdx = _colIndexFromRef(r);
            final type = cell.getAttribute('t');
            final valElem = cell.getElement('v');
            String val = valElem?.innerText ?? '';

            if (type == 's') {
              final idx = int.tryParse(val);
              if (idx != null && idx < sharedStrings.length) {
                val = sharedStrings[idx];
              }
            }
            rowMap[colIdx] = val.trim();
          }

          if (kNama == null) {
            // Deteksi header kolom
            for (final entry in rowMap.entries) {
              final text = entry.value.toLowerCase();
              if (text == 'customer' || text == 'nama' || text == 'nama customer') {
                kNama = entry.key;
              } else if (text == 'lokasi' || text == 'alamat' || text == 'kota') {
                kLokasi = entry.key;
              }
            }
          } else {
            final nama = rowMap[kNama]?.trim() ?? '';
            if (nama.isNotEmpty && nama.toLowerCase() != 'customer') {
              final lokasi = kLokasi != null ? rowMap[kLokasi]?.trim() : null;
              final key = nama.toLowerCase();
              if (!hasil.containsKey(key)) {
                hasil[key] = CustomerLama(nama, (lokasi?.isEmpty ?? true) ? null : lokasi);
              }
            }
          }
        }

        if (hasil.isNotEmpty) {
          return hasil.values.toList();
        }
      }
    } catch (_) {
      // Bukan berkas Excel: lanjut dibaca sebagai CSV di bawah.
    }

    // 2. Fallback: parse sebagai plain text CSV
    try {
      final text = utf8.decode(bytes);
      final lines = text.split(RegExp(r'\r?\n'));
      final hasil = <String, CustomerLama>{};
      int? kNama;
      int? kLokasi;

      for (final line in lines) {
        if (line.trim().isEmpty) continue;
        final cols = line.split(RegExp(r'[,;|\t]')).map((c) => c.replaceAll('"', '').trim()).toList();
        if (kNama == null) {
          for (int i = 0; i < cols.length; i++) {
            final c = cols[i].toLowerCase();
            if (c == 'customer' || c == 'nama' || c == 'nama customer') kNama = i;
            if (c == 'lokasi' || c == 'alamat') kLokasi = i;
          }
        } else {
          if (kNama < cols.length) {
            final nama = cols[kNama];
            if (nama.isNotEmpty && nama.toLowerCase() != 'customer') {
              final lokasi = (kLokasi != null && kLokasi < cols.length) ? cols[kLokasi] : null;
              final key = nama.toLowerCase();
              if (!hasil.containsKey(key)) {
                hasil[key] = CustomerLama(nama, (lokasi?.isEmpty ?? true) ? null : lokasi);
              }
            }
          }
        }
      }
      return hasil.values.toList();
    } catch (e) {
      debugPrint('Berkas customer tidak terbaca: $e');
    }

    return const [];
  }

  static int _colIndexFromRef(String ref) {
    int col = 0;
    for (int i = 0; i < ref.length; i++) {
      final ch = ref.codeUnitAt(i);
      if (ch >= 65 && ch <= 90) {
        col = col * 26 + (ch - 64);
      } else {
        break;
      }
    }
    return col;
  }
}

/// ExcelService
/// Port dari ExcelService.kt
class ExcelService {
  /// Buat template Excel (.xlsx) resmi untuk pengisian Master Data Barang secara massal.
  /// Dilengkapi 2 baris contoh format pengisian yang valid.
  static Future<Uint8List> generateTemplateMasterBarang() async {
    final workbook = xls.Workbook();
    final sheet = workbook.worksheets[0];
    sheet.name = 'Template Master Barang';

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

    for (int i = 0; i < headers.length; i++) {
      sheet.getRangeByIndex(1, i + 1).setText(headers[i]);
      ExcelStyleHelper.styleHeader(sheet.getRangeByIndex(1, i + 1));
    }

    // Baris Contoh 1: Cup Oval
    final row1 = [
      'CUP-16-OVAL-7G',
      'Cup Oval 16oz (7gr)',
      'BODY',
      'Indopack',
      'PP',
      'Oval',
      'Cup Oval',
      '16oz (7gr)',
      'BENING',
    ];
    for (int i = 0; i < row1.length; i++) {
      sheet.getRangeByIndex(2, i + 1).setText(row1[i]);
      ExcelStyleHelper.styleData(sheet.getRangeByIndex(2, i + 1));
    }
    sheet.getRangeByIndex(2, 10).setNumber(539.0);
    sheet.getRangeByIndex(2, 11).setNumber(1250.0);
    sheet.getRangeByIndex(2, 12).setNumber(5000.0);
    sheet.getRangeByIndex(2, 13).setNumber(1000.0);
    ExcelStyleHelper.styleData(sheet.getRangeByIndex(2, 10), align: xls.HAlignType.right, numberFormat: '#,##0');
    ExcelStyleHelper.styleData(sheet.getRangeByIndex(2, 11), align: xls.HAlignType.right, numberFormat: '#,##0');
    ExcelStyleHelper.styleData(sheet.getRangeByIndex(2, 12), align: xls.HAlignType.right, numberFormat: '#,##0');
    ExcelStyleHelper.styleData(sheet.getRangeByIndex(2, 13), align: xls.HAlignType.right, numberFormat: '#,##0');

    // Baris Contoh 2: Tutup Dome
    final row2 = [
      'LID-DOME-95MM',
      'Tutup Dome 95mm (3gr)',
      'TUTUP',
      'Indopack',
      'PET',
      'Dome',
      'Lid Dome',
      '95mm',
      'BENING',
    ];
    for (int i = 0; i < row2.length; i++) {
      sheet.getRangeByIndex(3, i + 1).setText(row2[i]);
      ExcelStyleHelper.styleData(sheet.getRangeByIndex(3, i + 1));
    }
    sheet.getRangeByIndex(3, 10).setNumber(325.0);
    sheet.getRangeByIndex(3, 11).setNumber(450.0);
    sheet.getRangeByIndex(3, 12).setNumber(5000.0);
    sheet.getRangeByIndex(3, 13).setNumber(1000.0);
    ExcelStyleHelper.styleData(sheet.getRangeByIndex(3, 10), align: xls.HAlignType.right, numberFormat: '#,##0');
    ExcelStyleHelper.styleData(sheet.getRangeByIndex(3, 11), align: xls.HAlignType.right, numberFormat: '#,##0');
    ExcelStyleHelper.styleData(sheet.getRangeByIndex(3, 12), align: xls.HAlignType.right, numberFormat: '#,##0');
    ExcelStyleHelper.styleData(sheet.getRangeByIndex(3, 13), align: xls.HAlignType.right, numberFormat: '#,##0');

    for (int col = 1; col <= headers.length; col++) {
      sheet.autoFitColumn(col);
    }

    final bytes = workbook.saveAsStream();
    workbook.dispose();
    return Uint8List.fromList(bytes);
  }

  /// Membaca file Excel import master barang dari pengguna.
  /// Mengelompokkan produk menjadi produk baru dan produk yang diperbarui (jika kode sudah ada).
  static ParsedImportMasterBarang parseImportMasterBarangExcel(
    List<int> bytes,
    List<ProductEntity> existingProducts, {
    List<String> kataTutup = kataTutupBawaan,
  }) {
    final newProducts = <ProductEntity>[];
    final updatedProducts = <ProductEntity>[];
    final errors = <String>[];
    final existingMap = {for (final p in existingProducts) p.kodeBarang.toLowerCase(): p};

    try {
      final rows = xls.bacaBarisXlsx(bytes);
      if (rows.isEmpty) {
        return const ParsedImportMasterBarang(
          newProducts: [],
          updatedProducts: [],
          totalProcessed: 0,
          errors: ['File Excel kosong atau tidak terbaca!'],
        );
      }

      int headerRowIdx = -1;
      int colKode = -1;
      int colNama = -1;
      int colKategori = -1;
      int colMerk = -1;
      int colMaterial = -1;
      int colBottom = -1;
      int colModel = -1;
      int colUkuran = -1;
      int colWarna = -1;
      int colHargaBeli = -1;
      int colHargaJual = -1;
      int colStok = -1;
      int colRop = -1;

      for (int r = 0; r < rows.length && r < 5; r++) {
        final row = rows[r];
        for (int c = 0; c < row.length; c++) {
          final h = row[c].trim().toLowerCase();
          if (h.contains('kode')) colKode = c;
          if (h.contains('nama')) colNama = c;
          if (h.contains('kategori')) colKategori = c;
          if (h.contains('merk') || h.contains('brand')) colMerk = c;
          if (h.contains('material') || h.contains('bahan')) colMaterial = c;
          if (h.contains('bottom')) colBottom = c;
          if (h.contains('model')) colModel = c;
          if (h.contains('ukuran') || h.contains('size')) colUkuran = c;
          if (h.contains('warna')) colWarna = c;
          if (h.contains('beli') || h.contains('modal') || h.contains('hpp')) {
            colHargaBeli = c;
          } else if (h.contains('jual') || h.contains('harga')) {
            if (colHargaJual == -1) colHargaJual = c;
          }
          if (h.contains('stok') || h.contains('qty') || h.contains('jumlah')) colStok = c;
          if (h.contains('reorder') || h.contains('rop') || h.contains('point')) colRop = c;
        }
        if (colKode != -1) {
          headerRowIdx = r;
          break;
        }
      }

      if (colKode == -1) {
        return const ParsedImportMasterBarang(
          newProducts: [],
          updatedProducts: [],
          totalProcessed: 0,
          errors: ["Kolom 'Kode Barang' tidak ditemukan di header!"],
        );
      }

      String sel(List<String> r, int c, String def) =>
          c == -1 || c >= r.length || r[c].trim().isEmpty ? def : r[c].trim();

      // Sama dengan impor restock & mutasi: "1.000" = seribu, "312.5" dari sel .xlsx = 312,5.
      double parseNum(List<String> r, int c) => c == -1 || c >= r.length ? 0.0 : (ImporMutasiBank.angka(r[c]) ?? 0.0);
      String? isi(List<String> r, int c) => c == -1 || c >= r.length || r[c].trim().isEmpty ? null : r[c].trim();

      for (int r = headerRowIdx + 1; r < rows.length; r++) {
        final row = rows[r];
        if (row.isEmpty) continue;
        final rawKode = sel(row, colKode, '');
        if (rawKode.isEmpty || rawKode.toLowerCase().startsWith('contoh')) continue;

        final rawNama = sel(row, colNama, rawKode);
        final rawKategoriCell = sel(row, colKategori, '').toUpperCase();
        final kategori = rawKategoriCell.isNotEmpty
            ? rawKategoriCell
            : cocokTutup(rawKode, rawNama, kataTutup)
                ? 'TUTUP'
                : 'BODY';

        final rawMerk = sel(row, colMerk, 'Indopack');
        final rawMaterial = sel(row, colMaterial, 'PP');
        final rawBottom = sel(row, colBottom, 'Flat');
        final rawModel = sel(row, colModel, '-');
        final rawUkuran = sel(row, colUkuran, '-');
        final rawWarna = sel(row, colWarna, 'BENING');

        final hBeli = parseNum(row, colHargaBeli);
        final hJual = parseNum(row, colHargaJual);
        final stok = parseNum(row, colStok).toInt();
        final rawRop = parseNum(row, colRop).toInt();
        final rop = rawRop > 0 ? rawRop : 1000;

        final existing = existingMap[rawKode.toLowerCase()];
        // Barang yang sudah ada: hanya kolom yang ada & terisi yang mengubah datanya. Dulu barang diganti utuh,
        // jadi MOQ, ukuran dus, spesifikasi, dll. hilang dan sel kosong menimpa dengan nilai bawaan (PP, BENING, stok 0).
        final product = existing != null
            ? existing.copyWith(
                namaBarang: isi(row, colNama) ?? existing.namaBarang,
                kategori: isi(row, colKategori)?.toUpperCase() ?? existing.kategori,
                merk: isi(row, colMerk) ?? existing.merk,
                material: isi(row, colMaterial) ?? existing.material,
                bottomType: isi(row, colBottom) ?? existing.bottomType,
                model: isi(row, colModel) ?? existing.model,
                ukuran: isi(row, colUkuran) ?? existing.ukuran,
                warna: isi(row, colWarna) ?? existing.warna,
                harga: hJual > 0 ? hJual : existing.harga,
                hargaJual: hJual > 0 ? hJual : existing.hargaJual,
                hargaBeli: hBeli > 0 ? hBeli : existing.hargaBeli,
                isHargaBeliEstimasi: hBeli > 0 ? false : existing.isHargaBeliEstimasi,
                stockQty: isi(row, colStok) != null ? stok : existing.stockQty,
                reorderPoint: rawRop > 0 ? rawRop : existing.reorderPoint,
                updatedAt: DateTime.now().millisecondsSinceEpoch,
              )
            : ProductEntity(
          kodeBarang: rawKode,
          namaBarang: rawNama,
          merk: rawMerk,
          material: rawMaterial,
          bottomType: rawBottom,
          model: rawModel,
          ukuran: rawUkuran,
          warna: rawWarna,
          harga: hJual > 0 ? hJual : (existing?.harga ?? 0.0),
          hargaJual: hJual > 0 ? hJual : (existing?.hargaJual ?? 0.0),
          hargaBeli: hBeli > 0 ? hBeli : (existing?.hargaBeli ?? 0.0),
          isHargaBeliEstimasi: false,
          stockQty: colStok != -1 ? stok : (existing?.stockQty ?? 0),
          kategori: kategori,
          reorderPoint: rop,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        );

        if (existing != null) {
          updatedProducts.add(product);
        } else {
          newProducts.add(product);
        }
      }
    } catch (e) {
      errors.add('Error membaca file Excel: $e');
    }

    return ParsedImportMasterBarang(
      newProducts: newProducts,
      updatedProducts: updatedProducts,
      totalProcessed: newProducts.length + updatedProducts.length,
      errors: errors,
    );
  }

  /// Ekspor Master Katalog Barang
  /// Port dari ExcelReportExporter.exportMasterKatalogBarang
  /// Ranking customer (exportCustomerRankingExcel Kotlin) + rata-rata nilai pesanan (basket size).
  static Future<Uint8List> exportRankingCustomer(List<AnalisisCustomer> data, Map<String, CustomerEntity> customers) async {
    final workbook = xls.Workbook();
    final sheet = workbook.worksheets[0];
    sheet.name = 'Ranking Customer';
    const headers = ['Rank', 'ID Customer', 'Nama Customer', 'Nama Bisnis', 'No. Telepon', 'Kota / Alamat',
        'Total Omset (Rp)', 'Jumlah Pesanan', 'Rata-rata per Pesanan (Rp)', 'Sisa Piutang (Rp)', 'Status Piutang'];
    for (var i = 0; i < headers.length; i++) {
      sheet.getRangeByIndex(1, i + 1).setText(headers[i]);
      ExcelStyleHelper.styleHeader(sheet.getRangeByIndex(1, i + 1));
    }
    final urut = [...data]..sort((a, b) => b.omzet.compareTo(a.omzet));
    for (var i = 0; i < urut.length; i++) {
      final a = urut[i], c = customers[a.customerId], row = i + 2;
      sheet.getRangeByIndex(row, 1).setNumber((i + 1).toDouble());
      sheet.getRangeByIndex(row, 2).setText(a.customerId);
      sheet.getRangeByIndex(row, 3).setText(c?.namaCustomer ?? a.nama);
      sheet.getRangeByIndex(row, 4).setText(c?.namaBisnis ?? '');
      sheet.getRangeByIndex(row, 5).setText(c?.phone ?? '');
      sheet.getRangeByIndex(row, 6).setText((c?.lokasi ?? '').isNotEmpty ? c!.lokasi! : (c?.alamat ?? ''));
      sheet.getRangeByIndex(row, 7).setNumber(a.omzet);
      sheet.getRangeByIndex(row, 8).setNumber(a.jumlahPesanan.toDouble());
      sheet.getRangeByIndex(row, 9).setNumber(a.jumlahPesanan > 0 ? (a.omzet / a.jumlahPesanan).roundToDouble() : 0);
      sheet.getRangeByIndex(row, 10).setNumber(a.piutang);
      sheet.getRangeByIndex(row, 11).setText(a.piutang > 0.5 ? 'Belum Lunas' : 'Lunas / Tidak Ada');
      for (var col = 1; col <= headers.length; col++) {
        ExcelStyleHelper.styleData(sheet.getRangeByIndex(row, col),
            align: col >= 7 && col <= 10 ? xls.HAlignType.right : xls.HAlignType.left, numberFormat: col >= 7 && col <= 10 ? '#,##0' : null);
      }
    }
    for (var col = 1; col <= headers.length; col++) {
      sheet.autoFitColumn(col);
    }
    final bytes = workbook.saveAsStream();
    workbook.dispose();
    return Uint8List.fromList(bytes);
  }

  static Future<Uint8List> exportMasterKatalogBarang(List<ProductEntity> products) async {
    final workbook = xls.Workbook();
    final sheet = workbook.worksheets[0];
    sheet.name = 'Master Katalog Barang';

    final headers = [
      'Kode Barang',
      'Nama Barang',
      'Kategori',
      'Merk',
      'Material',
      'Bottom Type',
      'Model',
      'Ukuran',
      'Warna',
      'Harga Beli (Rp)',
      'Harga Jual (Rp)',
      'Stok (PCS)',
      'Reorder Point',
      'Status Stok',
    ];

    for (int i = 0; i < headers.length; i++) {
      sheet.getRangeByIndex(1, i + 1).setText(headers[i]);
      ExcelStyleHelper.styleHeader(sheet.getRangeByIndex(1, i + 1));
    }

    int row = 2;
    for (final p in products) {
      final statusStok = p.stockQty <= p.reorderPoint ? 'Kritis' : 'Aman';
      sheet.getRangeByIndex(row, 1).setText(p.kodeBarang);
      sheet.getRangeByIndex(row, 2).setText(p.namaBarang);
      sheet.getRangeByIndex(row, 3).setText(p.kategori);
      sheet.getRangeByIndex(row, 4).setText(p.merk);
      sheet.getRangeByIndex(row, 5).setText(p.material);
      sheet.getRangeByIndex(row, 6).setText(p.bottomType);
      sheet.getRangeByIndex(row, 7).setText(p.model);
      sheet.getRangeByIndex(row, 8).setText(p.ukuran);
      sheet.getRangeByIndex(row, 9).setText(p.warna);
      sheet.getRangeByIndex(row, 10).setNumber(p.hargaBeli);
      sheet.getRangeByIndex(row, 11).setNumber(p.hargaJual);
      sheet.getRangeByIndex(row, 12).setNumber(p.stockQty.toDouble());
      sheet.getRangeByIndex(row, 13).setNumber(p.reorderPoint.toDouble());
      sheet.getRangeByIndex(row, 14).setText(statusStok);

      for (int c = 1; c <= 9; c++) {
        ExcelStyleHelper.styleData(sheet.getRangeByIndex(row, c));
      }
      ExcelStyleHelper.styleData(sheet.getRangeByIndex(row, 10), align: xls.HAlignType.right, numberFormat: '#,##0');
      ExcelStyleHelper.styleData(sheet.getRangeByIndex(row, 11), align: xls.HAlignType.right, numberFormat: '#,##0');
      ExcelStyleHelper.styleData(sheet.getRangeByIndex(row, 12), align: xls.HAlignType.right, numberFormat: '#,##0');
      ExcelStyleHelper.styleData(sheet.getRangeByIndex(row, 13), align: xls.HAlignType.right, numberFormat: '#,##0');
      ExcelStyleHelper.styleData(sheet.getRangeByIndex(row, 14), align: xls.HAlignType.center);
      row++;
    }

    for (int col = 1; col <= headers.length; col++) {
      sheet.autoFitColumn(col);
    }

    final bytes = workbook.saveAsStream();
    workbook.dispose();
    return Uint8List.fromList(bytes);
  }
}

/// Satu baris perubahan harga dari Excel (PriceUpdateItemPreview Kotlin).
class PerubahanHarga {
  PerubahanHarga({
    required this.kodeBarang,
    required this.namaBarang,
    required this.beliLama,
    required this.beliBaru,
    required this.jualLama,
    required this.jualBaru,
    required this.ubahBeli,
    required this.ubahJual,
    required this.alasanMencurigakan,
  }) : dipilih = alasanMencurigakan.isEmpty;
  final String kodeBarang, namaBarang;
  final double beliLama, beliBaru, jualLama, jualBaru;
  final bool ubahBeli, ubahJual;

  /// Kosong = wajar. Isi = harga 0 atau berubah > 50% (tidak dicentang otomatis).
  final String alasanMencurigakan;
  bool dipilih;
}

class HasilUpdateHarga {
  const HasilUpdateHarga(this.berubah, this.tidakDikenal, this.tidakBerubah);
  final List<PerubahanHarga> berubah;
  final List<String> tidakDikenal;
  final int tidakBerubah;
}

/// Baca Excel update harga (parsePriceUpdateExcel Kotlin): kolom "Kode" wajib; "Beli/HPP/Modal" dan
/// "Jual" opsional; kalau hanya ada "Harga" dianggap harga jual. Baris header boleh tidak di baris pertama.
HasilUpdateHarga parseUpdateHargaExcel(List<int> bytes, List<ProductEntity> produk) {
  final rows = xls.bacaBarisXlsx(bytes);
  final hi = rows.indexWhere((r) => r.any((c) => c.toLowerCase().contains('kode')));
  if (hi < 0) throw ArgumentError("Kolom 'Kode Barang' tidak ditemukan di header Excel!");
  final h = rows[hi].map((c) => c.trim().toLowerCase()).toList();
  int kol(bool Function(String) f) => h.indexWhere(f);
  final cKode = kol((x) => x.contains('kode'));
  var cBeli = kol((x) => x.contains('beli') || x.contains('hpp') || x.contains('modal'));
  var cJual = kol((x) => x.contains('jual'));
  final cHarga = kol((x) => x.contains('harga') && !x.contains('beli') && !x.contains('jual'));
  if (cBeli < 0 && cJual < 0 && cHarga >= 0) cJual = cHarga;
  double? angkaSel(List<String> r, int c) {
    if (c < 0 || c >= r.length) return null;
    final t = r[c].replaceAll('Rp', '').trim();
    if (t.isEmpty) return null;
    return double.tryParse(t) ?? double.tryParse(t.replaceAll('.', '').replaceAll(',', '.'));
  }

  final peta = {for (final p in produk) p.kodeBarang.trim().toLowerCase(): p};
  final berubah = <PerubahanHarga>[], asing = <String>[];
  var sama = 0;
  for (final r in rows.skip(hi + 1)) {
    if (cKode >= r.length) continue;
    final kode = r[cKode].trim();
    if (kode.isEmpty) continue;
    final p = peta[kode.toLowerCase()];
    if (p == null) {
      asing.add(kode);
      continue;
    }
    final beliLama = p.hargaBeli, jualLama = p.hargaJual > 0 ? p.hargaJual : p.harga;
    final beli = angkaSel(r, cBeli), jual = angkaSel(r, cJual);
    final ubahBeli = beli != null && (beli - beliLama).abs() >= 0.01;
    final ubahJual = jual != null && (jual - jualLama).abs() >= 0.01;
    if (!ubahBeli && !ubahJual) {
      sama++;
      continue;
    }
    final alasan = <String>[];
    void cek(bool ubah, double baru, double lama, String nama) {
      if (!ubah) return;
      if (baru <= 0) {
        alasan.add('Harga $nama Rp 0');
      } else if (lama > 0 && ((baru - lama) / lama * 100).abs() > 50) {
        alasan.add('$nama berubah ${((baru - lama) / lama * 100).toStringAsFixed(0)}%');
      }
    }
    cek(ubahBeli, beli ?? 0, beliLama, 'Beli');
    cek(ubahJual, jual ?? 0, jualLama, 'Jual');
    berubah.add(PerubahanHarga(
      kodeBarang: p.kodeBarang,
      namaBarang: p.namaBarang,
      beliLama: beliLama,
      beliBaru: ubahBeli ? beli : beliLama,
      jualLama: jualLama,
      jualBaru: ubahJual ? jual : jualLama,
      ubahBeli: ubahBeli,
      ubahJual: ubahJual,
      alasanMencurigakan: alasan.join(', '),
    ));
  }
  return HasilUpdateHarga(berubah, asing, sama);
}
