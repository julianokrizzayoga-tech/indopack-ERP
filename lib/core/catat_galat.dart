// Pengganti catch kosong: galat dicatat dan bisa dilihat pemakai, jadi data yang ditolak server tidak diam-diam hilang.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/foundation.dart';

class GalatTercatat {
  const GalatTercatat({required this.sumber, required this.pesan, required this.waktu, this.jumlah = 1});
  final String sumber;
  final String pesan;
  final DateTime waktu;
  final int jumlah;
}

/// Galat yang perlu dilihat pemakai, terbaru di depan. Satu baris per sumber.
final daftarGalat = ValueNotifier<List<GalatTercatat>>(const []);

const _batasGalat = 50;

/// Offline dan koneksi putus bukan kegagalan: Firestore mengirim ulang sendiri. no-app: app jalan tanpa Firebase.
bool galatSementara(Object e) =>
    e is TimeoutException || (e is FirebaseException && const {'unavailable', 'deadline-exceeded', 'cancelled', 'no-app'}.contains(e.code));

String _pesanGalat(Object e) => e is FirebaseException ? (e.message == null ? e.code : '${e.code}: ${e.message}') : '$e';

void catatGalat(String sumber, Object e) {
  debugPrint('Galat $sumber: $e');
  if (galatSementara(e)) return;
  final lama = daftarGalat.value.where((g) => g.sumber == sumber).firstOrNull;
  daftarGalat.value = [
    GalatTercatat(sumber: sumber, pesan: _pesanGalat(e), waktu: DateTime.now(), jumlah: (lama?.jumlah ?? 0) + 1),
    ...daftarGalat.value.where((g) => g.sumber != sumber),
  ].take(_batasGalat).toList();
}

void bersihkanGalat() => daftarGalat.value = const [];
