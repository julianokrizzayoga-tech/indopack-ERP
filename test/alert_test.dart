import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/alert_service.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('deadline dd/MM/yyyy dikenali: hari ini dan lewat deadline', () async {
    final r = IndopackRepository(AppDatabase());
    r.db.store.productionTasks['T-1'] = const ProductionTaskEntity(id: 'T-1', nomorTask: 'PRD-1', kodeBarang: 'K', namaBarang: 'Cup', qtyTarget: 100, deadlineTanggal: '22/10/2026');
    r.db.store.productionTasks['T-2'] = const ProductionTaskEntity(id: 'T-2', nomorTask: 'PRD-2', kodeBarang: 'K', namaBarang: 'Cup', qtyTarget: 100, deadlineTanggal: '20/10/2026');
    final s = IndopackAlertService(r);
    await s.scanAlerts(sekarang: DateTime(2026, 10, 22, 9));
    final ids = s.alerts.map((a) => a.id).toSet();
    expect(ids, containsAll(['prod_today', 'prod_overdue']));
  });

  test('DP masuk hari ini jadi notifikasi; persetujuan hanya untuk Owner', () async {
    final r = IndopackRepository(AppDatabase());
    r.db.store.payments['PAY-I1-DP'] = const PaymentEntity(id: 'PAY-I1-DP', invoiceId: 'I1', tanggal: '2026-10-22', jumlah: 500000, metode: 'Transfer Bank');
    r.db.store.invoices['I2'] = const InvoiceEntity(
        id: 'I2', nomorInvoice: 'INV-2', tanggal: '2026-10-22', customerId: 'C', subtotal: 1, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 1, statusPesanan: 'Draf', statusApproval: 'Menunggu Persetujuan');
    final s = IndopackAlertService(r);
    await s.scanAlerts(sekarang: DateTime(2026, 10, 22, 9));
    expect(s.alerts.where((a) => a.jenis == JenisAlert.dp).single.title, 'DP masuk');
    expect(s.alerts.any((a) => a.jenis == JenisAlert.approval), isFalse);
    await s.scanAlerts(isOwner: true, sekarang: DateTime(2026, 10, 22, 9));
    expect(s.alerts.any((a) => a.jenis == JenisAlert.approval), isTrue);
  });

  test('Operator hanya menerima notifikasi produksi, tanpa stok, kiriman, dan uang', () async {
    final r = IndopackRepository(AppDatabase());
    r.db.store.productionTasks['T-1'] = const ProductionTaskEntity(id: 'T-1', nomorTask: 'PRD-1', kodeBarang: 'K', namaBarang: 'Cup', qtyTarget: 100, deadlineTanggal: '22/10/2026');
    r.db.store.products['K'] = const ProductEntity(kodeBarang: 'K', namaBarang: 'Cup', stockQty: 0, reorderPoint: 1000);
    r.db.store.payments['PAY-I1-DP'] = const PaymentEntity(id: 'PAY-I1-DP', invoiceId: 'I1', tanggal: '2026-10-22', jumlah: 500000, metode: 'Transfer Bank');
    final s = IndopackAlertService(r);
    await s.scanAlerts(isOperator: true, sekarang: DateTime(2026, 10, 22, 9));
    expect(s.alerts.map((a) => a.id), ['prod_today']);
    await s.scanAlerts(sekarang: DateTime(2026, 10, 22, 9));
    expect(s.alerts.map((a) => a.id), containsAll(['prod_today', 'stock_low', 'bayar_PAY-I1-DP']), reason: 'Admin tetap menerima semua');
  });

  test('pilihUntukHp: saklar mati tidak dikirim, id yang sudah dikirim hari ini tidak diulang', () {
    final now = DateTime(2026, 10, 22);
    final a = [
      AlertNotification(id: 'stock_low', jenis: JenisAlert.stok, title: 's', body: '', timestamp: now),
      AlertNotification(id: 'bayar_P1', jenis: JenisAlert.dp, title: 'd', body: '', timestamp: now),
      AlertNotification(id: 'prod_today', jenis: JenisAlert.telat, title: 't', body: '', timestamp: now),
    ];
    final hasil = pilihUntukHp(a, {JenisAlert.stok: false}, {'prod_today'});
    expect(hasil.map((x) => x.id), ['bayar_P1']);
  });
}
