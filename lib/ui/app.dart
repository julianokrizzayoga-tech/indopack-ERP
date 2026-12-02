// Pengendali app: database lokal, repository, akun & peran, status sinkron.
import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/catat_galat.dart';
import '../core/notif_terkirim.dart';
import 'notif_latar.dart';
import '../core/auth_manager.dart';
import '../core/backup_service.dart';
import '../core/firestore_sync_manager.dart';
import '../core/indopack_repository.dart';
import '../core/local_db.dart';
import '../core/mitra_rekening.dart';
import '../core/alert_service.dart';
import '../core/payment_methods.dart';
import '../core/pembayaran_server.dart';
import '../core/vps_sync_client.dart';
import '../core/pengaturan_lokal.dart';
import '../core/unified_storage_manager.dart';
import 'format.dart';
import 'kit.dart';
import 'notif_hp.dart';
import 'push_hp.dart';

/// Satu objek untuk seluruh app; layar mendengarkan lewat `ListenableBuilder(listenable: gk, ...)`.
final gk = Gk._();

class Gk extends ChangeNotifier {
  Gk._();

  late final AppDatabase db;
  late final IndopackRepository repo;
  late final LocalDb local;
  late final PaymentMethodStore rekening;
  late final MitraRekeningStore mitraRekening;
  late final IndopackAlertService alerts;
  late final PengaturanLokal setelan;
  bool ready = false;

  User? user;
  UserRole role = UserRole.SUPER_ADMIN;

  bool get loggedIn => user != null;
  String get email =>
      user?.email ?? FirebaseAuthManager.testEmailOverride ?? '';
  bool get isOwner => FirebaseAuthManager.isOwner(email);

  /// Operator melihat tampilan produksi saja (bar 3 tab, tanpa harga & uang).
  bool get isOperator => role == UserRole.OPERATOR && !isOwner;

  /// Owner & Admin melihat semua data dan laporan; keputusan (ACC, izin tanpa DP, tutup buku, staf) tetap Owner.
  bool get lihatSemua => !isOperator;
  String get namaPanggil {
    final n = user?.displayName;
    if (n != null && n.trim().isNotEmpty) return n.trim().split(' ').first;
    final e = email
        .split('@')
        .first
        .replaceAll(RegExp(r'[0-9._]+'), ' ')
        .trim();
    return e.isEmpty ? 'Admin' : '${e[0].toUpperCase()}${e.substring(1)}';
  }

  /// Teks besar (Pengaturan → Notifikasi & tampilan), dipasang di MaterialApp.builder.
  bool get teksBesar => ready && local.box.get('app_large_text') == true;

  /// Tema: 'sistem' (ikuti HP), 'terang', atau 'gelap' (Pengaturan → Notifikasi & tampilan).
  String get tema =>
      (ready ? local.box.get('app_tema') as String? : null) ?? 'sistem';
  void ubahTampilan() => notifyListeners();

  String get peranLabel => isOwner ? 'Owner' : role.displayName;

  // ── Status sinkron ──
  bool online = true;
  bool pendingWrites = false;
  DateTime? lastSync;
  StreamSubscription<dynamic>? _meta;
  StreamSubscription<User?>? _auth;
  Timer? _reconnectTimer;
  int _reconnectDelaySec = 10;

  @visibleForTesting
  int get reconnectDelaySec => _reconnectDelaySec;

  @visibleForTesting
  set reconnectDelaySec(int v) => _reconnectDelaySec = v;

  @visibleForTesting
  Timer? get reconnectTimer => _reconnectTimer;

  @visibleForTesting
  Stream<dynamic> Function()? koneksiStreamOverride;

  @visibleForTesting
  void watchConnectionForTesting({bool resetJeda = true}) =>
      _watchConnection(resetJeda: resetJeda);

  SyncState get syncState => _adaGagal
      ? SyncState.gagal
      : !online
      ? SyncState.offline
      : (pendingWrites ? SyncState.running : SyncState.ok);
  bool get _adaGagal =>
      daftarGalat.value.isNotEmpty || antreanKirimUlang.value.isNotEmpty;
  String get syncText => antreanKirimUlang.value.isNotEmpty
      ? '${antreanKirimUlang.value.length} data belum terkirim · lihat'
      : daftarGalat.value.isNotEmpty
      ? '${daftarGalat.value.length} gagal sinkron · lihat'
      : !online
      ? 'Offline · disimpan di HP'
      : pendingWrites
      ? 'Menyinkron…'
      : (lastSync == null ? 'Tersinkron' : 'Tersinkron ${jam(lastSync!)}');

  Future<void> init() async {
    daftarGalat.addListener(notifyListeners);
    antreanKirimUlang.addListener(notifyListeners);
    db = AppDatabase();
    local = await LocalDb.open(db);
    repo = IndopackRepository(db);
    await repo.ensureDefaultCategories();
    rekening = PaymentMethodStore(local.box)
      ..onChanged = () {
        repo.pembayaranStaging?.aturRekeningStaging(rekening.all);
        notifyListeners();
      };
    mitraRekening = MitraRekeningStore(local.box)..onChanged = notifyListeners;
    alerts = IndopackAlertService(repo);
    setelan = PengaturanLokal(local.box);
    local.onChanged = () {
      if (VpsSyncClient.enabled) {
        pendingWrites = true;
      } else {
        lastSync = DateTime.now();
      }
      notifyListeners();
      _jadwalJurnal();
      _cekNotif();
      if (user != null) unawaited(repo.unggahMutasiTertunda());
    };
    IndopackRepository.kodePerangkat = await _kodePerangkat();
    await NotifHp.init();
    try {
      _auth = FirebaseAuth.instance.authStateChanges().listen(_onAuth);
    } catch (_) {
      // Firebase tidak tersedia (mis. tes): app tetap jalan dengan data di HP.
    }
    ready = true;
    notifyListeners();
  }

  /// Untuk tes tampilan: database di folder sementara, tanpa Firebase.
  Future<void> initUntukTes(String path) async {
    db = AppDatabase();
    local = await LocalDb.open(db, path: path);
    repo = IndopackRepository(db);
    await repo.ensureDefaultCategories();
    rekening = PaymentMethodStore(local.box);
    mitraRekening = MitraRekeningStore(local.box);
    alerts = IndopackAlertService(repo);
    setelan = PengaturanLokal(local.box);
    ready = true;
  }

  Future<void> _onAuth(User? u) async {
    user = u;
    // Riwayat aktivitas: pelaku = akun login; log dari HP lain ikut masuk daftar log.
    repo.pelaku = u?.email;
    FirestoreSyncManager.logAktivitas = db.activityLogs;
    FirestoreSyncManager.batchStok = db.stockBatches;
    FirestoreSyncManager.terimaMutasi = repo.terimaMutasi;
    FirestoreSyncManager.terimaTautanTugas = repo.terimaTautanTugas;
    FirestoreSyncManager.terimaHargaKhusus = repo.terimaHargaKhusus;
    FirestoreSyncManager.saatReset = db.hapusDataUji;
    if (u != null) {
      if (VpsSyncClient.enabled) {
        online = false;
        pendingWrites = true;
        notifyListeners();
      }
      // Peran selalu dari daftar email (bukan cache HP), jadi ganti peran cukup ubah daftar.
      // Ditentukan sebelum menunggu apa pun, lalu dari daftar staf di HP, lalu dari awan: tanpa ini HP operator
      // sempat tampil sebagai Admin (harga & uang terlihat) selama daftar staf dimuat.
      role = FirebaseAuthManager.determineRoleForEmail(u.email ?? '');
      await FirebaseAuthManager.muatStafLokal();
      role = FirebaseAuthManager.determineRoleForEmail(u.email ?? '');
      await FirebaseAuthManager.muatStaf();
      role = FirebaseAuthManager.determineRoleForEmail(u.email ?? '');
      if (VpsSyncClient.enabled) {
        await rekening.syncFromVps();
        pasangPembayaranServer(
          repo,
          box: local.box,
          uid: u.uid,
          token: () async => await u.getIdToken() ?? '',
          simpanLokal: local.flush,
          rekening: rekening.all,
          api: Uri.parse(VpsSyncClient.baseUrl),
        );
      }
      await FirestoreSyncManager.startRealtimeSync(db.store);
      unawaited(repo.unggahBatchTertunda());
      unawaited(repo.unggahDataLokal());
      rekening.startSync();
      mitraRekening.startSync();
      _watchConnection();
      _jadwalJurnal();
      _unggahTertunda();
      _jadwalBackupOtomatis();
      _cekNotif();
      unawaited(PushHp.daftar(u.email ?? ''));
      unawaited(NotifLatar.daftar());
    } else {
      repo.pembayaranStaging = null;
      await FirestoreSyncManager.stopRealtimeSync();
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      _reconnectDelaySec = 10;
      await _meta?.cancel();
      _meta = null;
    }
    notifyListeners();
  }

  Timer? _notifTimer;

  /// Cek peringatan setelah data berubah (dikumpulkan 5 detik), kirim ke HP, susun ulang pengingat terjadwal.
  void _cekNotif() {
    if (!loggedIn) return;
    _notifTimer?.cancel();
    _notifTimer = Timer(const Duration(seconds: 5), () async {
      try {
        await alerts.scanAlerts(isOwner: isOwner, isOperator: isOperator);
        final saklar = NotifHp.saklarDari(local.box);
        await simpanSaklarNotif(saklar);
        await NotifHp.kirim(alerts.alerts, saklar);
        await NotifHp.jadwalkan(repo, local.box, isOperator: isOperator);
      } catch (e) {
        debugPrint('Cek notifikasi gagal: $e');
      }
    });
  }

  Timer? _jurnalTimer;
  bool _posting = false;

  /// Sama dengan PencatatJurnal.kt: hanya HP Owner yang punya riwayat mutasi stok yang membuat jurnal;
  /// HP lain menerima jurnal hasil sinkron. Dikumpulkan 3 detik supaya tidak berulang.
  void _jadwalJurnal() {
    if (!isOwner) return;
    // Satu HP pembukuan saja yang memposting jurnal (seperti satu server Odoo), supaya dua HP Owner tidak dobel.
    final hp = db.store.companyProfile?.perangkatJurnal ?? '';
    if (hp.isNotEmpty && hp != IndopackRepository.kodePerangkat) return;
    // HP yang belum punya riwayat mutasi tidak mengambil peran pembukuan (datanya mungkin belum tersinkron).
    // HP pembukuan yang sudah ditetapkan tetap memposting walau tanpa mutasi stok (dulu jurnal kas ikut berhenti).
    if (hp.isEmpty && db.stockMovements.isEmpty) return;
    if (hp.isEmpty) unawaited(repo.jadikanHpPembukuan());
    _jurnalTimer?.cancel();
    _jurnalTimer = Timer(const Duration(seconds: 3), () async {
      if (_posting) return;
      _posting = true;
      try {
        await repo.keluarkanStokTerkirim();
        await repo.postingJurnal();
      } catch (e) {
        debugPrint('Posting jurnal gagal: $e');
      } finally {
        _posting = false;
      }
    });
  }

  void _jadwalBackupOtomatis() {
    if (!isOwner) return;
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final lastRun = local.box.get('last_auto_backup_date') as String?;
    if (lastRun == today) return;

    // Tanpa syarat jam: dulu hanya jalan bila app dibuka di atas jam 22, jadi sering tidak pernah jalan.
    if (setelan.autoBackupDaily) {
      Timer.run(() async {
        try {
          final zip = BackupData.buatZip(local);
          if (setelan.backupCloudEnabled) {
            final tanggal = await BackupCloud.unggah(zip);
            await setelan.simpanLastBackup(
              'Terakhir $tanggal · ${(zip.length / (1024 * 1024)).toStringAsFixed(1)} MB',
            );
          }
          await local.box.put('last_auto_backup_date', today);
        } catch (e) {
          catatGalat('backup otomatis', e);
        }
      });
    }
  }

  /// Foto bukti yang diambil saat offline diunggah begitu online lagi; path lokal di record diganti URL.
  Future<void> _unggahTertunda() async {
    if (!ready || user == null) return;
    await VpsSyncClient.flushOutbox();
    if (antreanKirimUlang.value.isNotEmpty) await local.kirimUlang();
    try {
      final n = await UnifiedStorageManager.processPendingUploads(
        repo,
        localDb: local,
      );
      if (n > 0) await local.flush();
    } catch (e) {
      debugPrint('Unggah foto tertunda gagal: $e');
    }
  }

  void _watchConnection({bool resetJeda = true}) {
    if (VpsSyncClient.enabled && koneksiStreamOverride == null) {
      _watchVpsConnection(resetJeda: resetJeda);
      return;
    }
    if (resetJeda) _reconnectDelaySec = 10;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _meta?.cancel();
    final Stream<dynamic> stream = koneksiStreamOverride != null
        ? koneksiStreamOverride!()
        : FirebaseFirestore.instance
              .collection('system')
              .doc('meta')
              .snapshots(includeMetadataChanges: true);

    _meta = stream.listen(
      (dynamic s) {
        _reconnectDelaySec = 10;
        bool isFromCache = false;
        bool hasPendingWrites = false;
        if (s is DocumentSnapshot) {
          isFromCache = s.metadata.isFromCache;
          hasPendingWrites = s.metadata.hasPendingWrites;
        }
        final baruOnline = !isFromCache && !online;
        online = !isFromCache;
        if (baruOnline) _unggahTertunda();
        pendingWrites = hasPendingWrites;
        if (online) lastSync = DateTime.now();
        notifyListeners();
      },
      onError: (Object e) {
        catatGalat('dengar status sinkron', e);
        online = false;
        notifyListeners();
        _meta?.cancel();
        _meta = null;
        _reconnectTimer?.cancel();
        final jeda = _reconnectDelaySec;
        _reconnectDelaySec = math.min(60, _reconnectDelaySec * 2);
        _reconnectTimer = Timer(Duration(seconds: jeda), () {
          _reconnectTimer = null;
          if (loggedIn || koneksiStreamOverride != null) {
            _watchConnection(resetJeda: false);
          }
        });
      },
    );
  }

  void _watchVpsConnection({bool resetJeda = true}) {
    if (resetJeda) _reconnectDelaySec = 10;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    unawaited(_cekKoneksiVps());
  }

  Future<void> _cekKoneksiVps() async {
    final sebelumnyaOnline = online;
    var jedaReconnect = 30;
    try {
      await VpsSyncClient.probeConnection();
      if (!FirestoreSyncManager.isListening &&
          VpsSyncClient.connectionProbeRunner == null) {
        await FirestoreSyncManager.startRealtimeSync(db.store);
      } else if (!sebelumnyaOnline &&
          VpsSyncClient.connectionProbeRunner == null) {
        await FirestoreSyncManager.pullFromVps(db.store);
      }
      if (VpsSyncClient.connectionProbeRunner == null &&
          !FirestoreSyncManager.vpsSnapshotReady) {
        throw StateError('Snapshot data VPS belum berhasil disinkronkan.');
      }
      online = true;
      _reconnectDelaySec = 10;
      final terkirim = await VpsSyncClient.flushOutbox();
      pendingWrites =
          VpsSyncClient.readOutbox().isNotEmpty ||
          antreanKirimUlang.value.isNotEmpty;
      if (terkirim > 0) lastSync = DateTime.now();
      if (!sebelumnyaOnline) unawaited(_unggahTertunda());
    } catch (_) {
      online = false;
      pendingWrites =
          VpsSyncClient.readOutbox().isNotEmpty ||
          antreanKirimUlang.value.isNotEmpty;
      jedaReconnect = _reconnectDelaySec;
      _reconnectDelaySec = math.min(60, _reconnectDelaySec * 2);
    } finally {
      notifyListeners();
      if (user != null) {
        final jeda = online ? 30 : jedaReconnect;
        _reconnectTimer = Timer(Duration(seconds: jeda), () {
          _reconnectTimer = null;
          if (user != null) unawaited(_cekKoneksiVps());
        });
      }
    }
  }

  /// Masuk dengan akun yang sama dengan app Kotlin. Mengembalikan pesan galat, atau null bila berhasil.
  Future<String?> signIn(String email, String password, {String? serverTicket}) async {
    try {
      await FirebaseAuthManager.signIn(email, password, serverTicket: serverTicket);
      return null;
    } on FirebaseAuthException catch (e) {
      return switch (e.code) {
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' => 'Email atau kata sandi salah.',
        'network-request-failed' =>
          'Tidak ada internet. Login pertama kali butuh koneksi.',
        'too-many-requests' =>
          'Terlalu banyak percobaan. Coba lagi beberapa menit lagi.',
        _ => 'Login gagal (${e.code}).',
      };
    } catch (e) {
      return 'Login gagal: $e';
    }
  }

  Future<void> signOut() async {
    await local.flush();
    await PushHp.lepas();
    await NotifLatar.batal();
    await FirebaseAuthManager.signOut();
    // Penolakan server saat keluar akun bukan kegagalan data.
    bersihkanGalat();
  }

  /// Jalankan aksi repository: tangani galat jadi pesan, simpan & sinkron, lalu gambar ulang.
  Future<T?> act<T>(
    BuildContext context,
    Future<T> Function(IndopackRepository r) f, {
    String? done,
  }) async {
    try {
      final r = await f(repo);
      await local.flush();
      if (done != null && context.mounted) toast(context, done);
      return r;
    } catch (e) {
      if (context.mounted) toast(context, pesanGalat(e));
      return null;
    } finally {
      notifyListeners();
    }
  }

  static Future<String> _kodePerangkat() async {
    try {
      final p = await SharedPreferences.getInstance();
      final ada = p.getString('kode_hp');
      if (ada != null) return ada;
      const huruf = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
      final r = math.Random.secure();
      final baru = String.fromCharCodes(
        List.generate(2, (_) => huruf.codeUnitAt(r.nextInt(huruf.length))),
      );
      await p.setString('kode_hp', baru);
      return baru;
    } catch (_) {
      return 'XX';
    }
  }

  @override
  void dispose() {
    _auth?.cancel();
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _meta?.cancel();
    _meta = null;
    super.dispose();
  }
}

/// Pesan galat yang bisa dibaca admin (tanpa "Exception:" / "Bad state:").
String pesanGalat(Object e) => e.toString().replaceFirst(
  RegExp(
    r'^(Exception|Bad state|StateError|ArgumentError|Invalid argument\(s\)):\s*',
  ),
  '',
);
