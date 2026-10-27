// GudangKu Admin (Flutter): tampilan Pine Ledger di atas logika yang sama dengan app Kotlin.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/firebase_options.dart';
import 'ui/app.dart';
import 'ui/kit.dart';
import 'ui/nav.dart';
import 'ui/routes.dart';
import 'ui/shell.dart';

export 'core/akuntansi.dart';
export 'core/auth_manager.dart';
export 'core/entities.dart';
export 'core/firebase_options.dart';
export 'core/firestore_sync_manager.dart';
export 'core/helpers.dart';
export 'core/indopack_repository.dart';
export 'core/jadwal_produksi.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {
    // Tanpa Firebase (mis. tes lokal) app tetap jalan dengan data di HP.
  }
  daftarRute();
  await gk.init();
  runApp(const GudangKuApp());
}

class GudangKuApp extends StatelessWidget {
  const GudangKuApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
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
