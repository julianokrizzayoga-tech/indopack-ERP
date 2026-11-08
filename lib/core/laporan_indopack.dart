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

const _merahTua = '980000';
const _putih = 'FFFFFF';
const _kuning = 'FFFF99';
const _biruInput = '0000FF';
const _biruTua = '1F3864';
const _abuMuda = 'D9D9D9';
const _fmtQty = '#,##0';
const _fmtRp = '"Rp"#,##0';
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
  final s = range.cellStyle
    ..bold = tebal
    ..backColor = latar
    ..fontColor = warna
    ..numberFormat = fmt
    ..hAlign = rata
    ..wrap = lipat;
  if (ukuran != null) s.fontSize = ukuran;
  s.borders.all.lineStyle = garis ? xls.LineStyle.thin : xls.LineStyle.none;
}

void _kepala(xls.Worksheet ws, int r, int c, String v) =>
    _sel(ws, r, c, v, tebal: true, latar: _merahTua, warna: _putih, rata: xls.HAlignType.center, lipat: true);

void _kepalaGabung(xls.Worksheet ws, int r1, int c1, int r2, int c2, String v) {
  for (var r = r1; r <= r2; r++) {
    for (var c = c1; c <= c2; c++) {
      _kepala(ws, r, c, r == r1 && c == c1 ? v : '');
    }
  }
  ws.merge(r1, c1, r2, c2);
}

/// Pita judul merah seperti baris judul di file Indopack.
void _band(xls.Worksheet ws, int r1, int c1, int r2, int c2, String? v) {
  for (var r = r1; r <= r2; r++) {
    for (var c = c1; c <= c2; c++) {
      _sel(ws, r, c, r == r1 && c == c1 ? v : null, tebal: true, latar: _merahTua, warna: _putih, ukuran: 13, rata: xls.HAlignType.center, lipat: true);
    }
  }
  ws.merge(r1, c1, r2, c2);
}

/// Logo Indopack selebar [lebar] piksel; tinggi mengikuti rasio asli PNG supaya tidak gepeng.
void _logo(xls.Worksheet ws, List<int>? png, int baris, int kolom, double lebar, {double geserX = 0, double geserY = 0}) {
  if (png == null || png.length < 24) return;
  int u32(int i) => (png[i] << 24) | (png[i + 1] << 16) | (png[i + 2] << 8) | png[i + 3];
  final w = u32(16), h = u32(20); // ukuran di header IHDR PNG
  if (w <= 0 || h <= 0) return;
  ws.addPicture(png, baris, kolom, lebar: lebar, tinggi: lebar * h / w, geserX: geserX, geserY: geserY);
}

/// Logo di tengah pita judul [baris]..[barisAkhir] (tinggi baris [tinggiBandPt] poin), di atas kolom A selebar [kolomPx] piksel.
/// Baris 1 dianggap tinggi standar (20 piksel), jadi logo dimulai dari A1 dan digeser turun ke tengah pita.
void _navbarLogo(xls.Worksheet ws, List<int>? png, {required int baris, required int barisAkhir, required double tinggiBandPt, double kolomPx = 286}) {
  if (png == null || png.length < 24) return;
  int u32(int i) => (png[i] << 24) | (png[i + 1] << 16) | (png[i + 2] << 8) | png[i + 3];
  final w = u32(16), h = u32(20);
  if (w <= 0 || h <= 0) return;
  final pita = (barisAkhir - baris + 1) * tinggiBandPt * 4 / 3; // poin ke piksel
  for (var r = baris; r <= barisAkhir; r++) {
    ws.setRowHeight(r, tinggiBandPt);
  }
  final tinggi = [pita * 0.8, kolomPx * h / w].reduce((a, b) => a < b ? a : b);
  final lebar = tinggi * w / h;
  final geserX = (kolomPx - lebar) / 2;
  final geserY = (baris - 1) * 20 + (pita - tinggi) / 2;
  ws.addPicture(png, 1, 1, lebar: lebar, tinggi: tinggi, geserX: geserX, geserY: geserY);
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
  if (pertama.name == 'Sheet1') return pertama..name = nama;
  return wb.worksheets.add()..name = nama;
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
