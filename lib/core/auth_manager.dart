// FirebaseAuthManager (Flutter) — 1:1 dengan com.gudangku.admin.auth.FirebaseAuthManager di Kotlin.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';

import 'catat_galat.dart';
import 'vps_sync_client.dart';

enum UserRole {
  // ignore: constant_identifier_names
  SUPER_ADMIN(
    'Admin',
    'Akses penuh: pesanan, produksi, stok, uang, laporan, dan pengaturan. ACC tetap Owner.',
  ),
  // ignore: constant_identifier_names
  OPERATOR(
    'Operator',
    'Jadwal dan tugas produksi saja, tanpa harga dan uang',
  ),
  // ignore: constant_identifier_names
  AKUNTAN(
    'Akuntan',
    'Akses pengelolaan arus kas (cashflow), stok barang, verifikasi bukti transaksi, dan surat jalan',
  );

  const UserRole(this.displayName, this.description);
  final String displayName;
  final String description;

  static UserRole fromString(String? value) {
    for (final r in UserRole.values) {
      if (r.name == value) return r;
    }
    return UserRole.SUPER_ADMIN;
  }
}

class FirebaseAuthManager {
  static const String _keyRole = 'user_role';
  static const String _keyStaf = 'staf_tambahan';
  static const Set<String> ownerEmails = {
    'andrisyah484@gmail.com',
    'julianokrizzayoga@gmail.com',
    'rafkazrul@gmail.com',
    'dinaardiva@gmail.com',
  };

  /// Override email saat testing unit/integrasi tanpa Firebase aktif.
  static String? testEmailOverride;
  static UserRole currentCachedRole = UserRole.SUPER_ADMIN;

  static FirebaseAuth? _tryAuth() {
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  static FirebaseFirestore? _tryFirestore() {
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  static User? getCurrentUser() => _tryAuth()?.currentUser;

  static bool isLoggedIn() {
    if (testEmailOverride != null) return testEmailOverride!.isNotEmpty;
    return getCurrentUser() != null;
  }

  static String getCurrentUserEmail() {
    if (testEmailOverride != null) {
      return testEmailOverride!.isEmpty ? 'Guest' : testEmailOverride!;
    }
    return getCurrentUser()?.email ?? 'Guest';
  }

  /// Owner: satu-satunya akun yang boleh ACC (margin, MOQ, diskon, pengeluaran) & memberi izin produksi tanpa DP.
  static bool isOwner([String? emailOverride]) {
    final email = (emailOverride ?? getCurrentUserEmail()).trim().toLowerCase();
    return ownerEmails.contains(email);
  }

  /// Operator: hanya jadwal & tugas produksi (tanpa harga dan uang). Cara B: daftar tetap di kode,
  /// samakan dengan isStaff() di firestore.rules. Email lain yang terdaftar = Admin (akses penuh).
  static const Set<String> operatorEmails = {'indopacklestari56@gmail.com'};

  /// Peran dari daftar email, bukan tebakan kata di email dan bukan dokumen `users` (bisa diubah sendiri oleh staf).
  static UserRole determineRoleForEmail(String email) {
    final e = email.trim().toLowerCase();
    return operatorEmails.contains(e) || stafTambahan[e] == 'OPERATOR' ? UserRole.OPERATOR : UserRole.SUPER_ADMIN;
  }

  /// Staf yang ditambah owner dari app (Firestore staf/daftar): email → 'ADMIN' | 'OPERATOR'.
  /// Aturan server (isStaff) membaca dokumen yang sama, jadi akses ikut terbuka tanpa deploy.
  static Map<String, String> stafTambahan = {};

  /// Daftar terakhir disimpan di HP: kalau cloud gagal dibaca, Operator tidak boleh mendadak jadi Admin.
  static Future<void> muatStaf() async {
    final fs = _tryFirestore();
    try {
      if (fs == null) throw StateError('Firebase belum siap');
      final d = await fs.collection('staf').doc('daftar').get();
      stafTambahan = {for (final e in ((d.data()?['emails'] as Map?) ?? const {}).entries) e.key.toString(): e.value.toString()};
      await _simpanStafDiHp();
    } catch (e) {
      if (fs != null) catatGalat('muat daftar staf', e);
      await _muatStafDariHp();
    }
  }

  /// Daftar staf terakhir yang tersimpan di HP (cepat, tanpa jaringan); dipakai sebelum daftar awan termuat.
  static Future<void> muatStafLokal() => _muatStafDariHp();

  static Future<void> _simpanStafDiHp() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStaf, jsonEncode(stafTambahan));
  }

  static Future<void> _muatStafDariHp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final s = prefs.getString(_keyStaf);
      if (s != null) stafTambahan = Map<String, String>.from(jsonDecode(s) as Map);
    } catch (e) {
      catatGalat('baca daftar staf', e);
    }
  }

  static Future<void> simpanStaf(Map<String, String> daftar) async {
    final fs = _tryFirestore();
    if (fs != null) {
      try {
        await fs.collection('staf').doc('daftar').set({'emails': daftar, 'updatedAt': DateTime.now().millisecondsSinceEpoch});
      } catch (e) {
        catatGalat('simpan daftar staf firestore', e);
      }
    }
    stafTambahan = Map.of(daftar);
    await _simpanStafDiHp();
  }

  /// Buat akun login staf tanpa mengganti sesi owner (app Firebase kedua), lalu kirim email "atur password".
  /// Password tidak pernah diketik owner. false = akun sudah ada (email atur password tetap dikirim).
  static Future<bool> buatAkunStaf(String email) async {
    final e = email.trim().toLowerCase();
    final app = await Firebase.initializeApp(name: 'staf-${DateTime.now().millisecondsSinceEpoch}', options: Firebase.app().options);
    try {
      final r = Random.secure();
      const huruf = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#';
      var baru = true;
      try {
        await FirebaseAuth.instanceFor(app: app).createUserWithEmailAndPassword(email: e, password: List.generate(24, (_) => huruf[r.nextInt(huruf.length)]).join());
      } on FirebaseAuthException catch (x) {
        if (x.code != 'email-already-in-use') rethrow;
        baru = false;
      }
      await sendPasswordReset(e);
      return baru;
    } finally {
      await app.delete();
    }
  }

  static Future<void> setCurrentRole(UserRole role) async {
    currentCachedRole = role;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyRole, role.name);
    } catch (e) {
      catatGalat('simpan peran', e);
    }

    final email = getCurrentUserEmail();
    if (email.isNotEmpty && email != 'Guest') {
      final fs = _tryFirestore();
      if (fs != null) {
        try {
          await fs.collection('users').doc(email).set(
            {
              'email': email,
              'role': role.name,
              'isActive': true,
              'updatedAt': DateTime.now().millisecondsSinceEpoch,
            },
            SetOptions(merge: true),
          );
        } catch (e) {
          catatGalat('kirim peran', e);
        }
      }
    }
  }

  static Future<UserRole?> fetchRoleFromFirestore(String email) async {
    if (VpsSyncClient.enabled) {
      try {
        final vpsRole = await VpsSyncClient.fetchUserRole();
        final norm = vpsRole.trim().toUpperCase();
        if (norm == 'OPERATOR') return UserRole.OPERATOR;
        if (norm == 'OWNER' || norm == 'ADMIN') return UserRole.SUPER_ADMIN;
      } catch (_) {
        // Fallback ke Firestore `users` jika VPS offline
      }
    }
    final fs = _tryFirestore();
    if (fs == null) return null;
    try {
      final doc = await fs.collection('users').doc(email.trim()).get();
      if (!doc.exists) return null;
      final roleStr = doc.data()?['role'] as String?;
      return roleStr != null ? UserRole.fromString(roleStr) : null;
    } catch (_) {
      return null;
    }
  }

  static Future<User> signIn(String email, String password, {String? serverTicket}) async {
    final auth = _tryAuth();
    if (auth == null) {
      throw Exception('Firebase belum terinisialisasi');
    }
    if (kIsWeb && (serverTicket == null || serverTicket.isEmpty)) {
      throw Exception('Akses web memerlukan tiket verifikasi server Cloudflare yang sah.');
    }
    final res = await auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = res.user;
    if (user == null) {
      throw Exception('Login gagal: Pengguna tidak ditemukan');
    }
    await setCurrentRole(determineRoleForEmail(email.trim()));
    return user;
  }

  /// Wajib lewat endpoint server `/api/auth/forgot-password` agar melewati proteksi 4 lapis
  /// (dilarang memanggil Firebase Client SDK `sendPasswordResetEmail` secara langsung).
  static Future<String> sendPasswordReset(
    String email, {
    String? turnstileToken,
  }) async {
    return VpsSyncClient.requestPasswordReset(
      email,
      turnstileToken: turnstileToken,
    );
  }

  static Future<void> signOut() async {
    testEmailOverride = null;
    currentCachedRole = UserRole.SUPER_ADMIN;
    try {
      await _tryAuth()?.signOut();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyRole);
    } catch (e) {
      catatGalat('keluar akun', e);
    }
  }
}
