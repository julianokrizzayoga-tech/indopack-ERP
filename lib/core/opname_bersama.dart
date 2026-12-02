// Opsi hitung bersama: beberapa HP mengisi satu sesi opname di server VPS (/api/app-settings/opname_bersama).
import 'vps_sync_client.dart';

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
  static Stream<Map<String, HitungBersama>> dengar() async* {
    yield await baca();
    await for (final _ in Stream<void>.periodic(const Duration(seconds: 5))) {
      yield await baca();
    }
  }

  static Future<Map<String, HitungBersama>> baca() async {
    if (!VpsSyncClient.ready) return const {};
    final raw = await VpsSyncClient.fetchAppSetting('opname_bersama');
    return barisDariDokumen(raw is Map ? Map<String, dynamic>.from(raw) : null);
  }

  static Future<void> simpan(Map<String, HitungBersama> baris) async {
    if (!VpsSyncClient.ready) return;
    final ada = await baca();
    final gabung = <String, HitungBersama>{...ada, ...baris};
    await VpsSyncClient.saveAppSetting('opname_bersama', {
      'baris': {for (final e in gabung.entries) e.key: e.value.toMap()},
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Hanya satu HP yang berhasil menutup sesi, supaya selisih tidak diterapkan dua kali. Perlu online.
  static Future<void> klaimTutup() async {
    if (!VpsSyncClient.ready) {
      throw StateError('Perlu koneksi internet ke server VPS untuk menutup sesi.');
    }
    final raw = await VpsSyncClient.fetchAppSetting('opname_bersama');
    if (raw is! Map || raw['baris'] is! Map) {
      throw StateError('Sesi sudah ditutup orang lain.');
    }
    await VpsSyncClient.saveAppSetting('opname_bersama', null);
  }
}
