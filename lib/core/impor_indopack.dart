// Impor pembukaan dari dua file Excel Indopack (PEMBUKUAN + STOCK CUP), cara Odoo: hanya posisi awal per
// tanggal mulai dan transaksi yang masih terbuka, bukan seluruh riwayat. Tabel dicari lewat judul kolom.
// ignore_for_file: constant_identifier_names
import 'xlsx.dart';

const PENANDA_IMPOR = 'Impor pembukaan';
const REKENING_UTAMA_IMPOR = 'BCA Andriansyah';
const REKENING_SAVING_IMPOR = 'Mandiri Yudha';
const REKENING_GMEI_IMPOR = 'BNI GMEI';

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

String _rp(double v) => 'Rp ${v.round()}';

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
      _cekBarisTotal(d, 'PIUTANG', bacaAngka(_sel(r, k['SISA PIUTANG'])), jumlahSisa);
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
