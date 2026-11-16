import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/jadwal_tentatif.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.serviceOverride = null;
  });

  test('I8: ProductionTaskEntity mendukung flag tentatif dengan default false', () {
    const def = ProductionTaskEntity(
      id: 'T0',
      nomorTask: 'SPK-0',
      kodeBarang: 'CUP14',
      namaBarang: 'Cup 14oz',
      qtyTarget: 100,
      deadlineTanggal: '2026-11-20',
    );
    expect(def.tentatif, isFalse);

    final ten = def.copyWith(tentatif: true);
    expect(ten.tentatif, isTrue);
    expect(
      ProductionTaskEntity.fromFirestore('T0', ten.toFirestoreMap()).tentatif,
      isTrue,
    );
    expect(productionTaskEntityFromJson(ten.toJson()).tentatif, isTrue);

    final legacyJson = Map<String, dynamic>.from(def.toJson())..remove('tentatif');
    expect(productionTaskEntityFromJson(legacyJson).tentatif, isFalse);
  });

  test('I8: invoiceMenungguAcc & tugasTentatif memasukkan pesanan Menunggu Persetujuan tanpa mendorong tugas pasti', () {
    final repo = IndopackRepository(AppDatabase());
    repo.db.store.invoices['INV-ACC'] = const InvoiceEntity(
      id: 'INV-ACC',
      nomorInvoice: 'INV/ACC/01',
      tanggal: '2026-11-15',
      customerId: 'CUST-A',
      statusApproval: 'Menunggu Persetujuan',
      statusPesanan: 'Diproses',
      deadlineTanggal: '2026-11-18',
      createdAt: 1000,
    );
    repo.db.store.invoiceItems['IT-ACC'] = const InvoiceItemEntity(
      id: 'IT-ACC',
      invoiceId: 'INV-ACC',
      kodeBarang: 'CUP14',
      namaBarang: 'Cup 14oz',
      qty: 1500,
      printSablon: '2 Warna',
    );
    // Batal tidak boleh masuk
    repo.db.store.invoices['INV-BATAL'] = const InvoiceEntity(
      id: 'INV-BATAL',
      nomorInvoice: 'INV/BTL/01',
      tanggal: '2026-11-15',
      customerId: 'CUST-A',
      statusApproval: 'Menunggu Persetujuan',
      statusPesanan: 'Batal',
      deadlineTanggal: '2026-11-17',
    );

    final accList = repo.invoiceMenungguAcc();
    expect(accList.map((e) => e.id).toList(), ['INV-ACC']);

    final tentatif = repo.tugasTentatif();
    expect(tentatif.length, 1);
    expect(tentatif.first.id, 'TENTATIF-INV-ACC-0');
    expect(tentatif.first.tentatif, isTrue);
    expect(tentatif.first.status, 'TENTATIF');

    // Tugas pasti deadline lebih lambat tetap didahulukan sebelum tugas tentatif
    const pasti = ProductionTaskEntity(
      id: 'TSK-PASTI',
      nomorTask: 'SPK-PASTI',
      kodeBarang: 'CUP14',
      namaBarang: 'Cup 14oz',
      qtyTarget: 1000,
      deadlineTanggal: '2026-11-28',
    );
    final urutan = repo.urutkanAntrean([tentatif.first, pasti]);
    expect(urutan.map((t) => t.id).toList(), ['TSK-PASTI', 'TENTATIF-INV-ACC-0']);
  });
}
