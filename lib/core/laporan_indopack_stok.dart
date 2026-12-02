// Sheet DASHBOARD STOK CUP dan STOCK HARIAN, mengikuti susunan file STOCK CUP Indopack.
part of 'laporan_indopack.dart';

const _namaDashStok = 'DASHBOARD STOK CUP';
const _namaHarian = 'STOCK HARIAN ';
const _rumusHarian = "'STOCK HARIAN '";

/// [logo]: PNG logo Indopack (assets/logo_ipl.png); tanpa logo, tempatnya dibiarkan kosong.
Uint8List buatStokIndopack(IndopackRepository repo, String dari, String sampai, {List<int>? logo, List<int>? logoDashboard}) {
  final wb = xls.Workbook();
  _tulisStok(wb, repo, dari, sampai, logoDashboard: logoDashboard ?? logo);
  return Uint8List.fromList(wb.saveAsStream());
}

/// Menulis dua sheet stok dan mengembalikan baris TOTAL di dashboard, untuk dirujuk sheet DASHBOARD pembukuan.
int _tulisStok(xls.Workbook wb, IndopackRepository repo, String dari, String sampai, {List<int>? logoDashboard}) {
  final hari = <String>[];
  final akhir = DateTime.parse(sampai);
  for (var d = DateTime.parse(dari); !d.isAfter(akhir); d = DateTime(d.year, d.month, d.day + 1)) {
    hari.add(_iso(d));
  }
  final baris = ringkasStokIndopack(repo, dari, sampai);
  final dash = _sheet(wb, _namaDashStok);
  final ws = _sheet(wb, _namaHarian)..showGridlines = true;
  final judul = 'STOCK BARANG IPL ${_bulanSebelum(dari)} - ${_bulan(dari)}';
  final kolom = _tulisHarian(ws, baris, hari, judul);
  ws.applyIndoPackBanner(baris: 2, jumlahBaris: 2, kiri: 1,
      kanan: 14 + 2 * hari.length, judul: 'STOCK HARIAN INDOPACK LESTARI ${_bulan(dari)}',
      logo: logoDashboard);
  final rTotal = _tulisDashStok(dash, baris, dari, judul, kolom, logoDashboard);
  ws.setMinimumRowHeight(9, 28);
  return rTotal;
}

/// Mengembalikan huruf kolom SISA STOCK.
String _tulisHarian(xls.Worksheet ws, List<BarisStokIndopack> baris, List<String> hari, String judul) {
  const awalData = 10;
  final kMasuk = 11, kTotalMasuk = kMasuk + hari.length, kKeluar = kTotalMasuk + 1;
  final kTotalKeluar = kKeluar + hari.length, kSisa = kTotalKeluar + 1, kStatus = kSisa + 1;
  _band(ws, 6, 1, 6, 4, judul);
  const kepalaTetap = ['No', 'Kategori', 'Kode', 'Item', 'Jumlah Dus', 'Isi per Dus (pcs)', 'MINIMUM STOCK', 'STOCK AWAL', 'Harga per pcs (Rp)', 'Nilai Stock (Rp)'];
  for (var i = 0; i < kepalaTetap.length; i++) {
    _kepalaGabung(ws, 7, i + 1, 9, i + 1, kepalaTetap[i]);
  }
  void kelompok(int c1, int c2, String teks) {
    _kepalaGabung(ws, 7, c1, 7, c2, teks);
    _kepalaGabung(ws, 8, c1, 8, c2, 'QTY (PCS)');
    for (var i = 0; i < hari.length; i++) {
      _sel(ws, 9, c1 + i, _tanggalExcel(hari[i]), tebal: true, latar: _merahTabelIndopack, warna: _putih, ukuran: 10.5, fmt: _fmtTgl, rata: xls.HAlignType.center);
    }
  }

  kelompok(kMasuk, kTotalMasuk - 1, 'MASUK');
  kelompok(kKeluar, kTotalKeluar - 1, 'Keluar');
  for (final (c, t) in [(kTotalMasuk, 'TOTAL STOK MASUK'), (kTotalKeluar, 'TOTAL STOK KELUAR'), (kSisa, 'SISA STOCK'), (kStatus, 'STATUS BARANG')]) {
    _kepalaGabung(ws, 7, c, 9, c, t);
  }
  final kS = _kol(kSisa), kTM = _kol(kTotalMasuk), kTK = _kol(kTotalKeluar);
  for (var i = 0; i < baris.length; i++) {
    final b = baris[i], p = b.produk, r = awalData + i;
    final isi = _isiDus(p), harga = p.hargaBeli;
    _sel(ws, r, 1, i + 1, rata: xls.HAlignType.center);
    _sel(ws, r, 2, kategoriStokIndopack(p));
    _sel(ws, r, 3, _kodeMerk(p));
    _sel(ws, r, 4, p.namaBarang);
    _sel(ws, r, 5, b.awal / isi, fmt: 'General', warna: _biruInput); // format sama dengan file Indopack
    _sel(ws, r, 6, isi, fmt: _fmtQty, warna: _biruInput);
    _sel(ws, r, 7, p.reorderPoint, fmt: _fmtQty);
    _sel(ws, r, 8, ('E$r*F$r', b.awal), fmt: _fmtQty);
    _sel(ws, r, 9, harga > 0 ? harga : null, fmt: _fmtRp, latar: _kuning, warna: _biruInput);
    _sel(ws, r, 10, ('H$r*I$r', b.awal * harga), fmt: _fmtRp);
    for (var h = 0; h < hari.length; h++) {
      _sel(ws, r, kMasuk + h, b.masuk[hari[h]], fmt: _fmtQty, warna: _biruInput);
      _sel(ws, r, kKeluar + h, b.keluar[hari[h]], fmt: _fmtQty, warna: _biruInput);
    }
    _sel(ws, r, kTotalMasuk, ('SUM(${_kol(kMasuk)}$r:${_kol(kTotalMasuk - 1)}$r)', b.totalMasuk), fmt: _fmtQty);
    _sel(ws, r, kTotalKeluar, ('SUM(${_kol(kKeluar)}$r:${_kol(kTotalKeluar - 1)}$r)', b.totalKeluar), fmt: _fmtQty);
    _sel(ws, r, kSisa, ('H$r+$kTM$r-$kTK$r', b.sisa), fmt: _fmtQty, tebal: true);
    final st = statusStok(b.sisa, p.reorderPoint);
    _sel(ws, r, kStatus, ('IF($kS$r<=0,"HABIS",IF($kS$r<G$r,"RESTOCK","AMAN"))', st),
        tebal: true, rata: xls.HAlignType.center, latar: switch (st) { 'HABIS' => 'F4B6B6', 'RESTOCK' => 'FFE699', _ => 'C6E0B4' });
  }
  final rTotal = awalData + baris.length, rAkhir = rTotal - 1;
  for (var c = 1; c <= kStatus; c++) {
    _sel(ws, rTotal, c, null, latar: _abuMuda);
  }
  String jml(int c) => baris.isEmpty ? '0' : 'SUM(${_kol(c)}$awalData:${_kol(c)}$rAkhir)';
  void total(int c, Object nilai, String fmt) => _sel(ws, rTotal, c, nilai, tebal: true, latar: _abuMuda, warna: _teksGelap, fmt: fmt);
  total(4, 'TOTAL', _fmtQty);
  total(8, (jml(8), _jumlah(baris, (b) => b.awal)), _fmtQty);
  total(10, (jml(10), _jumlah(baris, (b) => b.awal * b.produk.hargaBeli)), _fmtRp);
  total(kTotalMasuk, (jml(kTotalMasuk), _jumlah(baris, (b) => b.totalMasuk)), _fmtQty);
  total(kTotalKeluar, (jml(kTotalKeluar), _jumlah(baris, (b) => b.totalKeluar)), _fmtQty);
  total(kSisa, (jml(kSisa), _jumlah(baris, (b) => b.sisa)), _fmtQty);
  _garisBaris(ws, rTotal, 1, kStatus, total: true);
  ws.freeze(awalData, 5);
  for (final (c, w) in [(1, 5.0), (2, 15.0), (3, 8.0), (4, 32.0), (5, 13.0), (6, 16.4), (7, 18.8), (8, 14.0), (9, 17.0), (10, 17.6)]) {
    ws.setColumnWidth(c, w);
  }
  for (var c = kMasuk; c < kStatus; c++) {
    ws.setColumnWidth(c, 10);
  }
  for (final c in [kTotalMasuk, kTotalKeluar, kSisa, kStatus]) {
    ws.setColumnWidth(c, 18.9);
  }
  return kS;
}

int _tulisDashStok(xls.Worksheet dash, List<BarisStokIndopack> baris, String dari, String judul, String kolomSisa, List<int>? logo) {
  _kopDashboard(dash, 12, 'DASHBOARD STOCK CUP INDOPACK LESTARI - ${_bulan(dari)}', logo);
  _band(dash, 6, 2, 6, 12, judul); // sampai kolom L (Nilai Stock Terkini)
  const kepala = ['No', 'Kategori', 'Kode', 'Item', 'Jumlah Dus', 'Isi per Dus (pcs)', 'Total Stock AWAL', 'Harga per pcs (Rp)', 'Nilai Stock Awal (Rp)', 'SISA STOCK', 'Nilai Stock Terkini'];
  dash.setRowHeight(7, 28);
  dash.setRowHeight(8, 16);
  for (final (i, judulKolom) in kepala.indexed) {
    final c = i + 2;
    final detail = switch (i) { 6 => 'PER TGL 05 (pcs)', 9 => 'SEKARANG', _ => '' };
    _sel(dash, 7, c, detail.isEmpty ? judulKolom : '$judulKolom\n$detail',
        tebal: true, latar: _merahTabelIndopack, warna: _putih, ukuran: 10.5,
        lipat: true, rata: xls.HAlignType.center);
    _sel(dash, 8, c, null, latar: _merahTabelIndopack);
    _gayaSelDashboard(dash, 7, c);
    _gayaSelDashboard(dash, 8, c);
    dash.merge(7, c, 8, c);
  }
  for (var i = 0; i < baris.length; i++) {
    final b = baris[i], r = 9 + i, sumber = 10 + i, harga = b.produk.hargaBeli, isi = _isiDus(b.produk);
    _sel(dash, r, 2, i + 1, rata: xls.HAlignType.center);
    _sel(dash, r, 3, kategoriStokIndopack(b.produk));
    _sel(dash, r, 4, _kodeMerk(b.produk));
    _sel(dash, r, 5, b.produk.namaBarang, lipat: true);
    _sel(dash, r, 6, ('$_rumusHarian!E$sumber', b.awal / isi), fmt: 'General', rata: xls.HAlignType.center);
    _sel(dash, r, 7, ('$_rumusHarian!F$sumber', isi), fmt: _fmtQty);
    _sel(dash, r, 8, ('F$r*G$r', b.awal), fmt: _fmtQty);
    _sel(dash, r, 9, ('$_rumusHarian!I$sumber', harga), fmt: _rupiahDashboard, latar: 'FFFF99', warna: _biruInput);
    _sel(dash, r, 10, ('H$r*I$r', b.awal * harga), fmt: _rupiahDashboard);
    _sel(dash, r, 11, ('$_rumusHarian!$kolomSisa$sumber', b.sisa), fmt: _fmtQty, tebal: true);
    _sel(dash, r, 12, ('K$r*I$r', b.sisa * harga), fmt: _rupiahDashboard);
    dash.setRowHeight(r, b.produk.namaBarang.length > 32 ? 34 : 24);
    for (var c = 2; c <= 12; c++) {
      _gayaSelDashboard(dash, r, c, teks: c >= 3 && c <= 5);
    }
  }
  dash.freeze(9, 6);
  final rd = 9 + baris.length;
  for (var c = 2; c <= 12; c++) {
    _sel(dash, rd, c, null, latar: _abuMuda);
  }
  String jd(String k) => baris.isEmpty ? '0' : 'SUM(${k}9:$k${rd - 1})';
  void total(int c, Object nilai, String fmt) => _sel(dash, rd, c, nilai, tebal: true, latar: _abuMuda, warna: _teksGelap, fmt: fmt);
  total(5, 'TOTAL', _fmtQty);
  total(6, (jd('F'), _jumlah(baris, (b) => b.awal / _isiDus(b.produk))), _fmtQty);
  total(8, (jd('H'), _jumlah(baris, (b) => b.awal)), _fmtQty);
  total(10, (jd('J'), _jumlah(baris, (b) => b.awal * b.produk.hargaBeli)), _rupiahDashboard);
  total(11, (jd('K'), _jumlah(baris, (b) => b.sisa)), _fmtQty);
  total(12, (jd('L'), _jumlah(baris, (b) => b.sisa * b.produk.hargaBeli)), _rupiahDashboard);
  dash.setRowHeight(rd, 26);
  for (var c = 2; c <= 12; c++) {
    _gayaSelDashboard(dash, rd, c);
    dash.getRangeByIndex(rd, c).cellStyle
      ..borderTop = xls.LineStyle.thin
      ..borderBottom = xls.LineStyle.medium;
  }
  _sel(dash, rd + 2, 2, 'CATATAN:', tebal: true, garis: false);
  const catatan = [
    'Data dari app. Stock awal dihitung mundur dari stok sekarang, per tanggal awal periode.',
    'Harga per pcs (kolom kuning) dari harga beli barang di app. Sel kuning kosong = belum ada harga.',
    'Keluar: barang pesanan dicatat pada hari produksinya selesai; tutup dan barang polos pada hari dikirim.',
    'Status: HABIS (sisa 0), RESTOCK (di bawah minimum stock), AMAN.',
  ];
  for (var i = 0; i < catatan.length; i++) {
    _sel(dash, rd + 3 + i, 2, catatan[i], garis: false); // catatan polos, tanpa kotak
  }
  for (final (c, w) in [(1, 3.0), (2, 6.0), (3, 15.0), (4, 9.0), (5, 34.0), (6, 13.0), (7, 16.4), (8, 17.0), (9, 17.0), (10, 19.3), (11, 16.0), (12, 19.0)]) {
    dash.setColumnWidth(c, w);
  }
  return rd;
}

int _isiDus(ProductEntity p) => p.uomDusToPcs > 0 ? p.uomDusToPcs : 1;

String _kodeMerk(ProductEntity p) => p.merk.trim().isEmpty ? '-' : p.merk;

num _jumlah(List<BarisStokIndopack> baris, num Function(BarisStokIndopack) f) => baris.fold<num>(0, (a, b) => a + f(b));
