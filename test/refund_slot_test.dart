import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IndopackRepository repo;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    repo = IndopackRepository(AppDatabase());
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
