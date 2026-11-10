import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// Pembantu aktivasi Firebase App Check untuk Indopack Lestari.
/// - Android: Play Integrity (debug mode: AndroidDebugProvider)
/// - iOS: App Attest (debug mode: AppleDebugProvider)
/// - Web: reCAPTCHA Enterprise (debug mode: WebDebugProvider)
/// - Windows/Desktop: WindowsDebugProvider
class AppCheckHelper {
  static bool aktif = false;

  /// Kunci reCAPTCHA Enterprise untuk web jika diperlukan.
  /// Dapat di-override melalui --dart-define=RECAPTCHA_ENTERPRISE_KEY=...
  static const String webRecaptchaKeyDefault = String.fromEnvironment(
    'RECAPTCHA_ENTERPRISE_KEY',
    defaultValue: '',
  );

  static Future<void> inisialisasi({
    FirebaseAppCheck? instance,
    bool isDebug = kDebugMode,
    String? recaptchaEnterpriseSiteKey,
  }) async {
    try {
      final appCheck = instance ?? FirebaseAppCheck.instance;
      final webKey = recaptchaEnterpriseSiteKey ?? webRecaptchaKeyDefault;

      final WebProvider? webProv;
      if (isDebug) {
        webProv = WebDebugProvider();
      } else if (webKey.isNotEmpty) {
        webProv = ReCaptchaEnterpriseProvider(webKey);
      } else {
        webProv = null;
      }

      await appCheck.activate(
        providerAndroid: isDebug
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
        providerApple: isDebug
            ? const AppleDebugProvider()
            : const AppleAppAttestWithDeviceCheckFallbackProvider(),
        providerWeb: webProv,
        providerWindows: const WindowsDebugProvider(),
      );
      aktif = true;
    } catch (e) {
      // Pada platform yang belum mendukung App Check atau saat unit test,
      // tangani dengan aman agar operasi offline tetap berjalan.
      debugPrint('AppCheck inisialisasi dilewati: $e');
    }
  }
}
