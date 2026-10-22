// FirebaseAuthManager (Flutter) — 1:1 dengan com.gudangku.admin.auth.FirebaseAuthManager di Kotlin.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum UserRole {
  // ignore: constant_identifier_names
  SUPER_ADMIN(
    'Super Admin',
    'Akses penuh seluruh sistem: omset, kas, stok, SPK, approval, dan invoice',
  ),
  // ignore: constant_identifier_names
  OPERATOR(
    'Operator',
    'Akses operasional stok gudang, schedule SPK produksi, dan invoice',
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
  static const Set<String> ownerEmails = {
    'andrisyah484@gmail.com',
    'julianokrizzayoga@gmail.com',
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

  static UserRole determineRoleForEmail(String email) {
    final clean = email.trim().toLowerCase();
    if (clean.contains('operator') ||
        clean.contains('gudang') ||
        clean.contains('staff') ||
        clean.contains('produksi')) {
      return UserRole.OPERATOR;
    }
    if (clean.contains('akuntan') ||
        clean.contains('finance') ||
        clean.contains('keuangan') ||
        clean.contains('kasir') ||
        clean.contains('accounting')) {
      return UserRole.AKUNTAN;
    }
    return UserRole.SUPER_ADMIN;
  }

  static Future<UserRole> getCurrentRole() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final roleStr = prefs.getString(_keyRole);
      if (roleStr != null) {
        currentCachedRole = UserRole.fromString(roleStr);
        return currentCachedRole;
      }
      await prefs.setString(_keyRole, UserRole.SUPER_ADMIN.name);
    } catch (_) {}
    currentCachedRole = UserRole.SUPER_ADMIN;
    return currentCachedRole;
  }

  static Future<void> resetRoleToSuperAdmin() async {
    currentCachedRole = UserRole.SUPER_ADMIN;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyRole, UserRole.SUPER_ADMIN.name);
    } catch (_) {}
  }

  static Future<void> setCurrentRole(UserRole role) async {
    currentCachedRole = role;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyRole, role.name);
    } catch (_) {}

    final email = getCurrentUserEmail();
    if (email.isNotEmpty && email != 'Guest') {
      final fs = _tryFirestore();
      if (fs != null) {
        try {
          await fs.collection('users').doc(email).set(
            {
              'email': email,
              'role': role.name,
              'updatedAt': DateTime.now().millisecondsSinceEpoch,
            },
            SetOptions(merge: true),
          );
        } catch (_) {}
      }
    }
  }

  static Future<UserRole?> fetchRoleFromFirestore(String email) async {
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

  static Future<User> signIn(String email, String password) async {
    final auth = _tryAuth();
    if (auth == null) {
      throw Exception('Firebase belum terinisialisasi');
    }
    final res = await auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = res.user;
    if (user == null) {
      throw Exception('Login gagal: Pengguna tidak ditemukan');
    }
    final remoteRole = await fetchRoleFromFirestore(email.trim());
    await setCurrentRole(remoteRole ?? determineRoleForEmail(email.trim()));
    return user;
  }

  static Future<void> sendPasswordReset(String email) async {
    final auth = _tryAuth();
    if (auth == null) {
      throw Exception('Firebase belum terinisialisasi');
    }
    await auth.sendPasswordResetEmail(email: email.trim());
  }

  static Future<void> signOut() async {
    testEmailOverride = null;
    currentCachedRole = UserRole.SUPER_ADMIN;
    try {
      await _tryAuth()?.signOut();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyRole);
    } catch (_) {}
  }
}
