// Penulis .xlsx kecil (pengganti syncfusion_flutter_xlsio yang berlisensi komersial). Hanya bagian API yang dipakai
// excel_service.dart: teks, angka, tebal, warna latar, rata, garis tipis, format angka, lebar kolom otomatis.
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

enum HAlignType { left, center, right }

enum VAlignType { center }

enum LineStyle { none, thin }

class _Garis {
  LineStyle lineStyle = LineStyle.none;
}

class _Borders {
  final all = _Garis();
}

class CellStyle {
  bool bold = false;
  String? backColor;
  HAlignType? hAlign;
  VAlignType? vAlign;
  String? numberFormat;
  final borders = _Borders();

  String get _kunci => '$bold|$backColor|$hAlign|$vAlign|$numberFormat|${borders.all.lineStyle}';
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

class Worksheet {
  Worksheet(this.name);
  String name;
  final Map<int, Map<int, _Sel>> _baris = {};
  final Map<int, double> _lebar = {};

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

    final sheetXml = <String>[];
    for (final w in worksheets._l) {
      final sb = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">');
      if (w._lebar.isNotEmpty) {
        sb.write('<cols>');
        for (final e in (w._lebar.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))) {
          sb.write('<col min="${e.key}" max="${e.key}" width="${e.value}" customWidth="1"/>');
        }
        sb.write('</cols>');
      }
      sb.write('<sheetData>');
      for (final r in (w._baris.keys.toList()..sort())) {
        sb.write('<row r="$r">');
        final sel = w._baris[r]!;
        for (final c in (sel.keys.toList()..sort())) {
          final x = sel[c]!;
          final ref = '${kolom(c)}$r', s = idGaya(x.style);
          final v = x.nilai;
          if (v is double) {
            sb.write('<c r="$ref" s="$s"><v>$v</v></c>');
          } else if (v is String) {
            sb.write('<c r="$ref" s="$s" t="inlineStr"><is><t xml:space="preserve">${esc(v)}</t></is></c>');
          } else {
            sb.write('<c r="$ref" s="$s"/>');
          }
        }
        sb.write('</row>');
      }
      sb.write('</sheetData></worksheet>');
      sheetXml.add(sb.toString());
    }

    // styles.xml: font 0 biasa / 1 tebal; fill 0-1 wajib, 2+ warna latar; border 0 kosong / 1 tipis; numFmt 164+.
    final fills = <String>[], fmts = <String>[];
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
      final border = s.borders.all.lineStyle == LineStyle.thin ? 1 : 0;
      final h = s.hAlign == null ? '' : ' horizontal="${s.hAlign!.name}"';
      final v = s.vAlign == null ? '' : ' vertical="center"';
      xfs.write('<xf numFmtId="$fmt" fontId="${s.bold ? 1 : 0}" fillId="$fill" borderId="$border" xfId="0"'
          ' applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment$h$v/></xf>');
    }
    const tipis = '<left style="thin"/><right style="thin"/><top style="thin"/><bottom style="thin"/><diagonal/>';
    final numFmts = fmts.isEmpty
        ? ''
        : '<numFmts count="${fmts.length}">${[for (var i = 0; i < fmts.length; i++) '<numFmt numFmtId="${164 + i}" formatCode="${esc(fmts[i])}"/>'].join()}</numFmts>';
    final styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">$numFmts'
        '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="${2 + fills.length}"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
        '${fills.map((h) => '<fill><patternFill patternType="solid"><fgColor rgb="FF$h"/><bgColor indexed="64"/></patternFill></fill>').join()}</fills>'
        '<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border><border>$tipis</border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="${daftarGaya.length}">$xfs</cellXfs>'
        '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>';

    final n = worksheets._l.length;
    // Nama sheet Excel: maks 31 karakter, tanpa : \ / ? * [ ]
    String namaSheet(String s) {
      final b = s.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ');
      return b.length > 31 ? b.substring(0, 31) : b;
    }

    final files = <String, String>{
      '[Content_Types].xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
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
          '</sheets></workbook>',
      'xl/_rels/workbook.xml.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '${[for (var i = 1; i <= n; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
          '<Relationship Id="rId${n + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
          '</Relationships>',
      'xl/styles.xml': styles,
      for (var i = 0; i < n; i++) 'xl/worksheets/sheet${i + 1}.xml': sheetXml[i],
    };
    final arsip = Archive();
    for (final e in files.entries) {
      final b = utf8.encode(e.value);
      arsip.addFile(ArchiveFile(e.key, b.length, b));
    }
    return ZipEncoder().encode(arsip);
  }
}

/// Baca sheet pertama .xlsx menjadi baris teks (shared string, inline string, angka). Untuk impor mutasi bank.
List<List<String>> bacaBarisXlsx(List<int> bytes) {
  final arsip = ZipDecoder().decodeBytes(bytes);
  String? isi(String nama) {
    final f = arsip.findFile(nama);
    return f == null ? null : utf8.decode(f.content as List<int>);
  }

  final shared = <String>[
    for (final si in XmlDocument.parse(isi('xl/sharedStrings.xml') ?? '<sst/>').findAllElements('si')) si.findAllElements('t').map((t) => t.innerText).join(),
  ];
  final namaSheet = arsip.files.map((f) => f.name).where((n) => n.startsWith('xl/worksheets/sheet') && n.endsWith('.xml')).toList()..sort();
  if (namaSheet.isEmpty) return const [];
  final hasil = <List<String>>[];
  for (final row in XmlDocument.parse(isi(namaSheet.first)!).findAllElements('row')) {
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
