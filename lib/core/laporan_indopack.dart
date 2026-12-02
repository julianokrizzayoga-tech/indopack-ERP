// Laporan Excel format buku kerja Indopack: perhitungan stok dan helper bersama. Penulisan sheet ada di
// laporan_indopack_stok.dart dan laporan_indopack_pembukuan.dart, mengikuti susunan file Indopack.
import 'dart:math' as math;
import 'dart:typed_data';

import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'helpers.dart' show KATEGORI_BAHAN, KATEGORI_PEMAKAIAN_OWNER;
import 'indopack_repository.dart';
import 'xlsx.dart' as xls;

part 'laporan_indopack_pembukuan.dart';
part 'laporan_indopack_stok.dart';

const _putih = 'FFFFFF';
const _kuning = 'FEF9C3';
const _biruInput = '1D4ED8';
const _abuMuda = 'F3F4F6';
const _teksGelap = '111827';
const _fmtQty = '#,##0';
const _fmtRp = '_("Rp"* #,##0_);_("Rp"* (#,##0);_("Rp"* "-"_);_(@_)';
const _fmtTgl = 'dd/mm/yy';
const _fmtTglPanjang = 'dd/mm/yyyy';

/// Periode tutup buku Indopack: tanggal 5 sampai tanggal 4 bulan berikutnya, supaya tidak ada hari yang terlewat.
(String, String) periodeIndopack([DateTime? sekarang]) {
  final n = sekarang ?? DateTime.now();
  final awal = n.day >= 5 ? DateTime(n.year, n.month, 5) : DateTime(n.year, n.month - 1, 5);
  return (_iso(awal), _iso(DateTime(awal.year, awal.month + 1, 4)));
}

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String kategoriStokIndopack(ProductEntity p) {
  final teks = '${p.kategori} ${p.material} ${p.namaBarang}'.toUpperCase();
  if (p.kategori.toUpperCase() == 'TUTUP' || teks.contains('LID') || teks.contains('CAP ')) return 'LID';
  if (teks.contains('PAPER')) return 'CUP PAPER';
  if (teks.contains('INJECT') || teks.contains('PPI')) return 'CUP PP Inject';
  if (teks.contains('PET')) return 'CUP PET';
  return 'CUP PP';
}

const _urutanKategori = ['CUP PP', 'CUP PET', 'CUP PP Inject', 'CUP PAPER', 'LID'];

/// Status barang sama dengan rumus file Indopack.
String statusStok(int sisa, int minimum) => sisa <= 0 ? 'HABIS' : (sisa < minimum ? 'RESTOCK' : 'AMAN');

/// Status piutang sama dengan rumus file Indopack.
String statusPiutang(double tagihan, double bayar) =>
    bayar >= tagihan ? 'LUNAS' : (bayar > 0 ? 'DP ${(bayar / tagihan * 100).round()}%' : 'BELUM LUNAS');

class BarisStokIndopack {
  BarisStokIndopack(this.produk, this.awal, this.masuk, this.keluar);
  final ProductEntity produk;
  final int awal;
  final Map<String, int> masuk, keluar;

  int get totalMasuk => masuk.values.fold(0, (a, b) => a + b);
  int get totalKeluar => keluar.values.fold(0, (a, b) => a + b);
  int get sisa => awal + totalMasuk - totalKeluar;
}

/// Perubahan stok satu mutasi: positif masuk, negatif keluar. Opname memakai selisih yang tercatat di referensi.
int perubahanStok(StockMovementEntity m) {
  switch (m.tipe) {
    case 'MASUK':
    case 'RETUR_MASUK':
    case 'SABLON_PAKAI':
      return m.qty;
    case 'OPNAME':
      final s = RegExp(r'Selisih: (-?\d+)').firstMatch(m.referensi);
      return s == null ? 0 : int.parse(s.group(1)!);
    default:
      return -m.qty;
  }
}

/// Satu baris per barang (tanpa bahan produksi). Stok awal dihitung mundur dari stok sekarang.
List<BarisStokIndopack> ringkasStokIndopack(IndopackRepository repo, String dari, String sampai) {
  final mutasi = <String, List<StockMovementEntity>>{};
  for (final m in repo.getAllStockMovements()) {
    mutasi.putIfAbsent(m.kodeBarang, () => []).add(m);
  }
  final barang = repo.getAllProducts().where((p) => p.kategori != KATEGORI_BAHAN).toList()
    ..sort((a, b) {
      final k = _urutanKategori.indexOf(kategoriStokIndopack(a)).compareTo(_urutanKategori.indexOf(kategoriStokIndopack(b)));
      return k != 0 ? k : a.namaBarang.compareTo(b.namaBarang);
    });
  final jadi = _keluarSaatProduksiSelesai(repo);
  return [
    for (final p in barang)
      () {
        // Peristiwa stok versi laporan: mutasi gudang, tetapi barang sablon keluar saat produksinya selesai.
        final peristiwa = <(String, int)>[];
        var sekarang = p.stockQty;
        for (final m in mutasi[p.kodeBarang] ?? const <StockMovementEntity>[]) {
          if (m.tipe == 'KELUAR' && m.referensi.startsWith('Invoice ') && jadi.pesanan.contains((m.invoiceId, m.kodeBarang))) {
            sekarang += m.qty; // Sudah dihitung pada tanggal selesai produksi, jangan dua kali.
            continue;
          }
          peristiwa.add((normalTanggal(m.tanggal), perubahanStok(m)));
        }
        for (final (tanggal, qty) in jadi.perBarang[p.kodeBarang] ?? const <(String, int)>[]) {
          sekarang -= qty;
          peristiwa.add((tanggal, -qty));
        }
        var awal = sekarang;
        final masuk = <String, int>{}, keluar = <String, int>{};
        for (final (t, d) in peristiwa) {
          if (t.compareTo(dari) < 0 || d == 0) continue;
          awal -= d;
          if (t.compareTo(sampai) > 0) continue;
          final hari = t.substring(0, math.min(10, t.length));
          if (d > 0) {
            masuk[hari] = (masuk[hari] ?? 0) + d;
          } else {
            keluar[hari] = (keluar[hari] ?? 0) - d;
          }
        }
        return BarisStokIndopack(p, awal, masuk, keluar);
      }(),
  ];
}

/// Di file Indopack, barang pesanan tercatat keluar pada hari produksinya selesai, bukan hari dikirim.
/// Stok di app tetap berkurang saat dikirim (FIFO dan HPP ikut pengiriman); ini hanya cara laporan mencatatnya.
({Set<(String?, String)> pesanan, Map<String, List<(String, int)>> perBarang}) _keluarSaatProduksiSelesai(IndopackRepository repo) {
  final s = repo.db.store;
  final pesanan = <(String?, String)>{};
  final perBarang = <String, List<(String, int)>>{};
  final sudah = <String>{};
  for (final r in repo.db.taskInvoiceRefs) {
    final t = s.productionTasks[r.taskId], inv = s.invoices[r.invoiceId];
    final waktu = t?.selesaiTimestamp;
    if (t == null || inv == null || waktu == null || t.status.toLowerCase() != 'selesai' || inv.statusPesanan.toLowerCase() == 'batal') continue;
    pesanan.add((r.invoiceId, t.kodeBarang));
    if (sudah.add(t.id)) perBarang.putIfAbsent(t.kodeBarang, () => []).add((_iso(DateTime.fromMillisecondsSinceEpoch(waktu)), t.qtyTarget));
  }
  return (pesanan: pesanan, perBarang: perBarang);
}

String _kol(int c) {
  var s = '';
  for (var n = c; n > 0; n = (n - 1) ~/ 26) {
    s = String.fromCharCode(65 + (n - 1) % 26) + s;
  }
  return s;
}

void _sel(xls.Worksheet ws, int r, int c, Object? v,
    {bool tebal = false, String? latar, String? warna, String? fmt, xls.HAlignType? rata, bool garis = true, double? ukuran, bool lipat = false}) {
  final range = ws.getRangeByIndex(r, c);
  if (v is num) {
    range.setNumber(v.toDouble());
  } else if (v is (String, Object)) {
    range.setFormula(v.$1, v.$2);
  } else if (v != null) {
    range.setText('$v');
  }
  final isTeksKiri = v is String && (rata == null || rata == xls.HAlignType.left) && c > 1;
  final s = range.cellStyle
    ..bold = tebal
    ..backColor = latar
    ..fontColor = warna ?? _teksGelap
    ..numberFormat = fmt
    ..hAlign = rata ?? (v is String ? xls.HAlignType.left : null)
    ..vAlign = xls.VAlignType.center
    ..indent = isTeksKiri ? 1 : 0
    ..wrap = lipat;
  if (ukuran != null) s.fontSize = ukuran;
  s.borders.all.lineStyle = garis ? xls.LineStyle.thin : xls.LineStyle.none;
  final pita = garis && latar == _abuMuda && tebal;
  s.borderTop = pita ? xls.LineStyle.thin : xls.LineStyle.none;
  s.borderBottom = pita ? xls.LineStyle.medium : xls.LineStyle.none;
}

const _merahDashboard = '8E0E24';
const _merahTabelIndopack = '980000';
const _rupiahDashboard = '_("Rp"* #,##0_);_("Rp"* (#,##0);_("Rp"* "-"_);_(@_)';

/// Garis tipis otomatis Excel untuk tabel ringkasan, satu garis per sisi.
void _gayaSelDashboard(xls.Worksheet ws, int r, int c, {bool teks = false}) {
  final gaya = ws.getRangeByIndex(r, c).cellStyle;
  gaya
    ..vAlign = xls.VAlignType.center
    ..indent = teks ? 1 : 0
    ..borderTop = xls.LineStyle.none
    ..borderBottom = xls.LineStyle.none;
  gaya.borders.all.lineStyle = xls.LineStyle.thin;
}

void _kepala(xls.Worksheet ws, int r, int c, String v,
    {String latar = _merahTabelIndopack, String warna = _putih}) {
  _sel(ws, r, c, v, tebal: true, latar: latar, warna: warna, ukuran: 10.5, rata: xls.HAlignType.center, lipat: true);
  ws.setMinimumRowHeight(r, 28);
}

void _kepalaGabung(xls.Worksheet ws, int r1, int c1, int r2, int c2, String v) {
  for (var r = r1; r <= r2; r++) {
    for (var c = c1; c <= c2; c++) {
      _kepala(ws, r, c, r == r1 && c == c1 ? v : '');
    }
  }
  ws.merge(r1, c1, r2, c2);
}

/// Dashboard memakai dua baris kop tanpa menggeser tabel.
void _kopDashboard(xls.Worksheet ws, int akhir, String judul, List<int>? logo) =>
    ws.applyIndoPackBanner(baris: 2, jumlahBaris: 2, kiri: 2, kanan: akhir, judul: judul, logo: logo);

/// Pita judul laporan: latar Deep Crimson dan teks putih.
void _band(xls.Worksheet ws, int r1, int c1, int r2, int c2, String? v) {
  for (var r = r1; r <= r2; r++) {
    ws.setMinimumRowHeight(r, r1 == r2 ? 48 : 26);
    for (var c = c1; c <= c2; c++) {
      _sel(ws, r, c, r == r1 && c == c1 ? v : null,
          tebal: true, latar: _merahDashboard, warna: _putih, ukuran: 14,
          rata: xls.HAlignType.left, lipat: true, garis: false);
      final s = ws.getRangeByIndex(r, c).cellStyle;
      s.vAlign = xls.VAlignType.center;
      s.indent = 1;
      if (r == r2) {
        s.borderBottom = xls.LineStyle.medium;
      }
    }
  }
  ws.merge(r1, c1, r2, c2);
}

/// Garis tipis di sel [c1]..[c2] baris [r] tanpa mengubah isi/warna: baris total dan tabel NOTE jadi tertutup.
void _garisBaris(xls.Worksheet ws, int r, int c1, int c2, {bool total = false}) {
  if (total) ws.setMinimumRowHeight(r, 26);
  for (var c = c1; c <= c2; c++) {
    final s = ws.getRangeByIndex(r, c).cellStyle;
    s.borders.all.lineStyle = total ? xls.LineStyle.none : xls.LineStyle.thin;
    if (total) {
      s.backColor ??= _abuMuda;
      s.fontColor = _teksGelap;
      s.bold = true;
      s.borderTop = xls.LineStyle.thin;
      s.borderBottom = xls.LineStyle.medium;
      s.borderColor = _teksGelap;
    }
  }
}

double _tanggalExcel(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? 0 : DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(1899, 12, 30)).inDays.toDouble();
}

Object? _tgl(String? s) {
  if ((s ?? '').trim().isEmpty) return null;
  final n = _tanggalExcel(normalTanggal(s!));
  return n == 0 ? s : n;
}

xls.Worksheet _sheet(xls.Workbook wb, String nama) {
  final pertama = wb.worksheets[0];
  final ws = pertama.name == 'Sheet1' ? (pertama..name = nama) : (wb.worksheets.add()..name = nama);
  ws
    ..showGridlines = true
    ..fitToWidth = true;
  return ws;
}

const _namaBulan = ['JANUARI', 'FEBRUARI', 'MARET', 'APRIL', 'MEI', 'JUNI', 'JULI', 'AGUSTUS', 'SEPTEMBER', 'OKTOBER', 'NOVEMBER', 'DESEMBER'];

String _bulan(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : _namaBulan[d.month - 1];
}

String _bulanSebelum(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : _namaBulan[(d.month + 10) % 12];
}
