// Entitas data GudangKu Admin (1:1 dengan Entities.kt di aplikasi Kotlin).
// Semua nama field disamakan persis dengan skema Room & Cloud Firestore `indopack-lestari`.

part 'entities_json.g.dart';

class ResepBahan {
  final String kodeBahan;
  final String namaBahan;
  final double qtyPerPcs;
  final String satuan;

  const ResepBahan({
    required this.kodeBahan,
    this.namaBahan = '',
    required this.qtyPerPcs,
    this.satuan = 'PCS',
  });

  ResepBahan copyWith({
    String? kodeBahan,
    String? namaBahan,
    double? qtyPerPcs,
    String? satuan,
  }) =>
      ResepBahan(
        kodeBahan: kodeBahan ?? this.kodeBahan,
        namaBahan: namaBahan ?? this.namaBahan,
        qtyPerPcs: qtyPerPcs ?? this.qtyPerPcs,
        satuan: satuan ?? this.satuan,
      );

  Map<String, Object?> toJson() => {
        'kodeBahan': kodeBahan,
        'namaBahan': namaBahan,
        'qtyPerPcs': qtyPerPcs,
        'satuan': satuan,
      };

  factory ResepBahan.fromJson(Map<String, dynamic> m) => ResepBahan(
        kodeBahan: m['kodeBahan'] as String? ?? '',
        namaBahan: m['namaBahan'] as String? ?? '',
        qtyPerPcs: (m['qtyPerPcs'] as num?)?.toDouble() ?? 0.0,
        satuan: m['satuan'] as String? ?? 'PCS',
      );

  @override
  bool operator ==(Object other) =>
      other is ResepBahan &&
      other.kodeBahan == kodeBahan &&
      other.namaBahan == namaBahan &&
      (other.qtyPerPcs - qtyPerPcs).abs() < 1e-9 &&
      other.satuan == satuan;

  @override
  int get hashCode => Object.hash(kodeBahan, namaBahan, qtyPerPcs, satuan);
}

List<ResepBahan> bacaResepDariCatatan(String? catatan) {
  if (catatan == null || catatan.trim().isEmpty) return const [];
  var isi = catatan;
  final idx = isi.indexOf('[BAHAN:');
  if (idx != -1) {
    final end = isi.indexOf(']', idx);
    if (end != -1) {
      isi = isi.substring(idx + '[BAHAN:'.length, end);
    }
  }
  final out = <ResepBahan>[];
  for (final raw in isi.split(RegExp(r'[;,\n]'))) {
    final p = raw.split(RegExp(r'[:=]'));
    if (p.length != 2) continue;
    final kode = p[0].trim();
    final qty = double.tryParse(p[1].trim().replaceAll(',', '.'));
    if (kode.isNotEmpty && qty != null && qty > 0) {
      out.add(ResepBahan(kodeBahan: kode, qtyPerPcs: qty));
    }
  }
  return out;
}

class ProductEntity {
  final String kodeBarang;
  final String namaBarang;
  final String merk;
  final String material;
  final String bottomType;
  final String model;
  final String ukuran;
  final String? gramasi;
  final String warna;
  final double harga;
  final int stockQty;
  final String kategori;
  final String unit;
  final int reorderPoint;
  final double hargaBeli;
  final double hargaJual;
  final bool isHargaBeliEstimasi;
  final int uomDusToPcs;

  /// Kardus (Odoo: product packaging): ukuran luar dalam cm dan berat 1 dus penuh dalam kg.
  final double dusPanjang, dusLebar, dusTinggi, dusBerat;

  double get volumeDusCm3 => dusPanjang * dusLebar * dusTinggi;
  bool get dusLengkap => dusPanjang > 0 && dusLebar > 0 && dusTinggi > 0 && dusBerat > 0;

  /// Pack (kemasan kecil di dalam dus): isi pcs, ukuran luar cm, berat 1 pack kg. Sisa pesanan bisa dikirim per pack.
  final int packIsi;
  final double packPanjang, packLebar, packTinggi, packBerat;

  double get volumePackCm3 => packPanjang * packLebar * packTinggi;
  bool get packLengkap => packIsi > 0 && volumePackCm3 > 0 && packBerat > 0;

  /// Odoo: product weight (gram per pcs) + packaging (kemasan bersama). '' / null = data kardus diisi manual di atas.
  final String? kemasanId;
  final double beratPerPcs;

  /// Spesifikasi cup (mm): diameter atas/bawah dan tinggi. Gramatur = [beratPerPcs].
  final double diameterAtas, diameterBawah, tinggiCup;
  final int? _moq;
  int get moq => _moq ?? (kategori.toUpperCase() == 'TUTUP' ? 0 : 1000);
  /// MOQ diisi sendiri (bukan angka bawaan).
  bool get moqDiisi => _moq != null;
  final int stokMaks;
  final String? areaCetak;
  final int stokTersinkron;
  final bool isArchived;

  /// Tanggal terakhir dihitung fisik (yyyy-MM-dd), untuk jadwal opname berkala.
  final String? opnameTerakhir;
  final List<ResepBahan> resepBahan;
  final int updatedAt;

  List<ResepBahan> resepDenganCadangan(String? catatan) =>
      resepBahan.isNotEmpty ? resepBahan : bacaResepDariCatatan(catatan);

  const ProductEntity({
    required this.kodeBarang,
    required this.namaBarang,
    this.merk = 'Indopack',
    this.material = 'PP',
    this.bottomType = 'Flat',
    this.model = '-',
    this.ukuran = '-',
    this.gramasi,
    this.warna = 'BENING',
    this.harga = 0.0,
    this.stockQty = 0,
    this.kategori = 'BODY',
    this.unit = 'PCS',
    this.reorderPoint = 1000,
    this.hargaBeli = 0.0,
    this.hargaJual = 0.0,
    this.isHargaBeliEstimasi = false,
    this.uomDusToPcs = 1000,
    this.dusPanjang = 0,
    this.dusLebar = 0,
    this.dusTinggi = 0,
    this.dusBerat = 0,
    this.packIsi = 0,
    this.packPanjang = 0,
    this.packLebar = 0,
    this.packTinggi = 0,
    this.packBerat = 0,
    this.kemasanId,
    this.beratPerPcs = 0,
    this.diameterAtas = 0,
    this.diameterBawah = 0,
    this.tinggiCup = 0,
    int? moq,
    this.stokMaks = 0,
    this.areaCetak,
    this.stokTersinkron = 0,
    this.isArchived = false,
    this.opnameTerakhir,
    this.resepBahan = const [],
    int? updatedAt,
  })  : _moq = moq, // ignore: prefer_initializing_formals
        updatedAt = updatedAt ?? 0;

  ProductEntity copyWith({
    String? kodeBarang,
    String? namaBarang,
    String? merk,
    String? material,
    String? bottomType,
    String? model,
    String? ukuran,
    String? gramasi,
    String? warna,
    double? harga,
    int? stockQty,
    String? kategori,
    String? unit,
    int? reorderPoint,
    double? hargaBeli,
    double? hargaJual,
    bool? isHargaBeliEstimasi,
    int? uomDusToPcs,
    double? dusPanjang,
    double? dusLebar,
    double? dusTinggi,
    double? dusBerat,
    int? packIsi,
    double? packPanjang,
    double? packLebar,
    double? packTinggi,
    double? packBerat,
    String? kemasanId,
    double? beratPerPcs,
    double? diameterAtas,
    double? diameterBawah,
    double? tinggiCup,
    int? moq,
    int? stokMaks,
    Object? areaCetak = _sentinel,
    int? stokTersinkron,
    bool? isArchived,
    String? opnameTerakhir,
    List<ResepBahan>? resepBahan,
    int? updatedAt,
  }) {
    return ProductEntity(
      kodeBarang: kodeBarang ?? this.kodeBarang,
      namaBarang: namaBarang ?? this.namaBarang,
      merk: merk ?? this.merk,
      material: material ?? this.material,
      bottomType: bottomType ?? this.bottomType,
      model: model ?? this.model,
      ukuran: ukuran ?? this.ukuran,
      gramasi: gramasi ?? this.gramasi,
      warna: warna ?? this.warna,
      harga: harga ?? this.harga,
      stockQty: stockQty ?? this.stockQty,
      kategori: kategori ?? this.kategori,
      unit: unit ?? this.unit,
      reorderPoint: reorderPoint ?? this.reorderPoint,
      hargaBeli: hargaBeli ?? this.hargaBeli,
      hargaJual: hargaJual ?? this.hargaJual,
      isHargaBeliEstimasi: isHargaBeliEstimasi ?? this.isHargaBeliEstimasi,
      uomDusToPcs: uomDusToPcs ?? this.uomDusToPcs,
      dusPanjang: dusPanjang ?? this.dusPanjang,
      dusLebar: dusLebar ?? this.dusLebar,
      dusTinggi: dusTinggi ?? this.dusTinggi,
      dusBerat: dusBerat ?? this.dusBerat,
      packIsi: packIsi ?? this.packIsi,
      packPanjang: packPanjang ?? this.packPanjang,
      packLebar: packLebar ?? this.packLebar,
      packTinggi: packTinggi ?? this.packTinggi,
      packBerat: packBerat ?? this.packBerat,
      kemasanId: kemasanId ?? this.kemasanId,
      beratPerPcs: beratPerPcs ?? this.beratPerPcs,
      diameterAtas: diameterAtas ?? this.diameterAtas,
      diameterBawah: diameterBawah ?? this.diameterBawah,
      tinggiCup: tinggiCup ?? this.tinggiCup,
      moq: moq ?? _moq,
      stokMaks: stokMaks ?? this.stokMaks,
      areaCetak: identical(areaCetak, _sentinel) ? this.areaCetak : areaCetak as String?,
      stokTersinkron: stokTersinkron ?? this.stokTersinkron,
      isArchived: isArchived ?? this.isArchived,
      opnameTerakhir: opnameTerakhir ?? this.opnameTerakhir,
      resepBahan: resepBahan ?? this.resepBahan,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() => {
        'kodeBarang': kodeBarang,
        'namaBarang': namaBarang,
        'merk': merk,
        'material': material,
        'bottomType': bottomType,
        'model': model,
        'ukuran': ukuran,
        'warna': warna,
        'harga': harga,
        'stockQty': stockQty,
        'kategori': kategori,
        'unit': unit,
        'reorderPoint': reorderPoint,
        'stokMaks': stokMaks,
        'areaCetak': areaCetak,
        'hargaBeli': hargaBeli,
        'hargaJual': hargaJual,
        'isHargaBeliEstimasi': isHargaBeliEstimasi,
        'uomDusToPcs': uomDusToPcs,
        'dusPanjang': dusPanjang,
        'dusLebar': dusLebar,
        'dusTinggi': dusTinggi,
        'dusBerat': dusBerat,
        'packIsi': packIsi,
        'packPanjang': packPanjang,
        'packLebar': packLebar,
        'packTinggi': packTinggi,
        'packBerat': packBerat,
        'kemasanId': kemasanId,
        'beratPerPcs': beratPerPcs,
        'diameterAtas': diameterAtas,
        'diameterBawah': diameterBawah,
        'tinggiCup': tinggiCup,
        'moq': moq,
        'isArchived': isArchived,
        'opnameTerakhir': opnameTerakhir,
        if (resepBahan.isNotEmpty) 'resepBahan': resepBahan.map((e) => e.toJson()).toList(),
        'updatedAt': updatedAt,
      };

  factory ProductEntity.fromFirestore(String id, Map<String, dynamic> data) {
    final kat = data['kategori'] as String? ?? 'BODY';
    return ProductEntity(
      kodeBarang: id,
      namaBarang: data['namaBarang'] as String? ?? '',
      merk: data['merk'] as String? ?? 'Indopack',
      material: data['material'] as String? ?? 'PP',
      bottomType: data['bottomType'] as String? ?? 'Flat',
      model: data['model'] as String? ?? '-',
      ukuran: data['ukuran'] as String? ?? '-',
      warna: data['warna'] as String? ?? 'BENING',
      harga: (data['harga'] as num?)?.toDouble() ?? 0.0,
      stockQty: (data['stockQty'] as num?)?.toInt() ?? 0,
      kategori: kat,
      unit: data['unit'] as String? ?? 'PCS',
      reorderPoint: (data['reorderPoint'] as num?)?.toInt() ?? 1000,
      stokMaks: (data['stokMaks'] as num?)?.toInt() ?? 0,
      areaCetak: data['areaCetak'] as String?,
      hargaBeli: (data['hargaBeli'] as num?)?.toDouble() ?? 0.0,
      hargaJual: (data['hargaJual'] as num?)?.toDouble() ?? 0.0,
      isHargaBeliEstimasi: data['isHargaBeliEstimasi'] as bool? ?? false,
      uomDusToPcs: (data['uomDusToPcs'] as num?)?.toInt() ?? 1000,
      dusPanjang: (data['dusPanjang'] as num?)?.toDouble() ?? 0,
      dusLebar: (data['dusLebar'] as num?)?.toDouble() ?? 0,
      dusTinggi: (data['dusTinggi'] as num?)?.toDouble() ?? 0,
      dusBerat: (data['dusBerat'] as num?)?.toDouble() ?? 0,
      packIsi: (data['packIsi'] as num?)?.toInt() ?? 0,
      packPanjang: (data['packPanjang'] as num?)?.toDouble() ?? 0,
      packLebar: (data['packLebar'] as num?)?.toDouble() ?? 0,
      packTinggi: (data['packTinggi'] as num?)?.toDouble() ?? 0,
      packBerat: (data['packBerat'] as num?)?.toDouble() ?? 0,
      kemasanId: data['kemasanId'] as String?,
      beratPerPcs: (data['beratPerPcs'] as num?)?.toDouble() ?? 0,
      diameterAtas: (data['diameterAtas'] as num?)?.toDouble() ?? 0,
      diameterBawah: (data['diameterBawah'] as num?)?.toDouble() ?? 0,
      tinggiCup: (data['tinggiCup'] as num?)?.toDouble() ?? 0,
      moq: (data['moq'] as num?)?.toInt() ?? (kat.toUpperCase() == 'TUTUP' ? 0 : 1000),
      isArchived: data['isArchived'] as bool? ?? false,
      opnameTerakhir: data['opnameTerakhir'] as String?,
      resepBahan: (data['resepBahan'] as List?)
              ?.whereType<Map>()
              .map((e) => ResepBahan.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
      updatedAt: (data['updatedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}

class StockMovementEntity {
  final int id;
  final String tanggal;
  final int timestamp;
  final String kodeBarang;
  final String tipe; // MASUK, KELUAR, RETUR, OPNAME
  final int qty;
  final String referensi;
  final int saldoSetelah;
  final String? catatan;
  final String? supplierId;
  final String? invoiceId;
  final String? kategoriKeluarManual;
  final String? tujuanManual;
  final double hargaSatuan;
  final String? fotoLampiranPath;
  /// ID global lintas HP ("kodeHP-id-timestamp") untuk sinkron dan kunci jurnal; null = belum terkirim.
  final String? uid;

  /// Email yang mencatat baris ini (Odoo: create_uid). Kosong untuk data lama.
  final String? oleh;
  final String? sumberTipe;
  final String? sumberId;

  const StockMovementEntity({
    this.id = 0,
    required this.tanggal,
    int? timestamp,
    required this.kodeBarang,
    required this.tipe,
    required this.qty,
    required this.referensi,
    required this.saldoSetelah,
    this.catatan,
    this.supplierId,
    this.invoiceId,
    this.kategoriKeluarManual,
    this.tujuanManual,
    this.hargaSatuan = 0.0,
    this.fotoLampiranPath,
    this.uid,
    this.oleh,
    this.sumberTipe,
    this.sumberId,
  }) : timestamp = timestamp ?? 0;

  StockMovementEntity denganOleh(String? oleh) => StockMovementEntity(
        id: id,
        tanggal: tanggal,
        timestamp: timestamp,
        kodeBarang: kodeBarang,
        tipe: tipe,
        qty: qty,
        referensi: referensi,
        saldoSetelah: saldoSetelah,
        catatan: catatan,
        supplierId: supplierId,
        invoiceId: invoiceId,
        kategoriKeluarManual: kategoriKeluarManual,
        tujuanManual: tujuanManual,
        hargaSatuan: hargaSatuan,
        fotoLampiranPath: fotoLampiranPath,
        uid: uid,
        oleh: oleh,
        sumberTipe: sumberTipe,
        sumberId: sumberId,
      );

  StockMovementEntity denganId(int id, String uid) => StockMovementEntity(
        id: id,
        tanggal: tanggal,
        timestamp: timestamp,
        kodeBarang: kodeBarang,
        tipe: tipe,
        qty: qty,
        referensi: referensi,
        saldoSetelah: saldoSetelah,
        catatan: catatan,
        supplierId: supplierId,
        invoiceId: invoiceId,
        kategoriKeluarManual: kategoriKeluarManual,
        tujuanManual: tujuanManual,
        hargaSatuan: hargaSatuan,
        fotoLampiranPath: fotoLampiranPath,
        uid: uid,
        oleh: oleh,
        sumberTipe: sumberTipe,
        sumberId: sumberId,
      );
}

class PriceHistoryEntity {
  final int id;
  final String kodeBarang;
  final String jenis; // "BELI" atau "JUAL"
  final double hargaLama;
  final double hargaBaru;
  final String tanggal;
  final String sumber; // "MANUAL", "IMPORT", "PERSEN"

  const PriceHistoryEntity({
    this.id = 0,
    required this.kodeBarang,
    required this.jenis,
    required this.hargaLama,
    required this.hargaBaru,
    required this.tanggal,
    required this.sumber,
  });
}

class ProductBomEntity {
  final String kodeBarang;
  final double modalCup;
  final double modalTutup;
  final double modalSablon;
  final double feeMarketing;
  final double ongkirEst;
  final double diskon;
  final double totalHpp;
  final String? catatan;
  final int updatedAt;

  const ProductBomEntity({
    required this.kodeBarang,
    this.modalCup = 0.0,
    this.modalTutup = 0.0,
    this.modalSablon = 0.0,
    this.feeMarketing = 0.0,
    this.ongkirEst = 0.0,
    this.diskon = 0.0,
    this.totalHpp = 0.0,
    this.catatan,
    int? updatedAt,
  }) : updatedAt = updatedAt ?? 0;

  ProductBomEntity copyWith({
    String? kodeBarang,
    double? modalCup,
    double? modalTutup,
    double? modalSablon,
    double? feeMarketing,
    double? ongkirEst,
    double? diskon,
    double? totalHpp,
    Object? catatan = _sentinel,
    int? updatedAt,
  }) =>
      ProductBomEntity(
        kodeBarang: kodeBarang ?? this.kodeBarang,
        modalCup: modalCup ?? this.modalCup,
        modalTutup: modalTutup ?? this.modalTutup,
        modalSablon: modalSablon ?? this.modalSablon,
        feeMarketing: feeMarketing ?? this.feeMarketing,
        ongkirEst: ongkirEst ?? this.ongkirEst,
        diskon: diskon ?? this.diskon,
        totalHpp: totalHpp ?? this.totalHpp,
        catatan: identical(catatan, _sentinel) ? this.catatan : catatan as String?,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'modalCup': modalCup,
        'modalTutup': modalTutup,
        'modalSablon': modalSablon,
        'feeMarketing': feeMarketing,
        'ongkirEst': ongkirEst,
        'diskon': diskon,
        'totalHpp': totalHpp,
        'catatan': catatan,
        'updatedAt': updatedAt,
      };

  factory ProductBomEntity.fromFirestore(String kodeBarang, Map<String, dynamic> d) {
    double numVal(String k) => (d[k] as num?)?.toDouble() ?? 0.0;
    return ProductBomEntity(
      kodeBarang: kodeBarang,
      modalCup: numVal('modalCup'),
      modalTutup: numVal('modalTutup'),
      modalSablon: numVal('modalSablon'),
      feeMarketing: numVal('feeMarketing'),
      ongkirEst: numVal('ongkirEst'),
      diskon: numVal('diskon'),
      totalHpp: numVal('totalHpp'),
      catatan: d['catatan'] as String?,
      updatedAt: (d['updatedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}

class StockBatchEntity {
  final String id;
  final String kodeBarang;
  final int tanggalMasuk;
  final double hargaBeliPabrik;
  final int qtyMasuk;
  final int qtyTersisa;
  final String? noPoPabrik;
  final String? supplierId;
  final String? catatan;
  /// Sisa terakhir yang sudah terkirim ke cloud (null = batch belum pernah terkirim). Hanya di HP.
  final int? tersisaTersinkron;

  const StockBatchEntity({
    required this.id,
    required this.kodeBarang,
    int? tanggalMasuk,
    this.hargaBeliPabrik = 0.0,
    this.qtyMasuk = 0,
    this.qtyTersisa = 0,
    this.noPoPabrik,
    this.supplierId,
    this.catatan,
    this.tersisaTersinkron,
  }) : tanggalMasuk = tanggalMasuk ?? 0;

  StockBatchEntity copyWith({
    String? id,
    String? kodeBarang,
    int? tanggalMasuk,
    double? hargaBeliPabrik,
    int? qtyMasuk,
    int? qtyTersisa,
    Object? noPoPabrik = _sentinel,
    Object? supplierId = _sentinel,
    Object? catatan = _sentinel,
    Object? tersisaTersinkron = _sentinel,
  }) =>
      StockBatchEntity(
        id: id ?? this.id,
        kodeBarang: kodeBarang ?? this.kodeBarang,
        tanggalMasuk: tanggalMasuk ?? this.tanggalMasuk,
        hargaBeliPabrik: hargaBeliPabrik ?? this.hargaBeliPabrik,
        qtyMasuk: qtyMasuk ?? this.qtyMasuk,
        qtyTersisa: qtyTersisa ?? this.qtyTersisa,
        noPoPabrik: identical(noPoPabrik, _sentinel) ? this.noPoPabrik : noPoPabrik as String?,
        supplierId: identical(supplierId, _sentinel) ? this.supplierId : supplierId as String?,
        catatan: identical(catatan, _sentinel) ? this.catatan : catatan as String?,
        tersisaTersinkron: identical(tersisaTersinkron, _sentinel) ? this.tersisaTersinkron : tersisaTersinkron as int?,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'kodeBarang': kodeBarang,
        'tanggalMasuk': tanggalMasuk,
        'hargaBeliPabrik': hargaBeliPabrik,
        'qtyMasuk': qtyMasuk,
        'qtyTersisa': qtyTersisa,
        'noPoPabrik': noPoPabrik,
        'supplierId': supplierId,
        'catatan': catatan,
      };

  factory StockBatchEntity.fromFirestore(String id, Map<String, dynamic> d) => StockBatchEntity(
        id: id,
        kodeBarang: d['kodeBarang'] as String? ?? '',
        tanggalMasuk: (d['tanggalMasuk'] as num?)?.toInt() ?? 0,
        hargaBeliPabrik: (d['hargaBeliPabrik'] as num?)?.toDouble() ?? 0.0,
        qtyMasuk: (d['qtyMasuk'] as num?)?.toInt() ?? 0,
        qtyTersisa: (d['qtyTersisa'] as num?)?.toInt() ?? 0,
        noPoPabrik: d['noPoPabrik'] as String?,
        supplierId: d['supplierId'] as String?,
        catatan: d['catatan'] as String?,
      );
}

/// Orang kontak tambahan, satu baris per orang: "nama|jabatan|wa|email".
typedef OrangKontak = ({String nama, String jabatan, String wa, String email});

List<OrangKontak> bacaOrangKontak(String? teks) => [
      for (final b in (teks ?? '').split('\n'))
        if (b.trim().isNotEmpty)
          (() {
            final p = [...b.split('|'), '', '', ''];
            return (nama: p[0].trim(), jabatan: p[1].trim(), wa: p[2].trim(), email: p[3].trim());
          })(),
    ];

String tulisOrangKontak(List<OrangKontak> l) =>
    l.map((o) => [o.nama, o.jabatan, o.wa, o.email].map((x) => x.replaceAll('|', '/').replaceAll('\n', ' ').trim()).join('|')).join('\n');

class CustomerEntity {
  final String id;
  final String namaCustomer;
  final String? namaBisnis;
  final String? phone;
  final String alamat;
  final String? lokasi;
  final String? alamatLain;
  final bool bolehTanpaDp;
  final double batasKredit;
  final int createdAt;

  /// Seperti Odoo: Industry, Customer Payment Terms, Salesperson. Hanya Flutter; Kotlin menyimpan
  /// customer dengan merge sehingga field ini tidak terhapus bila customer diedit dari Kotlin.
  final String? jenisUsaha;

  /// Termin bawaan untuk invoice baru (nama enum Termin: dp30, dp50, lunas, tempo7, tempo14, tempo30).
  final String? terminDefault;

  /// Marketing yang membawa customer (kontak bertanda Marketing); otomatis terisi di invoice → fee marketing.
  final String? marketing;

  /// Seperti Odoo res.partner: email & NPWP (faktur pajak), orang kontak tambahan (lihat bacaOrangKontak).
  final String? email, npwp, kontakLain;

  const CustomerEntity({
    required this.id,
    required this.namaCustomer,
    this.namaBisnis,
    this.phone,
    this.alamat = '',
    this.lokasi,
    this.alamatLain,
    this.bolehTanpaDp = false,
    this.batasKredit = 0.0,
    int? createdAt,
    this.jenisUsaha,
    String? terminDefault,
    int? terminHari,
    this.marketing,
    this.email,
    this.npwp,
    this.kontakLain,
  })  : createdAt = createdAt ?? 0,
        terminDefault = terminDefault ??
            (terminHari != null && terminHari > 0
                ? (terminHari == 7
                    ? 'tempo7'
                    : terminHari == 14
                        ? 'tempo14'
                        : terminHari == 30
                            ? 'tempo30'
                            : 'tempo$terminHari')
                : null);

  /// H15 (P2-15): Termin pembayaran default customer dalam hari (0 jika DP/tunai di depan).
  int get terminHari => switch (terminDefault) {
        'tempo7' || 'TEMPO_7' => 7,
        'tempo14' || 'TEMPO_14' => 14,
        'tempo30' || 'TEMPO_30' => 30,
        final s? when s.startsWith('tempo') => int.tryParse(s.substring(5)) ?? 0,
        final s? when s.startsWith('TEMPO_') => int.tryParse(s.substring(6)) ?? 0,
        _ => 0,
      };

  /// Alias Inggris sesuai spesifikasi P2-15 untuk termin pembayaran default (dalam hari).
  int get defaultPaymentTermDays => terminHari;

  /// Kode termin standar untuk entity [InvoiceEntity.paymentTerms].
  String? get kodeTerminDefault => switch (terminDefault) {
        'lunas' || 'CASH' => 'CASH',
        'dp' || 'dp30' || 'dp50' || 'DP_COD' => 'DP_COD',
        'tempo7' || 'TEMPO_7' => 'TEMPO_7',
        'tempo14' || 'TEMPO_14' => 'TEMPO_14',
        'tempo30' || 'TEMPO_30' => 'TEMPO_30',
        _ => terminHari > 0 ? 'TEMPO_$terminHari' : null,
      };

  List<String> semuaAlamat() {
    final extra = (alamatLain ?? '').split('\n');
    final all = <String>[alamat, ...extra]
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    final seen = <String>{};
    return all.where((s) => seen.add(s)).toList();
  }

  CustomerEntity copyWith({
    String? id,
    String? namaCustomer,
    Object? namaBisnis = _sentinel,
    Object? phone = _sentinel,
    String? alamat,
    Object? lokasi = _sentinel,
    Object? alamatLain = _sentinel,
    bool? bolehTanpaDp,
    double? batasKredit,
    int? createdAt,
    Object? jenisUsaha = _sentinel,
    Object? terminDefault = _sentinel,
    Object? marketing = _sentinel,
    String? email,
    String? npwp,
    String? kontakLain,
  }) =>
      CustomerEntity(
        jenisUsaha: identical(jenisUsaha, _sentinel) ? this.jenisUsaha : jenisUsaha as String?,
        terminDefault: identical(terminDefault, _sentinel) ? this.terminDefault : terminDefault as String?,
        marketing: identical(marketing, _sentinel) ? this.marketing : marketing as String?,
        email: email ?? this.email,
        npwp: npwp ?? this.npwp,
        kontakLain: kontakLain ?? this.kontakLain,
        id: id ?? this.id,
        namaCustomer: namaCustomer ?? this.namaCustomer,
        namaBisnis: identical(namaBisnis, _sentinel) ? this.namaBisnis : namaBisnis as String?,
        phone: identical(phone, _sentinel) ? this.phone : phone as String?,
        alamat: alamat ?? this.alamat,
        lokasi: identical(lokasi, _sentinel) ? this.lokasi : lokasi as String?,
        alamatLain: identical(alamatLain, _sentinel) ? this.alamatLain : alamatLain as String?,
        bolehTanpaDp: bolehTanpaDp ?? this.bolehTanpaDp,
        batasKredit: batasKredit ?? this.batasKredit,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'namaCustomer': namaCustomer,
        'name': namaCustomer,
        'namaBisnis': namaBisnis,
        'phone': phone,
        'alamat': alamat,
        'lokasi': lokasi,
        'alamatLain': alamatLain,
        'bolehTanpaDp': bolehTanpaDp,
        'batasKredit': batasKredit,
        'limitKredit': batasKredit,
        'createdAt': createdAt,
        'jenisUsaha': jenisUsaha,
        'terminDefault': terminDefault,
        'marketing': marketing,
        'email': email,
        'npwp': npwp,
        'kontakLain': kontakLain,
      };

  factory CustomerEntity.fromFirestore(String id, Map<String, dynamic> data) => CustomerEntity(
        id: id,
        namaCustomer: (data['namaCustomer'] ?? data['name'] ?? '') as String,
        namaBisnis: data['namaBisnis'] as String?,
        phone: data['phone'] as String?,
        alamat: data['alamat'] as String? ?? '',
        lokasi: data['lokasi'] as String?,
        alamatLain: data['alamatLain'] as String?,
        bolehTanpaDp: data['bolehTanpaDp'] as bool? ?? false,
        batasKredit: ((data['batasKredit'] ?? data['limitKredit']) as num?)?.toDouble() ?? 0.0,
        createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        jenisUsaha: data['jenisUsaha'] as String?,
        terminDefault: data['terminDefault'] as String?,
        marketing: data['marketing'] as String?,
        email: data['email'] as String?,
        npwp: data['npwp'] as String?,
        kontakLain: data['kontakLain'] as String?,
      );
}

class CustomerSpecialPriceEntity {
  final String id;
  final String customerId;
  final String kodeBarang;
  final double hargaKhusus;

  const CustomerSpecialPriceEntity({
    required this.id,
    required this.customerId,
    required this.kodeBarang,
    required this.hargaKhusus,
  });
}

class InvoiceEntity {
  final String id;
  final String nomorInvoice;
  final String tanggal;
  final String customerId;
  final double subtotal;
  final double diskonPersen;
  final double diskonNominal;
  final double downPayment;
  final double totalAkhir;
  final String statusPesanan; // Diproses, Dikirim, Selesai, Draf
  final String? catatan;
  final String? deadlineTanggal;
  final String? jamDibutuhkan;
  final String? invoicePdfPath;
  final String statusApproval; // Draft, Disetujui, Menunggu Persetujuan, Ditolak
  final String? alasanPenolakan;
  final String? desainPath;
  final String paymentTerms; // CASH, DP_COD, TEMPO_7, TEMPO_14, TEMPO_30
  final double remainingAmount;
  final int? deliveryReceivedDate;
  final int? dueDate;
  final bool isCreditLocked;
  final String? alamatKirim;
  final String? marketing;
  final String? tanggalKirim;
  final bool accOwner;

  /// Produksi boleh jalan sebelum DP untuk invoice ini (perlu ACC Owner bila customer tidak bertanda boleh tanpa DP).
  final bool produksiTanpaDp;
  final int createdAt;
  /// Tarif PPN efektif saat invoice dibuat (0 = tanpa PPN). totalAkhir selalu sudah termasuk PPN.
  final double ppnPersen;
  /// true: harga baris sudah termasuk PPN; false: PPN ditambahkan di atas harga.
  final bool ppnTermasuk;
  /// H11 (P2-11): Versi optimistic locking untuk mencegah penulisan usang bersamaan.
  final int versi;

  const InvoiceEntity({
    required this.id,
    required this.nomorInvoice,
    required this.tanggal,
    required this.customerId,
    this.subtotal = 0.0,
    this.diskonPersen = 0.0,
    this.diskonNominal = 0.0,
    this.downPayment = 0.0,
    this.totalAkhir = 0.0,
    this.statusPesanan = 'Diproses',
    this.catatan,
    this.deadlineTanggal,
    this.jamDibutuhkan = '17:00',
    this.invoicePdfPath,
    this.statusApproval = 'Disetujui',
    this.alasanPenolakan,
    this.desainPath,
    this.paymentTerms = 'CASH',
    this.remainingAmount = 0.0,
    this.deliveryReceivedDate,
    this.dueDate,
    this.isCreditLocked = false,
    this.alamatKirim,
    this.marketing,
    this.tanggalKirim,
    this.accOwner = false,
    this.produksiTanpaDp = false,
    int? createdAt,
    this.ppnPersen = 0.0,
    this.ppnTermasuk = false,
    this.versi = 1,
  }) : createdAt = createdAt ?? 0;

  /// PPN di dalam totalAkhir (berlaku untuk harga termasuk maupun belum termasuk PPN).
  double get ppnNominal => ppnPersen <= 0 ? 0.0 : (totalAkhir * ppnPersen / (100 + ppnPersen)).roundToDouble();
  double get dpp => totalAkhir - ppnNominal;
  /// Pengali harga baris ke DPP (untuk margin): harga termasuk PPN dikurangi PPN-nya.
  double get faktorDpp => ppnTermasuk && ppnPersen > 0 ? 100 / (100 + ppnPersen) : 1.0;

  String? alamatTujuan(CustomerEntity? customer) {
    final k = alamatKirim?.trim();
    if (k != null && k.isNotEmpty) return k;
    final a = customer?.alamat.trim();
    return (a != null && a.isNotEmpty) ? a : null;
  }

  InvoiceEntity copyWith({
    String? id,
    String? nomorInvoice,
    String? tanggal,
    String? customerId,
    double? subtotal,
    double? diskonPersen,
    double? diskonNominal,
    double? downPayment,
    double? totalAkhir,
    String? statusPesanan,
    Object? catatan = _sentinel,
    Object? deadlineTanggal = _sentinel,
    Object? jamDibutuhkan = _sentinel,
    Object? invoicePdfPath = _sentinel,
    String? statusApproval,
    Object? alasanPenolakan = _sentinel,
    Object? desainPath = _sentinel,
    String? paymentTerms,
    double? remainingAmount,
    Object? deliveryReceivedDate = _sentinel,
    Object? dueDate = _sentinel,
    bool? isCreditLocked,
    Object? alamatKirim = _sentinel,
    Object? marketing = _sentinel,
    Object? tanggalKirim = _sentinel,
    bool? accOwner,
    bool? produksiTanpaDp,
    int? createdAt,
    double? ppnPersen,
    bool? ppnTermasuk,
    int? versi,
  }) =>
      InvoiceEntity(
        id: id ?? this.id,
        nomorInvoice: nomorInvoice ?? this.nomorInvoice,
        tanggal: tanggal ?? this.tanggal,
        customerId: customerId ?? this.customerId,
        subtotal: subtotal ?? this.subtotal,
        diskonPersen: diskonPersen ?? this.diskonPersen,
        diskonNominal: diskonNominal ?? this.diskonNominal,
        downPayment: downPayment ?? this.downPayment,
        totalAkhir: totalAkhir ?? this.totalAkhir,
        statusPesanan: statusPesanan ?? this.statusPesanan,
        catatan: identical(catatan, _sentinel) ? this.catatan : catatan as String?,
        deadlineTanggal: identical(deadlineTanggal, _sentinel) ? this.deadlineTanggal : deadlineTanggal as String?,
        jamDibutuhkan: identical(jamDibutuhkan, _sentinel) ? this.jamDibutuhkan : jamDibutuhkan as String?,
        invoicePdfPath: identical(invoicePdfPath, _sentinel) ? this.invoicePdfPath : invoicePdfPath as String?,
        statusApproval: statusApproval ?? this.statusApproval,
        alasanPenolakan: identical(alasanPenolakan, _sentinel) ? this.alasanPenolakan : alasanPenolakan as String?,
        desainPath: identical(desainPath, _sentinel) ? this.desainPath : desainPath as String?,
        paymentTerms: paymentTerms ?? this.paymentTerms,
        remainingAmount: remainingAmount ?? this.remainingAmount,
        deliveryReceivedDate: identical(deliveryReceivedDate, _sentinel) ? this.deliveryReceivedDate : deliveryReceivedDate as int?,
        dueDate: identical(dueDate, _sentinel) ? this.dueDate : dueDate as int?,
        isCreditLocked: isCreditLocked ?? this.isCreditLocked,
        alamatKirim: identical(alamatKirim, _sentinel) ? this.alamatKirim : alamatKirim as String?,
        marketing: identical(marketing, _sentinel) ? this.marketing : marketing as String?,
        tanggalKirim: identical(tanggalKirim, _sentinel) ? this.tanggalKirim : tanggalKirim as String?,
        accOwner: accOwner ?? this.accOwner,
        produksiTanpaDp: produksiTanpaDp ?? this.produksiTanpaDp,
        createdAt: createdAt ?? this.createdAt,
        ppnPersen: ppnPersen ?? this.ppnPersen,
        ppnTermasuk: ppnTermasuk ?? this.ppnTermasuk,
        versi: versi ?? this.versi,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'nomorInvoice': nomorInvoice,
        'tanggal': tanggal,
        'customerId': customerId,
        'subtotal': subtotal,
        'diskonPersen': diskonPersen,
        'diskonNominal': diskonNominal,
        'downPayment': downPayment,
        'totalAkhir': totalAkhir,
        'statusPesanan': statusPesanan,
        'catatan': catatan,
        'deadlineTanggal': deadlineTanggal,
        'jamDibutuhkan': jamDibutuhkan,
        'invoicePdfPath': invoicePdfPath,
        'statusApproval': statusApproval,
        'alasanPenolakan': alasanPenolakan,
        'desainPath': desainPath,
        'paymentTerms': paymentTerms,
        'remainingAmount': remainingAmount,
        'deliveryReceivedDate': deliveryReceivedDate,
        'dueDate': dueDate,
        'isCreditLocked': isCreditLocked,
        'alamatKirim': alamatKirim,
        'marketing': marketing,
        'tanggalKirim': tanggalKirim,
        'accOwner': accOwner,
        'produksiTanpaDp': produksiTanpaDp,
        'createdAt': createdAt,
        'ppnPersen': ppnPersen,
        'ppnTermasuk': ppnTermasuk,
        'versi': versi,
        'stockDeducted': tanggalKirim != null ||
            statusPesanan == 'Dikirim' ||
            statusPesanan == 'Selesai' ||
            (catatan?.contains('[VPS_STOCK_DEDUCTED]') ?? false),
        'woStockDeducted': tanggalKirim != null ||
            statusPesanan == 'Dikirim' ||
            statusPesanan == 'Selesai' ||
            (catatan?.contains('[VPS_STOCK_DEDUCTED]') ?? false),
      };

  factory InvoiceEntity.fromFirestore(String id, Map<String, dynamic> data, {InvoiceEntity? local}) {
    final vpsDeducted = data['stockDeducted'] == true ||
        data['woStockDeducted'] == true ||
        (data['deductedItemKeys'] is List && (data['deductedItemKeys'] as List).isNotEmpty);
    var rawCatatan = data['catatan'] as String?;
    if (vpsDeducted && !(rawCatatan?.contains('[VPS_STOCK_DEDUCTED]') ?? false)) {
      rawCatatan = [if (rawCatatan != null && rawCatatan.trim().isNotEmpty) rawCatatan.trim(), '[VPS_STOCK_DEDUCTED]'].join(' ');
    }
    final base = InvoiceEntity(
      id: id,
      nomorInvoice: (data['nomorInvoice'] ?? data['invoiceNumber'] ?? '') as String,
      tanggal: (data['tanggal'] ?? data['date'] ?? '') as String,
      customerId: (data['customerId'] ?? '') as String,
      subtotal: (data['subtotal'] as num?)?.toDouble() ?? 0.0,
      diskonPersen: (data['diskonPersen'] as num?)?.toDouble() ?? 0.0,
      diskonNominal: (data['diskonNominal'] as num?)?.toDouble() ?? 0.0,
      downPayment: ((data['downPayment'] ?? data['dpAmount']) as num?)?.toDouble() ?? 0.0,
      totalAkhir: ((data['totalAkhir'] ?? data['total']) as num?)?.toDouble() ?? 0.0,
      statusPesanan: data['statusPesanan'] as String? ?? 'Diproses',
      catatan: rawCatatan,
      deadlineTanggal: data['deadlineTanggal'] as String?,
      jamDibutuhkan: data['jamDibutuhkan'] as String? ?? '17:00',
      invoicePdfPath: data['invoicePdfPath'] as String?,
      statusApproval: data['statusApproval'] as String? ?? 'Disetujui',
      alasanPenolakan: data['alasanPenolakan'] as String?,
      desainPath: data['desainPath'] as String?,
      alamatKirim: data['alamatKirim'] as String?,
      marketing: data['marketing'] as String?,
      createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    );
    return base.copyWith(
      paymentTerms: data['paymentTerms'] as String? ?? local?.paymentTerms ?? base.paymentTerms,
      remainingAmount: (data['remainingAmount'] as num?)?.toDouble() ?? local?.remainingAmount ?? base.remainingAmount,
      deliveryReceivedDate: data.containsKey('deliveryReceivedDate')
          ? (data['deliveryReceivedDate'] as num?)?.toInt()
          : local?.deliveryReceivedDate,
      dueDate: data.containsKey('dueDate') ? (data['dueDate'] as num?)?.toInt() : local?.dueDate,
      isCreditLocked: data['isCreditLocked'] as bool? ?? local?.isCreditLocked ?? base.isCreditLocked,
      tanggalKirim: data.containsKey('tanggalKirim')
          ? data['tanggalKirim'] as String?
          : (local?.tanggalKirim ?? (base.statusApproval == 'Disetujui' ? base.tanggal : null)),
      accOwner: data['accOwner'] as bool? ?? local?.accOwner ?? (base.statusApproval == 'Disetujui'),
      produksiTanpaDp: data['produksiTanpaDp'] as bool? ?? false,
      ppnPersen: (data['ppnPersen'] as num?)?.toDouble() ?? local?.ppnPersen ?? 0.0,
      ppnTermasuk: data['ppnTermasuk'] as bool? ?? local?.ppnTermasuk ?? false,
      versi: (data['versi'] as num?)?.toInt() ?? local?.versi ?? 1,
    );
  }
}

class InvoiceItemEntity {
  final String id;
  final String invoiceId;
  final int no;
  final String kodeBarang;
  final String namaBarang;
  final int qty;
  final String unit;
  final double hargaSatuan;
  final double subtotal;
  final String? printSablon;
  final String? warnaSablon;
  final String? warnaSablon2;
  final String? warnaTutup;
  final int qtyTutup;
  final String? pairedKodeBarang;
  final String itemType; // BODY, TUTUP, LAINNYA
  final double modalCup;
  final double modalTutup;
  final double modalSablon;
  final double feeMarketing;
  final double ongkirKirim;
  final double diskonItem;
  final double totalModalPerPcs;
  final double hppFifoPerPcs;
  final String? ukuranLogo;
  /// Batch FIFO yang terpakai saat konfirmasi (PO · supplier · tgl × qty), untuk klaim reject ke supplier.
  final String? asalBatch;

  const InvoiceItemEntity({
    this.id = '',
    required this.invoiceId,
    this.no = 1,
    required this.kodeBarang,
    required this.namaBarang,
    this.qty = 1000,
    this.unit = 'PCS',
    this.hargaSatuan = 0.0,
    this.subtotal = 0.0,
    this.printSablon,
    this.warnaSablon,
    this.warnaSablon2,
    this.warnaTutup,
    this.qtyTutup = 0,
    this.pairedKodeBarang,
    this.itemType = 'BODY',
    this.modalCup = 0.0,
    this.modalTutup = 0.0,
    this.modalSablon = 0.0,
    this.feeMarketing = 0.0,
    this.ongkirKirim = 0.0,
    this.diskonItem = 0.0,
    this.totalModalPerPcs = 0.0,
    this.hppFifoPerPcs = 0.0,
    this.ukuranLogo,
    this.asalBatch,
  });

  double modalAktualPerPcs() {
    if (hppFifoPerPcs > 0.0 && totalModalPerPcs > 0.0) {
      return totalModalPerPcs - modalCup + hppFifoPerPcs;
    }
    return totalModalPerPcs > 0.0 ? totalModalPerPcs : hppFifoPerPcs;
  }

  InvoiceItemEntity copyWith({
    String? id,
    String? invoiceId,
    int? no,
    String? kodeBarang,
    String? namaBarang,
    int? qty,
    String? unit,
    double? hargaSatuan,
    double? subtotal,
    Object? printSablon = _sentinel,
    Object? warnaSablon = _sentinel,
    Object? warnaSablon2 = _sentinel,
    Object? warnaTutup = _sentinel,
    int? qtyTutup,
    Object? pairedKodeBarang = _sentinel,
    String? itemType,
    double? modalCup,
    double? modalTutup,
    double? modalSablon,
    double? feeMarketing,
    double? ongkirKirim,
    double? diskonItem,
    double? totalModalPerPcs,
    double? hppFifoPerPcs,
    Object? ukuranLogo = _sentinel,
    Object? asalBatch = _sentinel,
  }) =>
      InvoiceItemEntity(
        id: id ?? this.id,
        invoiceId: invoiceId ?? this.invoiceId,
        no: no ?? this.no,
        kodeBarang: kodeBarang ?? this.kodeBarang,
        namaBarang: namaBarang ?? this.namaBarang,
        qty: qty ?? this.qty,
        unit: unit ?? this.unit,
        hargaSatuan: hargaSatuan ?? this.hargaSatuan,
        subtotal: subtotal ?? this.subtotal,
        printSablon: identical(printSablon, _sentinel) ? this.printSablon : printSablon as String?,
        warnaSablon: identical(warnaSablon, _sentinel) ? this.warnaSablon : warnaSablon as String?,
        warnaSablon2: identical(warnaSablon2, _sentinel) ? this.warnaSablon2 : warnaSablon2 as String?,
        warnaTutup: identical(warnaTutup, _sentinel) ? this.warnaTutup : warnaTutup as String?,
        qtyTutup: qtyTutup ?? this.qtyTutup,
        pairedKodeBarang: identical(pairedKodeBarang, _sentinel) ? this.pairedKodeBarang : pairedKodeBarang as String?,
        itemType: itemType ?? this.itemType,
        modalCup: modalCup ?? this.modalCup,
        modalTutup: modalTutup ?? this.modalTutup,
        modalSablon: modalSablon ?? this.modalSablon,
        feeMarketing: feeMarketing ?? this.feeMarketing,
        ongkirKirim: ongkirKirim ?? this.ongkirKirim,
        diskonItem: diskonItem ?? this.diskonItem,
        totalModalPerPcs: totalModalPerPcs ?? this.totalModalPerPcs,
        hppFifoPerPcs: hppFifoPerPcs ?? this.hppFifoPerPcs,
        ukuranLogo: identical(ukuranLogo, _sentinel) ? this.ukuranLogo : ukuranLogo as String?,
        asalBatch: identical(asalBatch, _sentinel) ? this.asalBatch : asalBatch as String?,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'invoiceId': invoiceId,
        'no': no,
        'kodeBarang': kodeBarang,
        'namaBarang': namaBarang,
        'qty': qty,
        'unit': unit,
        'hargaSatuan': hargaSatuan,
        'subtotal': subtotal,
        'printSablon': printSablon,
        'warnaSablon': warnaSablon,
        'warnaSablon2': warnaSablon2,
        'warnaTutup': warnaTutup,
        'qtyTutup': qtyTutup,
        'pairedKodeBarang': pairedKodeBarang,
        'itemType': itemType,
        'modalCup': modalCup,
        'modalTutup': modalTutup,
        'modalSablon': modalSablon,
        'feeMarketing': feeMarketing,
        'ongkirKirim': ongkirKirim,
        'diskonItem': diskonItem,
        'totalModalPerPcs': totalModalPerPcs,
        'hppFifoPerPcs': hppFifoPerPcs,
        'ukuranLogo': ukuranLogo,
        'asalBatch': asalBatch,
      };

  factory InvoiceItemEntity.fromFirestore(String id, Map<String, dynamic> data, {InvoiceItemEntity? local}) {
    double numVal(String key, double fallback) => (data[key] as num?)?.toDouble() ?? fallback;
    return InvoiceItemEntity(
      id: id,
      invoiceId: data['invoiceId'] as String? ?? '',
      no: (data['no'] as num?)?.toInt() ?? 1,
      kodeBarang: data['kodeBarang'] as String? ?? '',
      namaBarang: data['namaBarang'] as String? ?? '',
      qty: (data['qty'] as num?)?.toInt() ?? 1000,
      unit: data['unit'] as String? ?? 'PCS',
      hargaSatuan: (data['hargaSatuan'] as num?)?.toDouble() ?? 0.0,
      subtotal: (data['subtotal'] as num?)?.toDouble() ?? 0.0,
      printSablon: data['printSablon'] as String?,
      warnaSablon: data['warnaSablon'] as String?,
      warnaSablon2: data['warnaSablon2'] as String?,
      warnaTutup: data['warnaTutup'] as String?,
      qtyTutup: (data['qtyTutup'] as num?)?.toInt() ?? 0,
      pairedKodeBarang: data['pairedKodeBarang'] as String?,
      itemType: data['itemType'] as String? ?? 'BODY',
      modalCup: numVal('modalCup', local?.modalCup ?? 0.0),
      modalTutup: numVal('modalTutup', local?.modalTutup ?? 0.0),
      modalSablon: numVal('modalSablon', local?.modalSablon ?? 0.0),
      feeMarketing: numVal('feeMarketing', local?.feeMarketing ?? 0.0),
      ongkirKirim: numVal('ongkirKirim', local?.ongkirKirim ?? 0.0),
      diskonItem: numVal('diskonItem', local?.diskonItem ?? 0.0),
      totalModalPerPcs: numVal('totalModalPerPcs', local?.totalModalPerPcs ?? 0.0),
      hppFifoPerPcs: numVal('hppFifoPerPcs', local?.hppFifoPerPcs ?? 0.0),
      ukuranLogo: data['ukuranLogo'] as String? ?? local?.ukuranLogo,
      asalBatch: data['asalBatch'] as String? ?? local?.asalBatch,
    );
  }
}

class PaymentEntity {
  final String id;
  final String invoiceId;
  final String tanggal;
  final double jumlah;
  final String metode;
  final String? catatan;
  final String? buktiPath;
  final int createdAt;

  /// Email yang mencatat baris ini (Odoo: create_uid). Kosong untuk data lama.
  final String? oleh;

  const PaymentEntity({
    required this.id,
    required this.invoiceId,
    required this.tanggal,
    required this.jumlah,
    this.metode = 'Transfer Bank BCA',
    this.catatan,
    this.buktiPath,
    int? createdAt,
    this.oleh,
  }) : createdAt = createdAt ?? 0;

  PaymentEntity copyWith({
    String? id,
    String? invoiceId,
    String? tanggal,
    double? jumlah,
    String? metode,
    Object? catatan = _sentinel,
    Object? buktiPath = _sentinel,
    int? createdAt,
    String? oleh,
  }) =>
      PaymentEntity(
        id: id ?? this.id,
        invoiceId: invoiceId ?? this.invoiceId,
        tanggal: tanggal ?? this.tanggal,
        jumlah: jumlah ?? this.jumlah,
        metode: metode ?? this.metode,
        catatan: identical(catatan, _sentinel) ? this.catatan : catatan as String?,
        buktiPath: identical(buktiPath, _sentinel) ? this.buktiPath : buktiPath as String?,
        createdAt: createdAt ?? this.createdAt,
        oleh: oleh ?? this.oleh,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'invoiceId': invoiceId,
        'tanggal': tanggal,
        'jumlah': jumlah,
        'metode': metode,
        'catatan': catatan,
        'buktiPath': buktiPath,
        'createdAt': createdAt,
        if (oleh != null) 'oleh': oleh,
      };

  factory PaymentEntity.fromFirestore(String id, Map<String, dynamic> data) => PaymentEntity(
        id: id,
        invoiceId: data['invoiceId'] as String? ?? '',
        tanggal: data['tanggal'] as String? ?? '',
        jumlah: (data['jumlah'] as num?)?.toDouble() ?? 0.0,
        metode: data['metode'] as String? ?? 'Transfer Bank BCA',
        catatan: data['catatan'] as String?,
        buktiPath: data['buktiPath'] as String? ?? data['buktiTransferUrl'] as String?,
        createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        oleh: data['oleh'] as String?,
      );
}

class SuratJalanEntity {
  final String id;
  final String nomorSuratJalan;
  final String invoiceId;
  final String tanggal;
  final String? jamDatang;
  final String? jamKeluar;
  final String? namaKurir;
  final String? catatan;
  final String? namaPenerima;
  final String? namaKepalaGudang;
  final String status; // DRAFT, DALAM_PENGIRIMAN, DITERIMA, TERKIRIM
  final String? buktiFotoPath;
  final int? diterimaTanggal;
  /// Foto kurir + barang saat diserahkan (wajib sejak 2026-10-28).
  final String? fotoKurir;
  final int createdAt;

  /// Email yang mencatat baris ini (Odoo: create_uid). Kosong untuk data lama.
  final String? oleh;

  /// Kirim sebagian: id baris invoice → pcs di SJ ini. null = SJ lama (seluruh pesanan sekaligus).
  final Map<String, int>? rincian;

  /// Nilai penjualan (termasuk PPN) dan HPP FIFO barang di SJ ini; dasar jurnal per kiriman.
  final double? nilaiKirim;
  final double? hppKirim;

  /// Ekspedisi pihak ketiga (Odoo: carrier + tracking ref): nama, layanan, ongkir, no. resi.
  /// kasOngkirId = id transaksi kas bayar ongkir, atau 'CUSTOMER' bila ongkir ditanggung customer.
  final String? ekspedisi, layananEkspedisi, noResi, kasOngkirId;
  final double? ongkir;

  /// Janji ekspedisi (hari maksimum) saat dipilih; dibandingkan dengan tanggal diterima untuk ketepatan waktu.
  final int? estimasiHari;

  /// ID order Biteship bila pengiriman dipesan dari aplikasi ('' = dibatalkan).
  final String? biteshipOrderId;

  /// Hasil kemas (koli nyata) bila admin mengubah usulan; '' / null = usulan otomatis. Lihat bacaKoli.
  final String? kemasanKirim;

  /// Berat ditagih menurut resi ekspedisi (kg), untuk cek akurasi data kemasan.
  final double? beratResi;

  /// Nomor polisi / plat nomor kendaraan armada pengiriman.
  final String? platNomor;

  const SuratJalanEntity({
    required this.id,
    required this.nomorSuratJalan,
    required this.invoiceId,
    required this.tanggal,
    this.jamDatang,
    this.jamKeluar,
    this.namaKurir,
    this.catatan = 'CLOSED',
    this.namaPenerima,
    this.namaKepalaGudang = 'Kepala Gudang Indopack',
    this.status = 'TERKIRIM',
    this.buktiFotoPath,
    this.diterimaTanggal,
    this.fotoKurir,
    int? createdAt,
    this.oleh,
    this.rincian,
    this.nilaiKirim,
    this.hppKirim,
    this.ekspedisi,
    this.layananEkspedisi,
    this.noResi,
    this.kasOngkirId,
    this.ongkir,
    this.estimasiHari,
    this.biteshipOrderId,
    this.kemasanKirim,
    this.beratResi,
    this.platNomor,
  }) : createdAt = createdAt ?? 0;

  SuratJalanEntity copyWith({
    String? id,
    String? nomorSuratJalan,
    String? invoiceId,
    String? tanggal,
    Object? jamDatang = _sentinel,
    Object? jamKeluar = _sentinel,
    Object? namaKurir = _sentinel,
    Object? catatan = _sentinel,
    Object? namaPenerima = _sentinel,
    Object? namaKepalaGudang = _sentinel,
    String? status,
    Object? buktiFotoPath = _sentinel,
    Object? diterimaTanggal = _sentinel,
    Object? fotoKurir = _sentinel,
    int? createdAt,
    String? oleh,
    Map<String, int>? rincian,
    double? nilaiKirim,
    double? hppKirim,
    String? ekspedisi,
    String? layananEkspedisi,
    String? noResi,
    String? kasOngkirId,
    double? ongkir,
    int? estimasiHari,
    String? biteshipOrderId,
    String? kemasanKirim,
    double? beratResi,
    Object? platNomor = _sentinel,
  }) =>
      SuratJalanEntity(
        id: id ?? this.id,
        nomorSuratJalan: nomorSuratJalan ?? this.nomorSuratJalan,
        invoiceId: invoiceId ?? this.invoiceId,
        tanggal: tanggal ?? this.tanggal,
        jamDatang: identical(jamDatang, _sentinel) ? this.jamDatang : jamDatang as String?,
        jamKeluar: identical(jamKeluar, _sentinel) ? this.jamKeluar : jamKeluar as String?,
        namaKurir: identical(namaKurir, _sentinel) ? this.namaKurir : namaKurir as String?,
        catatan: identical(catatan, _sentinel) ? this.catatan : catatan as String?,
        namaPenerima: identical(namaPenerima, _sentinel) ? this.namaPenerima : namaPenerima as String?,
        namaKepalaGudang: identical(namaKepalaGudang, _sentinel) ? this.namaKepalaGudang : namaKepalaGudang as String?,
        status: status ?? this.status,
        buktiFotoPath: identical(buktiFotoPath, _sentinel) ? this.buktiFotoPath : buktiFotoPath as String?,
        diterimaTanggal: identical(diterimaTanggal, _sentinel) ? this.diterimaTanggal : diterimaTanggal as int?,
        fotoKurir: identical(fotoKurir, _sentinel) ? this.fotoKurir : fotoKurir as String?,
        createdAt: createdAt ?? this.createdAt,
        oleh: oleh ?? this.oleh,
        rincian: rincian ?? this.rincian,
        nilaiKirim: nilaiKirim ?? this.nilaiKirim,
        hppKirim: hppKirim ?? this.hppKirim,
        ekspedisi: ekspedisi ?? this.ekspedisi,
        layananEkspedisi: layananEkspedisi ?? this.layananEkspedisi,
        noResi: noResi ?? this.noResi,
        kasOngkirId: kasOngkirId ?? this.kasOngkirId,
        ongkir: ongkir ?? this.ongkir,
        estimasiHari: estimasiHari ?? this.estimasiHari,
        biteshipOrderId: biteshipOrderId ?? this.biteshipOrderId,
        kemasanKirim: kemasanKirim ?? this.kemasanKirim,
        beratResi: beratResi ?? this.beratResi,
        platNomor: identical(platNomor, _sentinel) ? this.platNomor : platNomor as String?,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'nomorSuratJalan': nomorSuratJalan,
        'invoiceId': invoiceId,
        'tanggal': tanggal,
        'jamDatang': jamDatang,
        'jamKeluar': jamKeluar,
        'namaKurir': namaKurir,
        'catatan': catatan,
        'namaPenerima': namaPenerima,
        'namaKepalaGudang': namaKepalaGudang,
        // Bukti kirim/terima ikut disinkron supaya terlihat di semua HP.
        'status': status,
        'buktiFotoPath': buktiFotoPath,
        'diterimaTanggal': diterimaTanggal,
        'fotoKurir': fotoKurir,
        'createdAt': createdAt,
        if (oleh != null) 'oleh': oleh,
        'rincian': rincian,
        'nilaiKirim': nilaiKirim,
        'hppKirim': hppKirim,
        'ekspedisi': ekspedisi,
        'layananEkspedisi': layananEkspedisi,
        'noResi': noResi,
        'kasOngkirId': kasOngkirId,
        'ongkir': ongkir,
        'estimasiHari': estimasiHari,
        'biteshipOrderId': biteshipOrderId,
        'kemasanKirim': kemasanKirim,
        'beratResi': beratResi,
        'stockDeducted': true,
        if (platNomor != null) 'platNomor': platNomor,
      };

  factory SuratJalanEntity.fromFirestore(String id, Map<String, dynamic> data) {
    final batchLot = (data['batchLot'] ?? data['lotBahan'] ?? '').toString().trim();
    var cat = data['catatan'] as String? ?? 'CLOSED';
    if (batchLot.isNotEmpty && !cat.contains(batchLot)) {
      cat = cat == 'CLOSED' ? 'Batch: $batchLot' : '$cat · Batch: $batchLot';
    }
    return SuratJalanEntity(
      id: id,
      nomorSuratJalan: (data['nomorSuratJalan'] ?? data['noSj'] ?? '') as String,
      invoiceId: data['invoiceId'] as String? ?? '',
      tanggal: data['tanggal'] as String? ?? '',
      jamDatang: data['jamDatang'] as String?,
      jamKeluar: data['jamKeluar'] as String?,
      namaKurir: (data['namaKurir'] ?? data['kurir']) as String?,
      catatan: cat,
        namaPenerima: data['namaPenerima'] as String?,
        namaKepalaGudang: data['namaKepalaGudang'] as String? ?? 'Kepala Gudang Indopack',
        status: data['status'] as String? ?? 'TERKIRIM',
        buktiFotoPath: data['buktiFotoPath'] as String?,
        diterimaTanggal: (data['diterimaTanggal'] as num?)?.toInt(),
        fotoKurir: data['fotoKurir'] as String?,
        rincian: (data['rincian'] as Map?)?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())),
        nilaiKirim: (data['nilaiKirim'] as num?)?.toDouble(),
        hppKirim: (data['hppKirim'] as num?)?.toDouble(),
        ekspedisi: data['ekspedisi'] as String?,
        layananEkspedisi: data['layananEkspedisi'] as String?,
        noResi: data['noResi'] as String?,
        kasOngkirId: data['kasOngkirId'] as String?,
        ongkir: (data['ongkir'] as num?)?.toDouble(),
        estimasiHari: (data['estimasiHari'] as num?)?.toInt(),
        biteshipOrderId: data['biteshipOrderId'] as String?,
        kemasanKirim: data['kemasanKirim'] as String?,
        beratResi: (data['beratResi'] as num?)?.toDouble(),
        platNomor: data['platNomor'] as String?,
        createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        oleh: data['oleh'] as String?,
      );
  }
}

class ExpenseEntity {
  final String id;
  final String tanggal;
  final String kategori;
  final double jumlah;
  final String keterangan;
  final int createdAt;

  ExpenseEntity({
    required this.id,
    required this.tanggal,
    required this.kategori,
    required this.jumlah,
    this.keterangan = '',
    int? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;
}

class InitialBalanceEntity {
  final int id;
  final String tanggal;
  final double jumlah;
  final int updatedAt;

  InitialBalanceEntity({
    this.id = 1,
    required this.tanggal,
    this.jumlah = 0.0,
    int? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;
}

class CashflowTransactionEntity {
  final String id;
  final String tanggal;
  final int timestamp;
  final double nominal;
  final String kategori;
  final String tipe; // MASUK, KELUAR
  final String metodePembayaran;
  final String? sumberDana;
  final String keterangan;
  final String? buktiPath;
  final String? invoiceId;
  final String statusApproval; // Disetujui, Menunggu Persetujuan, Ditolak
  final String? alasanPenolakan;
  final String? referensiTransaksi;
  final String? hutangPiutangId;
  final int createdAt;

  /// Email yang mencatat baris ini (Odoo: create_uid). Kosong untuk data lama.
  final String? oleh;
  /// PPN Masukan di dalam nominal (pembelian tunai dari supplier PKP).
  final double ppn;
  /// Potongan kasbon karyawan saat bayar gaji bersih (P1-3).
  final double potongKasbon;

  const CashflowTransactionEntity({
    required this.id,
    required this.tanggal,
    int? timestamp,
    required this.nominal,
    required this.kategori,
    required this.tipe,
    this.metodePembayaran = 'Transfer Bank',
    this.sumberDana,
    this.keterangan = '',
    this.buktiPath,
    this.invoiceId,
    this.statusApproval = 'Disetujui',
    this.alasanPenolakan,
    this.referensiTransaksi,
    this.hutangPiutangId,
    int? createdAt,
    this.oleh,
    this.ppn = 0.0,
    this.potongKasbon = 0.0,
  })  : timestamp = timestamp ?? 0,
        createdAt = createdAt ?? 0;

  CashflowTransactionEntity copyWith({
    String? id,
    String? tanggal,
    int? timestamp,
    double? nominal,
    String? kategori,
    String? tipe,
    String? metodePembayaran,
    Object? sumberDana = _sentinel,
    String? keterangan,
    Object? buktiPath = _sentinel,
    Object? invoiceId = _sentinel,
    String? statusApproval,
    Object? alasanPenolakan = _sentinel,
    Object? referensiTransaksi = _sentinel,
    Object? hutangPiutangId = _sentinel,
    int? createdAt,
    String? oleh,
    double? ppn,
    double? potongKasbon,
  }) =>
      CashflowTransactionEntity(
        id: id ?? this.id,
        tanggal: tanggal ?? this.tanggal,
        timestamp: timestamp ?? this.timestamp,
        nominal: nominal ?? this.nominal,
        kategori: kategori ?? this.kategori,
        tipe: tipe ?? this.tipe,
        metodePembayaran: metodePembayaran ?? this.metodePembayaran,
        sumberDana: identical(sumberDana, _sentinel) ? this.sumberDana : sumberDana as String?,
        keterangan: keterangan ?? this.keterangan,
        buktiPath: identical(buktiPath, _sentinel) ? this.buktiPath : buktiPath as String?,
        invoiceId: identical(invoiceId, _sentinel) ? this.invoiceId : invoiceId as String?,
        statusApproval: statusApproval ?? this.statusApproval,
        alasanPenolakan: identical(alasanPenolakan, _sentinel) ? this.alasanPenolakan : alasanPenolakan as String?,
        referensiTransaksi: identical(referensiTransaksi, _sentinel) ? this.referensiTransaksi : referensiTransaksi as String?,
        hutangPiutangId: identical(hutangPiutangId, _sentinel) ? this.hutangPiutangId : hutangPiutangId as String?,
        createdAt: createdAt ?? this.createdAt,
        oleh: oleh ?? this.oleh,
        ppn: ppn ?? this.ppn,
        potongKasbon: potongKasbon ?? this.potongKasbon,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'tanggal': tanggal,
        'timestamp': timestamp,
        'nominal': nominal,
        'kategori': kategori,
        'tipe': tipe,
        'metodePembayaran': metodePembayaran,
        'sumberDana': sumberDana,
        'keterangan': keterangan,
        'buktiPath': buktiPath,
        'invoiceId': invoiceId,
        'statusApproval': statusApproval,
        'alasanPenolakan': alasanPenolakan,
        'referensiTransaksi': referensiTransaksi,
        'hutangPiutangId': hutangPiutangId,
        'createdAt': createdAt,
        if (oleh != null) 'oleh': oleh,
        'ppn': ppn,
        'potongKasbon': potongKasbon,
      };

  factory CashflowTransactionEntity.fromFirestore(String id, Map<String, dynamic> data) => CashflowTransactionEntity(
        id: id,
        tanggal: data['tanggal'] as String? ?? '',
        timestamp: (data['timestamp'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        nominal: (data['nominal'] as num?)?.toDouble() ?? 0.0,
        kategori: data['kategori'] as String? ?? '',
        tipe: data['tipe'] as String? ?? 'MASUK',
        metodePembayaran: data['metodePembayaran'] as String? ?? 'Transfer Bank',
        sumberDana: data['sumberDana'] as String?,
        keterangan: data['keterangan'] as String? ?? '',
        buktiPath: data['buktiPath'] as String? ?? data['buktiTransferUrl'] as String?,
        invoiceId: data['invoiceId'] as String?,
        statusApproval: data['statusApproval'] as String? ?? 'Disetujui',
        alasanPenolakan: data['alasanPenolakan'] as String?,
        referensiTransaksi: data['referensiTransaksi'] as String?,
        hutangPiutangId: data['hutangPiutangId'] as String?,
        createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        oleh: data['oleh'] as String?,
        ppn: (data['ppn'] as num?)?.toDouble() ?? 0.0,
        potongKasbon: (data['potongKasbon'] as num?)?.toDouble() ?? 0.0,
      );
}

class CashflowCategoryEntity {
  final String id;
  final String nama;
  final String tipe;
  final String iconName;

  CashflowCategoryEntity({
    required this.id,
    required this.nama,
    this.tipe = 'SEMUA',
    this.iconName = 'category',
  });
}

class HutangPiutangEntity {
  final String id;
  final String tipe; // HUTANG, PIUTANG
  final String pihak;
  final String keterangan;
  final double nominal;
  final String tanggal;
  final String? jatuhTempo;
  final String status; // Belum Lunas, Lunas
  final String? statusFaktur; // MENUNGGU, TERBIT
  /// Perkiraan tanggal faktur supplier datang, selama faktur belum ada.
  final String? perkiraanFaktur;
  final String? nomorFaktur;
  final String? tanggalFaktur;
  final String? poId;
  final int createdAt;

  /// Id customer atau supplier master, supaya riwayat tidak putus kalau namanya berubah. Kosong untuk mitra dan data lama.
  final String? pihakId;
  /// PPN Masukan di dalam nominal (faktur supplier PKP).
  final double ppn;
  final String? sumberTipe;
  final String? sumberId;
  final String? invoiceId;
  /// H11 (P2-11): Versi optimistic locking untuk mencegah penulisan usang bersamaan.
  final int versi;

  const HutangPiutangEntity({
    required this.id,
    required this.tipe,
    required this.pihak,
    this.keterangan = '',
    required this.nominal,
    required this.tanggal,
    this.jatuhTempo,
    this.status = 'Belum Lunas',
    this.statusFaktur,
    this.perkiraanFaktur,
    this.nomorFaktur,
    this.tanggalFaktur,
    this.poId,
    int? createdAt,
    this.pihakId,
    this.ppn = 0.0,
    this.sumberTipe,
    this.sumberId,
    this.invoiceId,
    this.versi = 1,
  }) : createdAt = createdAt ?? 0;

  HutangPiutangEntity copyWith({
    String? id,
    String? tipe,
    String? pihak,
    String? keterangan,
    double? nominal,
    String? tanggal,
    Object? jatuhTempo = _sentinel,
    String? status,
    Object? statusFaktur = _sentinel,
    Object? perkiraanFaktur = _sentinel,
    Object? nomorFaktur = _sentinel,
    Object? tanggalFaktur = _sentinel,
    Object? poId = _sentinel,
    int? createdAt,
    String? pihakId,
    double? ppn,
    Object? sumberTipe = _sentinel,
    Object? sumberId = _sentinel,
    Object? invoiceId = _sentinel,
    int? versi,
  }) =>
      HutangPiutangEntity(
        id: id ?? this.id,
        tipe: tipe ?? this.tipe,
        pihak: pihak ?? this.pihak,
        keterangan: keterangan ?? this.keterangan,
        nominal: nominal ?? this.nominal,
        tanggal: tanggal ?? this.tanggal,
        jatuhTempo: identical(jatuhTempo, _sentinel) ? this.jatuhTempo : jatuhTempo as String?,
        status: status ?? this.status,
        statusFaktur: identical(statusFaktur, _sentinel) ? this.statusFaktur : statusFaktur as String?,
        perkiraanFaktur: identical(perkiraanFaktur, _sentinel) ? this.perkiraanFaktur : perkiraanFaktur as String?,
        nomorFaktur: identical(nomorFaktur, _sentinel) ? this.nomorFaktur : nomorFaktur as String?,
        tanggalFaktur: identical(tanggalFaktur, _sentinel) ? this.tanggalFaktur : tanggalFaktur as String?,
        poId: identical(poId, _sentinel) ? this.poId : poId as String?,
        createdAt: createdAt ?? this.createdAt,
        pihakId: pihakId ?? this.pihakId,
        ppn: ppn ?? this.ppn,
        sumberTipe: identical(sumberTipe, _sentinel) ? this.sumberTipe : sumberTipe as String?,
        sumberId: identical(sumberId, _sentinel) ? this.sumberId : sumberId as String?,
        invoiceId: identical(invoiceId, _sentinel) ? this.invoiceId : invoiceId as String?,
        versi: versi ?? this.versi,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'tipe': tipe,
        'pihak': pihak,
        'keterangan': keterangan,
        'nominal': nominal,
        'tanggal': tanggal,
        'jatuhTempo': jatuhTempo,
        'status': status,
        'statusFaktur': statusFaktur,
        'perkiraanFaktur': perkiraanFaktur,
        'nomorFaktur': nomorFaktur,
        'tanggalFaktur': tanggalFaktur,
        'poId': poId,
        'createdAt': createdAt,
        if (pihakId != null) 'pihakId': pihakId,
        'ppn': ppn,
        if (sumberTipe != null) 'sumberTipe': sumberTipe,
        if (sumberId != null) 'sumberId': sumberId,
        if (invoiceId != null) 'invoiceId': invoiceId,
        'versi': versi,
      };

  factory HutangPiutangEntity.fromFirestore(String id, Map<String, dynamic> data) => HutangPiutangEntity(
        id: id,
        tipe: data['tipe'] as String? ?? 'HUTANG',
        pihak: data['pihak'] as String? ?? '',
        keterangan: data['keterangan'] as String? ?? '',
        nominal: (data['nominal'] as num?)?.toDouble() ?? 0.0,
        tanggal: data['tanggal'] as String? ?? '',
        jatuhTempo: data['jatuhTempo'] as String?,
        status: data['status'] as String? ?? 'Belum Lunas',
        statusFaktur: data['statusFaktur'] as String?,
        perkiraanFaktur: data['perkiraanFaktur'] as String?,
        nomorFaktur: data['nomorFaktur'] as String?,
        tanggalFaktur: data['tanggalFaktur'] as String?,
        poId: data['poId'] as String?,
        createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        pihakId: data['pihakId'] as String? ?? data['supplierId'] as String?,
        ppn: (data['ppn'] as num?)?.toDouble() ?? 0.0,
        sumberTipe: data['sumberTipe'] as String?,
        sumberId: data['sumberId'] as String?,
        invoiceId: data['invoiceId'] as String?,
        versi: (data['versi'] as num?)?.toInt() ?? 1,
      );
}

class ProductionTaskEntity {
  final String id;
  final String nomorTask;
  final String kodeBarang;
  final String namaBarang;
  final int qtyTarget;
  final String deadlineTanggal;
  final String deadlineJam;
  final String urgency; // Urgent, Tinggi, Sedang, Rendah
  final bool isAutoMTO;
  final String status; // Menunggu, Proses, Selesai, Terkendala
  final String? catatan;
  final String? operator;
  final int? selesaiTimestamp;
  final String? alasanKendala;
  final int orderIndex;
  final String? buktiFotoSelesai;
  final String? desainPath;
  final int? mulaiTimestamp;
  final int createdAt;
  final bool logoBaru;
  final String? alasanTelat;
  final int qtyReject;
  final String? alasanReject;
  final int qtyLebih;
  final int qtyPakaiSisa;
  /// Mulai yang dikunci admin di papan jadwal ("yyyy-MM-dd HH:mm"); null = ikut antrean otomatis.
  final String? slotKunci;
  /// Jumlah yang sudah jadi saat tugas belum selesai; sisanya dijadwalkan ulang.
  final int qtyJadi;

  /// Asal tugas: PESANAN (invoice), STOK, SAMPEL, STOK_CUSTOMER (cetak duluan untuk customer langganan).
  final String sumber;

  /// Untuk STOK_CUSTOMER: hasil cetak jadi sisa sablon customer ini.
  final String? customerId;

  /// Mesin yang dipakai (dipilih saat Mulai); null = dibagi otomatis oleh penjadwal.
  final String? mesin;

  /// Digabung: dikerjakan tepat setelah tugas ini (desain sama), screen tidak dipasang ulang.
  final String? ikutTugas;

  /// I7 (P3-7): ID mitra sablon (SupplierEntity) yang mengerjakan tugas luar ini; null = mitra default pertama.
  final String? mitraId;

  /// I8 (P3-8): Penanda tugas produksi virtual / tentatif (menunggu DP atau ACC Owner).
  final bool tentatif;

  const ProductionTaskEntity({
    required this.id,
    required this.nomorTask,
    required this.kodeBarang,
    required this.namaBarang,
    required this.qtyTarget,
    required this.deadlineTanggal,
    this.deadlineJam = '17:00',
    this.urgency = 'Sedang',
    this.isAutoMTO = false,
    this.status = 'Menunggu',
    this.catatan,
    this.operator,
    this.selesaiTimestamp,
    this.alasanKendala,
    this.orderIndex = 0,
    this.buktiFotoSelesai,
    this.desainPath,
    this.mulaiTimestamp,
    int? createdAt,
    this.logoBaru = true,
    this.alasanTelat,
    this.qtyReject = 0,
    this.alasanReject,
    this.qtyLebih = 0,
    this.qtyPakaiSisa = 0,
    this.slotKunci,
    this.qtyJadi = 0,
    this.sumber = 'PESANAN',
    this.customerId,
    this.mesin,
    this.ikutTugas,
    this.mitraId,
    this.tentatif = false,
  }) : createdAt = createdAt ?? 0;

  ProductionTaskEntity copyWith({
    String? id,
    String? nomorTask,
    String? kodeBarang,
    String? namaBarang,
    int? qtyTarget,
    String? deadlineTanggal,
    String? deadlineJam,
    String? urgency,
    bool? isAutoMTO,
    String? status,
    Object? catatan = _sentinel,
    Object? operator = _sentinel,
    Object? selesaiTimestamp = _sentinel,
    Object? alasanKendala = _sentinel,
    int? orderIndex,
    Object? buktiFotoSelesai = _sentinel,
    Object? desainPath = _sentinel,
    Object? mulaiTimestamp = _sentinel,
    int? createdAt,
    bool? logoBaru,
    Object? alasanTelat = _sentinel,
    int? qtyReject,
    Object? alasanReject = _sentinel,
    int? qtyLebih,
    int? qtyPakaiSisa,
    Object? slotKunci = _sentinel,
    int? qtyJadi,
    String? sumber,
    String? customerId,
    String? mesin,
    Object? ikutTugas = _sentinel,
    Object? mitraId = _sentinel,
    bool? tentatif,
  }) =>
      ProductionTaskEntity(
        id: id ?? this.id,
        nomorTask: nomorTask ?? this.nomorTask,
        kodeBarang: kodeBarang ?? this.kodeBarang,
        namaBarang: namaBarang ?? this.namaBarang,
        qtyTarget: qtyTarget ?? this.qtyTarget,
        deadlineTanggal: deadlineTanggal ?? this.deadlineTanggal,
        deadlineJam: deadlineJam ?? this.deadlineJam,
        urgency: urgency ?? this.urgency,
        isAutoMTO: isAutoMTO ?? this.isAutoMTO,
        status: status ?? this.status,
        catatan: identical(catatan, _sentinel) ? this.catatan : catatan as String?,
        operator: identical(operator, _sentinel) ? this.operator : operator as String?,
        selesaiTimestamp: identical(selesaiTimestamp, _sentinel) ? this.selesaiTimestamp : selesaiTimestamp as int?,
        alasanKendala: identical(alasanKendala, _sentinel) ? this.alasanKendala : alasanKendala as String?,
        orderIndex: orderIndex ?? this.orderIndex,
        buktiFotoSelesai: identical(buktiFotoSelesai, _sentinel) ? this.buktiFotoSelesai : buktiFotoSelesai as String?,
        desainPath: identical(desainPath, _sentinel) ? this.desainPath : desainPath as String?,
        mulaiTimestamp: identical(mulaiTimestamp, _sentinel) ? this.mulaiTimestamp : mulaiTimestamp as int?,
        createdAt: createdAt ?? this.createdAt,
        logoBaru: logoBaru ?? this.logoBaru,
        alasanTelat: identical(alasanTelat, _sentinel) ? this.alasanTelat : alasanTelat as String?,
        qtyReject: qtyReject ?? this.qtyReject,
        alasanReject: identical(alasanReject, _sentinel) ? this.alasanReject : alasanReject as String?,
        qtyLebih: qtyLebih ?? this.qtyLebih,
        qtyPakaiSisa: qtyPakaiSisa ?? this.qtyPakaiSisa,
        slotKunci: identical(slotKunci, _sentinel) ? this.slotKunci : slotKunci as String?,
        qtyJadi: qtyJadi ?? this.qtyJadi,
        sumber: sumber ?? this.sumber,
        customerId: customerId ?? this.customerId,
        mesin: mesin ?? this.mesin,
        ikutTugas: identical(ikutTugas, _sentinel) ? this.ikutTugas : ikutTugas as String?,
        mitraId: identical(mitraId, _sentinel) ? this.mitraId : mitraId as String?,
        tentatif: tentatif ?? this.tentatif,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'nomorTask': nomorTask,
        'kodeBarang': kodeBarang,
        'namaBarang': namaBarang,
        'qtyTarget': qtyTarget,
        'deadlineTanggal': deadlineTanggal,
        'deadlineJam': deadlineJam,
        'urgency': urgency,
        'isAutoMTO': isAutoMTO,
        'status': status,
        'catatan': catatan,
        'operator': operator,
        'selesaiTimestamp': selesaiTimestamp,
        'alasanKendala': alasanKendala,
        'orderIndex': orderIndex,
        'buktiFotoSelesai': buktiFotoSelesai,
        'desainPath': desainPath,
        'mulaiTimestamp': mulaiTimestamp,
        'createdAt': createdAt,
        'logoBaru': logoBaru,
        'alasanTelat': alasanTelat,
        'qtyReject': qtyReject,
        'alasanReject': alasanReject,
        'qtyLebih': qtyLebih,
        'qtyPakaiSisa': qtyPakaiSisa,
        'slotKunci': slotKunci,
        'qtyJadi': qtyJadi,
        'sumber': sumber,
        'customerId': customerId,
        'mesin': mesin,
        'ikutTugas': ikutTugas,
        if (mitraId != null) 'mitraId': mitraId,
        'tentatif': tentatif,
      };

  factory ProductionTaskEntity.fromFirestore(String id, Map<String, dynamic> data) {
    final batchLot = (data['batchLot'] ?? data['lotBahan'] ?? '').toString().trim();
    var cat = data['catatan'] as String?;
    if (batchLot.isNotEmpty && !(cat?.contains(batchLot) ?? false)) {
      cat = [if (cat != null && cat.trim().isNotEmpty) cat.trim(), 'Lot: $batchLot'].join(' · ');
    }
    final rawStatus = (data['status'] as String? ?? 'Menunggu').trim();
    final normStatus = switch (rawStatus.toUpperCase()) {
      'SELESAI' => 'Selesai',
      'PROSES' || 'BERJALAN' => 'Berjalan',
      'ANTRIAN' || 'MENUNGGU' => 'Menunggu',
      _ => rawStatus,
    };
    return ProductionTaskEntity(
      id: id,
      nomorTask: (data['nomorTask'] ?? data['noWo'] ?? id) as String,
      kodeBarang: (data['kodeBarang'] ?? data['sku'] ?? '') as String,
      namaBarang: (data['namaBarang'] ?? data['produk'] ?? '') as String,
      qtyTarget: ((data['qtyTarget'] ?? data['qtyRencana'] ?? data['qty']) as num?)?.toInt() ?? 0,
      deadlineTanggal: (data['deadlineTanggal'] ?? data['tanggal'] ?? '') as String,
      deadlineJam: data['deadlineJam'] as String? ?? '17:00',
      urgency: data['urgency'] as String? ?? 'Sedang',
      isAutoMTO: data['isAutoMTO'] as bool? ?? false,
      status: normStatus,
      catatan: cat,
        operator: data['operator'] as String?,
        selesaiTimestamp: (data['selesaiTimestamp'] as num?)?.toInt(),
        alasanKendala: data['alasanKendala'] as String?,
        orderIndex: (data['orderIndex'] as num?)?.toInt() ?? 0,
        buktiFotoSelesai: data['buktiFotoSelesai'] as String?,
        desainPath: data['desainPath'] as String?,
        mulaiTimestamp: (data['mulaiTimestamp'] as num?)?.toInt(),
        createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        logoBaru: data['logoBaru'] as bool? ?? true,
        alasanTelat: data['alasanTelat'] as String?,
        qtyReject: (data['qtyReject'] as num?)?.toInt() ?? 0,
        alasanReject: data['alasanReject'] as String?,
        qtyLebih: (data['qtyLebih'] as num?)?.toInt() ?? 0,
        qtyPakaiSisa: (data['qtyPakaiSisa'] as num?)?.toInt() ?? 0,
        slotKunci: data['slotKunci'] as String?,
        qtyJadi: (data['qtyJadi'] as num?)?.toInt() ?? 0,
        sumber: data['sumber'] as String? ?? 'PESANAN',
        customerId: data['customerId'] as String?,
        mesin: data['mesin'] as String?,
        ikutTugas: data['ikutTugas'] as String?,
        mitraId: data['mitraId'] as String?,
        tentatif: data['tentatif'] as bool? ?? false,
      );
  }
}

class ProductionTaskInvoiceCrossRef {
  final String taskId;
  final String invoiceId;
  final int qtyDefisit;

  ProductionTaskInvoiceCrossRef({
    required this.taskId,
    required this.invoiceId,
    required this.qtyDefisit,
  });
}

class SupplierEntity {
  final String id;
  final String nama;
  final String? kontak;
  final String alamat;
  final String? pic;
  final String? npwp;
  final String? rekening;
  final int terminHari;
  final String? catatan;
  final double tarifSablonPerPcs;
  final bool isMarketing;

  /// Email & orang kontak tambahan (Odoo: Contacts & Addresses), lihat bacaOrangKontak.
  final String? email, kontakLain;
  final int createdAt;

  const SupplierEntity({
    required this.id,
    required this.nama,
    this.kontak,
    this.alamat = '',
    this.pic,
    this.npwp,
    this.rekening,
    this.terminHari = 30,
    this.catatan,
    this.tarifSablonPerPcs = 0.0,
    this.isMarketing = false,
    this.email,
    this.kontakLain,
    int? createdAt,
  }) : createdAt = createdAt ?? 0;

  SupplierEntity copyWith({
    String? id,
    String? nama,
    Object? kontak = _sentinel,
    String? alamat,
    Object? pic = _sentinel,
    Object? npwp = _sentinel,
    Object? rekening = _sentinel,
    int? terminHari,
    Object? catatan = _sentinel,
    double? tarifSablonPerPcs,
    bool? isMarketing,
    String? email,
    String? kontakLain,
    int? createdAt,
  }) =>
      SupplierEntity(
        id: id ?? this.id,
        nama: nama ?? this.nama,
        kontak: identical(kontak, _sentinel) ? this.kontak : kontak as String?,
        alamat: alamat ?? this.alamat,
        pic: identical(pic, _sentinel) ? this.pic : pic as String?,
        npwp: identical(npwp, _sentinel) ? this.npwp : npwp as String?,
        rekening: identical(rekening, _sentinel) ? this.rekening : rekening as String?,
        terminHari: terminHari ?? this.terminHari,
        catatan: identical(catatan, _sentinel) ? this.catatan : catatan as String?,
        tarifSablonPerPcs: tarifSablonPerPcs ?? this.tarifSablonPerPcs,
        isMarketing: isMarketing ?? this.isMarketing,
        email: email ?? this.email,
        kontakLain: kontakLain ?? this.kontakLain,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'nama': nama,
        'name': nama,
        'kontak': kontak,
        'phone': kontak,
        'alamat': alamat,
        'pic': pic,
        'npwp': npwp,
        'rekening': rekening,
        'terminHari': terminHari,
        'tarifSablonPerPcs': tarifSablonPerPcs,
        'isMarketing': isMarketing,
        'email': email,
        'kontakLain': kontakLain,
        'catatan': catatan,
        'createdAt': createdAt,
      };

  factory SupplierEntity.fromFirestore(String id, Map<String, dynamic> data) => SupplierEntity(
        id: id,
        nama: (data['nama'] ?? data['name'] ?? '') as String,
        kontak: (data['kontak'] ?? data['phone']) as String?,
        alamat: data['alamat'] as String? ?? '',
        pic: data['pic'] as String?,
        npwp: data['npwp'] as String?,
        rekening: data['rekening'] as String?,
        terminHari: (data['terminHari'] as num?)?.toInt() ?? 30,
        tarifSablonPerPcs: (data['tarifSablonPerPcs'] as num?)?.toDouble() ?? 0.0,
        isMarketing: data['isMarketing'] as bool? ?? false,
        email: data['email'] as String?,
        kontakLain: data['kontakLain'] as String?,
        catatan: data['catatan'] as String?,
        createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      );
}

class PurchaseOrderEntity {
  final String id;
  final String nomorPO;
  final String supplierId;
  final String tanggalPesan;
  final String? estimasiTerima;
  final String status; // Dipesan, Dikirim Supplier, Diterima, Batal
  final double totalHarga;
  final String? catatan;
  final String? diterimaTanggal;
  final double ongkir;
  final int createdAt;
  /// H11 (P2-11): Versi optimistic locking untuk mencegah penulisan usang bersamaan.
  final int versi;

  const PurchaseOrderEntity({
    required this.id,
    required this.nomorPO,
    required this.supplierId,
    required this.tanggalPesan,
    this.estimasiTerima,
    this.status = 'Dipesan',
    this.totalHarga = 0.0,
    this.catatan,
    this.diterimaTanggal,
    this.ongkir = 0.0,
    int? createdAt,
    this.versi = 1,
  }) : createdAt = createdAt ?? 0;

  PurchaseOrderEntity copyWith({
    String? id,
    String? nomorPO,
    String? supplierId,
    String? tanggalPesan,
    Object? estimasiTerima = _sentinel,
    String? status,
    double? totalHarga,
    Object? catatan = _sentinel,
    Object? diterimaTanggal = _sentinel,
    double? ongkir,
    int? createdAt,
    int? versi,
  }) =>
      PurchaseOrderEntity(
        id: id ?? this.id,
        nomorPO: nomorPO ?? this.nomorPO,
        supplierId: supplierId ?? this.supplierId,
        tanggalPesan: tanggalPesan ?? this.tanggalPesan,
        estimasiTerima: identical(estimasiTerima, _sentinel) ? this.estimasiTerima : estimasiTerima as String?,
        status: status ?? this.status,
        totalHarga: totalHarga ?? this.totalHarga,
        catatan: identical(catatan, _sentinel) ? this.catatan : catatan as String?,
        diterimaTanggal: identical(diterimaTanggal, _sentinel) ? this.diterimaTanggal : diterimaTanggal as String?,
        ongkir: ongkir ?? this.ongkir,
        createdAt: createdAt ?? this.createdAt,
        versi: versi ?? this.versi,
      );

  Map<String, dynamic> toFirestoreMap(List<PurchaseOrderItemEntity> items) => {
        'id': id,
        'nomorPO': nomorPO,
        'supplierId': supplierId,
        'tanggalPesan': tanggalPesan,
        'estimasiTerima': estimasiTerima,
        'status': status,
        'totalHarga': totalHarga,
        'catatan': catatan,
        'diterimaTanggal': diterimaTanggal,
        'ongkir': ongkir,
        'createdAt': createdAt,
        'versi': versi,
        'items': items
            .map((it) => {
                  'id': it.id,
                  'kodeBarang': it.kodeBarang,
                  'namaBarang': it.namaBarang,
                  'qty': it.qty,
                  'hargaSatuan': it.hargaSatuan,
                  'subtotal': it.subtotal,
                })
            .toList(),
      };

  factory PurchaseOrderEntity.fromFirestore(String id, Map<String, dynamic> data) => PurchaseOrderEntity(
        id: id,
        nomorPO: data['nomorPO'] as String? ?? '',
        supplierId: data['supplierId'] as String? ?? '',
        tanggalPesan: data['tanggalPesan'] as String? ?? '',
        estimasiTerima: data['estimasiTerima'] as String?,
        status: data['status'] as String? ?? 'Dipesan',
        totalHarga: (data['totalHarga'] as num?)?.toDouble() ?? 0.0,
        catatan: data['catatan'] as String?,
        diterimaTanggal: data['diterimaTanggal'] as String?,
        ongkir: (data['ongkir'] as num?)?.toDouble() ?? 0.0,
        createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        versi: (data['versi'] as num?)?.toInt() ?? 1,
      );
}

class PurchaseOrderItemEntity {
  final String id;
  final String poId;
  final String kodeBarang;
  final String namaBarang;
  final int qty;
  final double hargaSatuan;
  final double subtotal;

  const PurchaseOrderItemEntity({
    required this.id,
    required this.poId,
    required this.kodeBarang,
    required this.namaBarang,
    required this.qty,
    this.hargaSatuan = 0.0,
    this.subtotal = 0.0,
  });

  PurchaseOrderItemEntity copyWith({
    String? id,
    String? poId,
    String? kodeBarang,
    String? namaBarang,
    int? qty,
    double? hargaSatuan,
    double? subtotal,
  }) =>
      PurchaseOrderItemEntity(
        id: id ?? this.id,
        poId: poId ?? this.poId,
        kodeBarang: kodeBarang ?? this.kodeBarang,
        namaBarang: namaBarang ?? this.namaBarang,
        qty: qty ?? this.qty,
        hargaSatuan: hargaSatuan ?? this.hargaSatuan,
        subtotal: subtotal ?? this.subtotal,
      );
}

class MasterLookupEntity {
  final int id;
  final String kategori;
  final String nama;

  MasterLookupEntity({
    this.id = 0,
    required this.kategori,
    required this.nama,
  });
}

class CompanyProfileEntity {
  final int id;
  final String namaPerusahaan;
  final String tagline;
  final String alamat;
  final String telepon;
  final String email;
  final String namaBank;
  final String atasNama;
  final String nomorRekening;
  final int thresholdPiutangHari;
  final double thresholdApprovalNominal;
  final double thresholdApprovalDiskonPersen;
  final int kapasitasProduksiPerHari;
  final String? logoPath;
  final int updatedAt;
  final double jamKerjaPerHari;
  final String jamKerjaKhusus;

  /// Mesin sablon (Odoo: work center), satu per baris: id|nama|warna per jalan|pcs per jam|aktif.
  final String daftarMesin;

  /// Kendaraan antar sendiri, satu per baris: nama|kapasitas kg|kapasitas m3 (kosong = bawaan).
  final String daftarKendaraan;

  /// Kemasan (Odoo: Package Type), satu per baris; lihat bacaKemasan.
  final String daftarKemasan;

  /// Aturan berat per ekspedisi, satu per baris: kata kunci|pembagi volume|toleransi pembulatan kg.
  final String aturanEkspedisi;

  /// Aturan otomatis mutasi bank, satu per baris: kata|MASUK atau KELUAR|kategori|keterangan (aturan_mutasi.dart).
  final String aturanMutasi;

  /// Provinsi tujuan yang ongkirnya gratis, satu per baris (kosong = Pulau Jawa). Lainnya: dibayar penerima saat tiba.
  final String provinsiGratis;

  /// Template chat WhatsApp yang diubah: JSON {id: teks}.
  final String templateChat;

  /// Riwayat mesin berhenti (OEE), satu per baris: mulaiMs|selesaiMs|idMesin|alasan.
  final String riwayatBerhenti;
  final double jamScreenBaru;
  final double jamScreenAda;

  /// Hari kerja kirim ekspedisi: produksi harus selesai sekian hari kerja sebelum deadline customer (audit S1).
  final int hariKirim;

  /// Efisiensi cetak nyata (%) terhadap kecepatan cetak (Odoo: workcenter time_efficiency). 100 = sesuai kecepatan.
  final int efisiensiPersen;
  final int pcsPerJamCup;
  final int pcsPerJamBowl;
  final String alasanTelat;
  final String alasanReject;
  /// Jam kerja produksi + istirahat, "09:00-17:00;12:00-13:00" (owner 2026-10-28).
  final String jamKerjaHarian;
  /// Kategori beban + kelompok akun, satu per baris "Nama=Kelompok"; kosong = bawaan.
  final String kategoriBeban;
  /// PPN (owner 2026-10-28: disiapkan, mati sampai perusahaan PKP).
  final bool pkp;
  /// Tarif efektif; barang umum 12% × DPP nilai lain 11/12 = 11%.
  final double tarifPpn;
  final bool ppnTermasuk;
  /// Beban rutin bulanan (Odoo: recurring entries), satu per baris "Nama|Kategori|Nominal|Tanggal".
  final String bebanRutin;
  /// Anggaran beban per bulan (Odoo: budget), satu per baris "kodeAkun=nominal".
  final String anggaranBeban;
  /// Kode HP yang memposting jurnal otomatis (satu HP pembukuan, seperti satu server Odoo).
  final String perangkatJurnal;

  const CompanyProfileEntity({
    this.id = 1,
    this.namaPerusahaan = 'INDOPACK LESTARI',
    this.tagline = 'Distributor Kemasan Minuman, Sablon Cup & Packaging Custom',
    this.alamat = 'Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5, Sukamantri, Pasarkemis, Tangerang 15560',
    this.telepon = '+62 812-8888-0000',
    this.email = 'order@indopacklestari.com',
    this.namaBank = '',
    this.atasNama = '',
    this.nomorRekening = '',
    this.thresholdPiutangHari = 7,
    this.thresholdApprovalNominal = 1000000.0,
    this.thresholdApprovalDiskonPersen = 15.0,
    this.kapasitasProduksiPerHari = 5,
    this.logoPath,
    this.updatedAt = 0,
    this.jamKerjaPerHari = 7.0,
    this.jamKerjaKhusus = '',
    this.daftarMesin = '',
    this.daftarKendaraan = '',
    this.daftarKemasan = '',
    this.aturanEkspedisi = '',
    this.aturanMutasi = '',
    this.provinsiGratis = '',
    this.templateChat = '',
    this.riwayatBerhenti = '',
    this.jamScreenBaru = 2.0,
    this.jamScreenAda = 1.0,
    this.hariKirim = 1,
    this.efisiensiPersen = 100,
    this.pcsPerJamCup = 1000,
    this.pcsPerJamBowl = 500,
    this.alasanTelat = '',
    this.alasanReject = '',
    this.jamKerjaHarian = '09:00-17:00;12:00-13:00',
    this.kategoriBeban = '',
    this.pkp = false,
    this.tarifPpn = 11.0,
    this.ppnTermasuk = false,
    this.bebanRutin = '',
    this.anggaranBeban = '',
    this.perangkatJurnal = '',
  });

  double get thresholdApprovalPengeluaran => thresholdApprovalNominal;

  CompanyProfileEntity copyWith({
    int? id,
    String? namaPerusahaan,
    String? tagline,
    String? alamat,
    String? telepon,
    String? email,
    String? namaBank,
    String? atasNama,
    String? nomorRekening,
    int? thresholdPiutangHari,
    double? thresholdApprovalNominal,
    double? thresholdApprovalDiskonPersen,
    int? kapasitasProduksiPerHari,
    Object? logoPath = _sentinel,
    int? updatedAt,
    double? jamKerjaPerHari,
    String? jamKerjaKhusus,
    String? daftarMesin,
    String? daftarKendaraan,
    String? daftarKemasan,
    String? aturanEkspedisi,
    String? aturanMutasi,
    String? provinsiGratis,
    String? templateChat,
    String? riwayatBerhenti,
    double? jamScreenBaru,
    double? jamScreenAda,
    int? hariKirim,
    int? efisiensiPersen,
    int? pcsPerJamCup,
    int? pcsPerJamBowl,
    String? alasanTelat,
    String? alasanReject,
    String? jamKerjaHarian,
    String? kategoriBeban,
    bool? pkp,
    double? tarifPpn,
    bool? ppnTermasuk,
    String? bebanRutin,
    String? anggaranBeban,
    String? perangkatJurnal,
  }) =>
      CompanyProfileEntity(
        id: id ?? this.id,
        namaPerusahaan: namaPerusahaan ?? this.namaPerusahaan,
        tagline: tagline ?? this.tagline,
        alamat: alamat ?? this.alamat,
        telepon: telepon ?? this.telepon,
        email: email ?? this.email,
        namaBank: namaBank ?? this.namaBank,
        atasNama: atasNama ?? this.atasNama,
        nomorRekening: nomorRekening ?? this.nomorRekening,
        thresholdPiutangHari: thresholdPiutangHari ?? this.thresholdPiutangHari,
        thresholdApprovalNominal: thresholdApprovalNominal ?? this.thresholdApprovalNominal,
        thresholdApprovalDiskonPersen: thresholdApprovalDiskonPersen ?? this.thresholdApprovalDiskonPersen,
        kapasitasProduksiPerHari: kapasitasProduksiPerHari ?? this.kapasitasProduksiPerHari,
        logoPath: identical(logoPath, _sentinel) ? this.logoPath : logoPath as String?,
        updatedAt: updatedAt ?? this.updatedAt,
        jamKerjaPerHari: jamKerjaPerHari ?? this.jamKerjaPerHari,
        jamKerjaKhusus: jamKerjaKhusus ?? this.jamKerjaKhusus,
        daftarMesin: daftarMesin ?? this.daftarMesin,
        daftarKendaraan: daftarKendaraan ?? this.daftarKendaraan,
        daftarKemasan: daftarKemasan ?? this.daftarKemasan,
        aturanEkspedisi: aturanEkspedisi ?? this.aturanEkspedisi,
        aturanMutasi: aturanMutasi ?? this.aturanMutasi,
        provinsiGratis: provinsiGratis ?? this.provinsiGratis,
        templateChat: templateChat ?? this.templateChat,
        riwayatBerhenti: riwayatBerhenti ?? this.riwayatBerhenti,
        jamScreenBaru: jamScreenBaru ?? this.jamScreenBaru,
        jamScreenAda: jamScreenAda ?? this.jamScreenAda,
        hariKirim: hariKirim ?? this.hariKirim,
        efisiensiPersen: efisiensiPersen ?? this.efisiensiPersen,
        pcsPerJamCup: pcsPerJamCup ?? this.pcsPerJamCup,
        pcsPerJamBowl: pcsPerJamBowl ?? this.pcsPerJamBowl,
        alasanTelat: alasanTelat ?? this.alasanTelat,
        alasanReject: alasanReject ?? this.alasanReject,
        jamKerjaHarian: jamKerjaHarian ?? this.jamKerjaHarian,
        kategoriBeban: kategoriBeban ?? this.kategoriBeban,
        pkp: pkp ?? this.pkp,
        tarifPpn: tarifPpn ?? this.tarifPpn,
        ppnTermasuk: ppnTermasuk ?? this.ppnTermasuk,
        bebanRutin: bebanRutin ?? this.bebanRutin,
        anggaranBeban: anggaranBeban ?? this.anggaranBeban,
        perangkatJurnal: perangkatJurnal ?? this.perangkatJurnal,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'namaPerusahaan': namaPerusahaan,
        'tagline': tagline,
        'alamat': alamat,
        'telepon': telepon,
        'email': email,
        'namaBank': namaBank,
        'atasNama': atasNama,
        'nomorRekening': nomorRekening,
        'thresholdPiutangHari': thresholdPiutangHari,
        'thresholdApprovalNominal': thresholdApprovalNominal,
        'thresholdApprovalDiskonPersen': thresholdApprovalDiskonPersen,
        'kapasitasProduksiPerHari': kapasitasProduksiPerHari,
        'logoPath': logoPath,
        'jamKerjaPerHari': jamKerjaPerHari,
        'jamKerjaKhusus': jamKerjaKhusus,
        'daftarMesin': daftarMesin,
        'daftarKendaraan': daftarKendaraan,
        'daftarKemasan': daftarKemasan,
        'aturanEkspedisi': aturanEkspedisi,
        'aturanMutasi': aturanMutasi,
        'provinsiGratis': provinsiGratis,
        'templateChat': templateChat,
        'riwayatBerhenti': riwayatBerhenti,
        'jamScreenBaru': jamScreenBaru,
        'jamScreenAda': jamScreenAda,
        'hariKirim': hariKirim,
        'efisiensiPersen': efisiensiPersen,
        'pcsPerJamCup': pcsPerJamCup,
        'pcsPerJamBowl': pcsPerJamBowl,
        'alasanTelat': alasanTelat,
        'alasanReject': alasanReject,
        'jamKerjaHarian': jamKerjaHarian,
        'kategoriBeban': kategoriBeban,
        'pkp': pkp,
        'tarifPpn': tarifPpn,
        'ppnTermasuk': ppnTermasuk,
        'bebanRutin': bebanRutin,
        'anggaranBeban': anggaranBeban,
        'perangkatJurnal': perangkatJurnal,
        'updatedAt': updatedAt,
      };

  factory CompanyProfileEntity.fromFirestore(Map<String, dynamic> data) => CompanyProfileEntity(
        id: 1,
        namaPerusahaan: data['namaPerusahaan'] as String? ?? 'INDOPACK LESTARI',
        tagline: data['tagline'] as String? ?? 'Distributor Kemasan Minuman, Sablon Cup & Packaging Custom',
        alamat: data['alamat'] as String? ?? '',
        telepon: data['telepon'] as String? ?? '',
        email: data['email'] as String? ?? '',
        namaBank: data['namaBank'] as String? ?? '',
        atasNama: data['atasNama'] as String? ?? '',
        nomorRekening: data['nomorRekening'] as String? ?? '',
        thresholdPiutangHari: (data['thresholdPiutangHari'] as num?)?.toInt() ?? 7,
        thresholdApprovalNominal: (data['thresholdApprovalNominal'] as num?)?.toDouble() ?? 1000000.0,
        thresholdApprovalDiskonPersen: (data['thresholdApprovalDiskonPersen'] as num?)?.toDouble() ?? 15.0,
        kapasitasProduksiPerHari: (data['kapasitasProduksiPerHari'] as num?)?.toInt() ?? 5,
        logoPath: data['logoPath'] as String?,
        updatedAt: (data['updatedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        jamKerjaPerHari: (data['jamKerjaPerHari'] as num?)?.toDouble() ?? 7.0,
        jamKerjaKhusus: data['jamKerjaKhusus'] as String? ?? '',
        daftarMesin: data['daftarMesin'] as String? ?? '',
        daftarKendaraan: data['daftarKendaraan'] as String? ?? '',
        daftarKemasan: data['daftarKemasan'] as String? ?? '',
        aturanEkspedisi: data['aturanEkspedisi'] as String? ?? '',
        aturanMutasi: data['aturanMutasi'] as String? ?? '',
        provinsiGratis: data['provinsiGratis'] as String? ?? '',
        templateChat: data['templateChat'] as String? ?? '',
        riwayatBerhenti: data['riwayatBerhenti'] as String? ?? '',
        jamScreenBaru: (data['jamScreenBaru'] as num?)?.toDouble() ?? 2.0,
        jamScreenAda: (data['jamScreenAda'] as num?)?.toDouble() ?? 1.0,
        hariKirim: (data['hariKirim'] as num?)?.toInt() ?? 1,
        efisiensiPersen: (data['efisiensiPersen'] as num?)?.toInt() ?? 100,
        pcsPerJamCup: (data['pcsPerJamCup'] as num?)?.toInt() ?? 1000,
        pcsPerJamBowl: (data['pcsPerJamBowl'] as num?)?.toInt() ?? 500,
        alasanTelat: data['alasanTelat'] as String? ?? '',
        alasanReject: data['alasanReject'] as String? ?? '',
        jamKerjaHarian: data['jamKerjaHarian'] as String? ?? '09:00-17:00;12:00-13:00',
        kategoriBeban: data['kategoriBeban'] as String? ?? '',
        pkp: data['pkp'] as bool? ?? false,
        tarifPpn: (data['tarifPpn'] as num?)?.toDouble() ?? 11.0,
        ppnTermasuk: data['ppnTermasuk'] as bool? ?? false,
        bebanRutin: data['bebanRutin'] as String? ?? '',
        anggaranBeban: data['anggaranBeban'] as String? ?? '',
        perangkatJurnal: data['perangkatJurnal'] as String? ?? '',
      );
}

class ActivityLogEntity {
  final String id;
  final int timestamp;
  final String tanggal;
  final String tipe;
  final String judul;
  final String deskripsi;
  final String? referensiId;

  /// Akun yang melakukan (email login).
  final String? pelaku;

  /// Perubahan field, satu per baris: "Harga beli: 1.000 → 1.200".
  final String? perubahan;

  ActivityLogEntity({
    required this.id,
    int? timestamp,
    required this.tanggal,
    required this.tipe,
    required this.judul,
    required this.deskripsi,
    this.referensiId,
    this.pelaku,
    this.perubahan,
  }) : timestamp = timestamp ?? DateTime.now().millisecondsSinceEpoch;

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'timestamp': timestamp,
        'tanggal': tanggal,
        'tipe': tipe,
        'judul': judul,
        'deskripsi': deskripsi,
        'referensiId': referensiId,
        'pelaku': pelaku,
        'perubahan': perubahan,
      };

  factory ActivityLogEntity.fromFirestore(String id, Map<String, dynamic> d) => ActivityLogEntity(
        id: id,
        timestamp: (d['timestamp'] as num?)?.toInt(),
        tanggal: d['tanggal'] as String? ?? '',
        tipe: d['tipe'] as String? ?? '',
        judul: d['judul'] as String? ?? '',
        deskripsi: d['deskripsi'] as String? ?? '',
        referensiId: d['referensiId'] as String?,
        pelaku: d['pelaku'] as String?,
        perubahan: d['perubahan'] as String?,
      );
}

class ReturBarangEntity {
  final String id;
  final String kodeBarang;
  final int qty;
  final String tanggal;
  final String alasan;
  final String? invoiceIdAsal;
  final String status; // Diproses, Selesai
  final bool bisaDijual;
  final int createdAt;

  const ReturBarangEntity({
    required this.id,
    required this.kodeBarang,
    required this.qty,
    required this.tanggal,
    required this.alasan,
    this.invoiceIdAsal,
    this.status = 'Diproses',
    this.bisaDijual = false,
    int? createdAt,
  }) : createdAt = createdAt ?? 0;

  ReturBarangEntity copyWith({
    String? id,
    String? kodeBarang,
    int? qty,
    String? tanggal,
    String? alasan,
    Object? invoiceIdAsal = _sentinel,
    String? status,
    bool? bisaDijual,
    int? createdAt,
  }) =>
      ReturBarangEntity(
        id: id ?? this.id,
        kodeBarang: kodeBarang ?? this.kodeBarang,
        qty: qty ?? this.qty,
        tanggal: tanggal ?? this.tanggal,
        alasan: alasan ?? this.alasan,
        invoiceIdAsal: identical(invoiceIdAsal, _sentinel) ? this.invoiceIdAsal : invoiceIdAsal as String?,
        status: status ?? this.status,
        bisaDijual: bisaDijual ?? this.bisaDijual,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'id': id,
        'kodeBarang': kodeBarang,
        'qty': qty,
        'tanggal': tanggal,
        'alasan': alasan,
        'invoiceIdAsal': invoiceIdAsal,
        'status': status,
        'bisaDijual': bisaDijual,
        'createdAt': createdAt,
      };

  factory ReturBarangEntity.fromFirestore(String id, Map<String, dynamic> data) => ReturBarangEntity(
        id: id,
        kodeBarang: data['kodeBarang'] as String? ?? '',
        qty: (data['qty'] as num?)?.toInt() ?? 0,
        tanggal: data['tanggal'] as String? ?? '',
        alasan: data['alasan'] as String? ?? '',
        invoiceIdAsal: data['invoiceIdAsal'] as String?,
        status: data['status'] as String? ?? 'Diproses',
        bisaDijual: data['bisaDijual'] as bool? ?? true,
        createdAt: (data['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      );
}

class BankMutationEntity {
  final String id;
  final String tanggal;
  final double nominal;
  final String keterangan;
  final bool isMatched;
  final String? matchedTransactionId;
  /// Nama rekening asal mutasi (mis. "BCA Utama"); null = data lama.
  final String? rekening;
  final double? saldo;

  const BankMutationEntity({
    required this.id,
    required this.tanggal,
    required this.nominal,
    required this.keterangan,
    this.isMatched = false,
    this.matchedTransactionId,
    this.rekening,
    this.saldo,
  });

  BankMutationEntity copyWith({
    String? id,
    String? tanggal,
    double? nominal,
    String? keterangan,
    bool? isMatched,
    Object? matchedTransactionId = _sentinel,
    Object? rekening = _sentinel,
    Object? saldo = _sentinel,
  }) =>
      BankMutationEntity(
        id: id ?? this.id,
        tanggal: tanggal ?? this.tanggal,
        nominal: nominal ?? this.nominal,
        keterangan: keterangan ?? this.keterangan,
        isMatched: isMatched ?? this.isMatched,
        matchedTransactionId:
            identical(matchedTransactionId, _sentinel) ? this.matchedTransactionId : matchedTransactionId as String?,
        rekening: identical(rekening, _sentinel) ? this.rekening : rekening as String?,
        saldo: identical(saldo, _sentinel) ? this.saldo : saldo as double?,
      );
}

class JurnalEntity {
  final String id;
  final String kunci;
  final int versi;
  final String tanggal;
  final String referensi;
  final String keterangan;
  final String? dibalikDari;
  final String sidikJari;
  final int createdAt;

  JurnalEntity({
    required this.id,
    required this.kunci,
    required this.versi,
    required this.tanggal,
    required this.referensi,
    required this.keterangan,
    this.dibalikDari,
    required this.sidikJari,
    int? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  Map<String, dynamic> toFirestoreMap(List<JurnalBarisEntity> baris) => {
        'kunci': kunci,
        'versi': versi,
        'tanggal': tanggal,
        'referensi': referensi,
        'keterangan': keterangan,
        'dibalikDari': dibalikDari,
        'sidikJari': sidikJari,
        'createdAt': createdAt,
        'baris': baris
            .map((b) => {
                  'akun': b.akun,
                  'debit': b.debit,
                  'kredit': b.kredit,
                  'pesanan': b.pesanan,
                })
            .toList(),
      };
}

class JurnalBarisEntity {
  final String id;
  final String jurnalId;
  final String akun;
  final double debit;
  final double kredit;
  final String? pesanan;

  JurnalBarisEntity({
    required this.id,
    required this.jurnalId,
    required this.akun,
    required this.debit,
    required this.kredit,
    this.pesanan,
  });
}

class ProspekEntity {
  final String id;
  final String nama;
  final String? wa;
  final String? lokasi;
  final String? produkMinat;
  final String sumber;
  final String tahap;
  final String? catatan;
  final String? followUp;
  final String? customerId;
  final int createdAt;
  final int updatedAt;

  const ProspekEntity({
    required this.id,
    required this.nama,
    this.wa,
    this.lokasi,
    this.produkMinat,
    this.sumber = 'WA',
    this.tahap = 'Baru',
    this.catatan,
    this.followUp,
    this.customerId,
    int? createdAt,
    int? updatedAt,
  })  : createdAt = createdAt ?? 0,
        updatedAt = updatedAt ?? 0;

  ProspekEntity copyWith({
    String? id,
    String? nama,
    Object? wa = _sentinel,
    Object? lokasi = _sentinel,
    Object? produkMinat = _sentinel,
    String? sumber,
    String? tahap,
    Object? catatan = _sentinel,
    Object? followUp = _sentinel,
    Object? customerId = _sentinel,
    int? createdAt,
    int? updatedAt,
  }) =>
      ProspekEntity(
        id: id ?? this.id,
        nama: nama ?? this.nama,
        wa: identical(wa, _sentinel) ? this.wa : wa as String?,
        lokasi: identical(lokasi, _sentinel) ? this.lokasi : lokasi as String?,
        produkMinat: identical(produkMinat, _sentinel) ? this.produkMinat : produkMinat as String?,
        sumber: sumber ?? this.sumber,
        tahap: tahap ?? this.tahap,
        catatan: identical(catatan, _sentinel) ? this.catatan : catatan as String?,
        followUp: identical(followUp, _sentinel) ? this.followUp : followUp as String?,
        customerId: identical(customerId, _sentinel) ? this.customerId : customerId as String?,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'nama': nama,
        'wa': wa,
        'lokasi': lokasi,
        'sumber': sumber,
        'tahap': tahap,
        'catatan': catatan,
        'followUp': followUp,
        'customerId': customerId,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory ProspekEntity.fromFirestore(String id, Map<String, dynamic> d) => ProspekEntity(
        id: id,
        nama: d['nama'] as String? ?? '',
        wa: d['wa'] as String?,
        lokasi: d['lokasi'] as String?,
        sumber: d['sumber'] as String? ?? 'WA',
        tahap: d['tahap'] as String? ?? 'Baru',
        catatan: d['catatan'] as String?,
        followUp: d['followUp'] as String?,
        customerId: d['customerId'] as String?,
        createdAt: (d['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        updatedAt: (d['updatedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      );
}

class HppCustomerEntity {
  final String id; // "<customerId>|<kodeBarang>"
  final String customerId;
  final String kodeBarang;
  final String? kodeTutup;
  final double modalSablon;
  final double feeMarketing;
  final double ongkirKirim;
  final double diskon;
  final double hargaJual;
  final double targetMargin;
  final String? catatan;
  final int updatedAt;

  const HppCustomerEntity({
    this.id = '',
    required this.customerId,
    required this.kodeBarang,
    this.kodeTutup,
    this.modalSablon = 0.0,
    this.feeMarketing = 0.0,
    this.ongkirKirim = 0.0,
    this.diskon = 0.0,
    this.hargaJual = 0.0,
    this.targetMargin = 0.0,
    this.catatan,
    int? updatedAt,
  }) : updatedAt = updatedAt ?? 0;

  HppCustomerEntity copyWith({
    String? id,
    String? customerId,
    String? kodeBarang,
    Object? kodeTutup = _sentinel,
    double? modalSablon,
    double? feeMarketing,
    double? ongkirKirim,
    double? diskon,
    double? hargaJual,
    double? targetMargin,
    Object? catatan = _sentinel,
    int? updatedAt,
  }) =>
      HppCustomerEntity(
        id: id ?? this.id,
        customerId: customerId ?? this.customerId,
        kodeBarang: kodeBarang ?? this.kodeBarang,
        kodeTutup: identical(kodeTutup, _sentinel) ? this.kodeTutup : kodeTutup as String?,
        modalSablon: modalSablon ?? this.modalSablon,
        feeMarketing: feeMarketing ?? this.feeMarketing,
        ongkirKirim: ongkirKirim ?? this.ongkirKirim,
        diskon: diskon ?? this.diskon,
        hargaJual: hargaJual ?? this.hargaJual,
        targetMargin: targetMargin ?? this.targetMargin,
        catatan: identical(catatan, _sentinel) ? this.catatan : catatan as String?,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'customerId': customerId,
        'kodeBarang': kodeBarang,
        'kodeTutup': kodeTutup,
        'modalSablon': modalSablon,
        'feeMarketing': feeMarketing,
        'ongkirKirim': ongkirKirim,
        'diskon': diskon,
        'hargaJual': hargaJual,
        'targetMargin': targetMargin,
        'catatan': catatan,
        'updatedAt': updatedAt,
      };

  static HppCustomerEntity? fromFirestore(String id, Map<String, dynamic> d) {
    final cid = d['customerId'] as String?;
    final kb = d['kodeBarang'] as String?;
    if (cid == null || kb == null) return null;
    double numVal(String k) => (d[k] as num?)?.toDouble() ?? 0.0;
    return HppCustomerEntity(
      id: id,
      customerId: cid,
      kodeBarang: kb,
      kodeTutup: d['kodeTutup'] as String?,
      modalSablon: numVal('modalSablon'),
      feeMarketing: numVal('feeMarketing'),
      ongkirKirim: numVal('ongkirKirim'),
      diskon: numVal('diskon'),
      hargaJual: numVal('hargaJual'),
      targetMargin: numVal('targetMargin'),
      catatan: d['catatan'] as String?,
      updatedAt: (d['updatedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}

const Object _sentinel = Object();

/// Karyawan untuk payroll (Odoo: Employees). [skema]: BULANAN (gaji tetap), HARIAN (upah × hari hadir),
/// BORONGAN (tarif × pcs cetak dari tugas produksi). [siklus]: BULANAN atau MINGGUAN.
class KaryawanEntity {
  final String id;
  final String nama;
  final String peran;
  final String skema;
  final String siklus;
  final double gajiPokok;
  final double upahHarian;
  final double tarifPcs;
  final double tunjangan;
  final double tarifLembur;
  /// Nama operator di tugas produksi (untuk borongan); kosong = [nama].
  final String? namaOperator;
  final String? wa;
  final String? rekening;
  final bool aktif;
  final int createdAt;

  /// Email login (menu Staf): operator yang login otomatis tercatat sebagai karyawan ini di tugas produksi.
  final String? email;

  const KaryawanEntity({
    required this.id,
    required this.nama,
    this.peran = 'Operator',
    this.skema = 'BULANAN',
    this.siklus = 'BULANAN',
    this.gajiPokok = 0.0,
    this.upahHarian = 0.0,
    this.tarifPcs = 0.0,
    this.tunjangan = 0.0,
    this.tarifLembur = 0.0,
    this.namaOperator,
    this.wa,
    this.rekening,
    this.aktif = true,
    this.createdAt = 0,
    this.email,
  });

  /// Nama yang dipakai di tugas produksi (dasar borongan).
  String get namaTugas => (namaOperator ?? '').trim().isEmpty ? nama : namaOperator!.trim();

  Map<String, dynamic> toFirestoreMap() => {
        'nama': nama,
        'peran': peran,
        'skema': skema,
        'siklus': siklus,
        'gajiPokok': gajiPokok,
        'upahHarian': upahHarian,
        'tarifPcs': tarifPcs,
        'tunjangan': tunjangan,
        'tarifLembur': tarifLembur,
        'namaOperator': namaOperator,
        'wa': wa,
        'rekening': rekening,
        'aktif': aktif,
        'createdAt': createdAt,
        'email': email,
      };

  factory KaryawanEntity.fromFirestore(String id, Map<String, dynamic> d) {
    double n(String k) => (d[k] as num?)?.toDouble() ?? 0.0;
    return KaryawanEntity(
      id: id,
      nama: d['nama'] as String? ?? '',
      peran: d['peran'] as String? ?? 'Operator',
      skema: d['skema'] as String? ?? 'BULANAN',
      siklus: d['siklus'] as String? ?? 'BULANAN',
      gajiPokok: n('gajiPokok'),
      upahHarian: n('upahHarian'),
      tarifPcs: n('tarifPcs'),
      tunjangan: n('tunjangan'),
      tarifLembur: n('tarifLembur'),
      namaOperator: d['namaOperator'] as String?,
      wa: d['wa'] as String?,
      rekening: d['rekening'] as String?,
      aktif: d['aktif'] as bool? ?? true,
      createdAt: (d['createdAt'] as num?)?.toInt() ?? 0,
      email: d['email'] as String?,
    );
  }
}

/// Penawaran harga dari supplier (Odoo: vendor pricelist): harga per barang, minimal qty, masa berlaku.
/// [supplier] = nama supplier (sama dengan perbandingan harga & PO).
class PenawaranSupplierEntity {
  final String id;
  final String supplierId;
  final String supplier;
  final String kodeBarang;
  final double harga;
  final double diskonPersen;
  final int minQty;
  /// yyyy-MM-dd, masih berlaku sampai tanggal ini.
  final String berlakuSampai;
  final String? catatan;
  final String tanggal;

  /// Janji supplier: barang sampai berapa hari sejak PO (0 = belum diisi).
  final int leadTimeHari;

  const PenawaranSupplierEntity({
    required this.id,
    this.supplierId = '',
    required this.supplier,
    required this.kodeBarang,
    required this.harga,
    this.diskonPersen = 0.0,
    this.minQty = 0,
    required this.berlakuSampai,
    this.catatan,
    required this.tanggal,
    this.leadTimeHari = 0,
  });

  double get hargaSetelahDiskon => harga * (1 - diskonPersen / 100);

  PenawaranSupplierEntity copyWith({
    String? id,
    String? supplierId,
    String? supplier,
    String? kodeBarang,
    double? harga,
    double? diskonPersen,
    int? minQty,
    String? berlakuSampai,
    String? catatan,
    String? tanggal,
    int? leadTimeHari,
  }) =>
      PenawaranSupplierEntity(
        id: id ?? this.id,
        supplierId: supplierId ?? this.supplierId,
        supplier: supplier ?? this.supplier,
        kodeBarang: kodeBarang ?? this.kodeBarang,
        harga: harga ?? this.harga,
        diskonPersen: diskonPersen ?? this.diskonPersen,
        minQty: minQty ?? this.minQty,
        berlakuSampai: berlakuSampai ?? this.berlakuSampai,
        catatan: catatan ?? this.catatan,
        tanggal: tanggal ?? this.tanggal,
        leadTimeHari: leadTimeHari ?? this.leadTimeHari,
      );

  Map<String, dynamic> toFirestoreMap() => {
        if (supplierId.isNotEmpty) 'supplierId': supplierId,
        'supplier': supplier,
        'kodeBarang': kodeBarang,
        'harga': harga,
        'diskonPersen': diskonPersen,
        'minQty': minQty,
        'berlakuSampai': berlakuSampai,
        'catatan': catatan,
        'tanggal': tanggal,
        'leadTimeHari': leadTimeHari,
      };

  factory PenawaranSupplierEntity.fromFirestore(String id, Map<String, dynamic> d) => PenawaranSupplierEntity(
        id: id,
        supplierId: d['supplierId'] as String? ?? '',
        supplier: d['supplier'] as String? ?? '',
        kodeBarang: d['kodeBarang'] as String? ?? '',
        harga: (d['harga'] as num?)?.toDouble() ?? 0.0,
        diskonPersen: (d['diskonPersen'] as num?)?.toDouble() ?? 0.0,
        minQty: (d['minQty'] as num?)?.toInt() ?? 0,
        berlakuSampai: d['berlakuSampai'] as String? ?? '',
        catatan: d['catatan'] as String?,
        tanggal: d['tanggal'] as String? ?? '',
        leadTimeHari: (d['leadTimeHari'] as num?)?.toInt() ?? 0,
      );
}
