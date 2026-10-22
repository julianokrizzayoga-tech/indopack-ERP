part of '../main.dart';

/// Token warna GudangKu: merah sebagai aksi utama, hijau untuk status beres,
/// amber untuk yang menunggu. Teks putih di atas semua gradien ≥ 4.5:1.
///
/// Bahasa bentuk v2 (terinspirasi Best-Flutter-UI-Templates):
/// kartu putih berbayang lembut dengan satu sudut kanan-atas yang besar,
/// app bar yang mengecil saat di-scroll, bottom bar berlekuk dengan tombol +.
class GK {
  GK._();

  static const ink = Color(0xFF2C2C2A);
  static const muted = Color(0xFF6B6A66);
  static const ground = Color(0xFFF7F5F0);
  static const surface = Colors.white;
  static const line = Color(0xFFE9E6E0);

  static const brand = Color(0xFFB61722);
  static const brandDeep = Color(0xFF8E101A);
  static const brandSoft = Color(0xFFFDE4E2);
  static const onBrand = Color(0xFFFFDAD6);

  static const success = Color(0xFF047857);
  static const successDeep = Color(0xFF065F46);
  static const successSoft = Color(0xFFD7F3E6);

  static const amber = Color(0xFF92400E);
  static const amberMid = Color(0xFFB45309);
  static const amberSoft = Color(0xFFFEF3C7);

  static const coral = brand;
  static const coralSoft = brandSoft;

  static const sky = Color(0xFF1D4F91);
  static const skySoft = Color(0xFFE3EBF7);
  static const blue = Color(0xFF2A78D6);

  // ── bentuk ──
  static const radius = 16.0;

  /// Sudut khas: tiga sudut kecil, kanan-atas besar.
  static BorderRadius leaf([double big = 48]) => BorderRadius.only(
        topLeft: const Radius.circular(10),
        bottomLeft: const Radius.circular(10),
        bottomRight: const Radius.circular(10),
        topRight: Radius.circular(big),
      );

  static const shadow = [
    BoxShadow(color: Color(0x1A2C2C2A), offset: Offset(1.1, 1.1), blurRadius: 12),
  ];

  static List<BoxShadow> glow(Color c) => [
        BoxShadow(color: c.withValues(alpha: 0.35), offset: const Offset(4, 10), blurRadius: 18),
      ];

  static const redGradient = LinearGradient(
    colors: [brandDeep, brand],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const amberGradient = LinearGradient(
    colors: [amber, amberMid],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const greenGradient = LinearGradient(
    colors: [successDeep, success],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const inkGradient = LinearGradient(
    colors: [ink, Color(0xFF4A4741)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const skyGradient = LinearGradient(
    colors: [sky, Color(0xFF2F6BB8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

TextStyle mono({double size = 13, FontWeight weight = FontWeight.w600, Color color = GK.ink}) =>
    TextStyle(fontFamily: 'JetBrainsMono', fontSize: size, fontWeight: weight, color: color);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: GK.brand,
    primary: GK.brand,
    onPrimary: Colors.white,
    secondaryContainer: GK.brandSoft,
    onSecondaryContainer: GK.brandDeep,
    surface: GK.surface,
    error: GK.brand,
  );
  final text = ThemeData(fontFamily: 'PlusJakartaSans').textTheme.apply(bodyColor: GK.ink, displayColor: GK.ink, fontFamily: 'PlusJakartaSans');
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const btnText = TextStyle(fontFamily: 'PlusJakartaSans', fontWeight: FontWeight.w700, fontSize: 15);
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: GK.ground,
    textTheme: text,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: GK.ground, // field selalu diletakkan di atas kartu putih
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(GK.brand, 2),
      errorBorder: border(GK.brand),
      focusedErrorBorder: border(GK.brand, 2),
      labelStyle: const TextStyle(color: GK.muted),
      floatingLabelStyle: const TextStyle(color: GK.brandDeep, fontWeight: FontWeight.w600),
      hintStyle: const TextStyle(color: GK.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 54), shape: shape, textStyle: btnText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 54),
        shape: shape,
        textStyle: btnText,
        foregroundColor: GK.brand,
        side: const BorderSide(color: GK.brand, width: 1.4),
        backgroundColor: Colors.white,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 44), foregroundColor: GK.brand, textStyle: btnText),
    ),
    dividerTheme: const DividerThemeData(color: GK.line, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: GK.ink, shape: shape),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: GK.ground, surfaceTintColor: Colors.transparent),
    switchTheme: const SwitchThemeData(),
  );
}
