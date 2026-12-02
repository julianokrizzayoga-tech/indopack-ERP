// ignore_for_file: constant_identifier_names
// Akuntansi (Flutter) — 1:1 port dari com.gudangku.admin.data.repository.Akuntansi.kt.
// Jurnal double-entry permanen ala Odoo dengan jurnal pembalik, tutup buku (lock date),
// analitik biaya per pesanan, dan penyusutan garis lurus bulanan.
import 'entities.dart';
import 'jadwal_produksi.dart';
import 'rupiah.dart';
export 'rupiah.dart';

const String kategoriTransferInternal = 'Transfer Internal';
const String kategoriSaldoAwal = 'Saldo Awal';
final RegExp _saldoAwalAkunRe = RegExp(r'saldo\s*awal|opening\s*balance|saldo_awal', caseSensitive: false);
bool _isSaldoAwalTx(CashflowTransactionEntity tx) =>
    tx.kategori == kategoriSaldoAwal || _saldoAwalAkunRe.hasMatch('${tx.kategori} ${tx.keterangan}');
const String kategoriOngkirKirim = 'Ongkir Pengiriman';
const List<String> prefixKreditCustomer = [
  'HTG-RETUR-',
  'HTG-LEBIH-',
  'HTG-TOLAK-',
];
/// Awalan id dokumen retur ke supplier; jurnalnya Utang Usaha / Pembelian belum ditagih.
const String prefixHutangReturSupplier = 'HTG-RETURSUP-';
/// Awalan id piutang ke supplier dari retur; jurnalnya Piutang lain / Pembelian belum ditagih.
const String prefixPiutangReturSupplier = 'PTG-RETURSUP-';
/// Hutang hasil impor pembukaan (impor_indopack.dart): saldo awal, lawannya Ekuitas Saldo Awal.
const String prefixHutangPembukaan = 'IMP-HTG-';

/// Mutasi pembalik stok saat impor pembukaan dibatalkan: Ekuitas Saldo Awal lawan Persediaan.
const String refBatalStokPembukaan = 'Batal Impor pembukaan';
const String kunciTutupBuku = 'TUTUP-BUKU';
const String KUNCI_TUTUP_BUKU = kunciTutupBuku;
const double batasAset = 500000.0;
const double BATAS_ASET = batasAset;

class Akun {
  static const String KAS = '1100';
  static const String PIUTANG_USAHA = '1200';
  static const String PIUTANG_LAIN = '1210';
  static const String PERSEDIAAN = '1300';
  static const String ASET_TETAP = '1400';
  static const String PPN_MASUKAN = '1500';
  static const String AKUMULASI_PENYUSUTAN = '1410';
  static const String UTANG_USAHA = '2100';
  static const String PEMBELIAN_BELUM_DITAGIH = '2150';
  static const String KREDIT_CUSTOMER = '2200';
  static const String PPN_KELUARAN = '2300';
  static const String MODAL_DISETOR = '3100';
  static const String PRIVE = '3200';
  static const String EKUITAS_SALDO_AWAL = '3300';
  static const String PENJUALAN = '4100';
  static const String PENDAPATAN_LAIN = '4200';
  static const String HPP = '5100';
  static const String JASA_SABLON = '5200';
  static const String KERUGIAN_PERSEDIAAN = '5300';
  static const String ONGKIR_KIRIM = '6100';
  static const String FEE_MARKETING = '6200';
  static const String BIAYA_OPERASIONAL = '6300';
  static const String PENYUSUTAN = '6400';
  // Kelompok beban (Odoo: akun beban per jenis), dipakai mulai [MULAI_KELOMPOK_BEBAN].
  static const String BEBAN_PRODUKSI = '6500';
  static const String BEBAN_PENJUALAN = '6600';
  static const String BEBAN_UMUM = '6700';
  static const String BEBAN_LAIN = '6900';

  static const Map<String, String> NAMA = {
    KAS: 'Kas & Bank',
    PIUTANG_USAHA: 'Piutang Usaha',
    PIUTANG_LAIN: 'Piutang Lain-lain',
    PERSEDIAAN: 'Persediaan',
    ASET_TETAP: 'Aset Tetap',
    PPN_MASUKAN: 'PPN Masukan',
    AKUMULASI_PENYUSUTAN: 'Akumulasi Penyusutan',
    UTANG_USAHA: 'Utang Usaha',
    PEMBELIAN_BELUM_DITAGIH: 'Pembelian Belum Ditagih (kliring)',
    KREDIT_CUSTOMER: 'Kredit / Titipan Customer',
    PPN_KELUARAN: 'PPN Keluaran',
    MODAL_DISETOR: 'Modal Disetor',
    PRIVE: 'Pengembalian Modal / Bagi Hasil',
    EKUITAS_SALDO_AWAL: 'Ekuitas Saldo Awal',
    PENJUALAN: 'Penjualan',
    PENDAPATAN_LAIN: 'Pendapatan Lain-lain',
    HPP: 'Harga Pokok Penjualan',
    JASA_SABLON: 'Jasa Sablon',
    KERUGIAN_PERSEDIAAN: 'Kerugian Persediaan (scrap/reject/opname)',
    ONGKIR_KIRIM: 'Ongkir Pengiriman',
    FEE_MARKETING: 'Fee Marketing',
    BIAYA_OPERASIONAL: 'Biaya Operasional',
    PENYUSUTAN: 'Beban Penyusutan',
    BEBAN_PRODUKSI: 'Beban Produksi',
    BEBAN_PENJUALAN: 'Beban Penjualan',
    BEBAN_UMUM: 'Beban Umum & Administrasi',
    BEBAN_LAIN: 'Beban Lain-lain',
  };
}

class BarisJurnal {
  final String akun;
  final double debit;
  final double kredit;
  final String? pesanan;

  const BarisJurnal(this.akun, this.debit, this.kredit, [this.pesanan]);
}

class RencanaJurnal {
  final String kunci;
  final String tanggal;
  final String referensi;
  final String keterangan;
  final List<BarisJurnal> baris;

  const RencanaJurnal({
    required this.kunci,
    required this.tanggal,
    required this.referensi,
    required this.keterangan,
    required this.baris,
  });

  RencanaJurnal copyWith({
    String? kunci,
    String? tanggal,
    String? referensi,
    String? keterangan,
    List<BarisJurnal>? baris,
  }) =>
      RencanaJurnal(
        kunci: kunci ?? this.kunci,
        tanggal: tanggal ?? this.tanggal,
        referensi: referensi ?? this.referensi,
        keterangan: keterangan ?? this.keterangan,
        baris: baris ?? this.baris,
      );
}

double bulatAkun(double v) => keRupiah(v).toDouble();

String _takeStr(String s, int maxLen) =>
    s.length <= maxLen ? s : s.substring(0, maxLen);

/// "2026-10-05", "2026-10-05 14:30" dan "05/10/2026" -> "2026-10-05".
String normalTanggal(String s) {
  final t = s.trim();
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(t);
  if (iso != null) return iso.group(0)!;
  final dmy = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(t);
  if (dmy != null) {
    final d = dmy.group(1)!.padLeft(2, '0');
    final mo = dmy.group(2)!.padLeft(2, '0');
    final y = dmy.group(3)!;
    return '$y-$mo-$d';
  }
  return t;
}

RencanaJurnal? jurnalDua(
  String kunci,
  String tanggal,
  String referensi,
  String keterangan,
  String akunDebit,
  String akunKredit,
  double nilai, [
  String? pesanan,
]) {
  final n = bulatAkun(nilai);
  if (n.abs() < 0.01) return null;
  final d = n > 0 ? akunDebit : akunKredit;
  final k = n > 0 ? akunKredit : akunDebit;
  final absVal = n.abs();
  return RencanaJurnal(
    kunci: kunci,
    tanggal: normalTanggal(tanggal),
    referensi: referensi,
    keterangan: keterangan,
    baris: [
      BarisJurnal(d, absVal, 0.0, pesanan),
      BarisJurnal(k, 0.0, absVal, pesanan),
    ],
  );
}

/// Pisahkan [ppn] dari baris [akun] ke [akunPpn] (Odoo: baris pajak terpisah). Tanpa PPN jurnal tidak berubah.
RencanaJurnal? pisahPpn(RencanaJurnal? j, String akun, String akunPpn, double ppn) {
  final p = bulatAkun(ppn);
  if (j == null || p <= 0) return j;
  return j.copyWith(baris: [
    for (final b in j.baris)
      if (b.akun != akun)
        b
      else ...[
        BarisJurnal(b.akun, b.debit > 0 ? b.debit - p : 0.0, b.kredit > 0 ? b.kredit - p : 0.0, b.pesanan),
        BarisJurnal(akunPpn, b.debit > 0 ? p : 0.0, b.kredit > 0 ? p : 0.0, b.pesanan),
      ],
  ]);
}

const Set<String> _statusBelumSah = {
  'Menunggu Persetujuan',
  'Ditolak',
  'PENDING',
  'REJECTED',
  'Draft',
};

List<RencanaJurnal> jurnalInvoice(
  InvoiceEntity inv,
  List<InvoiceItemEntity> items, {
  double biayaTutupBundling = 0.0,
  required double Function(String kodeBarang) hargaBeli,
  List<SuratJalanEntity> kiriman = const [],
}) {
  if (inv.statusApproval != 'Disetujui' ||
      inv.statusPesanan.toLowerCase() == 'batal') {
    return const [];
  }
  // Kirim sebagian (Odoo: invoice per delivered qty): penjualan & HPP diakui per surat jalan, sebanding nilainya.
  if (kiriman.isNotEmpty) {
    final out = <RencanaJurnal>[];
    for (final sj in kiriman) {
      final nilai = sj.nilaiKirim ?? 0.0;
      if (nilai <= 0) continue;
      final ppn = inv.totalAkhir > 0 ? (inv.ppnNominal * nilai / inv.totalAkhir).roundToDouble() : 0.0;
      final j1 = pisahPpn(
        jurnalDua('INV-${inv.id}-${sj.id}', sj.tanggal, inv.nomorInvoice, 'Penjualan ${inv.nomorInvoice} (${sj.nomorSuratJalan})',
            Akun.PIUTANG_USAHA, Akun.PENJUALAN, nilai, inv.id),
        Akun.PENJUALAN,
        Akun.PPN_KELUARAN,
        ppn,
      );
      final j2 = jurnalDua('HPP-${inv.id}-${sj.id}', sj.tanggal, inv.nomorInvoice, 'HPP ${inv.nomorInvoice} (${sj.nomorSuratJalan})',
          Akun.HPP, Akun.PERSEDIAAN, sj.hppKirim ?? 0.0, inv.id);
      out.addAll([?j1, ?j2]);
    }
    return out;
  }
  final tanggal = inv.tanggalKirim;
  if (tanggal == null) return const [];
  var hpp = biayaTutupBundling;
  for (final it in items) {
    final modalUnit = it.hppFifoPerPcs > 0.0
        ? it.hppFifoPerPcs
        : (it.modalCup > 0.0 ? it.modalCup : hargaBeli(it.kodeBarang));
    hpp += it.qty * modalUnit;
  }
  final j1 = pisahPpn(
    jurnalDua(
      'INV-${inv.id}',
      tanggal,
      inv.nomorInvoice,
      'Penjualan ${inv.nomorInvoice}',
      Akun.PIUTANG_USAHA,
      Akun.PENJUALAN,
      inv.totalAkhir,
      inv.id,
    ),
    Akun.PENJUALAN,
    Akun.PPN_KELUARAN,
    inv.ppnNominal,
  );
  final j2 = jurnalDua(
    'HPP-${inv.id}',
    tanggal,
    inv.nomorInvoice,
    'HPP ${inv.nomorInvoice}',
    Akun.HPP,
    Akun.PERSEDIAAN,
    hpp,
    inv.id,
  );
  return [
    ?j1,
    ?j2,
  ];
}

String akunHutangPiutang(HutangPiutangEntity hp) {
  if (hp.id.startsWith('HTG-RETURSUP-')) {
    return Akun.UTANG_USAHA;
  }
  if (prefixKreditCustomer.any((p) => hp.id.startsWith(p))) {
    return Akun.KREDIT_CUSTOMER;
  }
  if (hp.tipe == 'HUTANG') return Akun.UTANG_USAHA;
  return Akun.PIUTANG_LAIN;
}

RencanaJurnal? jurnalHutangPiutang(HutangPiutangEntity hp, [String? pesanan]) {
  String debit;
  String kredit;
  if (hp.id.startsWith('HTG-SABLON-')) {
    debit = Akun.JASA_SABLON;
    kredit = Akun.UTANG_USAHA;
  } else if (hp.id.startsWith('HTG-FEE-')) {
    debit = Akun.FEE_MARKETING;
    kredit = Akun.UTANG_USAHA;
  } else if (hp.id.startsWith('PTG-FEE-')) {
    debit = Akun.PIUTANG_LAIN;
    kredit = Akun.FEE_MARKETING;
  } else if (hp.id.startsWith('PTG-ONGKIR-')) {
    // Ongkir ditagihkan ke customer: penggantian biaya, mengurangi beban ongkir.
    debit = Akun.PIUTANG_LAIN;
    kredit = Akun.ONGKIR_KIRIM;
  } else if (hp.id.startsWith('PTG-RETURSUP-')) {
    // Retur ke supplier melebihi hutangnya (lihat retur_supplier.dart): tagihan balik ke supplier.
    debit = Akun.PIUTANG_LAIN;
    kredit = Akun.PEMBELIAN_BELUM_DITAGIH;
  } else if (hp.id.startsWith('HTG-RETURSUP-')) {
    debit = Akun.PEMBELIAN_BELUM_DITAGIH;
    kredit = Akun.UTANG_USAHA;
  } else if (hp.id.startsWith('PTG-KASBON-')) {
    // Kasbon sudah dijurnal dari kas keluarnya (Piutang lain / Kas).
    return null;
  } else if (prefixKreditCustomer.any((p) => hp.id.startsWith(p))) {
    debit = Akun.PIUTANG_USAHA;
    kredit = Akun.KREDIT_CUSTOMER;
  } else if (hp.id.startsWith(prefixHutangPembukaan)) {
    debit = Akun.EKUITAS_SALDO_AWAL;
    kredit = Akun.UTANG_USAHA;
  } else if (hp.statusFaktur != null ||
      hp.poId != null ||
      hp.id.startsWith('HTG-PO-') ||
      hp.id.startsWith('HTG-RETUR-')) {
    debit = Akun.PEMBELIAN_BELUM_DITAGIH;
    kredit = Akun.UTANG_USAHA;
  } else if (hp.tipe == 'HUTANG') {
    debit = Akun.BIAYA_OPERASIONAL;
    kredit = Akun.UTANG_USAHA;
  } else {
    debit = Akun.PIUTANG_LAIN;
    kredit = Akun.PENDAPATAN_LAIN;
  }
  return pisahPpn(jurnalDua(
    'HP-${hp.id}',
    hp.tanggal,
    hp.id,
    _takeStr('${hp.pihak}: ${hp.keterangan}', 160),
    debit,
    kredit,
    hp.nominal,
    pesanan,
  ), debit, Akun.PPN_MASUKAN, hp.ppn);
}

/// Kelompok beban → akun. "Operasional" tetap di akun lama 6300.
const Map<String, String> KELOMPOK_BEBAN = {
  'Produksi': Akun.BEBAN_PRODUKSI,
  'Operasional': Akun.BIAYA_OPERASIONAL,
  'Penjualan': Akun.BEBAN_PENJUALAN,
  'Umum & Administrasi': Akun.BEBAN_UMUM,
  'Lain-lain': Akun.BEBAN_LAIN,
};

/// Akun beban per kelompok dipakai untuk transaksi mulai tanggal ini. Transaksi sebelumnya tetap di 6300,
/// supaya jurnal yang sudah diposting tidak dibalik massal.
const String MULAI_KELOMPOK_BEBAN = '2026-11-01';

/// Beban rutin bulanan (Odoo: recurring entries): gaji, sewa, listrik. [hari] = tanggal jatuh tempo tiap bulan.
class BebanRutin {
  const BebanRutin(this.nama, this.kategori, this.nominal, this.hari);
  final String nama, kategori;
  final double nominal;
  final int hari;

  String get teks => '$nama|$kategori|${nominal.round()}|$hari';
}

List<BebanRutin> bacaBebanRutin(String? teks) => [
      for (final baris in (teks ?? '').split('\n'))
        if (baris.split('|') case [final nama, final kat, final nom, final hari] when nama.trim().isNotEmpty)
          BebanRutin(nama.trim(), kat.trim(), double.tryParse(nom.trim()) ?? 0, (int.tryParse(hari.trim()) ?? 1).clamp(1, 31)),
    ];

String tulisBebanRutin(List<BebanRutin> l) => l.map((b) => b.teks).join('\n');

/// Referensi kas beban rutin satu bulan ("yyyy-MM"), supaya tidak tercatat dua kali.
String refBebanRutin(BebanRutin b, String bulan) => 'RUTIN-$bulan-${b.nama}';

/// Anggaran beban per bulan per akun (Odoo: budget), "kodeAkun=nominal" per baris.
Map<String, double> bacaAnggaran(String? teks) => {
      for (final baris in (teks ?? '').split('\n'))
        if (baris.split('=') case [final akun, final nom] when (double.tryParse(nom.trim()) ?? 0) > 0) akun.trim(): double.parse(nom.trim()),
    };

String tulisAnggaran(Map<String, double> m) => [for (final e in m.entries) if (e.value > 0) '${e.key}=${e.value.round()}'].join('\n');

const String KATEGORI_BEBAN_BAWAAN = 'Tinta & bahan=Produksi\n'
    'Bahan kemas=Produksi\n'
    'Listrik=Produksi\n'
    'Perawatan mesin=Produksi\n'
    'Operasional=Operasional\n'
    'Bensin & ongkir=Operasional\n'
    'Gaji=Umum & Administrasi\n'
    'Sewa=Umum & Administrasi\n'
    'ATK & administrasi=Umum & Administrasi\n'
    'Internet & pulsa=Umum & Administrasi\n'
    'Marketing & iklan=Penjualan\n'
    'Komisi sales=Penjualan\n'
    'Biaya bank=Lain-lain\n'
    'Lainnya=Lain-lain';

/// "Nama=Kelompok" per baris → urutan tetap. Teks kosong = bawaan.
Map<String, String> bacaKategoriBeban(String? teks) {
  final sumber = (teks ?? '').trim().isEmpty ? KATEGORI_BEBAN_BAWAAN : teks!;
  final hasil = <String, String>{};
  for (final baris in sumber.split('\n')) {
    final i = baris.lastIndexOf('=');
    if (i <= 0) continue;
    final nama = baris.substring(0, i).trim(), kel = baris.substring(i + 1).trim();
    if (nama.isEmpty) continue;
    hasil[nama] = KELOMPOK_BEBAN.containsKey(kel) ? kel : 'Lain-lain';
  }
  return hasil;
}

String tulisKategoriBeban(Map<String, String> m) => [for (final e in m.entries) '${e.key}=${e.value}'].join('\n');

/// Akun beban untuk kategori kas keluar biasa.
String akunBeban(CashflowTransactionEntity tx, Map<String, String>? kelompok) {
  if (kelompok == null || normalTanggal(tx.tanggal).compareTo(MULAI_KELOMPOK_BEBAN) < 0) return Akun.BIAYA_OPERASIONAL;
  return KELOMPOK_BEBAN[kelompok[tx.kategori]] ?? Akun.BIAYA_OPERASIONAL;
}

double _ekstrakPotongKasbon(String ket) {
  final m = RegExp(r'potong kasbon\s*[−-]?\s*(?:Rp\s*)?([0-9.,]+)', caseSensitive: false).firstMatch(ket);
  if (m == null) return 0.0;
  final raw = m.group(1)!.replaceAll('.', '').replaceAll(',', '.');
  return double.tryParse(raw) ?? 0.0;
}

RencanaJurnal? jurnalKas(
  CashflowTransactionEntity tx,
  HutangPiutangEntity? hp, [
  String? pesanan,
  Map<String, String>? kelompokBeban,
]) {
  if (_statusBelumSah.contains(tx.statusApproval) ||
      tx.kategori == kategoriTransferInternal) {
    return null;
  }
  final masuk = tx.tipe == 'MASUK';

  // Gaji bersih (P1-3, temuan G1): kas keluar sebesar gaji bersih yang diterima karyawan.
  // Bila ada potongan kasbon, jurnal memuat Dr Beban Gaji bruto / Cr Piutang Kasbon (1210) / Cr Kas bersih.
  if (tx.kategori == 'Gaji' && !masuk) {
    final kasbon = tx.potongKasbon > 0 ? tx.potongKasbon : _ekstrakPotongKasbon(tx.keterangan);
    if (kasbon > 0) {
      final lawan = akunBeban(tx, kelompokBeban);
      final ket = _takeStr('${tx.kategori}: ${tx.keterangan}', 160);
      final ref = tx.referensiTransaksi ?? tx.id;
      final kKas = bulatAkun(tx.nominal);
      final kKasbon = bulatAkun(kasbon);
      final dBeban = bulatAkun(tx.nominal + kasbon);
      return RencanaJurnal(
        kunci: 'KAS-${tx.id}',
        tanggal: normalTanggal(tx.tanggal),
        referensi: ref,
        keterangan: ket,
        baris: [
          BarisJurnal(lawan, dBeban, 0.0, pesanan),
          BarisJurnal(Akun.PIUTANG_LAIN, 0.0, kKasbon, pesanan),
          if (kKas > 0)
            BarisJurnal(Akun.KAS, 0.0, kKas, pesanan),
        ],
      );
    }
  }

  String lawan;
  if (hp != null) {
    lawan = akunHutangPiutang(hp);
  } else if (tx.hutangPiutangId != null) {
    lawan = tx.kategori == 'Pembayaran Supplier'
        ? Akun.UTANG_USAHA
        : Akun.PIUTANG_LAIN;
  } else if (tx.invoiceId != null) {
    lawan = Akun.PIUTANG_USAHA;
  } else if (_isSaldoAwalTx(tx)) {
    lawan = Akun.EKUITAS_SALDO_AWAL;
  } else if (tx.kategori == 'Setoran Modal') {
    lawan = Akun.MODAL_DISETOR;
  } else if (tx.kategori == 'Kasbon karyawan') {
    // Kasbon = piutang karyawan, dipotong saat gajian (bukan beban).
    lawan = Akun.PIUTANG_LAIN;
  } else if (tx.kategori == 'Setor PPN') {
    // Setoran ke DJP melunasi PPN Keluaran, bukan beban.
    lawan = Akun.PPN_KELUARAN;
  } else if (tx.kategori == 'Pengembalian Modal / Dividen' || tx.kategori == 'Pemakaian Owner') {
    // Pemakaian Owner = uang pribadi pemilik dari rekening gabungan: pengambilan pemilik, bukan beban.
    lawan = Akun.PRIVE;
  } else if (tx.kategori == 'Ongkir Pembelian') {
    // Ongkir pabrik sudah masuk Persediaan lewat modal per pcs barang masuk (Persediaan / Pembelian belum ditagih).
    // Kasnya menutup kliring itu, seperti landed cost Odoo/ERPNext; dulu ke Persediaan sehingga ongkir terhitung dua kali.
    lawan = Akun.PEMBELIAN_BELUM_DITAGIH;
  } else if (tx.kategori == kategoriOngkirKirim) {
    lawan = Akun.ONGKIR_KIRIM;
  } else if (tx.kategori == 'Pembelian Stok / Kulakan') {
    lawan = Akun.PEMBELIAN_BELUM_DITAGIH;
  } else if (tx.kategori.toLowerCase().contains('aset')) {
    lawan = tx.nominal >= batasAset ? Akun.ASET_TETAP : Akun.BIAYA_OPERASIONAL;
  } else if (tx.kategori.startsWith('Penjualan') ||
      tx.kategori == 'Refund Penjualan') {
    lawan = Akun.PENJUALAN;
  } else if (masuk) {
    lawan = Akun.PENDAPATAN_LAIN;
  } else {
    lawan = akunBeban(tx, kelompokBeban);
  }
  final ket = _takeStr('${tx.kategori}: ${tx.keterangan}', 160);
  final ref = tx.referensiTransaksi ?? tx.id;
  return masuk
      ? jurnalDua('KAS-${tx.id}', tx.tanggal, ref, ket, Akun.KAS, lawan, tx.nominal, pesanan)
      : pisahPpn(jurnalDua('KAS-${tx.id}', tx.tanggal, ref, ket, lawan, Akun.KAS, tx.nominal, pesanan), lawan, Akun.PPN_MASUKAN, tx.ppn);
}

RencanaJurnal? jurnalMutasiStok(StockMovementEntity m, [String? pesanan, String? kodeHp]) {
  // Mutasi dari HP lain memakai ID globalnya, supaya tidak bentrok dengan nomor lokal HP pembukuan.
  final kunci = m.uid == null || kodeHp == null || m.uid!.startsWith('$kodeHp-') ? 'STK-${m.id}' : 'STK-${m.uid}';
  final ket = _takeStr('${m.tipe} ${m.kodeBarang} ${m.qty} pcs: ${m.referensi}', 160);
  RencanaJurnal? j(String debit, String kredit, [double? v]) => jurnalDua(
        kunci,
        m.tanggal,
        _takeStr(m.referensi, 60),
        ket,
        debit,
        kredit,
        v ?? (m.qty * m.hargaSatuan),
        pesanan,
      );

  switch (m.tipe) {
    case 'STOK_AWAL':
      return j(Akun.PERSEDIAAN, Akun.EKUITAS_SALDO_AWAL);
    case 'MASUK':
      return m.referensi.startsWith('Import Excel')
          ? j(Akun.PERSEDIAAN, Akun.EKUITAS_SALDO_AWAL)
          : j(Akun.PERSEDIAAN, Akun.PEMBELIAN_BELUM_DITAGIH);
    case 'PRODUKSI':
      return j(Akun.PERSEDIAAN, Akun.PEMBELIAN_BELUM_DITAGIH);
    case 'PRODUKSI_BATAL':
    case 'RETUR_KELUAR':
      return j(Akun.PEMBELIAN_BELUM_DITAGIH, Akun.PERSEDIAAN);
    case 'KELUAR':
      if (m.invoiceId != null) return null;
      if (m.referensi == refBatalStokPembukaan) return j(Akun.EKUITAS_SALDO_AWAL, Akun.PERSEDIAAN);
      if (m.kategoriKeluarManual == 'RETUR_KE_SUPPLIER') {
        return j(Akun.PEMBELIAN_BELUM_DITAGIH, Akun.PERSEDIAAN);
      }
      if (m.kategoriKeluarManual == 'PEMAKAIAN_PRODUKSI') {
        return j(Akun.HPP, Akun.PERSEDIAAN);
      }
      return j(Akun.KERUGIAN_PERSEDIAAN, Akun.PERSEDIAAN);
    case 'RETUR_MASUK':
      return j(Akun.PERSEDIAAN, Akun.HPP);
    case 'REJECT':
      return j(Akun.KERUGIAN_PERSEDIAAN, Akun.PERSEDIAAN);
    case 'SCRAP':
      return m.referensi.startsWith('Batal Invoice')
          ? j(Akun.KERUGIAN_PERSEDIAAN, Akun.PERSEDIAAN)
          : null;
    case 'SELISIH_HARGA':
      // Selisih faktur supplier (selisih_faktur.dart): qty 0, nilai di hargaSatuan (bisa minus = potongan).
      return j(m.kategoriKeluarManual == 'SUDAH_KELUAR' ? Akun.HPP : Akun.PERSEDIAAN, Akun.PEMBELIAN_BELUM_DITAGIH, m.hargaSatuan);
    case 'OPNAME':
      final match = RegExp(r'Selisih: (-?\d+)').firstMatch(m.referensi);
      final selisih = int.tryParse(match?.group(1) ?? '') ?? 0;
      return j(Akun.PERSEDIAAN, Akun.KERUGIAN_PERSEDIAAN, selisih * m.hargaSatuan);
    default:
      return null;
  }
}

/// Jurnal selisih retur supplier (E3): modal FIFO keluar − nilai nota kredit dijurnal
/// Dr 5300 Kerugian Persediaan / Cr 2150 Pembelian Belum Ditagih.
RencanaJurnal? jurnalSelisihReturSupplier(
  StockMovementEntity m,
  double selisih, [
  String? pesanan,
  String? kodeHp,
]) {
  final n = bulatAkun(selisih);
  if (n.abs() < 0.01) return null;
  final kunci = m.uid == null || kodeHp == null || m.uid!.startsWith('$kodeHp-')
      ? 'RETUR-SELISIH-${m.id}'
      : 'RETUR-SELISIH-${m.uid}';
  final ket = _takeStr('Kerugian persediaan retur supplier ${m.kodeBarang} ${m.qty} pcs: ${m.referensi}', 160);
  return jurnalDua(
    kunci,
    m.tanggal,
    _takeStr(m.referensi, 60),
    ket,
    Akun.KERUGIAN_PERSEDIAAN,
    Akun.PEMBELIAN_BELUM_DITAGIH,
    n,
    pesanan,
  );
}

String sidikJari(RencanaJurnal r) {
  final parts = r.baris
      .map((b) => '${b.akun}:${bulatAkun(b.debit)}:${bulatAkun(b.kredit)}:${b.pesanan ?? ""}')
      .toList()
    ..sort();
  return '${r.tanggal}|${parts.join(",")}';
}

class JurnalBaru {
  final JurnalEntity jurnal;
  final List<JurnalBarisEntity> baris;

  const JurnalBaru(this.jurnal, this.baris);
}

List<JurnalBaru> rencanaPosting(
  List<RencanaJurnal> rencana,
  List<JurnalEntity> ada,
  Map<String, List<JurnalBarisEntity>> barisAda,
  String hariIni, {
  bool Function(String)? janganBalikKalauHilang,
  String? kunciSampai,
}) {
  final skipMissing = janganBalikKalauHilang ?? (_) => false;

  String bukaSetelahKunci(String tgl) {
    if (kunciSampai != null && tgl.compareTo(kunciSampai) <= 0) {
      return LocalDate.parse(kunciSampai).plusDays(1).toString();
    }
    return tgl;
  }

  final target = <String, RencanaJurnal>{
    for (final r in rencana) r.kunci: r,
  };
  final perKunci = <String, List<JurnalEntity>>{};
  for (final j in ada) {
    perKunci.putIfAbsent(j.kunci, () => []).add(j);
  }
  final dibalik = ada.map((j) => j.dibalikDari).whereType<String>().toSet();
  final allKeys = <String>{...target.keys, ...perKunci.keys};
  final hasil = <JurnalBaru>[];

  for (final kunci in allKeys) {
    final riwayat = perKunci[kunci] ?? const [];
    JurnalEntity? aktif;
    for (final j in riwayat) {
      if (j.dibalikDari == null && !dibalik.contains(j.id)) {
        if (aktif == null || j.versi > aktif.versi) {
          aktif = j;
        }
      }
    }
    final t = target[kunci];
    if (t == null && (aktif == null || skipMissing(kunci))) continue;
    if (t != null && aktif != null && aktif.sidikJari == sidikJari(t)) continue;

    if (aktif != null) {
      final id = 'BLK-${aktif.id}';
      final oldBaris = barisAda[aktif.id] ?? const [];
      hasil.add(
        JurnalBaru(
          JurnalEntity(
            id: id,
            kunci: kunci,
            versi: aktif.versi,
            tanggal: bukaSetelahKunci(hariIni),
            referensi: aktif.referensi,
            keterangan: _takeStr('Pembalik: ${aktif.keterangan}', 160),
            dibalikDari: aktif.id,
            sidikJari: '',
          ),
          [
            for (var i = 0; i < oldBaris.length; i++)
              JurnalBarisEntity(
                id: '$id-$i',
                jurnalId: id,
                akun: oldBaris[i].akun,
                debit: oldBaris[i].kredit,
                kredit: oldBaris[i].debit,
                pesanan: oldBaris[i].pesanan,
              ),
          ],
        ),
      );
    }

    if (t != null) {
      var maxVersi = 0;
      for (final j in riwayat) {
        if (j.versi > maxVersi) maxVersi = j.versi;
      }
      final versi = maxVersi + 1;
      final id = 'JRN-$kunci-v$versi'.replaceAll('/', '_');
      final tanggalAsli = riwayat.isEmpty ? t.tanggal : hariIni;
      final tanggal = bukaSetelahKunci(tanggalAsli);
      final ket = tanggal != tanggalAsli
          ? _takeStr(
              '${t.keterangan} (tgl asli $tanggalAsli, periode sudah tutup buku)',
              160,
            )
          : t.keterangan;
      hasil.add(
        JurnalBaru(
          JurnalEntity(
            id: id,
            kunci: kunci,
            versi: versi,
            tanggal: tanggal,
            referensi: t.referensi,
            keterangan: ket,
            dibalikDari: null,
            sidikJari: sidikJari(t),
          ),
          [
            for (var i = 0; i < t.baris.length; i++)
              JurnalBarisEntity(
                id: '$id-$i',
                jurnalId: id,
                akun: t.baris[i].akun,
                debit: t.baris[i].debit,
                kredit: t.baris[i].kredit,
                pesanan: t.baris[i].pesanan,
              ),
          ],
        ),
      );
    }
  }
  return hasil;
}

class BiayaPerPcs {
  final double? cup;
  final double? tutup;
  final double? sablon;
  final double? marketing;
  final double? ongkir;

  const BiayaPerPcs({
    this.cup,
    this.tutup,
    this.sablon,
    this.marketing,
    this.ongkir,
  });
}

Map<String, InvoiceItemEntity> pasanganTutup(List<InvoiceItemEntity> items) {
  final hasil = <String, InvoiceItemEntity>{};
  for (final lid in items.where((it) => it.itemType == 'TUTUP')) {
    InvoiceItemEntity? cup;
    for (final it in items) {
      if (it.itemType != 'TUTUP' &&
          it.pairedKodeBarang == lid.kodeBarang &&
          !hasil.containsKey(it.id)) {
        cup = it;
        break;
      }
    }
    if (cup != null) {
      hasil[cup.id] = lid;
    }
  }
  return hasil;
}

List<InvoiceItemEntity> gabungTutupKeCup(List<InvoiceItemEntity> items) {
  final pasangan = pasanganTutup(items);
  final tutupTerpasang = pasangan.values.map((e) => e.id).toSet();
  return items.where((it) => !tutupTerpasang.contains(it.id)).map((c) {
    final lid = pasangan[c.id];
    if (lid == null) return c;
    // Modal tutup ikut digabung (per pcs cup), supaya harga gabungan tidak dibandingkan dengan modal cup saja.
    final perCup = c.qty > 0 ? lid.qty / c.qty : 0.0;
    final modalLid = (lid.totalModalPerPcs > 0 ? lid.totalModalPerPcs : lid.modalCup) * perCup;
    return c.copyWith(
      hargaSatuan: c.hargaSatuan + (c.qty > 0 ? lid.subtotal / c.qty : 0.0),
      subtotal: c.subtotal + lid.subtotal,
      modalTutup: c.modalTutup + modalLid,
      totalModalPerPcs: c.totalModalPerPcs > 0 ? c.totalModalPerPcs + modalLid : c.totalModalPerPcs,
    );
  }).toList();
}

double? _modalBaris(InvoiceItemEntity it) =>
    it.hppFifoPerPcs > 0.0 ? it.hppFifoPerPcs : null;

Map<String, BiayaPerPcs> biayaPerBaris(
  List<InvoiceItemEntity> items,
  Map<String, double> biayaPesanan, {
  double biayaTutupBundling = 0.0,
}) {
  final pasangan = pasanganTutup(items);
  final tutupTerpasang = pasangan.values.map((e) => e.id).toSet();
  final cups = items
      .where((it) => !tutupTerpasang.contains(it.id))
      .toList();
  final totalQty = cups.fold<int>(0, (s, c) => s + c.qty).toDouble();
  final totalTutupBundling =
      cups.fold<int>(0, (s, c) => s + c.qtyTutup).toDouble();

  double? perPcs(String akun) {
    final val = biayaPesanan[akun];
    if (val == null || val.abs() < 0.01 || totalQty <= 0) return null;
    return val / totalQty;
  }

  return {
    for (final c in cups)
      c.id: () {
        final lid = pasangan[c.id];
        final safeCupQty = c.qty < 1 ? 1 : c.qty;
        double? tutup;
        if (lid != null) {
          final mLid = _modalBaris(lid);
          if (mLid != null) {
            tutup = mLid * lid.qty / safeCupQty;
          }
        } else if (c.qtyTutup > 0 && biayaTutupBundling > 0 && totalTutupBundling > 0) {
          tutup = biayaTutupBundling *
              (c.qtyTutup / totalTutupBundling) /
              safeCupQty;
        }
        return BiayaPerPcs(
          cup: _modalBaris(c),
          tutup: tutup,
          sablon: perPcs(Akun.JASA_SABLON),
          marketing: perPcs(Akun.FEE_MARKETING),
          ongkir: perPcs(Akun.ONGKIR_KIRIM),
        );
      }(),
  };
}

class SaldoAkun {
  final String akun;
  final double debit;
  final double kredit;

  const SaldoAkun(this.akun, this.debit, this.kredit);

  String get nama => Akun.NAMA[akun] ?? akun;
  double get saldo => debit - kredit;
}

List<SaldoAkun> saldoPerAkun(
  List<JurnalEntity> jurnal,
  List<JurnalBarisEntity> baris,
  String sampai, [
  String? dari,
]) {
  final dipakai = jurnal
      .where((j) =>
          j.tanggal.compareTo(sampai) <= 0 &&
          (dari == null || j.tanggal.compareTo(dari) >= 0))
      .map((j) => j.id)
      .toSet();
  final grouped = <String, List<JurnalBarisEntity>>{};
  for (final b in baris) {
    if (dipakai.contains(b.jurnalId)) {
      grouped.putIfAbsent(b.akun, () => []).add(b);
    }
  }
  final result = grouped.entries.map((e) {
    final sumD = e.value.fold<double>(0.0, (s, b) => s + b.debit);
    final sumK = e.value.fold<double>(0.0, (s, b) => s + b.kredit);
    return SaldoAkun(e.key, bulatAkun(sumD), bulatAkun(sumK));
  }).toList()
    ..sort((a, b) => a.akun.compareTo(b.akun));
  return result;
}

String _golongan(String akun) => akun.isEmpty ? '9' : akun[0];

class LaporanKeuangan {
  final String dari;
  final String sampai;
  final List<SaldoAkun> neracaSaldo;
  final List<SaldoAkun> labaRugi;

  const LaporanKeuangan({
    required this.dari,
    required this.sampai,
    required this.neracaSaldo,
    required this.labaRugi,
  });

  double get pendapatan => labaRugi
      .where((s) => _golongan(s.akun) == '4')
      .fold<double>(0.0, (sum, s) => sum + (-s.saldo));

  double get beban => labaRugi
      .where((s) {
        final g = _golongan(s.akun).codeUnitAt(0);
        return g >= '5'.codeUnitAt(0) && g <= '9'.codeUnitAt(0);
      })
      .fold<double>(0.0, (sum, s) => sum + s.saldo);

  double get labaPeriode => pendapatan - beban;

  double get aset => neracaSaldo
      .where((s) => _golongan(s.akun) == '1')
      .fold<double>(0.0, (sum, s) => sum + s.saldo);

  double get kewajiban => neracaSaldo
      .where((s) => _golongan(s.akun) == '2')
      .fold<double>(0.0, (sum, s) => sum + (-s.saldo));

  double get ekuitas => neracaSaldo
      .where((s) => _golongan(s.akun) == '3')
      .fold<double>(0.0, (sum, s) => sum + (-s.saldo));

  double get labaDitahan => neracaSaldo
      .where((s) {
        final g = _golongan(s.akun).codeUnitAt(0);
        return g >= '4'.codeUnitAt(0) && g <= '9'.codeUnitAt(0);
      })
      .fold<double>(0.0, (sum, s) => sum + (-s.saldo));

  double get penjualanBersih => pendapatan;

  double get labaKotor =>
      pendapatan -
      labaRugi
          .where((s) => _golongan(s.akun) == '5')
          .fold<double>(0.0, (sum, s) => sum + s.saldo);

  double get labaBersih => labaPeriode;

  double get totalAset => aset;

  double get totalKewajiban => kewajiban;

  double get totalEkuitas => ekuitas + labaDitahan;
}

class CekKonsistensi {
  final String nama;
  final double menurutJurnal;
  final double menurutData;
  final String catatan;

  const CekKonsistensi(
    this.nama,
    this.menurutJurnal,
    this.menurutData,
    this.catatan,
  );

  double get selisih => menurutJurnal - menurutData;
  bool get cocok => selisih.abs() < 1.0;
}

int umurAsetBulan(String keterangan) =>
    keterangan.toLowerCase().contains('screen') ? 12 : 48;

String _endOfMonthIso(int year, int month) {
  final lastDay = DateTime.utc(year, month + 1, 0);
  return '${lastDay.year.toString().padLeft(4, '0')}-${lastDay.month.toString().padLeft(2, '0')}-${lastDay.day.toString().padLeft(2, '0')}';
}

List<RencanaJurnal> jurnalPenyusutan(
  CashflowTransactionEntity tx,
  String hariIni,
) {
  if (tx.tipe != 'KELUAR' ||
      !tx.kategori.toLowerCase().contains('aset') ||
      tx.nominal < batasAset) {
    return const [];
  }
  if (jurnalKas(tx, null) == null) return const [];

  final umur = umurAsetBulan(tx.keterangan);
  final perBulan = bulatAkun(tx.nominal / umur);
  final norm = normalTanggal(tx.tanggal);
  final ymParts = norm.substring(0, 7).split('-');
  final startYear = int.parse(ymParts[0]);
  final startMonth = int.parse(ymParts[1]);

  final hasil = <RencanaJurnal>[];
  for (var i = 0; i < umur; i++) {
    final totalMonths = (startYear * 12 + (startMonth - 1)) + i;
    final y = totalMonths ~/ 12;
    final m = (totalMonths % 12) + 1;
    final akhir = _endOfMonthIso(y, m);
    if (akhir.compareTo(hariIni) > 0) break;
    final nilai =
        (i == umur - 1) ? tx.nominal - perBulan * (umur - 1) : perBulan;
    final j = jurnalDua(
      'SUSUT-${tx.id}-${akhir.substring(0, 7)}',
      akhir,
      tx.id,
      _takeStr('Penyusutan ${tx.keterangan} (${i + 1}/$umur)', 160),
      Akun.PENYUSUTAN,
      Akun.AKUMULASI_PENYUSUTAN,
      nilai,
    );
    if (j != null) hasil.add(j);
  }
  return hasil;
}
