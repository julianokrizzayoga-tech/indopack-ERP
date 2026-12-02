import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:gudangku/main.dart'
    show FirebaseAuthManager, FirestoreSyncManager, UserRole;
import 'package:gudangku/core/vps_sync_client.dart';
import 'package:gudangku/ui/app.dart';
import 'package:gudangku/ui/kit.dart';
import 'package:gudangku/ui/nav.dart';
import 'package:gudangku/ui/routes.dart';
import 'package:gudangku/ui/shell.dart';

import '../test/contoh_data.dart';
import 'staging_pembayaran.dart';

Future<void> main() async {
  if (!const bool.fromEnvironment('INDOPACK_STAGING_LOKAL')) {
    throw StateError('Target ini khusus staging lokal.');
  }
  WidgetsFlutterBinding.ensureInitialized();
  FirestoreSyncManager.disableCloudForTesting = true;
  VpsSyncClient.enabled = false;
  final peran =
      Uri.base.queryParameters['peran'] ??
      const String.fromEnvironment('INDOPACK_PERAN_UJI', defaultValue: 'owner');
  FirebaseAuthManager.testEmailOverride = peran == 'owner'
      ? FirebaseAuthManager.ownerEmails.first
      : '$peran@staging.invalid';
  gk.role = peran == 'operator' ? UserRole.OPERATOR : UserRole.SUPER_ADMIN;
  daftarRute();
  if (portPembayaranStaging > 0) {
    await hubungkanPembayaranStaging(gk);
  } else {
    await gk.initUntukTes('indopack_staging_lokal');
    if (gk.repo.getAllProducts().isEmpty) await isiContohData(gk.repo);
  }
  runApp(
    MaterialApp(
      title: 'Indopack Staging Lokal',
      theme: gkTheme(),
      locale: const Locale('id'),
      supportedLocales: const [Locale('id'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      navigatorKey: kunciNavigasi,
      home: const HomeShell(),
    ),
  );
}
