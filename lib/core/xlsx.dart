// Penulis .xlsx kecil (pengganti syncfusion_flutter_xlsio yang berlisensi komersial). Mendukung yang dipakai
// laporan (setara Apache POI di app Kotlin): teks, angka, tebal/miring, ukuran & warna huruf, warna latar, rata,
// indentasi, garis tipis keliling atau garis atas/bawah tunggal, format angka, lebar kolom, gabung sel,
// kunci baris judul, filter, tanpa garis grid, cetak A4, tinggi baris, dan gambar PNG (logo).
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

enum HAlignType { left, center, right }

enum VAlignType { center }

enum LineStyle { none, thin, medium, thick }

class _Garis {
  LineStyle lineStyle = LineStyle.none;
}

class _Borders {
  final all = _Garis();
}

class CellStyle {
  bool bold = false;
  bool italic = false;
  double fontSize = 11;
  String? fontColor;
  String? backColor;
  HAlignType? hAlign;
  VAlignType? vAlign;
  String? numberFormat;
  int indent = 0;
  bool wrap = false;
  LineStyle borderTop = LineStyle.none;
  LineStyle borderBottom = LineStyle.none;
  String? borderColor;
  final borders = _Borders();

  String get _font => '$bold|$italic|$fontSize|$fontColor';
  String get _border => '${borders.all.lineStyle}|$borderTop|$borderBottom|$borderColor';
  String get _kunci => '$_font|$backColor|$hAlign|$vAlign|$numberFormat|$indent|$wrap|$_border';
}

class _Rumus {
  const _Rumus(this.rumus, this.hasil);
  final String rumus;
  final Object hasil; // double, atau String untuk rumus yang hasilnya teks (IF(...,"Sesuai",...))
}

class _Sel {
  Object? nilai;
  final style = CellStyle();
}

class Range {
  Range._(this._sel);
  final List<_Sel> _sel;

  void setText(String v) {
    for (final s in _sel) {
      s.nilai = v;
    }
  }

  void setNumber(double v) {
    for (final s in _sel) {
      s.nilai = v;
    }
  }

  /// Rumus Excel (tanpa '='), mis. SUM(E3:E9). [hasil] disimpan sebagai nilai tampil sebelum Excel menghitung ulang.
  void setFormula(String rumus, Object hasil) {
    for (final s in _sel) {
      s.nilai = _Rumus(rumus, hasil);
    }
  }

  /// Satu sel: gayanya langsung. Banyak sel: hanya `bold` yang dipakai (cukup untuk excel_service).
  CellStyle get cellStyle => _sel.length == 1 ? _sel.first.style : _GayaBanyak(_sel);
}

class _GayaBanyak extends CellStyle {
  _GayaBanyak(this._sel);
  final List<_Sel> _sel;

  @override
  set bold(bool v) {
    for (final s in _sel) {
      s.style.bold = v;
    }
  }
}

class _Gambar {
  const _Gambar(this.png, this.baris, this.kolom, this.lebar, this.tinggi, this.geserX, this.geserY, {this.jarakKanan});
  final List<int> png;
  final int baris, kolom;
  final double lebar, tinggi, geserY;
  final double? geserX;
  final double? jarakKanan;
}

class _Pie {
  const _Pie(this.judul, this.refKategori, this.refNilai, this.kategori, this.nilai, this.baris, this.kolom, this.lebar, this.tinggi, this.palet);
  final String judul, refKategori, refNilai;
  final List<String> kategori;
  final List<double> nilai;
  final int baris, kolom;
  final double lebar, tinggi;
  final List<String> palet;
}

class Worksheet {
  Worksheet(this.name);
  String name;
  final Map<int, Map<int, _Sel>> _baris = {};
  final Map<int, double> _lebar = {};
  final Set<int> _kolomLogoKop = {};
  double _lebarCetak(int kolom) => _kolomLogoKop.contains(kolom)
      ? (_lebar[kolom] ?? 10).clamp(10.0, double.infinity).toDouble()
      : _lebar[kolom] ?? 8.43;
  final Map<int, double> _tinggi = {};
  final List<_Gambar> _gambar = [];
  final List<_Pie> _grafik = [];

  /// Grafik pie Excel asli (ikut berubah bila sel sumbernya berubah) di sel (1-based), [lebar] x [tinggi] piksel.
  /// [refKategori]/[refNilai]: rentang sel, mis. 'SUMMARY CF'!$A$2:$A$9. [kategori]/[nilai]: isi saat ini (cache tampilan).
  void addPieChart(String judul, String refKategori, String refNilai, List<String> kategori, List<double> nilai, int baris, int kolom,
          {double lebar = 600, double tinggi = 370, List<String> palet = const []}) =>
      _grafik.add(_Pie(judul, refKategori, refNilai, kategori, nilai, baris, kolom, lebar, tinggi, palet));

  /// Tinggi baris (1-based) dalam poin.
  void setRowHeight(int r, double poin) => _tinggi[r] = poin;

  void setMinimumRowHeight(int r, double poin) {
    if ((_tinggi[r] ?? 0) < poin) setRowHeight(r, poin);
  }

  /// Gambar PNG menempel di sel (1-based), digeser [geserX]/[geserY] piksel, berukuran [lebar] x [tinggi] piksel.
  /// Ukuran tetap walau lebar kolom diubah (oneCellAnchor), jadi rasio logo tidak gepeng.
  void addPicture(List<int> png, int baris, int kolom, {required double lebar, required double tinggi, double? geserX = 0, double geserY = 0}) =>
      _gambar.add(_Gambar(png, baris, kolom, lebar, tinggi, geserX, geserY));
  /// Kop merah pada tempat yang disediakan generator. Logo dan teks memakai
  /// offset yang sama untuk semua lebar tabel.
  void applyIndoPackBanner({
    required int baris,
    required int jumlahBaris,
    required int kiri,
    required int kanan,
    required String judul,
    List<int>? logo,
  }) {
    const tinggiKop = 46.0;
    const sisiLogo = 34.0;
    final adaLogo = kiri < kanan && logo != null && logo.length >= 24;
    final awalJudul = adaLogo ? kiri + 1 : kiri;
    for (var r = baris; r < baris + jumlahBaris; r++) {
      setRowHeight(r, tinggiKop / jumlahBaris);
      for (var c = kiri; c <= kanan; c++) {
        getRangeByIndex(r, c).cellStyle.backColor = '8E0E24';
      }
    }
    final sel = getRangeByIndex(baris, awalJudul)..setText(judul);
    sel.cellStyle
      ..fontColor = 'FFFFFF'
      ..fontSize = 13
      ..bold = true
      ..wrap = true
      ..hAlign = HAlignType.left
      ..vAlign = VAlignType.center
      ..indent = 1;
    if (jumlahBaris > 1 || awalJudul < kanan) {
      merge(baris, awalJudul, baris + jumlahBaris - 1, kanan);
    }
    if (adaLogo) {
      int ukuran(int i) =>
          (logo[i] << 24) | (logo[i + 1] << 16) | (logo[i + 2] << 8) | logo[i + 3];
      final lebar = ukuran(16), tinggi = ukuran(20);
      if (lebar <= 0 || tinggi <= 0) return;
      final skala = sisiLogo / (lebar > tinggi ? lebar : tinggi);
      _kolomLogoKop.add(kiri);
      _lebar.putIfAbsent(kiri, () => 10);
      _gambar.add(_Gambar(logo, baris, kiri, lebar * skala, tinggi * skala,
          null, (tinggiKop * 4 / 3 - tinggi * skala) / 2, jarakKanan: 1));
    }
  }

  final List<String> _gabung = [];
  int? _bekuBaris, _bekuKolom;
  String? _filter;
  ({String name, String ref, List<String> headers})? _table;
  bool showGridlines = true;
  bool landscape = false;
  bool fitToWidth = true;

  /// Footer cetak (kode Excel: &L kiri, &R kanan, &P halaman, &N jumlah halaman).
  String? footer;

  /// Baris 1..[ulangBaris] dicetak ulang di tiap halaman (Print_Titles).
  int? ulangBaris;

  /// Lebar kolom (1-based) dalam satuan karakter, seperti setColumnWidth(i, w * 256) di POI.
  void setColumnWidth(int c, double lebar) => _lebar[c] = lebar;

  /// Gabung sel (1-based, inklusif).
  void merge(int r1, int c1, int r2, int c2) => _gabung.add('${_ref(r1, c1)}:${_ref(r2, c2)}');

  /// Kunci baris di atas [baris] dan kolom di kiri [kolom] (1-based; POI createFreezePane(kolom - 1, baris - 1)).
  void freeze(int baris, [int kolom = 1]) {
    _bekuBaris = baris;
    _bekuKolom = kolom;
  }

  void autoFilter(int r, int c1, int c2) => _filter = '${_ref(r, c1)}:${_ref(r, c2)}';

  /// Tabel Excel dengan kepala satu baris dan tanpa baris total di dalam rentang.
  void addTable(String name, int headerRow, int lastRow, List<String> headers) {
    _table = (name: name, ref: 'A$headerRow:${_ref(lastRow, headers.length)}', headers: headers);
  }

  _Sel _ambil(int r, int c) => _baris.putIfAbsent(r, () => {}).putIfAbsent(c, _Sel.new);

  Range getRangeByIndex(int r, int c, [int? r2, int? c2]) => Range._([
        for (var i = r; i <= (r2 ?? r); i++)
          for (var j = c; j <= (c2 ?? c); j++) _ambil(i, j),
      ]);

  int get _kolomMaks => _baris.values.fold(0, (m, b) => b.keys.fold(m, (x, k) => k > x ? k : x));

  ({int count}) get columns => (count: _kolomMaks);

  void autoFitColumn(int c) {
    var n = 6;
    for (final b in _baris.values) {
      final v = b[c]?.nilai;
      final teks = v is double ? v.round().toString() : (v?.toString() ?? '');
      final len = v is double ? teks.length + (teks.length - 1) ~/ 3 : teks.length;
      if (len > n) n = len;
    }
    _lebar[c] = (n + 2).clamp(6, 60).toDouble();
  }
}

class _Sheets {
  final List<Worksheet> _l = [Worksheet('Sheet1')];
  Worksheet operator [](int i) => _l[i];
  int get count => _l.length;
  Worksheet add() {
    final w = Worksheet('Sheet${_l.length + 1}');
    _l.add(w);
    return w;
  }
}

class Workbook {
  final worksheets = _Sheets();

  void dispose() {}

  List<int> saveAsStream() {
    final gaya = <String, int>{};
    final daftarGaya = <CellStyle?>[null];
    int idGaya(CellStyle s) => gaya.putIfAbsent(s._kunci, () {
          daftarGaya.add(s);
          return daftarGaya.length - 1;
        });

    String esc(String s) => const HtmlEscape(HtmlEscapeMode.attribute).convert(s).replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
    String kolom(int c) {
      var s = '';
      for (var n = c; n > 0; n = (n - 1) ~/ 26) {
        s = String.fromCharCode(65 + (n - 1) % 26) + s;
      }
      return s;
    }

    // Gambar: satu file media per isi PNG (logo yang sama di banyak sheet cukup sekali), satu drawing per sheet.
    final media = <List<int>>[];
    int idMedia(List<int> png) {
      final i = media.indexWhere((m) => identical(m, png));
      if (i >= 0) return i + 1;
      media.add(png);
      return media.length;
    }

    final drawing = <int, String>{}; // nomor sheet (1-based) -> isi drawingN.xml
    final drawingRels = <int, String>{};
    final charts = <String>[]; // isi xl/charts/chartN.xml
    const emu = 9525; // EMU per piksel
    for (var i = 0; i < worksheets._l.length; i++) {
      final g = worksheets._l[i]._gambar, pie = worksheets._l[i]._grafik;
      if (g.isEmpty && pie.isEmpty) continue;
      final anchors = StringBuffer(), rels = StringBuffer();
      for (var k = 0; k < pie.length; k++) {
        final x = pie[k], rid = 'rId${g.length + k + 1}';
        charts.add(_xmlPie(x, esc));
        rels.write('<Relationship Id="$rid" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/chart" Target="../charts/chart${charts.length}.xml"/>');
        anchors.write('<xdr:oneCellAnchor><xdr:from><xdr:col>${x.kolom - 1}</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>${x.baris - 1}</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>'
            '<xdr:ext cx="${(x.lebar * emu).round()}" cy="${(x.tinggi * emu).round()}"/>'
            '<xdr:graphicFrame macro=""><xdr:nvGraphicFramePr><xdr:cNvPr id="${100 + k}" name="Grafik ${k + 1}"/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr>'
            '<xdr:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/></xdr:xfrm><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart">'
            '<c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" r:id="$rid"/></a:graphicData></a:graphic></xdr:graphicFrame>'
            '<xdr:clientData/></xdr:oneCellAnchor>');
      }
      for (var k = 0; k < g.length; k++) {
        final x = g[k];
        // Lebar kolom OOXML memakai satuan karakter Calibri bawaan.
        final lebar = worksheets._l[i]._lebarCetak(x.kolom);
        final kiri = x.jarakKanan != null
            ? (lebar * 7.5 - x.lebar - x.jarakKanan!).clamp(0, double.infinity)
            : x.geserX ?? ((lebar * 7.5 - x.lebar) / 2).clamp(0, double.infinity);
        rels.write('<Relationship Id="rId${k + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
            'Target="../media/image${idMedia(x.png)}.png"/>');
        anchors.write('<xdr:oneCellAnchor><xdr:from><xdr:col>${x.kolom - 1}</xdr:col><xdr:colOff>${(kiri * emu).round()}</xdr:colOff>'
            '<xdr:row>${x.baris - 1}</xdr:row><xdr:rowOff>${(x.geserY * emu).round()}</xdr:rowOff></xdr:from>'
            '<xdr:ext cx="${(x.lebar * emu).round()}" cy="${(x.tinggi * emu).round()}"/>'
            '<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="${k + 2}" name="Gambar ${k + 1}"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>'
            '<xdr:blipFill><a:blip r:embed="rId${k + 1}"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>'
            '<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="${(x.lebar * emu).round()}" cy="${(x.tinggi * emu).round()}"/></a:xfrm>'
            '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:oneCellAnchor>');
      }
      drawing[i + 1] = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" '
          'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">$anchors</xdr:wsDr>';
      drawingRels[i + 1] = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$rels</Relationships>';
    }

    final sheetXml = <String>[];
    for (final w in worksheets._l) {
      final sb = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">');
      if (w.fitToWidth) sb.write('<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>');
      final beku = (w._bekuBaris ?? 1) > 1 || (w._bekuKolom ?? 1) > 1;
      // Selalu ditulis: tanpa sheetViews, Excel memotong tinggi baris kustom menjadi setengahnya.
      {
        sb.write('<sheetViews><sheetView workbookViewId="0"${w.showGridlines ? '' : ' showGridLines="0"'}>');
        if (beku) {
          final xs = (w._bekuKolom ?? 1) - 1, ys = (w._bekuBaris ?? 1) - 1;
          final pane = xs > 0 && ys > 0 ? 'bottomRight' : (ys > 0 ? 'bottomLeft' : 'topRight');
          sb.write('<pane${xs > 0 ? ' xSplit="$xs"' : ''}${ys > 0 ? ' ySplit="$ys"' : ''} '
              'topLeftCell="${_ref(w._bekuBaris ?? 1, w._bekuKolom ?? 1)}" activePane="$pane" state="frozen"/>');
        }
        sb.write('</sheetView></sheetViews>');
      }
      if (w._lebar.isNotEmpty) {
        sb.write('<cols>');
        for (final e in (w._lebar.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) {
          sb.write('<col min="${e.key}" max="${e.key}" width="${w._lebarCetak(e.key)}" customWidth="1"/>');
        }
        sb.write('</cols>');
      }
      sb.write('<sheetData>');
      for (final r in ({...w._baris.keys, ...w._tinggi.keys}.toList()..sort())) {
        final ht = w._tinggi[r];
        sb.write('<row r="$r"${ht == null ? '' : ' ht="$ht" customHeight="1"'}>');
        final sel = w._baris[r] ?? const <int, _Sel>{};
        for (final c in (sel.keys.toList()..sort())) {
          final x = sel[c]!;
          final ref = '${kolom(c)}$r', s = idGaya(x.style);
          final v = x.nilai;
          if (v is double) {
            sb.write('<c r="$ref" s="$s"><v>$v</v></c>');
          } else if (v is _Rumus) {
            final teks = v.hasil is String;
            sb.write('<c r="$ref" s="$s"${teks ? ' t="str"' : ''}><f>${esc(v.rumus)}</f><v>${teks ? esc(v.hasil as String) : v.hasil}</v></c>');
          } else if (v is String) {
            sb.write('<c r="$ref" s="$s" t="inlineStr"><is><t xml:space="preserve">${esc(v)}</t></is></c>');
          } else {
            sb.write('<c r="$ref" s="$s"/>');
          }
        }
        sb.write('</row>');
      }
      sb.write('</sheetData>');
      if (w._filter != null) sb.write('<autoFilter ref="${w._filter}"/>');
      if (w._gabung.isNotEmpty) {
        sb.write('<mergeCells count="${w._gabung.length}">${w._gabung.map((g) => '<mergeCell ref="$g"/>').join()}</mergeCells>');
      }
      if (w.landscape || w.fitToWidth) {
        sb.write('<pageMargins left="0.5" right="0.5" top="0.6" bottom="0.6" header="0.3" footer="0.3"/>');
        sb.write('<pageSetup paperSize="9" orientation="${w.landscape ? 'landscape' : 'portrait'}"'
            '${w.fitToWidth ? ' fitToWidth="1" fitToHeight="0"' : ''}/>');
      }
      if (w.footer != null) sb.write('<headerFooter><oddFooter>${esc(w.footer!)}</oddFooter></headerFooter>');
      if (w._gambar.isNotEmpty || w._grafik.isNotEmpty) sb.write('<drawing r:id="rId1"/>');
      if (w._table != null) sb.write('<tableParts count="1"><tablePart r:id="rId2"/></tableParts>');
      sb.write('</worksheet>');
      sheetXml.add(sb.toString());
    }

    // styles.xml: font 0 biasa / 1 tebal; fill 0-1 wajib, 2+ warna latar; border 0 kosong / 1 tipis; numFmt 164+.
    final fills = <String>[], fmts = <String>[];
    final fonts = <String>[], borders = <String>[];
    String fontXml(CellStyle s) => '<font>${s.bold ? '<b/>' : ''}${s.italic ? '<i/>' : ''}<sz val="${s.fontSize}"/>'
        '${s.fontColor == null ? '' : '<color rgb="FF${s.fontColor!.replaceAll('#', '').toUpperCase()}"/>'}<name val="Calibri"/></font>';
    String borderXml(CellStyle s) {
      final warna = s.borderColor?.replaceAll('#', '').toUpperCase();
      final color = warna == null ? 'auto="1"' : 'rgb="FF$warna"';
      String garis(String sisi, LineStyle l) =>
          l == LineStyle.none ? '<$sisi/>' : '<$sisi style="${l.name}"><color $color/></$sisi>';
      final semua = s.borders.all.lineStyle;
      final atas = s.borderTop != LineStyle.none ? s.borderTop : semua;
      final bawah = s.borderBottom != LineStyle.none ? s.borderBottom : semua;
      return '<border>${garis('left', semua)}${garis('right', semua)}${garis('top', atas)}${garis('bottom', bawah)}<diagonal/></border>';
    }

    fonts.add(fontXml(CellStyle()));
    borders.add(borderXml(CellStyle()));
    final xfs = StringBuffer();
    for (final s in daftarGaya) {
      if (s == null) {
        xfs.write('<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>');
        continue;
      }
      var fill = 0;
      if (s.backColor != null) {
        final hex = s.backColor!.replaceAll('#', '').toUpperCase();
        if (!fills.contains(hex)) fills.add(hex);
        fill = 2 + fills.indexOf(hex);
      }
      var fmt = 0;
      if (s.numberFormat != null) {
        if (!fmts.contains(s.numberFormat)) fmts.add(s.numberFormat!);
        fmt = 164 + fmts.indexOf(s.numberFormat!);
      }
      final fx = fontXml(s), bx = borderXml(s);
      if (!fonts.contains(fx)) fonts.add(fx);
      if (!borders.contains(bx)) borders.add(bx);
      final h = s.hAlign == null ? (s.indent > 0 ? ' horizontal="left"' : '') : ' horizontal="${s.hAlign!.name}"';
      final v = s.vAlign == null ? '' : ' vertical="center"';
      final ind = s.indent > 0 ? ' indent="${s.indent}"' : '';
      final wr = s.wrap ? ' wrapText="1"' : '';
      xfs.write('<xf numFmtId="$fmt" fontId="${fonts.indexOf(fx)}" fillId="$fill" borderId="${borders.indexOf(bx)}" xfId="0"'
          ' applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment$h$v$ind$wr/></xf>');
    }
    final numFmts = fmts.isEmpty
        ? ''
        : '<numFmts count="${fmts.length}">${[for (var i = 0; i < fmts.length; i++) '<numFmt numFmtId="${164 + i}" formatCode="${esc(fmts[i])}"/>'].join()}</numFmts>';
    final styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">$numFmts'
        '<fonts count="${fonts.length}">${fonts.join()}</fonts>'
        '<fills count="${2 + fills.length}"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
        '${fills.map((h) => '<fill><patternFill patternType="solid"><fgColor rgb="FF$h"/><bgColor indexed="64"/></patternFill></fill>').join()}</fills>'
        '<borders count="${borders.length}">${borders.join()}</borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="${daftarGaya.length}">$xfs</cellXfs>'
        '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>';

    final n = worksheets._l.length;
    // Nama sheet Excel: maks 31 karakter, tanpa : \ / ? * [ ]
    String namaSheet(String s) {
      final b = s.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ');
      return b.length > 31 ? b.substring(0, 31) : b;
    }

    final ulang = [
      for (var i = 0; i < n; i++)
        if (worksheets._l[i].ulangBaris != null)
          '<definedName name="_xlnm.Print_Titles" localSheetId="$i">'
              "'${esc(namaSheet(worksheets._l[i].name).replaceAll("'", "''"))}'!\$1:\$${worksheets._l[i].ulangBaris}</definedName>",
    ];
    final judulCetak = ulang.isEmpty ? '' : '<definedNames>${ulang.join()}</definedNames>';

    final tabel = {
      for (var i = 1; i <= n; i++) i: ?worksheets._l[i - 1]._table,
    };
    final files = <String, String>{
      '[Content_Types].xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '${media.isEmpty ? '' : '<Default Extension="png" ContentType="image/png"/>'}'
          '${drawing.keys.map((i) => '<Override PartName="/xl/drawings/drawing$i.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>').join()}'
          '${[for (var i = 1; i <= charts.length; i++) '<Override PartName="/xl/charts/chart$i.xml" ContentType="application/vnd.openxmlformats-officedocument.drawingml.chart+xml"/>'].join()}'
          '${tabel.keys.map((i) => '<Override PartName="/xl/tables/table$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.table+xml"/>').join()}'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          '${[for (var i = 1; i <= n; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
          '</Types>',
      '_rels/.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>',
      'xl/workbook.xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
          '${[for (var i = 0; i < n; i++) '<sheet name="${esc(namaSheet(worksheets._l[i].name))}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
          '</sheets>$judulCetak<calcPr calcId="191029" fullCalcOnLoad="1"/></workbook>',
      'xl/_rels/workbook.xml.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '${[for (var i = 1; i <= n; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
          '<Relationship Id="rId${n + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
          '</Relationships>',
      'xl/styles.xml': styles,
      for (var i = 0; i < n; i++) 'xl/worksheets/sheet${i + 1}.xml': sheetXml[i],
      for (var i = 0; i < charts.length; i++) 'xl/charts/chart${i + 1}.xml': charts[i],
      for (final i in drawing.keys) ...{
        'xl/drawings/drawing$i.xml': drawing[i]!,
        'xl/drawings/_rels/drawing$i.xml.rels': drawingRels[i]!,
      },
      for (final e in tabel.entries)
        'xl/tables/table${e.key}.xml': '<table xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
            ' id="${e.key}" name="${esc(e.value.name)}" displayName="${esc(e.value.name)}" ref="${e.value.ref}" totalsRowShown="0">'
            '<autoFilter ref="${e.value.ref}"/><tableColumns count="${e.value.headers.length}">'
            '${[for (var j = 0; j < e.value.headers.length; j++) '<tableColumn id="${j + 1}" name="${esc(e.value.headers[j])}"/>'].join()}'
            '</tableColumns></table>',
      for (final i in {...drawing.keys, ...tabel.keys})
        'xl/worksheets/_rels/sheet$i.xml.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '${drawing.containsKey(i) ? '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing$i.xml"/>' : ''}'
            '${tabel.containsKey(i) ? '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/table" Target="../tables/table$i.xml"/>' : ''}'
            '</Relationships>',
    };
    final arsip = Archive();
    for (final e in files.entries) {
      final b = utf8.encode(e.value);
      arsip.addFile(ArchiveFile(e.key, b.length, b));
    }
    for (var i = 0; i < media.length; i++) {
      arsip.addFile(ArchiveFile('xl/media/image${i + 1}.png', media[i].length, media[i]));
    }
    return ZipEncoder().encode(arsip);
  }
}

String? Function(String) _pembacaArsip(Archive arsip) => (nama) {
      final f = arsip.findFile(nama);
      return f == null ? null : utf8.decode(f.content as List<int>);
    };

List<String> _sharedStrings(String? Function(String) isi) => [
      for (final si in XmlDocument.parse(isi('xl/sharedStrings.xml') ?? '<sst/>').findAllElements('si')) si.findAllElements('t').map((t) => t.innerText).join(),
    ];

/// Baca sheet pertama .xlsx menjadi baris teks (shared string, inline string, angka). Untuk impor mutasi bank.
List<List<String>> bacaBarisXlsx(List<int> bytes) {
  final arsip = ZipDecoder().decodeBytes(bytes);
  final isi = _pembacaArsip(arsip);
  final namaSheet = arsip.files.map((f) => f.name).where((n) => n.startsWith('xl/worksheets/sheet') && n.endsWith('.xml')).toList()..sort();
  if (namaSheet.isEmpty) return const [];
  return _barisSheet(isi(namaSheet.first)!, _sharedStrings(isi));
}

/// Semua sheet .xlsx per nama sheet (nama persis seperti di Excel). Sel rumus memakai hasil terakhir yang
/// tersimpan; tanggal tetap berupa nomor seri Excel.
Map<String, List<List<String>>> bacaSemuaSheetXlsx(List<int> bytes) {
  final arsip = ZipDecoder().decodeBytes(bytes);
  final isi = _pembacaArsip(arsip);
  final shared = _sharedStrings(isi);
  String? atribut(XmlElement e, String lokal) => e.attributes.where((a) => a.name.local == lokal).firstOrNull?.value;
  final target = <String, String>{
    for (final r in XmlDocument.parse(isi('xl/_rels/workbook.xml.rels') ?? '<r/>').findAllElements('Relationship'))
      atribut(r, 'Id') ?? '': atribut(r, 'Target') ?? '',
  };
  final hasil = <String, List<List<String>>>{};
  for (final s in XmlDocument.parse(isi('xl/workbook.xml') ?? '<w/>').findAllElements('sheet')) {
    final t = target[atribut(s, 'id')] ?? '';
    final xml = isi(t.startsWith('/') ? t.substring(1) : 'xl/$t');
    if (xml != null) hasil[atribut(s, 'name') ?? ''] = _barisSheet(xml, shared);
  }
  return hasil;
}

List<List<String>> _barisSheet(String xml, List<String> shared) {
  final hasil = <List<String>>[];
  for (final row in XmlDocument.parse(xml).findAllElements('row')) {
    final sel = <int, String>{};
    for (final c in row.findElements('c')) {
      final ref = c.getAttribute('r') ?? '';
      var col = 0;
      for (final ch in ref.codeUnits.takeWhile((u) => u >= 65 && u <= 90)) {
        col = col * 26 + (ch - 64);
      }
      final t = c.getAttribute('t');
      final v = c.getElement('v')?.innerText ?? '';
      sel[col] = switch (t) {
        's' => shared.elementAtOrNull(int.tryParse(v) ?? -1) ?? '',
        'inlineStr' => c.findAllElements('t').map((x) => x.innerText).join(),
        _ => v,
      };
    }
    if (sel.isEmpty) continue;
    final maks = sel.keys.reduce((a, b) => a > b ? a : b);
    hasil.add([for (var i = 1; i <= maks; i++) sel[i] ?? '']);
  }
  return hasil;
}

/// Pie dengan label kategori + persen (seperti grafik PENGELUARAN di file Indopack). Cache diisi supaya tampil
/// sebelum Excel menghitung ulang; isi sebenarnya tetap dari rentang sel.
String _xmlPie(_Pie p, String Function(String) esc) {
  final n = p.kategori.length;
  final bergaya = p.palet.isNotEmpty;
  final segmen = [
    for (final (i, warna) in p.palet.indexed)
      '<c:dPt><c:idx val="$i"/><c:spPr><a:solidFill><a:srgbClr val="$warna"/></a:solidFill></c:spPr></c:dPt>',
  ].join();
  const legend = '<c:legend><c:legendPos val="r"/><c:overlay val="0"/></c:legend>';
  const titleStyle = '<a:rPr lang="id-ID" sz="1400" b="1"';
  final strCache = '<c:strCache><c:ptCount val="$n"/>${[for (var i = 0; i < n; i++) '<c:pt idx="$i"><c:v>${esc(p.kategori[i])}</c:v></c:pt>'].join()}</c:strCache>';
  final numCache = '<c:numCache><c:formatCode>General</c:formatCode><c:ptCount val="$n"/>'
      '${[for (var i = 0; i < n; i++) '<c:pt idx="$i"><c:v>${p.nilai[i]}</c:v></c:pt>'].join()}</c:numCache>';
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<c:chartSpace xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><c:chart>'
      '<c:title><c:tx><c:rich><a:bodyPr/><a:p><a:pPr><a:defRPr sz="1400" b="1"/></a:pPr><a:r>$titleStyle'
      '${bergaya ? '><a:solidFill><a:srgbClr val="111827"/></a:solidFill></a:rPr>' : '/>'}<a:t>${esc(p.judul)}</a:t></a:r></a:p></c:rich></c:tx>'
      '<c:overlay val="0"/></c:title><c:autoTitleDeleted val="0"/><c:plotArea><c:layout/><c:pieChart><c:varyColors val="1"/>'
      '<c:ser><c:idx val="0"/><c:order val="0"/>$segmen'
      '<c:dLbls><c:dLblPos val="outEnd"/><c:showLegendKey val="0"/><c:showVal val="0"/><c:showCatName val="${bergaya ? 0 : 1}"/><c:showSerName val="0"/><c:showPercent val="1"/>'
      '<c:showBubbleSize val="0"/><c:showLeaderLines val="1"/></c:dLbls>'
      '<c:cat><c:strRef><c:f>${esc(p.refKategori)}</c:f>$strCache</c:strRef></c:cat>'
      '<c:val><c:numRef><c:f>${esc(p.refNilai)}</c:f>$numCache</c:numRef></c:val></c:ser>'
      '<c:firstSliceAng val="0"/></c:pieChart></c:plotArea>'
      '${bergaya ? legend : ''}<c:plotVisOnly val="1"/><c:dispBlanksAs val="gap"/></c:chart></c:chartSpace>';
}

String _kolomHuruf(int c) {
  var s = '';
  for (var n = c; n > 0; n = (n - 1) ~/ 26) {
    s = String.fromCharCode(65 + (n - 1) % 26) + s;
  }
  return s;
}

String _ref(int r, int c) => '${_kolomHuruf(c)}$r';
