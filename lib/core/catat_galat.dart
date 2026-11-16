// Pengganti catch kosong: galat dicatat dan bisa dilihat pemakai, jadi data yang ditolak server tidak diam-diam hilang.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/foundation.dart';

class GalatTercatat {
  const GalatTercatat({
    required this.sumber,
    required this.pesan,
    required this.waktu,
    this.jumlah = 1,
    this.permanen = false,
  });
  final String sumber;
  final String pesan;
  final DateTime waktu;
  final int jumlah;
  final bool permanen;

  Map<String, Object?> toJson() => {
        'sumber': sumber,
        'pesan': pesan,
        'waktu': waktu.millisecondsSinceEpoch,
        'jumlah': jumlah,
        if (permanen) 'permanen': true,
      };

  factory GalatTercatat.fromJson(Map<dynamic, dynamic> m) => GalatTercatat(
        sumber: m['sumber'] as String,
        pesan: m['pesan'] as String,
        waktu: DateTime.fromMillisecondsSinceEpoch((m['waktu'] as num).toInt()),
        jumlah: (m['jumlah'] as num).toInt(),
        permanen: m['permanen'] == true,
      );
}

/// Baris yang ditolak server, menunggu dikirim ulang. [delta] hanya hidup selama pengiriman: selisih stok yang gagal.
class BarisGagal {
  const BarisGagal({required this.table, required this.key, this.hapus = false, this.delta = 0});
  final String table;
  final String key;
  final bool hapus;
  final int delta;

  Map<String, Object?> toJson() => {'table': table, 'key': key, 'hapus': hapus};

  factory BarisGagal.fromJson(Map<dynamic, dynamic> m) =>
      BarisGagal(table: m['table'] as String, key: m['key'] as String, hapus: m['hapus'] == true);
}

/// Galat yang perlu dilihat pemakai, terbaru di depan. Satu baris per sumber.
final daftarGalat = ValueNotifier<List<GalatTercatat>>(const []);

final antreanKirimUlang = ValueNotifier<List<BarisGagal>>(const []);

/// Dipasang LocalDb: mengembalikan selisih stok yang gagal supaya ikut terkirim lagi.
void Function(BarisGagal)? saatBarisGagal;

const _batasGalat = 50;
const _kunciBaris = #barisDikirim;

/// Jalankan pengiriman satu baris. Kalau server menolaknya, catatGalat memasukkan baris ini ke antrean.
T kirimBaris<T>(String table, String key, T Function() kirim, {bool hapus = false, int delta = 0}) =>
    runZoned(kirim, zoneValues: {_kunciBaris: BarisGagal(table: table, key: key, hapus: hapus, delta: delta)});

void _antrekan(BarisGagal b) {
  final sudahAda = antreanKirimUlang.value.any((a) => a.table == b.table && a.key == b.key && a.hapus == b.hapus);
  if (!sudahAda) antreanKirimUlang.value = [...antreanKirimUlang.value, b];
}

/// Offline dan koneksi putus bukan kegagalan: Firestore mengirim ulang sendiri. no-app: app jalan tanpa Firebase.
bool galatSementara(Object e) =>
    e is TimeoutException || (e is FirebaseException && const {'unavailable', 'deadline-exceeded', 'cancelled', 'no-app'}.contains(e.code));

/// Galat permanen dari server (ditolak rules atau format salah): tidak boleh masuk antreanKirimUlang tanpa batas.
bool galatPermanen(Object e) =>
    e is FirebaseException && const {'permission-denied', 'invalid-argument', 'not-found'}.contains(e.code);

/// Dipasang UI/listener untuk memunculkan notifikasi/dialog saat terjadi galat permanen.
void Function(GalatTercatat)? saatGalatPermanen;

String _pesanGalat(Object e) => e is FirebaseException ? (e.message == null ? e.code : '${e.code}: ${e.message}') : '$e';

void catatGalat(String sumber, Object e) {
  debugPrint('Galat $sumber: $e');
  if (galatSementara(e)) return;
  final permanen = galatPermanen(e);
  final baris = Zone.current[_kunciBaris];
  if (baris is BarisGagal) {
    saatBarisGagal?.call(baris);
    if (!permanen) _antrekan(baris);
  }
  final lama = daftarGalat.value.where((g) => g.sumber == sumber).firstOrNull;
  final tercatat = GalatTercatat(
    sumber: sumber,
    pesan: _pesanGalat(e),
    waktu: DateTime.now(),
    jumlah: (lama?.jumlah ?? 0) + 1,
    permanen: permanen,
  );
  daftarGalat.value = [
    tercatat,
    ...daftarGalat.value.where((g) => g.sumber != sumber),
  ].take(_batasGalat).toList();
  if (permanen) saatGalatPermanen?.call(tercatat);
}

void bersihkanGalat() => daftarGalat.value = const [];
