import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/catat_galat.dart';
import 'package:gudangku/core/local_db.dart';
import 'package:gudangku/main.dart';
import 'package:hive_ce/hive.dart';

void main() {
  FirebaseException fb(String code) => FirebaseException(plugin: 'cloud_firestore', code: code);

  setUp(() {
    antreanKirimUlang.value = const [];
    bersihkanGalat();
    saatGalatPermanen = null;
    saatBarisGagal = null;
  });

  tearDown(() {
    antreanKirimUlang.value = const [];
    bersihkanGalat();
    saatGalatPermanen = null;
    saatBarisGagal = null;
  });

  test('galatPermanen.permissionDenied: tidak masuk antreanKirimUlang, ditandai permanen, dan panggil saatGalatPermanen', () {
    final notifikasi = <GalatTercatat>[];
    saatGalatPermanen = notifikasi.add;

    for (final code in const ['permission-denied', 'invalid-argument', 'not-found']) {
      kirimBaris('invoices', 'INV-$code', () => catatGalat('sync-$code', fb(code)));
    }

    expect(antreanKirimUlang.value, isEmpty, reason: 'galat permanen tidak boleh masuk antrean coba-ulang');
    expect(daftarGalat.value.length, 3);
    expect(daftarGalat.value.every((g) => g.permanen), isTrue);
    expect(notifikasi.length, 3);
  });

  test('galatNonPermanen.aborted: tetap masuk antreanKirimUlang dengan permanen false', () {
    final notifikasi = <GalatTercatat>[];
    saatGalatPermanen = notifikasi.add;

    kirimBaris('invoices', 'INV-ABT', () => catatGalat('syncInvoice', fb('aborted')));

    expect(antreanKirimUlang.value.map((b) => b.key), ['INV-ABT']);
    expect(daftarGalat.value.single.permanen, isFalse);
    expect(notifikasi, isEmpty);
  });

  test('galatPermanen.produkDelta: saatBarisGagal mengembalikan stokTersinkron tanpa masuk antreanKirimUlang', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final dir = await Directory.systemTemp.createTemp('gk_perm');
    try {
      final db = AppDatabase();
      await LocalDb.open(db, path: dir.path);
      db.store.products['P1'] = const ProductEntity(kodeBarang: 'P1', namaBarang: 'Cup', stockQty: 70, stokTersinkron: 70);

      kirimBaris('products', 'P1', delta: -30, () => catatGalat('syncProduct', fb('permission-denied')));

      expect(db.store.products['P1']!.stokTersinkron, 100);
      expect(antreanKirimUlang.value, isEmpty);
      expect(daftarGalat.value.single.permanen, isTrue);
    } finally {
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });
}
