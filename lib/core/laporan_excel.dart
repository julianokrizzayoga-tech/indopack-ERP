// Laporan Excel = port 1:1 app Kotlin: utils/ExcelStyleHelper.kt, export/ExcelReportExporter.kt,
// export/LaporanKeuanganExcel.kt, ExcelService.exportMasterlistIndopack, dan
// ReportsViewModel.exportReport (8 modul). Kolom, urutan sheet, gaya, dan rumus TOTAL sama dengan template Kotlin.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import 'akuntansi.dart';
import 'entities.dart';
import 'indopack_repository.dart';
import 'jadwal_produksi.dart';
import 'laporan_indopack.dart';
import 'laporan_ppn_excel.dart';
import 'xlsx.dart' as xls;

const _bulanId = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
const _bulanEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// Modul laporan sama dengan pilihan di ExportReportsScreen Kotlin (reportType 0-7).
enum ModulLaporan {
  pembukuanIndopack('Pembukuan format Indopack', 'PEMBUKUAN_INDOPACK_LESTARI'),
  stokIndopack('Stock Cup format Indopack', 'STOCK_CUP_INDOPACK_LESTARI'),
  ppnBulanan('Rekap PPN bulanan', 'REKAP_PPN_BULANAN'),
  masterKatalog('Master Katalog Barang', 'Master_Katalog_Barang'),
  rekapMutasi('Rekap Mutasi Stok', 'Rekap_Mutasi_Stok'),
  kartuStok('Kartu Stok (Audit)', 'Kartu_Stok_Audit'),
  bukuKas('Buku Kas & Laporan Keuangan', 'Buku_Kas_Arus_Kas'),
  masterlist('Master List Customer & HPP', 'Masterlist_Indopack'),
  restockMasuk('Restock Barang Masuk', 'Restock_Barang_Masuk'),
  stockOpname('Stock Opname', 'Stock_Opname'),
  kinerjaOperator('Kinerja Operator', 'Kinerja_Operator');

  const ModulLaporan(this.judul, this.awalanFile);
  final String judul;
  final String awalanFile;
}

/// Periode preset seperti getDatesForPreset Kotlin.
(String, String) periodePreset(String preset, [DateTime? sekarang]) {
  final n = sekarang ?? DateTime.now();
  String iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  return switch (preset) {
    'Tutup buku (tgl 5)' => periodeIndopack(n),
    '7 Hari Terakhir' => (iso(n.subtract(const Duration(days: 7))), iso(n)),
    'Bulan Lalu' => (iso(DateTime(n.year, n.month - 1, 1)), iso(DateTime(n.year, n.month, 0))),
    'Bulan Ini' => (iso(DateTime(n.year, n.month, 1)), iso(n)),
    _ => ('2020-01-01', '2030-12-31'),
  };
}

/// Format Indopack punya kolom per hari. Pilihan "Semua" dan rentang panjang memakai periode tutup buku berjalan.
(String, String) _periodeHarian(String dari, String sampai) {
  final a = DateTime.tryParse(dari), b = DateTime.tryParse(sampai);
  return a == null || b == null || b.difference(a).inDays > 62 ? periodeIndopack() : (dari, sampai);
}

DateTime _tgl(String? s) => DateTime.tryParse(normalTanggal(s ?? '')) ?? DateTime.now();
String _tglIso(String s) => normalTanggal(s);
bool _diRentang(String s, String dari, String sampai) {
  final t = _tglIso(s);
  return t.compareTo(dari) >= 0 && t.compareTo(sampai) <= 0;
}

double _serial(DateTime d) => DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second).difference(DateTime.utc(1899, 12, 30)).inSeconds / 86400.0;

String _huruf(int c) {
  var s = '';
  for (var n = c; n > 0; n = (n - 1) ~/ 26) {
    s = String.fromCharCode(65 + (n - 1) % 26) + s;
  }
  return s;
}

String _ribuan(int v) => v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

int _panjangRibuan(num v) {
  final d = v.round().abs().toString().length;
  return d + (d - 1) ~/ 3 + (v < 0 ? 1 : 0);
}

// ───────────────────────── Gaya (ExcelStyleHelper) ─────────────────────────

class _G {
  const _G({
    this.bold = false,
    this.italic = false,
    this.size = 10,
    this.warna,
    this.latar,
    this.rata,
    this.fmt,
    this.indent = 0,
    this.kotak = false,
    this.atas = xls.LineStyle.none,
    this.bawah = xls.LineStyle.none,
    this.tengahV = false,
    this.wrap = false,
  });
  final bool bold, italic, kotak, tengahV, wrap;
  final double size;
  final String? warna, latar, fmt;
  final xls.HAlignType? rata;
  final int indent;
  final xls.LineStyle atas, bawah;

  _G dengan({String? fmt, xls.HAlignType? rata}) => _G(
        bold: bold,
        italic: italic,
        size: size,
        warna: warna,
        latar: latar,
        rata: rata ?? this.rata,
        fmt: fmt ?? this.fmt,
        indent: indent,
        kotak: kotak,
        atas: atas,
        bawah: bawah,
        tengahV: tengahV,
      );

  void pasang(xls.CellStyle s) {
    s
      ..bold = bold
      ..italic = italic
      ..fontSize = size
      ..fontColor = warna
      ..backColor = latar
      ..hAlign = rata
      ..vAlign = tengahV ? xls.VAlignType.center : null
      ..numberFormat = fmt
      ..indent = rata == xls.HAlignType.left ? math.max(1, indent) : indent
      ..wrap = wrap
      ..borderTop = atas
      ..borderBottom = bawah;
    s.borders.all.lineStyle = kotak ? xls.LineStyle.thin : xls.LineStyle.none;
  }
}

const _rupiah = '_("Rp"* #,##0_);_("Rp"* (#,##0);_("Rp"* "-"_);_(@_)';
const _qty = '#,##0';
const _persen = '0.0%';
const _tanggal = 'dd/mm/yyyy';
// Standar Visual Korporat Bersih PT IndoPack Lestari (mengikuti 10_STOCK_OPNAME_SIMULASI.xlsx):
const _merahAksen = '8E0E24';
const _putih = 'FFFFFF';
const _abuHeader = 'F3F4F6';
const _pinkSubBanner = 'FDF2F4';
const _teksGelap = '111827';

/// Logo untuk baris judul tabel; diisi LaporanExcel.buat sebelum menulis sheet.
/// shortcut: variabel modul, aman selama laporan dibuat satu per satu; jadikan parameter bila dibuat paralel.
List<int>? _logoLaporan;

const _header = _G(bold: true, size: 10.5, wrap: true, latar: _merahAksen, warna: _putih, rata: xls.HAlignType.center, kotak: true, atas: xls.LineStyle.thin, bawah: xls.LineStyle.medium, tengahV: true);
const _teks = _G(kotak: true, tengahV: true, rata: xls.HAlignType.left);
const _teksTengah = _G(kotak: true, tengahV: true, rata: xls.HAlignType.center);
const _uang = _G(kotak: true, tengahV: true, rata: xls.HAlignType.right, fmt: _rupiah);
const _jumlah = _G(kotak: true, tengahV: true, rata: xls.HAlignType.right, fmt: _qty);
const _pct = _G(kotak: true, tengahV: true, rata: xls.HAlignType.right, fmt: _persen);
const _tgal = _G(kotak: true, tengahV: true, rata: xls.HAlignType.center, fmt: _tanggal);
const _peringatan = _G(bold: true, kotak: true, tengahV: true, rata: xls.HAlignType.right, warna: _merahAksen);
const _totalDasar = _G(bold: true, size: 10.5, latar: _abuHeader, warna: _teksGelap, rata: xls.HAlignType.right, kotak: true, atas: xls.LineStyle.thin, bawah: xls.LineStyle.medium, tengahV: true);
const _banner = _G(bold: true, latar: _pinkSubBanner, warna: _merahAksen, rata: xls.HAlignType.left, kotak: true, bawah: xls.LineStyle.thin, tengahV: true);
const _ringkasLabel = _G(bold: true, latar: _abuHeader, warna: _teksGelap, rata: xls.HAlignType.left, kotak: true, atas: xls.LineStyle.thin, bawah: xls.LineStyle.medium, tengahV: true);
void _kopEkspor(xls.Worksheet ws, String judul, int sampaiKol, List<int>? logo) {
  ws
    ..showGridlines = true
    ..fitToWidth = true
    ..applyIndoPackBanner(baris: 1, jumlahBaris: 1, kiri: 1,
        kanan: math.max(2, sampaiKol), judul: judul, logo: logo);
}

/// Satu sheet tabel: tulis sel, header di baris 2, baris TOTAL dengan rumus SUM, lebar kolom otomatis.
class _Tabel {
  _Tabel(this.ws);
  final xls.Worksheet ws;
  final _len = <int, int>{};
  final _angka = <int, Map<int, double>>{};
  final _kolomBaris = <int, int>{};

  void sel(int r, int c, Object? v, _G g) {
    final range = ws.getRangeByIndex(r, c);
    if (v is num) {
      range.setNumber(v.toDouble());
      _angka.putIfAbsent(c, () => {})[r] = v.toDouble();
    } else if (v is DateTime) {
      range.setNumber(_serial(v));
    } else if (v != null) {
      range.setText(v.toString());
    }
    g.pasang(range.cellStyle);
    if (v is String && g.rata == null && c == 1) {
      range.cellStyle
        ..hAlign = xls.HAlignType.left
        ..vAlign = xls.VAlignType.center
        ..indent = math.max(1, g.indent);
    }
    if (identical(g, _header)) {
      ws.setMinimumRowHeight(r, 28);
    } else if (r > 2) {
      ws.setMinimumRowHeight(r, 22);
    }
    final f = g.fmt ?? '';
    final n = switch (v) {
      DateTime() => 10,
      num() when f.contains('%') => '${(v * 100).toStringAsFixed(1)}%'.length,
      num() when f.contains('Rp') => 3 + _panjangRibuan(v),
      num() => _panjangRibuan(v),
      _ => (v?.toString() ?? '').split('\n').fold(0, (m, s) => math.max(m, s.length)),
    };
    _len[c] = math.max(_len[c] ?? 8, n);
    _kolomBaris[r] = math.max(_kolomBaris[r] ?? 0, c);
  }

  void header(List<String> kolom, {int baris = 2}) {
    if (baris == 2) judul(kolom.length);
    ws.setMinimumRowHeight(baris, 28);
    for (var i = 0; i < kolom.length; i++) {
      sel(baris, i + 1, kolom[i], _header);
    }
  }

  void judul(int sampaiKol) =>
      _kopEkspor(ws, '${ws.name.toUpperCase()} · INDOPACK LESTARI', sampaiKol, _logoLaporan);

  /// Sel berumus dengan nilai tampil [nilai] (cache untuk viewer yang tidak menghitung ulang).
  void rumus(int r, int c, String f, double nilai, _G g) {
    final range = ws.getRangeByIndex(r, c)..setFormula(f, nilai);
    g.pasang(range.cellStyle);
    _len[c] = math.max(_len[c] ?? 8, 3 + _panjangRibuan(nilai));
    _kolomBaris[r] = math.max(_kolomBaris[r] ?? 0, c);
  }

  /// writeTotalRow Kotlin: seluruh lebar tabel kuning, "TOTAL" di [labelKol], SUM di kolom angka.
  void total(int baris, int awal, int akhir, int labelKol, {Set<int> rupiah = const {}, Set<int> qty = const {}}) {
    final maxCol = [labelKol, ...rupiah, ...qty].reduce(math.max);
    final lebar = math.max(_kolomBaris[awal - 1] ?? 0, maxCol);
    for (var c = 1; c <= lebar; c++) {
      sel(baris, c, null, _totalDasar);
    }
    sel(baris, labelKol, 'TOTAL', _totalDasar.dengan(rata: xls.HAlignType.left));
    ws.setMinimumRowHeight(baris, 28);
    for (final c in {...rupiah, ...qty}) {
      var jml = 0.0;
      for (var r = awal; r <= akhir; r++) {
        jml += _angka[c]?[r] ?? 0;
      }
      final range = ws.getRangeByIndex(baris, c)..setFormula('SUM(${_huruf(c)}$awal:${_huruf(c)}$akhir)', jml);
      _totalDasar.dengan(fmt: rupiah.contains(c) ? _rupiah : _qty).pasang(range.cellStyle);
      _len[c] = math.max(_len[c] ?? 8, (rupiah.contains(c) ? 3 : 0) + _panjangRibuan(jml));
    }
  }

  void autosize(int n) {
    for (var c = 1; c <= n; c++) {
      final minimum = c == 2 && n == 2 ? 44.0 : 18.75;
      ws.setColumnWidth(c, ((_len[c] ?? 8) + 6).toDouble().clamp(minimum, 101.5));
    }
  }
}

// ───────────────────────── Laporan Keuangan (LaporanKeuanganExcel.kt) ─────────────────────────

enum _J { teks, teksTebal, kepala, kelompok, baris, subtotal, total, kecil, cekOk, cekGagal }

_G _lk(_J j, {bool angka = false, int indent = 0, bool persen = false}) {
  final tebal = {_J.teksTebal, _J.kepala, _J.kelompok, _J.subtotal, _J.total, _J.cekOk, _J.cekGagal}.contains(j);
  final latar = switch (j) {
    _J.kepala => _merahAksen,
    _J.total => _abuHeader,
    _J.kelompok => _pinkSubBanner,
    _ => null,
  };
  final pakaiGaris = angka || persen;
  return _G(
    bold: tebal,
    italic: j == _J.kecil,
    size: j == _J.kecil ? 9 : (j == _J.kepala ? 10.5 : 10),
    warna: switch (j) {
      _J.kecil => '6B7280',
      _J.kepala => _putih,
      _J.cekOk => '166534',
      _J.cekGagal => _merahAksen,
      _J.kelompok => _merahAksen,
      _ => _teksGelap,
    },
    latar: latar,
    fmt: persen ? '0.0%' : (angka ? _rupiah : null),
    rata: j == _J.kepala ? xls.HAlignType.center : (pakaiGaris ? xls.HAlignType.right : xls.HAlignType.left),
    indent: indent,
    kotak: j == _J.kepala || j == _J.baris || j == _J.subtotal || j == _J.total,
    atas: j == _J.total ? xls.LineStyle.thin : (j == _J.kepala || (j == _J.subtotal && pakaiGaris) ? xls.LineStyle.thin : xls.LineStyle.none),
    bawah: j == _J.total || j == _J.kepala ? xls.LineStyle.medium : xls.LineStyle.none,
    tengahV: true,
  );
}

class _Penulis {
  _Penulis(this.ws);
  final xls.Worksheet ws;
  var baris = 1;

  void tulis(List<(Object?, _G?)> isi) {
    for (var i = 0; i < isi.length; i++) {
      final (v, g) = isi[i];
      if (v == null && g == null) continue;
      final range = ws.getRangeByIndex(baris, i + 1);
      if (v is num) {
        range.setNumber(v.toDouble());
      } else if (v is DateTime) {
        range.setNumber(_serial(v));
      } else if (v != null) {
        range.setText(v.toString());
      }
      g?.pasang(range.cellStyle);
    }
    baris++;
  }

  void kosong() => baris++;
}

String _tanggalPanjang(String s) {
  final d = DateTime.tryParse(normalTanggal(s));
  return d == null ? s : '${d.day} ${_bulanId[d.month - 1]} ${d.year}';
}

String _sekarangPanjang() {
  final n = DateTime.now();
  return '${n.day} ${_bulanId[n.month - 1]} ${n.year} ${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')}';
}

_Penulis _kop(xls.Workbook wb, String perusahaan, String namaSheet, String judul, String periode, List<int> lebar, bool mendatar) {
  final ws = _sheetBaru(wb, namaSheet)
    ..landscape = mendatar
    ..fitToWidth = true;
  for (var i = 0; i < lebar.length; i++) {
    ws.setColumnWidth(i + 1, i == 0 ? math.max(10.0, lebar[i].toDouble()) : lebar[i].toDouble());
  }
  _kopEkspor(ws, perusahaan.toUpperCase(), lebar.length, _logoLaporan);
  final p = _Penulis(ws)..kosong();
  for (final (t, g) in [
    (judul.toUpperCase(), _lk(_J.teksTebal)),
    (periode, _lk(_J.teks)),
    ('Dicetak ${_sekarangPanjang()} • dibuat otomatis dari jurnal aplikasi Indopack Lestari', _lk(_J.kecil)),
  ]) {
    p.tulis([(t, g)]);
    ws.merge(p.baris - 1, 1, p.baris - 1, lebar.length);
  }
  p.kosong();
  return p;
}

void _tulisLaporanKeuangan(xls.Workbook wb, LaporanJurnal lj, String perusahaan) {
  final lap = lj.laporan;
  final periode = 'Periode ${_tanggalPanjang(lap.dari)} s.d. ${_tanggalPanjang(lap.sampai)}';
  final perTanggal = 'Per ${_tanggalPanjang(lap.sampai)}';
  String nama(String akun) => Akun.NAMA[akun] ?? akun;
  final kepala = _lk(_J.kepala), kepalaAngka = _lk(_J.kepala, angka: true);
  final teks = _lk(_J.baris), angka = _lk(_J.baris, angka: true), kel = _lk(_J.kelompok);
  const tgl = _G(rata: xls.HAlignType.center, fmt: _tanggal);

  // LABA RUGI
  {
    final p = _kop(wb, perusahaan, 'Laba Rugi', 'Laporan Laba Rugi', periode, [9, 44, 18, 10], false);
    p.tulis([('Kode', kepala), ('Keterangan', kepala), ('Jumlah (Rp)', kepalaAngka), ('% Penjualan', kepalaAngka)]);
    p.ws.freeze(p.baris);
    final pendapatan = lap.pendapatan;
    double? persen(double v) => pendapatan.abs() > 0.5 ? v / pendapatan * 100 : null;
    double kelompok(String judul, Set<String> awalan, double tanda, String labelTotal) {
      p.tulis([(null, kel), (judul, kel), (null, kel), (null, kel)]);
      final akun = lap.labaRugi.where((s) => awalan.contains(s.akun[0]) && s.saldo.abs() > 0.005).toList();
      for (final s in akun) {
        p.tulis([(s.akun, teks), (nama(s.akun), _lk(_J.baris, indent: 1)), (s.saldo * tanda, angka), (persen(s.saldo * tanda), _lk(_J.baris, persen: true))]);
      }
      if (akun.isEmpty) p.tulis([(null, null), ('Tidak ada transaksi', _lk(_J.kecil, indent: 1))]);
      final total = akun.fold(0.0, (a, s) => a + s.saldo * tanda);
      p.tulis([(null, null), (labelTotal, _lk(_J.subtotal)), (total, _lk(_J.subtotal, angka: true)), (persen(total), _lk(_J.subtotal, persen: true))]);
      p.kosong();
      return total;
    }

    kelompok('PENDAPATAN', {'4'}, -1, 'Total Pendapatan');
    final hpp = kelompok('HARGA POKOK PENJUALAN', {'5'}, 1, 'Total Harga Pokok Penjualan');
    p.tulis([(null, null), ('LABA KOTOR', _lk(_J.subtotal)), (pendapatan - hpp, _lk(_J.subtotal, angka: true)), (persen(pendapatan - hpp), _lk(_J.subtotal, persen: true))]);
    p.kosong();
    kelompok('BEBAN OPERASIONAL', {'6', '7', '8', '9'}, 1, 'Total Beban Operasional');
    p.tulis([(null, null), ('LABA (RUGI) BERSIH', _lk(_J.total)), (lap.labaPeriode, _lk(_J.total, angka: true)), (persen(lap.labaPeriode), _lk(_J.total, persen: true))]);
  }

  // NERACA
  {
    final p = _kop(wb, perusahaan, 'Neraca', 'Neraca (Laporan Posisi Keuangan)', perTanggal, [9, 48, 18], false);
    p.tulis([('Kode', kepala), ('Keterangan', kepala), ('Jumlah (Rp)', kepalaAngka)]);
    p.ws.freeze(p.baris);
    final saldo = {for (final s in lap.neracaSaldo) s.akun: s};
    final semua = lap.neracaSaldo.map((s) => s.akun).toList();
    double grup(String judul, List<String> daftar, double tanda, String labelTotal, [List<(String, double)> tambahan = const []]) {
      p.tulis([(null, null), (judul, _lk(_J.teksTebal, indent: 1))]);
      final akun = [for (final a in daftar) if (saldo[a] != null && saldo[a]!.saldo.abs() > 0.005) saldo[a]!];
      for (final s in akun) {
        p.tulis([(s.akun, teks), (nama(s.akun), _lk(_J.baris, indent: 2)), (s.saldo * tanda, angka)]);
      }
      for (final (l, v) in tambahan) {
        p.tulis([(null, null), (l, _lk(_J.baris, indent: 2)), (v, angka)]);
      }
      final total = akun.fold(0.0, (a, s) => a + s.saldo * tanda) + tambahan.fold(0.0, (a, t) => a + t.$2);
      p.tulis([(null, null), (labelTotal, _lk(_J.subtotal, indent: 1)), (total, _lk(_J.subtotal, angka: true))]);
      return total;
    }

    p.tulis([(null, kel), ('ASET', kel), (null, kel)]);
    final lancar = grup('Aset Lancar', semua.where((a) => a.startsWith('1') && !a.startsWith('14')).toList(), 1, 'Total Aset Lancar');
    final tetap = grup('Aset Tetap', semua.where((a) => a.startsWith('14')).toList(), 1, 'Total Aset Tetap (setelah penyusutan)');
    p.tulis([(null, null), ('TOTAL ASET', _lk(_J.total)), (lancar + tetap, _lk(_J.total, angka: true))]);
    p.kosong();
    p.tulis([(null, kel), ('KEWAJIBAN DAN EKUITAS', kel), (null, kel)]);
    final kewajiban = grup('Kewajiban', semua.where((a) => a.startsWith('2')).toList(), -1, 'Total Kewajiban');
    final ekuitas = grup('Ekuitas', semua.where((a) => a.startsWith('3')).toList(), -1, 'Total Ekuitas', [
      ('Laba ditahan s.d. periode lalu', lap.labaDitahan - lap.labaPeriode),
      ('Laba (rugi) periode berjalan', lap.labaPeriode),
    ]);
    p.tulis([(null, null), ('TOTAL KEWAJIBAN DAN EKUITAS', _lk(_J.total)), (kewajiban + ekuitas, _lk(_J.total, angka: true))]);
    p.kosong();
    final selisih = (lancar + tetap) - (kewajiban + ekuitas);
    if (selisih.abs() < 1) {
      p.tulis([(null, null), ('Neraca seimbang (Aset = Kewajiban + Ekuitas)', _lk(_J.cekOk))]);
    } else {
      p.tulis([(null, null), ('TIDAK SEIMBANG, selisih', _lk(_J.cekGagal)), (selisih, _lk(_J.cekGagal, angka: true))]);
    }
  }

  // NERACA SALDO
  {
    final p = _kop(wb, perusahaan, 'Neraca Saldo', 'Neraca Saldo', periode, [9, 34, 15, 15, 15, 15, 15, 15], true);
    p.tulis([(null, kepala), (null, kepala), ('Saldo Awal', kepala), (null, kepala), ('Mutasi Periode', kepala), (null, kepala), ('Saldo Akhir', kepala), (null, kepala)]);
    for (final c in [3, 5, 7]) {
      p.ws.merge(p.baris - 1, c, p.baris - 1, c + 1);
    }
    p.tulis([('Kode', kepala), ('Nama Akun', kepala), for (var i = 0; i < 3; i++) ...[('Debit', kepalaAngka), ('Kredit', kepalaAngka)]]);
    p.ws.freeze(p.baris, 3);
    final mutasi = <String, (double, double)>{};
    for (final b in lj.jurnal.expand((j) => j.baris)) {
      final m = mutasi[b.akun] ?? (0.0, 0.0);
      mutasi[b.akun] = (m.$1 + b.debit, m.$2 + b.kredit);
    }
    final total = List<double>.filled(6, 0);
    final akunUrut = {...lj.saldoAwal.keys, ...mutasi.keys}.toList()..sort();
    for (final a in akunUrut) {
      final awal = lj.saldoAwal[a] ?? 0.0;
      final (md, mk) = mutasi[a] ?? (0.0, 0.0);
      final akhir = awal + md - mk;
      if ([awal, md, mk, akhir].every((v) => v.abs() < 0.005)) continue;
      final nilai = [math.max(awal, 0.0), math.max(-awal, 0.0), md, mk, math.max(akhir, 0.0), math.max(-akhir, 0.0)];
      for (var i = 0; i < 6; i++) {
        total[i] += nilai[i];
      }
      p.tulis([(a, teks), (nama(a), teks), for (final v in nilai) (v, angka)]);
    }
    final tot = _lk(_J.total, angka: true);
    p.tulis([(null, null), ('TOTAL', _lk(_J.total)), for (final v in total) (v, tot)]);
    p.kosong();
    final seimbang = (total[4] - total[5]).abs() < 1;
    p.tulis([(null, null), (seimbang ? 'Debit = Kredit (seimbang)' : 'Debit tidak sama dengan Kredit, periksa jurnal', _lk(seimbang ? _J.cekOk : _J.cekGagal))]);
  }

  // JURNAL UMUM
  {
    final p = _kop(wb, perusahaan, 'Jurnal Umum', 'Jurnal Umum', periode, [16, 26, 18, 44, 9, 30, 15, 15], true);
    p.tulis([('Tanggal', kepala), ('No. Jurnal', kepala), ('Referensi', kepala), ('Keterangan', kepala), ('Kode', kepala), ('Nama Akun', kepala), ('Debit', kepalaAngka), ('Kredit', kepalaAngka)]);
    p.ws
      ..freeze(p.baris)
      ..autoFilter(p.baris - 1, 1, 8);
    var td = 0.0, tk = 0.0;
    final tebal = _lk(_J.teksTebal);
    final urut = [...lj.jurnal]..sort((a, b) {
        final c = a.jurnal.tanggal.compareTo(b.jurnal.tanggal);
        return c != 0 ? c : a.jurnal.createdAt.compareTo(b.jurnal.createdAt);
      });
    for (final j in urut) {
      // Gaya akuntan: baris debit dulu, akun kredit menjorok ke kanan
      final baris = [...j.baris]..sort((a, b) => b.debit.compareTo(a.debit));
      for (var i = 0; i < baris.length; i++) {
        final b = baris[i];
        td += b.debit;
        tk += b.kredit;
        final akunGaya = _lk(_J.baris, indent: b.kredit > 0 ? 2 : 0);
        if (i == 0) {
          p.tulis([(_tgl(j.jurnal.tanggal), tgl), (j.jurnal.id, tebal), (j.jurnal.referensi, teks), (j.jurnal.keterangan, teks), (b.akun, teks), (nama(b.akun), akunGaya), (b.debit, angka), (b.kredit, angka)]);
        } else {
          p.tulis([(null, null), (null, null), (null, null), (null, null), (b.akun, teks), (nama(b.akun), akunGaya), (b.debit, angka), (b.kredit, angka)]);
        }
      }
    }
    final tot = _lk(_J.total, angka: true);
    p.tulis([(null, null), (null, null), (null, null), (null, null), (null, null), ('TOTAL', _lk(_J.total)), (td, tot), (tk, tot)]);
  }

  // BUKU BESAR
  {
    final p = _kop(wb, perusahaan, 'Buku Besar', 'Buku Besar', periode, [16, 26, 50, 15, 15, 17], true);
    p.tulis([('Tanggal', kepala), ('No. Jurnal', kepala), ('Keterangan', kepala), ('Debit', kepalaAngka), ('Kredit', kepalaAngka), ('Saldo', kepalaAngka)]);
    p.ws.freeze(p.baris);
    final perAkun = <String, List<(JurnalEntity, JurnalBarisEntity)>>{};
    for (final j in lj.jurnal) {
      for (final b in j.baris) {
        perAkun.putIfAbsent(b.akun, () => []).add((j.jurnal, b));
      }
    }
    for (final akun in ({...perAkun.keys, ...lj.saldoAwal.keys}.toList()..sort())) {
      var saldo = lj.saldoAwal[akun] ?? 0.0;
      final baris = [...?perAkun[akun]]..sort((a, b) {
          final c = a.$1.tanggal.compareTo(b.$1.tanggal);
          return c != 0 ? c : a.$1.createdAt.compareTo(b.$1.createdAt);
        });
      if (baris.isEmpty && saldo.abs() < 0.005) continue;
      p.tulis([('$akun  ${nama(akun)}', kel), (null, kel), (null, kel), (null, kel), (null, kel), (null, kel)]);
      p.ws.merge(p.baris - 1, 1, p.baris - 1, 6);
      p.tulis([(_tgl(lap.dari), tgl), (null, null), ('Saldo awal', _lk(_J.kecil)), (null, null), (null, null), (saldo, angka)]);
      var d = 0.0, k = 0.0;
      for (final (j, b) in baris) {
        saldo += b.debit - b.kredit;
        d += b.debit;
        k += b.kredit;
        p.tulis([(_tgl(j.tanggal), tgl), (j.id, teks), (j.keterangan, teks), (b.debit, angka), (b.kredit, angka), (saldo, angka)]);
      }
      final sub = _lk(_J.subtotal, angka: true);
      p.tulis([(null, null), (null, null), ('Saldo akhir', _lk(_J.subtotal)), (d, sub), (k, sub), (saldo, sub)]);
      p.kosong();
    }
  }

  // CEK KONSISTENSI
  {
    final p = _kop(wb, perusahaan, 'Cek Konsistensi', 'Pencocokan Jurnal dengan Data Operasional', perTanggal, [34, 17, 17, 15, 11, 60], true);
    p.tulis([('Pemeriksaan', kepala), ('Menurut Jurnal', kepalaAngka), ('Menurut Data', kepalaAngka), ('Selisih', kepalaAngka), ('Status', kepala), ('Catatan', kepala)]);
    for (final c in lj.cek) {
      p.tulis([(c.nama, teks), (c.menurutJurnal, angka), (c.menurutData, angka), (c.selisih, angka), (c.cocok ? 'Cocok' : 'Periksa', _lk(c.cocok ? _J.cekOk : _J.cekGagal)), (c.catatan, _lk(_J.kecil))]);
    }
  }
}

// ───────────────────────── Pembuat workbook ─────────────────────────

xls.Worksheet _sheetBaru(xls.Workbook wb, String nama) {
  // Workbook baru selalu punya "Sheet1" kosong: pakai itu untuk sheet pertama.
  final pertama = wb.worksheets[0];
  if (wb.worksheets.count == 1 && pertama.name == 'Sheet1' && pertama.columns.count == 0) {
    pertama.name = nama;
    return pertama;
  }
  return wb.worksheets.add()..name = nama;
}

/// Logo Indopack untuk buku kerja format Indopack. Null (tanpa logo) bila aset tidak bisa dimuat.
Future<Uint8List?> _logoIpl([String aset = 'assets/logo_ipl.png']) async {
  try {
    return (await rootBundle.load(aset)).buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

class LaporanExcel {
  /// Satu modul laporan = satu file .xlsx, sama dengan ReportsViewModel.exportReport Kotlin.
  /// [logo]: PNG opsional untuk kop dokumen pembukuan selain dashboard.
  static Future<Uint8List> buat(IndopackRepository repo, ModulLaporan modul, String dari, String sampai, {List<int>? logo}) async {
    _logoLaporan = await muatLogoEkspor() ?? logo;
    try {
      return await _buat(repo, modul, dari, sampai, logo);
    } finally {
      _logoLaporan = null; // ekspor dari layar lain (tanpa logo) tidak ikut terbawa logo laporan ini
    }
  }

  static Future<Uint8List?> muatLogoEkspor() =>
      _logoIpl('assets/images/logo_indopack_circle.png');

  static Future<Uint8List> _buat(IndopackRepository repo, ModulLaporan modul, String dari, String sampai, List<int>? logo) async {
    final wb = xls.Workbook();
    final s = repo.db.store;
    final produk = {for (final p in s.products.values) p.kodeBarang: p};
    final mutasiPeriode = repo.getAllStockMovements().where((m) => _diRentang(m.tanggal, dari, sampai)).toList();

    switch (modul) {
      case ModulLaporan.pembukuanIndopack:
        final (d, a) = _periodeHarian(dari, sampai);
        return buatPembukuanIndopack(repo, d, a, logo: logo ?? await _logoIpl(),
            logoDashboard: _logoLaporan);
      case ModulLaporan.stokIndopack:
        final (d, a) = _periodeHarian(dari, sampai);
        return buatStokIndopack(repo, d, a, logoDashboard: _logoLaporan);
      case ModulLaporan.ppnBulanan:
        return buatLaporanPpnExcel(repo, dari, sampai, logo: _logoLaporan);
      case ModulLaporan.masterKatalog:
        _katalog(wb, s.products.values.toList());
      case ModulLaporan.rekapMutasi:
        _rekapMutasi(wb, repo, s.products.values.toList(), mutasiPeriode);
      case ModulLaporan.kartuStok:
        _kartuStok(wb, repo, produk, mutasiPeriode);
      case ModulLaporan.bukuKas:
        await _bukuKas(wb, repo, dari, sampai);
      case ModulLaporan.masterlist:
        await _masterlist(wb, repo, produk, dari, sampai);
      case ModulLaporan.restockMasuk:
        _restockMasuk(wb, repo, produk, mutasiPeriode.where((m) => m.tipe == 'MASUK').toList());
      case ModulLaporan.stockOpname:
        _opname(wb, produk, s.products.values.toList(), mutasiPeriode.where((m) => m.tipe == 'OPNAME' || m.referensi.toUpperCase().contains('OPNAME')).toList());
      case ModulLaporan.kinerjaOperator:
        _kinerja(wb, repo, dari, sampai);
    }
    return Uint8List.fromList(wb.saveAsStream());
  }

  static void _baris(_Tabel t, int r, List<(Object?, _G)> v) {
    for (var c = 0; c < v.length; c++) {
      t.sel(r, c + 1, v[c].$1, v[c].$2);
    }
  }

  // MODUL 4: Master Katalog Barang (18 kolom)
  static void _katalog(xls.Workbook wb, List<ProductEntity> produk) {
    final t = _Tabel(_sheetBaru(wb, 'Master Katalog Barang'));
    const kolom = ['No', 'Kode Barang', 'Nama Barang', 'Kategori', 'Merk', 'Material', 'Bottom Type', 'Model', 'Ukuran', 'Warna',
        'Rasio UOM (Dus:Pcs)', 'Harga Beli', 'Harga Jual', 'Stok Dus', 'Stok Pcs', 'Reorder Point', 'Status Stok', 'Total Valuasi'];
    t.header(kolom);
    for (var i = 0; i < produk.length; i++) {
      final p = produk[i];
      final status = p.stockQty <= 0 ? 'Habis' : (p.stockQty <= p.reorderPoint ? 'Menipis' : 'Aman');
      _baris(t, i + 3, [
        (i + 1, _jumlah), (p.kodeBarang, _teks), (p.namaBarang, _teks), (p.kategori, _teks), (p.merk.isEmpty ? '-' : p.merk, _teks),
        (p.material, _teks), (p.bottomType.isEmpty ? '-' : p.bottomType, _teks), (p.model, _teks), (p.ukuran, _teks), (p.warna, _teks),
        ('1:${p.uomDusToPcs}', _teks), (p.hargaBeli.truncateToDouble(), _uang), (p.hargaJual.truncateToDouble(), _uang),
        (p.stockQty ~/ math.max(p.uomDusToPcs, 1), _jumlah), (p.stockQty, _jumlah), (p.reorderPoint, _jumlah),
        (status, status == 'Aman' ? _teksTengah : _peringatan.dengan(rata: xls.HAlignType.center)),
        ((p.stockQty * p.hargaBeli.truncate()).toDouble(), _uang),
      ]);
    }
    if (produk.isNotEmpty) t.total(produk.length + 3, 3, produk.length + 2, 3, qty: {14, 15}, rupiah: {18});
    t.autosize(kolom.length);
  }

  // MODUL 2: Rekap Mutasi Stok
  static void _rekapMutasi(xls.Workbook wb, IndopackRepository repo, List<ProductEntity> produk, List<StockMovementEntity> mutasi) {
    final t = _Tabel(_sheetBaru(wb, 'Rekap Mutasi Stok'));
    const kolom = ['Kode Barang', 'Nama Barang', 'Kategori', 'Distributor', 'Stok Awal', 'Total Masuk', 'Total Keluar', 'Stok Akhir',
        'Harga Beli (Modal)', 'Total Valuasi Modal', 'Harga Jual', 'Potensi Omset', 'Potensi Margin'];
    t.header(kolom);
    final perProduk = <String, List<StockMovementEntity>>{};
    for (final m in mutasi) {
      perProduk.putIfAbsent(m.kodeBarang, () => []).add(m);
    }
    final semua = <String, List<StockMovementEntity>>{};
    for (final m in repo.getAllStockMovements()) {
      semua.putIfAbsent(m.kodeBarang, () => []).add(m);
    }
    final supplier = repo.db.store.suppliers;
    String? cariSup(List<StockMovementEntity> l) => l.where((m) => m.tipe == 'MASUK' && (m.supplierId ?? '').isNotEmpty).lastOrNull?.supplierId;
    for (var i = 0; i < produk.length; i++) {
      final p = produk[i];
      final ms = perProduk[p.kodeBarang] ?? const <StockMovementEntity>[];
      int q(String tipe) => ms.where((m) => m.tipe == tipe).fold(0, (a, m) => a + m.qty);
      // Pembatalan invoice & hasil produksi dicatat sebagai mutasi tersendiri, bukan dihapus
      final masuk = q('MASUK') + q('STOK_AWAL') + q('PRODUKSI') - q('PRODUKSI_BATAL') - q('RETUR_KELUAR');
      final keluar = q('KELUAR') - q('BATAL_INVOICE') - q('RETUR_MASUK') + q('REJECT');
      final awal = p.stockQty - masuk + keluar;
      final supId = cariSup(ms) ?? cariSup(semua[p.kodeBarang] ?? const []);
      final dist = supId != null ? (supplier[supId]?.nama ?? supId) : (p.merk.isNotEmpty && p.merk != 'Indopack' && p.merk != '-' ? p.merk : 'Pabrik / Distributor');
      final beli = p.hargaBeli.truncateToDouble(), jual = p.hargaJual.truncateToDouble();
      final akhir = awal + masuk - keluar;
      _baris(t, i + 3, [
        (p.kodeBarang, _teks), (p.namaBarang, _teks), (p.kategori, _teks), (dist, _teks), (awal, _jumlah), (masuk, _jumlah), (keluar, _jumlah),
        (akhir, _jumlah), (beli, _uang), (akhir * beli, _uang), (jual, _uang), (akhir * jual, _uang), (akhir * jual - akhir * beli, _uang),
      ]);
    }
    if (produk.isNotEmpty) t.total(produk.length + 3, 3, produk.length + 2, 2, qty: {5, 6, 7, 8}, rupiah: {10, 12, 13});
    t.autosize(kolom.length);
  }

  // MODUL 3: Kartu Stok
  /// Kartu stok satu barang (audit): semua mutasi dengan saldo berjalan, format sama dengan modul Kartu Stok.
  static Uint8List kartuStokBarang(IndopackRepository repo, String kodeBarang) {
    final wb = xls.Workbook();
    final p = repo.db.store.products[kodeBarang];
    _kartuStok(wb, repo, {kodeBarang: ?p}, repo.getStockMovementsByProduct(kodeBarang).toList());
    return Uint8List.fromList(wb.saveAsStream());
  }

  static void _kartuStok(xls.Workbook wb, IndopackRepository repo, Map<String, ProductEntity> produk, List<StockMovementEntity> mutasi) {
    final t = _Tabel(_sheetBaru(wb, 'Kartu Stok'));
    const kolom = ['Tanggal & Waktu', 'Kode Barang', 'Nama Barang', 'Tipe Mutasi', 'Qty', 'Harga Beli', 'Total Modal', 'Harga Jual', 'Total Nilai Jual',
        'Supplier/Asal', 'Customer/Tujuan', 'No. Dokumen Ref', 'Keterangan', 'Saldo Berjalan'];
    t.header(kolom);
    final s = repo.db.store;
    String dua(int x) => x.toString().padLeft(2, '0');
    for (var i = 0; i < mutasi.length; i++) {
      final m = mutasi[i], p = produk[m.kodeBarang];
      final cust = m.invoiceId == null ? null : s.customers[s.invoices[m.invoiceId]?.customerId ?? '']?.namaCustomer;
      final w = DateTime.tryParse(m.tanggal.trim().replaceFirst(' ', 'T')) ?? (m.timestamp > 0 ? DateTime.fromMillisecondsSinceEpoch(m.timestamp) : _tgl(m.tanggal));
      final qty = m.tipe == 'KELUAR' ? -m.qty : m.qty;
      final beli = (m.hargaSatuan > 0 ? m.hargaSatuan : (p?.hargaBeli ?? 0)).truncateToDouble();
      final jual = (p?.hargaJual ?? 0).truncateToDouble();
      _baris(t, i + 3, [
        ('${dua(w.day)}/${dua(w.month)}/${w.year} ${dua(w.hour)}:${dua(w.minute)}', _teks),
        (m.kodeBarang, _teks), (p?.namaBarang ?? m.kodeBarang, _teks), (m.tipe, _teks), (qty, _jumlah), (beli, _uang), (qty * beli, _uang), (jual, _uang), (qty * jual, _uang),
        (m.supplierId == null ? '-' : (s.suppliers[m.supplierId]?.nama ?? m.supplierId), _teks), (cust ?? m.tujuanManual ?? '-', _teks),
        (m.referensi.isEmpty ? '-' : m.referensi, _teks), (m.catatan ?? m.kategoriKeluarManual ?? '-', _teks), (m.saldoSetelah, _jumlah),
      ]);
    }
    if (mutasi.isNotEmpty) t.total(mutasi.length + 3, 3, mutasi.length + 2, 3, qty: {5}, rupiah: {7, 9});
    t.autosize(kolom.length);
  }

  // MODUL 5: Buku Kas & Arus Kas (+ laporan keuangan dari jurnal, ringkasan, 1 sheet per bulan)
  static Future<void> _bukuKas(xls.Workbook wb, IndopackRepository repo, String dari, String sampai) async {
    bool sah(CashflowTransactionEntity t) => !const {'Menunggu Persetujuan', 'Ditolak', 'PENDING', 'REJECTED'}.contains(t.statusApproval);
    final semua = repo.db.store.cashflowTransactions.values.where(sah).where((t) => _tglIso(t.tanggal).compareTo(sampai) <= 0).toList();
    final transaksi = semua.where((t) => _tglIso(t.tanggal).compareTo(dari) >= 0).toList();
    // Tutup buku otomatis: sisa kas sebelum periode = saldo awal
    final saldoAwal = semua.where((t) => _tglIso(t.tanggal).compareTo(dari) < 0).fold(0.0, (a, t) => a + (t.tipe == 'MASUK' ? t.nominal : -t.nominal));

    final lj = await repo.laporanJurnal(dari, sampai);
    final perusahaan = repo.getCompanyProfile()?.namaPerusahaan ?? 'INDOPACK LESTARI';
    if (lj != null) {
      _tulisLaporanKeuangan(wb, lj, perusahaan);
    } else {
      // Neraca sederhana (tanpa jurnal) hanya kalau laporan dari jurnal belum ada
      final n = await repo.neraca();
      final t = _Tabel(_sheetBaru(wb, 'Neraca'))..header(['Pos', 'Nilai']);
      final pos = [
        ('ASET: Kas & Bank', n.kas), ('ASET: Piutang Customer', n.piutang), ('ASET: Persediaan (FIFO)', n.persediaan), ('TOTAL ASET', n.totalAset),
        ('KEWAJIBAN: Utang', n.utang), ('EKUITAS: Modal Disetor', n.modalDisetor), ('EKUITAS: Laba Ditahan', n.labaDitahan), ('TOTAL KEWAJIBAN + EKUITAS', n.utang + n.ekuitas),
      ];
      for (var i = 0; i < pos.length; i++) {
        _baris(t, i + 3, [(pos[i].$1, _teks), (pos[i].$2, _uang)]);
      }
      t.autosize(2);
    }

    // Persediaan FIFO per batch (Odoo: Stock Valuation): posisi saat ini, total = Persediaan di Neraca
    {
      final t = _Tabel(_sheetBaru(wb, 'Persediaan FIFO'));
      const kolom = ['Kode Barang', 'Nama Barang', 'Tanggal Masuk', 'No. PO', 'Supplier', 'Qty Masuk', 'Qty Tersisa', 'Harga Beli / Pcs', 'Nilai Sisa'];
      t.header(kolom);
      final produk = repo.db.store.products, sup = repo.db.store.suppliers;
      final batch = repo.db.stockBatches.where((b) => b.qtyTersisa > 0).toList()
        ..sort((a, b) => a.kodeBarang != b.kodeBarang ? a.kodeBarang.compareTo(b.kodeBarang) : a.tanggalMasuk.compareTo(b.tanggalMasuk));
      for (var i = 0; i < batch.length; i++) {
        final b = batch[i];
        _baris(t, i + 3, [
          (b.kodeBarang, _teks), (produk[b.kodeBarang]?.namaBarang ?? b.kodeBarang, _teks), (DateTime.fromMillisecondsSinceEpoch(b.tanggalMasuk), _tgal),
          (b.noPoPabrik ?? '-', _teks), (b.supplierId == null ? '-' : (sup[b.supplierId]?.nama ?? b.supplierId), _teks),
          (b.qtyMasuk, _jumlah), (b.qtyTersisa, _jumlah), (b.hargaBeliPabrik, _uang), (b.qtyTersisa * b.hargaBeliPabrik, _uang),
        ]);
      }
      if (batch.isNotEmpty) t.total(batch.length + 3, 3, batch.length + 2, 2, qty: {7}, rupiah: {9});
      t.autosize(kolom.length);
    }

    // Buku Kas & Bank per bulan + Rekap Tahunan: format yang sama dengan ekspor Buku Kas di menu Uang.
    final profil = repo.getCompanyProfile();
    cashflowBukuKas(transaksi, saldoAwal,
        workbook: wb,
        logo: _logoLaporan,
        namaUsaha: perusahaan,
        hutangPiutang: repo.db.store.hutangPiutangs,
        kelompokBeban: bacaKategoriBeban(profil?.kategoriBeban));
  }

  // MODUL 1: Master List of Customer + Ringkasan Bisnis & Piutang + Audit Margin (ExcelService.exportMasterlistIndopack)
  static Future<void> _masterlist(xls.Workbook wb, IndopackRepository repo, Map<String, ProductEntity> produk, String dari, String sampai) async {
    final s = repo.db.store;
    final daftar = <InvoiceWithDetails>[];
    // Sama dengan pembukuan: hanya invoice disetujui dan tidak batal (draft dan batal tidak ikut omset/piutang).
    for (final inv in s.invoices.values.where((i) => i.statusApproval == 'Disetujui' && i.statusPesanan != 'Batal' && _diRentang(i.tanggal, dari, sampai))) {
      final d = await repo.getInvoiceWithDetails(inv.id);
      if (d != null) {
        daftar.add(InvoiceWithDetails(
          invoice: d.invoice,
          customer: d.customer,
          items: gabungTutupKeCup(d.items),
          payments: d.payments,
          suratJalan: d.suratJalan,
          totalPaid: d.totalPaid,
          remainingBalance: d.remainingBalance,
          paymentStatus: d.paymentStatus,
        ));
      }
    }
    final boms = s.productBoms;
    final nyata = await repo.biayaNyataPerBaris(daftar.map((d) => d.invoice.id));
    final periode = '${_tanggalPanjang(dari)} s.d. ${_tanggalPanjang(sampai)}';

    bool tutup(InvoiceItemEntity i) => i.itemType == 'TUTUP' || i.namaBarang.toLowerCase().contains('tutup') || i.namaBarang.toLowerCase().contains('lid');
    // Hanya tutup yang dipasangkan (pairedKodeBarang). Tutup yang dijual sendiri tetap baris sendiri, modalnya tidak ikut cup lain.
    ProductEntity? produkTutup(InvoiceItemEntity itm, List<InvoiceItemEntity> items) =>
        tutup(itm) || itm.pairedKodeBarang == null ? null : produk[itm.pairedKodeBarang];
    // Modal per pcs: biaya nyata (jurnal), lalu modal baris, lalu resep BOM, lalu harga beli master
    // Diskon tingkat invoice (diskonNominal) dibagi proporsional ke tiap pcs, masuk kolom Diskon seperti Excel owner.
    double rasioDiskon(InvoiceWithDetails d) {
      final sub = d.items.fold(0.0, (a, i) => a + i.hargaSatuan * i.qty);
      return sub > 0 ? d.invoice.diskonNominal / sub : 0.0;
    }

    ({double cup, double tutup, double sablon, double marketing, double ongkir, double diskon, double hpp}) modal(InvoiceItemEntity itm, List<InvoiceItemEntity> items,
        [double rasioDiskonInvoice = 0]) {
      final p = produk[itm.kodeBarang], b = boms[itm.kodeBarang], n = nyata[itm.id], pt = produkTutup(itm, items);
      final nyataCup = n?.cup ?? (itm.hppFifoPerPcs > 0 ? itm.hppFifoPerPcs : null);
      final cup = nyataCup ?? (itm.modalCup > 0 ? itm.modalCup : (b?.modalCup ?? (p?.hargaBeli ?? 0)));
      // Baris bersnapshot: modal tutupnya pasti (0 = tanpa tutup), jangan jatuh ke tutup di HPP standar.
      final tt = n?.tutup ?? (itm.modalTutup > 0 || itm.totalModalPerPcs > 0 ? itm.modalTutup : (b?.modalTutup ?? (pt?.hargaBeli ?? 0)));
      final sab = n?.sablon ?? (itm.modalSablon > 0 ? itm.modalSablon : (b?.modalSablon ?? 0));
      final mkt = n?.marketing ?? (itm.feeMarketing > 0 ? itm.feeMarketing : (b?.feeMarketing ?? 0));
      final ong = n?.ongkir ?? (itm.ongkirKirim > 0 ? itm.ongkirKirim : (b?.ongkirEst ?? 0));
      final diskonInvoice = itm.hargaSatuan * rasioDiskonInvoice;
      // Aturan owner: diskon ke customer menambah modal. Modal tersimpan di item sudah memuat diskon HPP, belum diskon invoice.
      final dis = (itm.diskonItem > 0 ? itm.diskonItem : (b?.diskon ?? 0)) + diskonInvoice;
      // Modal tersimpan = taksiran saat invoice dibuat. Komponen yang sudah punya biaya nyata (FIFO, jasa sablon,
      // fee, ongkir dari jurnal) menggantikan taksirannya, supaya kolom O-S dan Total Modal (U) memakai angka yang sama.
      double beda(double? nyataV, double taksiran) => nyataV == null ? 0.0 : nyataV - taksiran;
      final koreksiNyata = beda(nyataCup, itm.modalCup) +
          (n == null
              ? 0.0
              : beda(n.tutup, itm.modalTutup) + beda(n.sablon, itm.modalSablon) +
                  beda(n.marketing, itm.feeMarketing) + beda(n.ongkir, itm.ongkirKirim));
      final hpp = itm.totalModalPerPcs > 0
          ? itm.totalModalPerPcs + koreksiNyata + diskonInvoice
          : math.max(0.0, cup + tt + sab + mkt + ong + dis);
      return (cup: cup, tutup: tt, sablon: sab, marketing: mkt, ongkir: ong, diskon: dis, hpp: hpp);
    }

    int uom(String kode) => (produk[kode]?.uomDusToPcs ?? 0) > 0 ? produk[kode]!.uomDusToPcs : 1000;

    var gPcs = 0, gDus = 0.0, gOmset = 0.0, gHpp = 0.0, gLaba = 0.0, gBayar = 0.0, gPiutang = 0.0;
    for (final d in daftar) {
      gBayar += d.totalPaid;
      gPiutang += d.remainingBalance;
      for (final itm in d.items) {
        final m = modal(itm, d.items, rasioDiskon(d));
        gPcs += itm.qty;
        gDus += itm.qty / uom(itm.kodeBarang);
        gOmset += itm.hargaSatuan * itm.qty;
        gHpp += m.hpp * itm.qty;
        gLaba += (itm.hargaSatuan - m.hpp) * itm.qty;
      }
    }
    final rataMargin = gOmset > 0 ? gLaba / gOmset * 100 : 0.0;

    const hdr = _header;
    final rLabel = _ringkasLabel, rQty = _ringkasLabel.dengan(rata: xls.HAlignType.right, fmt: _qty);
    final rUang = _ringkasLabel.dengan(rata: xls.HAlignType.right, fmt: _rupiah), rPct = _ringkasLabel.dengan(rata: xls.HAlignType.right, fmt: _persen);
    final peringatanPct = _peringatan.dengan(fmt: _persen);

    void banner(_Tabel t, int r, String teks, int sampaiKol) {
      t.sel(r, 1, teks, _banner);
      for (var c = 2; c <= sampaiKol; c++) {
        t.sel(r, c, null, _banner);
      }
      t.ws.merge(r, 1, r, sampaiKol);
      t.ws.setMinimumRowHeight(r, 28);
    }

    // SHEET 1: RINGKASAN BISNIS & PIUTANG
    {
      final t = _Tabel(_sheetBaru(wb, 'Ringkasan Bisnis & Piutang'))..judul(11);
      var r = 2;
      banner(t, r++, 'RINGKASAN EKSEKUTIF POSISI KAS & PIUTANG ($periode)', 5);
      for (final (l, v) in [
        ('1. Total Omset Penjualan (Terakrual)', gOmset),
        ('2. Total Kas Masuk Nyata (Sudah Terbayar)', gBayar),
        ('3. Total Sisa Piutang Belum Tertagih', gPiutang),
        ('4. Total Beban Pokok HPP Produksi', gHpp),
        ('5. Estimasi Laba Kotor Usaha', gLaba),
      ]) {
        _baris(t, r, [(l, _teks), (null, _teks), (null, _teks), (null, _teks), (v, _uang)]);
        t.ws.merge(r, 1, r, 4);
        r++;
      }
      _baris(t, r, [('6. Rata-Rata Gross Profit Margin (%)', rLabel), (null, rLabel), (null, rLabel), (null, rLabel), (rataMargin / 100, rPct)]);
      t.ws.merge(r, 1, r, 4);
      r += 4;

      banner(t, r++, 'REKAPITULASI KINERJA PENJUALAN PER BULAN (MONTHLY PIVOT)', 11);
      const hp = ['No', 'Bulan Periode', 'Total Order', 'Qty (Dus)', 'Omset Penjualan', 'Biaya Pokok (HPP)', 'Laba Kotor', 'Margin (%)', 'Kas Terbayar', 'Sisa Piutang', 'Status Margin'];
      _baris(t, r++, [for (final h in hp) (h, hdr)]);
      final perBulan = <String, List<InvoiceWithDetails>>{};
      for (final d in daftar) {
        final iso = _tglIso(d.invoice.tanggal);
        perBulan.putIfAbsent(iso.length >= 7 ? iso.substring(0, 7) : iso, () => []).add(d);
      }
      var no = 1;
      for (final bulan in (perBulan.keys.toList()..sort())) {
        var mDus = 0.0, mOmset = 0.0, mHpp = 0.0, mLaba = 0.0, mBayar = 0.0, mPiutang = 0.0;
        for (final d in perBulan[bulan]!) {
          mBayar += d.totalPaid;
          mPiutang += d.remainingBalance;
          for (final itm in d.items) {
            final m = modal(itm, d.items, rasioDiskon(d));
            mDus += itm.qty / uom(itm.kodeBarang);
            mOmset += itm.hargaSatuan * itm.qty;
            mHpp += m.hpp * itm.qty;
            mLaba += (itm.hargaSatuan - m.hpp) * itm.qty;
          }
        }
        final pct = mOmset > 0 ? mLaba / mOmset * 100 : 0.0;
        final kritis = pct < 15;
        _baris(t, r++, [
          (no++, _jumlah), (bulan, _teksTengah), (perBulan[bulan]!.length, _jumlah), (mDus, _jumlah), (mOmset, _uang), (mHpp, _uang), (mLaba, _uang),
          (pct / 100, kritis ? peringatanPct : _pct), (mBayar, _uang), (mPiutang, _uang), (kritis ? '⚠️ MARGIN KRITIS' : 'SEHAT', kritis ? _peringatan : _teksTengah),
        ]);
      }
      _baris(t, r, [
        ('TOTAL', rLabel), ('${perBulan.length} Bulan', rLabel), (daftar.length, rQty), (gDus, rQty), (gOmset, rUang), (gHpp, rUang), (gLaba, rUang),
        (rataMargin / 100, rPct), (gBayar, rUang), (gPiutang, rUang), ('SELESAI', rLabel),
      ]);
      r += 4;

      banner(t, r++, 'DAFTAR PIUTANG CUSTOMER BELUM LUNAS', 9);
      const hu = ['No', 'No. Invoice', 'Tanggal', 'Nama Customer', 'Lokasi', 'Total Nilai Order', 'Kas Terbayar', 'Sisa Piutang', 'Status Tagihan'];
      _baris(t, r++, [for (final h in hu) (h, hdr)]);
      final belum = daftar.where((d) => d.remainingBalance > 0).toList()..sort((a, b) => b.remainingBalance.compareTo(a.remainingBalance));
      if (belum.isEmpty) {
        _baris(t, r, [('Selamat! Semua tagihan telah lunas (100% tertagih, tidak ada piutang).', _teks), for (var c = 2; c <= 9; c++) (null, _teks)]);
        t.ws.merge(r, 1, r, 9);
      } else {
        var n = 1;
        for (final d in belum) {
          final c = d.customer;
          _baris(t, r++, [
            (n++, _jumlah), (d.invoice.nomorInvoice, _teks), (_tgl(d.invoice.tanggal), _tgal),
            ((c?.namaBisnis ?? '').trim().isNotEmpty ? c!.namaBisnis : (c?.namaCustomer ?? '-'), _teks), (c?.lokasi ?? c?.alamat ?? '-', _teks),
            (d.invoice.totalAkhir, _uang), (d.totalPaid, _uang), (d.remainingBalance, _uang), (d.paymentStatus, _teksTengah),
          ]);
        }
      }
      t.autosize(11);
      // Kolom A hanya berisi "No"; judul dan label ringkasan digabung lintas kolom, jadi jangan ikut melebarkannya.
      t.ws.setColumnWidth(1, 18.75);
    }

    // Pembayaran 1-3 urut tanggal; pembayaran ke-4 dst ikut kolom ke-3 supaya total bayar tetap lengkap.
    (double, double, double) pembayaran(InvoiceWithDetails d) {
      final p = [...d.payments]..sort((a, b) => _tglIso(a.tanggal).compareTo(_tglIso(b.tanggal)));
      if (p.isEmpty) return (d.totalPaid, 0.0, 0.0);
      return (p[0].jumlah, p.length > 1 ? p[1].jumlah : 0.0, p.skip(2).fold(0.0, (a, x) => a + x.jumlah));
    }

    // SHEET 2: MASTER LIST OF CUSTOMER (31 kolom identik template pabrik)
    var gB1 = 0.0, gB2 = 0.0, gB3 = 0.0;
    {
      final t = _Tabel(_sheetBaru(wb, 'Master List of Customer'));
      const kolom = ['Nomor Order', 'Tanggal', 'Tahun', 'Bulan', 'Customer', 'Lokasi', 'Jenis/Material Body', 'Warna', 'Jenis/Material Tutup', 'Warna Tutup',
          'Size Cup', 'Print/Sablon', 'Jumlah Warna', 'QTY (Pcs)', 'Modal Cup', 'Modal Tutup', 'Modal Sablon', 'Marketing', 'Ongkir', 'Diskon',
          'Total Modal\n(per pcs)', 'Harga Jual\n(per pcs)', 'Profit\n(per pcs)', 'Total Modal\n(Jumlah orderan)', 'Omset', 'Profit\n(Jumlah orderan)',
          'Margin', 'Note / Evaluasi', 'Pembayaran 1', 'Pembayaran 2', 'Pembayaran 3', 'Sisa Tagihan'];
      t.header(kolom);
      var r = 3;
      String isi(String? x) => (x ?? '').trim().isNotEmpty && x!.trim() != '-' ? x.trim() : '';
      for (final d in ([...daftar]..sort((a, b) => _tglIso(a.invoice.tanggal).compareTo(_tglIso(b.invoice.tanggal))))) {
        final inv = d.invoice, c = d.customer;
        final namaCust = isi(c?.namaBisnis).isNotEmpty ? isi(c?.namaBisnis) : (isi(c?.namaCustomer).isNotEmpty ? isi(c?.namaCustomer) : '-');
        final lokasi = isi(c?.lokasi).isNotEmpty ? isi(c?.lokasi) : (isi(c?.alamat).isNotEmpty ? isi(c?.alamat) : '-');
        final iso = _tglIso(inv.tanggal).split('-');
        final tahun = iso.isNotEmpty ? iso[0] : '2025';
        final bln = iso.length >= 2 ? int.tryParse(iso[1]) : null;
        final bulanNama = bln != null && bln >= 1 && bln <= 12 ? _bulanEn[bln - 1] : 'May';
        final items = d.items.isEmpty
            ? [InvoiceItemEntity(id: 'DUMMY-${inv.id}', invoiceId: inv.id, no: 1, kodeBarang: '-', namaBarang: 'Pesanan Khusus', qty: 1000, hargaSatuan: inv.totalAkhir / 1000, subtotal: inv.totalAkhir)]
            : d.items;
        for (var k = 0; k < items.length; k++) {
          final itm = items[k], p = produk[itm.kodeBarang], pt = produkTutup(itm, items), m = modal(itm, items, rasioDiskon(d));
          final isTutup = tutup(itm);
          final matBody = isTutup ? '' : (isi(p?.material).isNotEmpty ? isi(p?.material) : (itm.namaBarang.toLowerCase().contains('injection') ? 'PP Injection Flat' : (p?.kategori ?? 'PP Oval')));
          final wrnBody = isTutup ? '' : isi(p?.warna);
          final matTutup = isTutup ? (isi(p?.namaBarang).isNotEmpty ? isi(p?.namaBarang) : (p?.material ?? '')) : (isi(pt?.namaBarang).isNotEmpty ? isi(pt?.namaBarang) : isi(pt?.material));
          final wrnTutup = isTutup ? isi(p?.warna) : (isi(itm.warnaTutup).isNotEmpty ? isi(itm.warnaTutup) : isi(pt?.warna));
          final size = isi(p?.ukuran).isNotEmpty ? isi(p?.ukuran) : (RegExp(r'(\d+OZ)', caseSensitive: false).firstMatch(itm.namaBarang)?.group(0) ?? '14OZ');
          // Opsi B: L = sablon + warnanya, M = jumlah warna (tiap warna satu kali cetak, sama dengan jadwal produksi).
          final warna = [isi(itm.warnaSablon), isi(itm.warnaSablon2)].where((x) => x.isNotEmpty && !x.toLowerCase().contains('polos')).toList();
          final polos = itm.printSablon == 'Polos';
          final sablon = polos ? 'Polos' : (warna.isEmpty ? 'Sablon' : 'Sablon (${warna.join(' + ')})');
          final jumlahWarna = polos ? '' : '${math.max(1, warna.length)} Warna';
          final hJual = itm.hargaSatuan, laba = hJual - m.hpp;
          final pct = hJual > 0 ? laba / hJual * 100 : 0.0;
          final kritis = hJual > 0 && pct < 15;
          final tag = pct < 0 ? '⚠️ RUGI' : (kritis ? '⚠️ MARGIN KRITIS (<15%)' : (pct >= 25 ? 'BAGUS (>=25%)' : 'STANDAR'));
          final bayar = k == 0 ? pembayaran(d) : (0.0, 0.0, 0.0);
          gB1 += bayar.$1;
          gB2 += bayar.$2;
          gB3 += bayar.$3;
          _baris(t, r, [
            (inv.nomorInvoice, _teks), (_tgl(inv.tanggal), _tgal), (tahun, _teksTengah), (bulanNama, _teksTengah), (namaCust, _teks), (lokasi, _teks),
            (isTutup ? '-' : matBody, _teks), (wrnBody, _teks), (matTutup, _teks), (wrnTutup, _teks), (size, _teksTengah), (sablon, _teks),
            (jumlahWarna, _teksTengah), (itm.qty, _jumlah), (m.cup, _uang), (m.tutup, _uang), (m.sablon, _uang), (m.marketing, _uang),
            (m.ongkir, _uang), (m.diskon, _uang), (m.hpp, _uang), (hJual, _uang),
          ]);
          // Total Modal per pcs (U) tetap angka dari app: ada komponen di luar kolom O-T (bahan kemas, biaya lain).
          t.rumus(r, 23, 'V$r-U$r', laba, _uang);
          t.rumus(r, 24, 'U$r*N$r', m.hpp * itm.qty, _uang);
          t.rumus(r, 25, 'V$r*N$r', hJual * itm.qty, _uang);
          t.rumus(r, 26, 'W$r*N$r', laba * itm.qty, _uang);
          t.rumus(r, 27, 'IFERROR(Z$r/Y$r,0)', pct / 100, kritis ? peringatanPct : _pct);
          t.sel(r, 28, (inv.catatan ?? '').trim().isEmpty ? tag : '$tag | ${inv.catatan}', _teks);
          t.sel(r, 29, bayar.$1, _uang);
          t.sel(r, 30, bayar.$2, _uang);
          t.sel(r, 31, bayar.$3, _uang);
          t.sel(r, 32, k == 0 ? d.remainingBalance : 0.0, _uang); // sisa tagihan sesudah pembayaran 1-3
          r++;
        }
      }
      String jumlahDetail(String kolom) =>
          r > 3 ? 'SUM(${kolom}3:$kolom${r - 1})' : '0';
      _baris(t, r, [('TOTAL KESELURUHAN', rLabel), for (var col = 2; col <= 13; col++) ('', rLabel)]);
      t.rumus(r, 14, jumlahDetail('N'), gPcs.toDouble(), rQty);
      for (var col = 15; col <= 23; col++) {
        t.sel(r, col, null, rLabel);
      }
      t.rumus(r, 24, jumlahDetail('X'), gHpp, rUang);
      t.rumus(r, 25, jumlahDetail('Y'), gOmset, rUang);
      t.rumus(r, 26, jumlahDetail('Z'), gLaba, rUang);
      t.rumus(r, 27, 'IFERROR(Z$r/Y$r,0)', rataMargin / 100, rPct);
      t.sel(r, 28, '${daftar.length} Order', rLabel);
      t.rumus(r, 29, jumlahDetail('AC'), gB1, rUang);
      t.rumus(r, 30, jumlahDetail('AD'), gB2, rUang);
      t.rumus(r, 31, jumlahDetail('AE'), gB3, rUang);
      t.rumus(r, 32, jumlahDetail('AF'), gPiutang, rUang);
      t.ws.setMinimumRowHeight(r, 28);
      t.autosize(32);
    }

    // SHEET 3: AUDIT & KONTROL MARGIN KRITIS (< 15%)
    {
      final t = _Tabel(_sheetBaru(wb, 'Audit & Kontrol Margin Kritis'))..judul(9);
      var r = 2;
      banner(t, r++, 'AUDIT RISIKO & ORDER DENGAN MARGIN KRITIS (< 15%)', 9);
      const hc = ['No', 'Tanggal', 'No Invoice', 'Customer', 'Barang', 'Harga Jual', 'Total HPP', 'Margin (%)', 'Potensi Risiko & Rekomendasi'];
      _baris(t, r++, [for (final h in hc) (h, hdr)]);
      var no = 1;
      for (final d in daftar) {
        for (final itm in d.items) {
          final m = modal(itm, d.items, rasioDiskon(d)), hJual = itm.hargaSatuan;
          final pct = hJual > 0 ? (hJual - m.hpp) / hJual * 100 : 0.0;
          if (hJual > 0 && pct < 15) {
            _baris(t, r++, [
              (no++, _jumlah), (_tgl(d.invoice.tanggal), _tgal), (d.invoice.nomorInvoice, _teks), (d.customer?.namaCustomer ?? '-', _teks), (itm.namaBarang, _teks),
              (hJual, _uang), (m.hpp, _uang), (pct / 100, peringatanPct),
              (pct < 0 ? '⚠️ TEKOR! Harga jual di bawah modal!' : '⚠️ Margin tipis (<15%), rentan tergerus ongkir!', _teks),
            ]);
          }
        }
      }
      if (no == 1) {
        _baris(t, r, [('Selamat! Semua order berada di atas margin aman (> 15%). Portofolio usaha sehat.', _teks), for (var c = 2; c <= 9; c++) (null, _teks)]);
        t.ws.merge(r, 1, r, 9);
      }
      t.autosize(9);
      t.ws.setColumnWidth(1, 18.75); // sama: teks judul dan pesan kosong digabung lintas kolom
    }

    // ===== Sheet ringkasan seperti template Master List Customer IPL =====
    String bulanDari(String tgl) {
      final iso = _tglIso(tgl);
      return iso.length >= 7 ? iso.substring(0, 7) : iso;
    }

    String namaBulan(String b) {
      final m = int.tryParse(b.length >= 7 ? b.substring(5, 7) : '');
      return m == null || m < 1 || m > 12 ? b : '${_bulanEn[m - 1]} ${b.substring(0, 4)}';
    }

    String jenisBarang(InvoiceItemEntity itm) {
      if (tutup(itm)) return 'Tutup';
      final p = produk[itm.kodeBarang];
      final mat = (p?.material ?? '').trim();
      return mat.isNotEmpty ? mat : ((p?.kategori ?? '').trim().isNotEmpty ? p!.kategori : 'Lainnya');
    }

    final bulanan = <String, ({int qty, double modal, double omset, double laba})>{};
    final perJenis = <String, Map<String, (int, double)>>{};
    for (final d in daftar) {
      final b = bulanDari(d.invoice.tanggal);
      for (final itm in d.items) {
        final m = modal(itm, d.items, rasioDiskon(d));
        final a = bulanan[b] ?? (qty: 0, modal: 0.0, omset: 0.0, laba: 0.0);
        bulanan[b] = (qty: a.qty + itm.qty, modal: a.modal + m.hpp * itm.qty, omset: a.omset + itm.hargaSatuan * itm.qty, laba: a.laba + (itm.hargaSatuan - m.hpp) * itm.qty);
        final pj = perJenis.putIfAbsent(b, () => {});
        final x = pj[jenisBarang(itm)] ?? (0, 0.0);
        pj[jenisBarang(itm)] = (x.$1 + itm.qty, x.$2 + itm.hargaSatuan * itm.qty);
      }
    }

    bool sah(CashflowTransactionEntity t) => t.statusApproval != 'Menunggu Persetujuan' && t.statusApproval != 'Ditolak';
    final aset = <String, double>{}, saham = <String, double>{}, ops = <String, double>{}, susut = <String, double>{};
    for (final t in s.cashflowTransactions.values.where((t) => sah(t) && t.tipe == 'KELUAR' && _diRentang(t.tanggal, dari, sampai))) {
      final b = bulanDari(t.tanggal);
      if (t.kategori.toLowerCase().contains('aset')) aset[b] = (aset[b] ?? 0) + t.nominal; // sama dengan akuntansi: kategori "aset"
      if (t.kategori == 'Pengembalian Modal / Dividen') saham[b] = (saham[b] ?? 0) + t.nominal;
    }
    // Beban operasional dari jurnal (Pilihan A owner): semua akun beban 6xxx KECUALI
    // 6100 (ongkir kirim), 6200 (fee marketing), dan 6400 (penyusutan, punya kolom sendiri).
    // Jadi 6500 (Beban Produksi: listrik, perawatan mesin, tinta, bahan kemas) ikut ke Biaya Operasional.
    bool isAkunOps(String akun) =>
        akun.startsWith('6') &&
        akun != Akun.ONGKIR_KIRIM &&
        akun != Akun.FEE_MARKETING &&
        akun != Akun.PENYUSUTAN;

    for (final j in (await repo.laporanJurnal(dari, sampai))?.jurnal ?? const <JurnalBaru>[]) {
      final b = bulanDari(j.jurnal.tanggal);
      for (final x in j.baris.where((x) => isAkunOps(x.akun))) {
        ops[b] = (ops[b] ?? 0) + x.debit - x.kredit;
      }
      // Penyusutan bulanan (garis lurus, otomatis dari kas kategori aset): biaya aset dibagi per bulan, cara Odoo.
      for (final x in j.baris.where((x) => x.akun == Akun.PENYUSUTAN)) {
        susut[b] = (susut[b] ?? 0) + x.debit - x.kredit;
      }
    }
    final semuaBulan = {...bulanan.keys, ...aset.keys, ...saham.keys, ...ops.keys, ...susut.keys}.toList()..sort();

    // SHEET 4: DATA SUMMARY (kas, piutang per customer, hutang per supplier) per tanggal akhir periode
    {
      final t = _Tabel(_sheetBaru(wb, 'Data Summary'))..judul(8);
      final besok = DateTime.tryParse(sampai)?.add(const Duration(days: 1));
      final kas = saldoKasSebelum(repo, besok == null ? sampai : _tglIso(besok.toIso8601String()));
      final piutang = <String, double>{};
      for (final i in s.invoices.values.where((i) => i.statusApproval == 'Disetujui' && i.statusPesanan != 'Batal' && _tglIso(i.tanggal).compareTo(sampai) <= 0)) {
        // Per tanggal akhir periode, sama dengan sheet PIUTANG: cicilan sesudah [sampai] belum dihitung.
        final sisa = i.remainingAmount + s.payments.values.where((p) => p.invoiceId == i.id && _tglIso(p.tanggal).compareTo(sampai) > 0).fold(0.0, (a, p) => a + p.jumlah);
        if (sisa <= 0.5) continue;
        final c = s.customers[i.customerId];
        final n = (c?.namaBisnis ?? '').trim().isNotEmpty ? c!.namaBisnis! : (c?.namaCustomer ?? i.customerId);
        piutang[n] = (piutang[n] ?? 0) + sisa;
      }
      // Tagihan manual (Tagihan lain) ikut, sama dengan sheet PIUTANG di pembukuan.
      for (final h in s.hutangPiutangs.values.where((h) => h.tipe == 'PIUTANG' && _tglIso(h.tanggal).compareTo(sampai) <= 0)) {
        final bayar = s.cashflowTransactions.values.where((t) => t.hutangPiutangId == h.id && sah(t) && _tglIso(t.tanggal).compareTo(sampai) <= 0).fold(0.0, (a, t) => a + t.nominal);
        if (h.nominal - bayar > 0.5) piutang[h.pihak] = (piutang[h.pihak] ?? 0) + h.nominal - bayar;
      }
      final hutang = <String, double>{};
      for (final h in s.hutangPiutangs.values.where((h) => h.tipe == 'HUTANG' && _tglIso(h.tanggal).compareTo(sampai) <= 0)) {
        final bayar = s.cashflowTransactions.values.where((t) => t.hutangPiutangId == h.id && sah(t) && _tglIso(t.tanggal).compareTo(sampai) <= 0).fold(0.0, (a, t) => a + t.nominal);
        if (h.nominal - bayar > 0.5) hutang[h.pihak] = (hutang[h.pihak] ?? 0) + h.nominal - bayar;
      }
      _baris(t, 3, [('Posisi per ${_tanggalPanjang(sampai)}', hdr), ('Jumlah', hdr)]);
      t.sel(3, 4, 'Piutang Customer', hdr);
      t.sel(3, 5, 'Sisa', hdr);
      t.sel(3, 7, 'Hutang Supplier', hdr);
      t.sel(3, 8, 'Sisa', hdr);
      var rp = 4;
      for (final e in piutang.entries.toList()..sort((a, b) => b.value.compareTo(a.value))) {
        t.sel(rp, 4, e.key, _teks);
        t.sel(rp++, 5, e.value, _uang);
      }
      final rTp = rp, totP = piutang.values.fold(0.0, (a, b) => a + b);
      t.sel(rTp, 4, 'Total Piutang', rLabel);
      t.rumus(rTp, 5, rTp > 4 ? 'SUM(E4:E${rTp - 1})' : '0', totP, rUang);
      var rh = 4;
      for (final e in hutang.entries.toList()..sort((a, b) => b.value.compareTo(a.value))) {
        t.sel(rh, 7, e.key, _teks);
        t.sel(rh++, 8, e.value, _uang);
      }
      final rTh = rh, totH = hutang.values.fold(0.0, (a, b) => a + b);
      t.sel(rTh, 7, 'Total Hutang', rLabel);
      t.rumus(rTh, 8, rTh > 4 ? 'SUM(H4:H${rTh - 1})' : '0', totH, rUang);
      t.sel(4, 1, 'Total Cash (kas + bank)', _teks);
      t.sel(4, 2, kas, _uang);
      t.sel(5, 1, 'Piutang', _teks);
      t.rumus(5, 2, 'E$rTp', totP, _uang);
      t.sel(6, 1, 'Hutang', _teks);
      t.rumus(6, 2, 'H$rTh', totH, _uang);
      t.autosize(8);
      t.ws.setColumnWidth(3, 3);
      t.ws.setColumnWidth(6, 3);
    }

    // SHEET 5: PIVOT 1 TAHUN (per bulan) seperti template, ditambah Penyusutan: Nett Profit = Profit - Biaya Operasional - Penyusutan.
    // Biaya Aset tetap info uang keluar (sudah dibagi per bulan lewat Penyusutan); Pembagian Saham bukan beban.
    {
      final t = _Tabel(_sheetBaru(wb, 'Pivot 1 Tahun'))..judul(11);
      const kol = ['Bulan', 'Sum of QTY', 'Total Modal\n(Jumlah orderan)', 'Omset', 'Profit\n(Jumlah orderan)', 'Biaya Operasional', 'Penyusutan', 'Biaya Aset', 'Pembagian Saham',
          'Nett Profit\n(Profit - Biaya Operasional - Penyusutan)', 'Remark'];
      _baris(t, 2, [for (final h in kol) (h, hdr)]);
      var r = 3;
      final tot = List.filled(9, 0.0);
      for (final b in semuaBulan) {
        final x = bulanan[b] ?? (qty: 0, modal: 0.0, omset: 0.0, laba: 0.0);
        final o = ops[b] ?? 0.0, p = susut[b] ?? 0.0;
        final isi = [x.qty.toDouble(), x.modal, x.omset, x.laba, o, p, aset[b] ?? 0.0, saham[b] ?? 0.0, x.laba - o - p];
        for (var i = 0; i < isi.length; i++) {
          tot[i] += isi[i];
        }
        _baris(t, r, [(namaBulan(b), _teks), (x.qty, _jumlah), (x.modal, _uang), (x.omset, _uang), (x.laba, _uang), (o, _uang), (p, _uang), (aset[b] ?? 0.0, _uang), (saham[b] ?? 0.0, _uang)]);
        t.rumus(r, 10, 'E$r-F$r-G$r', x.laba - o - p, _uang);
        t.sel(r, 11, null, _teks);
        r++;
      }
      final rA = r - 1;
      t.sel(r, 1, 'Grand Total', rLabel);
      for (final (i, k) in ['B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J'].indexed) {
        t.rumus(r, i + 2, rA >= 3 ? 'SUM(${k}3:$k$rA)' : '0', tot[i], i == 0 ? rQty : rUang);
      }
      t.sel(r, 11, null, rLabel);
      t.autosize(11);
    }

    // SHEET 6: PIVOT PER JENIS (bulan x jenis barang: QTY, Omset), seperti Sheet1 template.
    {
      final t = _Tabel(_sheetBaru(wb, 'Pivot per Jenis'))..judul(3);
      _baris(t, 2, [('Bulan / Jenis', hdr), ('Sum of QTY', hdr), ('Sum of Omset', hdr)]);
      var r = 3;
      var gQ = 0, gO = 0.0;
      for (final b in (perJenis.keys.toList()..sort())) {
        final pj = perJenis[b]!;
        _baris(t, r++, [(namaBulan(b), rLabel), (pj.values.fold<int>(0, (a, x) => a + x.$1), rQty), (pj.values.fold<double>(0.0, (a, x) => a + x.$2), rUang)]);
        for (final e in pj.entries.toList()..sort((a, b) => a.key.compareTo(b.key))) {
          _baris(t, r++, [('   ${e.key}', _teks), (e.value.$1, _jumlah), (e.value.$2, _uang)]);
          gQ += e.value.$1;
          gO += e.value.$2;
        }
      }
      _baris(t, r, [('Grand Total', rLabel), (gQ, rQty), (gO, rUang)]);
      t.autosize(3);
    }

    // SHEET 7: REKONSILIASI LABA (MASTER LIST VS LABA RUGI JURNAL)
    {
      final rek = await repo.rekonsiliasiLaba(dari, sampai);
      final t = _Tabel(_sheetBaru(wb, 'Rekonsiliasi Laba'))..judul(2);
      banner(t, 2, 'REKONSILIASI LABA MASTER LIST VS LABA RUGI JURNAL ($periode)', 2);
      _baris(t, 3, [('Komponen Penyesuaian', hdr), ('Nilai (Rp)', hdr)]);
      _baris(t, 4, [('1. Laba Kotor Master List', _teks), (rek.labaMasterList, _uang)]);
      _baris(t, 5, [('2. Koreksi Biaya Nyata (HPP, Sablon, Ongkir, Fee)', _teks), (rek.koreksiBiayaNyata, _uang)]);
      _baris(t, 6, [('3. Koreksi Waktu Pengakuan, Diskon & PPN', _teks), (rek.koreksiWaktuDanDiskon, _uang)]);
      _baris(t, 7, [('4. Selisih Faktur Supplier, Kerugian & Beban Operasional', _teks), (rek.selisihFakturDanLain, _uang)]);
      _baris(t, 8, [('5. Laba Bersih (Laba Rugi Jurnal)', rLabel), (rek.labaRugiJurnal, rUang)]);
      _baris(t, 9, [('6. Selisih Akhir Rekonsiliasi', _teks), (rek.selisihAkhir, _uang)]);
      t.autosize(2);
    }
  }

  // MODUL 6: Restock Barang Masuk
  static void _restockMasuk(xls.Workbook wb, IndopackRepository repo, Map<String, ProductEntity> produk, List<StockMovementEntity> masuk) {
    final t = _Tabel(_sheetBaru(wb, 'Restock Barang Masuk'));
    const kolom = ['Tanggal Masuk', 'No. PO', 'No. SJ Supplier', 'Nama Supplier', 'Daftar Barang', 'Jml Dus', 'Jml Pcs', 'Harga Beli Satuan', 'Total Tagihan',
        'Metode Bayar', 'Tgl Jatuh Tempo', 'Sumber Dana Kas', 'Admin/Penerima'];
    t.header(kolom);
    final sup = repo.db.store.suppliers;
    for (var i = 0; i < masuk.length; i++) {
      final m = masuk[i], p = produk[m.kodeBarang];
      final uom = (p?.uomDusToPcs ?? 0) > 0 ? p!.uomDusToPcs : 1000;
      final harga = (m.hargaSatuan > 0 ? m.hargaSatuan : (p?.hargaBeli ?? 0)).truncateToDouble();
      _baris(t, i + 3, [
        (_tgl(m.tanggal), _tgal), (m.referensi, _teks), ((m.catatan ?? '').toUpperCase().contains('SJ') ? m.catatan : '-', _teks),
        (m.supplierId == null ? 'Supplier Utama' : (sup[m.supplierId]?.nama ?? m.supplierId), _teks), (p?.namaBarang ?? m.kodeBarang, _teks),
        (math.max(m.qty ~/ uom, 1), _jumlah), (m.qty, _jumlah), (harga, _uang), (m.qty * harga, _uang), ('Transfer BCA', _teks), ('-', _teks), ('Kas Utama', _teks), ('Kepala Gudang', _teks),
      ]);
    }
    if (masuk.isNotEmpty) t.total(masuk.length + 3, 3, masuk.length + 2, 4, qty: {6, 7}, rupiah: {9});
    t.autosize(kolom.length);
  }

  // MODUL 7: Stock Opname (audit fisik vs sistem)
  static void _opname(xls.Workbook wb, Map<String, ProductEntity> produk, List<ProductEntity> semua, List<StockMovementEntity> mutasi) {
    final t = _Tabel(_sheetBaru(wb, 'Stock Opname'));
    const kolom = ['Tanggal Audit', 'Kode Barang', 'Nama Barang', 'Stok Sistem (Pcs)', 'Stok Fisik (Pcs)', 'Selisih', 'HPP/Pcs', 'Dampak Finansial (Rp)', 'Alasan/Keterangan', 'Petugas'];
    t.header(kolom);
    final baris = mutasi.isNotEmpty
        ? [
            for (final m in mutasi)
              (_tgl(m.tanggal), m.kodeBarang, produk[m.kodeBarang]?.namaBarang ?? m.kodeBarang, m.saldoSetelah - m.qty, m.saldoSetelah,
                  (produk[m.kodeBarang]?.hargaBeli ?? 0).truncateToDouble(), m.catatan ?? 'Penyesuaian Fisik', 'Tim Auditor Gudang'),
          ]
        : [
            for (final p in semua) (DateTime.now(), p.kodeBarang, p.namaBarang, p.stockQty, p.stockQty, p.hargaBeli.truncateToDouble(), 'Audit Rutin Sesuai Sistem', 'Kepala Gudang'),
          ];
    for (var i = 0; i < baris.length; i++) {
      final b = baris[i];
      final selisih = b.$5 - b.$4, dampak = selisih * b.$6;
      _baris(t, i + 3, [
        (b.$1, _tgal), (b.$2, _teks), (b.$3, _teks), (b.$4, _jumlah), (b.$5, _jumlah), (selisih, selisih < 0 ? _peringatan.dengan(fmt: _qty) : _jumlah),
        (b.$6, _uang), (dampak, dampak < 0 ? _peringatan.dengan(fmt: _rupiah) : _uang), (b.$7, _teks), (b.$8, _teks),
      ]);
    }
    if (baris.isNotEmpty) t.total(baris.length + 3, 3, baris.length + 2, 3, qty: {4, 5, 6}, rupiah: {8});
    t.autosize(kolom.length);
  }

  // MODUL 8: Jadwal & Kinerja Operator Produksi
  static void _kinerja(xls.Workbook wb, IndopackRepository repo, String dari, String sampai) {
    final t = _Tabel(_sheetBaru(wb, 'Kinerja Operator'));
    const kolom = ['No. SPK', 'Deadline', 'Nama Operator', 'Item & Ukuran', 'Target Cetak (Pcs)', 'Selesai (Pcs)', 'Reject (Pcs)', 'Est. Screening (Jam)',
        'Est. Printing (Jam)', 'Total Jam', 'Jam Mulai', 'Jam Selesai', 'Durasi', 'Status Task', 'Alasan Telat'];
    t.header(kolom);
    final semua = repo.db.store.productionTasks.values.toList();
    final rentang = semua.where((x) => _tglIso(x.deadlineTanggal).length < 10 || _diRentang(x.deadlineTanggal, dari, sampai)).toList();
    final tugas = rentang.isNotEmpty ? rentang : semua;
    final a = repo.aturanJadwal(repo.getCompanyProfile());
    String jam(int? ms) {
      if (ms == null || ms <= 0) return '-';
      final d = DateTime.fromMillisecondsSinceEpoch(ms);
      return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }

    String durasi(int mulai, int selesai) {
      final menit = math.max(0, selesai - mulai) ~/ 60000;
      return menit >= 60 ? '${menit ~/ 60}j ${menit % 60}m' : '$menit menit';
    }

    for (var i = 0; i < tugas.length; i++) {
      final x = tugas[i];
      final screening = x.logoBaru ? a.jamScreenBaru : a.jamScreenAda;
      final printing = x.qtyTarget / JadwalProduksi.kecepatan(x.namaBarang, a);
      final deadline = DateTime.tryParse(_tglIso(x.deadlineTanggal));
      final selesaiTgl = x.selesaiTimestamp == null ? null : DateTime.fromMillisecondsSinceEpoch(x.selesaiTimestamp!);
      final telat = x.status == 'Selesai' && deadline != null && selesaiTgl != null && DateTime(selesaiTgl.year, selesaiTgl.month, selesaiTgl.day).isAfter(deadline);
      final dur = x.mulaiTimestamp != null && x.selesaiTimestamp != null ? durasi(x.mulaiTimestamp!, x.selesaiTimestamp!) : (x.status == 'Selesai' ? 'Selesai' : '-');
      _baris(t, i + 3, [
        (x.nomorTask, _teks), (_tgl(x.deadlineTanggal), _tgal), (x.operator ?? '-', _teks), (x.namaBarang, _teks), (x.qtyTarget, _jumlah),
        (x.status == 'Selesai' ? x.qtyTarget : 0, _jumlah), (x.qtyReject, _jumlah), (screening, _jumlah), (printing, _jumlah), (screening + printing, _jumlah),
        (jam(x.mulaiTimestamp), _teksTengah), (jam(x.selesaiTimestamp), _teksTengah), (dur, _teksTengah),
        (x.status != 'Selesai' ? x.status : (telat ? 'Telat' : 'Tepat waktu'), _teksTengah), (x.alasanTelat ?? '', _teks),
      ]);
    }
    if (tugas.isNotEmpty) t.total(tugas.length + 3, 3, tugas.length + 2, 1, qty: {5, 6, 7, 8, 9, 10});
    t.autosize(kolom.length);
  }

  /// ExcelService.exportKartuStok Kotlin (dipakai exportBarangKeluar / exportBarangMasuk): log transaksi satu basis harga.
  static Uint8List logTransaksi(List<StockMovementEntity> mutasi, Map<String, ProductEntity> produk, {String basisHarga = 'BELI'}) {
    final wb = xls.Workbook();
    final jual = basisHarga.toUpperCase() == 'JUAL';
    final t = _Tabel(_sheetBaru(wb, jual ? 'Log Transaksi (Jual)' : 'Log Transaksi (Beli)'));
    final kolom = ['Tanggal', 'Kode Barang', 'Nama Barang', 'Tipe Mutasi', 'Quantity', 'Harga / Pcs (${jual ? 'Jual' : 'Beli'})', 'Total Nilai',
        'Supplier / Asal Barang', 'Referensi / Invoice', 'Keterangan', 'Saldo Setelah'];
    t.header(kolom);
    var totalQty = 0, totalNilai = 0.0;
    for (var i = 0; i < mutasi.length; i++) {
      final m = mutasi[i], p = produk[m.kodeBarang];
      final hBeli = p?.hargaBeli ?? m.hargaSatuan;
      final hJual = (p?.hargaJual ?? 0) > 0 ? p!.hargaJual : (p?.harga ?? m.hargaSatuan);
      final harga = jual ? hJual : (hBeli > 0 ? hBeli : m.hargaSatuan);
      final asal = (m.supplierId ?? '').isNotEmpty
          ? m.supplierId!
          : m.tipe == 'MASUK'
              ? (m.referensi.toUpperCase().contains('PROD') ? 'Produksi Internal IPL' : (m.referensi.isNotEmpty ? 'Supplier (${m.referensi})' : 'Supplier Vendor'))
              : ((m.tujuanManual ?? '').isNotEmpty ? m.tujuanManual! : '-');
      totalQty += m.qty;
      totalNilai += m.qty * harga;
      _baris(t, i + 3, [
        (m.tanggal, _teksTengah), (m.kodeBarang, _teks), (p?.namaBarang ?? '-', _teks), (m.tipe, _teksTengah), (m.qty, _jumlah), (harga, _uang),
        (m.qty * harga, _uang), (asal, _teks), (m.referensi, _teks), (m.catatan ?? m.kategoriKeluarManual ?? '-', _teks), (m.saldoSetelah, _jumlah),
      ]);
    }
    final r = mutasi.length + 3;
    final label = _totalDasar.dengan(rata: xls.HAlignType.left);
    for (var c = 1; c <= kolom.length; c++) {
      t.sel(r, c, c == 1 ? 'TOTAL:' : null, label);
    }
    t.sel(r, 5, totalQty, _totalDasar.dengan(fmt: _qty));
    t.sel(r, 7, totalNilai, _totalDasar.dengan(fmt: _rupiah));
    t.autosize(kolom.length);
    return Uint8List.fromList(wb.saveAsStream());
  }

  /// Usulan pembagian surplus kas operasi (bisa diganti pemanggil). Porsi dari app Kotlin.
  static const alokasiSurplusBawaan = [
    ('Gaji & prive Direktur (Om Chudit)', 0.3),
    ('Prive Direktur (Andre)', 0.3),
    ('Dana cadangan / tabungan usaha', 0.3),
    ('Dana taktis operasional', 0.1),
  ];

  /// Buku Kas & Bank: satu sheet per bulan (kertas kerja akuntan: no. bukti, rekening, akun lawan, saldo berjalan,
  /// rekonsiliasi, arus kas per pos, mutasi per rekening) + sheet Rekap Tahunan yang merujuk tiap bulan.
  /// Arus kas bukan laba: laba-rugi akrual ada di Laporan Keuangan.
  static Uint8List cashflowBukuKas(
    List<CashflowTransactionEntity> transaksi,
    double saldoAwal, {
    String namaUsaha = 'Indopack Lestari',
    Map<String, HutangPiutangEntity> hutangPiutang = const {},
    Map<String, String>? kelompokBeban,
    List<(String, double)> alokasi = alokasiSurplusBawaan,
    DateTime? dicetak,
    xls.Workbook? workbook,
    List<int>? logo,
  }) {
    final wb = workbook ?? xls.Workbook();
    const angka = _rupiah;
    const tgl = 'dd/mm/yyyy';
    const abu = '374151';
    const subjudul = _G(bold: true, size: 10.5, latar: _pinkSubBanner, warna: _merahAksen, rata: xls.HAlignType.left, tengahV: true);
    const info = _G(italic: true, size: 9, warna: abu, rata: xls.HAlignType.left, tengahV: true);
    const head = _G(bold: true, size: 10.5, latar: _merahAksen, warna: _putih, kotak: true, atas: xls.LineStyle.thin, bawah: xls.LineStyle.medium, tengahV: true, wrap: true, rata: xls.HAlignType.center);
    const teks = _G(tengahV: true, rata: xls.HAlignType.left);
    const teksWrap = _G(tengahV: true, wrap: true, rata: xls.HAlignType.left);
    const tengah = _G(tengahV: true, rata: xls.HAlignType.center);
    const tanggal = _G(tengahV: true, rata: xls.HAlignType.center, fmt: tgl);
    const nilai = _G(tengahV: true, rata: xls.HAlignType.right, fmt: angka);
    const miring = _G(italic: true, tengahV: true, rata: xls.HAlignType.left);
    const miringTgl = _G(italic: true, tengahV: true, rata: xls.HAlignType.center, fmt: tgl);
    const miringNilai = _G(italic: true, tengahV: true, rata: xls.HAlignType.right, fmt: angka);
    const totTeks = _G(bold: true, latar: _abuHeader, warna: _teksGelap, atas: xls.LineStyle.thin, bawah: xls.LineStyle.medium, tengahV: true);
    const totNilai = _G(bold: true, latar: _abuHeader, warna: _teksGelap, atas: xls.LineStyle.thin, bawah: xls.LineStyle.medium, rata: xls.HAlignType.right, fmt: angka, tengahV: true);
    const subTeks = _G(bold: true, latar: 'F9FAFB', warna: _teksGelap, atas: xls.LineStyle.thin, tengahV: true);
    const subNilai = _G(bold: true, latar: 'F9FAFB', warna: _teksGelap, atas: xls.LineStyle.thin, rata: xls.HAlignType.right, fmt: angka, tengahV: true);
    const seksi = _G(bold: true, size: 10.5, latar: _pinkSubBanner, warna: _merahAksen, bawah: xls.LineStyle.thin, tengahV: true);
    const kelompok = _G(bold: true, italic: true, warna: _teksGelap);
    const pos = _G(indent: 1, rata: xls.HAlignType.left);
    const persen = _G(rata: xls.HAlignType.center, fmt: '0.0%');
    const status = _G(bold: true, rata: xls.HAlignType.center);
    const kolom = ['No', 'Tanggal', 'No. Bukti', 'Kategori', 'Keterangan', 'Rekening', 'Akun Lawan', 'Penerimaan\n(Debit)', 'Pengeluaran\n(Kredit)', 'Saldo'];
    const lebar = [10.0, 11.0, 16.0, 22.0, 46.0, 14.0, 28.0, 15.0, 15.0, 16.0];
    final cetak = dicetak ?? DateTime.now();
    String tglId(DateTime d) => '${d.day} ${_bulanId[d.month - 1]} ${d.year}';
    String q(String sheet) => "'${sheet.replaceAll("'", "''")}'";

    void tulis(xls.Worksheet ws, int r, int c, Object? v, _G g, {String? rumus}) {
      final range = ws.getRangeByIndex(r, c);
      if (rumus != null) {
        range.setFormula(rumus, v is String ? v : (v as num).toDouble());
      } else if (v is num) {
        range.setNumber(v.toDouble());
      } else if (v != null) {
        range.setText(v.toString());
      }
      g.pasang(range.cellStyle);
    }

    void kop(xls.Worksheet ws, String nama, String periode, int kolomAkhir,
        {bool judulDiBanner = false}) {
      final perusahaan = namaUsaha.toUpperCase();
      _kopEkspor(ws, judulDiBanner ? nama : perusahaan, kolomAkhir, logo);
      tulis(ws, 2, 1, judulDiBanner ? perusahaan : nama, subjudul);
      if (!judulDiBanner) {
        tulis(ws, 3, 1, periode, teks);
        tulis(ws, 4, 1, 'Dalam Rupiah · dicetak ${tglId(cetak)} dari aplikasi $namaUsaha', info);
      }
      for (final r in [2, if (!judulDiBanner) ...[3, 4]]) {
        ws.merge(r, 1, r, kolomAkhir);
      }
      ws
        ..landscape = true
        ..fitToWidth = true
        ..footer = '&L$nama · $periode&RHalaman &P dari &N';
    }

    // Akun lawan dari aturan jurnal kas yang sama dengan pembukuan, supaya rekap per pos cocok dengan jurnal.
    String akunLawan(CashflowTransactionEntity tx) {
      final j = jurnalKas(tx, tx.hutangPiutangId == null ? null : hutangPiutang[tx.hutangPiutangId], null, kelompokBeban);
      if (j == null) return tx.kategori == kategoriTransferInternal ? '- Transfer antar rekening' : '- Tanpa jurnal';
      final lawan = j.baris.where((b) => b.akun != Akun.KAS).toList();
      if (lawan.isEmpty) return '-';
      final utama = lawan.reduce((x, y) => y.debit + y.kredit > x.debit + x.kredit ? y : x);
      return '${utama.akun} ${Akun.NAMA[utama.akun] ?? ''}';
    }

    String rekening(CashflowTransactionEntity t) {
      final s = t.sumberDana?.trim();
      if (s != null && s.isNotEmpty) return s;
      return t.metodePembayaran.toLowerCase().contains('tunai') ? 'Kas Tunai' : 'Bank';
    }

    // Pos arus kas (metode langsung) → awalan kode akun lawan.
    const posOperasi = [
      ('Penerimaan dari pelanggan', ['1200', '2200', '4100']),
      ('Pendapatan lain-lain', ['4200']),
      ('Pembayaran bahan baku & supplier', ['1300', '2100', '2150']),
      ('Jasa sablon', ['5200']),
      ('Ongkir pengiriman', ['6100']),
      ('Fee marketing', ['6200']),
      ('Beban operasional, umum & lain-lain', ['5100', '5300', '6300', '6400', '6500', '6600', '6700', '6900']),
      ('Kasbon karyawan & piutang lain', ['1210']),
      ('PPN', ['1500', '2300']),
    ];
    const posInvestasi = [('Pembelian aset tetap', ['1400'])];
    const posPendanaan = [
      ('Setoran modal & saldo awal rekening', ['3100', '3300']),
      ('Pengembalian modal / bagi hasil pemilik', ['3200']),
    ];

    final urut = [...transaksi]..sort((a, b) {
        final c = _tglIso(a.tanggal).compareTo(_tglIso(b.tanggal));
        return c != 0 ? c : a.createdAt.compareTo(b.createdAt);
      });
    final perBulan = <String, List<CashflowTransactionEntity>>{};
    for (final tx in urut) {
      final iso = _tglIso(tx.tanggal);
      perBulan.putIfAbsent(iso.length >= 7 ? iso.substring(0, 7) : 'Umum', () => []).add(tx);
    }

    final rekap = _sheetBaru(wb, 'Rekap Tahunan');
    // Per bulan: nama sheet + sel (dan nilai) saldo awal, penerimaan, pengeluaran, saldo akhir, arus operasi/investasi/pendanaan.
    final ringkas = <({String sheet, String label, Map<String, (String, double)> sel})>[];

    var saldo = saldoAwal;
    String? selSaldoSebelum;
    for (final e in perBulan.entries) {
      final bagian = e.key.split('-');
      final th = bagian.length == 2 ? int.tryParse(bagian[0]) : null, bln = bagian.length == 2 ? int.tryParse(bagian[1]) : null;
      final adaBulan = th != null && bln != null && bln >= 1 && bln <= 12;
      final label = adaBulan ? '${_bulanId[bln - 1]} $th' : e.key;
      final nama = (label.length > 31 ? label.substring(0, 31) : label).replaceAll('/', '-');
      final ws = _sheetBaru(wb, nama);
      final awalBulan = adaBulan ? DateTime(th, bln, 1) : null;
      final akhirBulan = adaBulan ? DateTime(th, bln + 1, 0) : null;
      kop(ws, 'BUKU KAS & BANK', adaBulan ? 'Periode ${tglId(awalBulan!)} s.d. ${tglId(akhirBulan!)}' : 'Periode $label', kolom.length);
      for (var c = 0; c < kolom.length; c++) {
        tulis(ws, 6, c + 1, kolom[c], head);
        ws.setColumnWidth(c + 1, lebar[c]);
      }
      ws
        ..freeze(7, 3)
        ..autoFilter(6, 1, kolom.length)
        ..ulangBaris = 6;

      // Saldo awal: dari saldo akhir sheet bulan sebelumnya (berantai), bulan pertama dari saldo sebelum periode.
      const r0 = 7;
      tulis(ws, r0, 1, null, miring);
      if (awalBulan != null) tulis(ws, r0, 2, _serial(awalBulan), miringTgl);
      tulis(ws, r0, 3, '-', miring);
      tulis(ws, r0, 4, 'Saldo Awal', miring);
      tulis(ws, r0, 5, selSaldoSebelum == null ? 'Saldo awal periode' : 'Saldo akhir bulan sebelumnya', miring);
      for (final c in [6, 7, 8, 9]) {
        tulis(ws, r0, c, null, miring);
      }
      tulis(ws, r0, 10, saldo, miringNilai, rumus: selSaldoSebelum);
      final saldoAwalBulan = saldo;

      var r = r0;
      var masuk = 0.0, keluar = 0.0;
      final akun = <String>[];
      final perRek = <String, (double, double)>{}, perKat = <String, (double, double)>{};
      for (final (i, tx) in e.value.indexed) {
        r++;
        final m = tx.tipe.toUpperCase() == 'MASUK';
        saldo += m ? tx.nominal : -tx.nominal;
        if (m) {
          masuk += tx.nominal;
        } else {
          keluar += tx.nominal;
        }
        final a = akunLawan(tx), rek = rekening(tx);
        akun.add(a);
        final pr = perRek[rek] ?? (0.0, 0.0);
        perRek[rek] = m ? (pr.$1 + tx.nominal, pr.$2) : (pr.$1, pr.$2 + tx.nominal);
        final pk = perKat[tx.kategori] ?? (0.0, 0.0);
        perKat[tx.kategori] = m ? (pk.$1 + tx.nominal, pk.$2) : (pk.$1, pk.$2 + tx.nominal);
        final iso = _tglIso(tx.tanggal);
        final d = DateTime.tryParse(iso.length >= 10 ? iso.substring(0, 10) : '');
        final ref = (tx.referensiTransaksi ?? '').trim();
        tulis(ws, r, 1, i + 1, tengah);
        if (d != null) {
          tulis(ws, r, 2, _serial(d), tanggal);
        } else {
          tulis(ws, r, 2, tx.tanggal, tengah);
        }
        tulis(ws, r, 3, ref.isNotEmpty ? ref : 'KAS-${tx.id}', teks);
        tulis(ws, r, 4, tx.kategori, teks);
        tulis(ws, r, 5, tx.keterangan.trim().isEmpty ? tx.kategori : tx.keterangan.trim(), teksWrap);
        tulis(ws, r, 6, rek, teks);
        tulis(ws, r, 7, a, teks);
        tulis(ws, r, 8, m ? tx.nominal : null, nilai);
        tulis(ws, r, 9, m ? null : tx.nominal, nilai);
        tulis(ws, r, 10, saldo, nilai, rumus: 'J${r - 1}+H$r-I$r');
      }
      final akhir = r;
      final rTot = ++r;
      final h = 'H${r0 + 1}:H$akhir', k = 'I${r0 + 1}:I$akhir', g = 'G${r0 + 1}:G$akhir', f = 'F${r0 + 1}:F$akhir';
      for (var c = 1; c <= kolom.length; c++) {
        tulis(ws, rTot, c, null, totTeks);
      }
      tulis(ws, rTot, 5, 'Jumlah mutasi & saldo akhir', totTeks);
      tulis(ws, rTot, 8, masuk, totNilai, rumus: 'SUM($h)');
      tulis(ws, rTot, 9, keluar, totNilai, rumus: 'SUM($k)');
      tulis(ws, rTot, 10, saldo, totNilai, rumus: 'J$r0+H$rTot-I$rTot');

      for (var baris = 6; baris <= rTot; baris++) {
        for (var c = 1; c <= kolom.length; c++) {
          final gaya = ws.getRangeByIndex(baris, c).cellStyle;
          gaya.borders.all.lineStyle = xls.LineStyle.thin;
          gaya.vAlign = xls.VAlignType.center;
          if (baris > 6 && c >= 3 && c <= 7) {
            gaya
              ..hAlign = xls.HAlignType.left
              ..indent = 1;
          }
        }
      }
      ws.setMinimumRowHeight(6, 28);
      ws.setMinimumRowHeight(rTot, 24);


      // Kotak ringkasan: label di D:G (digabung), nilai di H.
      void baris(int rr, String lbl, _G gl, [double? v, String? rumus, _G gv = nilai]) {
        tulis(ws, rr, 4, lbl, gl);
        for (final c in [5, 6, 7]) {
          tulis(ws, rr, c, null, gl);
        }
        ws.merge(rr, 4, rr, 7);
        if (v != null) tulis(ws, rr, 8, v, gv, rumus: rumus);
      }

      // 1. Rekonsiliasi
      r += 3;
      baris(r++, 'REKONSILIASI SALDO KAS', seksi);
      tulis(ws, r - 1, 8, 'Rp', seksi.dengan(rata: xls.HAlignType.right));
      final rA = r;
      baris(r++, 'Saldo awal bulan', pos, saldoAwalBulan, 'J$r0');
      baris(r++, 'Ditambah: penerimaan kas', pos, masuk, 'H$rTot');
      baris(r++, 'Dikurangi: pengeluaran kas', pos, -keluar, '-I$rTot');
      final rHit = r;
      baris(r++, 'Saldo akhir menurut perhitungan', subTeks, saldo, 'SUM(H$rA:H${r - 2})', subNilai);
      final rBuku = r;
      baris(r++, 'Saldo akhir menurut buku kas (baris terakhir)', pos, saldo, 'J$akhir');
      baris(r, 'Selisih', totTeks, 0, 'H$rHit-H$rBuku', totNilai);
      tulis(ws, r, 9, 'Sesuai', status, rumus: 'IF(ABS(H$r)<1,"Sesuai","Periksa")');
      r++;

      // 2. Arus kas per pos (metode langsung)
      double netPos(List<String> awalan) {
        var n = 0.0;
        for (final (x, tx) in e.value.indexed) {
          if (awalan.any((p) => akun[x].startsWith(p))) n += tx.tipe.toUpperCase() == 'MASUK' ? tx.nominal : -tx.nominal;
        }
        return n;
      }

      String rumusPos(List<String> awalan) {
        final kriteria = '{${awalan.map((p) => '"$p*"').join(',')}}';
        return 'SUM(SUMIFS($h,$g,$kriteria))-SUM(SUMIFS($k,$g,$kriteria))';
      }

      r += 2;
      baris(r++, 'ARUS KAS MENURUT POS (metode langsung)', seksi);
      tulis(ws, r - 1, 8, 'Rp', seksi.dengan(rata: xls.HAlignType.right));
      final selPos = <String, (String, double)>{};
      int bagianPos(String namaBagian, String kunci, List<(String, List<String>)> daftar, String labelSub) {
        baris(r++, namaBagian, kelompok);
        final mulai = r;
        var tot = 0.0;
        for (final (lbl, awalan) in daftar) {
          final v = netPos(awalan);
          tot += v;
          baris(r++, lbl, pos, v, rumusPos(awalan));
        }
        baris(r, labelSub, subTeks, tot, 'SUM(H$mulai:H${r - 1})', subNilai);
        selPos[kunci] = ('H$r', tot);
        return r++;
      }

      final rOp = bagianPos('Aktivitas operasi', 'operasi', posOperasi, 'Arus kas bersih dari aktivitas operasi');
      final rInv = bagianPos('Aktivitas investasi', 'investasi', posInvestasi, 'Arus kas bersih dari aktivitas investasi');
      final rDana = bagianPos('Aktivitas pendanaan', 'pendanaan', posPendanaan, 'Arus kas bersih dari aktivitas pendanaan');
      final lain = (masuk - keluar) - selPos.values.fold(0.0, (a, s) => a + s.$2);
      final rLain = r;
      baris(r++, 'Transfer antar rekening & transaksi tanpa jurnal', pos, lain, 'H$rTot-I$rTot-H$rOp-H$rInv-H$rDana');
      baris(r++, 'Kenaikan (penurunan) kas bersih', totTeks, masuk - keluar, 'H$rOp+H$rInv+H$rDana+H$rLain', totNilai);
      tulis(ws, r++, 4, 'Arus kas bukan laba. Laba-rugi (basis akrual: penjualan saat dikirim, HPP saat barang keluar) ada di Laporan Keuangan.', info);

      // 3. Usulan alokasi surplus kas operasi
      final surplus = math.max(0.0, selPos['operasi']!.$2);
      r += 1;
      baris(r++, 'USULAN ALOKASI SURPLUS KAS OPERASI', seksi);
      tulis(ws, r - 1, 8, 'Rp', seksi.dengan(rata: xls.HAlignType.right));
      tulis(ws, r - 1, 9, 'Porsi', seksi.dengan(rata: xls.HAlignType.center));
      final rSur = r;
      baris(r++, 'Surplus kas operasi (0 bila minus)', pos, surplus, 'MAX(0,H$rOp)');
      final mulaiAl = r;
      for (final (lbl, porsi) in alokasi) {
        baris(r, lbl, pos, (surplus * porsi).roundToDouble(), 'ROUND(I$r*H\$$rSur,0)');
        tulis(ws, r++, 9, porsi, persen);
      }
      baris(r, 'Jumlah dialokasikan', subTeks, alokasi.fold<double>(0.0, (a, x) => a + (surplus * x.$2).roundToDouble()), 'SUM(H$mulaiAl:H${r - 1})', subNilai);
      tulis(ws, r, 9, alokasi.fold<double>(0.0, (a, x) => a + x.$2), persen, rumus: 'SUM(I$mulaiAl:I${r - 1})');
      r++;
      tulis(ws, r++, 4, 'Usulan, bukan keputusan. Ubah kolom Porsi bila pembagian berbeda.', info);

      // 4–5. Rincian per kategori (seperti buku kas manual) dan mutasi per rekening, rumus SUMIFS ke tabel di atas.
      void tabelPer(String judulTabel, Map<String, (double, double)> data, String kolomKunci) {
        r += 1;
        tulis(ws, r, 4, judulTabel, seksi);
        tulis(ws, r, 5, null, seksi);
        tulis(ws, r, 6, 'Penerimaan', seksi.dengan(rata: xls.HAlignType.right));
        tulis(ws, r, 7, 'Pengeluaran', seksi.dengan(rata: xls.HAlignType.right));
        tulis(ws, r++, 8, 'Bersih', seksi.dengan(rata: xls.HAlignType.right));
        final mulai = r;
        for (final kunci in data.keys.toList()..sort()) {
          final (mk, kl) = data[kunci]!;
          tulis(ws, r, 4, kunci, pos);
          tulis(ws, r, 5, null, pos);
          ws.merge(r, 4, r, 5);
          tulis(ws, r, 6, mk, nilai, rumus: 'SUMIFS($h,$kolomKunci,D$r)');
          tulis(ws, r, 7, kl, nilai, rumus: 'SUMIFS($k,$kolomKunci,D$r)');
          tulis(ws, r, 8, mk - kl, nilai, rumus: 'F$r-G$r');
          r++;
        }
        tulis(ws, r, 4, 'Jumlah', totTeks);
        tulis(ws, r, 5, null, totTeks);
        tulis(ws, r, 6, masuk, totNilai, rumus: 'SUM(F$mulai:F${r - 1})');
        tulis(ws, r, 7, keluar, totNilai, rumus: 'SUM(G$mulai:G${r - 1})');
        tulis(ws, r, 8, masuk - keluar, totNilai, rumus: 'F$r-G$r');
        r += 2;
      }

      tabelPer('RINCIAN PER KATEGORI', perKat, 'D${r0 + 1}:D$akhir');
      tabelPer('MUTASI PER REKENING', perRek, f);

      selSaldoSebelum = '${q(nama)}!J$rTot';
      ringkas.add((sheet: nama, label: label, sel: {
        'awal': ('J$r0', saldoAwalBulan),
        'masuk': ('H$rTot', masuk),
        'keluar': ('I$rTot', keluar),
        'akhir': ('J$rTot', saldo),
        ...selPos,
      }));
    }

    // Rekap Tahunan: semua angka merujuk sheet bulanan, jadi koreksi di sheet bulan ikut terbawa.
    const kolRekap = ['Bulan', 'Saldo Awal', 'Penerimaan', 'Pengeluaran', 'Saldo Akhir', 'Arus Kas\nOperasi', 'Arus Kas\nInvestasi', 'Arus Kas\nPendanaan'];
    const kunciRekap = ['awal', 'masuk', 'keluar', 'akhir', 'operasi', 'investasi', 'pendanaan'];
    final periodeRekap = ringkas.isEmpty ? 'Tidak ada transaksi' : 'Periode ${ringkas.first.label} s.d. ${ringkas.last.label}';
    kop(rekap, 'REKAP KAS & BANK BULANAN', periodeRekap, kolRekap.length,
        judulDiBanner: true);
    const headerRekap = 4;
    const awalDataRekap = headerRekap + 1;
    for (var c = 0; c < kolRekap.length; c++) {
      tulis(rekap, headerRekap, c + 1, kolRekap[c], head);
      rekap.setColumnWidth(c + 1, c == 0 ? 18 : 16);
    }
    rekap
      ..freeze(awalDataRekap)
      ..ulangBaris = headerRekap;
    var rr = awalDataRekap;
    for (final b in ringkas) {
      tulis(rekap, rr, 1, b.label, teks);
      for (final (c, kunci) in kunciRekap.indexed) {
        final (sel, v) = b.sel[kunci]!;
        tulis(rekap, rr, c + 2, v, nilai, rumus: '${q(b.sheet)}!$sel');
      }
      rr++;
    }
    if (ringkas.isNotEmpty) {
      const a = awalDataRekap;
      final z = rr - 1;
      double jumlah(String kunci) => ringkas.fold(0.0, (s, b) => s + b.sel[kunci]!.$2);
      for (var c = 1; c <= kolRekap.length; c++) {
        tulis(rekap, rr, c, null, totTeks);
      }
      tulis(rekap, rr, 1, 'Jumlah', totTeks);
      tulis(rekap, rr, 2, ringkas.first.sel['awal']!.$2, totNilai, rumus: 'B$a');
      tulis(rekap, rr, 3, jumlah('masuk'), totNilai, rumus: 'SUM(C$a:C$z)');
      tulis(rekap, rr, 4, jumlah('keluar'), totNilai, rumus: 'SUM(D$a:D$z)');
      tulis(rekap, rr, 5, ringkas.last.sel['akhir']!.$2, totNilai, rumus: 'E$z');
      for (final (c, kunci) in ['operasi', 'investasi', 'pendanaan'].indexed) {
        final kol = _huruf(c + 6);
        tulis(rekap, rr, c + 6, jumlah(kunci), totNilai, rumus: 'SUM($kol$a:$kol$z)');
      }
      final rJ = rr;
      rr += 2;
      tulis(rekap, rr, 1, 'Cek: saldo awal + penerimaan - pengeluaran - saldo akhir', info);
      rekap.merge(rr, 1, rr, 4);
      tulis(rekap, rr, 5, 0, nilai, rumus: 'B$rJ+C$rJ-D$rJ-E$rJ');
      tulis(rekap, rr, 6, 'Sesuai', status, rumus: 'IF(ABS(E$rr)<1,"Sesuai","Periksa")');
    }
    // Ditulis ke workbook pemanggil: pemanggil yang menyimpan.
    if (workbook != null) return Uint8List(0);
    return Uint8List.fromList(wb.saveAsStream());
  }

  /// ExcelService.exportCustomerOrderHistory Kotlin: info customer, tabel pesanan (terbaru dulu), baris TOTAL RINGKASAN.
  static Uint8List riwayatPesanan(CustomerEntity c, List<InvoiceEntity> invoices, Map<String, List<InvoiceItemEntity>> itemPerInvoice) {
    final wb = xls.Workbook();
    final t = _Tabel(_sheetBaru(wb, 'Riwayat Pesanan'));
    const ring = _ringkasLabel;
    const teksWrap = _G(kotak: true, tengahV: true, wrap: true);
    t.sel(1, 1, 'CUSTOMER:', ring);
    t.sel(1, 2, c.namaCustomer + ((c.namaBisnis ?? '').isNotEmpty ? ' (${c.namaBisnis})' : ''), teksWrap);
    t.sel(2, 1, 'TELEPON / ALAMAT:', ring);
    t.sel(2, 2, '${c.phone ?? '-'} | ${c.alamat.isEmpty ? '-' : c.alamat}', teksWrap);
    const kolom = ['No', 'Tanggal', 'Nomor Invoice', 'Item', 'Qty', 'Total', 'Status'];
    t.header(kolom, baris: 5);
    var r = 6, totalQty = 0, totalNilai = 0.0;
    final urut = [...invoices]..sort((a, b) => b.tanggal.compareTo(a.tanggal));
    for (final inv in urut) {
      final items = itemPerInvoice[inv.id] ?? const <InvoiceItemEntity>[];
      final qty = items.fold(0, (a, i) => a + i.qty);
      totalQty += qty;
      totalNilai += inv.totalAkhir;
      _baris(t, r, [
        (r - 5, _jumlah), (inv.tanggal, _teksTengah), (inv.nomorInvoice, teksWrap),
        (items.isEmpty ? '-' : items.map((i) => '${i.namaBarang} (${_ribuan(i.qty)} ${i.unit})').join('\n'), teksWrap),
        (qty, _jumlah), (inv.totalAkhir, _uang), (inv.statusPesanan, _teksTengah),
      ]);
      r++;
    }
    t.sel(r, 1, 'TOTAL RINGKASAN', ring);
    for (var col = 2; col <= 4; col++) {
      t.sel(r, col, '', ring);
    }
    t.sel(r, 5, totalQty, ring.dengan(rata: xls.HAlignType.right, fmt: _qty));
    t.sel(r, 6, totalNilai, ring.dengan(rata: xls.HAlignType.right, fmt: _rupiah));
    t.sel(r, 7, '${invoices.length} Transaksi', ring);
    t.autosize(kolom.length);
    return Uint8List.fromList(wb.saveAsStream());
  }
}
