import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.onSyncWrite = null;
  });

  tearDown(() {
    FirestoreSyncManager.onSyncWrite = null;
  });

  Future<IndopackRepository> siapkanRepo() async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(
      const ProductEntity(kodeBarang: 'CUP', namaBarang: 'Cup 14oz', stockQty: 5000, hargaBeli: 100),
      isNew: true,
    );
    await r.saveCustomer(const CustomerEntity(id: 'C1', namaCustomer: 'Toko Atomik'));
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-A1',
        nomorInvoice: 'INV/A/1',
        tanggal: '2026-11-10',
        customerId: 'C1',
        subtotal: 1000000,
        totalAkhir: 1000000,
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-A1',
          invoiceId: 'INV-A1',
          kodeBarang: 'CUP',
          namaBarang: 'Cup 14oz',
          qty: 2000,
          hargaSatuan: 500,
          subtotal: 1000000,
          totalModalPerPcs: 100,
        ),
      ],
    );
    return r;
  }

  test('pembayaranAtomik.invoiceGagalTengah: putus di tengah batch tidak menyisakan payment/cashflow yatim', () async {
    final r = await siapkanRepo();
    final invSebelum = r.db.store.invoices['INV-A1']!;

    FirestoreSyncManager.onSyncWrite = (col, id, data) {
      if (col == 'cashflow_transactions') {
        throw StateError('Simulasi koneksi putus saat menulis kas');
      }
    };

    await expectLater(
      r.recordInvoicePaymentWithProof(
        invoiceId: 'INV-A1',
        jumlah: 400000,
        tanggal: '2026-11-11',
        metode: 'Kas Tunai',
        buktiPath: null,
      ),
      throwsStateError,
    );

    expect(r.db.store.payments.values.where((p) => p.invoiceId == 'INV-A1'), isEmpty);
    expect(r.db.store.cashflowTransactions.values.where((c) => c.invoiceId == 'INV-A1'), isEmpty);
    expect(r.db.store.invoices['INV-A1']!.remainingAmount, invSebelum.remainingAmount);
    expect(r.db.store.invoices['INV-A1']!.versi, invSebelum.versi);
  });

  test('pembayaranAtomik.hutangGagalTengah: putus di tengah batch tidak meninggalkan kas tanpa status lunas', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveHutangPiutang(const HutangPiutangEntity(
      id: 'HTG-A1',
      tipe: 'HUTANG',
      pihak: 'Supplier Atomik',
      nominal: 500000,
      tanggal: '2026-11-10',
    ));

    FirestoreSyncManager.onSyncWrite = (col, id, data) {
      if (col == 'debts') {
        throw StateError('Simulasi gagal update hutang');
      }
    };

    await expectLater(
      r.recordHutangPiutangPayment(
        id: 'HTG-A1',
        jumlah: 500000,
        tanggal: '2026-11-11',
        metode: 'Kas Tunai',
      ),
      throwsStateError,
    );

    expect(r.db.store.cashflowTransactions.values.where((c) => c.hutangPiutangId == 'HTG-A1'), isEmpty);
    expect(r.db.store.hutangPiutangs['HTG-A1']!.status, 'Belum Lunas');
    expect(r.db.store.hutangPiutangs['HTG-A1']!.versi, 1);
  });

  test('pembayaranAtomik.suksesBatch: pembayaran invoice dan hutang tercatat lewat WriteBatch dengan versi naik', () async {
    final r = await siapkanRepo();
    await r.saveHutangPiutang(const HutangPiutangEntity(
      id: 'HTG-A2',
      tipe: 'HUTANG',
      pihak: 'Supplier Atomik',
      nominal: 300000,
      tanggal: '2026-11-10',
    ));

    final writes = <(String, String, Map<String, dynamic>)>[];
    FirestoreSyncManager.onSyncWrite = (col, id, data) {
      writes.add((col, id, Map<String, dynamic>.from(data)));
    };

    await r.recordPayment('INV-A1', 1200000, '2026-11-11', 'Kas Tunai', 'Lebih 200rb');
    expect(writes.map((w) => w.$1), ['payments', 'debts', 'cashflow_transactions', 'invoices']);
    final invBatchData = writes.lastWhere((w) => w.$1 == 'invoices').$3;
    expect(invBatchData['versi'], 2);
    expect(invBatchData['remainingAmount'], 0.0);
    expect(r.db.store.payments.values.where((p) => p.invoiceId == 'INV-A1'), hasLength(1));
    expect(r.db.store.cashflowTransactions.values.where((c) => c.invoiceId == 'INV-A1'), hasLength(1));
    expect(r.db.store.hutangPiutangs.values.where((h) => h.id.startsWith('HTG-LEBIH-')), hasLength(1));

    writes.clear();
    await r.recordHutangPiutangPayment(
      id: 'HTG-A2',
      jumlah: 300000,
      tanggal: '2026-11-11',
      metode: 'Kas Tunai',
    );
    expect(writes.map((w) => w.$1), ['cashflow_transactions', 'debts']);
    final debtBatchData = writes.lastWhere((w) => w.$1 == 'debts').$3;
    expect(debtBatchData['status'], 'Lunas');
    expect(debtBatchData['versi'], 2);
    expect(r.db.store.hutangPiutangs['HTG-A2']!.status, 'Lunas');
  });
}
