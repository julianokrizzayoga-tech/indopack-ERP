// Kemas (Odoo: Put in Pack): koli yang benar-benar dikirim per surat jalan. Usulan otomatis dari kemasan SKU,
// admin boleh menggabung / mengubah dus supaya hemat. Label, rekap, dan tarif ekspedisi memakai hasil kemas ini.
// Juga: aturan pembagi volume per ekspedisi, akurasi dari resi, dan impor Excel kemasan.
import 'excel_service.dart' show ExcelStyleHelper;
import 'dart:math' as math;
import 'dart:typed_data';

import 'entities.dart';
import 'indopack_repository.dart' show KoliBarang;
import 'ongkir.dart' show Kemasan;
import 'xlsx.dart' as xls;

/// Satu koli fisik: isi, ukuran luar (cm), berat (kg), berat kardus kosong di dalamnya (kg), nilai barang (Rp).
/// [timbang] = berat dari timbangan (kemasan ditimbang atau diisi manual), bukan hitungan gramatur.
typedef KoliKirim = ({String isi, double p, double l, double t, double kg, double kosong, double nilai, bool timbang});

double volumeKoli(KoliKirim k) => k.p * k.l * k.t;

String ukuranKoli(KoliKirim k) => '${k.p.round()} x ${k.l.round()} x ${k.t.round()} cm';

/// Usulan otomatis: satu koli per dus; pack lepas jadi satu paket (pack ditumpuk).
/// [ditimbang] = kode barang yang kemasannya sudah ditimbang (IndopackRepository.kodeDitimbang).
List<KoliKirim> koliDariBarang(List<KoliBarang> daftar, {Set<String> ditimbang = const {}}) => [
      for (final k in daftar) ...[
        for (var i = 0; i < k.koli; i++)
          (() {
            final isiDus = k.produk.uomDusToPcs <= 0 ? k.pcsDus : k.produk.uomDusToPcs;
            final pcs = i == k.koli - 1 ? k.pcsDus - isiDus * (k.koli - 1) : isiDus;
            return (
              isi: '${k.produk.namaBarang} · $pcs pcs',
              p: k.produk.dusPanjang,
              l: k.produk.dusLebar,
              t: k.produk.dusTinggi,
              kg: k.beratSatuDus(pcs),
              kosong: k.kosongDus ?? 0.0,
              nilai: k.produk.hargaJual * pcs,
              timbang: ditimbang.contains(k.produk.kodeBarang),
            );
          })(),
        if (k.pack > 0)
          (
            isi: '${k.produk.namaBarang} · ${k.pack} pack · ${k.pcsPack} pcs',
            p: k.produk.packPanjang,
            l: k.produk.packLebar,
            t: k.produk.packTinggi * k.pack,
            kg: k.beratPackKg,
            kosong: 0.0,
            nilai: k.produk.hargaJual * k.pcsPack,
            timbang: ditimbang.contains(k.produk.kodeBarang),
          ),
      ],
    ];

/// Simpan di surat jalan, satu koli per baris: isi|P|L|T|kg|kosong|nilai|timbang(1/0).
String tulisKoli(List<KoliKirim> l) => l
    .map((k) => [k.isi.replaceAll('|', '/').replaceAll('\n', ' '), k.p, k.l, k.t, k.kg, k.kosong, k.nilai, k.timbang ? 1 : 0].join('|'))
    .join('\n');

List<KoliKirim> bacaKoli(String? teks) => [
      for (final b in (teks ?? '').split('\n'))
        if (b.split('|') case [final isi, final p, final l, final t, final kg, final ks, final n, ...final sisa])
          (
            isi: isi,
            p: double.tryParse(p) ?? 0,
            l: double.tryParse(l) ?? 0,
            t: double.tryParse(t) ?? 0,
            kg: double.tryParse(kg) ?? 0,
            kosong: double.tryParse(ks) ?? 0,
            nilai: double.tryParse(n) ?? 0,
            timbang: sisa.isNotEmpty && sisa.first == '1',
          ),
    ];

/// Gabung beberapa koli jadi satu dus [p]x[l]x[t] berberat kosong [kosongBaru]:
/// isi tetap, kardus lama dibuang (berat kosongnya dikurangi), kardus baru ditambahkan.
KoliKirim gabungKoli(List<KoliKirim> pilih, {required double p, required double l, required double t, required double kosongBaru}) => (
      isi: pilih.map((k) => k.isi).join(' + '),
      p: p,
      l: l,
      t: t,
      kg: pilih.fold(0.0, (a, k) => a + k.kg - k.kosong) + kosongBaru,
      kosong: kosongBaru,
      nilai: pilih.fold(0.0, (a, k) => a + k.nilai),
      timbang: pilih.every((k) => k.timbang),
    );

/// Aturan berat ekspedisi: kata kunci nama ekspedisi ('' = bawaan), pembagi volume, toleransi pembulatan (kg).
typedef AturanEkspedisi = ({String kata, int pembagi, double toleransi});

const aturanBawaan = (kata: '', pembagi: 6000, toleransi: 0.3);

List<AturanEkspedisi> bacaAturan(String? teks) => [
      for (final b in (teks ?? '').split('\n'))
        if (b.split('|') case [final kata, final p, final t] when (int.tryParse(p) ?? 0) > 0)
          (kata: kata.trim(), pembagi: int.parse(p), toleransi: double.tryParse(t) ?? .3),
    ];

String tulisAturan(List<AturanEkspedisi> l) => l.map((a) => '${a.kata.replaceAll('|', '/')}|${a.pembagi}|${a.toleransi}').join('\n');

/// Aturan untuk ekspedisi bernama [nama]: kata kunci pertama yang cocok, lalu baris bawaan (kata kosong), lalu 6000 / 0,3.
AturanEkspedisi aturanUntuk(String? nama, List<AturanEkspedisi> daftar) {
  final n = (nama ?? '').toLowerCase();
  for (final a in daftar) {
    if (a.kata.isNotEmpty && n.contains(a.kata.toLowerCase())) return a;
  }
  return daftar.where((a) => a.kata.isEmpty).firstOrNull ?? aturanBawaan;
}

/// Pembulatan berat ekspedisi: desimal di atas [toleransi] kg naik, minimal 1 kg.
int bulatBerat(double kg, double toleransi) {
  if (kg <= 0) return 0;
  final f = kg.floor();
  return math.max(1, kg - f > toleransi ? f + 1 : f);
}

/// Berat ditagih satu koli = max(timbang, volume / pembagi), dibulatkan sesuai aturan.
int tagihKoli(KoliKirim k, AturanEkspedisi a) => bulatBerat(math.max(k.kg, volumeKoli(k) / a.pembagi), a.toleransi);

int tagihTotal(List<KoliKirim> l, AturanEkspedisi a) => l.fold(0, (s, k) => s + tagihKoli(k, a));

/// Barang untuk Biteship dari hasil kemas: satu item per koli.
List<Map<String, Object>> itemBiteshipKoli(List<KoliKirim> l) => [
      for (final k in l)
        {
          'name': k.isi.length > 70 ? '${k.isi.substring(0, 70)}…' : k.isi,
          'value': k.nilai.round(),
          'quantity': 1,
          'weight': (k.kg * 1000).round().clamp(1, 1 << 30),
          'length': k.p.round().clamp(1, 500),
          'width': k.l.round().clamp(1, 500),
          'height': k.t.round().clamp(1, 500),
        },
    ];

// ───────────────────────── Impor Excel kemasan ─────────────────────────

const kolomKemasan = [
  'Kode Barang',
  'Nama Barang',
  'Berat per pcs (gr)',
  'Nama Kemasan',
  'Isi per dus (pcs)',
  'Dus P (cm)',
  'Dus L (cm)',
  'Dus T (cm)',
  'Dus kosong (kg)',
  'Isi per pack (pcs)',
  'Pack P (cm)',
  'Pack L (cm)',
  'Pack T (cm)',
  'Plastik pack (gr)',
  'Berat maks dus (kg)',
  'Diameter atas (mm)',
  'Diameter bawah (mm)',
  'Tinggi cup (mm)',
  'Berat dus penuh ditimbang (kg)',
];

/// Template berisi semua barang dengan data yang sudah ada; kosongkan kolom kemasan bila belum tahu.
Uint8List templateKemasan(List<ProductEntity> produk, List<Kemasan> kemasan) {
  final wb = xls.Workbook();
  final ws = wb.worksheets[0]..name = 'Kemasan';
  ws.setRowHeight(1, 28);
  for (var c = 0; c < kolomKemasan.length; c++) {
    final sel = ws.getRangeByIndex(1, c + 1)..setText(kolomKemasan[c]);
    ExcelStyleHelper.styleHeader(sel);
  }
  final urut = [...produk]..sort((a, b) => a.namaBarang.compareTo(b.namaBarang));
  for (var i = 0; i < urut.length; i++) {
    final p = urut[i];
    final k = kemasan.where((x) => x.id == p.kemasanId).firstOrNull;
    final r = i + 2;
    ws.getRangeByIndex(r, 1).setText(p.kodeBarang);
    ws.getRangeByIndex(r, 2).setText(p.namaBarang);
    if (p.beratPerPcs > 0) ws.getRangeByIndex(r, 3).setNumber(p.beratPerPcs);
    for (final (c, v) in [(16, p.diameterAtas), (17, p.diameterBawah), (18, p.tinggiCup)]) {
      if (v > 0) ws.getRangeByIndex(r, c).setNumber(v);
    }
    if (k != null) {
      ws.getRangeByIndex(r, 4).setText(k.nama);
      for (final (c, v) in [(5, k.isiDus * 1.0), (6, k.p), (7, k.l), (8, k.t), (9, k.kosong), (10, k.isiPack * 1.0), (11, k.pp), (12, k.pl), (13, k.pt), (14, k.kosongPack * 1000), (15, k.maxKg), (19, k.penuh)]) {
        if (v > 0) ws.getRangeByIndex(r, c).setNumber(v);
      }
    }
  }
  return Uint8List.fromList(wb.saveAsStream());
}

typedef SpekImpor = ({String? kemasanId, double gram, double dAtas, double dBawah, double tinggi});

typedef HasilImporKemasan = ({List<Kemasan> kemasan, Map<String, SpekImpor> sku, List<String> galat});

/// Baca baris Excel (baris 1 = judul). Baris dengan Nama Kemasan sama memakai kemasan yang sama;
/// ukuran diambil dari baris pertama yang mengisinya. Kemasan lama bernama sama diperbarui (id tetap).
HasilImporKemasan parseImporKemasan(List<List<String>> baris, List<Kemasan> ada, Set<String> kodeAda) {
  double n(List<String> r, int i) => i < r.length ? double.tryParse(r[i].trim().replaceAll(',', '.')) ?? 0 : 0;
  String s(List<String> r, int i) => i < r.length ? r[i].trim() : '';
  final galat = <String>[];
  final kemasan = <String, Kemasan>{for (final k in ada) k.nama.toLowerCase(): k};
  final baru = <String, Kemasan>{};
  final sku = <String, SpekImpor>{};
  final dasar = DateTime.now().millisecondsSinceEpoch;
  for (var i = 1; i < baris.length; i++) {
    final r = baris[i];
    final kode = s(r, 0);
    if (kode.isEmpty) continue;
    if (!kodeAda.contains(kode)) {
      galat.add('Baris ${i + 1}: kode $kode tidak ada di master barang');
      continue;
    }
    final nama = s(r, 3);
    String? kemasanId;
    if (nama.isNotEmpty) {
      final kunci = nama.toLowerCase();
      if (!baru.containsKey(kunci) && n(r, 4) > 0 && n(r, 5) * n(r, 6) * n(r, 7) > 0) {
        baru[kunci] = (
          id: kemasan[kunci]?.id ?? 'KMS-${dasar + baru.length}',
          nama: nama,
          isiDus: n(r, 4).round(),
          p: n(r, 5),
          l: n(r, 6),
          t: n(r, 7),
          kosong: n(r, 8),
          isiPack: n(r, 9).round(),
          pp: n(r, 10),
          pl: n(r, 11),
          pt: n(r, 12),
          kosongPack: n(r, 13) / 1000,
          maxKg: n(r, 14),
          penuh: n(r, 18),
        );
      }
      final k = baru[kunci] ?? kemasan[kunci];
      if (k == null) {
        galat.add('Baris ${i + 1}: kemasan "$nama" belum punya isi & ukuran dus');
        continue;
      }
      kemasanId = k.id;
    }
    sku[kode] = (kemasanId: kemasanId, gram: n(r, 2), dAtas: n(r, 15), dBawah: n(r, 16), tinggi: n(r, 17));
  }
  return (kemasan: {...kemasan, ...baru}.values.toList(), sku: sku, galat: galat);
}


// ───────────────────────── Aturan ongkir per provinsi & laporan biaya kirim ─────────────────────────

const provinsiIndonesia = [
  'Aceh', 'Sumatera Utara', 'Sumatera Barat', 'Riau', 'Kepulauan Riau', 'Jambi', 'Sumatera Selatan', 'Kepulauan Bangka Belitung',
  'Bengkulu', 'Lampung', 'DKI Jakarta', 'Banten', 'Jawa Barat', 'Jawa Tengah', 'DI Yogyakarta', 'Jawa Timur', 'Bali',
  'Nusa Tenggara Barat', 'Nusa Tenggara Timur', 'Kalimantan Barat', 'Kalimantan Tengah', 'Kalimantan Selatan', 'Kalimantan Timur',
  'Kalimantan Utara', 'Sulawesi Utara', 'Gorontalo', 'Sulawesi Tengah', 'Sulawesi Barat', 'Sulawesi Selatan', 'Sulawesi Tenggara',
  'Maluku', 'Maluku Utara', 'Papua', 'Papua Barat', 'Papua Barat Daya', 'Papua Tengah', 'Papua Pegunungan', 'Papua Selatan',
];

/// Bawaan owner: ongkir gratis se-Pulau Jawa; luar pulau dibayar penerima saat tiba.
const provinsiGratisBawaan = ['DKI Jakarta', 'Banten', 'Jawa Barat', 'Jawa Tengah', 'DI Yogyakarta', 'Jawa Timur'];

/// Provinsi dari baris wilayah alamat ("kecamatan, kota, provinsi 12345"); null bila wilayah belum dipilih.
String? provinsiDari(String? alamat) {
  final baris = (alamat ?? '').trim().split('\n').where((b) => b.trim().isNotEmpty).toList();
  if (baris.isEmpty) return null;
  return RegExp(r',\s*([^,]+?)\s+\d{5}\s*$').firstMatch(baris.last.trim())?.group(1)?.trim();
}

/// Sama-tidaknya nama provinsi (abaikan huruf besar, spasi, "Provinsi", awalan DI/DKI).
bool provinsiSama(String a, String b) {
  String n(String s) => s.toLowerCase().replaceAll('provinsi', '').replaceAll('daerah istimewa', 'di').replaceAll(RegExp('[^a-z]'), '');
  String tanpaAwalan(String s) => s.replaceFirst(RegExp('^(dki|di)'), '');
  final x = n(a), y = n(b);
  return x == y || tanpaAwalan(x) == tanpaAwalan(y);
}

typedef BarisOngkir = ({String nama, int kirim, double ongkir, double ditagih, double penjualan});

typedef LaporanOngkir = ({
  double ongkir,
  double ditagih,
  double penjualan,
  int kirim,
  int dibayarPenerima,
  List<BarisOngkir> perBulan,
  List<BarisOngkir> perEkspedisi,
  List<BarisOngkir> perProvinsi,
  List<BarisOngkir> perCustomer,
});
