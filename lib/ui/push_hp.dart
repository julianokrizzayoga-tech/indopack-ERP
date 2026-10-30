// Notifikasi push dari server (Fase 11.10): token FCM tiap HP disimpan di fcm_tokens/{token} bersama email
// login. Cloud Function `pengingatHarian` (repo Kotlin, folder functions/) mengirim pengingat 07.00 sesuai peran.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'nav.dart';
import 'notif_hp.dart';

class PushHp {
  static StreamSubscription<String>? _refresh;
  static StreamSubscription<RemoteMessage>? _depan, _buka;
  static String? _token;

  static Future<void> _simpan(String token, String email) async {
    _token = token;
    await FirebaseFirestore.instance.collection('fcm_tokens').doc(token).set({
      'email': email.trim().toLowerCase(),
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  static void _bukaRute(RemoteMessage m) {
    final rute = m.data['rute'] as String?;
    final ctx = kunciNavigasi.currentContext;
    if (ctx != null && (rute ?? '').isNotEmpty) bukaRute(ctx, rute!);
  }

  /// Setelah login: daftarkan token HP ini untuk [email].
  static Future<void> daftar(String email) async {
    try {
      final fm = FirebaseMessaging.instance;
      await _refresh?.cancel();
      _refresh = fm.onRegistered.listen((t) => _simpan(t, email)); // juga saat token diperbarui
      await fm.register();
      // App terbuka: FCM tidak menampilkan notifikasi sendiri, jadi tampilkan lewat notifikasi lokal.
      await _depan?.cancel();
      _depan = FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n != null) NotifHp.tampil(n.title ?? 'Indopack Lestari', n.body ?? '', m.data['rute'] as String?);
      });
      await _buka?.cancel();
      _buka = FirebaseMessaging.onMessageOpenedApp.listen(_bukaRute);
      final awal = await fm.getInitialMessage();
      if (awal != null) _bukaRute(awal);
    } catch (e) {
      debugPrint('Push tidak tersedia: $e');
    }
  }

  /// Sebelum logout: HP ini berhenti menerima pengingat untuk akun tersebut.
  static Future<void> lepas() async {
    try {
      await _refresh?.cancel();
      if (_token != null) await FirebaseFirestore.instance.collection('fcm_tokens').doc(_token).delete();
      await FirebaseMessaging.instance.unregister();
      _token = null;
    } catch (e) {
      debugPrint('Lepas token push gagal: $e');
    }
  }
}
