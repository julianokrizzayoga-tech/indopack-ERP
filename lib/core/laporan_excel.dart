// Laporan Excel = port 1:1 app Kotlin: utils/ExcelStyleHelper.kt, export/ExcelReportExporter.kt,
// export/LaporanKeuanganExcel.kt, ExcelService.exportMasterlistIndopack, dan
// ReportsViewModel.exportReport (8 modul). Kolom, urutan sheet, gaya, dan rumus TOTAL sama dengan template Kotlin.
import 'dart:math' as math;
import 'dart:typed_data';

import 'akuntansi.dart';
import 'entities.dart';
import 'helpers.dart' show KATEGORI_EKUITAS, dihitungDiLaba;
import 'indopack_repository.dart';
import 'jadwal_produksi.dart';
import 'xlsx.dart' as xls;

const _bulanId = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
const _bulanEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// Modul laporan sama dengan pilihan di ExportReportsScreen Kotlin (reportType 0-7).
enum ModulLaporan {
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
    '7 Hari Terakhir' => (iso(n.subtract(const Duration(days: 7))), iso(n)),
    'Bulan Lalu' => (iso(DateTime(n.year, n.month - 1, 1)), iso(DateTime(n.year, n.month, 0))),
    'Bulan Ini' => (iso(DateTime(n.year, n.month, 1)), iso(n)),
    _ => ('2020-01-01', '2030-12-31'),
  };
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
      ..indent = indent
      ..wrap = wrap
      ..borderTop = atas
      ..borderBottom = bawah;
    s.borders.all.lineStyle = kotak ? xls.LineStyle.thin : xls.LineStyle.none;
  }
}

const _rupiah = '"Rp "#,##0';
const _qty = '#,##0';
const _persen = '0.0%';
const _tanggal = 'dd/mm/yyyy';
const _kuning = 'FFFF00';

const _header = _G(bold: true, size: 11, latar: _kuning, rata: xls.HAlignType.center, kotak: true, tengahV: true);
const _teks = _G(kotak: true, tengahV: true, rata: xls.HAlignType.left);
const _teksTengah = _G(kotak: true, tengahV: true, rata: xls.HAlignType.center);
const _uang = _G(kotak: true, tengahV: true, rata: xls.HAlignType.right, fmt: _rupiah);
const _jumlah = _G(kotak: true, tengahV: true, rata: xls.HAlignType.right, fmt: _qty);
const _pct = _G(kotak: true, tengahV: true, rata: xls.HAlignType.right, fmt: _persen);
const _tgal = _G(kotak: true, tengahV: true, rata: xls.HAlignType.center, fmt: _tanggal);
const _peringatan = _G(bold: true, kotak: true, tengahV: true, rata: xls.HAlignType.right);
const _totalDasar = _G(bold: true, size: 11, latar: _kuning, rata: xls.HAlignType.right, kotak: true, tengahV: true);
const _banner = _G(bold: true, latar: _kuning, rata: xls.HAlignType.left, kotak: true, tengahV: true);
const _ringkasLabel = _G(bold: true, latar: _kuning, rata: xls.HAlignType.left, kotak: true, tengahV: true);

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
    for (var i = 0; i < kolom.length; i++) {
      sel(baris, i + 1, kolom[i], _header);
    }
  }

  /// writeTotalRow Kotlin: seluruh lebar tabel kuning, "TOTAL" di [labelKol], SUM di kolom angka.
  void total(int baris, int awal, int akhir, int labelKol, {Set<int> rupiah = const {}, Set<int> qty = const {}}) {
    final maxCol = [labelKol, ...rupiah, ...qty].reduce(math.max);
    final lebar = math.max(_kolomBaris[awal - 1] ?? 0, maxCol);
    for (var c = 1; c <= lebar; c++) {
      sel(baris, c, null, _totalDasar);
    }
    sel(baris, labelKol, 'TOTAL', _totalDasar);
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
      ws.setColumnWidth(c, (((_len[c] ?? 8) + 6).toDouble()).clamp(18.75, 101.5));
    }
  }
}

// ───────────────────────── Laporan Keuangan (LaporanKeuanganExcel.kt) ─────────────────────────

enum _J { teks, teksTebal, kepala, kelompok, baris, subtotal, total, kecil, cekOk, cekGagal }

_G _lk(_J j, {bool angka = false, int indent = 0, bool persen = false}) {
  final tebal = {_J.teksTebal, _J.kepala, _J.kelompok, _J.subtotal, _J.total, _J.cekOk, _J.cekGagal}.contains(j);
  final abu = j == _J.kepala || j == _J.kelompok ? 'C0C0C0' : null;
  final pakaiGaris = angka || persen;
  return _G(
    bold: tebal,
    italic: j == _J.kecil,
    size: j == _J.kecil ? 9 : 10,
    warna: switch (j) { _J.kecil => '808080', _J.cekOk => '008000', _J.cekGagal => '800000', _ => null },
    latar: abu,
    fmt: persen ? '0.0;(0.0);"-"' : (angka ? '#,##0;(#,##0);"-"' : null),
    rata: pakaiGaris ? xls.HAlignType.right : null,
    indent: indent,
    atas: j == _J.kepala || ((j == _J.subtotal || j == _J.total) && pakaiGaris) ? xls.LineStyle.thin : xls.LineStyle.none,
    bawah: j == _J.kepala ? xls.LineStyle.thin : (j == _J.total && pakaiGaris ? xls.LineStyle.double : xls.LineStyle.none),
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
    ..showGridlines = false
    ..landscape = mendatar
    ..fitToWidth = true;
  for (var i = 0; i < lebar.length; i++) {
    ws.setColumnWidth(i + 1, lebar[i].toDouble());
  }
  final p = _Penulis(ws);
  for (final (t, g) in [
    (perusahaan.toUpperCase(), _lk(_J.teksTebal)),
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
          p.tulis([(_tanggalPanjang(j.jurnal.tanggal), teks), (j.jurnal.id, tebal), (j.jurnal.referensi, teks), (j.jurnal.keterangan, teks), (b.akun, teks), (nama(b.akun), akunGaya), (b.debit, angka), (b.kredit, angka)]);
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
      p.tulis([(_tanggalPanjang(lap.dari), teks), (null, null), ('Saldo awal', _lk(_J.kecil)), (null, null), (null, null), (saldo, angka)]);
      var d = 0.0, k = 0.0;
      for (final (j, b) in baris) {
        saldo += b.debit - b.kredit;
        d += b.debit;
        k += b.kredit;
        p.tulis([(_tanggalPanjang(j.tanggal), teks), (j.id, teks), (j.keterangan, teks), (b.debit, angka), (b.kredit, angka), (saldo, angka)]);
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

class LaporanExcel {
  /// Satu modul laporan = satu file .xlsx, sama dengan ReportsViewModel.exportReport Kotlin.
  static Future<Uint8List> buat(IndopackRepository repo, ModulLaporan modul, String dari, String sampai) async {
    final wb = xls.Workbook();
    final s = repo.db.store;
    final produk = {for (final p in s.products.values) p.kodeBarang: p};
    final mutasiPeriode = repo.getAllStockMovements().where((m) => _diRentang(m.tanggal, dari, sampai)).toList();

    switch (modul) {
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
    final transaksi = semua.where((t) => _tglIso(t.tanggal).compareTo(dari) >= 0).toList()..sort((a, b) => _tglIso(a.tanggal).compareTo(_tglIso(b.tanggal)));
    // Tutup buku otomatis: sisa kas sebelum periode = saldo awal
    var saldo = semua.where((t) => _tglIso(t.tanggal).compareTo(dari) < 0).fold(0.0, (a, t) => a + (t.tipe == 'MASUK' ? t.nominal : -t.nominal)).truncateToDouble();
    String bulanDari(DateTime d) => '${_bulanId[d.month - 1]} ${d.year}';
    final baris = <_BarisKas>[];
    String? bulanJalan;
    if (transaksi.isNotEmpty) {
      for (final tx in transaksi) {
        final tgl = _tgl(tx.tanggal);
        final bulan = bulanDari(tgl);
        if (bulan != bulanJalan) {
          // Tiap bulan dibuka dengan Saldo Awal = sisa kas bulan sebelumnya (seperti Pencatatan Bulanan)
          bulanJalan = bulan;
          baris.add(_BarisKas(tgl, 'Saldo Awal', 'Sisa kas bulan sebelumnya', '-', 0, 0, saldo));
        }
        final debit = tx.tipe == 'MASUK' ? tx.nominal.truncateToDouble() : 0.0;
        final kredit = tx.tipe == 'KELUAR' ? tx.nominal.truncateToDouble() : 0.0;
        saldo += debit - kredit;
        baris.add(_BarisKas(tgl, tx.kategori, tx.keterangan.trim().isEmpty ? 'Transaksi Kas' : tx.keterangan, tx.sumberDana ?? tx.metodePembayaran, debit, kredit, saldo));
      }
    } else {
      final bayar = repo.db.store.payments.values.where((p) => _diRentang(p.tanggal, dari, sampai)).toList()..sort((a, b) => _tglIso(a.tanggal).compareTo(_tglIso(b.tanggal)));
      for (final p in bayar) {
        saldo += p.jumlah.truncateToDouble();
        baris.add(_BarisKas(_tgl(p.tanggal), 'Penerimaan Kas', 'Pelunasan Invoice - ${p.metode}', 'Kas Utama', p.jumlah.truncateToDouble(), 0, saldo));
      }
    }
    final perBulan = <String, List<_BarisKas>>{};
    for (final b in baris) {
      perBulan.putIfAbsent(bulanDari(b.tanggal), () => []).add(b);
    }
    if (perBulan.isEmpty) {
      final n = DateTime.now();
      perBulan[bulanDari(n)] = [_BarisKas(n, 'Saldo Awal', 'Kas Saldo Awal', 'Kas Utama', 0, 0, 0)];
    }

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

    // Ringkasan per bulan: laba kas tanpa modal (Setoran / Pengembalian Modal) & tanpa pindah dana antar rekening
    {
      final t = _Tabel(_sheetBaru(wb, 'Ringkasan'));
      const kolom = ['Bulan', 'Saldo Awal', 'Pendapatan', 'Biaya', 'Laba Kas', 'Modal Masuk', 'Modal Keluar / Bagi Hasil', 'Saldo Akhir'];
      t.header(kolom);
      var i = 0;
      for (final e in perBulan.entries) {
        final tx = e.value.where((b) => b.kategori != 'Saldo Awal').toList();
        final laba = tx.where((b) => dihitungDiLaba(b.kategori));
        final ekuitas = tx.where((b) => KATEGORI_EKUITAS.contains(b.kategori));
        final pendapatan = laba.fold(0.0, (a, b) => a + b.debit), biaya = laba.fold(0.0, (a, b) => a + b.kredit);
        _baris(t, i + 3, [
          (e.key, _teks),
          (e.value.where((b) => b.kategori == 'Saldo Awal').firstOrNull?.saldo ?? 0.0, _uang),
          (pendapatan, _uang), (biaya, _uang), (pendapatan - biaya, _uang),
          (ekuitas.fold<double>(0, (a, b) => a + b.debit), _uang), (ekuitas.fold<double>(0, (a, b) => a + b.kredit), _uang),
          (e.value.lastOrNull?.saldo ?? 0.0, _uang),
        ]);
        i++;
      }
      t.autosize(kolom.length);
    }

    const kolom = ['Tanggal', 'Kategori', 'Item/Keterangan', 'Akun Kas', 'Debit', 'Kredit', 'Saldo Berjalan'];
    for (final e in perBulan.entries) {
      final t = _Tabel(_sheetBaru(wb, e.key.length > 31 ? e.key.substring(0, 31) : e.key))..header(kolom);
      for (var i = 0; i < e.value.length; i++) {
        final b = e.value[i];
        _baris(t, i + 3, [(b.tanggal, _tgal), (b.kategori, _teks), (b.item, _teks), (b.akun, _teks), (b.debit, _uang), (b.kredit, _uang), (b.saldo, _uang)]);
      }
      if (e.value.isNotEmpty) t.total(e.value.length + 3, 3, e.value.length + 2, 2, rupiah: {5, 6});
      t.autosize(kolom.length);
    }
  }

  // MODUL 1: Master List of Customer + Ringkasan Bisnis & Piutang + Audit Margin (ExcelService.exportMasterlistIndopack)
  static Future<void> _masterlist(xls.Workbook wb, IndopackRepository repo, Map<String, ProductEntity> produk, String dari, String sampai) async {
    final s = repo.db.store;
    final daftar = <InvoiceWithDetails>[];
    for (final inv in s.invoices.values.where((i) => _diRentang(i.tanggal, dari, sampai))) {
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
    ProductEntity? produkTutup(InvoiceItemEntity itm, List<InvoiceItemEntity> items) =>
        (itm.pairedKodeBarang == null ? null : produk[itm.pairedKodeBarang]) ?? produk[items.where((i) => tutup(i) && i.id != itm.id).firstOrNull?.kodeBarang ?? ''];
    // Modal per pcs: biaya nyata (jurnal), lalu modal baris, lalu resep BOM, lalu harga beli master
    ({double cup, double tutup, double sablon, double marketing, double ongkir, double diskon, double hpp}) modal(InvoiceItemEntity itm, List<InvoiceItemEntity> items) {
      final p = produk[itm.kodeBarang], b = boms[itm.kodeBarang], n = nyata[itm.id], pt = produkTutup(itm, items);
      final cup = n?.cup ?? (itm.modalCup > 0 ? itm.modalCup : (b?.modalCup ?? (p?.hargaBeli ?? 0)));
      final tt = n?.tutup ?? (itm.modalTutup > 0 ? itm.modalTutup : (b?.modalTutup ?? (pt?.hargaBeli ?? 0)));
      final sab = n?.sablon ?? (itm.modalSablon > 0 ? itm.modalSablon : (b?.modalSablon ?? 0));
      final mkt = n?.marketing ?? (itm.feeMarketing > 0 ? itm.feeMarketing : (b?.feeMarketing ?? 0));
      final ong = n?.ongkir ?? (itm.ongkirKirim > 0 ? itm.ongkirKirim : (b?.ongkirEst ?? 0));
      final dis = itm.diskonItem > 0 ? itm.diskonItem : (b?.diskon ?? 0);
      final hpp = itm.totalModalPerPcs > 0 ? itm.totalModalPerPcs : math.max(0.0, cup + tt + sab + mkt + ong - dis);
      return (cup: cup, tutup: tt, sablon: sab, marketing: mkt, ongkir: ong, diskon: dis, hpp: hpp);
    }

    double omsetBaris(InvoiceWithDetails d, InvoiceItemEntity itm, int jumlahItem) =>
        jumlahItem == 1 ? d.invoice.totalAkhir : (itm.subtotal > 0 ? itm.subtotal : itm.hargaSatuan * itm.qty);
    int uom(String kode) => (produk[kode]?.uomDusToPcs ?? 0) > 0 ? produk[kode]!.uomDusToPcs : 1000;

    var gPcs = 0, gDus = 0.0, gOmset = 0.0, gHpp = 0.0, gLaba = 0.0, gBayar = 0.0, gPiutang = 0.0;
    for (final d in daftar) {
      gBayar += d.totalPaid;
      gPiutang += d.remainingBalance;
      for (final itm in d.items) {
        final m = modal(itm, d.items);
        gPcs += itm.qty;
        gDus += itm.qty / uom(itm.kodeBarang);
        gOmset += omsetBaris(d, itm, d.items.length);
        gHpp += m.hpp * itm.qty;
        gLaba += (itm.hargaSatuan - m.hpp) * itm.qty;
      }
    }
    final rataMargin = gOmset > 0 ? gLaba / gOmset * 100 : 0.0;

    const hdr = _G(bold: true, latar: _kuning, rata: xls.HAlignType.center, kotak: true, tengahV: true);
    final rLabel = _ringkasLabel, rQty = _ringkasLabel.dengan(rata: xls.HAlignType.right, fmt: _qty);
    final rUang = _ringkasLabel.dengan(rata: xls.HAlignType.right, fmt: _rupiah), rPct = _ringkasLabel.dengan(rata: xls.HAlignType.right, fmt: _persen);
    final peringatanPct = _peringatan.dengan(fmt: _persen);

    void banner(_Tabel t, int r, String teks, int sampaiKol) {
      t.sel(r, 1, teks, _banner);
      for (var c = 2; c <= sampaiKol; c++) {
        t.sel(r, c, null, _banner);
      }
      t.ws.merge(r, 1, r, sampaiKol);
    }

    // SHEET 1: RINGKASAN BISNIS & PIUTANG
    {
      final t = _Tabel(_sheetBaru(wb, 'Ringkasan Bisnis & Piutang'));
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
            final m = modal(itm, d.items);
            mDus += itm.qty / uom(itm.kodeBarang);
            mOmset += omsetBaris(d, itm, d.items.length);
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
    }

    // SHEET 2: MASTER LIST OF CUSTOMER (31 kolom identik template pabrik)
    {
      final t = _Tabel(_sheetBaru(wb, 'Master List of Customer'));
      const kolom = ['Nomor Order', 'Tanggal', 'Tahun', 'Bulan', 'Customer', 'Lokasi', 'Jenis/Material Body', 'Warna', 'Jenis/Material Tutup', 'Warna Tutup',
          'Size Cup', 'Print/Sablon', 'Jumlah (Dus)', 'QTY (Pcs)', 'Modal Cup', 'Modal Tutup', 'Modal Sablon', 'Marketing', 'Ongkir', 'Diskon',
          'Total Modal\n(per pcs)', 'Harga Jual\n(per pcs)', 'Profit\n(per pcs)', 'Total Modal\n(Jumlah orderan)', 'Omset', 'Profit\n(Jumlah orderan)',
          'Margin', 'Note / Evaluasi', 'Pembayaran 1 (DP)', 'Pembayaran 2', 'Sisa Piutang'];
      _baris(t, 2, [for (final h in kolom) (h, hdr)]);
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
          final itm = items[k], p = produk[itm.kodeBarang], pt = produkTutup(itm, items), m = modal(itm, items);
          final isTutup = tutup(itm);
          final matBody = isTutup ? '' : (isi(p?.material).isNotEmpty ? isi(p?.material) : (itm.namaBarang.toLowerCase().contains('injection') ? 'PP Injection Flat' : (p?.kategori ?? 'PP Oval')));
          final wrnBody = isTutup ? '' : isi(p?.warna);
          final matTutup = isTutup ? (isi(p?.namaBarang).isNotEmpty ? isi(p?.namaBarang) : (p?.material ?? '')) : (isi(pt?.namaBarang).isNotEmpty ? isi(pt?.namaBarang) : isi(pt?.material));
          final wrnTutup = isTutup ? isi(p?.warna) : (isi(itm.warnaTutup).isNotEmpty ? isi(itm.warnaTutup) : isi(pt?.warna));
          final size = isi(p?.ukuran).isNotEmpty ? isi(p?.ukuran) : (RegExp(r'(\d+OZ)', caseSensitive: false).firstMatch(itm.namaBarang)?.group(0) ?? '14OZ');
          final w = isi(itm.warnaSablon);
          final sablon = itm.printSablon == 'Polos' ? 'Polos' : (w.isNotEmpty ? 'Sablon ($w)' : (itm.printSablon ?? 'Sablon 1 Warna'));
          final hJual = itm.hargaSatuan, laba = hJual - m.hpp;
          final pct = hJual > 0 ? laba / hJual * 100 : 0.0;
          final kritis = hJual > 0 && pct < 15;
          final tag = pct < 0 ? '⚠️ RUGI' : (kritis ? '⚠️ MARGIN KRITIS (<15%)' : (pct >= 25 ? 'BAGUS (>=25%)' : 'STANDAR'));
          _baris(t, r++, [
            (inv.nomorInvoice, _teks), (_tgl(inv.tanggal), _tgal), (tahun, _teksTengah), (bulanNama, _teksTengah), (namaCust, _teks), (lokasi, _teks),
            (matBody, _teks), (wrnBody, _teks), (matTutup, _teks), (wrnTutup, _teks), (size, _teksTengah), (sablon, _teks),
            (itm.qty / uom(itm.kodeBarang), _jumlah), (itm.qty, _jumlah), (m.cup, _uang), (m.tutup, _uang), (m.sablon, _uang), (m.marketing, _uang),
            (m.ongkir, _uang), (m.diskon, _uang), (m.hpp, _uang), (hJual, _uang), (laba, _uang), (m.hpp * itm.qty, _uang),
            (omsetBaris(d, itm, items.length), _uang), (laba * itm.qty, _uang), (pct / 100, kritis ? peringatanPct : _pct),
            ((inv.catatan ?? '').trim().isEmpty ? tag : '$tag | ${inv.catatan}', _teks),
            (k == 0 ? (d.payments.elementAtOrNull(0)?.jumlah ?? d.totalPaid) : 0.0, _uang),
            (k == 0 ? (d.payments.elementAtOrNull(1)?.jumlah ?? 0.0) : 0.0, _uang),
            (k == 0 ? d.remainingBalance : 0.0, _uang),
          ]);
        }
      }
      _baris(t, r, [
        ('TOTAL KESELURUHAN', rLabel), for (var col = 2; col <= 12; col++) ('', rLabel),
        (gDus, rQty), (gPcs, rQty), for (var col = 15; col <= 23; col++) (0.0, rUang),
        (gHpp, rUang), (gOmset, rUang), (gLaba, rUang), (rataMargin / 100, rPct), ('${daftar.length} Order', rLabel), (gBayar, rUang), (0.0, rUang), (gPiutang, rUang),
      ]);
      t.autosize(31);
    }

    // SHEET 3: AUDIT & KONTROL MARGIN KRITIS (< 15%)
    {
      final t = _Tabel(_sheetBaru(wb, 'Audit & Kontrol Margin Kritis'));
      var r = 2;
      banner(t, r++, 'AUDIT RISIKO & ORDER DENGAN MARGIN KRITIS (< 15%)', 9);
      const hc = ['No', 'Tanggal', 'No Invoice', 'Customer', 'Barang', 'Harga Jual', 'Total HPP', 'Margin (%)', 'Potensi Risiko & Rekomendasi'];
      _baris(t, r++, [for (final h in hc) (h, hdr)]);
      var no = 1;
      for (final d in daftar) {
        for (final itm in d.items) {
          final m = modal(itm, d.items), hJual = itm.hargaSatuan;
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

  /// ExcelService.exportCashflowBukuKas Kotlin: 1 sheet per bulan + rekap HPP, laba, dividen, rekonsiliasi kas.
  static Uint8List cashflowBukuKas(List<CashflowTransactionEntity> transaksi, double saldoAwal) {
    final wb = xls.Workbook();
    const akuntansi = '_-"Rp"* #,##0_-;\\-"Rp"* #,##0_-;_-"Rp"* "-"_-;_-@_-';
    const kiri = _G(size: 11, kotak: true, tengahV: true, rata: xls.HAlignType.left);
    const tengah = _G(size: 11, kotak: true, tengahV: true, rata: xls.HAlignType.center);
    const uang = _G(size: 11, kotak: true, tengahV: true, rata: xls.HAlignType.right, fmt: akuntansi);
    const totLabel = _G(bold: true, size: 11, latar: _kuning, kotak: true, tengahV: true, rata: xls.HAlignType.right);
    const totUang = _G(bold: true, size: 11, latar: _kuning, kotak: true, tengahV: true, rata: xls.HAlignType.right, fmt: akuntansi);
    const ringHead = _G(bold: true, size: 11, latar: _kuning, kotak: true, tengahV: true, rata: xls.HAlignType.left);
    const ringHeadTengah = _G(bold: true, size: 11, latar: _kuning, kotak: true, tengahV: true, rata: xls.HAlignType.center);
    const kolom = ['Tanggal', 'Kategori', 'ITEM', 'Debit (Masuk)', 'Kredit (Keluar)', 'Total Saldo'];

    void tulis(xls.Worksheet ws, int r, int c, Object? v, _G g, {String? rumus}) {
      final range = ws.getRangeByIndex(r, c);
      if (rumus != null) {
        range.setFormula(rumus, (v as num).toDouble());
      } else if (v is num) {
        range.setNumber(v.toDouble());
      } else if (v != null) {
        range.setText(v.toString());
      }
      g.pasang(range.cellStyle);
    }

    void header(xls.Worksheet ws) {
      for (var i = 0; i < kolom.length; i++) {
        tulis(ws, 2, i + 1, kolom[i], _header);
      }
    }

    final urut = [...transaksi]..sort((a, b) {
        final c = _tglIso(a.tanggal).compareTo(_tglIso(b.tanggal));
        return c != 0 ? c : a.createdAt.compareTo(b.createdAt);
      });
    final perBulan = <String, List<CashflowTransactionEntity>>{};
    for (final tx in urut) {
      final iso = _tglIso(tx.tanggal);
      perBulan.putIfAbsent(iso.length >= 7 ? iso.substring(0, 7) : 'Umum', () => []).add(tx);
    }
    if (perBulan.isEmpty) {
      final ws = _sheetBaru(wb, 'Buku Kas');
      header(ws);
      for (final (i, w) in [16, 38, 75, 22, 22, 24].indexed) {
        ws.setColumnWidth(i + 1, w.toDouble());
      }
    }

    var saldo = saldoAwal;
    for (final e in perBulan.entries) {
      final bagian = e.key.split('-');
      final bln = bagian.length == 2 ? int.tryParse(bagian[1]) : null;
      final label = bln != null && bln >= 1 && bln <= 12 ? '${_bulanId[bln - 1]} ${bagian[0]}' : e.key;
      final ws = _sheetBaru(wb, (label.length > 31 ? label.substring(0, 31) : label).replaceAll('/', '-'));
      header(ws);
      var r = 3;
      tulis(ws, r, 1, bagian.length == 2 ? '${bagian[0]}-${bagian[1]}-01' : 'Awal', tengah);
      tulis(ws, r, 2, 'Saldo Awal', kiri);
      tulis(ws, r, 3, 'Sisa Kas Awal Periode', kiri);
      tulis(ws, r, 4, saldo, uang);
      tulis(ws, r, 5, null, uang);
      tulis(ws, r, 6, saldo, uang);
      var debit = saldo, kredit = 0.0;
      // Nilai cache rumus SUMIF Kotlin (Excel tetap menghitung ulang saat dibuka)
      double sumif(String pola, bool masuk) => e.value
          .where((t) => t.kategori.toLowerCase().contains(pola) && (t.tipe.toUpperCase() == 'MASUK') == masuk)
          .fold(0.0, (a, t) => a + t.nominal);
      for (final tx in e.value) {
        r++;
        final sd = tx.sumberDana ?? '';
        final masuk = tx.tipe.toUpperCase() == 'MASUK';
        saldo += masuk ? tx.nominal : -tx.nominal;
        if (masuk) {
          debit += tx.nominal;
        } else {
          kredit += tx.nominal;
        }
        final iso = _tglIso(tx.tanggal);
        tulis(ws, r, 1, iso.length > 10 ? iso.substring(0, 10) : iso, tengah);
        tulis(ws, r, 2, tx.kategori, kiri);
        tulis(ws, r, 3, sd.trim().isNotEmpty && !tx.keterangan.toLowerCase().contains(sd.toLowerCase()) ? '${tx.keterangan} ($sd)' : tx.keterangan, kiri);
        tulis(ws, r, 4, masuk ? tx.nominal : null, uang);
        tulis(ws, r, 5, masuk ? null : tx.nominal, uang);
        tulis(ws, r, 6, saldo, uang, rumus: 'F${r - 1}+D$r-E$r');
      }
      final akhir = r;
      r++;
      tulis(ws, r, 1, null, totLabel);
      tulis(ws, r, 2, null, totLabel);
      tulis(ws, r, 3, 'TOTAL MUTASI KAS', totLabel);
      tulis(ws, r, 4, debit, totUang, rumus: 'SUM(D3:D$akhir)');
      tulis(ws, r, 5, kredit, totUang, rumus: 'SUM(E3:E$akhir)');
      tulis(ws, r, 6, saldo, totUang, rumus: 'F$akhir');

      // Kotak ringkasan: label di kolom B:C (digabung), nominal di kolom D.
      void judul(int baris, String teks) {
        tulis(ws, baris, 2, teks, ringHead);
        tulis(ws, baris, 3, null, ringHead);
        tulis(ws, baris, 4, 'NOMINAL', ringHeadTengah);
        ws.merge(baris, 2, baris, 3);
      }

      void isi(int baris, String teks, double nilai, String? rumus, {_G? gayaLabel, _G? gayaNilai}) {
        tulis(ws, baris, 2, teks, gayaLabel ?? kiri);
        tulis(ws, baris, 3, null, gayaLabel ?? kiri);
        ws.merge(baris, 2, baris, 3);
        tulis(ws, baris, 4, nilai, gayaNilai ?? uang, rumus: rumus);
      }

      String sumifB(String pola, String kol) => 'SUMIF(B3:B$akhir, "*$pola*", ${kol}3:$kol$akhir)';
      r += 3;
      judul(r++, 'REKAP PENDAPATAN & BIAYA POKOK ($label)');
      final pemasukan = sumif('pemasukan', true);
      final rIn = r;
      isi(r++, 'Total Pemasukan Usaha (Omzet / DP / Pelunasan)', pemasukan, sumifB('Pemasukan', 'D'));
      final bahan = sumif('bahan', false), jasa = sumif('jasa', false) + sumif('ekspedisi', false);
      final rBahan = r;
      isi(r++, 'Belanja Bahan Baku (Cup, Tutup, Cat, Thinner)', bahan, sumifB('Bahan', 'E'));
      final rJasa = r;
      isi(r++, 'Jasa Sablon & Ekspedisi / Ongkir', jasa, '${sumifB('Jasa', 'E')} + ${sumifB('Ekspedisi', 'E')}');
      final rHpp = r;
      isi(r++, 'TOTAL BIAYA POKOK PRODUKSI (HPP)', bahan + jasa, 'D$rBahan+D$rJasa', gayaLabel: totLabel, gayaNilai: totUang);

      r += 2;
      judul(r++, 'PERHITUNGAN LABA KOTOR & BERSIH');
      final kotor = pemasukan - bahan - jasa;
      final rGross = r;
      isi(r++, 'Laba Kotor Operasional (Gross Profit)', kotor, 'D$rIn-D$rHpp');
      final opex = sumif('operasional', false), mkt = sumif('marketing', false);
      final rOpex = r;
      isi(r++, 'Biaya Operasional Gudang & Listrik', opex, sumifB('Operasional', 'E'));
      final rMkt = r;
      isi(r++, 'Biaya Marketing & Komisi Sales', mkt, sumifB('Marketing', 'E'));
      final bersih = kotor - opex - mkt;
      final rNet = r;
      isi(r++, 'LABA BERSIH BULANAN (NET PROFIT)', bersih, 'D$rGross-(D$rOpex+D$rMkt)', gayaLabel: totLabel, gayaNilai: totUang);

      r += 2;
      tulis(ws, r, 2, 'RENCANA PEMBAGIAN DIVIDEN & TABUNGAN KAS', ringHead);
      tulis(ws, r, 3, 'PORSI', ringHeadTengah);
      tulis(ws, r++, 4, 'ESTIMASI NOMINAL', ringHeadTengah);
      for (final (nama, porsi) in [
        ('Gaji & Prive Direktur (Om Chudit)', 0.3),
        ('Prive Direktur (Andre)', 0.3),
        ('Dana Cadangan Tabungan Usaha (Saving)', 0.3),
        ('Dana Taktis Cadangan Operasional', 0.1),
      ]) {
        tulis(ws, r, 2, nama, kiri);
        tulis(ws, r, 3, '${(porsi * 100).round()}%', tengah);
        tulis(ws, r++, 4, porsi * bersih, uang, rumus: '$porsi*D$rNet');
      }

      r += 2;
      judul(r++, 'REKONSILIASI STATUS SALDO KAS AKHIR ($label)');
      // Sama dengan Kotlin: baris ini memakai saldo awal periode ekspor, bukan saldo awal bulan.
      isi(r++, 'Saldo Kas Awal Periode', saldoAwal, null);
      isi(r++, 'Total Kas Masuk (Debit)', debit, 'SUM(D3:D$akhir)');
      isi(r++, 'Total Kas Keluar (Kredit)', kredit, 'SUM(E3:E$akhir)');
      isi(r, 'SALDO AKHIR KAS RIIL BERJALAN', saldo, 'F$akhir', gayaLabel: ringHead, gayaNilai: totUang);

      for (final (i, w) in [4800, 9500, 19000, 5600, 5600, 6200].indexed) {
        ws.setColumnWidth(i + 1, w / 256);
      }
    }
    return Uint8List.fromList(wb.saveAsStream());
  }

  /// ExcelService.exportCustomerOrderHistory Kotlin: info customer, tabel pesanan (terbaru dulu), baris TOTAL RINGKASAN.
  static Uint8List riwayatPesanan(CustomerEntity c, List<InvoiceEntity> invoices, Map<String, List<InvoiceItemEntity>> itemPerInvoice) {
    final wb = xls.Workbook();
    final t = _Tabel(_sheetBaru(wb, 'Riwayat Pesanan'));
    const ring = _G(bold: true, latar: _kuning, kotak: true, tengahV: true);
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

class _BarisKas {
  const _BarisKas(this.tanggal, this.kategori, this.item, this.akun, this.debit, this.kredit, this.saldo);
  final DateTime tanggal;
  final String kategori, item, akun;
  final double debit, kredit, saldo;
}
