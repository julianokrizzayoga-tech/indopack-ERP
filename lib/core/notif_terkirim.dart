// Catatan notifikasi di SharedPreferences, dipakai bersama app dan pekerja latar (Hive tidak aman dibuka dua isolate).
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'alert_service.dart';

const _kunciTgl = 'notif_terkirim_tgl', _kunciIds = 'notif_terkirim_ids', _kunciSaklar = 'notif_saklar', _kunciCekAwan = 'notif_cek_awan';

/// Jeda penyegaran dari server. Di antaranya pekerja latar hanya membaca cache, yang tidak memakai kuota Firestore.
const jedaCekAwan = Duration(hours: 12);

/// Peringatan yang boleh dikirim sekarang, lalu ditandai terkirim. Saat app terbuka tiap id sekali per hari.
/// [ulang]: pekerja latar mengingatkan lagi tiap putaran selama masalahnya masih ada, seperti app Kotlin;
/// pembayaran masuk tetap sekali, karena itu kejadian, bukan keadaan yang menunggu tindakan.
Future<List<AlertNotification>> ambilNotifBaru(List<AlertNotification> alerts, Map<String, bool> saklar, String hari, {bool ulang = false}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload(); // isolate lain mungkin baru menulis
  final sudah = prefs.getString(_kunciTgl) == hari ? (prefs.getStringList(_kunciIds) ?? const <String>[]).toSet() : <String>{};
  final baru = pilihUntukHp(alerts, saklar, ulang ? {for (final a in alerts) if (a.jenis == JenisAlert.dp && sudah.contains(a.id)) a.id} : sudah);
  if (baru.isNotEmpty) {
    await prefs.setString(_kunciTgl, hari);
    await prefs.setStringList(_kunciIds, [...sudah, ...baru.map((a) => a.id)]);
  }
  return baru;
}

/// Saklar diatur di app (Hive); salinannya dibaca pekerja latar.
Future<void> simpanSaklarNotif(Map<String, bool> saklar) async => (await SharedPreferences.getInstance()).setString(_kunciSaklar, jsonEncode(saklar));

Future<Map<String, bool>> muatSaklarNotif() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final s = prefs.getString(_kunciSaklar);
  return s == null ? JenisAlert.bawaan : Map<String, bool>.from(jsonDecode(s) as Map);
}

/// true sekali per [jedaCekAwan], dan langsung mencatat waktunya.
Future<bool> waktunyaCekAwan(DateTime sekarang) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final lalu = prefs.getInt(_kunciCekAwan) ?? 0;
  if (sekarang.millisecondsSinceEpoch - lalu < jedaCekAwan.inMilliseconds) return false;
  await prefs.setInt(_kunciCekAwan, sekarang.millisecondsSinceEpoch);
  return true;
}

/// Bersihkan seluruh riwayat notifikasi terkirim dari SharedPreferences.
Future<void> bersihkanRiwayatNotif() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(_kunciTgl);
  await prefs.remove(_kunciIds);
  await prefs.remove(_kunciCekAwan);
}
