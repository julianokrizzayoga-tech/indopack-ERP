// Etalase Toko Web untuk IndoPack Lestari (Modul E-Commerce B2B Cup & Sablon).
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../core/entities.dart';
import '../app.dart';
import '../bukti.dart' show ambilFotoBukti;
import '../format.dart';
import '../kit.dart';

/// Peta foto produk asli IndoPack per ukuran cup.
const Map<String, String> kSizePresetAssets = {
  '8 oz': 'assets/cup_8oz.jpeg',
  '12 oz': 'assets/cup_12oz.jpeg',
  '14 oz': 'assets/cup_14oz.jpeg',
  '16 oz': 'assets/cup_16oz.jpeg',
  '18 oz': 'assets/cup_18oz.jpeg',
  '22 oz': 'assets/cup_22oz.jpeg',
};

/// Peta foto tutup cup asli IndoPack (bukan ikon).
String getLidAssetByType(String lidName, [String customLidImg = '']) {
  if (customLidImg.isNotEmpty) return customLidImg;
  final lower = lidName.toLowerCase();
  if (lower.contains('dome') || lower.contains('cembung')) {
    return 'assets/lid_dome.jpeg';
  }
  if (lower.contains('strawless')) {
    return 'assets/lid_strawless.jpeg';
  }
  return 'assets/lid_flat.jpeg';
}

/// Normalisasi string ukuran (misal "16oz" -> "16 oz") agar selalu cocok dengan peta foto ukuran.
String normalizeUkuranCup(String raw) {
  final lower = raw.trim().toLowerCase();
  if (lower.contains('12')) return '12 oz';
  if (lower.contains('14')) return '14 oz';
  if (lower.contains('16') || lower.contains('500')) return '16 oz';
  if (lower.contains('18')) return '18 oz';
  if (lower.contains('22') || lower.contains('700')) return '22 oz';
  if (lower.contains('8')) return '8 oz';
  return '16 oz';
}

/// Ambil path/URL foto sesuai ukuran cup yang dipilih.
String resolveCupPhotoBySize(
  String ukuran, {
  Map<String, String>? sizeImages,
  String? fallbackUrl,
  String? defaultSize,
}) {
  final norm = normalizeUkuranCup(ukuran);
  if (sizeImages != null && sizeImages[norm] != null && sizeImages[norm]!.isNotEmpty) {
    return sizeImages[norm]!;
  }
  if (sizeImages != null && sizeImages[ukuran] != null && sizeImages[ukuran]!.isNotEmpty) {
    return sizeImages[ukuran]!;
  }
  if (defaultSize != null &&
      normalizeUkuranCup(defaultSize) == norm &&
      fallbackUrl != null &&
      fallbackUrl.isNotEmpty &&
      !fallbackUrl.contains('unsplash.com')) {
    return fallbackUrl;
  }
  return kSizePresetAssets[norm] ?? 'assets/cup_16oz.jpeg';
}

/// Helper widget untuk merender foto dari asset lokal, base64 data URI, maupun URL internet.
Widget buildSmartCatalogImage(
  String src, {
  Key? key,
  BoxFit fit = BoxFit.cover,
}) {
  if (src.startsWith('data:image')) {
    try {
      final commaIdx = src.indexOf(',');
      if (commaIdx != -1) {
        final bytes = base64Decode(src.substring(commaIdx + 1));
        return Image.memory(
          bytes,
          key: key,
          fit: fit,
          errorBuilder: (c, e, s) => Image.asset('assets/cup_16oz.jpeg', fit: fit),
        );
      }
    } catch (_) {}
  }
  if (src.startsWith('http://') || src.startsWith('https://')) {
    return Image.network(
      src,
      key: key,
      fit: fit,
      errorBuilder: (c, e, s) => Image.asset('assets/cup_16oz.jpeg', fit: fit),
    );
  }
  final cleanAsset = src.startsWith('/assets/')
      ? src.substring(1)
      : (src.startsWith('assets/') ? src : 'assets/cup_16oz.jpeg');
  return Image.asset(
    cleanAsset,
    key: key,
    fit: fit,
    errorBuilder: (c, e, s) => const Center(
      child: Icon(Icons.local_cafe_rounded, color: GK.muted, size: 32),
    ),
  );
}

bool _isDummyEtalaseId(String id) {
  return id == 'prod-16-oval' ||
      id == 'prod-12-oval' ||
      id == 'prod-22-jumbo' ||
      id == 'prod-16-dof' ||
      id.startsWith('dummy-') ||
      id.startsWith('prod-pp-') ||
      id.startsWith('prod-pet-') ||
      id.startsWith('prod-paper-');
}

class ProdukEtalase {
  ProdukEtalase({
    required this.id,
    required this.kodeBarang,
    required this.nama,
    required this.ukuran,
    required this.material,
    required this.harga,
    required this.moq,
    required this.lids,
    required this.straws,
    required this.fotoUrl,
    this.fotoUrl2 = 'assets/cup2.jpeg',
    this.fotoUrl3 = 'assets/cup3.jpeg',
    this.lidFotoUrl = '',
    Map<String, String>? sizeImages,
    List<String>? sizes,
    this.tag = '',
    this.aktif = true,
    this.spek = const {},
    this.pasanganDiatur = false,
  })  : sizes = sizes ?? const ['12 oz', '14 oz', '16 oz', '18 oz', '22 oz'],
        sizeImages = sizeImages ?? Map<String, String>.from(kSizePresetAssets);

  factory ProdukEtalase.fromMap(Map<dynamic, dynamic> m) {
    final rawUkuran = m['ukuran']?.toString() ?? m['size']?.toString() ?? '';
    final uk = rawUkuran.isEmpty ? '' : normalizeUkuranCup(rawUkuran);
    final rawSizeImages = m['sizeImages'] as Map?;
    final parsedSizeImages = <String, String>{...kSizePresetAssets};
    if (rawSizeImages != null) {
      rawSizeImages.forEach((k, v) {
        if (v != null && v.toString().isNotEmpty) {
          parsedSizeImages[normalizeUkuranCup(k.toString())] = v.toString();
        }
      });
    }
    final rawFoto = m['fotoUrl']?.toString() ?? m['img']?.toString() ?? '';
    final cleanFoto = rawFoto.contains('unsplash.com')
        ? (parsedSizeImages[uk] ?? kSizePresetAssets[uk] ?? 'assets/cup_16oz.jpeg')
        : rawFoto;

    return ProdukEtalase(
      id: m['id']?.toString() ?? '',
      kodeBarang: m['kodeBarang']?.toString() ?? '',
      nama: m['nama']?.toString() ?? m['name']?.toString() ?? '',
      ukuran: uk,
      material: m['material']?.toString() ?? '',
      harga: (m['harga'] as num?)?.toInt() ?? (m['price'] as num?)?.toInt() ?? 0,
      moq: m['moq']?.toString() ?? 'MOQ 1.000 pcs',
      lids: (m['lids'] as List?)?.map((e) => e.toString()).toList() ?? [],
      straws: (m['straws'] as List?)?.map((e) => e.toString()).toList() ?? [],
      fotoUrl: cleanFoto,
      fotoUrl2: m['fotoUrl2']?.toString() ?? m['img2']?.toString() ?? 'assets/cup2.jpeg',
      fotoUrl3: m['fotoUrl3']?.toString() ?? m['img3']?.toString() ?? 'assets/cup3.jpeg',
      lidFotoUrl: m['lidFotoUrl']?.toString() ?? m['lidImg']?.toString() ?? '',
      sizeImages: parsedSizeImages,
      sizes: (m['sizes'] as List?)?.map((e) => normalizeUkuranCup(e.toString())).toList() ??
          const ['12 oz', '14 oz', '16 oz', '18 oz', '22 oz'],
      tag: m['tag']?.toString() ?? '',
      aktif: (m['aktif'] as bool?) ?? (m['active'] as bool?) ?? true,
      pasanganDiatur: m['pasanganDiatur'] == true,
      spek: {
        for (final e in ((m['spek'] as Map?) ?? const {}).entries)
          e.key.toString(): {for (final s in ((e.value as Map?) ?? const {}).entries) s.key.toString(): s.value.toString()},
      },
    );
  }

  final String id;
  final String kodeBarang;
  String nama;
  String ukuran;
  String material;
  int harga;
  String moq;
  List<String> lids;
  List<String> straws;
  String fotoUrl;
  String fotoUrl2;
  String fotoUrl3;
  String lidFotoUrl;
  Map<String, String> sizeImages;
  List<String> sizes;
  String tag;
  bool aktif;

  /// Admin sudah memilih tutup & sedotan yang cocok; sinkron stok tidak menimpanya lagi.
  bool pasanganDiatur;

  /// Spesifikasi per ukuran dari master stok (label → nilai), tampil di halaman produk web. Tanpa harga.
  Map<String, Map<String, String>> spek;

  /// Ambil foto untuk ukuran tertentu (otomatis berubah sesuai ukuran yang dipilih).
  String fotoUntukUkuran(String targetUkuran) {
    return resolveCupPhotoBySize(
      targetUkuran,
      sizeImages: sizeImages,
      fallbackUrl: fotoUrl,
      defaultSize: ukuran,
    );
  }

  /// Susun 2-3 foto untuk galeri detail produk, dengan foto pertama selalu mengikuti ukuran yang dipilih.
  List<String> galeriUntukUkuran(String targetUkuran) {
    final utama = fotoUntukUkuran(targetUkuran);
    final list = <String>[utama];
    for (final kandidat in [fotoUrl2, fotoUrl3, 'assets/cup1.jpeg', 'assets/cup2.jpeg', 'assets/cup3.jpeg']) {
      if (list.length >= 3) break;
      if (kandidat.isNotEmpty && !list.contains(kandidat)) {
        list.add(kandidat);
      }
    }
    return list;
  }

  /// Bentuk yang dikirim ke web: harga tidak pernah dikirim (web hanya katalog, harga via WA),
  /// foto bawaan app "assets/x" jadi "/assets/x" supaya terbaca dari halaman web mana pun.
  Map<String, dynamic> toMap() {
    String w(String x) => x.startsWith('assets/') ? '/$x' : x;
    return {
        'id': id,
        'kodeBarang': kodeBarang,
        'nama': nama,
        'name': nama,
        'ukuran': ukuran,
        'size': ukuran,
        'sizes': sizes,
        'material': material,
        'harga': 0,
        'price': 0,
        'moq': moq,
        'lids': lids,
        'straws': straws,
        'fotoUrl': w(fotoUrl),
        'img': w(fotoUrl),
        'fotoUrl2': w(fotoUrl2),
        'img2': w(fotoUrl2),
        'fotoUrl3': w(fotoUrl3),
        'img3': w(fotoUrl3),
        'images': [w(fotoUrl), w(fotoUrl2), w(fotoUrl3)],
        'lidFotoUrl': w(lidFotoUrl),
        'lidImg': w(lidFotoUrl),
        'sizeImages': {for (final e in sizeImages.entries) e.key: w(e.value)},
        'tag': tag,
        'aktif': aktif,
        'active': aktif,
        'spek': spek,
        'pasanganDiatur': pasanganDiatur,
      };
  }
}

/// Spesifikasi satu SKU untuk halaman produk web (tanpa harga). [diameter] dari nama tutup yang cocok.
Map<String, String> spekBarang(ProductEntity p, {String? diameter}) {
  final oz = double.tryParse(RegExp(r'[\d.,]+').firstMatch(p.ukuran)?.group(0)?.replaceAll(',', '.') ?? '');
  return {
    'Kode': p.kodeBarang,
    if (oz != null && p.ukuran.toLowerCase().contains('oz')) 'Kapasitas': '${normalizeUkuranCup(p.ukuran)} (± ${(oz * 29.57).round()} ml)',
    'Diameter mulut': ?diameter,
    if (p.material.trim().isNotEmpty) 'Bahan': p.material.trim(),
    if (p.bottomType.trim().isNotEmpty) 'Bentuk dasar': p.bottomType.trim(),
    if ((p.gramasi ?? '').trim().isNotEmpty) 'Gramasi': p.gramasi!.trim(),
    if (p.uomDusToPcs > 1) 'Isi per dus': '${angka(p.uomDusToPcs)} pcs',
    if ((p.areaCetak ?? '').trim().isNotEmpty) 'Area cetak': '${p.areaCetak!.trim()} cm',
    'Minimal order': '${angka(p.moq)} pcs',
  };
}

String _idKeluarga(String material, String bentuk) =>
    'STOK-${'$material-$bentuk'.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '')}';

/// Etalase dari master stok (Odoo "Published on Website"): SKU cup aktif dikelompokkan per
/// material + bentuk jadi satu kartu web dengan pilihan ukuran; tutup dari SKU tutup.
/// Foto, deskripsi/label, sedotan, dan status tampil yang sudah diatur admin tetap dipakai.
/// Kartu manual (bukan dari stok) dibiarkan.
bool _sedotan(ProductEntity p) => RegExp(r'sedotan|straw', caseSensitive: false).hasMatch('${p.namaBarang} ${p.kodeBarang}');

/// Sedotan dari master stok (nama/kode berisi "sedotan"/"straw"), dipakai sebagai pilihan pasangan.
List<String> sedotanDariStok(Iterable<ProductEntity> stok) =>
    stok.where((p) => !p.isArchived && _sedotan(p)).map((p) => p.namaBarang).toSet().toList()..sort();

List<ProdukEtalase> gabungDenganStok(List<ProdukEtalase> lama, Iterable<ProductEntity> stok) {
  final aktif = stok.where((p) => !p.isArchived).toList();
  final tutup = (aktif.where((p) => p.kategori.toUpperCase() == 'TUTUP').map((p) => p.namaBarang).toSet().toList()..sort());
  final sedotan = sedotanDariStok(aktif);
  final keluarga = <String, List<ProductEntity>>{};
  for (final p in aktif.where((p) => p.kategori.toUpperCase() == 'BODY' && p.material.trim().isNotEmpty && !_sedotan(p))) {
    keluarga.putIfAbsent(_idKeluarga(p.material, p.bottomType), () => []).add(p);
  }
  final lamaPerId = {for (final x in lama) x.id: x};
  final hasil = <ProdukEtalase>[];
  for (final e in keluarga.entries) {
    final skus = e.value;
    final ukuran = (skus.map((p) => normalizeUkuranCup(p.ukuran)).where((u) => u.isNotEmpty).toSet().toList()
      ..sort((a, b) => (int.tryParse(a.split(' ').first) ?? 0).compareTo(int.tryParse(b.split(' ').first) ?? 0)));
    final mat = skus.first.material.trim().toUpperCase();
    final bentuk = skus.first.bottomType.trim();
    final moq = skus.map((p) => p.moq).where((m) => m > 0).fold<int?>(null, (a, m) => a == null || m < a ? m : a) ?? 1000;
    final x = lamaPerId[e.key];
    // Diameter mulut dari nama tutup (mis. "Dome 95mm"), hanya bila semua tutup sama ukurannya.
    final dia = {for (final t in tutup) ?RegExp(r'(\d+)\s*mm', caseSensitive: false).firstMatch(t)?.group(1)};
    final spek = {
      for (final p in skus)
        if (normalizeUkuranCup(p.ukuran).isNotEmpty) normalizeUkuranCup(p.ukuran): spekBarang(p, diameter: dia.length == 1 ? '${dia.single} mm' : null),
    };
    final uk = ukuran.isEmpty ? '16 oz' : (x != null && ukuran.contains(x.ukuran) ? x.ukuran : ukuran.first);
    hasil.add(ProdukEtalase(
      id: e.key,
      kodeBarang: skus.first.kodeBarang,
      nama: x?.nama ?? 'Cup $mat $bentuk'.trim(),
      ukuran: uk,
      material: mat,
      harga: 0,
      moq: 'MOQ ${angka(moq)} pcs',
      // Pasangan pilihan admin dipertahankan (tutup yang sudah tidak ada di stok dibuang); belum diatur = semua tutup.
      lids: x != null && x.pasanganDiatur ? x.lids.where(tutup.contains).toList() : tutup,
      straws: x?.straws ?? (sedotan.isNotEmpty ? sedotan : const ['Sedotan Plastik Higienis', 'Sedotan Kertas Eco-Friendly']),
      pasanganDiatur: x?.pasanganDiatur ?? false,
      fotoUrl: x?.fotoUrl ?? (kSizePresetAssets[uk] ?? 'assets/cup_16oz.jpeg'),
      fotoUrl2: x?.fotoUrl2 ?? 'assets/cup2.jpeg',
      fotoUrl3: x?.fotoUrl3 ?? 'assets/cup3.jpeg',
      lidFotoUrl: x?.lidFotoUrl ?? '',
      sizeImages: x?.sizeImages,
      sizes: ukuran.isEmpty ? [uk] : ukuran,
      tag: x?.tag ?? '',
      aktif: x?.aktif ?? true,
      spek: spek,
    ));
  }
  final dariStok = hasil.map((x) => x.id).toSet();
  return [
    ...hasil,
    for (final x in lama)
      if (!x.id.startsWith('STOK-') && !dariStok.contains(x.id)) x,
  ];
}

// Produk resmi awal IndoPack (tersinkronisasi dengan Cloud Firestore & Web Storefront)
final List<ProdukEtalase> _defaultEtalase = [
  ProdukEtalase(
    id: 'CUP-16-PP-OVAL',
    kodeBarang: 'CUP-16-PP-OVAL',
    nama: 'Cup PP 16oz Oval Terlaris',
    ukuran: '16 oz',
    material: 'PP Bening',
    harga: 750,
    moq: 'MOQ 1.000 pcs',
    lids: const [
      'Dome Lid 95mm (Cembung)',
      'Flat Lid 95mm (Datar)',
      'Strawless Lid (Kopi Panas/Cold Foam)',
    ],
    straws: const ['Sedotan Plastik Higienis', 'Sedotan Kertas Eco-Friendly'],
    fotoUrl: 'assets/cup_16oz.jpeg',
    fotoUrl2: 'assets/cup2.jpeg',
    fotoUrl3: 'assets/cup3.jpeg',
    sizes: const ['8 oz', '12 oz', '14 oz', '16 oz', '18 oz', '22 oz'],
    sizeImages: Map<String, String>.from(kSizePresetAssets),
    tag: 'Baru',
    aktif: true,
  ),
];

class MitraBrand {
  MitraBrand({
    required this.id,
    required this.name,
    this.type = 'Cafe & Beverage',
    this.city = 'Indonesia',
    required this.logo,
    this.active = true,
  });

  factory MitraBrand.fromMap(Map<dynamic, dynamic> m) {
    final rawLogo = m['logo']?.toString() ?? '';
    return MitraBrand(
      id: m['id']?.toString() ?? 'b-${DateTime.now().millisecondsSinceEpoch}',
      name: m['name']?.toString() ?? 'Mitra IndoPack',
      type: m['type']?.toString() ?? 'Cafe & Beverage',
      city: m['city']?.toString() ?? 'Indonesia',
      logo: rawLogo.isEmpty ? 'assets/logo_mitra_ipl.png' : rawLogo,
      active: (m['active'] as bool?) ?? true,
    );
  }

  final String id;
  String name;
  String type;
  String city;
  String logo;
  bool active;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'type': type,
        'city': city,
        'logo': logo,
        'active': active,
      };
}

final List<MitraBrand> _defaultBrands = [
  MitraBrand(
    id: 'brand-ipl-partner-1',
    name: 'IndoPack Partner',
    type: 'Coffee Shop & Beverage',
    city: 'Jakarta',
    logo: 'assets/logo_mitra_ipl.png',
    active: true,
  ),
  MitraBrand(
    id: 'brand-ipl-partner-2',
    name: 'IndoPack Lestari',
    type: 'Trusted Packaging Partner',
    city: 'Indonesia',
    logo: 'assets/logo_ipl.png',
    active: true,
  ),
];

class EtalaseScreen extends StatefulWidget {
  const EtalaseScreen({super.key, this.initialProducts});

  /// Opsional untuk pengujian terisolasi (widget test) tanpa bergantung pada state global.
  final List<ProdukEtalase>? initialProducts;

  @override
  State<EtalaseScreen> createState() => _EtalaseScreenState();
}

class _EtalaseScreenState extends State<EtalaseScreen> {
  static const String _webApiBase = 'https://indopack-cup-store.vercel.app/api';

  late List<ProdukEtalase> _produk;
  late List<MitraBrand> _brands;
  final Map<String, String> _selectedCardSize = {};
  String _searchQuery = '';
  String _filterKategori = 'Semua';
  String _filterUkuran = 'Semua';
  String _activeTab = 'produk'; // 'produk' | 'mitra'

  @override
  void initState() {
    super.initState();
    _muatData();
  }

  void _muatData() {
    _brands = List.from(_defaultBrands);
    if (widget.initialProducts != null) {
      _produk = List.from(widget.initialProducts!);
      for (final p in _produk) {
        _selectedCardSize[p.id] = p.ukuran;
      }
      return;
    }

    try {
      final raw = gk.local.box.get('etalase_produk_list') as List?;
      if (raw != null && raw.isNotEmpty) {
        final parsed = raw
            .map((e) => ProdukEtalase.fromMap(e as Map))
            .where((p) => !_isDummyEtalaseId(p.id))
            .toList();
        _produk = parsed.isNotEmpty ? parsed : List.from(_defaultEtalase);
      } else {
        _produk = List.from(_defaultEtalase);
      }
    } catch (_) {
      _produk = List.from(_defaultEtalase);
    }

    try {
      final rawB = gk.local.box.get('etalase_brands_list') as List?;
      if (rawB != null && rawB.isNotEmpty) {
        final parsedB = rawB.map((e) => MitraBrand.fromMap(e as Map)).toList();
        if (parsedB.isNotEmpty) _brands = parsedB;
      }
    } catch (_) {}

    for (final p in _produk) {
      _selectedCardSize[p.id] = p.ukuran;
    }

    _sinkronDariWebApi();
  }

  /// Token login Firebase staf; server toko meneruskannya ke Firestore (aturan isStaff()).
  Future<Map<String, String>> _authHeader() async {
    try {
      final t = await FirebaseAuth.instance.currentUser?.getIdToken();
      return t == null ? const {} : {'Authorization': 'Bearer $t'};
    } catch (_) {
      return const {};
    }
  }

  Future<void> _sinkronDariWebApi() async {
    if (widget.initialProducts != null) return;
    await _ambilDariWeb();
    await _sinkronDariStok(diam: true);
  }

  /// Kartu web mengikuti master stok; kirim ke web bila ada yang berubah.
  Future<void> _sinkronDariStok({bool diam = false}) async {
    final baru = gabungDenganStok(_produk, gk.repo.getAllProducts());
    final berubah = jsonEncode(baru.map((e) => e.toMap()).toList()) != jsonEncode(_produk.map((e) => e.toMap()).toList());
    if (!mounted) return;
    if (berubah) {
      setState(() {
        _produk = baru;
        for (final p in _produk) {
          _selectedCardSize.putIfAbsent(p.id, () => p.ukuran);
        }
      });
      final ok = await _simpanData();
      if (mounted) toast(context, ok ? 'Etalase diperbarui dari stok' : 'Etalase diperbarui di HP, gagal dikirim ke web');
    } else if (!diam) {
      toast(context, 'Etalase sudah sama dengan stok');
    }
  }

  Future<void> _ambilDariWeb() async {
    try {
      final res = await http
          .get(Uri.parse('$_webApiBase/products?all=1'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['success'] == true && decoded['data'] is List) {
          final apiList = (decoded['data'] as List)
              .map((e) => ProdukEtalase.fromMap(e as Map))
              .where((p) => !_isDummyEtalaseId(p.id))
              .toList();
          if (apiList.isNotEmpty && mounted) {
            setState(() {
              _produk = apiList;
              for (final item in apiList) {
                _selectedCardSize[item.id] = item.ukuran;
              }
            });
            try {
              await gk.local.box.put(
                'etalase_produk_list',
                _produk.map((e) => e.toMap()).toList(),
              );
            } catch (_) {}
          }
        }
      }
    } catch (_) {}

    try {
      final bRes = await http
          .get(Uri.parse('$_webApiBase/brands?all=1'))
          .timeout(const Duration(seconds: 6));
      if (bRes.statusCode == 200) {
        final decodedB = jsonDecode(bRes.body);
        if (decodedB is Map && decodedB['success'] == true && decodedB['data'] is List) {
          final apiBrands = (decodedB['data'] as List)
              .map((e) => MitraBrand.fromMap(e as Map))
              .where((b) => b.active)
              .toList();
          if (apiBrands.isNotEmpty && mounted) {
            setState(() {
              _brands = apiBrands;
            });
            try {
              await gk.local.box.put(
                'etalase_brands_list',
                _brands.map((e) => e.toMap()).toList(),
              );
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
  }

  /// Simpan lokal lalu kirim ke toko web. false = web gagal menerima (data tetap di HP).
  Future<bool> _simpanBrands() async {
    if (widget.initialProducts == null) {
      try {
        await gk.local.box.put(
          'etalase_brands_list',
          _brands.map((e) => e.toMap()).toList(),
        );
      } catch (_) {}
    }
    try {
      final res = await http
          .put(
            Uri.parse('$_webApiBase/brands'),
            headers: {'Content-Type': 'application/json', ...await _authHeader()},
            body: jsonEncode(_brands.map((e) => e.toMap()).toList()),
          )
          .timeout(const Duration(seconds: 6));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  /// Simpan lokal lalu kirim ke toko web. false = web gagal menerima (data tetap di HP).
  Future<bool> _simpanData() async {
    if (widget.initialProducts == null) {
      try {
        await gk.local.box.put(
          'etalase_produk_list',
          _produk.map((e) => e.toMap()).toList(),
        );
      } catch (_) {}
    }
    try {
      final res = await http
          .put(
            Uri.parse('$_webApiBase/products'),
            headers: {'Content-Type': 'application/json', ...await _authHeader()},
            body: jsonEncode(_produk.map((e) => e.toMap()).toList()),
          )
          .timeout(const Duration(seconds: 6));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  /// Unggah 3 foto produk ke penyimpanan online; web memakai alamat fotonya.
  Future<void> _aturFoto(ProdukEtalase p) async {
    await showGkSheet<void>(
      context,
      title: 'Foto ${p.nama}',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Widget slot(int i, String src) => GkTile(
              leading: SizedBox(width: 48, height: 48, child: ClipRRect(borderRadius: BorderRadius.circular(8), child: buildSmartCatalogImage(src))),
              title: 'Foto ${i + 1}${i == 0 ? ' (utama)' : ''}',
              sub: src.startsWith('http') ? 'Foto sendiri' : 'Foto bawaan',
              trailing: const Text('Ganti', style: TextStyle(color: GK.red, fontWeight: FontWeight.w700)),
              onTap: () async {
                // ambilFotoBukti sudah mengunggah; hasilnya alamat online, atau path HP bila offline.
                final url = await ambilFotoBukti(ctx, judul: 'Foto ${i + 1} ${p.nama}', folder: 'etalase');
                if (url == null) return;
                if (!url.startsWith('http')) {
                  if (ctx.mounted) toast(ctx, 'Gagal mengunggah. Pastikan ada internet lalu coba lagi.');
                  return;
                }
                set(() {
                  if (i == 0) {
                    p.fotoUrl = url;
                    p.sizeImages = {for (final k in p.sizeImages.keys) k: url};
                  } else if (i == 1) {
                    p.fotoUrl2 = url;
                  } else {
                    p.fotoUrl3 = url;
                  }
                });
                setState(() {});
                final ok = await _simpanData();
                if (ctx.mounted) toast(ctx, ok ? 'Foto tersimpan di web' : 'Foto tersimpan di HP, gagal dikirim ke web');
              },
            );
        return Column(children: [
          const Note('Foto utama dipakai untuk semua ukuran. Foto 2 dan 3 tampil di galeri detail produk.'),
          gap10,
          GkList(children: [slot(0, p.fotoUrl), slot(1, p.fotoUrl2), slot(2, p.fotoUrl3)]),
        ]);
      }),
    );
  }

  /// Pilih tutup & sedotan yang cocok untuk kartu ini (cup A: tutup 95 mm, sedotan 6 mm, dst.).
  Future<void> _aturPasangan(ProdukEtalase p) async {
    final stok = gk.repo.getAllProducts().where((x) => !x.isArchived).toList();
    final semuaTutup = stok.where((x) => x.kategori.toUpperCase() == 'TUTUP').map((x) => x.namaBarang).toSet().toList()..sort();
    final semuaSedotan = {...sedotanDariStok(stok), ...p.straws}.toList()..sort();
    final tutup = {...p.lids}, sedotan = {...p.straws};
    final baru = TextEditingController();
    final simpan = await showGkSheet<bool>(
      context,
      title: 'Pasangan ${p.nama}',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Note('Centang tutup dan sedotan yang cocok dengan cup ini. Hanya yang dicentang tampil di web.'),
          const SectionHeader('Tutup'),
          if (semuaTutup.isEmpty) const Text('Belum ada barang kategori TUTUP di stok.', style: tMuted),
          for (final t in semuaTutup) CheckRow(title: t, value: tutup.contains(t), onChanged: (v) => set(() => v ? tutup.add(t) : tutup.remove(t))),
          const SectionHeader('Sedotan'),
          for (final s in semuaSedotan) CheckRow(title: s, value: sedotan.contains(s), onChanged: (v) => set(() => v ? sedotan.add(s) : sedotan.remove(s))),
          Row(children: [
            Expanded(child: GkField(label: 'Sedotan lain (mis. Sedotan 6 mm hitam)', controller: baru, white: true)),
            const SizedBox(width: 8),
            GkButton('Tambah', kind: BtnKind.outline, onTap: () {
              final v = baru.text.trim();
              if (v.isEmpty) return;
              set(() {
                if (!semuaSedotan.contains(v)) semuaSedotan.add(v);
                sedotan.add(v);
                baru.clear();
              });
            }),
          ]),
          const SizedBox(height: 16),
          GkButton('Simpan pasangan', wide: true, onTap: () => Navigator.pop(ctx, true)),
        ]);
      }),
    );
    if (simpan != true || !mounted) return;
    setState(() {
      p.lids = semuaTutup.where(tutup.contains).toList();
      p.straws = semuaSedotan.where(sedotan.contains).toList();
      p.pasanganDiatur = true;
    });
    final ok = await _simpanData();
    if (mounted) toast(context, ok ? 'Pasangan tersimpan di web' : 'Tersimpan di HP, gagal dikirim ke web');
  }

  Future<void> _konfirmasiHapus(ProdukEtalase p) async {
    if (p.id.startsWith('STOK-')) {
      setState(() => p.aktif = false);
      final ok = await _simpanData();
      if (mounted) toast(context, ok ? '${p.nama} disembunyikan dari web (barang stok tidak dihapus)' : 'Tersimpan di HP, gagal dikirim ke web');
      return;
    }
    final ok = await confirmDialog(
      context,
      title: 'Hapus Produk dari Toko?',
      message: 'Produk "${p.nama}" akan langsung dihapus dari etalase online pembeli.',
      yes: 'Hapus Produk',
      icon: Icons.delete_outline,
    );
    if (!ok || !mounted) return;

    setState(() {
      _produk.removeWhere((item) => item.id == p.id);
      _selectedCardSize.remove(p.id);
    });
    if (!await _simpanData() && mounted) toast(context, 'Tersimpan di HP, tapi gagal dikirim ke toko web. Coba lagi saat online.');
    if (mounted) {
      toast(context, 'Produk "${p.nama}" dihapus dari etalase');
    }
  }

  /// Modal Detail Produk & Preview Interaktif (Identik dengan Web: Galeri 2-3 Foto, Ganti Ukuran -> Ganti Foto, Kontainer Tutup Cup Foto Asli, & Tombol Pesan WA Kompak).
  void _bukaDetailProduk(ProdukEtalase p, {String? initialSize}) {
    String selectedSize = initialSize ?? _selectedCardSize[p.id] ?? p.ukuran;
    if (!p.sizes.contains(selectedSize)) {
      selectedSize = p.sizes.isNotEmpty ? p.sizes.first : '16 oz';
    }
    String selectedLid = p.lids.isNotEmpty ? p.lids.first : 'Flat Lid 95mm (Datar)';
    String selectedStraw = p.straws.isNotEmpty ? p.straws.first : 'Sedotan Plastik Higienis';
    int activePhotoIdx = 0;
    int quantity = 1000;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) {
          final galeri = p.galeriUntukUkuran(selectedSize);
          final safeIdx = activePhotoIdx < galeri.length ? activePhotoIdx : 0;
          final currentPhoto = galeri[safeIdx];
          final currentLidPhoto = getLidAssetByType(selectedLid, p.lidFotoUrl);

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.9,
            minChildSize: 0.6,
            maxChildSize: 0.95,
            builder: (context, scrollCtrl) => SingleChildScrollView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Detail
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          p.nama,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: GK.ink,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, color: GK.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // 1. KONTAINER FOTO UTAMA CUP (4:3, Otomatis Berubah Saat Ukuran Diganti)
                  AspectRatio(
                    aspectRatio: 4 / 3,
                    child: Container(
                      decoration: BoxDecoration(
                        color: GK.ground,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: GK.line),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          buildSmartCatalogImage(
                            currentPhoto,
                            key: ValueKey('detail_main_${selectedSize}_${safeIdx}_$currentPhoto'),
                          ),
                          // Badge Ukuran Aktif & Tag
                          Positioned(
                            top: 12,
                            left: 12,
                            child: Row(
                              children: [
                                if (p.tag.isNotEmpty) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: GK.red,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      p.tag,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Container(
                                  key: const Key('detail_active_size_badge'),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: Colors.black87,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    'Ukuran: $selectedSize',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Badge Material
                          Positioned(
                            top: 12,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: GK.line),
                              ),
                              child: Text(
                                p.material,
                                style: const TextStyle(
                                  color: GK.ink,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          // Indikator Halaman Galeri 2-3 Foto
                          Positioned(
                            bottom: 10,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  '${safeIdx + 1} / ${galeri.length} • $selectedSize',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 2. THUMBNAIL GALERI 2-3 FOTO PRODUK
                  Row(
                    children: List.generate(galeri.length, (idx) {
                      final isActiveThumb = safeIdx == idx;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: idx < galeri.length - 1 ? 8 : 0),
                          child: GestureDetector(
                            onTap: () => setDState(() => activePhotoIdx = idx),
                            child: AspectRatio(
                              aspectRatio: 4 / 3,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isActiveThumb ? GK.red : GK.line,
                                    width: isActiveThumb ? 2.2 : 1,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    buildSmartCatalogImage(galeri[idx]),
                                    Positioned(
                                      bottom: 4,
                                      right: 4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.black54,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          idx == 0 ? 'Cup $selectedSize' : 'Sudut ${idx + 1}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 16),

                  // 3. PILIH UKURAN CUP (Otomatis Mengubah Foto Produk)
                  const Text(
                    '1. PILIH UKURAN CUP (FOTO OTOMATIS BERUBAH)',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GK.ink),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: p.sizes.map((sz) {
                      final isSel = selectedSize == sz;
                      return ChoiceChip(
                        key: Key('detail_size_chip_$sz'),
                        selected: isSel,
                        label: Text(sz),
                        labelStyle: TextStyle(
                          color: isSel ? Colors.white : GK.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        selectedColor: GK.red,
                        backgroundColor: Colors.white,
                        checkmarkColor: Colors.white,
                        onSelected: (_) {
                          setDState(() {
                            selectedSize = sz;
                            activePhotoIdx = 0; // Kembali ke foto ukuran terpilih
                          });
                          setState(() {
                            _selectedCardSize[p.id] = sz;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  // 4. PASANGAN TUTUP CUP (LID)
                  const Text(
                    '2. PASANGAN TUTUP (LID)',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GK.ink),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ...p.lids,
                      if (!p.lids.contains('Tanpa Tutup')) 'Tanpa Tutup',
                    ].map((lid) {
                      final isSel = selectedLid == lid;
                      return ChoiceChip(
                        selected: isSel,
                        label: Text(lid),
                        labelStyle: TextStyle(
                          color: isSel ? Colors.white : GK.ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        selectedColor: GK.red,
                        backgroundColor: Colors.white,
                        checkmarkColor: Colors.white,
                        onSelected: (_) => setDState(() => selectedLid = lid),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // 5. KONTAINER FOTO TUTUP CUP (SAMA PERSIS DENGAN KONTAINER CUP, REAL FOTO BUKAN IKON)
                  if (selectedLid != 'Tanpa Tutup') ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'FOTO TUTUP CUP ($selectedLid)',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: GK.ink,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: GK.okSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Food Grade 95mm',
                            style: TextStyle(
                              color: GK.okDeep,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    AspectRatio(
                      aspectRatio: 4 / 3,
                      child: Container(
                        decoration: BoxDecoration(
                          color: GK.ground,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: GK.line),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            buildSmartCatalogImage(
                              currentLidPhoto,
                              key: ValueKey('detail_lid_$currentLidPhoto'),
                            ),
                            Positioned(
                              top: 10,
                              left: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: GK.red,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Text(
                                  'Pasangan Tutup',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  selectedLid,
                                  style: const TextStyle(
                                    color: GK.ink,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // 6. BARIS JUMLAH & TOMBOL PESAN SEKARANG KOMPAK LANGSUNG KE WHATSAPP
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: GK.ground,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: GK.line),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: quantity > 500
                                  ? () => setDState(() => quantity -= 250)
                                  : null,
                              icon: const Icon(Icons.remove_circle_outline, size: 20),
                            ),
                            Text(
                              '${angka(quantity)} pcs',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: GK.ink,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setDState(() => quantity += 250),
                              icon: const Icon(Icons.add_circle_outline, size: 20),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: GK.red,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                            elevation: 0,
                          ),
                          onPressed: () async {
                            final msg = Uri.encodeComponent(
                              'Halo IndoPack Lestari, saya ingin pesan cetak cup custom:\n\n'
                              '• Produk: ${p.nama}\n'
                              '• Ukuran: $selectedSize\n'
                              '• Material: ${p.material}\n'
                              '• Pasangan Tutup: $selectedLid\n'
                              '• Pilihan Sedotan: $selectedStraw\n'
                              '• Jumlah Pesanan: ${angka(quantity)} pcs\n\n'
                              'Mohon info penawaran harga resmi. Terima kasih!',
                            );
                            final uri = Uri.parse('https://wa.me/6285228107178?text=$msg');
                            try {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            } catch (_) {}
                          },
                          icon: const Icon(Icons.shopping_cart_outlined, size: 16),
                          label: const Text(
                            'Pesan via WhatsApp',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _tambahProdukModal() {
    List<ProductEntity> semuaBarang = [];
    try {
      semuaBarang = gk.repo.getAllProducts();
    } catch (_) {}

    final daftarCup = semuaBarang.where((b) {
      final kat = b.kategori.toUpperCase();
      return kat == 'CUP' ||
          kat == 'BARANG JADI' ||
          (!b.isArchived && kat != 'TUTUP' && kat != 'DUS' && kat != 'SEDOTAN');
    }).toList();

    final opsiBarang = daftarCup.isNotEmpty
        ? daftarCup
        : (semuaBarang.isNotEmpty
            ? semuaBarang.where((b) => !b.isArchived).toList()
            : [
                const ProductEntity(
                  kodeBarang: 'CUP-12-PP-OVAL',
                  namaBarang: 'Cup PP 12oz Oval Kopi',
                  ukuran: '12 oz',
                  material: 'PP Bening',
                  hargaJual: 650,
                ),
                const ProductEntity(
                  kodeBarang: 'CUP-14-PP-OVAL',
                  namaBarang: 'Cup PP 14oz Oval Sedang',
                  ukuran: '14 oz',
                  material: 'PP Bening',
                  hargaJual: 700,
                ),
                const ProductEntity(
                  kodeBarang: 'CUP-16-PP-OVAL',
                  namaBarang: 'Cup PP 16oz Oval Terlaris',
                  ukuran: '16 oz',
                  material: 'PP Bening',
                  hargaJual: 750,
                ),
                const ProductEntity(
                  kodeBarang: 'CUP-18-PP-OVAL',
                  namaBarang: 'Cup PP 18oz Oval Medium-Large',
                  ukuran: '18 oz',
                  material: 'PP Bening',
                  hargaJual: 800,
                ),
                const ProductEntity(
                  kodeBarang: 'CUP-22-PP-OVAL',
                  namaBarang: 'Cup PP 22oz Oval Jumbo',
                  ukuran: '22 oz',
                  material: 'PP Bening',
                  hargaJual: 880,
                ),
              ]);

    ProductEntity cupDipilih = opsiBarang.first;
    String ukuranDipilih = normalizeUkuranCup(cupDipilih.ukuran);
    String nama = cupDipilih.namaBarang;
    int harga = cupDipilih.hargaJual > 0
        ? cupDipilih.hargaJual.round()
        : (cupDipilih.harga > 0 ? cupDipilih.harga.round() : 750);
    String moq = 'MOQ ${angka(cupDipilih.moq)} pcs';
    final Map<String, String> sizePhotos = Map<String, String>.from(kSizePresetAssets);
    String fotoUrl = sizePhotos[ukuranDipilih] ?? 'assets/cup_16oz.jpeg';
    String lidPreviewType = 'Flat Lid 95mm (Datar)';
    String tagDipilih = 'Baru';

    final tutupGudang = semuaBarang
        .where((b) => b.kategori.toUpperCase() == 'TUTUP' && !b.isArchived)
        .map((b) => b.namaBarang)
        .toList();
    final defaultTutup = tutupGudang.isNotEmpty
        ? tutupGudang
        : ['Dome Lid 95mm (Cembung)', 'Flat Lid 95mm (Datar)', 'Strawless Lid 95mm'];
    final Set<String> tutupDipilih = {defaultTutup.first};

    String filterModal = '';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) {
          final listFilter = opsiBarang
              .where(
                (b) =>
                    filterModal.isEmpty ||
                    b.namaBarang.toLowerCase().contains(filterModal.toLowerCase()) ||
                    b.kodeBarang.toLowerCase().contains(filterModal.toLowerCase()),
              )
              .toList();

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 24,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Tambah Produk ke Etalase',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: GK.ink),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close, color: GK.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '1. Pilih cup dari master gudang (Foto otomatis berubah sesuai ukuran cup):',
                    style: TextStyle(fontSize: 12, color: GK.muted),
                  ),
                  const SizedBox(height: 10),

                  // Search Box Cup Gudang
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'Cari nama atau kode cup...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20, color: GK.muted),
                      filled: true,
                      fillColor: GK.ground,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (v) => setMState(() => filterModal = v),
                  ),
                  const SizedBox(height: 10),

                  // List Pemilih Cup Gudang
                  Container(
                    height: 140,
                    decoration: BoxDecoration(
                      color: GK.ground,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: GK.line),
                    ),
                    child: listFilter.isEmpty
                        ? const Center(
                            child: Text(
                              'Cup tidak ditemukan',
                              style: TextStyle(color: GK.muted, fontSize: 12),
                            ),
                          )
                        : ListView.separated(
                            itemCount: listFilter.length,
                            separatorBuilder: (c, i) => const Divider(height: 1, color: GK.line),
                            itemBuilder: (context, idx) {
                              final item = listFilter[idx];
                              final selected = item.kodeBarang == cupDipilih.kodeBarang;
                              return ListTile(
                                dense: true,
                                selected: selected,
                                selectedTileColor: GK.redSoft,
                                leading: Icon(
                                  Icons.inventory_2_outlined,
                                  size: 18,
                                  color: selected ? GK.red : GK.muted,
                                ),
                                title: Text(
                                  item.namaBarang,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                    color: selected ? GK.red : GK.ink,
                                  ),
                                ),
                                subtitle: Text(
                                  '${item.ukuran} · ${item.material} · Stok: ${angka(item.stockQty)}',
                                  style: const TextStyle(fontSize: 11, color: GK.muted),
                                ),
                                onTap: () {
                                  setMState(() {
                                    cupDipilih = item;
                                    ukuranDipilih = normalizeUkuranCup(item.ukuran);
                                    nama = item.namaBarang;
                                    harga = item.hargaJual > 0
                                        ? item.hargaJual.round()
                                        : (item.harga > 0 ? item.harga.round() : 750);
                                    moq = 'MOQ ${angka(item.moq)} pcs';
                                    fotoUrl = sizePhotos[ukuranDipilih] ?? 'assets/cup_16oz.jpeg';
                                  });
                                },
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 14),

                  // Pemilih Ukuran Cup & Live Preview Foto Cup + Foto Tutup Cup (Kontainer 4:3 Sama Persis)
                  const Text(
                    '2. Pilih Ukuran Cup & Preview Foto Produk + Tutup Cup:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: ['8 oz', '12 oz', '14 oz', '16 oz', '18 oz', '22 oz'].map((sz) {
                      final isSel = ukuranDipilih == sz;
                      return ChoiceChip(
                        key: Key('modal_size_chip_$sz'),
                        selected: isSel,
                        label: Text(sz),
                        labelStyle: TextStyle(
                          color: isSel ? Colors.white : GK.ink,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                        selectedColor: GK.red,
                        backgroundColor: GK.ground,
                        checkmarkColor: Colors.white,
                        onSelected: (_) {
                          setMState(() {
                            ukuranDipilih = sz;
                            fotoUrl = sizePhotos[sz] ?? 'assets/cup_16oz.jpeg';
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),

                  // 2 Kontainer Kembar (Kiri: Foto Produk Cup Sesuai Ukuran, Kanan: Foto Tutup Cup Asli)
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Foto Cup ($ukuranDipilih)',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: GK.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            AspectRatio(
                              aspectRatio: 4 / 3,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: GK.ground,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: GK.red, width: 1.5),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    buildSmartCatalogImage(
                                      fotoUrl,
                                      key: ValueKey('modal_cup_photo_${ukuranDipilih}_$fotoUrl'),
                                    ),
                                    Positioned(
                                      top: 6,
                                      left: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.black87,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          ukuranDipilih,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Foto Tutup Cup',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: GK.okDeep,
                              ),
                            ),
                            const SizedBox(height: 4),
                            AspectRatio(
                              aspectRatio: 4 / 3,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: GK.ground,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: GK.ok, width: 1.5),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    buildSmartCatalogImage(
                                      getLidAssetByType(lidPreviewType),
                                      key: ValueKey('modal_lid_photo_$lidPreviewType'),
                                    ),
                                    Positioned(
                                      top: 6,
                                      left: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: GK.okDeep,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'Tutup 95mm',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Smart Match Tutup
                  const Text(
                    '3. Pasangan Tutup Cocok (Smart Matching):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: defaultTutup.map((t) {
                      final dip = tutupDipilih.contains(t);
                      return FilterChip(
                        selected: dip,
                        label: Text(t),
                        labelStyle: TextStyle(
                          color: dip ? Colors.white : GK.ink,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                        selectedColor: GK.red,
                        backgroundColor: GK.ground,
                        checkmarkColor: Colors.white,
                        onSelected: (val) {
                          setMState(() {
                            if (val) {
                              tutupDipilih.add(t);
                              lidPreviewType = t;
                            } else if (tutupDipilih.length > 1) {
                              tutupDipilih.remove(t);
                              lidPreviewType = tutupDipilih.first;
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  // MOQ (harga tidak ditampilkan di web: diskusi harga lewat WA)
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: moq,
                          decoration: InputDecoration(
                            labelText: 'Minimal Order',
                            filled: true,
                            fillColor: GK.ground,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onChanged: (v) => moq = v,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Pilihan Tag
                  Row(
                    children: [
                      const Text(
                        'Tag Produk: ',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: GK.ink),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: tagDipilih,
                          items: ['Baru', 'Terlaris', 'Hemat', 'Jumbo', 'Eksklusif']
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(t, style: const TextStyle(fontSize: 13)),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setMState(() => tagDipilih = v ?? 'Baru'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Tombol Terbitkan
                  GkButton(
                    'Terbitkan ke Etalase Toko Web',
                    wide: true,
                    icon: Icons.cloud_upload_outlined,
                    onTap: () async {
                      final itemBaru = ProdukEtalase(
                        id: 'cup-${DateTime.now().millisecondsSinceEpoch}',
                        kodeBarang: cupDipilih.kodeBarang,
                        nama: nama,
                        ukuran: ukuranDipilih,
                        material: cupDipilih.material.isNotEmpty ? cupDipilih.material : 'PP Bening',
                        harga: harga,
                        moq: moq,
                        lids: tutupDipilih.toList(),
                        straws: ['Sedotan Plastik Higienis'],
                        fotoUrl: fotoUrl,
                        sizeImages: Map<String, String>.from(sizePhotos),
                        tag: tagDipilih,
                        aktif: true,
                      );
                      setState(() {
                        _produk.insert(0, itemBaru);
                        _selectedCardSize[itemBaru.id] = itemBaru.ukuran;
                      });
                      if (!await _simpanData() && mounted) toast(context, 'Tersimpan di HP, tapi gagal dikirim ke toko web. Coba lagi saat online.');
                      if (!mounted) return;
                      if (ctx.mounted) Navigator.pop(ctx);
                      toast(context, 'Produk "$nama" berhasil diterbitkan ke etalase');
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _tambahBrandModal() {
    String namaBrand = '';
    String jenisUsaha = 'Coffee Shop';
    String kota = 'Jakarta';
    String logoUrl = 'assets/logo_mitra_ipl.png';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setBState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Tambah Logo Mitra / Customer',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: GK.ink),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: GK.muted),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                decoration: InputDecoration(
                  labelText: 'Nama Brand Customer',
                  hintText: 'Contoh: Kopi Nusantara',
                  filled: true,
                  fillColor: GK.ground,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => namaBrand = v,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: jenisUsaha,
                      decoration: InputDecoration(
                        labelText: 'Jenis Usaha',
                        filled: true,
                        fillColor: GK.ground,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (v) => jenisUsaha = v,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      initialValue: kota,
                      decoration: InputDecoration(
                        labelText: 'Kota',
                        filled: true,
                        fillColor: GK.ground,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (v) => kota = v,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                initialValue: logoUrl,
                decoration: InputDecoration(
                  labelText: 'URL / Path Logo Customer',
                  filled: true,
                  fillColor: GK.ground,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => setBState(() => logoUrl = v.trim()),
              ),
              const SizedBox(height: 16),
              GkButton(
                'Simpan & Tayangkan Logo Customer',
                wide: true,
                icon: Icons.verified_outlined,
                onTap: () async {
                  final baru = MitraBrand(
                    id: 'b-${DateTime.now().millisecondsSinceEpoch}',
                    name: namaBrand.trim().isEmpty ? 'Mitra IndoPack' : namaBrand.trim(),
                    type: jenisUsaha.trim(),
                    city: kota.trim(),
                    logo: logoUrl.isEmpty ? 'assets/logo_mitra_ipl.png' : logoUrl,
                    active: true,
                  );
                  setState(() {
                    _brands.insert(0, baru);
                  });
                  if (!await _simpanBrands() && mounted) toast(context, 'Tersimpan di HP, tapi gagal dikirim ke toko web. Coba lagi saat online.');
                  if (!mounted) return;
                  if (ctx.mounted) Navigator.pop(ctx);
                  toast(context, 'Logo customer "${baru.name}" berhasil ditambahkan');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final aktifCount = _produk.where((p) => p.aktif).length;

    final daftarTampil = _produk.where((p) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        if (!p.nama.toLowerCase().contains(q) && !p.kodeBarang.toLowerCase().contains(q)) {
          return false;
        }
      }
      if (_filterKategori != 'Semua') {
        if (!p.material.toLowerCase().contains(_filterKategori.toLowerCase())) {
          return false;
        }
      }
      if (_filterUkuran != 'Semua') {
        if (p.ukuran != _filterUkuran && !p.sizes.contains(_filterUkuran)) {
          return false;
        }
      }
      return true;
    }).toList();

    return GkPage(
      title: 'Etalase Toko Web',
      subtitle: '$aktifCount produk aktif · ${_brands.where((b) => b.active).length} logo customer',
      back: true,
      actions: [
        if (_activeTab != 'mitra') GkIconButton(icon: Icons.sync_rounded, label: 'Sinkron dari stok', onTap: _sinkronDariStok),
        GkIconButton(
          icon: Icons.add_rounded,
          label: _activeTab == 'mitra' ? 'Tambah Logo' : 'Tambah',
          onTap: _activeTab == 'mitra' ? _tambahBrandModal : _tambahProdukModal,
        ),
      ],
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
      children: [
        // Ringkasan Banner
        GkCard(
          leaf: true,
          tone: Tone.sky,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Katalog Toko Online & E-Commerce',
                style: TextStyle(color: GK.skySoft, fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                '$aktifCount Produk · ${_brands.where((b) => b.active).length} Logo Customer',
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                'Kelola produk katalog cup dan logo mitra customer yang tampil serentak di Web Storefront & HP.',
                style: TextStyle(color: Color(0xD0FFFFFF), fontSize: 12, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Tab Switcher: Katalog Produk Cup vs Logo Mitra & Klien (Customer)
        Row(
          children: [
            Expanded(
              child: FilterChip(
                key: const Key('tab_katalog_produk'),
                selected: _activeTab == 'produk',
                label: Text('Katalog Produk (${_produk.length})'),
                labelStyle: TextStyle(
                  color: _activeTab == 'produk' ? Colors.white : GK.ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
                selectedColor: GK.red,
                backgroundColor: Colors.white,
                checkmarkColor: Colors.white,
                onSelected: (_) => setState(() => _activeTab = 'produk'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilterChip(
                key: const Key('tab_logo_customer'),
                selected: _activeTab == 'mitra',
                label: Text('Logo Customer (${_brands.length})'),
                labelStyle: TextStyle(
                  color: _activeTab == 'mitra' ? Colors.white : GK.ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
                selectedColor: GK.red,
                backgroundColor: Colors.white,
                checkmarkColor: Colors.white,
                onSelected: (_) => setState(() => _activeTab = 'mitra'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Tampilan Logo Customer / Mitra
        if (_activeTab == 'mitra') ...[
          GkCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TRUSTED BY THE BEST',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: GK.muted,
                              letterSpacing: 1.2,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Logo Mitra & Brand Customer',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: GK.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GkButton(
                      'Tambah Logo',
                      icon: Icons.add_photo_alternate_outlined,
                      onTap: _tambahBrandModal,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 20,
                  runSpacing: 16,
                  alignment: WrapAlignment.center,
                  children: _brands.map((b) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 120,
                          height: 64,
                          child: buildSmartCatalogImage(
                            b.logo,
                            key: ValueKey('brand_logo_${b.id}_${b.logo}'),
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          b.name,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: GK.ink,
                          ),
                        ),
                        Text(
                          '${b.type} · ${b.city}',
                          style: const TextStyle(fontSize: 10, color: GK.muted),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        if (_activeTab == 'produk') ...[

        // Pencarian
        GkSearch(
          hint: 'Cari produk etalase...',
          onChanged: (q) => setState(() => _searchQuery = q),
        ),
        const SizedBox(height: 10),

        // Filter Ukuran Cup (Otomatis Mengubah Foto Seluruh Kartu Produk)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: ['Semua', '8 oz', '12 oz', '14 oz', '16 oz', '18 oz', '22 oz'].map((uk) {
              final isSel = _filterUkuran == uk;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  key: Key('filter_ukuran_chip_$uk'),
                  selected: isSel,
                  label: Text(uk == 'Semua' ? 'Semua Ukuran' : uk),
                  labelStyle: TextStyle(
                    color: isSel ? Colors.white : GK.ink,
                    fontSize: 12,
                    fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                  ),
                  selectedColor: GK.red,
                  backgroundColor: Colors.white,
                  checkmarkColor: Colors.white,
                  onSelected: (_) {
                    setState(() {
                      _filterUkuran = uk;
                      if (uk != 'Semua') {
                        for (final prod in _produk) {
                          _selectedCardSize[prod.id] = uk;
                        }
                      }
                    });
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),

        // Kategori Material Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: ['Semua', 'PP Bening', 'PP Dof', 'Paper Cup', 'PET'].map((kat) {
              final isSel = _filterKategori == kat;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  selected: isSel,
                  label: Text(kat),
                  labelStyle: TextStyle(
                    color: isSel ? Colors.white : GK.ink,
                    fontSize: 12,
                    fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                  ),
                  selectedColor: GK.red,
                  backgroundColor: Colors.white,
                  checkmarkColor: Colors.white,
                  onSelected: (val) => setState(() => _filterKategori = kat),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),

        // List Produk
        if (daftarTampil.isEmpty)
          const EmptyState(
            icon: Icons.storefront_outlined,
            title: 'Tidak ada produk etalase',
            message: 'Gunakan tombol + di atas untuk menambahkan cup gudang ke etalase toko web.',
          )
        else
          for (final p in daftarTampil) ...[
            Builder(
              builder: (context) {
                final ukuranAktif = _selectedCardSize[p.id] ?? p.ukuran;
                final fotoAktif = p.fotoUntukUkuran(ukuranAktif);
                final lidUtama = p.lids.isNotEmpty ? p.lids.first : 'Flat Lid 95mm (Datar)';
                final fotoTutup = getLidAssetByType(lidUtama, p.lidFotoUrl);

                return GkCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Produk, Foto Cup (Sesuai Ukuran Terpilih), & Foto Tutup Cup
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _bukaDetailProduk(p, initialSize: ukuranAktif),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Kontainer Foto Produk Cup (Berubah sesuai ukuranAktif)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 96,
                                height: 72,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    buildSmartCatalogImage(
                                      fotoAktif,
                                      key: ValueKey('card_cup_photo_${p.id}_${ukuranAktif}_$fotoAktif'),
                                    ),
                                    Positioned(
                                      bottom: 4,
                                      left: 4,
                                      child: Container(
                                        key: Key('card_size_badge_${p.id}'),
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.black87,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          ukuranAktif,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Kontainer Foto Tutup Cup (Kontainer seragam dengan cup, bukan ikon)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 72,
                                height: 72,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    buildSmartCatalogImage(
                                      fotoTutup,
                                      key: ValueKey('card_lid_photo_${p.id}_$fotoTutup'),
                                    ),
                                    Positioned(
                                      bottom: 4,
                                      left: 4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: GK.okDeep,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: const Text(
                                          'Tutup',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 8,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (p.tag.isNotEmpty) ...[
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: GK.red,
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            p.tag,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Expanded(
                                        child: Text(
                                          p.nama,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: GK.ink,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Ukuran: $ukuranAktif · ${p.material} · ${p.moq}',
                                    style: const TextStyle(fontSize: 11, color: GK.muted),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    p.id.startsWith('STOK-') ? 'Dari stok · ${p.sizes.length} ukuran' : 'Kartu manual',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: GK.ok),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Pemilih Ukuran Cup Langsung pada Kartu (Ganti Ukuran -> Foto Otomatis Berubah)
                      Row(
                        children: [
                          const Text(
                            'Pilih Ukuran: ',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: GK.ink),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: p.sizes.map((sz) {
                                final isSelectedSize = ukuranAktif == sz;
                                return InkWell(
                                  key: Key('card_size_chip_${p.id}_$sz'),
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () {
                                    setState(() {
                                      _selectedCardSize[p.id] = sz;
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isSelectedSize ? GK.red : GK.ground,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isSelectedSize ? GK.red : GK.line,
                                      ),
                                    ),
                                    child: Text(
                                      sz,
                                      style: TextStyle(
                                        color: isSelectedSize ? Colors.white : GK.ink,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Pasangan Tutup
                      if (p.lids.isNotEmpty) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: p.lids.map((lid) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: GK.okSoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                lid,
                                style: const TextStyle(
                                  color: GK.okDeep,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                      ],

                      const Divider(height: 1, color: GK.line),
                      const SizedBox(height: 8),

                      // Baris Aksi: Switch, Detail & Hapus
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Switch.adaptive(
                                value: p.aktif,
                                activeTrackColor: GK.ok,
                                onChanged: (val) async {
                                  setState(() => p.aktif = val);
                                  if (!await _simpanData() && mounted) toast(this.context, 'Tersimpan di HP, tapi gagal dikirim ke toko web. Coba lagi saat online.');
                                },
                              ),
                              Text(
                                p.aktif ? 'Tampil di Web' : 'Disembunyikan',
                                style: TextStyle(
                                  color: p.aktif ? GK.ok : GK.muted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          GkButton('Detail', kind: BtnKind.outline, icon: Icons.visibility_outlined, onTap: () => _bukaDetailProduk(p, initialSize: ukuranAktif)),
                          GkButton('Foto', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, onTap: () => _aturFoto(p)),
                          GkButton('Pasangan', kind: BtnKind.outline, icon: Icons.link_rounded, onTap: () => _aturPasangan(p)),
                          if (!p.id.startsWith('STOK-'))
                            GkButton('Hapus', kind: BtnKind.outline, icon: Icons.delete_outline, onTap: () => _konfirmasiHapus(p)),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}
