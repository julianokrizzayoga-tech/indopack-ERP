import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/catat_galat.dart';
import 'package:gudangku/ui/app.dart';

void main() {
  setUp(() {
    bersihkanGalat();
    gk.reconnectTimer?.cancel();
    gk.koneksiStreamOverride = null;
  });

  tearDown(() {
    gk.reconnectTimer?.cancel();
    gk.koneksiStreamOverride = null;
  });

  testWidgets('koneksi.reconnect: error listener memicu penjadwalan ulang dengan jeda backoff bertahap', (tester) async {
    final controllers = <StreamController<dynamic>>[];
    StreamController<dynamic> makeController() {
      final c = StreamController<dynamic>();
      controllers.add(c);
      return c;
    }

    gk.koneksiStreamOverride = () => makeController().stream;
    gk.watchConnectionForTesting(resetJeda: true);

    expect(gk.reconnectDelaySec, 10);
    expect(gk.reconnectTimer, isNull);

    // Error 1: jeda awal 10s, jeda berikutnya naik jadi 20s
    controllers[0].addError(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
    await tester.pump();

    expect(gk.online, false);
    expect(gk.reconnectTimer, isNotNull);
    expect(gk.reconnectTimer!.isActive, true);
    expect(gk.reconnectDelaySec, 20);

    // Maju 10 detik, timer selesai dan controller baru dipasang
    await tester.pump(const Duration(seconds: 10));
    expect(controllers.length, 2);

    // Error 2: jeda 20s, jeda berikutnya naik jadi 40s
    controllers[1].addError(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
    await tester.pump();

    expect(gk.reconnectDelaySec, 40);

    // Maju 20 detik
    await tester.pump(const Duration(seconds: 20));
    expect(controllers.length, 3);

    // Error 3: jeda 40s, jeda berikutnya naik jadi 60s (maksimal)
    controllers[2].addError(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
    await tester.pump();

    expect(gk.reconnectDelaySec, 60);

    // Maju 40 detik
    await tester.pump(const Duration(seconds: 40));
    expect(controllers.length, 4);

    // Error 4: jeda tetap mentok di 60s
    controllers[3].addError(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
    await tester.pump();

    expect(gk.reconnectDelaySec, 60);

    // Bersihkan sebelum selesai
    gk.reconnectTimer?.cancel();
  });

  testWidgets('koneksi.pemulihan: data sukses mereset jeda reconnect ke 10 detik', (tester) async {
    final c = StreamController<dynamic>();
    gk.koneksiStreamOverride = () => c.stream;
    gk.watchConnectionForTesting(resetJeda: true);

    // Simulasikan jeda sudah naik
    gk.reconnectDelaySec = 40;

    // Data masuk sukses
    c.add('dummy_snapshot');
    await tester.pump();

    expect(gk.online, true);
    expect(gk.reconnectDelaySec, 10);

    await c.close();
  });
}
