// Notifikasi ke HP (pengganti IndopackAlertWorker.kt): peringatan saat data berubah + pengingat terjadwal
// jatuh tempo (H-1 & hari H 08.00) dan ringkasan harian 17.00 yang tetap muncul walau app ditutup.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hive_ce/hive.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/akuntansi.dart' show normalTanggal;
import '../core/alert_service.dart';
import '../core/indopack_repository.dart';
import '../core/notif_terkirim.dart';
import 'format.dart';
import 'nav.dart';

class NotifHp {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _siap = false;
  static const _idRingkasan = 4999, _idJadwalAwal = 5000, _maksJadwal = 60;

  static const _kanal = AndroidNotificationDetails(
    'indopack_alert',
    'Peringatan Indopack Lestari',
    channelDescription: 'Jatuh tempo, pembayaran, persetujuan, stok, produksi',
    importance: Importance.high,
    priority: Priority.high,
    // Ikon kecil wajib putih (aturan Android); warna merah Indopack + logo berwarna di samping teks, seperti app lama.
    color: Color(0xFFB61722),
    largeIcon: DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
  );

  /// [mintaIzin] false di pekerja latar: tidak ada layar untuk menampilkan dialog izin.
  static Future<void> init({bool mintaIzin = true}) async {
    // Versi web: tidak ada notifikasi lokal/terjadwal (plugin hanya Android/iOS).
    if (kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      // shortcut: zona tetap WIB (gudang di Tangerang); pakai zona HP bila ada staf di WITA/WIT.
      tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
      await _p.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_notif')),
        onDidReceiveNotificationResponse: (r) {
          final ctx = kunciNavigasi.currentContext;
          if (ctx != null && (r.payload ?? '').isNotEmpty) bukaRute(ctx, r.payload!);
        },
      );
      if (mintaIzin) await _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
      _siap = true;
    } catch (e) {
      debugPrint('Notifikasi HP tidak tersedia: $e');
    }
  }

  /// Notifikasi push yang datang saat app terbuka.
  static Future<void> tampil(String judul, String isi, String? rute) async {
    if (!_siap) return;
    await _p.show(id: judul.hashCode & 0x0fffffff, title: judul, body: isi, notificationDetails: const NotificationDetails(android: _kanal), payload: rute);
  }

  static Map<String, bool> saklarDari(Box<dynamic> box) => {for (final k in JenisAlert.bawaan.keys) k: (box.get(k) as bool?) ?? JenisAlert.bawaan[k]!};

  /// Kirim peringatan baru (sekali per id per hari) sesuai saklar di pengaturan.
  static Future<void> kirim(List<AlertNotification> alerts, Map<String, bool> saklar) async {
    if (!_siap) return;
    for (final a in await ambilNotifBaru(alerts, saklar, isoTgl(DateTime.now()))) {
      await _p.show(id: a.id.hashCode & 0x0fffffff, title: a.title, body: a.body, notificationDetails: const NotificationDetails(android: _kanal), payload: a.route);
    }
  }

  /// Susun ulang pengingat terjadwal: hutang & piutang jatuh tempo (H-1 dan hari H jam 08.00) + ringkasan 17.00.
  static Future<void> jadwalkan(IndopackRepository repo, Box<dynamic> box, {bool isOperator = false}) async {
    if (!_siap) return;
    final lama = (box.get('notif_jadwal_ids') as List?)?.cast<int>() ?? const <int>[];
    for (final id in lama) {
      await _p.cancel(id: id);
    }
    await _p.cancel(id: _idRingkasan);
    // Semua pengingat terjadwal memuat uang; Operator tidak menerimanya, jadwal lama di HP-nya ikut batal.
    if (isOperator) {
      await box.put('notif_jadwal_ids', <int>[]);
      return;
    }
    final saklar = saklarDari(box);
    final now = tz.TZDateTime.now(tz.local);
    final ids = <int>[];

    Future<void> jadwal(DateTime hari, String judul, String isi, String rute) async {
      if (ids.length >= _maksJadwal) return;
      final waktu = tz.TZDateTime(tz.local, hari.year, hari.month, hari.day, 8);
      if (!waktu.isAfter(now)) return;
      final id = _idJadwalAwal + ids.length;
      await _p.zonedSchedule(
        id: id,
        scheduledDate: waktu,
        notificationDetails: const NotificationDetails(android: _kanal),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: judul,
        body: isi,
        payload: rute,
      );
      ids.add(id);
    }

    if (saklar[JenisAlert.jatuhTempo]!) {
      for (final h in repo.db.store.hutangPiutangs.values.where((h) => h.status == 'Belum Lunas' && (h.jatuhTempo ?? '').isNotEmpty)) {
        final jt = parseTgl(normalTanggal(h.jatuhTempo!));
        if (jt == null) continue;
        final jenis = h.tipe == 'HUTANG' ? 'Hutang' : 'Piutang';
        await jadwal(jt.subtract(const Duration(days: 1)), '$jenis jatuh tempo besok', '${h.pihak} · ${rp(h.nominal)}', 'hutang_piutang');
        await jadwal(jt, '$jenis jatuh tempo hari ini', '${h.pihak} · ${rp(h.nominal)}', 'hutang_piutang');
      }
      for (final i in repo.db.store.invoices.values.where((i) => i.dueDate != null && i.remainingAmount > 0.5 && i.statusPesanan.toLowerCase() != 'batal')) {
        final jt = DateTime.fromMillisecondsSinceEpoch(i.dueDate!);
        await jadwal(jt.subtract(const Duration(days: 1)), 'Tagihan customer jatuh tempo besok', '${i.nomorInvoice} · sisa ${rp(i.remainingAmount)}', 'umur_piutang');
        await jadwal(jt, 'Tagihan customer jatuh tempo hari ini', '${i.nomorInvoice} · sisa ${rp(i.remainingAmount)}', 'umur_piutang');
      }
    }
    await box.put('notif_jadwal_ids', ids);

    if ((box.get('notif_harian') as bool?) ?? false) {
      var jam17 = tz.TZDateTime(tz.local, now.year, now.month, now.day, 17);
      if (!jam17.isAfter(now)) jam17 = jam17.add(const Duration(days: 1));
      final hari = isoTgl(jam17);
      final aktif = repo.db.store.invoices.values.where((i) => i.statusApproval == 'Disetujui' && i.tanggalKirim == null && i.statusPesanan.toLowerCase() != 'batal').length;
      final tugas = repo.db.store.productionTasks.values.where((t) => t.status != 'Selesai').length;
      final masuk = repo.db.store.cashflowTransactions.values.where((t) => t.tipe == 'MASUK' && normalTanggal(t.tanggal) == hari).fold(0.0, (a, t) => a + t.nominal);
      await _p.zonedSchedule(
        id: _idRingkasan,
        scheduledDate: jam17,
        notificationDetails: const NotificationDetails(android: _kanal),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Ringkasan hari ini',
        body: '$aktif pesanan belum dikirim · $tugas tugas produksi · kas masuk ${rp(masuk)}',
      );
    }
  }
}
