import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IndopackRepository repo;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    repo = IndopackRepository(AppDatabase());
  });

  test('COD tidak memakai slot keempat setelah refund', () async {
    const inv = InvoiceEntity(id: 'COD', nomorInvoice: 'COD-1', tanggal: '2026-11-10', customerId: 'C1', totalAkhir: 100000, remainingAmount: 100000, statusApproval: 'Disetujui', statusPesanan: 'Dikirim');
    const sj = SuratJalanEntity(id: 'SJ-COD', nomorSuratJalan: 'SJ-COD', invoiceId: 'COD', tanggal: '2026-11-10');
    repo.db.store.invoices[inv.id] = inv;
    repo.db.store.suratJalans[sj.id] = sj;
    for (final jumlah in [20000.0, 30000.0, 50000.0]) {
      await repo.recordPayment(inv.id, jumlah, inv.tanggal, 'Kas Tunai', 'Pembayaran');
    }
    await repo.recordInvoiceRefund(invoiceId: inv.id, jumlah: 10000, tanggal: inv.tanggal, metode: 'Kas Tunai');

    await expectLater(repo.confirmDeliveryReceipt(
      suratJalanId: sj.id,
      namaPenerima: 'Customer uji',
      buktiFotoPath: 'sintetis.png',
      isCodPaid: true,
    ), throwsStateError);

    expect(repo.db.store.payments.values.where((p) => p.jumlah > 0), hasLength(3));
    expect(repo.sisaPiutang(repo.db.store.invoices[inv.id]!), 10000);
    expect(repo.db.store.suratJalans[sj.id]!.status, sj.status);
  });

  test('refund.slot: DP + refund -> masih boleh dua pembayaran lagi (refund tidak memakan slot)', () async {
    repo.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Customer A');
    const inv = InvoiceEntity(
      id: 'INV-SLOT',
      nomorInvoice: 'INV/2026/001',
      customerId: 'C1',
      subtotal: 10000000,
      totalAkhir: 10000000,
      remainingAmount: 10000000,
      statusApproval: 'Disetujui',
      statusPesanan: 'Diproses',
      tanggal: '2026-11-01',
    );
    repo.db.store.invoices[inv.id] = inv;

    // Pembayaran 1: DP 2 jt
    await repo.recordInvoicePaymentWithProof(
      invoiceId: inv.id,
      jumlah: 2000000,
      tanggal: '2026-11-01',
      metode: 'Kas Tunai',
    );

    // Refund DP 2 jt (pembayaran negatif di payments)
    await repo.recordInvoiceRefund(
      invoiceId: inv.id,
      jumlah: 2000000,
      tanggal: '2026-11-02',
      metode: 'Kas Tunai',
    );

    // Karena refund tidak memakan slot, pembayaran berikutnya adalah pembayaran ke-2 (bukan ke-3).
    // Jadi pembayaran sebagian (misal 3 jt dari sisa 10 jt) harus BOLEH dan tidak dipaksa melunasi.
    await repo.recordInvoicePaymentWithProof(
      invoiceId: inv.id,
      jumlah: 3000000,
      tanggal: '2026-11-03',
      metode: 'Kas Tunai',
    );

    // Pembayaran ke-3 (slot terakhir) baru harus melunasi sisa 7 jt
    await repo.recordInvoicePaymentWithProof(
      invoiceId: inv.id,
      jumlah: 7000000,
      tanggal: '2026-11-04',
      metode: 'Kas Tunai',
    );

    expect(repo.sisaPiutang(repo.db.store.invoices[inv.id]!), closeTo(0, 0.5));
  });
}
