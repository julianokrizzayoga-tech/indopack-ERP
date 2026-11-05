// Penutupan sesi stok opname: mutasi selama sesi tidak hilang, dan selisih besar menunggu ACC Owner.
// Odoo: conflict saat inventory adjustment dan hak Inventory Manager.
import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'helpers.dart' show Formatters;
import 'indopack_repository.dart';

const statusOpnameMenunggu = 'Menunggu', statusOpnameDisetujui = 'Disetujui', statusOpnameDitolak = 'Ditolak';

/// Selisih senilai ini ke atas harus disetujui Owner bila sesi ditutup Admin.
const batasAccOpnameAdmin = 100000.0;

const alasanOpname = ['Rusak', 'Hilang', 'Salah hitung sebelumnya', 'Barang belum dicatat', 'Lainnya'];

/// Stok fisik sekarang: hitungan ditambah mutasi sesudah dihitung. Contoh: hitung 1.000 saat sistem 1.000,
/// lalu terkirim 200 (sistem 800), hasilnya 800, bukan 1.000.
int fisikAkhir(int hitungan, int sistemSaatHitung, int sistemSekarang) {
  final f = hitungan + (sistemSekarang - sistemSaatHitung);
  return f < 0 ? 0 : f;
}

class BarisOpname {
  const BarisOpname({required this.produk, required this.hitungan, required this.sistemSaatHitung});
  final ProductEntity produk;
  final int hitungan, sistemSaatHitung;

  int get fisik => fisikAkhir(hitungan, sistemSaatHitung, produk.stockQty);
  int get selisih => fisik - produk.stockQty;
  double get nilai => selisih.abs() * produk.hargaBeli;

  /// Ada barang keluar/masuk sesudah dihitung.
  bool get adaMutasiSesudahHitung => produk.stockQty != sistemSaatHitung;
}

class PermintaanOpname {
  const PermintaanOpname({
    required this.id,
    required this.kodeBarang,
    required this.hitungan,
    required this.sistemSaatHitung,
    required this.alasan,
    required this.nilai,
    required this.oleh,
    required this.tanggal,
    this.status = statusOpnameMenunggu,
    this.diputuskanOleh,
    this.createdAt = 0,
  });

  final String id, kodeBarang, alasan, oleh, status;

  /// yyyy-MM-dd.
  final String tanggal;
  final int hitungan, sistemSaatHitung, createdAt;
  final double nilai;
  final String? diputuskanOleh;

  PermintaanOpname diputuskan(String statusBaru, String oleh2) => PermintaanOpname(
        id: id,
        kodeBarang: kodeBarang,
        hitungan: hitungan,
        sistemSaatHitung: sistemSaatHitung,
        alasan: alasan,
        nilai: nilai,
        oleh: oleh,
        tanggal: tanggal,
        status: statusBaru,
        diputuskanOleh: oleh2,
        createdAt: createdAt,
      );

  Map<String, dynamic> toFirestoreMap() => {
        'kodeBarang': kodeBarang,
        'hitungan': hitungan,
        'sistemSaatHitung': sistemSaatHitung,
        'alasan': alasan,
        'nilai': nilai,
        'oleh': oleh,
        'tanggal': tanggal,
        'status': status,
        'diputuskanOleh': diputuskanOleh,
        'createdAt': createdAt,
      };

  Map<String, Object?> toJson() => {'id': id, ...toFirestoreMap()};

  factory PermintaanOpname.fromFirestore(String id, Map<String, dynamic> d) => PermintaanOpname(
        id: id,
        kodeBarang: d['kodeBarang'] as String? ?? '',
        hitungan: (d['hitungan'] as num?)?.toInt() ?? 0,
        sistemSaatHitung: (d['sistemSaatHitung'] as num?)?.toInt() ?? 0,
        alasan: d['alasan'] as String? ?? '',
        nilai: (d['nilai'] as num?)?.toDouble() ?? 0.0,
        oleh: d['oleh'] as String? ?? '',
        tanggal: d['tanggal'] as String? ?? '',
        status: d['status'] as String? ?? statusOpnameMenunggu,
        diputuskanOleh: d['diputuskanOleh'] as String?,
        createdAt: (d['createdAt'] as num?)?.toInt() ?? 0,
      );
}

PermintaanOpname permintaanOpnameFromJson(Map<String, dynamic> m) => PermintaanOpname.fromFirestore(m['id'] as String, m);

extension OpnameRepo on IndopackRepository {
  /// Baris sesi. Barang tanpa catatan stok saat dihitung (sesi lama) dianggap tidak ada mutasi sesudahnya.
  List<BarisOpname> barisOpname(Map<String, int> hitungan, Map<String, int> sistemSaatHitung) => [
        for (final e in hitungan.entries)
          if (db.store.products[e.key] case final p?)
            BarisOpname(produk: p, hitungan: e.value, sistemSaatHitung: sistemSaatHitung[e.key] ?? p.stockQty),
      ];

  /// Tutup sesi. Selisih senilai [batasAcc] ke atas (null = tanpa batas, untuk Owner) jadi permintaan ACC;
  /// sisanya langsung disesuaikan. Operator memakai batas 0: semua selisih menunggu ACC.
  Future<({int disesuaikan, int menunggu})> tutupSesiOpname(
    List<BarisOpname> baris, {
    required String alasan,
    required String oleh,
    required double? batasAcc,
    String? hariIni,
  }) async {
    if (baris.any((b) => b.selisih != 0) && alasan.trim().isEmpty) throw ArgumentError('Pilih alasan selisih.');
    final tgl = normalTanggal(hariIni ?? Formatters.getCurrentDateStr());
    final now = DateTime.now().millisecondsSinceEpoch;
    final langsung = <String, int>{};
    var menunggu = 0;
    for (final b in baris) {
      if (b.selisih != 0 && batasAcc != null && b.nilai >= batasAcc) {
        final id = 'OPN-${b.produk.kodeBarang}-$now';
        db.store.permintaanOpname[id] = PermintaanOpname(
          id: id,
          kodeBarang: b.produk.kodeBarang,
          hitungan: b.hitungan,
          sistemSaatHitung: b.sistemSaatHitung,
          alasan: alasan.trim(),
          nilai: b.nilai,
          oleh: oleh,
          tanggal: tgl,
          createdAt: now,
        );
        menunggu++;
      } else {
        langsung[b.produk.kodeBarang] = b.fisik;
      }
    }
    final n = await terapkanSesiOpname(langsung, 'Stok opname: ${alasan.trim().isEmpty ? 'tanpa selisih' : alasan.trim()}');
    // Semua barang yang dihitung, termasuk yang cocok dan menunggu ACC, keluar dari jadwal opname berkala.
    for (final b in baris) {
      final p = db.store.products[b.produk.kodeBarang];
      if (p != null) db.store.products[p.kodeBarang] = p.copyWith(opnameTerakhir: tgl);
    }
    return (disesuaikan: n, menunggu: menunggu);
  }

  List<PermintaanOpname> get permintaanOpnameMenunggu =>
      db.store.permintaanOpname.values.where((p) => p.status == statusOpnameMenunggu).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  /// Disetujui: stok disesuaikan dengan memperhitungkan mutasi sampai saat persetujuan.
  Future<void> setujuiOpname(String id, {required String oleh}) async {
    final p = db.store.permintaanOpname[id];
    if (p == null || p.status != statusOpnameMenunggu) return;
    final sekarang = db.store.products[p.kodeBarang]?.stockQty;
    if (sekarang == null) throw StateError('Barang ${p.kodeBarang} sudah tidak ada.');
    await performStockOpname(p.kodeBarang, fisikAkhir(p.hitungan, p.sistemSaatHitung, sekarang), 'Stok opname: ${p.alasan} (ACC Owner)');
    db.store.permintaanOpname[id] = p.diputuskan(statusOpnameDisetujui, oleh);
  }

  /// Ditolak: stok tidak berubah. Barangnya perlu dihitung ulang.
  Future<void> tolakOpname(String id, {required String oleh}) async {
    final p = db.store.permintaanOpname[id];
    if (p == null || p.status != statusOpnameMenunggu) return;
    db.store.permintaanOpname[id] = p.diputuskan(statusOpnameDitolak, oleh);
  }
}
