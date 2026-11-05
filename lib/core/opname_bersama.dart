// Opsi hitung bersama: beberapa HP mengisi satu sesi opname di cloud. Bawaannya mati, sesi tersimpan di satu HP.
import 'package:cloud_firestore/cloud_firestore.dart';

class HitungBersama {
  const HitungBersama({required this.hitungan, required this.sistem, required this.oleh});
  final int hitungan, sistem;
  final String oleh;

  Map<String, Object?> toMap() => {'hitungan': hitungan, 'sistem': sistem, 'oleh': oleh};

  factory HitungBersama.fromMap(Map<dynamic, dynamic> m) => HitungBersama(
        hitungan: (m['hitungan'] as num).toInt(),
        sistem: (m['sistem'] as num).toInt(),
        oleh: m['oleh'] as String? ?? '',
      );
}

/// Isi dokumen sesi menjadi baris per kode barang. Baris rusak dilewati.
Map<String, HitungBersama> barisDariDokumen(Map<String, dynamic>? data) {
  final baris = data?['baris'];
  if (baris is! Map) return const {};
  return {
    for (final e in baris.entries)
      if (e.value is Map && (e.value as Map)['hitungan'] is num && (e.value as Map)['sistem'] is num)
        e.key.toString(): HitungBersama.fromMap(e.value as Map),
  };
}

/// Hitungan lokal yang belum ada di cloud, dikirim saat opsi dinyalakan. Hitungan orang lain tidak ditimpa.
Map<String, HitungBersama> barisUntukDiunggah(Map<String, int> hitung, Map<String, int> sistem, Map<String, HitungBersama> awan, String oleh) => {
      for (final e in hitung.entries)
        if (!awan.containsKey(e.key)) e.key: HitungBersama(hitungan: e.value, sistem: sistem[e.key] ?? e.value, oleh: oleh),
    };

/// Barang sudah dihitung orang lain dengan angka berbeda: pemakai perlu memastikan sebelum menimpa.
bool konflikHitung(HitungBersama? ada, int hitunganBaru, String oleh) => ada != null && ada.oleh != oleh && ada.hitungan != hitunganBaru;

class SesiOpnameBersama {
  static final _dok = FirebaseFirestore.instance.collection('opname_bersama').doc('aktif');

  static Stream<Map<String, HitungBersama>> dengar() => _dok.snapshots().map((s) => barisDariDokumen(s.data()));

  static Future<Map<String, HitungBersama>> baca() async => barisDariDokumen((await _dok.get()).data());

  static Future<void> simpan(Map<String, HitungBersama> baris) => _dok.set({
        'baris': {for (final e in baris.entries) e.key: e.value.toMap()},
      }, SetOptions(merge: true));

  /// Hanya satu HP yang berhasil menutup sesi, supaya selisih tidak diterapkan dua kali. Perlu online.
  static Future<void> klaimTutup() => FirebaseFirestore.instance.runTransaction((tx) async {
        final s = await tx.get(_dok);
        if (!s.exists) throw StateError('Sesi sudah ditutup orang lain.');
        tx.delete(_dok);
      });
}
