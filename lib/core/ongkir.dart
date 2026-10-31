// Cek ongkir online lewat Biteship (termasuk J&T Cargo). Kunci API hanya di server web (env BITESHIP_API_KEY);
// HP mengirim token login staf, server yang memanggil Biteship.
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'indopack_repository.dart' show KoliBarang;

const ongkirApi = 'https://indopack-cup-store.vercel.app/api/ongkir';

typedef TarifKurir = ({String kurir, String kode, String layanan, double harga, String estimasi});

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
            'weight': (k.produk.packBerat * 1000).round().clamp(1, 1 << 30),
            'length': k.produk.packPanjang.round(),
            'width': k.produk.packLebar.round(),
            'height': k.produk.packTinggi.round(),
          },
      ],
    ];

Future<List<TarifKurir>> cekTarifOnline({required String asal, required String tujuan, required List<Map<String, Object>> items, String? token}) async {
  final r = await http
      .post(Uri.parse(ongkirApi),
          headers: {'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer $token'},
          body: jsonEncode({'asal': asal, 'tujuan': tujuan, 'items': items}))
      .timeout(const Duration(seconds: 25));
  final m = jsonDecode(r.body) as Map<String, dynamic>;
  if (r.statusCode != 200) throw Exception(m['error'] ?? 'Gagal cek ongkir (${r.statusCode})');
  return [
    for (final t in (m['tarif'] as List? ?? const []).cast<Map<String, dynamic>>())
      (
        kurir: '${t['kurir'] ?? ''}',
        kode: '${t['kode'] ?? ''}',
        layanan: '${t['layanan'] ?? ''}',
        harga: (t['harga'] as num?)?.toDouble() ?? 0,
        estimasi: '${t['estimasi'] ?? ''}',
      ),
  ];
}
