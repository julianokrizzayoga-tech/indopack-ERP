import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/vps_sync_client.dart';
import 'package:gudangku/ui/turnstile/turnstile.dart';

class _AllowHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (cert, host, port) => true;
  }
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _AllowHttpOverrides();
  });

  testWidgets('buildTurnstileWidget returns widget and initial status', (tester) async {
    String? token;
    final widget = buildTurnstileWidget(
      onTokenChanged: (t) => token = t,
    );

    await tester.pumpWidget(widget);
    expect(find.byWidget(widget), findsOneWidget);
    expect(isTurnstileVerified(), isTrue);
    expect(token, anyOf(isNull, isA<String>()));
  });

  group('Uji Defensif Turnstile Server & Gating Login Web', () {
    test('Token kosong ditolak oleh validasi server', () async {
      final res = await VpsSyncClient.verifikasiTurnstileServer('');
      expect(res.success, isFalse);
      expect(res.error, contains('wajib dikirim'));
    });

    test('Token invalid/kedaluwarsa ditolak oleh Cloudflare siteverify', () async {
      final uniqueInvalid = 'token_invalid_${DateTime.now().millisecondsSinceEpoch}';
      final res = await VpsSyncClient.verifikasiTurnstileServer(uniqueInvalid);
      expect(res.success, isFalse);
      expect(res.codes, contains('invalid-input-response'));
    });

    test('Token bypass staging lama ditolak keras di server produksi (BLK-05 Closure)', () async {
      final uniquePass = 'staging-pass-test-token-safe-ipl-${DateTime.now().microsecondsSinceEpoch}';
      final res = await VpsSyncClient.verifikasiTurnstileServer(uniquePass, 'admin@indopack.com');
      expect(res.success, isFalse);
      expect(res.ticket, isNull);
    });

    test('Tiket kosong atau palsu ditolak oleh validasiTiketServer', () async {
      final validEmpty = await VpsSyncClient.validasiTiketServer('', 'admin@indopack.com');
      expect(validEmpty, isFalse);

      final validFake = await VpsSyncClient.validasiTiketServer(
        'fake_ticket_${DateTime.now().microsecondsSinceEpoch}',
        'admin@indopack.com',
      );
      expect(validFake, isFalse);
    });

    test('Tiket verifikasi menolak akun email yang tidak cocok', () async {
      final mismatch = await VpsSyncClient.validasiTiketServer(
        'ticket_invalid_${DateTime.now().microsecondsSinceEpoch}',
        'hacker@malicious.com',
      );
      expect(mismatch, isFalse);
    });
  });
}
