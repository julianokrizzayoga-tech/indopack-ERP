// Pengganti IndopackAlertWorker.kt: Android mengecek peringatan tiap 20 menit walau app ditutup, tanpa server.
// Hanya membaca cache Firestore dan tidak membuka Hive, karena Hive tidak aman dibuka dua isolate.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import '../core/alert_service.dart';
import '../core/auth_manager.dart';
import '../core/firebase_options.dart';
import '../core/firestore_sync_manager.dart';
import '../core/indopack_repository.dart';
import '../core/notif_terkirim.dart';
import 'notif_hp.dart';

const _tugas = 'indopack_cek_notifikasi';

/// Koleksi yang dibaca scanAlerts.
const _koleksiPeringatan = ['products', 'invoices', 'payments', 'debts', 'production_tasks', 'cashflow_transactions'];

@pragma('vm:entry-point')
void notifLatarDispatcher() {
  Workmanager().executeTask((_, _) async {
    try {
      await _cekPeringatan();
    } catch (e) {
      debugPrint('Cek notifikasi latar gagal: $e');
    }
    return true; // Jangan diulang cepat; jadwal 20 menit berikutnya tetap jalan.
  });
}

Future<void> _cekPeringatan() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final user = await FirebaseAuth.instance.authStateChanges().first;
  if (user == null) return;
  final fs = FirebaseFirestore.instance;
  if (await waktunyaCekAwan(DateTime.now())) {
    // Hasil dari server otomatis mengisi cache yang dibaca di bawah.
    await Future.wait(_koleksiPeringatan.map((k) => fs.collection(k).get(const GetOptions(source: Source.server)))).timeout(const Duration(seconds: 60));
  }
  final db = AppDatabase();
  await FirestoreSyncManager.pullAllDataFromCloud(db.store, opsi: const GetOptions(source: Source.cache));
  final alerts = IndopackAlertService(IndopackRepository(db));
  // Isolate latar tidak berbagi memori dengan app: daftar staf dimuat lagi supaya Operator tambahan dikenali.
  await FirebaseAuthManager.muatStaf();
  final isOwner = FirebaseAuthManager.isOwner(user.email);
  final isOperator = !isOwner && FirebaseAuthManager.determineRoleForEmail(user.email ?? '') == UserRole.OPERATOR;
  await alerts.scanAlerts(isOwner: isOwner, isOperator: isOperator);
  await NotifHp.init(mintaIzin: false);
  await NotifHp.kirim(alerts.alerts, await muatSaklarNotif(), ulang: true);
}

class NotifLatar {
  static bool get _didukung => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> daftar() async {
    if (!_didukung) return;
    try {
      await Workmanager().initialize(notifLatarDispatcher);
      await Workmanager().registerPeriodicTask(_tugas, _tugas, frequency: const Duration(minutes: 20), existingWorkPolicy: ExistingPeriodicWorkPolicy.keep);
    } catch (e) {
      debugPrint('Notifikasi latar tidak tersedia: $e');
    }
  }

  static Future<void> batal() async {
    if (!_didukung) return;
    try {
      await Workmanager().cancelByUniqueName(_tugas);
    } catch (e) {
      debugPrint('Batal notifikasi latar gagal: $e');
    }
  }
}
