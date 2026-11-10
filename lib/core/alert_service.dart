import 'package:flutter/foundation.dart';

import 'akuntansi.dart' show normalTanggal;
import 'entities.dart';
import 'indopack_repository.dart';

/// Jenis peringatan = kunci saklar di Pengaturan → Notifikasi & tampilan.
class JenisAlert {
  static const jatuhTempo = 'notif_jatuh_tempo';
  static const dp = 'notif_dp';
  static const approval = 'notif_approval';
  static const stok = 'notif_stok';
  static const telat = 'notif_telat';

  /// Nilai bawaan bila belum pernah diatur (sama dengan layar pengaturan).
  static const bawaan = {jatuhTempo: true, dp: true, approval: true, stok: true, telat: true};
}

class AlertNotification {
  const AlertNotification({
    required this.id,
    required this.jenis,
    required this.title,
    required this.body,
    this.isUrgent = false,
    this.route,
    required this.timestamp,
  });

  final String id;
  final String jenis;
  final String title;
  final String body;
  final bool isUrgent;
  final String? route;
  final DateTime timestamp;
}

/// Peringatan yang dikirim ke HP: hanya jenis yang saklarnya hidup, dan tiap id sekali per hari.
List<AlertNotification> pilihUntukHp(List<AlertNotification> alerts, Map<String, bool> saklar, Set<String> sudahHariIni) => alerts
    .where((a) => (saklar[a.jenis] ?? JenisAlert.bawaan[a.jenis] ?? true) && !sudahHariIni.contains(a.id))
    .toList();

/// Pemeriksaan kondisi seperti IndopackAlertWorker.kt (deadline produksi, stok, pengiriman, piutang, persetujuan) + DP masuk.
class IndopackAlertService extends ChangeNotifier {
  IndopackAlertService(this._repo);

  final IndopackRepository _repo;
  final List<AlertNotification> _activeAlerts = [];

  List<AlertNotification> get alerts => List.unmodifiable(_activeAlerts);
  int get unreadCount => _activeAlerts.length;

  Future<void> scanAlerts({bool isOwner = false, bool isOperator = false, DateTime? sekarang}) async {
    _activeAlerts.clear();
    final now = sekarang ?? DateTime.now();
    final todayIso = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    // deadlineTanggal disimpan dd/MM/yyyy (sama dengan Kotlin); bandingkan dalam bentuk ISO.
    String iso(String? t) => normalTanggal(t ?? '');

    // 1. Tugas produksi: lewat deadline / deadline hari ini (memakai batas produksi = deadline − hari kirim, hari kerja)
    final aturan = _repo.aturanJadwal(_repo.db.store.companyProfile);
    final activeTasks = _repo.getActiveProductionTasks();
    String tglIso(DateTime dt) => '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

    final overdueTasks = <ProductionTaskEntity>[];
    final todayTasks = <ProductionTaskEntity>[];

    for (final t in activeTasks) {
      final batas = _repo.batasProduksi(t, aturan);
      if (batas == null) continue;
      final batasIso = tglIso(batas);
      if (batasIso.compareTo(todayIso) < 0) {
        overdueTasks.add(t);
      } else if (batasIso == todayIso) {
        todayTasks.add(t);
      }
    }
    if (overdueTasks.isNotEmpty) {
      _activeAlerts.add(AlertNotification(
        id: 'prod_overdue',
        jenis: JenisAlert.telat,
        title: '⚠️ PRODUKSI MELEWATI DEADLINE!',
        body: '${overdueTasks.length} tugas produksi belum selesai dan melewati tanggal target.',
        isUrgent: true,
        route: 'production',
        timestamp: now,
      ));
    }
    if (todayTasks.isNotEmpty) {
      _activeAlerts.add(AlertNotification(
        id: 'prod_today',
        jenis: JenisAlert.telat,
        title: '⚡ Jadwal Produksi Hari Ini (${todayTasks.length} Task)',
        body: '${todayTasks.take(2).map((t) => '${t.namaBarang} (${t.qtyTarget} Pcs)').join(', ')}${todayTasks.length > 2 ? ' +${todayTasks.length - 2} task lain' : ''} dijadwalkan selesai hari ini. Periksa antrean mesin!',
        route: 'production',
        timestamp: now,
      ));
    }

    // Operator hanya menerima urusan produksi: stok, kiriman, dan uang bukan haknya.
    if (isOperator) {
      notifyListeners();
      return;
    }

    // 2. Stok menipis & habis
    final lowStock = _repo.db.store.products.values.where((p) => !p.isArchived && p.stockQty < p.reorderPoint).toList();
    if (lowStock.isNotEmpty) {
      final habis = lowStock.where((p) => p.stockQty <= 0).length;
      _activeAlerts.add(AlertNotification(
        id: 'stock_low',
        jenis: JenisAlert.stok,
        title: habis > 0 ? '⚠️ PERHATIAN: $habis Barang Habis!' : '📦 Stok Gudang Menipis',
        body: 'Ada ${lowStock.length} item mendekati atau di bawah batas reorder. Periksa stok untuk restock.',
        isUrgent: habis > 0,
        route: 'stock',
        timestamp: now,
      ));
    }

    // 3. Pengiriman (deadline pesanan) hari ini
    final todayShipments = _repo.getAllInvoices().where((i) {
      final st = i.statusPesanan.toLowerCase();
      return st != 'selesai' && st != 'batal' && st != 'dibatalkan' && st != 'lunas' && i.tanggalKirim == null && iso(i.deadlineTanggal) == todayIso;
    }).toList();
    if (todayShipments.isNotEmpty) {
      _activeAlerts.add(AlertNotification(
        id: 'shipment_today',
        jenis: JenisAlert.telat,
        title: '🚨 PENGIRIMAN HARI INI (${todayShipments.length} Pesanan)',
        body: 'Invoice ${todayShipments.take(2).map((i) => i.nomorInvoice).join(', ')}${todayShipments.length > 2 ? ' (+${todayShipments.length - 2} pesanan lain)' : ''} harus dikirim hari ini. Pastikan barang siap dan resi/surat jalan terbit!',
        isUrgent: true,
        route: 'surat_jalan',
        timestamp: now,
      ));
    }

    // 4. Hutang & piutang jatuh tempo
    final jt = await _repo.ringkasanJatuhTempo(todayIso);
    if (jt.piutangJumlah > 0) {
      _activeAlerts.add(AlertNotification(
        id: 'piutang_overdue',
        jenis: JenisAlert.jatuhTempo,
        title: '📌 Piutang lewat jatuh tempo (${jt.piutangJumlah})',
        body: 'Ada ${jt.piutangJumlah} piutang customer yang sudah jatuh tempo.',
        isUrgent: true,
        route: 'umur_piutang',
        timestamp: now,
      ));
    }
    if (jt.hutangJumlah > 0) {
      _activeAlerts.add(AlertNotification(
        id: 'hutang_jatuh_tempo',
        jenis: JenisAlert.jatuhTempo,
        title: '💸 Utang jatuh tempo (${jt.hutangJumlah})',
        body: 'Ada ${jt.hutangJumlah} hutang supplier jatuh tempo dalam 2 hari.',
        isUrgent: true,
        route: 'hutang_piutang',
        timestamp: now,
      ));
    }

    final fakturTelat = _repo.db.store.hutangPiutangs.values
        .where((h) => h.statusFaktur == 'MENUNGGU' && h.status == 'Belum Lunas' && (h.perkiraanFaktur ?? '').isNotEmpty && iso(h.perkiraanFaktur).compareTo(todayIso) <= 0)
        .length;
    if (fakturTelat > 0) {
      _activeAlerts.add(AlertNotification(
        id: 'faktur_telat_$fakturTelat',
        jenis: JenisAlert.jatuhTempo,
        title: 'Faktur supplier belum datang ($fakturTelat)',
        body: 'Ada $fakturTelat faktur yang sudah lewat tanggal perkiraan. Hubungi supplier.',
        route: 'hutang_piutang',
        timestamp: now,
      ));
    }

    // 5. DP / pembayaran masuk hari ini (satu notifikasi per pembayaran)
    for (final p in _repo.db.store.payments.values) {
      if (p.metode == 'Kredit Retur' || iso(p.tanggal) != todayIso) continue;
      final inv = _repo.db.store.invoices[p.invoiceId];
      _activeAlerts.add(AlertNotification(
        id: 'bayar_${p.id}',
        jenis: JenisAlert.dp,
        title: p.id.endsWith('-DP') ? 'DP masuk' : 'Pembayaran masuk',
        body: '${inv?.nomorInvoice ?? p.invoiceId} · Rp ${p.jumlah.round()}',
        route: inv == null ? null : 'order:${inv.id}',
        timestamp: now,
      ));
    }

    // 6. Permintaan persetujuan (hanya Owner); id ikut jumlah supaya permintaan baru memicu notifikasi lagi
    if (isOwner) {
      final approvals = _repo.db.store.invoices.values.where((i) => i.statusApproval == 'Menunggu Persetujuan').length +
          _repo.db.store.cashflowTransactions.values.where((t) => t.statusApproval == 'Menunggu Persetujuan').length;
      if (approvals > 0) {
        _activeAlerts.add(AlertNotification(
          id: 'owner_approvals_$approvals',
          jenis: JenisAlert.approval,
          title: 'Persetujuan ($approvals menunggu)',
          body: 'Ada $approvals invoice/kas yang perlu persetujuan Owner.',
          isUrgent: true,
          route: 'approvals',
          timestamp: now,
        ));
      }
    }

    notifyListeners();
  }
}
