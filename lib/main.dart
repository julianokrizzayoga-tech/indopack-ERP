// GudangKu Admin (Flutter): tampilan Pine Ledger di atas logika yang sama dengan app Kotlin.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/firebase_options.dart';
import 'core/app_check_helper.dart';
import 'ui/app.dart';
import 'ui/kit.dart';
import 'ui/nav.dart';
import 'ui/routes.dart';
import 'ui/shell.dart';

export 'core/akuntansi.dart';
export 'core/app_check_helper.dart';
export 'core/auth_manager.dart';
export 'core/entities.dart';
export 'core/firebase_options.dart';
export 'core/firestore_sync_manager.dart';
export 'core/helpers.dart';
export 'core/indopack_repository.dart';
export 'core/jadwal_produksi.dart';
export 'core/rekonsiliasi_laba.dart';
export 'core/rupiah.dart';
export 'core/sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    await AppCheckHelper.inisialisasi();
  } catch (_) {
    // Tanpa Firebase (mis. tes lokal) app tetap jalan dengan data di HP.
  }
  daftarRute();
  await gk.init();
  runApp(const GudangKuApp());
}

class GudangKuApp extends StatefulWidget {
  const GudangKuApp({super.key});

  @override
  State<GudangKuApp> createState() => _GudangKuAppState();
}

class _GudangKuAppState extends State<GudangKuApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    gk.addListener(_ubah);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    gk.removeListener(_ubah);
    super.dispose();
  }

  // Mode "Ikuti HP": ikut saat HP berganti terang/gelap.
  @override
  void didChangePlatformBrightness() => _ubah();

  void _ubah() {
    if (mounted && _gelap() != GK.gelap) setState(() {});
  }

  bool _gelap() => switch (gk.tema) {
        'gelap' => true,
        'terang' => false,
        _ => WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark,
      };

  @override
  Widget build(BuildContext context) {
    GK.gelap = _gelap();
    SystemChrome.setSystemUIOverlayStyle(GK.gelap ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark);
    // Warna GK dibaca saat build: ganti tema = bangun ulang seluruh app (kembali ke halaman awal).
    return MaterialApp(
        key: ValueKey(GK.gelap),
        title: 'IndoPack Lestari',
        debugShowCheckedModeBanner: false,
        theme: gkTheme(),
        locale: const Locale('id'),
        supportedLocales: const [Locale('id'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        navigatorKey: kunciNavigasi,
        home: const Gate(),
        builder: (context, child) => ListenableBuilder(
          listenable: gk,
          builder: (context, _) => gk.teksBesar
              ? MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.15)), child: child!)
              : child!,
        ),
      );
  }
}
