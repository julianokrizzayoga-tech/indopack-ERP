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
  static const String headerHex = '#8E0E24';
  static const String titleAccentHex = '#8E0E24';
  static const String textDarkHex = '111827';
  static const String rupiahFormat = '_("Rp"* #,##0_);_("Rp"* (#,##0);_("Rp"* "-"_);_(@_)';

  static void styleTitle(xls.Range range) {
    range.cellStyle
      ..backColor = '8E0E24'
      ..fontColor = 'FFFFFF'
      ..bold = true
      ..fontSize = 14
      ..hAlign = xls.HAlignType.left
      ..vAlign = xls.VAlignType.center
      ..indent = 1
      ..borderBottom = xls.LineStyle.medium
      ..borderColor = '8E0E24';
    range.cellStyle.borders.all.lineStyle = xls.LineStyle.none;
  }

  static void styleSubBanner(xls.Range range) {
    range.cellStyle
      ..backColor = 'FDF2F4'
      ..fontColor = '8E0E24'
      ..fontSize = 11
      ..bold = true
      ..hAlign = xls.HAlignType.left
      ..vAlign = xls.VAlignType.center
      ..indent = 1;
    range.cellStyle.borders.all.lineStyle = xls.LineStyle.none;
  }

  static void styleHeader(xls.Range range) {
    range.cellStyle.backColor = headerHex;
    range.cellStyle.fontColor = 'FFFFFF';
    range.cellStyle.fontSize = 10.5;
    range.cellStyle.bold = true;
    range.cellStyle.hAlign = xls.HAlignType.center;
    range.cellStyle.vAlign = xls.VAlignType.center;
    range.cellStyle.wrap = true;
    range.cellStyle.borders.all.lineStyle = xls.LineStyle.thin;
    range.cellStyle.borderTop = xls.LineStyle.thin;
    range.cellStyle.borderBottom = xls.LineStyle.medium;
  }

  static void styleData(
    xls.Range range, {
    xls.HAlignType align = xls.HAlignType.left,
    String? numberFormat,
    bool bold = false,
    bool zebra = false,
  }) {
    range.cellStyle.backColor = zebra ? 'F9FAFB' : 'FFFFFF';
    range.cellStyle.fontColor = textDarkHex;
    range.cellStyle.hAlign = align;
    range.cellStyle.vAlign = xls.VAlignType.center;
    if (align == xls.HAlignType.left) {
      range.cellStyle.indent = 1;
    }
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
      sheet.setMinimumRowHeight(1, 28);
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
      sheet.setMinimumRowHeight(1, 28);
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
      sheet.setMinimumRowHeight(1, 28);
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

  /// Ekspor laporan performa produksi / operator ke .xlsx (jam mulai-selesai, target, jadi, reject, efisiensi).
  static Future<Uint8List> exportPerformaProduksi(
    List<ProductionTaskEntity> tasks, {
    String? periodeLabel,
    String Function(ProductionTaskEntity)? customerOf,
  }) async {
    final workbook = xls.Workbook();
    final sheet = workbook.worksheets[0];
    sheet.name = 'Performa Produksi';
    const headers = [
      'No. Tugas / WO',
      'Customer / Sumber',
      'Barang',
      'Operator',
      'Tanggal Selesai',
      'Jam Mulai',
      'Jam Selesai',
      'Durasi',
      'Target (pcs)',
      'Hasil Jadi (pcs)',
      'Reject (pcs)',
      'Lebih (pcs)',
      'Status',
    ];
    for (var i = 0; i < headers.length; i++) {
      sheet.getRangeByIndex(1, i + 1).setText(headers[i]);
      sheet.setMinimumRowHeight(1, 28);
      ExcelStyleHelper.styleHeader(sheet.getRangeByIndex(1, i + 1));
    }
    String fmtJam(int? ms) {
      if (ms == null || ms <= 0) return '-';
      final d = DateTime.fromMillisecondsSinceEpoch(ms);
      return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }
    String fmtTgl(int? ms) {
      if (ms == null || ms <= 0) return '-';
      final d = DateTime.fromMillisecondsSinceEpoch(ms);
      return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
    String fmtDur(int? mulai, int? selesai) {
      if (mulai == null || selesai == null || selesai <= mulai) return '-';
      final m = ((selesai - mulai) / 60000).round();
      final j = m ~/ 60;
      final s = m % 60;
      return j > 0 ? '${j}j ${s}m' : '${s}m';
    }

    for (var i = 0; i < tasks.length; i++) {
      final t = tasks[i];
      final row = i + 2;
      final cust = customerOf?.call(t) ?? (t.isAutoMTO ? 'Pesanan' : 'Tugas Manual');
      sheet.getRangeByIndex(row, 1).setText(t.nomorTask);
      sheet.getRangeByIndex(row, 2).setText(cust);
      sheet.getRangeByIndex(row, 3).setText(t.namaBarang);
      sheet.getRangeByIndex(row, 4).setText((t.operator ?? '').isEmpty ? '-' : t.operator!);
      sheet.getRangeByIndex(row, 5).setText(fmtTgl(t.selesaiTimestamp ?? t.createdAt));
      sheet.getRangeByIndex(row, 6).setText(fmtJam(t.mulaiTimestamp));
      sheet.getRangeByIndex(row, 7).setText(fmtJam(t.selesaiTimestamp));
      sheet.getRangeByIndex(row, 8).setText(fmtDur(t.mulaiTimestamp, t.selesaiTimestamp));
      sheet.getRangeByIndex(row, 9).setNumber(t.qtyTarget.toDouble());
      sheet.getRangeByIndex(row, 10).setNumber((t.qtyJadi > 0 ? t.qtyJadi : t.qtyTarget).toDouble());
      sheet.getRangeByIndex(row, 11).setNumber(t.qtyReject.toDouble());
      sheet.getRangeByIndex(row, 12).setNumber(t.qtyLebih.toDouble());
      sheet.getRangeByIndex(row, 13).setText(t.status);
      for (var col = 1; col <= headers.length; col++) {
        final isNum = col >= 9 && col <= 12;
        ExcelStyleHelper.styleData(
          sheet.getRangeByIndex(row, col),
          align: isNum ? xls.HAlignType.right : xls.HAlignType.left,
          numberFormat: isNum ? '#,##0' : null,
        );
      }
    }
    for (var col = 1; col <= headers.length; col++) {
      sheet.autoFitColumn(col);
    }
    final bytes = workbook.saveAsStream();
    workbook.dispose();
    return Uint8List.fromList(bytes);
  }

  /// Ekspor daftar Piutang Customer atau Hutang Supplier ke Excel (.xlsx).
  static Future<Uint8List> exportHutangPiutangRows({
    required bool isPiutang,
    required List<Map<String, dynamic>> rows,
  }) async {
    final workbook = xls.Workbook();
    final sheet = workbook.worksheets[0];
    sheet.name = isPiutang ? 'Laporan Piutang' : 'Laporan Hutang';

    final headers = [
      'No',
      isPiutang ? 'Customer / Debitur' : 'Supplier / Pihak',
      'Sumber / Referensi',
      'Tanggal',
      'Jatuh Tempo',
      'Total Tagihan',
      'Sudah Dibayar',
      isPiutang ? 'Sisa Piutang' : 'Sisa Hutang',
      'Status',
      'Catatan',
    ];
    for (var i = 0; i < headers.length; i++) {
      sheet.getRangeByIndex(1, i + 1).setText(headers[i]);
      sheet.setMinimumRowHeight(1, 28);
      ExcelStyleHelper.styleHeader(sheet.getRangeByIndex(1, i + 1));
    }

    double sumTotal = 0;
    double sumBayar = 0;
    double sumSisa = 0;

    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final rowIdx = i + 2;
      final total = (r['total'] as num?)?.toDouble() ?? 0.0;
      final bayar = (r['sudahBayar'] as num?)?.toDouble() ?? 0.0;
      final sisa = (r['sisa'] as num?)?.toDouble() ?? (total - bayar).clamp(0.0, double.infinity);
      sumTotal += total;
      sumBayar += bayar;
      sumSisa += sisa;

      sheet.getRangeByIndex(rowIdx, 1).setNumber((i + 1).toDouble());
      sheet.getRangeByIndex(rowIdx, 2).setText((r['pihak'] ?? '-').toString());
      sheet.getRangeByIndex(rowIdx, 3).setText((r['referensi'] ?? '-').toString());
      sheet.getRangeByIndex(rowIdx, 4).setText((r['tanggal'] ?? '-').toString());
      sheet.getRangeByIndex(rowIdx, 5).setText((r['jatuhTempo'] ?? '-').toString());
      sheet.getRangeByIndex(rowIdx, 6).setNumber(total);
      sheet.getRangeByIndex(rowIdx, 7).setNumber(bayar);
      sheet.getRangeByIndex(rowIdx, 8).setNumber(sisa);
      sheet.getRangeByIndex(rowIdx, 9).setText((r['status'] ?? '-').toString());
      sheet.getRangeByIndex(rowIdx, 10).setText((r['catatan'] ?? '-').toString());

      for (var col = 1; col <= headers.length; col++) {
        final isCurr = col >= 6 && col <= 8;
        ExcelStyleHelper.styleData(
          sheet.getRangeByIndex(rowIdx, col),
          align: (col == 1 || isCurr) ? xls.HAlignType.right : xls.HAlignType.left,
          numberFormat: isCurr ? '"Rp "#,##0' : (col == 1 ? '#,##0' : null),
        );
      }
    }

    final totalRow = rows.length + 2;
    sheet.getRangeByIndex(totalRow, 2).setText('TOTAL (${rows.length} data)');
    sheet.getRangeByIndex(totalRow, 6).setNumber(sumTotal);
    sheet.getRangeByIndex(totalRow, 7).setNumber(sumBayar);
    sheet.getRangeByIndex(totalRow, 8).setNumber(sumSisa);
    for (var col = 1; col <= headers.length; col++) {
      final isCurr = col >= 6 && col <= 8;
      ExcelStyleHelper.styleData(
        sheet.getRangeByIndex(totalRow, col),
        align: isCurr ? xls.HAlignType.right : xls.HAlignType.left,
        numberFormat: isCurr ? '"Rp "#,##0' : null,
      );
      sheet.getRangeByIndex(totalRow, col).cellStyle.bold = true;
    }

    for (var col = 1; col <= headers.length; col++) {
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

double? _angkaSel(List<String> r, int c) {
  if (c < 0 || c >= r.length) return null;
  final s = r[c].trim().replaceAll(RegExp(r'[Rp\s]'), '');
  if (s.isEmpty) return null;
  if (RegExp(r'^-?\d{1,3}(\.\d{3})+(,\d+)?$').hasMatch(s)) {
    return double.tryParse(s.replaceAll('.', '').replaceAll(',', '.'));
  }
  return double.tryParse(s.replaceAll(',', ''));
}

class BarisImporStokHarian {
  const BarisImporStokHarian({
    required this.kodeBarang,
    required this.namaBarang,
    required this.tipe,
    required this.qty,
    required this.tanggal,
    required this.referensi,
    this.hargaSatuan,
  });

  final String kodeBarang;
  final String namaBarang;
  final String tipe; // MASUK | KELUAR | RETUR
  final int qty;
  final String tanggal;
  final String referensi;
  final double? hargaSatuan;
}

class HasilImporStokHarian {
  const HasilImporStokHarian(this.baris, this.galat);
  final List<BarisImporStokHarian> baris;
  final List<String> galat;
}

/// Baca log barang masuk/keluar harian dari file Excel (.xlsx).
HasilImporStokHarian parseImportStokHarianExcel(
  List<int> bytes,
  List<ProductEntity> products, {
  String? tanggalDefault,
}) {
  final rows = xls.bacaBarisXlsx(bytes);
  if (rows.isEmpty) {
    return const HasilImporStokHarian([], ['Berkas Excel kosong atau tidak terbaca.']);
  }
  final byKode = {for (final p in products) p.kodeBarang.trim().toUpperCase(): p};
  int hIdx = -1;
  int cKode = -1, cTipe = -1, cQty = -1, cMasuk = -1, cKeluar = -1, cTgl = -1, cRef = -1, cHarga = -1;

  for (var i = 0; i < rows.length && i < 15; i++) {
    final norm = rows[i].map((e) => e.trim().toLowerCase()).toList();
    final idxKode = norm.indexWhere((h) => h == 'kode' || h == 'kode barang' || h == 'sku');
    final idxQty = norm.indexWhere((h) => h == 'qty' || h == 'jumlah' || h == 'pcs');
    final idxMasuk = norm.indexWhere((h) => h == 'masuk' || h == 'qty masuk');
    final idxKeluar = norm.indexWhere((h) => h == 'keluar' || h == 'qty keluar');
    if (idxKode >= 0 && (idxQty >= 0 || idxMasuk >= 0 || idxKeluar >= 0)) {
      hIdx = i;
      cKode = idxKode;
      cQty = idxQty;
      cMasuk = idxMasuk;
      cKeluar = idxKeluar;
      cTipe = norm.indexWhere((h) => h == 'tipe' || h == 'jenis' || h == 'arah');
      cTgl = norm.indexWhere((h) => h.contains('tanggal') || h == 'tgl');
      cRef = norm.indexWhere((h) => h.contains('referensi') || h.contains('keterangan') || h.contains('catatan') || h == 'ref');
      cHarga = norm.indexWhere((h) => h.contains('harga'));
      break;
    }
  }

  if (hIdx < 0) {
    return const HasilImporStokHarian(
      [],
      ['Header tidak dikenali. Wajib ada kolom "Kode Barang" dan "Qty" (atau kolom "Masuk"/"Keluar").'],
    );
  }

  final hasil = <BarisImporStokHarian>[];
  final galat = <String>[];
  final defTgl = tanggalDefault ?? DateTime.now().toIso8601String().substring(0, 10);

  String sel(List<String> r, int c) => (c >= 0 && c < r.length) ? r[c].trim() : '';

  for (var i = hIdx + 1; i < rows.length; i++) {
    final r = rows[i];
    final kodeRaw = sel(r, cKode);
    if (kodeRaw.isEmpty || kodeRaw.toUpperCase().startsWith('TOTAL')) continue;
    final prod = byKode[kodeRaw.toUpperCase()];
    if (prod == null) {
      galat.add('Baris ${i + 1}: kode "$kodeRaw" tidak ditemukan di master barang.');
      continue;
    }

    final tglRaw = sel(r, cTgl);
    final tgl = tglRaw.isEmpty ? defTgl : tglRaw;
    final refRaw = sel(r, cRef);
    final ref = refRaw.isEmpty ? 'Impor Stok Harian' : refRaw;
    final harga = cHarga >= 0 ? _angkaSel(r, cHarga) : null;

    if (cMasuk >= 0 || cKeluar >= 0) {
      final qMasuk = cMasuk >= 0 ? (_angkaSel(r, cMasuk)?.round() ?? 0) : 0;
      final qKeluar = cKeluar >= 0 ? (_angkaSel(r, cKeluar)?.round() ?? 0) : 0;
      if (qMasuk > 0) {
        hasil.add(BarisImporStokHarian(
          kodeBarang: prod.kodeBarang,
          namaBarang: prod.namaBarang,
          tipe: 'MASUK',
          qty: qMasuk,
          tanggal: tgl,
          referensi: ref,
          hargaSatuan: harga,
        ));
      }
      if (qKeluar > 0) {
        hasil.add(BarisImporStokHarian(
          kodeBarang: prod.kodeBarang,
          namaBarang: prod.namaBarang,
          tipe: 'KELUAR',
          qty: qKeluar,
          tanggal: tgl,
          referensi: ref,
          hargaSatuan: harga,
        ));
      }
      if (qMasuk <= 0 && qKeluar <= 0) {
        galat.add('Baris ${i + 1}: qty masuk/keluar kosong atau <= 0.');
      }
      continue;
    }

    final q = _angkaSel(r, cQty)?.round() ?? 0;
    if (q <= 0) {
      galat.add('Baris ${i + 1}: Qty harus > 0.');
      continue;
    }
    final tipeRaw = sel(r, cTipe).toUpperCase();
    final tipe = switch (tipeRaw) {
      'MASUK' || 'IN' => 'MASUK',
      'RETUR' => 'RETUR',
      _ => 'KELUAR',
    };
    hasil.add(BarisImporStokHarian(
      kodeBarang: prod.kodeBarang,
      namaBarang: prod.namaBarang,
      tipe: tipe,
      qty: q,
      tanggal: tgl,
      referensi: ref,
      hargaSatuan: harga,
    ));
  }

  return HasilImporStokHarian(hasil, galat);
}

class BarisImporHutangPiutang {
  const BarisImporHutangPiutang({
    required this.tipe,
    required this.pihak,
    required this.nominal,
    required this.tanggal,
    this.jatuhTempo,
    required this.status,
    required this.keterangan,
    this.nomorFaktur,
  });

  final String tipe; // HUTANG | PIUTANG
  final String pihak;
  final double nominal;
  final String tanggal;
  final String? jatuhTempo;
  final String status;
  final String keterangan;
  final String? nomorFaktur;
}

class HasilImporHutangPiutang {
  const HasilImporHutangPiutang(this.baris, this.galat);
  final List<BarisImporHutangPiutang> baris;
  final List<String> galat;
}

/// Baca daftar Hutang/Piutang dari file Excel (.xlsx), kompatibel dengan hasil ekspor `exportHutangPiutangRows`.
HasilImporHutangPiutang parseImportHutangPiutangExcel(
  List<int> bytes, {
  required bool defaultPiutang,
  String? tanggalDefault,
}) {
  final rows = xls.bacaBarisXlsx(bytes);
  if (rows.isEmpty) {
    return const HasilImporHutangPiutang([], ['Berkas Excel kosong atau tidak terbaca.']);
  }

  int hIdx = -1;
  int cPihak = -1, cRef = -1, cTgl = -1, cJt = -1, cSisa = -1, cTotal = -1, cStatus = -1, cKet = -1, cTipe = -1;

  for (var i = 0; i < rows.length && i < 15; i++) {
    final norm = rows[i].map((e) => e.trim().toLowerCase()).toList();
    final idxPihak = norm.indexWhere((h) => h.contains('pihak') || h.contains('supplier') || h.contains('customer') || h.contains('debitur') || h == 'nama');
    final idxSisa = norm.indexWhere((h) => h.contains('sisa') || h == 'nominal');
    final idxTotal = norm.indexWhere((h) => h.contains('total') || h.contains('nominal'));
    if (idxPihak >= 0 && (idxSisa >= 0 || idxTotal >= 0)) {
      hIdx = i;
      cPihak = idxPihak;
      cSisa = idxSisa;
      cTotal = idxTotal;
      cRef = norm.indexWhere((h) => h.contains('referensi') || h.contains('faktur') || h.contains('sumber'));
      cTgl = norm.indexWhere((h) => h == 'tanggal' || h == 'tgl');
      cJt = norm.indexWhere((h) => h.contains('jatuh tempo'));
      cStatus = norm.indexWhere((h) => h == 'status');
      cKet = norm.indexWhere((h) => h.contains('catatan') || h.contains('keterangan'));
      cTipe = norm.indexWhere((h) => h == 'tipe' || h == 'jenis');
      break;
    }
  }

  if (hIdx < 0) {
    return const HasilImporHutangPiutang(
      [],
      ['Header tidak dikenali. Wajib ada kolom "Customer / Supplier / Pihak" dan "Sisa / Total Tagihan / Nominal".'],
    );
  }

  final hasil = <BarisImporHutangPiutang>[];
  final galat = <String>[];
  final defTgl = tanggalDefault ?? DateTime.now().toIso8601String().substring(0, 10);
  String sel(List<String> r, int c) => (c >= 0 && c < r.length) ? r[c].trim() : '';

  for (var i = hIdx + 1; i < rows.length; i++) {
    final r = rows[i];
    final pihak = sel(r, cPihak);
    if (pihak.isEmpty || pihak == '-' || pihak.toUpperCase().startsWith('TOTAL')) continue;

    final nominal = (cSisa >= 0 ? _angkaSel(r, cSisa) : null) ?? (cTotal >= 0 ? _angkaSel(r, cTotal) : null) ?? 0.0;
    if (nominal <= 0) {
      galat.add('Baris ${i + 1} ($pihak): nominal <= 0 dilewati.');
      continue;
    }

    final tipeRaw = sel(r, cTipe).toUpperCase();
    final tipe = tipeRaw == 'PIUTANG'
        ? 'PIUTANG'
        : (tipeRaw == 'HUTANG' ? 'HUTANG' : (defaultPiutang ? 'PIUTANG' : 'HUTANG'));
    final statusRaw = sel(r, cStatus);
    final status = statusRaw.toLowerCase().contains('lunas') && !statusRaw.toLowerCase().contains('belum')
        ? 'Lunas'
        : 'Belum Lunas';
    final tglRaw = sel(r, cTgl);
    final jtRaw = sel(r, cJt);
    final refRaw = sel(r, cRef);
    final ketRaw = sel(r, cKet);

    hasil.add(BarisImporHutangPiutang(
      tipe: tipe,
      pihak: pihak,
      nominal: nominal,
      tanggal: (tglRaw.isEmpty || tglRaw == '-') ? defTgl : tglRaw,
      jatuhTempo: (jtRaw.isEmpty || jtRaw == '-') ? null : jtRaw,
      status: status,
      keterangan: (ketRaw.isEmpty || ketRaw == '-') ? 'Impor Excel ($pihak)' : ketRaw,
      nomorFaktur: (refRaw.isEmpty || refRaw == '-') ? null : refRaw,
    ));
  }

  return HasilImporHutangPiutang(hasil, galat);
}
