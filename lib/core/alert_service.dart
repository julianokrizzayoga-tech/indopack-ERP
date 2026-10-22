import 'package:flutter/foundation.dart';
import 'indopack_repository.dart';

class AlertNotification {
  const AlertNotification({
    required this.id,
    required this.title,
    required this.body,
    this.isUrgent = false,
    this.route,
    required this.timestamp,
  });

  final String id;
  final String title;
  final String body;
  final bool isUrgent;
  final String? route;
  final DateTime timestamp;
}

class IndopackAlertService extends ChangeNotifier {
  IndopackAlertService(this._repo);

  final IndopackRepository _repo;
  final List<AlertNotification> _activeAlerts = [];

  List<AlertNotification> get alerts => List.unmodifiable(_activeAlerts);
  int get unreadCount => _activeAlerts.length;

  /// Memindai seluruh kondisi sistem untuk menghasilkan daftar peringatan aktif
  Future<void> scanAlerts({bool isOwner = false}) async {
    _activeAlerts.clear();
    final now = DateTime.now();
    final todayIso = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    // 1. Cek Tugas Produksi: Deadline mendekati atau telat
    final activeTasks = _repo.getActiveProductionTasks();
    final overdueTasks = activeTasks.where((t) {
      if (t.deadlineTanggal.isEmpty) return false;
      return t.deadlineTanggal.compareTo(todayIso) < 0;
    }).toList();

    if (overdueTasks.isNotEmpty) {
      _activeAlerts.add(AlertNotification(
        id: 'prod_overdue',
        title: '⚠️ PRODUKSI MELEWATI DEADLINE!',
        body: '${overdueTasks.length} tugas produksi belum selesai dan melewati tanggal target.',
        isUrgent: true,
        route: 'production',
        timestamp: now,
      ));
    }

    final todayTasks = activeTasks.where((t) => t.deadlineTanggal == todayIso).toList();
    if (todayTasks.isNotEmpty) {
      _activeAlerts.add(AlertNotification(
        id: 'prod_today',
        title: '⚡ Jadwal Produksi Hari Ini (${todayTasks.length} Tugas)',
        body: '${todayTasks.take(2).map((t) => "${t.namaBarang} (${t.qtyTarget} Pcs)").join(", ")} dijadwalkan selesai hari ini.',
        isUrgent: false,
        route: 'production',
        timestamp: now,
      ));
    }

    // 2. Cek Stok Menipis & Habis
    final lowStock = _repo.db.store.products.values
        .where((p) => !p.isArchived && p.stockQty < p.reorderPoint)
        .toList();
    if (lowStock.isNotEmpty) {
      final habis = lowStock.where((p) => p.stockQty <= 0).length;
      _activeAlerts.add(AlertNotification(
        id: 'stock_low',
        title: habis > 0 ? '⚠️ PERHATIAN: $habis Barang Habis!' : '📦 Stok Gudang Menipis',
        body: 'Ada ${lowStock.length} barang di bawah batas reorder. Periksa stok untuk restock.',
        isUrgent: habis > 0,
        route: 'stock',
        timestamp: now,
      ));
    }

    // 3. Cek Pengiriman Hari Ini
    final activeInvoices = _repo.getAllInvoices().where((i) =>
        i.statusPesanan != 'Selesai' &&
        i.statusPesanan != 'Batal' &&
        i.statusPesanan != 'Dibatalkan' &&
        (i.deadlineTanggal ?? '').isNotEmpty).toList();

    final todayShipments = activeInvoices.where((i) => i.deadlineTanggal == todayIso).toList();
    if (todayShipments.isNotEmpty) {
      _activeAlerts.add(AlertNotification(
        id: 'shipment_today',
        title: '🚨 PENGIRIMAN HARI INI (${todayShipments.length} Pesanan)',
        body: 'Invoice ${todayShipments.take(2).map((i) => i.nomorInvoice).join(", ")} harus dikirim hari ini.',
        isUrgent: true,
        route: 'surat_jalan',
        timestamp: now,
      ));
    }

    // 4. Hutang Piutang Jatuh Tempo
    final jt = await _repo.ringkasanJatuhTempo();
    if (jt.piutangJumlah > 0) {
      _activeAlerts.add(AlertNotification(
        id: 'piutang_overdue',
        title: '⏳ Piutang Lewat Jatuh Tempo (${jt.piutangJumlah} Tagihan)',
        body: 'Ada ${jt.piutangJumlah} piutang customer yang telah melewati batas jatuh tempo.',
        isUrgent: true,
        route: 'umur_piutang',
        timestamp: now,
      ));
    }

    // 5. Permintaan Persetujuan (Hanya Owner)
    if (isOwner) {
      final approvals = _repo.db.store.invoices.values.where((i) => i.statusApproval == 'Menunggu Persetujuan').length +
          _repo.db.store.cashflowTransactions.values.where((t) => t.statusApproval == 'Menunggu Persetujuan').length;
      if (approvals > 0) {
        _activeAlerts.add(AlertNotification(
          id: 'owner_approvals',
          title: '🔐 Permintaan Persetujuan ($approvals Menunggu)',
          body: 'Ada $approvals invoice/kas perlu persetujuan Owner (margin/MOQ/biaya).',
          isUrgent: true,
          route: 'approvals',
          timestamp: now,
        ));
      }
    }

    notifyListeners();
  }
}

