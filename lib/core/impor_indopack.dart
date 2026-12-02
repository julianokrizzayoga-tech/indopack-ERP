// Impor pembukaan dari dua file Excel Indopack (PEMBUKUAN + STOCK CUP), cara Odoo: hanya posisi awal per
// tanggal mulai dan transaksi yang masih terbuka, bukan seluruh riwayat. Tabel dicari lewat judul kolom.
// ignore_for_file: constant_identifier_names
import 'dart:math' as math;

import 'akuntansi.dart' show Akun, RencanaJurnal, jurnalDua, prefixHutangPembukaan, refBatalStokPembukaan;
import 'entities.dart';
import 'helpers.dart' show Formatters, KATEGORI_SALDO_AWAL;
import 'indopack_repository.dart';
import 'status_pesanan.dart';
import 'xlsx.dart';

const PENANDA_IMPOR = 'Impor pembukaan';
const REKENING_UTAMA_IMPOR = 'BCA Andriansyah';
const REKENING_SAVING_IMPOR = 'Mandiri Yudha';
const REKENING_GMEI_IMPOR = 'BNI GMEI';

/// Awalan id data hasil impor, supaya bisa dikenali dan dibatalkan.
const ID_INVOICE_IMPOR = 'IMP-INV-';
const ID_HUTANG_IMPOR = prefixHutangPembukaan;
const _idItem = 'IMP-ITM-', _idBayar = 'IMP-PAY-', _idCustomer = 'IMP-CUS-', _idSupplier = 'IMP-SUP-';

/// Mutasi stok awal & masuk harian. Awalan "Import Excel" = jurnal Persediaan lawan Ekuitas Saldo Awal.
const REF_STOK_IMPOR = 'Import Excel: $PENANDA_IMPOR';
const _refKeluarImpor = '$PENANDA_IMPOR: keluar harian';

/// Mutasi pembalik saat impor dibatalkan: jurnal Ekuitas Saldo Awal lawan Persediaan.
const REF_BATAL_STOK_IMPOR = refBatalStokPembukaan;

// ----------------------------------------------------
// Angka, tanggal, judul kolom
// ----------------------------------------------------

/// Angka dari sel Excel: angka mentah ("20884501.0"), teks uang ("Rp 1,184,000", "1.184.000,50"), atau kosong (null).
double? bacaAngka(String s) {
  // Angka mentah di XML selalu memakai titik desimal tanpa pemisah ribuan.
  if (RegExp(r'^\s*-?\d+(\.\d+)?([eE][-+]?\d+)?\s*$').hasMatch(s)) return double.parse(s.trim());
  var t = s.replaceAll(RegExp(r'[Rr][Pp]\.?'), '').replaceAll(RegExp(r'[\s ]'), '');
  if (t.isEmpty || t == '-') return null;
  final negatif = t.startsWith('-') || (t.startsWith('(') && t.endsWith(')'));
  t = t.replaceAll(RegExp(r'[()\-]'), '');
  final koma = t.lastIndexOf(','), titik = t.lastIndexOf('.');
  String? desimal;
  if (koma >= 0 && titik >= 0) {
    desimal = koma > titik ? ',' : '.';
  } else if (koma >= 0 || titik >= 0) {
    final p = koma >= 0 ? ',' : '.';
    final bagian = t.split(p);
    // "1,184,000" dan "1.184" = ribuan; "92,5" = desimal.
    desimal = bagian.length > 2 || bagian.last.length == 3 ? null : p;
  }
  final ribuan = switch (desimal) { ',' => '.', '.' => ',', _ => koma >= 0 ? ',' : '.' };
  final n = double.tryParse(t.replaceAll(ribuan, '').replaceAll(',', '.'));
  if (n == null) return null;
  return negatif ? -n : n;
}

/// Tanggal "yyyy-MM-dd" dari nomor seri Excel atau teks "30/9/2026", "19/10.2026". Null kalau tidak terbaca.
String? bacaTanggal(String s) {
  final t = s.trim();
  if (t.isEmpty) return null;
  final seri = double.tryParse(t);
  if (seri != null) {
    if (seri < 20000 || seri > 80000) return null;
    return _iso(DateTime.utc(1899, 12, 30).add(Duration(days: seri.floor())));
  }
  final g = RegExp(r'\d+').allMatches(t).map((m) => int.parse(m.group(0)!)).toList();
  if (g.length != 3) return null;
  final (d, m) = (g[0], g[1]);
  final y = g[2] < 100 ? 2000 + g[2] : g[2];
  if (m < 1 || m > 12 || d < 1 || d > 31 || y < 2000 || y > 2100) return null;
  return _iso(DateTime.utc(y, m, d));
}

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _norm(String s) => s.toUpperCase().replaceAll(RegExp(r'\s+'), ' ').trim();

String _sel(List<String> baris, int? kolom) => kolom == null || kolom >= baris.length ? '' : baris[kolom].trim();

int? _kolom(List<String> baris, String judul) {
  final j = _norm(judul);
  for (var i = 0; i < baris.length; i++) {
    if (_norm(baris[i]) == j) return i;
  }
  for (var i = 0; i < baris.length; i++) {
    if (_norm(baris[i]).startsWith(j)) return i;
  }
  return null;
}

/// Baris judul pertama yang memuat semua [wajib] (persis, atau awalan). [opsional] diisi kalau ada.
({int baris, Map<String, int> kolom})? cariJudul(List<List<String>> rows, List<String> wajib, [List<String> opsional = const []]) {
  for (var b = 0; b < rows.length; b++) {
    final k = <String, int>{};
    for (final j in wajib) {
      final i = _kolom(rows[b], j);
      if (i == null) break;
      k[j] = i;
    }
    if (k.length < wajib.length) continue;
    for (final j in opsional) {
      final i = _kolom(rows[b], j);
      if (i != null) k[j] = i;
    }
    return (baris: b, kolom: k);
  }
  return null;
}

// ----------------------------------------------------
// Data hasil baca
// ----------------------------------------------------

class BarangImpor {
  BarangImpor({required this.kategori, required this.merk, required this.item, required this.isiDus, required this.minimum, required this.stokAwal, required this.hargaPcs, this.masuk = const {}, this.keluar = const {}});
  final String kategori, merk, item;
  final int isiDus, minimum, stokAwal;
  final double hargaPcs;

  /// Mutasi harian mulai tanggal mulai: tanggal → pcs.
  final Map<String, int> masuk, keluar;
  String kode = '', nama = '';

  bool get tutup => _norm(kategori) == 'LID';
  int get sisa => stokAwal + masuk.values.fold<int>(0, (a, b) => a + b) - keluar.values.fold<int>(0, (a, b) => a + b);
  double get nilaiAwal => stokAwal * hargaPcs;
}

class BarisInvoiceImpor {
  const BarisInvoiceImpor(this.nama, this.kode, this.qty, this.harga, {this.tutup = false});
  final String nama, kode;
  final int qty;
  final double harga;
  final bool tutup;
  double get subtotal => qty * harga;
}

class InvoiceImpor {
  InvoiceImpor({required this.nomor, required this.tanggal, required this.customer, required this.total, required this.sudahBayar, this.tanggalBayar, this.jatuhTempo, this.barang = const []});
  final String nomor, tanggal, customer;
  final double total, sudahBayar;
  final String? tanggalBayar, jatuhTempo;

  /// Rincian dari sheet IPL; kosong kalau tidak ada atau totalnya tidak sama dengan PIUTANG.
  final List<BarisInvoiceImpor> barang;
  double get sisa => total - sudahBayar;
}

class HutangImpor {
  const HutangImpor({required this.tanggal, required this.supplier, required this.nomor, required this.total, required this.sudahBayar, this.jatuhTempo, this.rekening});
  final String tanggal, supplier, nomor;
  final double total, sudahBayar;
  final String? jatuhTempo, rekening;
  double get sisa => total - sudahBayar;
}

class KasImpor {
  const KasImpor(this.rekening, this.nominal, this.sumber);
  final String rekening, sumber;
  final double nominal;
}

/// Angka di Excel untuk dibandingkan dengan hasil impor: kas = saldo akhir; piutang, hutang, nilai stok = jumlah
/// kolom Sisa / Nilai Stock per baris. Baris TOTAL yang tidak sama (rumus SUM tidak mencakup semua baris) jadi peringatan.
class AngkaExcel {
  double? kas, piutang, hutang, nilaiStok;
  double? totalTertulisPiutang;

  double? get selisihTotalPiutang {
    final jumlahBaris = piutang;
    final total = totalTertulisPiutang;
    return jumlahBaris == null || total == null ? null : jumlahBaris - total;
  }
}

void _cekBarisTotal(DataImporIndopack d, String sheet, double? barisTotal, double jumlahKolom) {
  if (barisTotal != null && (barisTotal - jumlahKolom).abs() > 1) {
    d.peringatan.add('$sheet: baris TOTAL di Excel ${_rp(barisTotal)}, padahal jumlah semua barisnya ${_rp(jumlahKolom)} '
        '(rumus SUM tidak mencakup semua baris). Yang dipakai jumlah semua baris.');
  }
}

class DataImporIndopack {
  DataImporIndopack(this.tanggalMulai);
  final String tanggalMulai;
  final barang = <BarangImpor>[];
  final invoice = <InvoiceImpor>[];
  final hutang = <HutangImpor>[];
  final kas = <KasImpor>[];

  /// Semua nama customer di sheet PIUTANG (lunas maupun belum), sudah dirapikan.
  final customer = <String>[];
  final excel = AngkaExcel();
  final peringatan = <String>[];
}

// ----------------------------------------------------
// Pembaca
// ----------------------------------------------------

const _tanggalMulaiBawaan = '2026-11-05';

/// Baca dua file Indopack. Sheet hasil hitungan (DASHBOARD, SUMMARY CF, UANG MASUK/KELUAR, dst.) tidak dibaca.
DataImporIndopack bacaImporIndopack(List<int> pembukuan, List<int> stok) {
  final sp = bacaSemuaSheetXlsx(pembukuan), ss = bacaSemuaSheetXlsx(stok);
  List<List<String>>? sheet(Map<String, List<List<String>>> m, String nama) => m.entries.where((e) => _norm(e.key) == nama).firstOrNull?.value;
  final stokRows = sheet(ss, 'STOCK HARIAN');
  final mulai = stokRows == null ? null : _tanggalMulaiStok(stokRows);
  final d = DataImporIndopack(mulai ?? _tanggalMulaiBawaan);
  if (mulai == null) d.peringatan.add('Tanggal mulai tidak terbaca dari file stok, memakai $_tanggalMulaiBawaan.');
  stokRows == null ? d.peringatan.add('Sheet "STOCK HARIAN" tidak ada di file stok: barang tidak diimpor.') : _bacaStok(stokRows, d);
  final cf = sheet(sp, 'CASHFLOW');
  cf == null ? d.peringatan.add('Sheet "CASHFLOW" tidak ada: kas tidak diimpor.') : _bacaKas(cf, d);
  final ipl = <String, List<BarisInvoiceImpor>>{};
  for (final e in sp.entries.where((e) => _norm(e.key).startsWith('IPL-'))) {
    _bacaIpl(e.key, e.value, ipl, d);
  }
  final piutang = sheet(sp, 'PIUTANG');
  piutang == null ? d.peringatan.add('Sheet "PIUTANG" tidak ada: piutang tidak diimpor.') : _bacaPiutang(piutang, ipl, d);
  final hutang = sheet(sp, 'HUTANG');
  hutang == null ? d.peringatan.add('Sheet "HUTANG" tidak ada: hutang tidak diimpor.') : _bacaHutang(hutang, d);
  return d;
}

String? _tanggalMulaiStok(List<List<String>> rows) {
  final j = cariJudul(rows, const ['ITEM', 'MASUK']);
  if (j == null) return null;
  return _kolomTanggal(rows, j.baris, j.kolom['MASUK'], null).values.firstOrNull;
}

/// Kolom tanggal di antara [dari] (judul MASUK/Keluar) dan [sampai] (judul TOTAL) → kolom: tanggal.
Map<int, String> _kolomTanggal(List<List<String>> rows, int judul, int? dari, int? sampai) {
  if (dari == null) return const {};
  for (var b = judul + 1; b < rows.length && b <= judul + 3; b++) {
    final m = <int, String>{};
    for (var c = dari; c < (sampai ?? rows[b].length) && c < rows[b].length; c++) {
      final t = bacaTanggal(rows[b][c]);
      if (t != null) m[c] = t;
    }
    if (m.isNotEmpty) return m;
  }
  return const {};
}

void _bacaStok(List<List<String>> rows, DataImporIndopack d) {
  final j = cariJudul(rows, const ['KATEGORI', 'KODE', 'ITEM', 'ISI PER DUS', 'STOCK AWAL'],
      const ['MINIMUM STOCK', 'HARGA PER PCS', 'NILAI STOCK', 'MASUK', 'TOTAL STOK MASUK', 'KELUAR', 'TOTAL STOK KELUAR', 'SISA STOCK']);
  if (j == null) {
    d.peringatan.add('STOCK HARIAN: judul kolom (Kategori, Kode, Item, Isi per Dus, Stock Awal) tidak ditemukan.');
    return;
  }
  final k = j.kolom;
  final tglMasuk = _kolomTanggal(rows, j.baris, k['MASUK'], k['TOTAL STOK MASUK']);
  final tglKeluar = _kolomTanggal(rows, j.baris, k['KELUAR'], k['TOTAL STOK KELUAR']);
  Map<String, int> mutasi(List<String> r, Map<int, String> kolom) {
    final m = <String, int>{};
    for (final e in kolom.entries) {
      final q = bacaAngka(_sel(r, e.key))?.round() ?? 0;
      if (q > 0 && e.value.compareTo(d.tanggalMulai) >= 0) m[e.value] = (m[e.value] ?? 0) + q;
    }
    return m;
  }

  var nilai = 0.0;
  for (var b = j.baris + 1; b < rows.length; b++) {
    final r = rows[b];
    final item = _sel(r, k['ITEM']);
    if (_norm(item) == 'TOTAL') {
      _cekBarisTotal(d, 'STOCK HARIAN', bacaAngka(_sel(r, k['NILAI STOCK'])), nilai);
      break;
    }
    final kategori = _sel(r, k['KATEGORI']);
    if (item.isEmpty || kategori.isEmpty) continue;
    nilai += bacaAngka(_sel(r, k['NILAI STOCK'])) ?? 0;
    final teksAwal = _sel(r, k['STOCK AWAL']);
    final awal = bacaAngka(teksAwal);
    if (awal == null && teksAwal.isNotEmpty) d.peringatan.add('STOCK HARIAN baris ${b + 1} ($item): stok awal "$teksAwal" tidak terbaca, dianggap 0.');
    final harga = bacaAngka(_sel(r, k['HARGA PER PCS']));
    final barang = BarangImpor(
      kategori: kategori,
      merk: _sel(r, k['KODE']).isEmpty ? '-' : _sel(r, k['KODE']),
      item: item,
      isiDus: bacaAngka(_sel(r, k['ISI PER DUS']))?.round() ?? 1000,
      minimum: bacaAngka(_sel(r, k['MINIMUM STOCK']))?.round() ?? 1000,
      stokAwal: awal?.round() ?? 0,
      hargaPcs: harga ?? 0,
      masuk: mutasi(r, tglMasuk),
      keluar: mutasi(r, tglKeluar),
    );
    if (harga == null && barang.stokAwal > 0) d.peringatan.add('STOCK HARIAN: harga per pcs "$item" kosong, nilai stoknya 0.');
    final sisaExcel = bacaAngka(_sel(r, k['SISA STOCK']));
    if (sisaExcel != null && sisaExcel.round() != barang.sisa) {
      d.peringatan.add('STOCK HARIAN: sisa "$item" di Excel ${sisaExcel.round()}, hitungan impor ${barang.sisa}.');
    }
    d.barang.add(barang);
  }
  if (k.containsKey('NILAI STOCK')) d.excel.nilaiStok = nilai;
  _beriKode(d.barang);
  if (d.barang.any((b) => b.keluar.isNotEmpty)) {
    d.peringatan.add('Ada stok keluar harian mulai ${d.tanggalMulai}. Kalau itu untuk invoice berstatus "Belum diproduksi", stoknya bisa terpotong dua kali.');
  }
}

String _slug(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');

/// Kode & nama barang. Barang kembar (kategori, merk, item sama) dibedakan dengan isi per dus.
void _beriKode(List<BarangImpor> barang) {
  String dasar(BarangImpor b) => '${b.kategori}|${b.merk}|${b.item}'.toUpperCase();
  final jumlah = <String, int>{};
  for (final b in barang) {
    jumlah[dasar(b)] = (jumlah[dasar(b)] ?? 0) + 1;
  }
  final dipakai = <String>{};
  for (final b in barang) {
    final kembar = jumlah[dasar(b)]! > 1;
    final awal = ['IPL', _slug(b.kategori), if (b.merk != '-') _slug(b.merk), _slug(b.item), if (kembar) 'ISI${b.isiDus}'].join('-');
    var kode = awal;
    for (var n = 2; !dipakai.add(kode); n++) {
      kode = '$awal-$n';
    }
    b.kode = kode;
    b.nama = [b.tutup ? b.item : '${b.kategori} ${b.item}', if (b.merk != '-') b.merk, if (kembar) '(isi ${b.isiDus})'].join(' ');
  }
}

void _bacaKas(List<List<String>> rows, DataImporIndopack d) {
  final j = cariJudul(rows, const ['TANGGAL', 'KETERANGAN', 'DEBET', 'KREDIT', 'SALDO']);
  if (j == null) {
    d.peringatan.add('CASHFLOW: judul kolom (Tanggal, Keterangan, Debet, Kredit, Saldo) tidak ditemukan.');
    return;
  }
  final k = j.kolom;
  var debet = 0.0, kredit = 0.0;
  double? saldoTerakhir;
  var b = j.baris + 1;
  for (; b < rows.length; b++) {
    final r = rows[b];
    if (_norm(_sel(r, k['KETERANGAN'])) == 'TOTAL') {
      d.excel.kas = bacaAngka(_sel(r, k['SALDO']));
      break;
    }
    debet += bacaAngka(_sel(r, k['DEBET'])) ?? 0;
    kredit += bacaAngka(_sel(r, k['KREDIT'])) ?? 0;
    saldoTerakhir = bacaAngka(_sel(r, k['SALDO'])) ?? saldoTerakhir;
  }
  final saldo = d.excel.kas ?? saldoTerakhir;
  if (saldo == null) {
    d.peringatan.add('CASHFLOW: saldo akhir tidak terbaca, kas tidak diimpor.');
  } else {
    if ((debet - kredit - saldo).abs() > 1) {
      d.peringatan.add('CASHFLOW: debet − kredit = ${_rp(debet - kredit)}, tidak sama dengan saldo akhir ${_rp(saldo)}.');
    }
    d.kas.add(KasImpor(REKENING_UTAMA_IMPOR, saldo, 'Saldo akhir CASHFLOW'));
  }
  // Bagian NOTE di bawah tabel: total saving dan dana di rekening GMEI, hanya kalau terisi.
  final note = rows.indexWhere((r) => r.any((c) => _norm(c) == 'NOTE'), b);
  if (note < 0) return;
  double? nilaiSesudah(bool Function(String) cocok) {
    for (final r in rows.skip(note)) {
      final i = r.indexWhere((c) => cocok(_norm(c)));
      if (i < 0) continue;
      for (final c in r.skip(i + 1)) {
        final n = bacaAngka(c);
        if (n != null) return n;
      }
    }
    return null;
  }

  final saving = nilaiSesudah((t) => t.startsWith('TOTAL SAVING')) ?? nilaiSesudah((t) => t.contains('SAVING'));
  if (saving != null && saving > 0) d.kas.add(KasImpor(REKENING_SAVING_IMPOR, saving, 'NOTE: Total Saving'));
  final gmei = nilaiSesudah((t) => t.startsWith('DANA MASUK') && t.contains('GMEI'));
  if (gmei != null && gmei > 0) d.kas.add(KasImpor(REKENING_GMEI_IMPOR, gmei, 'NOTE: Dana masuk rekening GMEI'));
}

String _rp(double v) => Formatters.formatRupiah(v);

/// Angka terakhir nomor invoice ("IN/IPL/10/26/291307" → "291307"), untuk mencocokkan sheet IPL.
String kunciNomor(String nomor) => RegExp(r'\d+').allMatches(nomor).lastOrNull?.group(0) ?? nomor.trim();

void _bacaIpl(String nama, List<List<String>> rows, Map<String, List<BarisInvoiceImpor>> out, DataImporIndopack d) {
  final j = cariJudul(rows, const ['NAMA BARANG', 'JUMLAH BARANG', 'HARGA'], const ['KODE BARANG']);
  if (j == null || j.baris + 1 >= rows.length) {
    d.peringatan.add('$nama: judul kolom (Nama Barang, Jumlah Barang, Harga) tidak ditemukan.');
    return;
  }
  final sub = rows[j.baris + 1];
  final kNomor = _kolom(sub, 'NOMOR');
  final kJenis = {for (final t in const ['CUP', 'PAPER CUP', 'PAPER BOWL', 'TUTUP']) t: _kolom(sub, t)};
  if (kNomor == null) {
    d.peringatan.add('$nama: kolom Nomor tidak ditemukan.');
    return;
  }
  String? nomor;
  for (final r in rows.skip(j.baris + 2)) {
    if (r.any((c) => _norm(c).replaceAll(' ', '') == 'TOTAL')) break;
    final n = bacaAngka(_sel(r, kNomor));
    if (n != null) nomor = n.round().toString();
    final barang = _sel(r, j.kolom['NAMA BARANG']);
    if (nomor == null || barang.isEmpty) continue;
    for (final e in kJenis.entries) {
      final q = bacaAngka(_sel(r, e.value))?.round() ?? 0;
      if (q <= 0) continue;
      out.putIfAbsent(nomor, () => []).add(BarisInvoiceImpor(barang, _sel(r, j.kolom['KODE BARANG']), q, bacaAngka(_sel(r, j.kolom['HARGA'])) ?? 0, tutup: e.key == 'TUTUP'));
      break;
    }
  }
}

/// Nama dirapikan: spasi ganda dan spasi di dalam kurung dibuang.
String rapikanNama(String s) => s.replaceAll(RegExp(r'\(\s+'), '(').replaceAll(RegExp(r'\s+\)'), ')').replaceAll(RegExp(r'\s+'), ' ').trim();

void _bacaPiutang(List<List<String>> rows, Map<String, List<BarisInvoiceImpor>> ipl, DataImporIndopack d) {
  const kolomBayar = ['PBY - 1', 'PBY - 2', 'PBY - 3', 'PBY - 4', 'PBY - 5', 'PELUNASAN'];
  final j = cariJudul(rows, const ['TANGGAL', 'CUSTOMER', 'NO.INVOICE', 'TOTAL TAGIHAN', 'SUDAH BAYAR'], const ['SISA PIUTANG', 'JATUH TEMPO', ...kolomBayar]);
  if (j == null) {
    d.peringatan.add('PIUTANG: judul kolom (Tanggal, Customer, No.Invoice, Total Tagihan, Sudah Bayar) tidak ditemukan.');
    return;
  }
  final k = j.kolom;
  final nomorDipakai = <String>{};
  var jumlahSisa = 0.0;
  for (var b = j.baris + 1; b < rows.length; b++) {
    final r = rows[b];
    if (r.isNotEmpty && _norm(r.first) == 'TOTAL') {
      d.excel.totalTertulisPiutang = bacaAngka(_sel(r, k['SISA PIUTANG']));
      _cekBarisTotal(d, 'PIUTANG', d.excel.totalTertulisPiutang, jumlahSisa);
      break;
    }
    final customer = rapikanNama(_sel(r, k['CUSTOMER']));
    final nomor = _sel(r, k['NO.INVOICE']);
    if (customer.isEmpty && nomor.isEmpty) continue;
    if (customer.isNotEmpty && !d.customer.contains(customer)) d.customer.add(customer);
    final sisaExcel = bacaAngka(_sel(r, k['SISA PIUTANG']));
    jumlahSisa += sisaExcel ?? 0;
    final total = bacaAngka(_sel(r, k['TOTAL TAGIHAN']));
    if (total == null) {
      d.peringatan.add('PIUTANG baris ${b + 1} ($nomor): total tagihan tidak terbaca, dilewati.');
      continue;
    }
    final bayar = bacaAngka(_sel(r, k['SUDAH BAYAR'])) ?? 0;
    if (sisaExcel != null && (sisaExcel - (total - bayar)).abs() > 1) {
      d.peringatan.add('PIUTANG $nomor: sisa di Excel ${_rp(sisaExcel)}, total − sudah bayar = ${_rp(total - bayar)}.');
    }
    if (total - bayar <= 0.5) continue;
    var tanggal = bacaTanggal(_sel(r, k['TANGGAL']));
    if (tanggal == null) {
      d.peringatan.add('PIUTANG $nomor: tanggal tidak terbaca, memakai ${d.tanggalMulai}.');
      tanggal = d.tanggalMulai;
    }
    if (!nomorDipakai.add(nomor)) d.peringatan.add('PIUTANG: nomor $nomor muncul dua kali.');
    String? tglBayar;
    for (final c in kolomBayar) {
      final t = bacaTanggal(_sel(r, k[c]));
      if (t != null && t.compareTo(d.tanggalMulai) < 0 && (tglBayar == null || t.compareTo(tglBayar) > 0)) tglBayar = t;
    }
    var barang = ipl[kunciNomor(nomor)] ?? const <BarisInvoiceImpor>[];
    final jumlah = barang.fold<double>(0, (a, x) => a + x.subtotal);
    if (barang.isEmpty) {
      d.peringatan.add('Invoice $nomor: rincian barang tidak ada di sheet IPL, dicatat satu baris saldo.');
    } else if ((jumlah - total).abs() > 1) {
      d.peringatan.add('Invoice $nomor: total barang di IPL ${_rp(jumlah)} beda dengan PIUTANG ${_rp(total)}, dicatat satu baris saldo.');
      barang = const [];
    }
    d.invoice.add(InvoiceImpor(
      nomor: nomor,
      tanggal: tanggal,
      customer: customer,
      total: total,
      sudahBayar: bayar,
      tanggalBayar: bayar > 0 ? (tglBayar ?? tanggal) : null,
      jatuhTempo: bacaTanggal(_sel(r, k['JATUH TEMPO'])),
      barang: barang,
    ));
  }
  if (k.containsKey('SISA PIUTANG')) d.excel.piutang = jumlahSisa;
}

void _bacaHutang(List<List<String>> rows, DataImporIndopack d) {
  final j = cariJudul(rows, const ['SUPPLIER', 'NO.INVOICE', 'TOTAL HUTANG'], const ['TANGGAL', 'SUDAH DIBAYAR', 'SISA HUTANG', 'JATUH TEMPO', 'NAME ACC', 'BANK ACC']);
  if (j == null) {
    d.peringatan.add('HUTANG: judul kolom (Supplier, No.Invoice, Total Hutang) tidak ditemukan.');
    return;
  }
  final k = j.kolom;
  var jumlahSisa = 0.0;
  for (var b = j.baris + 1; b < rows.length; b++) {
    final r = rows[b];
    final supplier = rapikanNama(_sel(r, k['SUPPLIER']));
    final total = bacaAngka(_sel(r, k['TOTAL HUTANG']));
    if (supplier.isEmpty) {
      if (total != null) {
        _cekBarisTotal(d, 'HUTANG', bacaAngka(_sel(r, k['SISA HUTANG'])), jumlahSisa);
        break;
      }
      continue;
    }
    jumlahSisa += bacaAngka(_sel(r, k['SISA HUTANG'])) ?? 0;
    final nomor = _sel(r, k['NO.INVOICE']);
    if (total == null) {
      d.peringatan.add('HUTANG baris ${b + 1} ($supplier $nomor): total hutang tidak terbaca, dilewati.');
      continue;
    }
    final bayar = bacaAngka(_sel(r, k['SUDAH DIBAYAR'])) ?? 0;
    if (total - bayar <= 0.5) continue;
    var tanggal = bacaTanggal(_sel(r, k['TANGGAL']));
    if (tanggal == null) {
      d.peringatan.add('HUTANG $nomor: tanggal tidak terbaca, memakai ${d.tanggalMulai}.');
      tanggal = d.tanggalMulai;
    }
    final rek = [_sel(r, k['BANK ACC']), _sel(r, k['NAME ACC'])].where((s) => s.isNotEmpty).join(' a.n. ');
    d.hutang.add(HutangImpor(
      tanggal: tanggal,
      supplier: supplier,
      nomor: nomor,
      total: total,
      sudahBayar: bayar,
      jatuhTempo: bacaTanggal(_sel(r, k['JATUH TEMPO'])),
      rekening: rek.isEmpty ? null : rek,
    ));
  }
  if (k.containsKey('SISA HUTANG')) d.excel.hutang = jumlahSisa;
}

// ----------------------------------------------------
// Pilihan di layar cek & ringkasan
// ----------------------------------------------------

enum StatusPembukaan {
  dikirim('Sudah dikirim'),
  diproduksi('Sudah diproduksi, belum dikirim'),
  belumProduksi('Belum diproduksi');

  const StatusPembukaan(this.label);
  final String label;
}

/// Kunci gabung customer: nama sebelum kurung, huruf & angka saja ("Jamba (Pak Nova)" = "Jamba").
String kunciCustomer(String nama) {
  final k = nama.split('(').first.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  return k.isEmpty ? nama.toLowerCase() : k;
}

/// Nama asli → nama customer hasil gabung. Nama yang memuat orang kontak (dalam kurung) dipilih sebagai nama utama.
Map<String, String> kelompokCustomer(Iterable<String> nama) {
  final grup = <String, List<String>>{};
  for (final n in nama) {
    grup.putIfAbsent(kunciCustomer(n), () => []).add(n);
  }
  int skor(String n) => (n.contains('(') ? 1000 : 0) + n.length;
  return {
    for (final g in grup.values)
      for (final n in g) n: g.reduce((a, b) => skor(b) > skor(a) ? b : a),
  };
}

class PilihanImpor {
  PilihanImpor(this.status, this.customer, this.tautan);

  /// Status kirim bawaan "Sudah dikirim"; customer digabung otomatis.
  factory PilihanImpor.awal(DataImporIndopack d) => PilihanImpor(
        {for (final i in d.invoice) i.nomor: StatusPembukaan.dikirim},
        kelompokCustomer(d.customer),
        {},
      );

  /// Nomor invoice → status kirim.
  final Map<String, StatusPembukaan> status;

  /// Nama asli di Excel → nama customer yang dibuat.
  final Map<String, String> customer;

  /// "nomor#urutan baris" → kode barang master (wajib untuk "Belum diproduksi").
  final Map<String, String> tautan;

  static String kunciBaris(String nomor, int i) => '$nomor#$i';
}

/// Masalah yang harus dibereskan sebelum simpan. [kodeAda] = kode barang yang ada (master + hasil impor).
List<String> masalahPilihan(DataImporIndopack d, PilihanImpor p, Set<String> kodeAda) => [
      for (final i in d.invoice)
        if (p.status[i.nomor] == StatusPembukaan.belumProduksi)
          if (i.barang.isEmpty)
            'Invoice ${i.nomor} tidak punya rincian barang, tidak bisa "Belum diproduksi".'
          else if (!List.generate(i.barang.length, (n) => kodeAda.contains(p.tautan[PilihanImpor.kunciBaris(i.nomor, n)])).every((x) => x))
            'Invoice ${i.nomor}: pilih barang master untuk setiap baris (wajib untuk "Belum diproduksi").',
    ];

class RingkasanImpor {
  const RingkasanImpor({
    required this.barang,
    required this.mutasi,
    required this.customer,
    required this.invoice,
    required this.pembayaran,
    required this.supplier,
    required this.hutang,
    required this.rekening,
    required this.kas,
    required this.piutang,
    required this.totalHutang,
    required this.nilaiStok,
  });
  final int barang, mutasi, customer, invoice, pembayaran, supplier, hutang, rekening;
  final double kas, piutang, totalHutang, nilaiStok;
}

/// Jumlah data yang akan dibuat dan totalnya. Nilai stok = stok awal × harga per pcs (sama dengan kolom Nilai Stock).
RingkasanImpor ringkasImpor(DataImporIndopack d, PilihanImpor p) => RingkasanImpor(
      barang: d.barang.length,
      mutasi: d.barang.fold(0, (a, b) => a + b.masuk.length + b.keluar.length),
      customer: {for (final n in d.customer) p.customer[n] ?? n}.length,
      invoice: d.invoice.length,
      pembayaran: d.invoice.where((i) => i.sudahBayar > 0).length,
      supplier: {for (final h in d.hutang) h.supplier.toLowerCase()}.length,
      hutang: d.hutang.length,
      rekening: d.kas.length,
      kas: d.kas.fold(0.0, (a, k) => a + k.nominal),
      piutang: d.invoice.fold(0.0, (a, i) => a + i.sisa),
      totalHutang: d.hutang.fold(0.0, (a, h) => a + h.sisa),
      nilaiStok: d.barang.fold(0.0, (a, b) => a + b.nilaiAwal),
    );

// ----------------------------------------------------
// Penanda di invoice hasil impor
// ----------------------------------------------------

/// Ditulis di catatan invoice impor: tanggal mulai dan status kirim pembukaan.
String penandaPembukaan(String tanggalMulai, StatusPembukaan s) => '[$PENANDA_IMPOR $tanggalMulai: ${s.label}]';

({String tanggal, StatusPembukaan status})? bacaPenanda(String? catatan) {
  final m = RegExp(r'\[' + PENANDA_IMPOR + r' (\d{4}-\d{2}-\d{2}): ([^\]]+)\]').firstMatch(catatan ?? '');
  final s = StatusPembukaan.values.where((x) => x.label == m?.group(2)).firstOrNull;
  return m == null || s == null ? null : (tanggal: m.group(1)!, status: s);
}

bool invoiceImpor(InvoiceEntity inv) => inv.id.startsWith(ID_INVOICE_IMPOR);

const PENANDA_VPS_POTONG_STOK = '[VPS_STOCK_DEDUCTED]';

/// Invoice impor "Sudah diproduksi, belum dikirim" ATAU invoice yang stoknya sudah dipotong di Web Admin VPS:
/// stoknya sudah keluar, jadi tidak dipesan dan tidak dipotong lagi saat dikirim di APK.
bool stokSudahKeluarPembukaan(InvoiceEntity inv) =>
    (invoiceImpor(inv) && bacaPenanda(inv.catatan)?.status == StatusPembukaan.diproduksi) ||
    (inv.catatan?.contains(PENANDA_VPS_POTONG_STOK) ?? false);

/// Invoice impor yang tidak boleh membuat tugas produksi (sudah dikirim / sudah diproduksi).
bool tanpaProduksiPembukaan(InvoiceEntity inv) => invoiceImpor(inv) && bacaPenanda(inv.catatan)?.status != StatusPembukaan.belumProduksi;

/// Jurnal invoice impor (cara Odoo): piutang pembukaan lawan Ekuitas Saldo Awal sebesar sisa tagihan saat impor,
/// bukan penjualan (penjualannya sudah di buku Excel). HPP hanya kalau stoknya keluar lewat app.
List<RencanaJurnal> jurnalInvoicePembukaan(InvoiceEntity inv, List<RencanaJurnal> biasa, {required double dibayarPembukaan, required bool stokKeluarDiApp}) {
  if (inv.statusApproval != 'Disetujui' || inv.statusPesanan.toLowerCase() == 'batal') return const [];
  final j = jurnalDua('PEMBUKAAN-${inv.id}', bacaPenanda(inv.catatan)?.tanggal ?? inv.tanggal, inv.nomorInvoice, 'Saldo awal piutang ${inv.nomorInvoice}',
      Akun.PIUTANG_USAHA, Akun.EKUITAS_SALDO_AWAL, inv.totalAkhir - dibayarPembukaan, inv.id);
  return [?j, if (stokKeluarDiApp) ...biasa.where((r) => r.kunci.startsWith('HPP-'))];
}

String _material(String kategori) {
  final k = _norm(kategori);
  return k.contains('PET') ? 'PET' : (k.contains('PAPER') ? 'PAPER' : 'PP');
}

class HasilImpor {
  HasilImpor(this.dilewati);
  int barang = 0, customer = 0, invoice = 0, pembayaran = 0, tugas = 0, supplier = 0, hutang = 0, rekening = 0;

  /// Data yang sudah ada di app sehingga tidak diubah.
  final List<String> dilewati;
}

// ----------------------------------------------------
// Simpan, ubah status, batalkan
// ----------------------------------------------------

extension ImporIndopack on IndopackRepository {
  bool _kasImpor(CashflowTransactionEntity t) => t.kategori == KATEGORI_SALDO_AWAL && t.keterangan.startsWith(PENANDA_IMPOR);

  Set<String> get _kodeBarangImpor => {for (final m in db.stockMovements) if (m.referensi == REF_STOK_IMPOR) m.kodeBarang};

  bool get sudahAdaImporPembukaan =>
      db.store.invoices.keys.any((k) => k.startsWith(ID_INVOICE_IMPOR)) ||
      db.store.hutangPiutangs.keys.any((k) => k.startsWith(ID_HUTANG_IMPOR)) ||
      db.store.cashflowTransactions.values.any(_kasImpor) ||
      _kodeBarangImpor.any(db.store.products.containsKey);

  /// App sudah berisi data (layar cek memberi peringatan sebelum impor).
  bool get appSudahBerisiData =>
      db.store.products.isNotEmpty || db.store.invoices.isNotEmpty || db.store.customers.isNotEmpty || db.store.cashflowTransactions.isNotEmpty || db.store.hutangPiutangs.isNotEmpty;

  /// Simpan hasil impor. Semua data diberi tanda [PENANDA_IMPOR]; barang/customer/supplier/saldo awal yang sudah ada tidak diubah.
  Future<HasilImpor> simpanImporIndopack(DataImporIndopack d, PilihanImpor p, {required bool owner}) async {
    if (!owner) throw StateError('Hanya Owner yang boleh impor pembukaan.');
    if (sudahAdaImporPembukaan) throw StateError('Impor pembukaan sudah pernah disimpan. Batalkan impor dulu kalau mau mengulang.');
    final masalah = masalahPilihan(d, p, {...db.store.products.keys, ...d.barang.map((b) => b.kode)});
    if (masalah.isNotEmpty) throw ArgumentError(masalah.join('\n'));
    final h = HasilImpor([]);
    await _imporBarang(d, h);
    final idCustomer = _imporCustomer(d, p, h);
    for (final i in d.invoice) {
      await _imporInvoice(d, i, p, idCustomer[p.customer[i.customer] ?? i.customer]!, h);
    }
    _imporHutang(d, h);
    await _imporKas(d, h);
    logActivity(
      tipe: 'IMPOR',
      judul: '$PENANDA_IMPOR per ${d.tanggalMulai}',
      deskripsi: '${h.barang} barang, ${h.invoice} invoice terbuka, ${h.hutang} hutang, ${h.rekening} saldo awal rekening',
    );
    return h;
  }

  Future<void> _imporBarang(DataImporIndopack d, HasilImpor h) async {
    final baru = <BarangImpor>[];
    for (final b in d.barang) {
      db.store.products.containsKey(b.kode) ? h.dilewati.add('Barang ${b.kode} sudah ada, tidak diubah.') : baru.add(b);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    await importMasterBarang([
      for (final b in baru)
        ProductEntity(
          kodeBarang: b.kode,
          namaBarang: b.nama,
          merk: b.merk,
          material: _material(b.kategori),
          kategori: b.tutup ? 'TUTUP' : 'BODY',
          uomDusToPcs: b.isiDus,
          reorderPoint: b.minimum,
          hargaBeli: b.hargaPcs,
          updatedAt: now,
        ),
    ], recordStockMovements: false);
    for (final b in baru) {
      var saldo = 0;
      void catat(String tgl, String tipe, int qty, String ref, String catatan, {String? kategoriKeluar}) {
        saldo += tipe == 'KELUAR' ? -qty : qty;
        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: '$tgl 00:00:00',
          timestamp: DateTime.parse(tgl).millisecondsSinceEpoch,
          kodeBarang: b.kode,
          tipe: tipe,
          qty: qty,
          referensi: ref,
          saldoSetelah: saldo,
          catatan: catatan,
          kategoriKeluarManual: kategoriKeluar,
          hargaSatuan: b.hargaPcs,
        ));
      }

      // Stok awal selalu dicatat (walau 0): penanda barang hasil impor untuk tombol Batalkan impor.
      catat(d.tanggalMulai, 'MASUK', b.stokAwal, REF_STOK_IMPOR, 'Stok awal per ${d.tanggalMulai} dari Excel STOCK HARIAN');
      await recordIncomingStockBatch(kodeBarang: b.kode, qty: b.stokAwal, hppSatuan: b.hargaPcs, noPoOrRef: PENANDA_IMPOR, tanggalMillis: DateTime.parse(d.tanggalMulai).millisecondsSinceEpoch);
      for (final tgl in ({...b.masuk.keys, ...b.keluar.keys}.toList()..sort())) {
        final masuk = b.masuk[tgl] ?? 0, keluar = b.keluar[tgl] ?? 0;
        if (masuk > 0) {
          catat(tgl, 'MASUK', masuk, '$REF_STOK_IMPOR (masuk harian)', 'Masuk harian $tgl dari Excel STOCK HARIAN');
          await recordIncomingStockBatch(kodeBarang: b.kode, qty: masuk, hppSatuan: b.hargaPcs, noPoOrRef: PENANDA_IMPOR, tanggalMillis: DateTime.parse(tgl).millisecondsSinceEpoch);
        }
        if (keluar > 0) {
          catat(tgl, 'KELUAR', keluar, _refKeluarImpor, 'Keluar harian $tgl dari Excel STOCK HARIAN', kategoriKeluar: 'PEMAKAIAN_PRODUKSI');
          await consumeStockFifo(b.kode, keluar);
        }
      }
      db.store.products[b.kode] = db.store.products[b.kode]!.copyWith(stockQty: saldo);
      h.barang++;
    }
  }

  /// Nama customer hasil gabung → id. Customer bernama sama yang sudah ada dipakai ulang.
  Map<String, String> _imporCustomer(DataImporIndopack d, PilihanImpor p, HasilImpor h) {
    final ada = {for (final c in db.store.customers.values) c.namaCustomer.trim().toLowerCase(): c.id};
    final out = <String, String>{};
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final nama in {for (final n in d.customer) p.customer[n] ?? n}) {
      final lama = ada[nama.toLowerCase()];
      if (lama != null) {
        out[nama] = lama;
        h.dilewati.add('Customer "$nama" sudah ada, dipakai yang lama.');
        continue;
      }
      var id = '$_idCustomer${_slug(nama)}';
      for (var n = 2; db.store.customers.containsKey(id); n++) {
        id = '$_idCustomer${_slug(nama)}-$n';
      }
      final bisnis = nama.split('(').first.trim();
      db.store.customers[id] = CustomerEntity(id: id, namaCustomer: nama, namaBisnis: bisnis == nama || bisnis.isEmpty ? null : bisnis, createdAt: now);
      out[nama] = id;
      h.customer++;
    }
    return out;
  }

  Future<void> _imporInvoice(DataImporIndopack d, InvoiceImpor i, PilihanImpor p, String customerId, HasilImpor h) async {
    final kunci = _slug(i.nomor);
    final id = '$ID_INVOICE_IMPOR$kunci';
    final items = i.barang.isEmpty
        ? [
            InvoiceItemEntity(
              id: '$_idItem$kunci-1',
              invoiceId: id,
              kodeBarang: '',
              namaBarang: 'Saldo invoice ${i.nomor} (rincian barang tidak ada di Excel)',
              qty: 1,
              hargaSatuan: i.total,
              subtotal: i.total,
              itemType: 'LAINNYA',
              printSablon: 'Polos',
            ),
          ]
        : [
            for (var n = 0; n < i.barang.length; n++)
              InvoiceItemEntity(
                id: '$_idItem$kunci-${n + 1}',
                invoiceId: id,
                no: n + 1,
                kodeBarang: p.tautan[PilihanImpor.kunciBaris(i.nomor, n)] ?? '',
                namaBarang: i.barang[n].nama,
                qty: i.barang[n].qty,
                hargaSatuan: i.barang[n].harga,
                subtotal: i.barang[n].subtotal,
                itemType: i.barang[n].tutup ? 'TUTUP' : 'BODY',
              ),
          ];
    db.store.invoices[id] = InvoiceEntity(
      id: id,
      nomorInvoice: i.nomor,
      tanggal: i.tanggal,
      customerId: customerId,
      subtotal: i.total,
      totalAkhir: i.total,
      remainingAmount: i.sisa,
      statusApproval: 'Disetujui',
      accOwner: true,
      dueDate: i.jatuhTempo == null ? null : DateTime.parse(i.jatuhTempo!).millisecondsSinceEpoch,
      catatan: penandaPembukaan(d.tanggalMulai, StatusPembukaan.dikirim),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    for (final it in items) {
      db.store.invoiceItems[it.id] = it;
    }
    if (i.sudahBayar > 0) {
      // Uangnya sudah ada di saldo awal kas, jadi hanya pembayaran tanpa transaksi kas (tidak dobel).
      db.store.payments['$_idBayar$kunci'] = PaymentEntity(
        id: '$_idBayar$kunci',
        invoiceId: id,
        tanggal: i.tanggalBayar ?? i.tanggal,
        jumlah: i.sudahBayar,
        metode: PENANDA_IMPOR,
        catatan: 'Sudah dibayar sebelum ${d.tanggalMulai} (kolom Sudah Bayar di Excel); uangnya sudah termasuk saldo awal kas.',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
      h.pembayaran++;
    }
    await _terapkanStatus(id, p.status[i.nomor] ?? StatusPembukaan.dikirim);
    h.invoice++;
    h.tugas += db.taskInvoiceRefs.where((r) => r.invoiceId == id).length;
  }

  Future<void> _terapkanStatus(String invoiceId, StatusPembukaan status) async {
    final inv = db.store.invoices[invoiceId]!;
    final dibayar = db.store.payments.values.where((x) => x.invoiceId == invoiceId).fold<double>(0, (a, x) => a + x.jumlah);
    final sisa = math.max(0.0, inv.totalAkhir - dibayar);
    for (final r in db.taskInvoiceRefs.where((r) => r.invoiceId == invoiceId).toList()) {
      db.store.productionTasks.remove(r.taskId);
    }
    db.taskInvoiceRefs.removeWhere((r) => r.invoiceId == invoiceId);
    db.store.invoices[invoiceId] = inv.copyWith(
      catatan: penandaPembukaan(bacaPenanda(inv.catatan)?.tanggal ?? inv.tanggal, status),
      remainingAmount: sisa,
      tanggalKirim: status == StatusPembukaan.dikirim ? inv.tanggal : null,
      statusPesanan: status == StatusPembukaan.diproduksi ? 'Siap Kirim' : statusSetelahBayar('Diproses', sisa: sisa, dibayar: dibayar),
      produksiTanpaDp: false,
    );
    // Belum diproduksi: tugas produksi & reservasi stok seperti pesanan biasa, tanpa menunggu DP.
    if (status == StatusPembukaan.belumProduksi) await izinProduksiTanpaDp(invoiceId, owner: true);
  }

  /// Aktivitas baru sesudah impor pada invoice impor; kalau ada, status pembukaan tidak boleh diubah.
  List<String> _aktivitasBaru(String invoiceId) {
    final tugas = db.taskInvoiceRefs.where((r) => r.invoiceId == invoiceId).map((r) => db.store.productionTasks[r.taskId]).whereType<ProductionTaskEntity>();
    return [
      if (db.store.payments.values.any((x) => x.invoiceId == invoiceId && !x.id.startsWith(_idBayar))) 'sudah ada pembayaran baru',
      if (db.store.suratJalans.values.any((s) => s.invoiceId == invoiceId)) 'sudah ada surat jalan',
      if (tugas.any((t) => t.status != 'Menunggu' || t.qtyJadi > 0)) 'tugas produksinya sudah dikerjakan',
      if (db.store.invoices[invoiceId]?.statusPesanan.toLowerCase() == 'batal') 'invoice sudah dibatalkan',
    ];
  }

  /// Kosong = aksi "Ubah status pembukaan" boleh dipakai.
  List<String> alasanTidakBisaUbahStatus(String invoiceId) {
    final inv = db.store.invoices[invoiceId];
    if (inv == null || !invoiceImpor(inv)) return const ['bukan invoice hasil impor pembukaan'];
    return _aktivitasBaru(invoiceId);
  }

  /// Ganti status kirim invoice impor. [tautan] = id baris invoice → kode barang master (wajib untuk "Belum diproduksi").
  Future<void> ubahStatusPembukaan(String invoiceId, StatusPembukaan status, {Map<String, String> tautan = const {}}) async {
    final alasan = alasanTidakBisaUbahStatus(invoiceId);
    if (alasan.isNotEmpty) throw StateError('Status pembukaan tidak bisa diubah: ${alasan.join(', ')}.');
    final items = db.store.invoiceItems.values.where((i) => i.invoiceId == invoiceId).toList();
    if (status == StatusPembukaan.belumProduksi &&
        items.any((it) => it.itemType == 'LAINNYA' || !db.store.products.containsKey(tautan[it.id] ?? it.kodeBarang))) {
      throw ArgumentError('Pilih barang master untuk setiap baris dulu. Invoice tanpa rincian barang tidak bisa "Belum diproduksi".');
    }
    for (final it in items) {
      final kode = tautan[it.id];
      if (kode != null) db.store.invoiceItems[it.id] = it.copyWith(kodeBarang: kode);
    }
    await _terapkanStatus(invoiceId, status);
    final inv = db.store.invoices[invoiceId]!;
    logActivity(tipe: 'INVOICE', judul: 'Status pembukaan ${inv.nomorInvoice}: ${status.label}', deskripsi: inv.nomorInvoice, refId: invoiceId);
  }

  /// Aktivitas baru di data impor yang menghalangi pembatalan. Kosong = boleh dibatalkan.
  List<String> alasanTidakBisaBatal() {
    final kode = _kodeBarangImpor;
    return [
      for (final inv in db.store.invoices.values.where(invoiceImpor))
        for (final a in _aktivitasBaru(inv.id)) 'Invoice ${inv.nomorInvoice}: $a',
      for (final k in kode)
        if (db.store.products.containsKey(k) && db.stockMovements.any((m) => m.kodeBarang == k && !m.referensi.contains(PENANDA_IMPOR)))
          'Barang ${db.store.products[k]!.namaBarang}: sudah ada mutasi stok baru',
      for (final t in db.store.cashflowTransactions.values)
        if (t.hutangPiutangId?.startsWith(ID_HUTANG_IMPOR) == true) 'Hutang ${db.store.hutangPiutangs[t.hutangPiutangId]?.nomorFaktur ?? t.hutangPiutangId}: sudah ada pembayaran',
    ];
  }

  /// Hapus semua data hasil impor. Stok barang impor dikeluarkan dulu dengan mutasi pembalik (jurnalnya ikut balik),
  /// lalu barangnya dihapus. Customer/supplier impor yang sudah dipakai data lain tetap disimpan.
  Future<void> batalkanImporIndopack({required bool owner}) async {
    if (!owner) throw StateError('Hanya Owner yang boleh membatalkan impor pembukaan.');
    final alasan = alasanTidakBisaBatal();
    if (alasan.isNotEmpty) throw StateError('Impor tidak bisa dibatalkan:\n${alasan.join('\n')}');
    for (final k in _kodeBarangImpor) {
      final p = db.store.products[k];
      if (p == null) continue;
      if (p.stockQty != 0) {
        db.stockMovements.add(StockMovementEntity(
          id: db.nextMovementId(),
          tanggal: Formatters.getCurrentDateTimeStr(),
          kodeBarang: k,
          tipe: 'KELUAR',
          qty: p.stockQty,
          referensi: REF_BATAL_STOK_IMPOR,
          saldoSetelah: 0,
          catatan: 'Impor pembukaan dibatalkan',
          hargaSatuan: p.hargaBeli,
        ));
        if (p.stockQty > 0) await consumeStockFifo(k, p.stockQty);
      }
      db.store.products.remove(k);
    }
    final invoiceIds = db.store.invoices.keys.where((k) => k.startsWith(ID_INVOICE_IMPOR)).toSet();
    for (final r in db.taskInvoiceRefs.where((r) => invoiceIds.contains(r.invoiceId)).toList()) {
      db.store.productionTasks.remove(r.taskId);
    }
    db.taskInvoiceRefs.removeWhere((r) => invoiceIds.contains(r.invoiceId));
    db.store.invoiceItems.removeWhere((_, v) => invoiceIds.contains(v.invoiceId));
    db.store.payments.removeWhere((k, _) => k.startsWith(_idBayar));
    db.store.invoices.removeWhere((k, _) => invoiceIds.contains(k));
    db.store.hutangPiutangs.removeWhere((k, _) => k.startsWith(ID_HUTANG_IMPOR));
    db.store.cashflowTransactions.removeWhere((_, t) => _kasImpor(t));
    final customerDipakai = {for (final i in db.store.invoices.values) i.customerId};
    db.store.customers.removeWhere((k, _) => k.startsWith(_idCustomer) && !customerDipakai.contains(k));
    final supplierDipakai = {for (final x in db.store.hutangPiutangs.values) ?x.pihakId, for (final po in db.store.purchaseOrders.values) po.supplierId};
    db.store.suppliers.removeWhere((k, _) => k.startsWith(_idSupplier) && !supplierDipakai.contains(k));
    logActivity(tipe: 'IMPOR', judul: '$PENANDA_IMPOR dibatalkan', deskripsi: 'Semua data hasil impor pembukaan dihapus');
  }

  void _imporHutang(DataImporIndopack d, HasilImpor h) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final ada = {for (final s in db.store.suppliers.values) s.nama.trim().toLowerCase(): s.id};
    for (final x in d.hutang) {
      var supId = ada[x.supplier.toLowerCase()];
      if (supId == null) {
        supId = '$_idSupplier${_slug(x.supplier)}';
        db.store.suppliers[supId] = SupplierEntity(id: supId, nama: x.supplier, rekening: x.rekening, catatan: PENANDA_IMPOR, createdAt: now);
        ada[x.supplier.toLowerCase()] = supId;
        h.supplier++;
      }
      final id = '$ID_HUTANG_IMPOR${_slug(x.nomor.isEmpty ? '${x.supplier}-${x.tanggal}' : x.nomor)}';
      db.store.hutangPiutangs[id] = HutangPiutangEntity(
        id: id,
        tipe: 'HUTANG',
        pihak: x.supplier,
        pihakId: supId,
        keterangan: '$PENANDA_IMPOR: faktur ${x.nomor}${x.sudahBayar > 0 ? ' (total ${_rp(x.total)}, sudah dibayar ${_rp(x.sudahBayar)})' : ''}',
        nominal: x.sisa,
        tanggal: x.tanggal,
        jatuhTempo: x.jatuhTempo ?? x.tanggal,
        nomorFaktur: x.nomor.isEmpty ? null : x.nomor,
        tanggalFaktur: x.tanggal,
        createdAt: now,
      );
      h.hutang++;
    }
  }

  /// Saldo awal per rekening memakai cara app (transaksi kas "Saldo Awal" ber-id tetap, tersinkron; bukan laba).
  Future<void> _imporKas(DataImporIndopack d, HasilImpor h) async {
    final ada = saldoAwalPerRekening();
    for (final k in d.kas) {
      if (ada.containsKey(k.rekening)) {
        h.dilewati.add('Saldo awal ${k.rekening} sudah ada, tidak diubah.');
        continue;
      }
      await recordManualCashflow(CashflowTransactionEntity(
        id: IndopackRepository.idSaldoAwal(k.rekening),
        tanggal: d.tanggalMulai,
        timestamp: DateTime.now().millisecondsSinceEpoch,
        nominal: k.nominal,
        kategori: KATEGORI_SALDO_AWAL,
        tipe: 'MASUK',
        sumberDana: k.rekening,
        keterangan: '$PENANDA_IMPOR: saldo awal ${k.rekening} (${k.sumber})',
        statusApproval: 'Disetujui',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));
      h.rekening++;
    }
  }

  /// Jurnal invoice: invoice impor memakai jurnal pembukaan, invoice lain tidak berubah.
  List<RencanaJurnal> jurnalInvoiceAtauPembukaan(InvoiceEntity inv, List<RencanaJurnal> biasa) {
    if (!invoiceImpor(inv)) return biasa;
    final bayar = db.store.payments['$_idBayar${inv.id.substring(ID_INVOICE_IMPOR.length)}']?.jumlah ?? 0;
    final keluar = db.stockMovements.any((m) => m.invoiceId == inv.id && m.tipe == 'KELUAR');
    return jurnalInvoicePembukaan(inv, biasa, dibayarPembukaan: bayar, stokKeluarDiApp: keluar);
  }
}
