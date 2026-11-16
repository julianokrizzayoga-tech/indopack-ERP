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

  test('tutupBuku.syncKunciServer: tutupBuku menyinkronkan system/tutup_buku dengan tanggalKunci', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(
      const ProductEntity(kodeBarang: 'CUP', namaBarang: 'Cup 14oz', stockQty: 5000, hargaBeli: 100),
      isNew: true,
    );
    await r.saveCustomer(const CustomerEntity(id: 'C1', namaCustomer: 'Toko A'));
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-TB-1',
        nomorInvoice: 'INV/TB/1',
        tanggal: '2026-10-15',
        customerId: 'C1',
        subtotal: 500000,
        totalAkhir: 500000,
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-TB-1',
          invoiceId: 'INV-TB-1',
          kodeBarang: 'CUP',
          namaBarang: 'Cup 14oz',
          qty: 1000,
          hargaSatuan: 500,
          subtotal: 500000,
          totalModalPerPcs: 100,
        ),
      ],
    );

    final writes = <(String, String, Map<String, dynamic>)>[];
    FirestoreSyncManager.onSyncWrite = (col, id, data) {
      writes.add((col, id, Map<String, dynamic>.from(data)));
    };

    await r.tutupBuku('2026-10-31', '2026-11-05');

    final lockWrites = writes.where((w) => w.$1 == 'system' && w.$2 == 'tutup_buku').toList();
    expect(lockWrites, hasLength(1), reason: 'tutupBuku wajib mengirim system/tutup_buku ke cloud untuk server rules');
    expect(lockWrites.single.$3['tanggalKunci'], '2026-10-31');

    // Transaksi pada periode terkunci (<= 2026-10-31) ditolak; sesudahnya (2026-11-01) diizinkan.
    await expectLater(
      r.recordManualCashflow(const CashflowTransactionEntity(
        id: 'CSH-LAMA',
        tanggal: '2026-10-31',
        nominal: 10000,
        kategori: 'Biaya Lain',
        tipe: 'KELUAR',
      )),
      throwsStateError,
    );
    await r.recordManualCashflow(const CashflowTransactionEntity(
      id: 'CSH-BARU',
      tanggal: '2026-11-01',
      nominal: 10000,
      kategori: 'Biaya Lain',
      tipe: 'KELUAR',
    ));
    expect(r.db.store.cashflowTransactions.containsKey('CSH-LAMA'), isFalse);
    expect(r.db.store.cashflowTransactions.containsKey('CSH-BARU'), isTrue);
  });
}
