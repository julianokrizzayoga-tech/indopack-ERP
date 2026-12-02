import 'dart:typed_data';

import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'xlsx.dart' as xls;

int perubahanStokHarian(StockMovementEntity m) {
  switch (m.tipe.trim().toUpperCase()) {
    case 'MASUK':
    case 'STOK_AWAL':
    case 'PRODUKSI':
    case 'BATAL_INVOICE':
    case 'RETUR_MASUK':
    case 'SABLON_PAKAI':
    case 'SABLON_LEBIH':
      return m.qty;
    case 'OPNAME':
      final s = RegExp(r'Selisih: (-?\d+)').firstMatch(m.referensi);
      return s == null ? 0 : (int.tryParse(s.group(1)!) ?? 0);
    case 'KELUAR':
    case 'PRODUKSI_BATAL':
    case 'RETUR_KELUAR':
    case 'REJECT':
    case 'SCRAP':
      return -m.qty;
    default:
      return -m.qty;
  }
}

double hppFifoProduk(ProductEntity p) =>
    p.hargaBeli > 0 ? p.hargaBeli : (p.hargaJual * 0.68).roundToDouble();

String _isoKeDmy(String iso) {
  final parts = normalTanggal(iso).split('-');
  if (parts.length == 3) return '${parts[2]}-${parts[1]}-${parts[0]}';
  return iso;
}

void _tulisHeader(xls.Worksheet ws, String bannerJudul, List<String> kolom) {
  ws
    ..showGridlines = true
    ..fitToWidth = true
    ..landscape = true
    ..applyIndoPackBanner(
      baris: 1,
      jumlahBaris: 1,
      kiri: 1,
      kanan: kolom.length < 2 ? 2 : kolom.length,
      judul: bannerJudul,
    );
  ws.setRowHeight(2, 28);
  for (var i = 0; i < kolom.length; i++) {
    final c = ws.getRangeByIndex(2, i + 1)..setText(kolom[i]);
    c.cellStyle
      ..bold = true
      ..fontSize = 10
      ..backColor = 'F3F4F6'
      ..fontColor = '111827'
      ..hAlign = xls.HAlignType.center
      ..vAlign = xls.VAlignType.center
      ..borders.all.lineStyle = xls.LineStyle.thin
      ..borderColor = 'D1D5DB';
  }
  ws.freeze(3);
}

void _tulisSel(
  xls.Worksheet ws,
  int baris,
  int kol,
  Object? nilai, {
  xls.HAlignType rata = xls.HAlignType.left,
  String? fmt,
  bool tebal = false,
}) {
  final range = ws.getRangeByIndex(baris, kol);
  if (nilai is num) {
    range.setNumber(nilai.toDouble());
  } else {
    range.setText((nilai ?? '-').toString());
  }
  range.cellStyle
    ..bold = tebal
    ..fontSize = 10
    ..hAlign = rata
    ..vAlign = xls.VAlignType.center
    ..borders.all.lineStyle = xls.LineStyle.thin
    ..borderColor = 'E5E7EB'
    ..numberFormat = fmt;
}

/// Bangun Excel 2 sheet posisi stok & mutasi untuk tanggal [targetIsoDate] (YYYY-MM-DD).
/// Jika [includeCost] false (role Operator), kolom Harga Beli/HPP & Harga Jual disembunyikan.
Uint8List buatExcelStokPerHari(
  List<ProductEntity> produk,
  List<StockMovementEntity> mutasi,
  String targetIsoDate, {
  bool includeCost = true,
}) {
  final targetIso = normalTanggal(targetIsoDate);
  final dmy = _isoKeDmy(targetIso);
  final wb = xls.Workbook();

  final perKode = <String, List<StockMovementEntity>>{};
  final mutasiHari = <StockMovementEntity>[];
  for (final m in mutasi) {
    perKode.putIfAbsent(m.kodeBarang, () => []).add(m);
    if (normalTanggal(m.tanggal) == targetIso) {
      mutasiHari.add(m);
    }
  }
  mutasiHari.sort((a, b) => a.timestamp.compareTo(b.timestamp));

  // Sheet 1: Posisi Stok Per Tanggal
  final ws1 = wb.worksheets[0]..name = 'Stok Per $dmy';
  final cols1 = <String>[
    'No',
    'SKU',
    'Nama Barang',
    'Kategori',
    'Ukuran',
    'Saldo Awal (Pcs)',
    'Masuk (Pcs)',
    'Keluar (Pcs)',
    'Saldo Akhir (Pcs)',
    'Saldo Akhir (Dus)',
    if (includeCost) ...[
      'Harga Beli / HPP FIFO',
      'Total Nilai Stok (HPP)',
      'Harga Jual',
    ],
  ];
  _tulisHeader(ws1, 'POSISI STOK HARIAN PER $dmy · PT INDOPACK LESTARI', cols1);

  for (var i = 0; i < produk.length; i++) {
    final p = produk[i];
    final rowIdx = i + 3;
    ws1.setRowHeight(rowIdx, 22);
    final list = perKode[p.kodeBarang] ?? const <StockMovementEntity>[];
    var afterDelta = 0;
    var masukHari = 0;
    var keluarHari = 0;

    for (final m in list) {
      final tglM = normalTanggal(m.tanggal);
      final delta = perubahanStokHarian(m);
      if (tglM.compareTo(targetIso) > 0) {
        afterDelta += delta;
      } else if (tglM == targetIso) {
        if (delta > 0) {
          masukHari += delta;
        } else if (delta < 0) {
          keluarHari += -delta;
        }
      }
    }

    final current = p.stockQty < 0 ? 0 : p.stockQty;
    final rawAkhir = current - afterDelta;
    final saldoAkhir = rawAkhir < 0 ? 0 : rawAkhir;
    final rawAwal = saldoAkhir - masukHari + keluarHari;
    final saldoAwal = rawAwal < 0 ? 0 : rawAwal;
    final isiDus = p.uomDusToPcs > 0 ? p.uomDusToPcs : 1000;
    final dusAkhir = saldoAkhir ~/ isiDus;

    _tulisSel(ws1, rowIdx, 1, i + 1, rata: xls.HAlignType.center, fmt: '#,##0');
    _tulisSel(ws1, rowIdx, 2, p.kodeBarang);
    _tulisSel(ws1, rowIdx, 3, p.namaBarang);
    _tulisSel(ws1, rowIdx, 4, p.kategori);
    _tulisSel(ws1, rowIdx, 5, p.ukuran.isEmpty ? '-' : p.ukuran, rata: xls.HAlignType.center);
    _tulisSel(ws1, rowIdx, 6, saldoAwal, rata: xls.HAlignType.right, fmt: '#,##0');
    _tulisSel(ws1, rowIdx, 7, masukHari, rata: xls.HAlignType.right, fmt: '#,##0');
    _tulisSel(ws1, rowIdx, 8, keluarHari, rata: xls.HAlignType.right, fmt: '#,##0');
    _tulisSel(ws1, rowIdx, 9, saldoAkhir, rata: xls.HAlignType.right, fmt: '#,##0', tebal: true);
    _tulisSel(ws1, rowIdx, 10, dusAkhir, rata: xls.HAlignType.right, fmt: '#,##0');

    if (includeCost) {
      final hpp = hppFifoProduk(p);
      _tulisSel(ws1, rowIdx, 11, hpp, rata: xls.HAlignType.right, fmt: '"Rp "#,##0');
      _tulisSel(ws1, rowIdx, 12, saldoAkhir * hpp, rata: xls.HAlignType.right, fmt: '"Rp "#,##0', tebal: true);
      _tulisSel(ws1, rowIdx, 13, p.hargaJual, rata: xls.HAlignType.right, fmt: '"Rp "#,##0');
    }
  }
  if (produk.isNotEmpty) {
    ws1.autoFilter(2, 1, cols1.length);
  }
  for (var c = 1; c <= cols1.length; c++) {
    ws1.autoFitColumn(c);
  }

  // Sheet 2: Rincian Mutasi Hari Terpilih
  final ws2 = wb.worksheets.add()..name = 'Mutasi $dmy';
  const cols2 = ['Tanggal', 'SKU', 'Nama Barang', 'Tipe', 'Masuk (Pcs)', 'Keluar (Pcs)', 'Referensi / Catatan'];
  _tulisHeader(ws2, 'RINCIAN MUTASI STOK $dmy · PT INDOPACK LESTARI', cols2);
  final produkMap = {for (final p in produk) p.kodeBarang: p};

  if (mutasiHari.isEmpty) {
    ws2.setRowHeight(3, 22);
    _tulisSel(ws2, 3, 1, dmy);
    _tulisSel(ws2, 3, 2, '-');
    _tulisSel(ws2, 3, 3, 'Tidak ada mutasi stok pada tanggal $dmy');
  } else {
    for (var i = 0; i < mutasiHari.length; i++) {
      final m = mutasiHari[i];
      final rowIdx = i + 3;
      ws2.setRowHeight(rowIdx, 22);
      final delta = perubahanStokHarian(m);
      final namaBrg = produkMap[m.kodeBarang]?.namaBarang ?? m.kodeBarang;
      final ket = [m.referensi, if ((m.catatan ?? '').trim().isNotEmpty) m.catatan!.trim()]
          .where((s) => s.trim().isNotEmpty)
          .join(' · ');
      _tulisSel(ws2, rowIdx, 1, dmy, rata: xls.HAlignType.center);
      _tulisSel(ws2, rowIdx, 2, m.kodeBarang);
      _tulisSel(ws2, rowIdx, 3, namaBrg);
      _tulisSel(ws2, rowIdx, 4, m.tipe, rata: xls.HAlignType.center);
      _tulisSel(ws2, rowIdx, 5, delta > 0 ? delta : 0, rata: xls.HAlignType.right, fmt: '#,##0');
      _tulisSel(ws2, rowIdx, 6, delta < 0 ? -delta : 0, rata: xls.HAlignType.right, fmt: '#,##0');
      _tulisSel(ws2, rowIdx, 7, ket.isEmpty ? '-' : ket);
    }
    ws2.autoFilter(2, 1, cols2.length);
  }
  for (var c = 1; c <= cols2.length; c++) {
    ws2.autoFitColumn(c);
  }

  return Uint8List.fromList(wb.saveAsStream());
}
