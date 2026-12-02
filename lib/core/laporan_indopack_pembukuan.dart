// Buku kerja PEMBUKUAN, mengikuti urutan dan susunan sheet file PEMBUKUAN INDOPACK LESTARI.
part of 'laporan_indopack.dart';

bool _sah(CashflowTransactionEntity t) => t.statusApproval != 'Menunggu Persetujuan' && t.statusApproval != 'Ditolak';

/// Saldo kas sebelum tanggal [dari]: jadi baris SALDO AWAL di sheet CASHFLOW.
double saldoKasSebelum(IndopackRepository repo, String dari) => repo.db.store.cashflowTransactions.values
    .where((t) => _sah(t) && normalTanggal(t.tanggal).compareTo(dari) < 0)
    .fold(0.0, (a, t) => a + (t.tipe == 'MASUK' ? t.nominal : -t.nominal));

String _namaPembeli(CustomerEntity? c, String cadangan) =>
    c == null ? cadangan : ((c.namaBisnis ?? '').isEmpty ? c.namaCustomer : '${c.namaBisnis} (${c.namaCustomer})');

List<CashflowTransactionEntity> _kasPeriode(IndopackRepository repo, String dari, String sampai) => repo.db.store.cashflowTransactions.values
    .where((t) => _sah(t) && normalTanggal(t.tanggal).compareTo(dari) >= 0 && normalTanggal(t.tanggal).compareTo(sampai) <= 0)
    .toList()
  ..sort((a, b) {
    final c = normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal));
    return c != 0 ? c : a.timestamp.compareTo(b.timestamp);
  });

/// [logo]: PNG logo Indopack (assets/logo_ipl.png); tanpa logo, tempatnya dibiarkan kosong.
Uint8List buatPembukuanIndopack(IndopackRepository repo, String dari, String sampai,
    {List<int>? logo, List<int>? logoDashboard}) {
  final wb = xls.Workbook();
  final kopLogo = logoDashboard ?? logo;
  final dash = _sheet(wb, 'DASHBOARD')
    ..showGridlines = true
    ..landscape = true
    ..fitToWidth = true;
  final kas = _kasPeriode(repo, dari, sampai);
  final wsKas = _sheet(wb, 'CASHFLOW')
    ..showGridlines = true
    ..freeze(8);
  final wsSummary = _sheet(wb, 'SUMMARY CF');
  // Sheet stok ditulis lebih dulu (urutan sheet tetap): NOTE di CASHFLOW merujuk total nilai stoknya.
  final rStok = _tulisStok(wb, repo, dari, sampai, logoDashboard: kopLogo);
  final nilaiStok = ringkasStokIndopack(repo, dari, sampai).fold(0.0, (a, b) => a + b.sisa * b.produk.hargaBeli);
  final note = _tulisCashflow(wsKas, repo, kas, dari, kopLogo, rStok, nilaiStok);
  final saldo = (note.rTotal, note.saldo);
  _tulisSummaryCf(wsSummary, kas);
  _tulisUangMasuk(_sheet(wb, 'UANG MASUK '), repo, kas, kopLogo);
  _tulisUangKeluar(_sheet(wb, 'UANG KELUAR'), kas);
  final invoice = repo.getAllInvoices().where((i) => i.statusApproval == 'Disetujui' && i.statusPesanan != 'Batal' && normalTanggal(i.tanggal).compareTo(sampai) <= 0).toList()
    ..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));
  final piutang = _tulisPiutang(_sheet(wb, 'PIUTANG'), repo, invoice, dari, sampai, kopLogo);
  final hutang = _tulisHutang(_sheet(wb, 'HUTANG'), repo, sampai, kopLogo);
  final belanjaPeriode = invoice.where((i) => normalTanggal(i.tanggal).compareTo(dari) >= 0).toList();
  _tulisBelanja(_sheet(wb, 'TOTAL BELANJA CUSTOMER'), repo, belanjaPeriode, dari, kopLogo);
  final d = DateTime.parse(dari);
  _tulisRekapInvoice(_sheet(wb, 'IPL-${(d.year % 100).toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}'), repo, invoice, dari);
  _tulisKodeBarang(_sheet(wb, 'Kode Barang'), repo);
  _tulisDashboard(dash, repo, kas, dari, sampai, saldo, piutang, hutang, rStok, note, logoDashboard ?? logo);
  return Uint8List.fromList(wb.saveAsStream());
}

/// Baris-baris CASHFLOW yang dirujuk DASHBOARD.
typedef _NoteKas = ({int rTotal, double saldo, int rAndre, double pemakaian, int rGmei, int rSaving});

/// Sheet CASHFLOW: transaksi, baris TOTAL, lalu bagian NOTE dengan rumus yang sama seperti file Indopack.
/// Isian yang belum dicatat di app (pemakaian Andre, dana GMEI, saldo operasional, gaji, saving) berupa sel kuning kosong.
_NoteKas _tulisCashflow(xls.Worksheet ws, IndopackRepository repo, List<CashflowTransactionEntity> kas, String dari, List<int>? logo, int rStok, double nilaiStok) {
  ws.applyIndoPackBanner(baris: 3, jumlahBaris: 2, kiri: 1, kanan: 6,
      judul: 'CASH FLOW INDOPACK LESTARI ${_bulan(dari)}', logo: logo);
  const kepala = ['KATEGORI', 'TANGGAL', 'KETERANGAN', 'DEBET', 'KREDIT', 'SALDO'];
  for (var i = 0; i < kepala.length; i++) {
    _kepala(ws, 7, i + 1, kepala[i]);
  }
  final saldoAwal = saldoKasSebelum(repo, dari);
  var saldo = saldoAwal;
  _sel(ws, 8, 1, 'SALDO AWAL TGL 05');
  _sel(ws, 8, 2, _tanggalExcel(dari), fmt: _fmtTgl);
  _sel(ws, 8, 3, 'SALDO AWAL TUTUP BUKU', tebal: true);
  _sel(ws, 8, 4, saldo, fmt: _fmtRp, tebal: true);
  _sel(ws, 8, 5, null, fmt: _fmtRp);
  _sel(ws, 8, 6, ('D8+E8', saldo), fmt: _fmtRp);
  for (var i = 0; i < kas.length; i++) {
    final t = kas[i], r = 9 + i, masuk = t.tipe == 'MASUK';
    saldo += masuk ? t.nominal : -t.nominal;
    _sel(ws, r, 1, t.kategori.toUpperCase());
    _sel(ws, r, 2, _tgl(t.tanggal), fmt: _fmtTgl);
    _sel(ws, r, 3, t.keterangan);
    _sel(ws, r, 4, masuk ? t.nominal : null, fmt: _fmtRp);
    _sel(ws, r, 5, masuk ? null : t.nominal, fmt: _fmtRp);
    _sel(ws, r, 6, ('F${r - 1}+D$r-E$r', saldo), fmt: _fmtRp);
  }
  for (final (c, w) in [(1, 21.9), (2, 17.6), (3, 78.0), (4, 32.0), (5, 29.4), (6, 27.4)]) {
    ws.setColumnWidth(c, w);
  }

  // TOTAL: debet ikut saldo awal, jadi F = D - E = saldo akhir.
  final rT = 9 + kas.length;
  final debet = saldoAwal + kas.where((t) => t.tipe == 'MASUK').fold(0.0, (a, t) => a + t.nominal);
  final kredit = kas.where((t) => t.tipe == 'KELUAR').fold(0.0, (a, t) => a + t.nominal);
  _sel(ws, rT, 3, ' TOTAL ', tebal: true, rata: xls.HAlignType.right);
  _sel(ws, rT, 4, ('SUM(D8:D${rT - 1})', debet), tebal: true, fmt: _fmtRp);
  _sel(ws, rT, 5, ('SUM(E8:E${rT - 1})', kredit), tebal: true, fmt: _fmtRp);
  _sel(ws, rT, 6, ('D$rT-E$rT', saldo), tebal: true, fmt: _fmtRp);
  _garisBaris(ws, rT, 1, 6, total: true);

  // Saldo awal bulan setelah transaksi tanggal tutup buku (di file Indopack: setelah deviden dibayar).
  final rTutupBuku = 8 + kas.where((t) => normalTanggal(t.tanggal).compareTo(dari) <= 0).length;
  final saldoTutupBuku = saldoAwal + kas.where((t) => normalTanggal(t.tanggal).compareTo(dari) <= 0).fold(0.0, (a, t) => a + (t.tipe == 'MASUK' ? t.nominal : -t.nominal));

  void label(int r, String teks, {bool tebal = false, bool kolomB = true}) {
    if (kolomB) _sel(ws, r, 2, null); // kolom B ikut bergaris supaya tabel NOTE tertutup B:D
    _sel(ws, r, 3, teks, tebal: tebal);
  }
  void isian(int r) => _sel(ws, r, 4, null, fmt: _fmtRp, latar: _kuning, warna: _biruInput);
  void rumus(int r, String f, double hasil, {String fmt = _fmtRp, bool tebal = false}) => _sel(ws, r, 4, (f, hasil), fmt: fmt, tebal: tebal);

  final rNote = rT + 3;
  _kepalaGabung(ws, rNote, 2, rNote, 4, 'NOTE');
  label(rNote + 1, 'HUTANG/ PEMAKAIAN ANDRE (Transparansi pemakaian karena rekening masih gabung)', tebal: true);
  _sel(ws, rNote + 1, 4, null);
  // Diisi otomatis dari kas kategori "Pemakaian Owner" (tetap ikut daftar kas di atas: uangnya memang keluar
  // dari rekening gabungan). Satu baris kuning kosong di akhir untuk tambahan manual; sisipkan baris di atasnya
  // bila perlu lebih, jumlahnya ikut.
  final pakai = kas.where((t) => t.kategori == KATEGORI_PEMAKAIAN_OWNER).toList();
  final totPakai = pakai.fold(0.0, (a, t) => a + t.nominal);
  final rP = rNote + 2;
  for (final (i, t) in pakai.indexed) {
    _sel(ws, rP + i, 2, _tgl(t.tanggal), fmt: _fmtTgl);
    _sel(ws, rP + i, 3, t.keterangan);
    _sel(ws, rP + i, 4, t.nominal, fmt: _fmtRp);
  }
  final rKosong = rP + pakai.length;
  _sel(ws, rKosong, 2, null, fmt: _fmtTgl, latar: _kuning, warna: _biruInput);
  _sel(ws, rKosong, 3, null, latar: _kuning, warna: _biruInput);
  isian(rKosong);
  final rAndre = rKosong + 1, rGmei = rAndre + 1;
  label(rAndre, 'TOTAL PEMAKAIAN ANDRE ', tebal: true);
  rumus(rAndre, 'SUM(D$rP:D${rAndre - 1})', totPakai, tebal: true);
  _sel(ws, rGmei, 2, null, fmt: _fmtTgl, latar: _kuning, warna: _biruInput);
  label(rGmei, 'Dana Masuk Di rekening GMEI untuk Pelunasan Customer ', kolomB: false);
  isian(rGmei);

  final rIpl = rGmei + 3, rSaldoAwal = rIpl + 2, rKas = rSaldoAwal + 1, rOmset = rKas + 1;
  final rLaba = rOmset + 2, rStock = rLaba + 1, rLabaStock = rStock + 1;
  final rKasAkhir = rLabaStock + 2, rOperasional = rKasAkhir + 1, rGaji = rOperasional + 1, rSisa = rGaji + 1;
  final rDeviden = rSisa + 2, rYudha = rDeviden + 1, rAndreDev = rYudha + 1;
  final rSaving = rAndreDev + 2, rMargin = rSaving + 1, rMarginStock = rMargin + 1, rSavingLalu = rMarginStock + 1, rTotalSaving = rSavingLalu + 1;
  final omset = debet - saldoAwal, laba = saldo - saldoAwal, sisa = saldo;
  label(rIpl, 'Total IPL seharusnya ');
  rumus(rIpl, 'F$rT+D$rAndre+D$rGmei', saldo + totPakai);
  label(rSaldoAwal, 'Saldo Awal Bulan ${_judulBulan(dari)} tgl 06');
  rumus(rSaldoAwal, 'F$rTutupBuku', saldoTutupBuku);
  label(rKas, 'Kas terakhir ');
  rumus(rKas, 'F$rT+D$rGmei', saldo);
  _sel(ws, rKas, 5, 'ini include di rekening GMEI ', garis: false);
  label(rOmset, 'OMSET ');
  rumus(rOmset, 'D$rT-D8', omset);
  label(rLaba, 'Laba Bersih ');
  rumus(rLaba, 'F$rT+D$rGmei-D8', laba);
  label(rStock, 'Stock Barang ');
  rumus(rStock, "'$_namaDashStok'!L$rStok", nilaiStok);
  label(rLabaStock, 'Total laba + stock ');
  rumus(rLabaStock, 'D$rStock+D$rLaba', laba + nilaiStok);
  label(rKasAkhir, 'Kas Akhir ');
  rumus(rKasAkhir, 'D$rKas', saldo);
  label(rOperasional, 'Saldo operasional Awal bulan  per tgl 06');
  isian(rOperasional);
  label(rGaji, 'Gaji Rafka ');
  isian(rGaji);
  label(rSisa, 'Sisa Dana ');
  rumus(rSisa, 'D$rKasAkhir-D$rOperasional-D$rGaji', sisa);
  label(rDeviden, 'Deviden Owner');
  rumus(rDeviden, 'D$rSisa', sisa);
  label(rYudha, 'Yudha ');
  rumus(rYudha, 'D$rDeviden/2', sisa / 2);
  label(rAndreDev, 'Andre ');
  rumus(rAndreDev, '(D$rDeviden/2)-D$rAndre', sisa / 2 - totPakai);
  _sel(ws, rAndreDev, 5, 'dikurangin dengan pemakaian owner ', garis: false);
  label(rSaving, 'Saving Bulan ${_judulBulan(dari)} ');
  isian(rSaving);
  // Rumus asli membagi langsung; IFERROR supaya bulan tanpa omset tidak tampil #DIV/0!.
  label(rMargin, 'Margin Bersih ');
  rumus(rMargin, 'IFERROR(D$rLaba/D$rOmset,0)', omset == 0 ? 0 : laba / omset, fmt: '0.0%');
  label(rMarginStock, 'Margin Bersih + Stock (Margin Potensi)');
  rumus(rMarginStock, 'IFERROR(D$rLabaStock/D$rOmset,0)', omset == 0 ? 0 : (laba + nilaiStok) / omset, fmt: '0.0%');
  // Di file Indopack saving bulan-bulan sebelumnya ditulis sebagai angka di rumus (=4000000+D309); di sini sel isian.
  label(rSavingLalu, 'Saving bulan sebelumnya');
  isian(rSavingLalu);
  label(rTotalSaving, 'Total Saving ');
  rumus(rTotalSaving, 'D$rSavingLalu+D$rSaving', 0);
  for (var r = rNote + 1; r <= rTotalSaving; r++) {
    _garisBaris(ws, r, 2, 4);
  }
  return (rTotal: rT, saldo: saldo, rAndre: rAndre, pemakaian: totPakai, rGmei: rGmei, rSaving: rTotalSaving);
}

/// Nama bulan seperti di file Indopack ("Oktober").
String _judulBulan(String iso) {
  final b = _bulan(iso);
  return b.isEmpty ? b : b[0] + b.substring(1).toLowerCase();
}

/// File Indopack memakai pivot per kategori; di sini rumus SUMIF supaya hasilnya sama tanpa pivot.
void _tulisSummaryCf(xls.Worksheet ws, List<CashflowTransactionEntity> kas) {
  for (final (i, t) in const ['KATEGORI', 'SUM of DEBET', 'SUM of KREDIT'].indexed) {
    _kepala(ws, 1, i + 1, t);
  }
  final kategori = {for (final t in kas) t.kategori.toUpperCase()}.toList()..sort();
  double jumlah(String k, String tipe) => kas.where((t) => t.kategori.toUpperCase() == k && t.tipe == tipe).fold(0.0, (a, t) => a + t.nominal);
  for (var i = 0; i < kategori.length; i++) {
    final r = 2 + i, k = kategori[i];
    _sel(ws, r, 1, k);
    _sel(ws, r, 2, ('SUMIF(CASHFLOW!A:A,A$r,CASHFLOW!D:D)', jumlah(k, 'MASUK')), fmt: _fmtRp);
    _sel(ws, r, 3, ('SUMIF(CASHFLOW!A:A,A$r,CASHFLOW!E:E)', jumlah(k, 'KELUAR')), fmt: _fmtRp);
  }
  ws
    ..setColumnWidth(1, 24)
    ..setColumnWidth(2, 18)
    ..setColumnWidth(3, 18);

  // Grafik PENGELUARAN seperti di file Indopack (di sana gambar tempelan; di sini grafik Excel yang ikut datanya).
  // Sumbernya tabel kecil berisi kategori yang ada pengeluarannya saja, supaya tidak ada irisan 0%.
  final keluar = [for (final k in kategori) if (jumlah(k, 'KELUAR') > 0) k];
  if (keluar.isEmpty) return;
  final r0 = 2 + kategori.length + 2, rAwal = r0 + 1, rAkhir = r0 + keluar.length;
  _kepala(ws, r0, 1, 'PENGELUARAN');
  _kepala(ws, r0, 2, 'Jumlah');
  for (final (i, k) in keluar.indexed) {
    final r = rAwal + i;
    _sel(ws, r, 1, k);
    _sel(ws, r, 2, ('SUMIF(CASHFLOW!A:A,A$r,CASHFLOW!E:E)', jumlah(k, 'KELUAR')), fmt: _fmtRp);
  }
  ws.addPieChart('PENGELUARAN', "'SUMMARY CF'!\$A\$$rAwal:\$A\$$rAkhir", "'SUMMARY CF'!\$B\$$rAwal:\$B\$$rAkhir",
      keluar, [for (final k in keluar) jumlah(k, 'KELUAR')], 1, 5);
}

void _tulisUangMasuk(xls.Worksheet ws, IndopackRepository repo, List<CashflowTransactionEntity> kas, List<int>? logo) {
  final s = repo.db.store;
  ws.applyIndoPackBanner(baris: 1, jumlahBaris: 2, kiri: 1, kanan: 10,
      judul: 'PEMESANAN YANG MASUK ( SESUAI INVOICE YANG DIKELUARKAN)', logo: logo);
  for (final (i, t) in const ['Tanggal', 'No.Invoice', 'Customer', 'Qty Cup', 'Jenis Cup', 'Harga/Cup', 'Total', 'DP Masuk', 'Metode', 'Keterangan'].indexed) {
    _kepala(ws, 3, i + 1, t, latar: 'F4CCCC', warna: _teksGelap);
  }
  final masuk = kas.where((t) => t.tipe == 'MASUK').toList();
  for (var i = 0; i < masuk.length; i++) {
    final t = masuk[i], r = 4 + i, inv = s.invoices[t.invoiceId];
    final cup = inv == null ? const <InvoiceItemEntity>[] : s.invoiceItems.values.where((x) => x.invoiceId == inv.id && x.itemType != 'TUTUP').toList();
    _sel(ws, r, 1, _tgl(t.tanggal), fmt: _fmtTgl);
    _sel(ws, r, 2, inv?.nomorInvoice);
    _sel(ws, r, 3, inv == null ? t.keterangan : _namaPembeli(s.customers[inv.customerId], inv.customerId));
    _sel(ws, r, 4, cup.isEmpty ? null : cup.fold<int>(0, (a, x) => a + x.qty), fmt: _fmtQty);
    _sel(ws, r, 5, cup.firstOrNull?.namaBarang);
    _sel(ws, r, 6, cup.firstOrNull?.hargaSatuan, fmt: _fmtRp);
    _sel(ws, r, 7, t.nominal, fmt: _fmtRp, latar: 'D9EAD3');
    _sel(ws, r, 8, null);
    _sel(ws, r, 9, t.metodePembayaran);
    _sel(ws, r, 10, inv == null ? null : t.keterangan);
  }
  final rT = 4 + masuk.length;
  _sel(ws, rT, 7, (masuk.isEmpty ? '0' : 'SUM(G4:G${rT - 1})', masuk.fold(0.0, (a, t) => a + t.nominal)), fmt: _fmtRp, tebal: true, latar: _abuMuda);
  _sel(ws, rT, 1, 'TOTAL', tebal: true);
  _garisBaris(ws, rT, 1, 10, total: true);
  for (final (c, w) in [(1, 10.0), (2, 22.0), (3, 57.0), (4, 9.0), (5, 22.0), (6, 11.0), (7, 15.0), (8, 12.0), (9, 14.0), (10, 30.0)]) {
    ws.setColumnWidth(c, w);
  }
}

void _tulisUangKeluar(xls.Worksheet ws, List<CashflowTransactionEntity> kas) {
  for (final (i, t) in const ['Tanggal', 'No.Bukti', 'Supplier', 'Kategori', 'Item', 'Qty', 'Jumlah Keluar', 'Metode', 'Keterangan'].indexed) {
    _kepala(ws, 1, i + 1, t, latar: 'FFE599', warna: _teksGelap);
  }
  final keluar = kas.where((t) => t.tipe == 'KELUAR').toList();
  for (var i = 0; i < keluar.length; i++) {
    final t = keluar[i], r = 2 + i;
    _sel(ws, r, 1, _tgl(t.tanggal), fmt: _fmtTgl);
    _sel(ws, r, 2, t.referensiTransaksi);
    _sel(ws, r, 3, t.keterangan);
    _sel(ws, r, 4, t.kategori);
    _sel(ws, r, 5, null);
    _sel(ws, r, 6, null);
    _sel(ws, r, 7, t.nominal, fmt: _fmtRp);
    _sel(ws, r, 8, t.metodePembayaran);
    _sel(ws, r, 9, null);
  }
  final rT = 2 + keluar.length;
  _sel(ws, rT, 7, (keluar.isEmpty ? '0' : 'SUM(G2:G${rT - 1})', keluar.fold(0.0, (a, t) => a + t.nominal)), fmt: _fmtRp, tebal: true, latar: _abuMuda);
  _sel(ws, rT, 1, 'TOTAL', tebal: true);
  _garisBaris(ws, rT, 1, 9, total: true);
  for (final (c, w) in [(1, 10.0), (2, 16.0), (3, 60.1), (4, 18.0), (5, 14.0), (6, 8.0), (7, 15.0), (8, 14.0), (9, 20.0)]) {
    ws.setColumnWidth(c, w);
  }
}

/// Invoice dan tagihan manual (Tagihan lain), supaya sama dengan piutang di app. Mengembalikan (baris total, total sisa).
(int, double) _tulisPiutang(xls.Worksheet ws, IndopackRepository repo, List<InvoiceEntity> invoice, String dari, String sampai, List<int>? logo) {
  final s = repo.db.store;
  ws.applyIndoPackBanner(baris: 3, jumlahBaris: 2, kiri: 1, kanan: 20,
      judul: 'PIUTANG CUSTOMER INDOPACK LESTARI ${_bulan(dari)}', logo: logo);
  for (final (c1, c2, t) in const [(1, 11, 'PIUTANG CUSTOMER'), (12, 17, 'TGL'), (18, 19, 'TOTAL PESANAN')]) {
    _sel(ws, 6, c1, t, tebal: true, rata: xls.HAlignType.center);
    ws.merge(6, c1, 6, c2);
  }
  const kepala = ['Tanggal', 'Customer', 'No.Invoice', 'NO PO', 'Total Tagihan', 'Sudah Bayar', 'Sisa Piutang', 'Jatuh Tempo', 'Status', 'NAMA REKENING', 'WA', 'Pby - 1', 'Pby - 2', 'Pby - 3', 'Pby - 4', 'Pby - 5', 'PELUNASAN', 'BODY CUP', 'TUTUP CUP', 'NOTE'];
  for (var i = 0; i < kepala.length; i++) {
    _kepala(ws, 7, i + 1, kepala[i]);
  }
  var r = 8;
  var tagihan = 0.0, dibayar = 0.0;
  void uang(double total, double sudah) {
    tagihan += total;
    dibayar += sudah;
    _sel(ws, r, 5, total, fmt: _fmtRp);
    _sel(ws, r, 6, sudah, fmt: _fmtRp);
    _sel(ws, r, 7, ('E$r-F$r', total - sudah), fmt: _fmtRp);
    _sel(ws, r, 9, ('IF(F$r>=E$r,"LUNAS",IF(F$r>0,"DP "&TEXT(F$r/E$r,"0%"),"BELUM LUNAS"))', statusPiutang(total, sudah)));
  }

  for (final i in invoice) {
    final c = s.customers[i.customerId];
    final semuaBayar = s.payments.values.where((p) => p.invoiceId == i.id).toList();
    final bayar = semuaBayar.where((p) => normalTanggal(p.tanggal).compareTo(sampai) <= 0).toList()
      ..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));
    // Posisi per tanggal akhir periode: cicilan sesudah [sampai] belum dihitung dibayar.
    final sesudah = semuaBayar.where((p) => normalTanggal(p.tanggal).compareTo(sampai) > 0).fold(0.0, (a, p) => a + p.jumlah);
    final sudah = math.max(0.0, i.totalAkhir - i.remainingAmount - sesudah);
    final barang = s.invoiceItems.values.where((x) => x.invoiceId == i.id).toList();
    final tutup = barang.where((x) => x.itemType == 'TUTUP').fold(0, (a, x) => a + x.qty) + barang.where((x) => x.itemType != 'TUTUP').fold(0, (a, x) => a + x.qtyTutup);
    final body = barang.where((x) => x.itemType != 'TUTUP').fold(0, (a, x) => a + x.qty);
    _sel(ws, r, 1, _tgl(i.tanggal), fmt: _fmtTglPanjang);
    _sel(ws, r, 2, _namaPembeli(c, i.customerId));
    _sel(ws, r, 3, i.nomorInvoice);
    _sel(ws, r, 4, null);
    uang(i.totalAkhir, sudah);
    _sel(ws, r, 8, i.dueDate == null ? null : _tanggalExcel(_iso(DateTime.fromMillisecondsSinceEpoch(i.dueDate!))), fmt: _fmtTglPanjang);
    _sel(ws, r, 10, c?.namaCustomer);
    _sel(ws, r, 11, c?.phone);
    final lunas = i.totalAkhir - sudah <= 0.5;
    final daftar = lunas && bayar.isNotEmpty ? bayar.sublist(0, bayar.length - 1) : bayar;
    for (var k = 0; k < 5; k++) {
      _sel(ws, r, 12 + k, k < daftar.length ? _tgl(daftar[k].tanggal) : null, fmt: _fmtTglPanjang);
    }
    _sel(ws, r, 17, lunas && bayar.isNotEmpty ? _tgl(bayar.last.tanggal) : null, fmt: _fmtTglPanjang);
    _sel(ws, r, 18, body, fmt: _fmtQty);
    _sel(ws, r, 19, tutup, fmt: _fmtQty);
    _sel(ws, r, 20, i.catatan);
    r++;
  }
  final manual = s.hutangPiutangs.values.where((h) => h.tipe == 'PIUTANG' && normalTanggal(h.tanggal).compareTo(sampai) <= 0).toList()
    ..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));
  for (final h in manual) {
    final bayar = s.cashflowTransactions.values
        .where((t) => t.hutangPiutangId == h.id && _sah(t) && normalTanggal(t.tanggal).compareTo(sampai) <= 0)
        .fold(0.0, (a, t) => a + t.nominal);
    _sel(ws, r, 1, _tgl(h.tanggal), fmt: _fmtTglPanjang);
    _sel(ws, r, 2, h.pihak);
    _sel(ws, r, 3, h.nomorFaktur);
    _sel(ws, r, 4, null);
    uang(h.nominal, bayar);
    _sel(ws, r, 8, _tgl(h.jatuhTempo), fmt: _fmtTglPanjang);
    _sel(ws, r, 20, h.keterangan);
    r++;
  }
  final rT = r, ada = rT > 8;
  _sel(ws, rT, 1, 'TOTAL', tebal: true, rata: xls.HAlignType.center);
  ws.merge(rT, 1, rT, 3);
  String jml(String k) => ada ? 'SUM(${k}8:$k${rT - 1})' : '0';
  _sel(ws, rT, 5, (jml('E'), tagihan), tebal: true, fmt: _fmtRp, latar: 'F9CB9C');
  _sel(ws, rT, 6, (jml('F'), dibayar), tebal: true, fmt: _fmtRp, latar: 'F9CB9C');
  _sel(ws, rT, 7, (jml('G'), tagihan - dibayar), tebal: true, fmt: _fmtRp, latar: 'F9CB9C');
  _sel(ws, rT, 9, ('IF(F$rT>=E$rT,"LUNAS",IF(F$rT>0,"DP "&TEXT(F$rT/E$rT,"0%"),"BELUM LUNAS"))', tagihan <= 0 ? 'LUNAS' : statusPiutang(tagihan, dibayar)), tebal: true, latar: '00FF00');
  _garisBaris(ws, rT, 1, 20, total: true);
  // Kolom tanggal Pby-1..PELUNASAN: lebar bawaan Google Sheets cukup, di Excel tampil ##### bila tidak dilebarkan.
  for (final (c, w) in [(1, 12.0), (2, 34.8), (3, 22.0), (5, 14.1), (6, 14.0), (7, 14.0), (8, 12.0), (9, 13.0), (10, 26.9), (11, 15.0), for (var k = 12; k <= 17; k++) (k, 12.0), (18, 14.6), (19, 15.1), (20, 24.0)]) {
    ws.setColumnWidth(c, w);
  }
  return (rT, tagihan - dibayar);
}

/// Mengembalikan (baris total, total sisa).
(int, double) _tulisHutang(xls.Worksheet ws, IndopackRepository repo, String sampai, List<int>? logo) {
  final s = repo.db.store;
  ws.applyIndoPackBanner(baris: 2, jumlahBaris: 2, kiri: 2, kanan: 12,
      judul: 'HUTANG KE SUPLIER', logo: logo);
  const kepala = ['Tanggal', 'Supplier', 'No.Invoice', 'Total Hutang', 'Tgl dibayar', 'Sudah Dibayar', 'Sisa Hutang', 'Jatuh Tempo', 'Status', 'Name Acc', 'Bank Acc'];
  ws.setMinimumRowHeight(6, 26);
  for (var i = 0; i < kepala.length; i++) {
    _kepala(ws, 6, i + 2, kepala[i], latar: '1F3864');
  }
  final hutang = s.hutangPiutangs.values.where((h) => h.tipe == 'HUTANG' && normalTanggal(h.tanggal).compareTo(sampai) <= 0).toList()
    ..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));
  var nominal = 0.0, dibayar = 0.0;
  for (var n = 0; n < hutang.length; n++) {
    final h = hutang[n], r = 7 + n;
    final bayar = s.cashflowTransactions.values.where((t) => t.hutangPiutangId == h.id && _sah(t) && normalTanggal(t.tanggal).compareTo(sampai) <= 0).toList()
      ..sort((a, b) => normalTanggal(a.tanggal).compareTo(normalTanggal(b.tanggal)));
    final sudah = bayar.fold(0.0, (a, t) => a + t.nominal), sisa = h.nominal - sudah;
    nominal += h.nominal;
    dibayar += sudah;
    final sup = s.suppliers[h.pihakId] ?? s.suppliers.values.where((x) => x.nama.toLowerCase() == h.pihak.toLowerCase()).firstOrNull;
    final rek = (sup?.rekening ?? '').trim();
    final lunas = sisa <= 0.5;
    _sel(ws, r, 2, _tgl(h.tanggal), fmt: _fmtTglPanjang);
    _sel(ws, r, 3, h.pihak);
    _sel(ws, r, 4, h.nomorFaktur ?? (h.statusFaktur == 'MENUNGGU' ? 'Menunggu faktur' : null));
    _sel(ws, r, 5, h.nominal, fmt: _fmtRp);
    _sel(ws, r, 6, bayar.isEmpty ? null : _tgl(bayar.last.tanggal), fmt: _fmtTglPanjang);
    _sel(ws, r, 7, sudah, fmt: _fmtRp);
    _sel(ws, r, 8, ('E$r-G$r', sisa), fmt: _fmtRp);
    _sel(ws, r, 9, _tgl(h.jatuhTempo), fmt: _fmtTglPanjang);
    _sel(ws, r, 10, lunas ? 'Done' : (sudah > 0 ? 'Sebagian' : null), tebal: lunas, latar: lunas ? '00FF00' : null);
    _sel(ws, r, 11, sup?.pic);
    _sel(ws, r, 12, rek.isEmpty ? null : rek);
  }
  final rT = 7 + hutang.length;
  String jml(String k) => hutang.isEmpty ? '0' : 'SUM(${k}7:$k${rT - 1})';
  _sel(ws, rT, 5, (jml('E'), nominal), tebal: true, fmt: _fmtRp);
  _sel(ws, rT, 7, (jml('G'), dibayar), tebal: true, fmt: _fmtRp);
  _sel(ws, rT, 8, (jml('H'), nominal - dibayar), tebal: true, fmt: _fmtRp);
  _sel(ws, rT, 1, 'TOTAL', tebal: true, rata: xls.HAlignType.center);
  ws.merge(rT, 1, rT, 4);
  _garisBaris(ws, rT, 1, 12, total: true);
  for (final (c, w) in [(1, 4.0), (2, 12.0), (3, 30.4), (4, 24.0), (5, 14.0), (6, 12.0), (7, 14.0), (8, 14.0), (9, 14.6), (10, 10.0), (11, 24.0), (12, 22.0)]) {
    ws.setColumnWidth(c, w);
  }
  return (rT, nominal - dibayar);
}

void _tulisBelanja(xls.Worksheet ws, IndopackRepository repo, List<InvoiceEntity> invoice, String dari, List<int>? logo) {
  final s = repo.db.store;
  ws.applyIndoPackBanner(baris: 2, jumlahBaris: 2, kiri: 1, kanan: 4,
      judul: 'TOTAL PEMBELIAN CUSTOMER ${_bulanSebelum(dari)} - ${_bulan(dari)}', logo: logo);
  for (final (i, t) in const ['NO', 'NAMA CUSTOMER', 'REPEAT ORDER', 'TOTAL BELANJA'].indexed) {
    _kepala(ws, 4, i + 1, t);
  }
  final belanja = <String, (int, double)>{};
  for (final i in invoice) {
    final n = _namaPembeli(s.customers[i.customerId], i.customerId);
    final a = belanja[n] ?? (0, 0.0);
    belanja[n] = (a.$1 + 1, a.$2 + i.totalAkhir);
  }
  final urut = belanja.entries.toList()..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
  for (var i = 0; i < urut.length; i++) {
    final r = 5 + i;
    _sel(ws, r, 1, i + 1, rata: xls.HAlignType.center);
    _sel(ws, r, 2, urut[i].key);
    _sel(ws, r, 3, urut[i].value.$1, rata: xls.HAlignType.center);
    _sel(ws, r, 4, urut[i].value.$2, fmt: _fmtRp);
  }
  final akhir = 4 + urut.length;
  final totalOrder = urut.fold(0, (a, e) => a + e.value.$1);
  final totalBelanja = urut.fold(0.0, (a, e) => a + e.value.$2);
  _sel(ws, akhir + 1, 1, 'TOTAL', tebal: true, latar: _abuMuda);
  _sel(ws, akhir + 1, 2, null, latar: _abuMuda);
  _sel(ws, akhir + 1, 3, ('SUM(C5:C$akhir)', totalOrder), tebal: true, latar: _abuMuda, rata: xls.HAlignType.center);
  _sel(ws, akhir + 1, 4, ('SUM(D5:D$akhir)', totalBelanja), tebal: true, latar: _abuMuda, fmt: _fmtRp);
  for (final (c, w) in [(1, 6.0), (2, 36.0), (3, 16.0), (4, 24.0)]) {
    ws.setColumnWidth(c, w);
  }
}

/// Rekap invoice periode, seperti sheet IPL-yy-mm: dua baris kepala, jumlah di baris 3, data mulai baris 4.
void _tulisRekapInvoice(xls.Worksheet ws, IndopackRepository repo, List<InvoiceEntity> invoice, String dari) {
  final s = repo.db.store;
  // Warna subkolom membedakan jenis barang seperti pada template IPL.
  void kepala(int r1, int c1, int r2, int c2, String t) => r1 == r2 && c1 == c2 ? _kepala(ws, r1, c1, t) : _kepalaGabung(ws, r1, c1, r2, c2, t);

  kepala(1, 1, 2, 1, 'No');
  kepala(1, 2, 1, 3, 'Invoice (IN/IPL/26/)');
  kepala(2, 2, 2, 2, 'Tanggal');
  kepala(2, 3, 2, 3, 'Nomor');
  kepala(1, 4, 2, 4, 'Nama Toko / Pembeli');
  kepala(1, 5, 2, 5, 'Kode Barang');
  kepala(1, 6, 2, 6, 'Nama Barang');
  kepala(1, 7, 1, 10, 'Jumlah Barang (pcs)');
  for (final (i, (teks, warna)) in const [
    ('CUP', 'B7EFCF'), ('PAPER CUP', 'FFCCFF'),
    ('PAPER BOWL', 'FFF2CB'), ('TUTUP', 'E2EFD9'),
  ].indexed) {
    _kepala(ws, 2, 7 + i, teks, latar: warna, warna: _teksGelap);
  }
  kepala(1, 11, 2, 11, 'Harga (Rp)');
  kepala(1, 12, 2, 12, 'Total (Rp)');
  final periode = invoice.where((i) => normalTanggal(i.tanggal).compareTo(dari) >= 0).toList();
  var r = 4, no = 0;
  var total = 0.0;
  final jumlah = [0, 0, 0, 0];
  for (final i in periode) {
    final barang = s.invoiceItems.values.where((x) => x.invoiceId == i.id).toList()..sort((a, b) => a.no.compareTo(b.no));
    no++;
    for (final (k, x) in barang.indexed) {
      final teks = x.namaBarang.toUpperCase();
      final kolom = x.itemType == 'TUTUP' ? 3 : (teks.contains('BOWL') ? 2 : (teks.contains('PAPER') ? 1 : 0));
      _sel(ws, r, 1, k == 0 ? no : null);
      _sel(ws, r, 2, k == 0 ? _tgl(i.tanggal) : null, fmt: _fmtTglPanjang);
      _sel(ws, r, 3, k == 0 ? i.nomorInvoice : null);
      _sel(ws, r, 4, k == 0 ? _namaPembeli(s.customers[i.customerId], i.customerId) : null);
      _sel(ws, r, 5, x.kodeBarang);
      _sel(ws, r, 6, x.namaBarang);
      for (var q = 0; q < 4; q++) {
        _sel(ws, r, 7 + q, q == kolom ? x.qty : null, fmt: _fmtQty);
      }
      jumlah[kolom] += x.qty;
      _sel(ws, r, 11, x.hargaSatuan, fmt: _fmtQty);
      _sel(ws, r, 12, ('(G$r+H$r+I$r+J$r)*K$r', x.qty * x.hargaSatuan), fmt: _fmtQty, tebal: true);
      total += x.qty * x.hargaSatuan;
      r++;
    }
  }
  final rT = r;
  String jml(int c) => rT > 4 ? 'SUM(${_kol(c)}4:${_kol(c)}${rT - 1})' : '0';
  for (final (r, label) in [(3, 'JUMLAH'), (rT, 'TOTAL')]) {
    for (final c in [1, 2, 3, 4, 5, 6, 11]) {
      _sel(ws, r, c, c == 1 ? label : null, tebal: true, rata: xls.HAlignType.center, latar: _abuMuda);
    }
    ws.merge(r, 1, r, 6);
    for (var q = 0; q < 4; q++) {
      _sel(ws, r, 7 + q, (jml(7 + q), jumlah[q]), tebal: true, latar: _abuMuda, fmt: _fmtQty);
    }
    _sel(ws, r, 12, (jml(12), total), tebal: true, latar: _abuMuda, fmt: _fmtQty);
  }
  ws.freeze(4, 5);
  for (final (c, w) in [(1, 8.0), (2, 13.8), (3, 22.0), (4, 30.1), (5, 24.0), (6, 20.1), (7, 13.8), (8, 13.8), (9, 13.8), (10, 13.8), (11, 11.2), (12, 17.8)]) {
    ws.setColumnWidth(c, w);
  }
}

void _tulisKodeBarang(xls.Worksheet ws, IndopackRepository repo) {
  for (final (i, t) in const ['NO', 'KODE BARANG', 'NAMA BARANG'].indexed) {
    _sel(ws, 1, i + 1, t, tebal: true);
  }
  final semua = repo.getAllProducts()..sort((a, b) => a.kodeBarang.compareTo(b.kodeBarang));
  for (var i = 0; i < semua.length; i++) {
    _sel(ws, 2 + i, 1, i + 1);
    _sel(ws, 2 + i, 2, semua[i].kodeBarang);
    _sel(ws, 2 + i, 3, semua[i].namaBarang);
  }
  ws
    ..setColumnWidth(1, 7.8)
    ..setColumnWidth(2, 26)
    ..setColumnWidth(3, 34);
}

/// Baris mengikuti DASHBOARD Indopack. Bedanya satu: Total IPL tidak ikut menjumlahkan hutang, karena di file
/// aslinya hutang dijumlahkan lalu dikurangkan lagi sehingga nilai bersihnya tidak berkurang sama sekali.
void _tulisDashboard(xls.Worksheet ws, IndopackRepository repo, List<CashflowTransactionEntity> kas, String dari, String sampai, (int, double) saldo,
    (int, double) piutang, (int, double) hutang, int rStok, _NoteKas note, List<int>? logo) {
  final stok = ringkasStokIndopack(repo, dari, sampai);
  final nilaiStok = stok.fold(0.0, (a, b) => a + b.sisa * b.produk.hargaBeli);
  final pcs = stok.fold(0, (a, b) => a + b.sisa);
  final rekening = {for (final t in kas) (t.sumberDana ?? '').trim()}..remove('');
  _kopDashboard(ws, 5, 'DASHBOARD INDOPACK LESTARI ${_bulan(dari)}', logo);
  _sel(ws, 7, 2, 'DASHBOARD KEUANGAN INDOPACK LESTARI',
      tebal: true, latar: 'FDF2F4', warna: _merahDashboard, garis: false, rata: xls.HAlignType.center);
  ws.merge(7, 2, 7, 5);

  void sel(int r, int c, Object? nilai, String fill, String warna, {
    bool tebal = false, double ukuran = 10, bool angka = false,
    bool header = false,
  }) {
    final rata = header ? xls.HAlignType.center
        : angka ? xls.HAlignType.right : xls.HAlignType.left;
    _sel(ws, r, c, nilai, tebal: tebal, latar: fill, warna: warna, ukuran: ukuran,
        fmt: angka ? _rupiahDashboard : null, lipat: !angka, garis: false, rata: rata);
    _gayaSelDashboard(ws, r, c, teks: !angka && !header);
  }

  ws.setRowHeight(9, 28);
  for (final (i, t) in const ['Keterangan', 'Jumlah', 'Catatan / Status', 'Rekening'].indexed) {
    sel(9, i + 2, t, _merahTabelIndopack, _putih, tebal: true, ukuran: 10.5, header: true);
    ws.getRangeByIndex(9, i + 2).cellStyle.borderBottom = xls.LineStyle.medium;
  }
  final diperbarui = 'Update sampai ${_tglBaca(sampai)}';
  void baris(int r, String label, Object nilai, String ket, {String? rek}) {
    final fill = r.isEven ? _putih : 'F9FAFB';
    ws.setRowHeight(r, r == 16 ? 34 : 24);
    sel(r, 2, label, fill, '111827');
    sel(r, 3, nilai, fill, '111827', angka: true);
    sel(r, 4, ket, fill, '111827');
    sel(r, 5, rek, fill, '111827');
  }

  baris(10, 'Saldo Real time Cash Flow', ('CASHFLOW!F${saldo.$1}', saldo.$2), diperbarui, rek: rekening.isEmpty ? null : rekening.join(', '));
  baris(11, 'Total Piutang', ('PIUTANG!G${piutang.$1}', piutang.$2), diperbarui);
  baris(12, 'Total Hutang', ('HUTANG!H${hutang.$1}', hutang.$2), diperbarui);
  baris(13, 'Nilai Stok Cup ( ${_ribuan(pcs)} pcs for all item)', ("'$_namaDashStok'!L$rStok", nilaiStok), diperbarui);
  // Sama dengan file Indopack: tiga baris ini mengambil angka dari bagian NOTE di sheet CASHFLOW.
  const isiDiNote = 'Isi di sheet CASHFLOW bagian NOTE';
  baris(14, 'Saving', ('CASHFLOW!D${note.rSaving}', 0), isiDiNote);
  baris(15, 'Andre - Pinjaman Owner / Saldo terpakai', ('CASHFLOW!D${note.rAndre}', note.pemakaian), 'Dari kas kategori Pemakaian Owner');
  baris(16, 'Uang masuk di rekening GMEI atas pelunasan Customer - (PPN + PPH 1,5%)', ('CASHFLOW!D${note.rGmei}', 0), isiDiNote);
  final total = saldo.$2 + piutang.$2 + nilaiStok + note.pemakaian;
  void totalBaris(int r, String label, Object nilai, String fill, String warna,
      {double ukuran = 10.5}) {
    for (final (i, isi) in [label, nilai, null, null].indexed) {
      sel(r, i + 2, isi, fill, warna, tebal: true, ukuran: ukuran, angka: i == 1);
    }
  }

  totalBaris(17, 'Total IPL', ('C10+C11+C13+C14+C15+C16', total), '1F3864', _putih);
  totalBaris(18, 'TOTAL /NETT ( SETELAH DIKURANGI HUTANG)', ('C17-C12', total - hutang.$2),
      '1F3864', _putih);
  for (var c = 2; c <= 5; c++) {
    ws.getRangeByIndex(17, c).cellStyle
      ..borderTop = xls.LineStyle.thin
      ..borderBottom = xls.LineStyle.thin;
    ws.getRangeByIndex(18, c).cellStyle
      ..borderTop = xls.LineStyle.thin
      ..borderBottom = xls.LineStyle.medium;
  }
  ws.setRowHeight(17, 28);
  ws.setRowHeight(18, 28);
  ws.setRowHeight(20, 30);
  totalBaris(20, 'SALDO ${_bulan(dari)} IPL + Pemakaian owner + rek GMEI - (DILUAR PIUTANG + STOCK)',
      ('C10+C15+C16', saldo.$2 + note.pemakaian), 'DCFCE7', '166534', ukuran: 11);
  // Pie komposisi Total IPL di B21, dengan referensi dan cache chart yang sama.
  // Hanya pos yang ikut Total IPL (hutang tidak) dan yang bernilai,
  // supaya label 0% tidak menumpuk di atas judul.
  final irisan = [
    for (final (r, label, nilai) in [(10, 'Saldo Cash Flow', saldo.$2), (11, 'Total Piutang', piutang.$2), (13, 'Nilai Stok Cup', nilaiStok), (15, 'Pemakaian Owner', note.pemakaian)])
      if (nilai.abs() >= 1) (r, label, nilai),
  ];
  if (irisan.isNotEmpty) {
    String ref(String kol) => '(${irisan.map((x) => 'DASHBOARD!\$$kol\$${x.$1}').join(',')})';
    const warnaPos = {10: '16A34A', 11: '1E3A5F', 13: _merahDashboard, 15: 'D97706'};
    ws.addPieChart('KOMPOSISI TOTAL IPL', ref('B'), ref('C'), [for (final x in irisan) x.$2],
        [for (final x in irisan) x.$3], 21, 2,
        lebar: 1050, tinggi: 310, palet: [for (final x in irisan) warnaPos[x.$1]!]);
  }
  for (final (c, w) in [(1, 2.0), (2, 48.0), (3, 37.6), (4, 31.6), (5, 30.0)]) {
    ws.setColumnWidth(c, w);
  }
}

String _ribuan(int n) => n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');

String _tglBaca(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}
