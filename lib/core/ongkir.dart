// Cek ongkir online lewat Biteship (termasuk J&T Cargo). Kunci API hanya di server web (env BITESHIP_API_KEY);
// HP mengirim token login staf, server yang memanggil Biteship.
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'indopack_repository.dart' show KoliBarang;

const ongkirApi = 'https://indopack-cup-store.vercel.app/api/ongkir';

/// kode/kodeLayanan = kode kurir & layanan Biteship (kosong untuk tarif manual: tidak bisa dipesan dari aplikasi).
typedef TarifKurir = ({String kurir, String kode, String layanan, String kodeLayanan, double harga, String estimasi});

/// Kode pos 5 digit terakhir di teks alamat, null bila tidak ada.
String? kodePosDari(String? alamat) => RegExp(r'\b\d{5}\b').allMatches(alamat ?? '').lastOrNull?.group(0);

/// Barang untuk Biteship: satu baris per jenis koli (dus / pack) dengan ukuran luar dan berat asli per koli.
/// Biteship menghitung berat volumetrik sendiri dari ukuran.
List<Map<String, Object>> itemBiteship(List<KoliBarang> koli) => [
      for (final k in koli) ...[
        if (k.koli > 0)
          {
            'name': '${k.produk.namaBarang} (dus)',
            'value': (k.produk.hargaJual * k.pcsDus / k.koli).round(),
            'quantity': k.koli,
            'weight': (k.beratDusKg / k.koli * 1000).round().clamp(1, 1 << 30),
            'length': k.produk.dusPanjang.round(),
            'width': k.produk.dusLebar.round(),
            'height': k.produk.dusTinggi.round(),
          },
        if (k.pack > 0)
          {
            'name': '${k.produk.namaBarang} (pack)',
            'value': (k.produk.hargaJual * k.pcsPack / k.pack).round(),
            'quantity': k.pack,
            'weight': (k.beratPackKg / k.pack * 1000).round().clamp(1, 1 << 30),
            'length': k.produk.packPanjang.round(),
            'width': k.produk.packLebar.round(),
            'height': k.produk.packTinggi.round(),
          },
      ],
    ];

/// Estimasi hari maksimum dari teks ("2 - 4 Days", "1 - 1 days", "6 - 8 hours" = 1 hari); null bila tidak terbaca.
int? hariMaks(String estimasi) {
  final s = estimasi.toLowerCase();
  if (s.contains('hour') || s.contains('jam')) return 1;
  final n = RegExp(r'\d+').allMatches(s).map((m) => int.parse(m.group(0)!)).toList();
  return n.isEmpty ? null : n.reduce(math.max);
}

String kunciKurir(String kurir, String layanan) => '${kurir.trim().toLowerCase()}|${layanan.trim().toLowerCase()}';

/// Kinerja ekspedisi dari riwayat surat jalan sendiri (Odoo: vendor rating).
typedef KinerjaKurir = ({int kirim, double rataHari, double? tepatWaktu});

/// Bobot penilaian pilihan ekspedisi: harga, kecepatan janji, ketepatan nyata.
enum BobotOngkir {
  hemat('Paling hemat', .7, .15, .15),
  seimbang('Seimbang', .5, .25, .25),
  cepat('Paling cepat', .3, .45, .25);

  const BobotOngkir(this.label, this.wHarga, this.wCepat, this.wTepat);
  final String label;
  final double wHarga, wCepat, wTepat;
}

typedef PilihanKirim = ({TarifKurir tarif, double skor, List<String> label, KinerjaKurir? kinerja});

/// Urutkan tarif: skor = bobot harga x (termurah / harga) + bobot cepat x (tercepat / hari) + bobot tepat x ketepatan.
/// Ketepatan memakai riwayat sendiri setelah >= 3 kiriman diterima; sebelumnya dianggap netral 80%.
List<PilihanKirim> rangkingTarif(List<TarifKurir> tarif, Map<String, KinerjaKurir> kinerja, [BobotOngkir bobot = BobotOngkir.seimbang]) {
  final ada = tarif.where((t) => t.harga > 0).toList();
  if (ada.isEmpty) return [];
  final hari = [for (final t in ada) hariMaks(t.estimasi)];
  final murah = ada.map((t) => t.harga).reduce(math.min);
  final cepat = hari.whereType<int>().fold<int?>(null, (a, b) => a == null || b < a ? b : a);
  KinerjaKurir? riwayat(TarifKurir t) => kinerja[kunciKurir(t.kurir, t.layanan)];
  double tepat(TarifKurir t) => (riwayat(t)?.kirim ?? 0) >= 3 ? riwayat(t)!.tepatWaktu ?? .8 : .8;
  final hasil = [
    for (var i = 0; i < ada.length; i++)
      (
        tarif: ada[i],
        skor: bobot.wHarga * murah / ada[i].harga +
            bobot.wCepat * (cepat == null || hari[i] == null ? .5 : math.max(1, cepat) / math.max(1, hari[i]!)) +
            bobot.wTepat * tepat(ada[i]),
        label: <String>[],
        kinerja: riwayat(ada[i]),
        hari: hari[i],
      ),
  ]..sort((a, b) => b.skor.compareTo(a.skor));
  hasil.first.label.add('Rekomendasi');
  hasil.where((p) => p.tarif.harga == murah).first.label.add('Termurah');
  if (cepat != null) {
    (hasil.where((p) => p.hari == cepat).toList()..sort((a, b) => a.tarif.harga.compareTo(b.tarif.harga))).first.label.add('Tercepat');
  }
  final teruji = hasil.where((p) => (p.kinerja?.kirim ?? 0) >= 3 && p.kinerja!.tepatWaktu != null).toList();
  if (teruji.isNotEmpty) teruji.reduce((a, b) => b.kinerja!.tepatWaktu! > a.kinerja!.tepatWaktu! ? b : a).label.add('Paling tepat waktu');
  return [for (final p in hasil) (tarif: p.tarif, skor: p.skor, label: p.label, kinerja: p.kinerja)];
}

/// Kemasan (Odoo: Package Type): dus & pack dengan ukuran luar (cm) dan berat kosong (kg), dipakai banyak SKU.
typedef Kemasan = ({
  String id,
  String nama,
  int isiDus,
  double p,
  double l,
  double t,
  double kosong,
  int isiPack,
  double pp,
  double pl,
  double pt,
  double kosongPack,
});

/// Satu kemasan per baris: id|nama|isiDus|P|L|T|kosong kg|isiPack|P|L|T|plastik pack kg.
List<Kemasan> bacaKemasan(String? teks) => [
      for (final b in (teks ?? '').split('\n'))
        if (b.split('|') case [final id, final nama, final isi, final p, final l, final t, final ks, final ip, final pp, final pl, final pt, final kp]
            when id.isNotEmpty && (int.tryParse(isi) ?? 0) > 0)
          (
            id: id,
            nama: nama,
            isiDus: int.parse(isi),
            p: double.tryParse(p) ?? 0,
            l: double.tryParse(l) ?? 0,
            t: double.tryParse(t) ?? 0,
            kosong: double.tryParse(ks) ?? 0,
            isiPack: int.tryParse(ip) ?? 0,
            pp: double.tryParse(pp) ?? 0,
            pl: double.tryParse(pl) ?? 0,
            pt: double.tryParse(pt) ?? 0,
            kosongPack: double.tryParse(kp) ?? 0,
          ),
    ];

String tulisKemasan(List<Kemasan> l) => l
    .map((k) => [k.id, k.nama.replaceAll('|', '/'), k.isiDus, k.p, k.l, k.t, k.kosong, k.isiPack, k.pp, k.pl, k.pt, k.kosongPack].join('|'))
    .join('\n');

/// Kendaraan antar sendiri: kapasitas berat (kg) dan ruang muat (m3).
typedef Kendaraan = ({String nama, double kg, double m3});

/// Perkiraan umum, bisa diubah owner di "Atur kendaraan".
const kendaraanBawaan = <Kendaraan>[
  (nama: 'Motor', kg: 20, m3: 0.06),
  (nama: 'Sedan', kg: 100, m3: 0.3),
  (nama: 'MPV', kg: 300, m3: 1.0),
  (nama: 'Engkel 1 ton', kg: 1000, m3: 4.0),
  (nama: 'Engkel 2 ton', kg: 2000, m3: 8.0),
];

/// Dus tidak bisa mengisi ruang 100%: dipakai 85% ruang muat.
/// shortcut: satu faktor untuk semua kendaraan; jadikan per kendaraan bila owner minta.
const isiRuangKendaraan = .85;

List<Kendaraan> bacaKendaraan(String? teks) {
  final l = <Kendaraan>[
    for (final b in (teks ?? '').split('\n'))
      if (b.split('|') case [final n, final kg, final m3] when n.trim().isNotEmpty && (double.tryParse(kg) ?? 0) > 0 && (double.tryParse(m3) ?? 0) > 0)
        (nama: n.trim(), kg: double.parse(kg), m3: double.parse(m3)),
  ];
  return l.isEmpty ? kendaraanBawaan : l;
}

String tulisKendaraan(List<Kendaraan> l) => l.map((k) => '${k.nama.replaceAll('|', '/')}|${k.kg}|${k.m3}').join('\n');

typedef MuatKendaraan = ({Kendaraan k, double persen, int rit});

/// Tiap kendaraan: persen = kapasitas terpakai (berat atau ruang, mana yang lebih penuh); rit = jumlah jalan.
List<MuatKendaraan> muatKendaraan(double kg, double m3, List<Kendaraan> daftar) => [
      for (final k in daftar)
        (() {
          final p = math.max(kg / k.kg, m3 / (k.m3 * isiRuangKendaraan));
          return (k: k, persen: p, rit: math.max(1, (p - 1e-9).ceil()));
        })(),
    ];

/// Kendaraan terkecil (urutan daftar) yang cukup sekali jalan; null bila tidak ada.
MuatKendaraan? kendaraanPas(List<MuatKendaraan> l) => l.where((m) => m.rit == 1).firstOrNull;

/// Kode kurir Biteship dari nama ekspedisi yang diketik (untuk lacak resi); null bila tidak dikenal.
String? kodeKurirDari(String? nama) {
  final n = (nama ?? '').toLowerCase().replaceAll(' ', '');
  if (n.isEmpty) return null;
  if ((n.contains('j&t') || n.contains('jnt')) && n.contains('cargo')) return 'jntcargo';
  if (n.contains('j&t') || n.contains('jnt')) return 'jnt';
  for (final (kata, kode) in const [('sentral', 'sentralcargo'), ('jne', 'jne'), ('sicepat', 'sicepat'), ('anteraja', 'anteraja'), ('lion', 'lion'), ('wahana', 'wahana'), ('pos', 'pos'), ('tiki', 'tiki'), ('ninja', 'ninja')]) {
    if (n.contains(kata)) return kode;
  }
  return null;
}

typedef StatusResi = ({String status, bool terkirim, List<({String waktu, String catatan})> riwayat});

Future<Map<String, dynamic>> _post(Map<String, Object?> body, String? token) async {
  final r = await http
      .post(Uri.parse(ongkirApi),
          headers: {'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'}, body: jsonEncode(body))
      .timeout(const Duration(seconds: 25));
  final m = jsonDecode(r.body) as Map<String, dynamic>;
  if (r.statusCode != 200) throw Exception(m['error'] ?? 'Gagal (${r.statusCode})');
  return m;
}

/// Lacak resi lewat Biteship (pelacakan publik, berlaku untuk resi dari loket ekspedisi juga).
Future<StatusResi> lacakResi({required String resi, required String kodeKurir, String? token}) async {
  final m = await _post({'lacak': true, 'resi': resi, 'kurir': kodeKurir}, token);
  final status = '${m['status'] ?? ''}';
  return (
    status: status,
    terkirim: status == 'delivered',
    riwayat: [
      for (final h in (m['riwayat'] as List? ?? const []).cast<Map<String, dynamic>>()) (waktu: '${h['waktu'] ?? ''}', catatan: '${h['catatan'] ?? ''}'),
    ],
  );
}

typedef PihakKirim = ({String nama, String telp, String alamat, String kodePos});

/// Wilayah tingkat kecamatan + kode pos (Maps API Biteship).
typedef Wilayah = ({String id, String kecamatan, String kota, String provinsi, String kodePos});

String barisWilayah(Wilayah w) => '${w.kecamatan}, ${w.kota}, ${w.provinsi} ${w.kodePos}';

/// Alamat tetap satu teks: baris terakhir = kecamatan, kota, provinsi, kode pos. Baris wilayah lama diganti.
String gabungAlamat(String alamat, Wilayah w) {
  final baris = alamat.trim().split('\n').where((b) => b.trim().isNotEmpty).toList();
  if (baris.isNotEmpty && RegExp(r'\b\d{5}\s*$').hasMatch(baris.last)) baris.removeLast();
  return [...baris, barisWilayah(w)].join('\n');
}

Future<List<Wilayah>> cariWilayah(String q, {String? token}) async {
  final m = await _post({'area': true, 'q': q}, token);
  return [
    for (final w in (m['wilayah'] as List? ?? const []).cast<Map<String, dynamic>>())
      (id: '${w['id'] ?? ''}', kecamatan: '${w['kecamatan'] ?? ''}', kota: '${w['kota'] ?? ''}', provinsi: '${w['provinsi'] ?? ''}', kodePos: '${w['kodePos'] ?? ''}'),
  ];
}

/// Pesan pengiriman + jemput lewat Biteship (ongkir dipotong dari saldo Biteship).
Future<({String id, String resi, double harga, String status})> pesanBiteship({
  required PihakKirim asal,
  required PihakKirim tujuan,
  required TarifKurir tarif,
  required List<Map<String, Object>> items,
  required String referensi,
  String catatan = '',
  String? token,
}) async {
  Map<String, String> m(PihakKirim p) => {'nama': p.nama, 'telp': p.telp, 'alamat': p.alamat, 'kodePos': p.kodePos};
  final r = await _post({
    'pesan': true,
    'asal': m(asal),
    'tujuan': m(tujuan),
    'kurir': tarif.kode,
    'layanan': tarif.kodeLayanan,
    'items': items,
    'referensi': referensi,
    'catatan': catatan,
  }, token);
  return (id: '${r['id'] ?? ''}', resi: '${r['resi'] ?? ''}', harga: (r['harga'] as num?)?.toDouble() ?? tarif.harga, status: '${r['status'] ?? ''}');
}

Future<void> batalBiteship(String id, {String alasan = 'Dibatalkan admin', String? token}) => _post({'batal': true, 'id': id, 'alasan': alasan}, token);

Future<List<TarifKurir>> cekTarifOnline({required String asal, required String tujuan, required List<Map<String, Object>> items, String? token}) async {
  final m = await _post({'asal': asal, 'tujuan': tujuan, 'items': items}, token);
  return [
    for (final t in (m['tarif'] as List? ?? const []).cast<Map<String, dynamic>>())
      (
        kurir: '${t['kurir'] ?? ''}',
        kode: '${t['kode'] ?? ''}',
        layanan: '${t['layanan'] ?? ''}',
        kodeLayanan: '${t['kodeLayanan'] ?? ''}',
        harga: (t['harga'] as num?)?.toDouble() ?? 0,
        estimasi: '${t['estimasi'] ?? ''}',
      ),
  ];
}
