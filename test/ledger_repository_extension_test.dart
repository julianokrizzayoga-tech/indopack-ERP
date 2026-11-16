import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/firestore_sync_manager.dart';
import 'package:gudangku/core/indopack_repository.dart'
    show AppDatabase, IndopackRepository;
import 'package:gudangku/core/ledger_repository.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.onSyncWrite = null;
  });

  tearDown(() {
    FirestoreSyncManager.onSyncWrite = null;
  });

  test('I1: LedgerRepository extension menyediakan semua operasi jurnal & tutup buku', () async {
    final repo = IndopackRepository(AppDatabase());
    await repo.saveProduct(
      const ProductEntity(
        kodeBarang: 'CUP14',
        namaBarang: 'Cup 14oz',
        stockQty: 500,
        hargaBeli: 150,
      ),
      isNew: true,
    );
    await repo.saveCustomer(
      const CustomerEntity(id: 'CUST1', namaCustomer: 'Pelanggan I1'),
    );
    await repo.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-I1',
        nomorInvoice: 'INV/I1/001',
        tanggal: '2026-10-10',
        customerId: 'CUST1',
        subtotal: 300000,
        totalAkhir: 300000,
        statusApproval: 'Disetujui',
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-I1',
          invoiceId: 'INV-I1',
          kodeBarang: 'CUP14',
          namaBarang: 'Cup 14oz',
          qty: 500,
          hargaSatuan: 600,
          subtotal: 300000,
          totalModalPerPcs: 150,
        ),
      ],
    );

    // Tambah HP lama tanpa field terstruktur untuk uji migrasiSumberTransaksiJurnal
    repo.db.store.hutangPiutangs['HTG-FEE-INV-I1'] = const HutangPiutangEntity(
      id: 'HTG-FEE-INV-I1',
      tipe: 'HUTANG',
      pihak: 'Marketing A',
      nominal: 10000,
      tanggal: '2026-10-10',
    );
    final migrated = await repo.migrasiSumberTransaksiJurnal();
    expect(migrated, greaterThanOrEqualTo(1));
    expect(repo.db.store.hutangPiutangs['HTG-FEE-INV-I1']?.invoiceId, 'INV-I1');

    final rencana = repo.rencanaJurnalSemua('2026-10-15');
    expect(rencana, isNotEmpty);

    final posted = await repo.postingJurnal('2026-10-15');
    expect(posted, greaterThan(0));

    final biaya = await repo.biayaNyataPerBaris(['INV-I1']);
    expect(biaya.containsKey('IT-I1'), isTrue);

    await repo.tutupBuku('2026-10-31', '2026-11-05');
    expect(await repo.tanggalTutupBuku(), '2026-10-31');
    expect(() => repo.cekPeriode('2026-10-31'), throwsStateError);

    final lap = await repo.laporanJurnal('2026-10-01', '2026-10-31');
    expect(lap, isNotNull);
    expect(lap!.jurnal, isNotEmpty);
    expect(lap.cek, isNotEmpty);
  });
}
