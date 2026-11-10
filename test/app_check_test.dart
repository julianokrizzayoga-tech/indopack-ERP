import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/app_check_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('appcheck.inisialisasi: penanganan aman saat runtime test/desktop tanpa melempar crash', () async {
    // Pada lingkungan unit test tanpa Firebase binary asli,
    // inisialisasi menangani exception dengan anggun tanpa melempar crash.
    await AppCheckHelper.inisialisasi(isDebug: true);
    // Verifikasi pemanggilan selesai dengan aman
    expect(AppCheckHelper.webRecaptchaKeyDefault, isA<String>());
  });

  test('appcheck.konfigurasi: webRecaptchaKeyDefault dapat dibaca', () {
    expect(AppCheckHelper.webRecaptchaKeyDefault, isEmpty);
  });
}
