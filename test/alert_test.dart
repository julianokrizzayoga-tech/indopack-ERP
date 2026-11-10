import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/alert_service.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('alert.deadline: deadline dd/MM/yyyy dikenali: hari ini dan lewat deadline dengan batas produksi hari kirim', () async {
    final r = IndopackRepository(AppDatabase());
    // Default hariKirim = 1 hari kerja.
    // T-1 deadline 23/10/2026 (Jumat) -> batas produksi 22/10/2026 (Kamis = sekarang)
    // T-2 deadline 20/10/2026 (Selasa) -> batas produksi 19/10/2026 (Senin < sekarang)
    r.db.store.productionTasks['T-1'] = const ProductionTaskEntity(id: 'T-1', nomorTask: 'PRD-1', kodeBarang: 'K', namaBarang: 'Cup', qtyTarget: 100, deadlineTanggal: '23/10/2026');
    r.db.store.productionTasks['T-2'] = const ProductionTaskEntity(id: 'T-2', nomorTask: 'PRD-2', kodeBarang: 'K', namaBarang: 'Cup', qtyTarget: 100, deadlineTanggal: '20/10/2026');
    final s = IndopackAlertService(r);
    await s.scanAlerts(sekarang: DateTime(2026, 10, 22, 9));
    final ids = s.alerts.map((a) => a.id).toSet();
    expect(ids, containsAll(['prod_today', 'prod_overdue']));
  });

  test('alert.dp: DP masuk hari ini jadi notifikasi; persetujuan hanya untuk Owner', () async {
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

  test('alert.operator: Operator hanya menerima notifikasi produksi, tanpa stok, kiriman, dan uang', () async {
    final r = IndopackRepository(AppDatabase());
    r.db.store.productionTasks['T-1'] = const ProductionTaskEntity(id: 'T-1', nomorTask: 'PRD-1', kodeBarang: 'K', namaBarang: 'Cup', qtyTarget: 100, deadlineTanggal: '23/10/2026');
    r.db.store.products['K'] = const ProductEntity(kodeBarang: 'K', namaBarang: 'Cup', stockQty: 0, reorderPoint: 1000);
    r.db.store.payments['PAY-I1-DP'] = const PaymentEntity(id: 'PAY-I1-DP', invoiceId: 'I1', tanggal: '2026-10-22', jumlah: 500000, metode: 'Transfer Bank');
    final s = IndopackAlertService(r);
    await s.scanAlerts(isOperator: true, sekarang: DateTime(2026, 10, 22, 9));
    expect(s.alerts.map((a) => a.id), ['prod_today']);
    await s.scanAlerts(sekarang: DateTime(2026, 10, 22, 9));
    expect(s.alerts.map((a) => a.id), containsAll(['prod_today', 'stock_low', 'bayar_PAY-I1-DP']), reason: 'Admin tetap menerima semua');
  });

  test('alert.pilihUntukHp: saklar mati tidak dikirim, id yang sudah dikirim hari ini tidak diulang', () {
    final now = DateTime(2026, 10, 22);
    final a = [
      AlertNotification(id: 'stock_low', jenis: JenisAlert.stok, title: 's', body: '', timestamp: now),
      AlertNotification(id: 'bayar_P1', jenis: JenisAlert.dp, title: 'd', body: '', timestamp: now),
      AlertNotification(id: 'prod_today', jenis: JenisAlert.telat, title: 't', body: '', timestamp: now),
    ];
    final hasil = pilihUntukHp(a, {JenisAlert.stok: false}, {'prod_today'});
    expect(hasil.map((x) => x.id), ['bayar_P1']);
  });

  test('alert.batasProduksi: notifikasi produksi memperhitungkan hari kirim ekspedisi dan hari kerja', () async {
    final r = IndopackRepository(AppDatabase());
    // Profil usaha: hariKirim = 2 hari kerja
    r.db.store.companyProfile = const CompanyProfileEntity(hariKirim: 2);
    // Deadline customer: Selasa 27/10/2026
    // Mundur 2 hari kerja: Senin 26/10 dan Jumat 23/10 (Minggu 25 & Sabtu 24 libur).
    // Batas produksi = Jumat 23/10/2026!
    r.db.store.productionTasks['T-KIRIM'] = const ProductionTaskEntity(
      id: 'T-KIRIM',
      nomorTask: 'PRD-KIRIM',
      kodeBarang: 'K',
      namaBarang: 'Cup Ekspedisi',
      qtyTarget: 500,
      deadlineTanggal: '27/10/2026',
    );
    final s = IndopackAlertService(r);

    // Di hari Kamis 22/10/2026: belum jatuh hari ini atau telat
    await s.scanAlerts(sekarang: DateTime(2026, 10, 22, 9));
    expect(s.alerts.any((a) => a.id == 'prod_today'), isFalse);
    expect(s.alerts.any((a) => a.id == 'prod_overdue'), isFalse);

    // Di hari Jumat 23/10/2026: pas batas produksi hari ini (2 hari kerja sebelum kirim Selasa)
    await s.scanAlerts(sekarang: DateTime(2026, 10, 23, 9));
    expect(s.alerts.any((a) => a.id == 'prod_today'), isTrue);

    // Di hari Senin 26/10/2026: sudah lewat batas produksi
    await s.scanAlerts(sekarang: DateTime(2026, 10, 26, 9));
    expect(s.alerts.any((a) => a.id == 'prod_overdue'), isTrue);
  });
}
