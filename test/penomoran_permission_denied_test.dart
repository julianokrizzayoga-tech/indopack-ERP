import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/catat_galat.dart';
import 'package:gudangku/core/firestore_sync_manager.dart';

void main() {
  setUp(() {
    bersihkanGalat();
    FirestoreSyncManager.penomoranOverride = null;
  });
  tearDown(() {
    bersihkanGalat();
    FirestoreSyncManager.penomoranOverride = null;
  });

  test('ambilUrutanNomor: exception permission-denied melempar galat dan mencatat di catatGalat', () async {
    FirestoreSyncManager.penomoranOverride = (kunci, minimal) async {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      );
    };

    await expectLater(
      FirestoreSyncManager.ambilUrutanNomor('PO_IPL_2611', 10),
      throwsA(isA<FirebaseException>().having((e) => e.code, 'code', 'permission-denied')),
    );

    expect(
      daftarGalat.value.any((g) => g.sumber.contains('ambilUrutanNomor') && g.pesan.contains('permission-denied')),
      isTrue,
      reason: 'penolakan security rules dicatat di daftarGalat dan tidak diabaikan sebagai offline',
    );
  });

  test('ambilUrutanNomor: timeout/offline biasa mengembalikan null tanpa melempar galat', () async {
    FirestoreSyncManager.penomoranOverride = (kunci, minimal) async {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'The service is currently unavailable.',
      );
    };

    final hasil = await FirestoreSyncManager.ambilUrutanNomor('PO_IPL_2611', 10);
    expect(hasil, isNull, reason: 'offline biasa fallback ke nomor lokal');
  });
}
