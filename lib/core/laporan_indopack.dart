// Laporan Excel format buku kerja Indopack: "STOCK CUP" (dashboard + stock harian) dan "PEMBUKUAN"
// (dashboard, cashflow, piutang, hutang, total belanja customer, rekap invoice, kode barang).
// Susunan kolom mengikuti file Indopack; datanya dari app, jadi tidak perlu diketik ulang.
import 'dart:math' as math;
import 'dart:typed_data';

import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'helpers.dart' show KATEGORI_BAHAN;
import 'indopack_repository.dart';
import 'xlsx.dart' as xls;

const _merahTua = '980000';
const _putih = 'FFFFFF';
const _kuningMuda = 'FFF2CC';
const _biruMuda = 'CFE2F3';
const _hijauMuda = 'D9EAD3';
const _merahMuda = 'F4CCCC';
const _fmtQty = '#,##0';
const _fmtRp = '"Rp"#,##0';
const _fmtTgl = 'dd/mm/yy';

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

const _urutanKategori = ['CUP PP', 'CUP PP Inject', 'CUP PET', 'CUP PAPER', 'LID'];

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

void _judul(xls.Worksheet ws, int r, int c, String v) => _sel(ws, r, c, v, tebal: true, ukuran: 16, garis: false);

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

String _bulanJudul(String iso) {
  const b = ['JANUARI', 'FEBRUARI', 'MARET', 'APRIL', 'MEI', 'JUNI', 'JULI', 'AGUSTUS', 'SEPTEMBER', 'OKTOBER', 'NOVEMBER', 'DESEMBER'];
  final d = DateTime.tryParse(iso);
  return d == null ? iso : '${b[d.month - 1]} ${d.year}';
}

/// Buku kerja STOCK CUP: sheet DASHBOARD STOK CUP dan STOCK HARIAN.
Uint8List buatStokIndopack(IndopackRepository repo, String dari, String sampai) {
  final wb = xls.Workbook();
  final hari = <String>[];
  final akhir = DateTime.parse(sampai);
  for (var d = DateTime.parse(dari); !d.isAfter(akhir); d = DateTime(d.year, d.month, d.day + 1)) {
    hari.add(_iso(d));
  }
  final baris = ringkasStokIndopack(repo, dari, sampai);
  final dash = _sheet(wb, 'DASHBOARD STOK CUP')..showGridlines = false;
  final ws = _sheet(wb, 'STOCK HARIAN');
  const namaHarian = "'STOCK HARIAN'";

  // STOCK HARIAN
  const awalData = 10;
  final kMasuk = 11, kTotalMasuk = kMasuk + hari.length, kKeluar = kTotalMasuk + 1;
  final kTotalKeluar = kKeluar + hari.length, kSisa = kTotalKeluar + 1, kStatus = kSisa + 1;
  _judul(ws, 6, 1, 'STOCK BARANG IPL ${_bulanJudul(dari)}');
  const kepalaTetap = ['No', 'Kategori', 'Kode', 'Item', 'Jumlah Dus', 'Isi per Dus (pcs)', 'MINIMUM STOCK', 'STOCK AWAL', 'Harga per pcs (Rp)', 'Nilai Stock (Rp)'];
  for (var i = 0; i < kepalaTetap.length; i++) {
    _kepala(ws, 7, i + 1, kepalaTetap[i]);
    ws.merge(7, i + 1, 9, i + 1);
  }
  void kelompok(int c1, int c2, String judul) {
    _kepala(ws, 7, c1, judul);
    ws.merge(7, c1, 7, c2);
    _kepala(ws, 8, c1, 'QTY (PCS)');
    ws.merge(8, c1, 8, c2);
    for (var i = 0; i < hari.length; i++) {
      _sel(ws, 9, c1 + i, _tanggalExcel(hari[i]), tebal: true, latar: _merahTua, warna: _putih, fmt: 'dd/mm', rata: xls.HAlignType.center);
    }
  }

  kelompok(kMasuk, kTotalMasuk - 1, 'MASUK');
  kelompok(kKeluar, kTotalKeluar - 1, 'KELUAR');
  for (final (c, t) in [(kTotalMasuk, 'TOTAL STOK MASUK'), (kTotalKeluar, 'TOTAL STOK KELUAR'), (kSisa, 'SISA STOCK'), (kStatus, 'STATUS BARANG')]) {
    _kepala(ws, 7, c, t);
    ws.merge(7, c, 9, c);
  }
  for (var i = 0; i < baris.length; i++) {
    final b = baris[i], p = b.produk, r = awalData + i;
    final isi = p.uomDusToPcs > 0 ? p.uomDusToPcs : 1;
    final harga = p.hargaBeli;
    _sel(ws, r, 1, i + 1, rata: xls.HAlignType.center);
    _sel(ws, r, 2, kategoriStokIndopack(p));
    _sel(ws, r, 3, p.merk.trim().isEmpty ? '-' : p.merk);
    _sel(ws, r, 4, p.namaBarang);
    _sel(ws, r, 5, ('H$r/F$r', b.awal / isi), fmt: '#,##0.##');
    _sel(ws, r, 6, isi, fmt: _fmtQty);
    _sel(ws, r, 7, p.reorderPoint, fmt: _fmtQty);
    _sel(ws, r, 8, b.awal, fmt: _fmtQty, latar: _biruMuda);
    _sel(ws, r, 9, harga > 0 ? harga : null, fmt: _fmtRp, latar: _kuningMuda);
    _sel(ws, r, 10, ('H$r*I$r', b.awal * harga), fmt: _fmtRp);
    for (var h = 0; h < hari.length; h++) {
      _sel(ws, r, kMasuk + h, b.masuk[hari[h]], fmt: _fmtQty);
      _sel(ws, r, kKeluar + h, b.keluar[hari[h]], fmt: _fmtQty);
    }
    _sel(ws, r, kTotalMasuk, ('SUM(${_kol(kMasuk)}$r:${_kol(kTotalMasuk - 1)}$r)', b.totalMasuk), fmt: _fmtQty, tebal: true);
    _sel(ws, r, kTotalKeluar, ('SUM(${_kol(kKeluar)}$r:${_kol(kTotalKeluar - 1)}$r)', b.totalKeluar), fmt: _fmtQty, tebal: true);
    final kS = _kol(kSisa);
    _sel(ws, r, kSisa, ('H$r+${_kol(kTotalMasuk)}$r-${_kol(kTotalKeluar)}$r', b.sisa), fmt: _fmtQty, tebal: true);
    final st = statusStok(b.sisa, p.reorderPoint);
    _sel(ws, r, kStatus, ('IF($kS$r<=0,"HABIS",IF($kS$r<G$r,"RESTOCK","AMAN"))', st),
        tebal: true, rata: xls.HAlignType.center, latar: switch (st) { 'HABIS' => _merahMuda, 'RESTOCK' => _kuningMuda, _ => _hijauMuda });
  }
  final rTotal = awalData + baris.length;
  final rAkhir = rTotal - 1;
  _sel(ws, rTotal, 4, 'TOTAL', tebal: true);
  String jml(int c) => baris.isEmpty ? '0' : 'SUM(${_kol(c)}$awalData:${_kol(c)}$rAkhir)';
  num total(num Function(BarisStokIndopack) f) => baris.fold<num>(0, (a, b) => a + f(b));
  _sel(ws, rTotal, 8, (jml(8), total((b) => b.awal)), tebal: true, fmt: _fmtQty);
  _sel(ws, rTotal, 10, (jml(10), total((b) => b.awal * b.produk.hargaBeli)), tebal: true, fmt: _fmtRp);
  _sel(ws, rTotal, kTotalMasuk, (jml(kTotalMasuk), total((b) => b.totalMasuk)), tebal: true, fmt: _fmtQty);
  _sel(ws, rTotal, kTotalKeluar, (jml(kTotalKeluar), total((b) => b.totalKeluar)), tebal: true, fmt: _fmtQty);
  _sel(ws, rTotal, kSisa, (jml(kSisa), total((b) => b.sisa)), tebal: true, fmt: _fmtQty);
  ws.freeze(awalData, 5);
  for (final (c, w) in [(1, 5.0), (2, 14.0), (3, 8.0), (4, 30.0), (5, 8.0), (6, 9.0), (7, 10.0), (8, 10.0), (9, 11.0), (10, 14.0)]) {
    ws.setColumnWidth(c, w);
  }
  for (var c = kMasuk; c < kStatus; c++) {
    ws.setColumnWidth(c, 7.5);
  }
  for (final c in [kTotalMasuk, kTotalKeluar, kSisa]) {
    ws.setColumnWidth(c, 10);
  }
  ws.setColumnWidth(kStatus, 11);

  // DASHBOARD STOK CUP
  _judul(dash, 2, 4, 'DASHBOARD STOCK CUP INDOPACK LESTARI');
  _sel(dash, 6, 2, 'STOCK BARANG IPL ${_bulanJudul(dari)}', tebal: true, garis: false);
  const kepalaDash = ['No', 'Kategori', 'Kode', 'Item', 'Jumlah Dus', 'Isi per Dus (pcs)', 'Total Stock AWAL', 'Harga per pcs (Rp)', 'Nilai Stock Awal (Rp)', 'SISA STOCK SEKARANG', 'Nilai Stock Terkini'];
  for (var i = 0; i < kepalaDash.length; i++) {
    _kepala(dash, 7, i + 2, kepalaDash[i]);
  }
  final kS = _kol(kSisa);
  for (var i = 0; i < baris.length; i++) {
    final b = baris[i], r = 8 + i, sumber = awalData + i, harga = b.produk.hargaBeli;
    final isi = b.produk.uomDusToPcs > 0 ? b.produk.uomDusToPcs : 1;
    _sel(dash, r, 2, i + 1, rata: xls.HAlignType.center);
    _sel(dash, r, 3, ('$namaHarian!B$sumber', kategoriStokIndopack(b.produk)));
    _sel(dash, r, 4, ('$namaHarian!C$sumber', b.produk.merk.trim().isEmpty ? '-' : b.produk.merk));
    _sel(dash, r, 5, ('$namaHarian!D$sumber', b.produk.namaBarang));
    _sel(dash, r, 6, ('$namaHarian!E$sumber', b.awal / isi), fmt: '#,##0.##');
    _sel(dash, r, 7, ('$namaHarian!F$sumber', isi), fmt: _fmtQty);
    _sel(dash, r, 8, ('$namaHarian!H$sumber', b.awal), fmt: _fmtQty);
    _sel(dash, r, 9, ('$namaHarian!I$sumber', harga), fmt: _fmtRp);
    _sel(dash, r, 10, ('H$r*I$r', b.awal * harga), fmt: _fmtRp);
    _sel(dash, r, 11, ('$namaHarian!$kS$sumber', b.sisa), fmt: _fmtQty);
    _sel(dash, r, 12, ('K$r*I$r', b.sisa * harga), fmt: _fmtRp);
  }
  final rd = 8 + baris.length;
  _sel(dash, rd, 5, 'TOTAL', tebal: true);
  String jd(String k) => baris.isEmpty ? '0' : 'SUM(${k}8:$k${rd - 1})';
  _sel(dash, rd, 8, (jd('H'), total((b) => b.awal)), tebal: true, fmt: _fmtQty);
  _sel(dash, rd, 10, (jd('J'), total((b) => b.awal * b.produk.hargaBeli)), tebal: true, fmt: _fmtRp);
  _sel(dash, rd, 11, (jd('K'), total((b) => b.sisa)), tebal: true, fmt: _fmtQty);
  _sel(dash, rd, 12, (jd('L'), total((b) => b.sisa * b.produk.hargaBeli)), tebal: true, fmt: _fmtRp);
  _sel(dash, rd + 2, 2, 'Status: HABIS (sisa 0), RESTOCK (di bawah minimum), AMAN. Periode $dari sampai $sampai, dari data app.', garis: false);
  for (final (c, w) in [(2, 5.0), (3, 14.0), (4, 8.0), (5, 30.0), (6, 8.0), (7, 9.0), (8, 11.0), (9, 11.0), (10, 15.0), (11, 11.0), (12, 15.0)]) {
    dash.setColumnWidth(c, w);
  }
  return Uint8List.fromList(wb.saveAsStream());
}

bool _sah(CashflowTransactionEntity t) => t.statusApproval != 'Menunggu Persetujuan' && t.statusApproval != 'Ditolak';

/// Saldo kas sebelum tanggal [dari]: jadi baris SALDO AWAL di sheet CASHFLOW.
double saldoKasSebelum(IndopackRepository repo, String dari) => repo.db.store.cashflowTransactions.values
    .where((t) => _sah(t) && normalTanggal(t.tanggal).compareTo(dari) < 0)
    .fold(0.0, (a, t) => a + (t.tipe == 'MASUK' ? t.nominal : -t.nominal));

String _namaPembeli(CustomerEntity? c, String cadangan) =>
    c == null ? cadangan : ((c.namaBisnis ?? '').isEmpty ? c.namaCustomer : '${c.namaBisnis} (${c.namaCustomer})');

/// Buku kerja PEMBUKUAN format Indopack.
Uint8List buatPembukuanIndopack(IndopackRepository repo, String dari, String sampai) {
  final wb = xls.Workbook();
  final s = repo.db.store;
  final dash = _sheet(wb, 'DASHBOARD')..showGridlines = false;

  // CASHFLOW
  final kas = _sheet(wb, 'CASHFLOW');
  _judul(kas, 3, 3, 'CASH FLOW INDOPACK LESTARI');
  const kepalaKas = ['KATEGORI', 'TANGGAL', 'KETERANGAN', 'DEBET', 'KREDIT', 'SALDO'];
  for (var i = 0; i < kepalaKas.length; i++) {
    _kepala(kas, 7, i + 1, kepalaKas[i]);
  }
  final transaksi = s.cashflowTransactions.values
      .where((t) => _sah(t) && normalTanggal(t.tanggal).compareTo(dari) >= 0 && normalTanggal(t.tanggal).compareTo(sampai) <= 0)
      .toList()
    ..sort((a, b) {
      final c = normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal));
      return c != 0 ? c : a.timestamp.compareTo(b.timestamp);
    });
  var saldo = saldoKasSebelum(repo, dari);
  _sel(kas, 8, 1, 'SALDO AWAL');
  _sel(kas, 8, 2, _tanggalExcel(dari), fmt: _fmtTgl);
  _sel(kas, 8, 3, 'SALDO AWAL TUTUP BUKU');
  _sel(kas, 8, 4, saldo, fmt: _fmtRp);
  _sel(kas, 8, 5, null, fmt: _fmtRp);
  _sel(kas, 8, 6, ('D8-E8', saldo), fmt: _fmtRp);
  for (var i = 0; i < transaksi.length; i++) {
    final t = transaksi[i], r = 9 + i, masuk = t.tipe == 'MASUK';
    saldo += masuk ? t.nominal : -t.nominal;
    _sel(kas, r, 1, t.kategori.toUpperCase());
    _sel(kas, r, 2, _tgl(t.tanggal), fmt: _fmtTgl);
    _sel(kas, r, 3, t.keterangan);
    _sel(kas, r, 4, masuk ? t.nominal : null, fmt: _fmtRp);
    _sel(kas, r, 5, masuk ? null : t.nominal, fmt: _fmtRp);
    _sel(kas, r, 6, ('F${r - 1}+D$r-E$r', saldo), fmt: _fmtRp);
  }
  final rSaldo = 8 + transaksi.length;
  kas.freeze(8, 1);
  for (final (c, w) in [(1, 22.0), (2, 11.0), (3, 46.0), (4, 15.0), (5, 15.0), (6, 16.0)]) {
    kas.setColumnWidth(c, w);
  }

  // PIUTANG
  final piu = _sheet(wb, 'PIUTANG');
  _judul(piu, 3, 3, 'PIUTANG CUSTOMER INDOPACK LESTARI');
  const kepalaPiu = ['Tanggal', 'Customer', 'No.Invoice', 'NO PO', 'Total Tagihan', 'Sudah Bayar', 'Sisa Piutang', 'Jatuh Tempo', 'Status', 'NAMA REKENING', 'WA', 'Pby - 1', 'Pby - 2', 'Pby - 3', 'Pby - 4', 'Pby - 5', 'PELUNASAN', 'BODY CUP', 'TUTUP CUP', 'NOTE'];
  for (var i = 0; i < kepalaPiu.length; i++) {
    _kepala(piu, 7, i + 1, kepalaPiu[i]);
  }
  final invoice = repo.getAllInvoices().where((i) => i.statusApproval == 'Disetujui' && i.statusPesanan != 'Batal' && normalTanggal(i.tanggal).compareTo(sampai) <= 0).toList()
    ..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));
  var totalPiutang = 0.0;
  for (var n = 0; n < invoice.length; n++) {
    final i = invoice[n], r = 8 + n, c = s.customers[i.customerId];
    final bayar = s.payments.values.where((p) => p.invoiceId == i.id).toList()..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));
    final sudah = math.max(0.0, i.totalAkhir - i.remainingAmount);
    final sisa = i.totalAkhir - sudah;
    totalPiutang += sisa;
    final barang = s.invoiceItems.values.where((x) => x.invoiceId == i.id).toList();
    final tutup = barang.where((x) => x.itemType == 'TUTUP').fold(0, (a, x) => a + x.qty) + barang.where((x) => x.itemType != 'TUTUP').fold(0, (a, x) => a + x.qtyTutup);
    final body = barang.where((x) => x.itemType != 'TUTUP').fold(0, (a, x) => a + x.qty);
    _sel(piu, r, 1, _tgl(i.tanggal), fmt: _fmtTgl);
    _sel(piu, r, 2, _namaPembeli(c, i.customerId));
    _sel(piu, r, 3, i.nomorInvoice);
    _sel(piu, r, 4, null);
    _sel(piu, r, 5, i.totalAkhir, fmt: _fmtRp);
    _sel(piu, r, 6, sudah, fmt: _fmtRp);
    _sel(piu, r, 7, ('E$r-F$r', sisa), fmt: _fmtRp);
    _sel(piu, r, 8, i.dueDate == null ? null : _tanggalExcel(_iso(DateTime.fromMillisecondsSinceEpoch(i.dueDate!))), fmt: _fmtTgl);
    _sel(piu, r, 9, ('IF(F$r>=E$r,"LUNAS",IF(F$r>0,"DP "&TEXT(F$r/E$r,"0%"),"BELUM LUNAS"))', statusPiutang(i.totalAkhir, sudah)));
    _sel(piu, r, 10, c?.namaCustomer);
    _sel(piu, r, 11, c?.phone);
    final lunas = sisa <= 0.5;
    final daftar = lunas && bayar.isNotEmpty ? bayar.sublist(0, bayar.length - 1) : bayar;
    for (var k = 0; k < 5; k++) {
      _sel(piu, r, 12 + k, k < daftar.length ? _tgl(daftar[k].tanggal) : null, fmt: _fmtTgl);
    }
    _sel(piu, r, 17, lunas && bayar.isNotEmpty ? _tgl(bayar.last.tanggal) : null, fmt: _fmtTgl);
    _sel(piu, r, 18, body, fmt: _fmtQty);
    _sel(piu, r, 19, tutup, fmt: _fmtQty);
    _sel(piu, r, 20, i.catatan);
  }
  final rPiu = 8 + invoice.length;
  _sel(piu, rPiu, 4, 'TOTAL', tebal: true);
  _sel(piu, rPiu, 7, (invoice.isEmpty ? '0' : 'SUM(G8:G${rPiu - 1})', totalPiutang), tebal: true, fmt: _fmtRp);
  piu.freeze(8, 4);
  for (final (c, w) in [(1, 10.0), (2, 30.0), (3, 22.0), (5, 14.0), (6, 14.0), (7, 14.0), (8, 10.0), (9, 13.0), (10, 20.0), (11, 15.0), (20, 24.0)]) {
    piu.setColumnWidth(c, w);
  }

  // HUTANG
  final hut = _sheet(wb, 'HUTANG');
  _judul(hut, 2, 2, 'HUTANG KE SUPLIER');
  const kepalaHut = ['Tanggal', 'Supplier', 'No.Invoice', 'Total Hutang', 'Tgl dibayar', 'Sudah Dibayar', 'Sisa Hutang', 'Jatuh Tempo', 'Status', 'Name Acc', 'Bank Acc'];
  for (var i = 0; i < kepalaHut.length; i++) {
    _kepala(hut, 6, i + 2, kepalaHut[i]);
  }
  final hutang = s.hutangPiutangs.values.where((h) => h.tipe == 'HUTANG' && normalTanggal(h.tanggal).compareTo(sampai) <= 0).toList()
    ..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));
  var totalHutang = 0.0;
  for (var n = 0; n < hutang.length; n++) {
    final h = hutang[n], r = 7 + n;
    final bayar = s.cashflowTransactions.values.where((t) => t.hutangPiutangId == h.id && _sah(t)).toList()
      ..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));
    final sudah = bayar.fold(0.0, (a, t) => a + t.nominal), sisa = h.nominal - sudah;
    totalHutang += sisa;
    final sup = s.suppliers[h.pihakId] ?? s.suppliers.values.where((x) => x.nama.toLowerCase() == h.pihak.toLowerCase()).firstOrNull;
    final rek = (sup?.rekening ?? '').trim();
    _sel(hut, r, 2, _tgl(h.tanggal), fmt: _fmtTgl);
    _sel(hut, r, 3, h.pihak);
    _sel(hut, r, 4, h.nomorFaktur ?? (h.statusFaktur == 'MENUNGGU' ? 'Menunggu faktur' : null));
    _sel(hut, r, 5, h.nominal, fmt: _fmtRp);
    _sel(hut, r, 6, bayar.isEmpty ? null : _tgl(bayar.last.tanggal), fmt: _fmtTgl);
    _sel(hut, r, 7, sudah, fmt: _fmtRp);
    _sel(hut, r, 8, ('E$r-G$r', sisa), fmt: _fmtRp);
    _sel(hut, r, 9, _tgl(h.jatuhTempo), fmt: _fmtTgl);
    _sel(hut, r, 10, sisa <= 0.5 ? 'Done' : (sudah > 0 ? 'Sebagian' : 'Belum'));
    _sel(hut, r, 11, sup?.pic);
    _sel(hut, r, 12, rek.isEmpty ? null : rek);
  }
  final rHut = 7 + hutang.length;
  _sel(hut, rHut, 4, 'TOTAL', tebal: true);
  _sel(hut, rHut, 8, (hutang.isEmpty ? '0' : 'SUM(H7:H${rHut - 1})', totalHutang), tebal: true, fmt: _fmtRp);
  for (final (c, w) in [(2, 10.0), (3, 30.0), (4, 24.0), (5, 14.0), (6, 10.0), (7, 14.0), (8, 14.0), (9, 11.0), (10, 10.0), (11, 24.0), (12, 24.0)]) {
    hut.setColumnWidth(c, w);
  }

  // TOTAL BELANJA CUSTOMER
  final bel = _sheet(wb, 'TOTAL BELANJA CUSTOMER');
  _judul(bel, 2, 2, 'TOTAL PEMBELIAN CUSTOMER');
  for (final (i, t) in const ['NO', 'CUSTOMER', 'Repeat Order', 'TOTAL BELANJA'].indexed) {
    _kepala(bel, 4, i + 1, t);
  }
  final belanja = <String, (int, double)>{};
  for (final i in invoice) {
    final n = _namaPembeli(s.customers[i.customerId], i.customerId);
    final a = belanja[n] ?? (0, 0.0);
    belanja[n] = (a.$1 + 1, a.$2 + i.totalAkhir);
  }
  final urutBelanja = belanja.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2));
  for (var i = 0; i < urutBelanja.length; i++) {
    _sel(bel, 5 + i, 1, i + 1);
    _sel(bel, 5 + i, 2, urutBelanja[i].key);
    _sel(bel, 5 + i, 3, urutBelanja[i].value.$1);
    _sel(bel, 5 + i, 4, urutBelanja[i].value.$2, fmt: _fmtRp);
  }
  bel
    ..setColumnWidth(1, 5)
    ..setColumnWidth(2, 34)
    ..setColumnWidth(3, 12)
    ..setColumnWidth(4, 16);

  // Rekap invoice periode, seperti sheet IPL-yy-mm
  final d = DateTime.parse(dari);
  final rekap = _sheet(wb, 'IPL-${(d.year % 100).toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}');
  const kepalaRekap = ['No', 'Tanggal', 'No. Invoice', 'Nama Toko / Pembeli', 'Kode Barang', 'Nama Barang', 'CUP', 'PAPER CUP', 'PAPER BOWL', 'TUTUP', 'Harga (Rp)', 'Total (Rp)'];
  for (var i = 0; i < kepalaRekap.length; i++) {
    _kepala(rekap, 1, i + 1, kepalaRekap[i]);
  }
  final periode = invoice.where((i) => normalTanggal(i.tanggal).compareTo(dari) >= 0).toList();
  var rRek = 3, no = 0;
  var totalRekap = 0.0;
  final jumlah = [0, 0, 0, 0];
  for (final i in periode) {
    final barang = s.invoiceItems.values.where((x) => x.invoiceId == i.id).toList()..sort((a, b) => a.no.compareTo(b.no));
    no++;
    for (final (k, x) in barang.indexed) {
      final teks = x.namaBarang.toUpperCase();
      final kolom = x.itemType == 'TUTUP' ? 3 : (teks.contains('BOWL') ? 2 : (teks.contains('PAPER') ? 1 : 0));
      if (k == 0) {
        _sel(rekap, rRek, 1, no);
        _sel(rekap, rRek, 2, _tgl(i.tanggal), fmt: _fmtTgl);
        _sel(rekap, rRek, 3, i.nomorInvoice);
        _sel(rekap, rRek, 4, _namaPembeli(s.customers[i.customerId], i.customerId));
      }
      _sel(rekap, rRek, 5, x.kodeBarang);
      _sel(rekap, rRek, 6, x.namaBarang);
      for (var q = 0; q < 4; q++) {
        _sel(rekap, rRek, 7 + q, q == kolom ? x.qty : null, fmt: _fmtQty);
      }
      jumlah[kolom] += x.qty;
      _sel(rekap, rRek, 11, x.hargaSatuan, fmt: _fmtRp);
      _sel(rekap, rRek, 12, ('(G$rRek+H$rRek+I$rRek+J$rRek)*K$rRek', x.qty * x.hargaSatuan), fmt: _fmtRp);
      totalRekap += x.qty * x.hargaSatuan;
      rRek++;
    }
  }
  _sel(rekap, 2, 6, 'TOTAL', tebal: true, latar: _kuningMuda);
  for (var q = 0; q < 4; q++) {
    final k = _kol(7 + q);
    _sel(rekap, 2, 7 + q, (rRek > 3 ? 'SUM(${k}3:$k${rRek - 1})' : '0', jumlah[q]), tebal: true, latar: _kuningMuda, fmt: _fmtQty);
  }
  _sel(rekap, 2, 12, (rRek > 3 ? 'SUM(L3:L${rRek - 1})' : '0', totalRekap), tebal: true, latar: _kuningMuda, fmt: _fmtRp);
  rekap.freeze(3, 5);
  for (final (c, w) in [(1, 5.0), (2, 10.0), (3, 22.0), (4, 30.0), (5, 22.0), (6, 26.0), (11, 11.0), (12, 14.0)]) {
    rekap.setColumnWidth(c, w);
  }

  // KODE BARANG
  final kode = _sheet(wb, 'Kode Barang');
  for (final (i, t) in const ['NO', 'KODE BARANG', 'NAMA BARANG'].indexed) {
    _kepala(kode, 1, i + 1, t);
  }
  final semuaBarang = repo.getAllProducts()..sort((a, b) => a.kodeBarang.compareTo(b.kodeBarang));
  for (var i = 0; i < semuaBarang.length; i++) {
    _sel(kode, 2 + i, 1, i + 1);
    _sel(kode, 2 + i, 2, semuaBarang[i].kodeBarang);
    _sel(kode, 2 + i, 3, semuaBarang[i].namaBarang);
  }
  kode
    ..setColumnWidth(1, 5)
    ..setColumnWidth(2, 26)
    ..setColumnWidth(3, 34);

  // DASHBOARD. Hutang dikurangkan, bukan ikut dijumlahkan sebagai harta.
  final barangCup = repo.getAllProducts().where((p) => p.kategori != KATEGORI_BAHAN);
  final nilaiStok = barangCup.fold(0.0, (a, p) => a + p.stockQty * p.hargaBeli);
  final pcsStok = barangCup.fold(0, (a, p) => a + p.stockQty);
  _judul(dash, 2, 2, 'DASHBOARD INDOPACK LESTARI');
  _sel(dash, 7, 2, 'DASHBOARD KEUANGAN INDOPACK LESTARI', tebal: true, garis: false);
  for (final (i, t) in const ['Keterangan', 'Jumlah', 'Keterangan'].indexed) {
    _kepala(dash, 9, i + 2, t);
  }
  final diperbarui = 'Dari data app sampai $sampai';
  void baris(int r, String label, Object nilai, String ket, {bool tebal = false}) {
    _sel(dash, r, 2, label, tebal: tebal);
    _sel(dash, r, 3, nilai, fmt: _fmtRp, tebal: tebal);
    _sel(dash, r, 4, ket);
  }

  baris(10, 'Saldo Real time Cash Flow', ('CASHFLOW!F$rSaldo', saldo), diperbarui);
  baris(11, 'Total Piutang', ('PIUTANG!G$rPiu', totalPiutang), diperbarui);
  baris(12, 'Nilai Stok Cup (${_ribuan(pcsStok)} pcs semua item)', nilaiStok, 'Stok sekarang x harga beli');
  baris(13, 'Total Harta', ('SUM(C10:C12)', saldo + totalPiutang + nilaiStok), 'Kas + piutang + stok', tebal: true);
  baris(14, 'Total Hutang', ('HUTANG!H$rHut', totalHutang), diperbarui);
  baris(15, 'TOTAL / NETT (SETELAH DIKURANGI HUTANG)', ('C13-C14', saldo + totalPiutang + nilaiStok - totalHutang), 'Total harta - hutang', tebal: true);
  dash
    ..setColumnWidth(1, 3)
    ..setColumnWidth(2, 46)
    ..setColumnWidth(3, 18)
    ..setColumnWidth(4, 34);
  return Uint8List.fromList(wb.saveAsStream());
}

String _ribuan(int n) => n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
