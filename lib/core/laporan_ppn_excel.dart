import 'dart:typed_data';

import 'excel_service.dart';
import 'indopack_repository.dart';
import 'xlsx.dart';

/// Rekap internal per masa pajak, memakai angka yang sama dengan layar PPN.
Uint8List buatLaporanPpnExcel(
  IndopackRepository repo,
  String dari,
  String sampai, {
  List<int>? logo,
}) {
  final awal = DateTime.parse(dari);
  final akhir = DateTime.parse(sampai);
  if (akhir.isBefore(awal)) throw ArgumentError('Periode ekspor terbalik.');

  final wb = Workbook();
  final ws = wb.worksheets[0]
    ..name = 'REKAP PPN'
    ..showGridlines = true
    ..freeze(5)
    ..landscape = true
    ..fitToWidth = true
    ..ulangBaris = 4;
  const kepala = [
    'Masa pajak',
    'PPN keluaran',
    'PPN masukan',
    'Selisih PPN',
    'Posisi',
  ];
  const rupiah = '_("Rp"* #,##0_);_("Rp"* (#,##0);_("Rp"* "-"_);_(@_)';

  void judul(int baris, String teks) {
    ws.merge(baris, 1, baris, kepala.length);
    ws.getRangeByIndex(baris, 1).setText(teks);
  }

  ws.applyIndoPackBanner(
    baris: 1, jumlahBaris: 1, kiri: 1, kanan: kepala.length,
    judul: 'INDOPACK LESTARI | REKAP PPN BULANAN', logo: logo,
  );
  judul(2, 'Pemeriksaan internal Coretax • angka per bulan kalender penuh');
  for (var c = 1; c <= kepala.length; c++) {
    ExcelStyleHelper.styleSubBanner(ws.getRangeByIndex(2, c));
  }
  ws.setRowHeight(2, 24);
  judul(3, 'Periode pilihan: $dari s.d. $sampai');
  for (var c = 1; c <= kepala.length; c++) {
    ExcelStyleHelper.styleSubBanner(ws.getRangeByIndex(3, c));
  }
  ws.setRowHeight(3, 22);
  ws.setRowHeight(4, 28);
  for (var c = 0; c < kepala.length; c++) {
    final sel = ws.getRangeByIndex(4, c + 1)..setText(kepala[c]);
    ExcelStyleHelper.styleHeader(sel);
    sel.cellStyle.borderBottom = LineStyle.medium;
    ws.setColumnWidth(c + 1, 24);
  }

  var r = 5;
  var keluaran = 0.0, masukan = 0.0;
  for (
    var b = DateTime(awal.year, awal.month);
    !b.isAfter(akhir);
    b = DateTime(b.year, b.month + 1)
  ) {
    final masa = '${b.year}-${b.month.toString().padLeft(2, '0')}';
    final ppn = repo.rekapPpn(masa);
    if (ppn.keluaran == 0 && ppn.masukan == 0) continue;
    final selisih = ppn.keluaran - ppn.masukan;
    ws.getRangeByIndex(r, 1).setText(masa);
    ws.getRangeByIndex(r, 2).setNumber(ppn.keluaran);
    ws.getRangeByIndex(r, 3).setNumber(ppn.masukan);
    ws.getRangeByIndex(r, 4).setFormula('B$r-C$r', selisih);
    ws.getRangeByIndex(r, 5).setText(_posisiPpn(selisih));
    keluaran += ppn.keluaran;
    masukan += ppn.masukan;
    r++;
  }
  if (r == 5) {
    ws.getRangeByIndex(r, 1).setText('Belum ada transaksi PPN');
    r++;
  }
  for (var baris = 5; baris < r; baris++) {
    ws.setRowHeight(baris, 24);
    for (var c = 1; c <= kepala.length; c++) {
      final angka = c >= 2 && c <= 4;
      ExcelStyleHelper.styleData(
        ws.getRangeByIndex(baris, c),
        align: angka ? HAlignType.right : HAlignType.left,
        numberFormat: angka ? rupiah : null,
        zebra: baris.isEven,
      );
    }
  }
  ws.addTable('RekapPPN', 4, r - 1, kepala);

  ws.setRowHeight(r, 26);
  ws.getRangeByIndex(r, 1).setText('TOTAL PERIODE');
  ws.getRangeByIndex(r, 2).setFormula('SUM(B5:B${r - 1})', keluaran);
  ws.getRangeByIndex(r, 3).setFormula('SUM(C5:C${r - 1})', masukan);
  ws.getRangeByIndex(r, 4).setFormula('B$r-C$r', keluaran - masukan);
  for (var c = 1; c <= kepala.length; c++) {
    final sel = ws.getRangeByIndex(r, c);
    ExcelStyleHelper.styleHeader(sel);
    sel.cellStyle.borderTop = LineStyle.medium;
    sel.cellStyle.borderBottom = LineStyle.none;
    sel.cellStyle.borders.all.lineStyle = LineStyle.none;
    if (c >= 2 && c <= 4) {
      sel.cellStyle
        ..hAlign = HAlignType.right
        ..numberFormat = rupiah;
    } else if (c == 1) {
      sel.cellStyle
        ..hAlign = HAlignType.left
        ..indent = 1;
    }
  }

  final rSig = r + 2;
  ws.getRangeByIndex(rSig, 1).setText('Dibuat Oleh: Admin');
  ExcelStyleHelper.styleData(ws.getRangeByIndex(rSig, 1), bold: true);
  ws.getRangeByIndex(rSig, 4).setText('Disetujui Oleh: Owner PT IndoPack Lestari');
  ExcelStyleHelper.styleData(ws.getRangeByIndex(rSig, 4), bold: true);
  ws.setRowHeight(rSig, 24);
  return Uint8List.fromList(wb.saveAsStream());
}

String _posisiPpn(double selisih) {
  if (selisih > 0) return 'Kurang bayar';
  if (selisih < 0) return 'Lebih bayar';
  return 'Nihil';
}
