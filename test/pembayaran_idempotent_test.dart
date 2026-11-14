import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  test('recordInvoicePaymentWithProof: requestId sama tidak membuat pembayaran atau cashflow ganda', () async {
    final r = IndopackRepository(AppDatabase());
    const inv = InvoiceEntity(
      id: 'INV-IDEMPOTENT-1',
      nomorInvoice: 'INV/2026/001',
      customerId: 'CUST-1',
      tanggal: '2026-11-14',
      subtotal: 500000,
      diskonPersen: 0,
      diskonNominal: 0,
      downPayment: 0,
      totalAkhir: 500000,
      statusApproval: 'Disetujui',
      statusPesanan: 'Diproses',
    );
    r.db.store.invoices[inv.id] = inv;

    const reqId = 'req-12345';

    // Panggilan pertama
    await r.recordInvoicePaymentWithProof(
      invoiceId: inv.id,
      jumlah: 200000,
      tanggal: '2026-11-14',
      metode: 'Kas Tunai',
      requestId: reqId,
    );

    expect(r.db.store.payments.values.where((p) => p.invoiceId == inv.id).length, 1);
    expect(r.db.store.payments.containsKey('PAY-${inv.id}-$reqId'), isTrue);
    expect(r.db.store.cashflowTransactions.containsKey('CSH-${inv.id}-$reqId'), isTrue);

    // Panggilan kedua dengan requestId yang sama (mis. jaringan lag atau double click)
    await r.recordInvoicePaymentWithProof(
      invoiceId: inv.id,
      jumlah: 200000,
      tanggal: '2026-11-14',
      metode: 'Kas Tunai',
      requestId: reqId,
    );

    // Harus tetap hanya 1 pembayaran dan 1 transaksi kas
    final payments = r.db.store.payments.values.where((p) => p.invoiceId == inv.id).toList();
    expect(payments.length, 1, reason: 'idempotency key mencegah pembayaran ganda');
    expect(payments.first.jumlah, 200000);
    expect(
      r.db.store.cashflowTransactions.values.where((c) => c.referensiTransaksi == inv.nomorInvoice || c.id == 'CSH-${inv.id}-$reqId').length,
      1,
      reason: 'idempotency key mencegah pencatatan kasflow ganda',
    );
  });
}
