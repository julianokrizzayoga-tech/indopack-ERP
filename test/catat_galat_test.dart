import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/catat_galat.dart';

void main() {
  setUp(bersihkanGalat);

  FirebaseException fb(String code) => FirebaseException(plugin: 'cloud_firestore', code: code);

  test('ditolak server tercatat dengan kodenya', () {
    catatGalat('syncInvoice', fb('permission-denied'));
    final g = daftarGalat.value.single;
    expect((g.sumber, g.pesan, g.jumlah), ('syncInvoice', 'permission-denied', 1));
  });

  test('offline dan timeout tidak dianggap gagal', () {
    catatGalat('a', fb('unavailable'));
    catatGalat('b', fb('deadline-exceeded'));
    catatGalat('c', TimeoutException('lambat'));
    catatGalat('d', fb('no-app'));
    expect(daftarGalat.value, isEmpty);
  });

  test('sumber sama digabung, terbaru di depan', () {
    catatGalat('a', fb('permission-denied'));
    catatGalat('b', StateError('rusak'));
    catatGalat('a', fb('not-found'));
    expect(daftarGalat.value.map((g) => (g.sumber, g.jumlah)), [('a', 2), ('b', 1)]);
    expect(daftarGalat.value.first.pesan, 'not-found');
  });

  test('jumlah sumber dibatasi', () {
    for (var i = 0; i < 60; i++) {
      catatGalat('s$i', StateError('x'));
    }
    expect(daftarGalat.value.length, 50);
    expect(daftarGalat.value.first.sumber, 's59');
  });

  test('pendengar diberi tahu', () {
    var n = 0;
    void dengar() => n++;
    daftarGalat.addListener(dengar);
    catatGalat('a', StateError('x'));
    daftarGalat.removeListener(dengar);
    expect(n, 1);
  });
}
