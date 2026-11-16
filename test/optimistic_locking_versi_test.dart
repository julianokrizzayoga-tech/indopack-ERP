import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.onSyncWrite = null;
  });

  test('optimisticLocking.defaultDanSerialisasi: Invoice, HutangPiutang, PO bawa versi = 1 dan aman baca data lama', () {
    const inv = InvoiceEntity(id: 'INV-V1', nomorInvoice: 'INV/1', tanggal: '2026-11-10', customerId: 'C1');
    const hp = HutangPiutangEntity(id: 'HP-V1', tipe: 'HUTANG', pihak: 'PT A', nominal: 100000, tanggal: '2026-11-10');
    const po = PurchaseOrderEntity(id: 'PO-V1', nomorPO: 'PO/1', supplierId: 'S1', tanggalPesan: '2026-11-10');

    expect(inv.versi, 1);
    expect(hp.versi, 1);
    expect(po.versi, 1);

    final inv2 = inv.copyWith(versi: 4);
    final hp2 = hp.copyWith(versi: 5);
    final po2 = po.copyWith(versi: 6);

    expect(inv2.toFirestoreMap()['versi'], 4);
    expect(hp2.toFirestoreMap()['versi'], 5);
    expect(po2.toFirestoreMap(const [])['versi'], 6);

    expect(InvoiceEntity.fromFirestore('INV-V1', inv2.toFirestoreMap()).versi, 4);
    expect(HutangPiutangEntity.fromFirestore('HP-V1', hp2.toFirestoreMap()).versi, 5);
    expect(PurchaseOrderEntity.fromFirestore('PO-V1', po2.toFirestoreMap(const [])).versi, 6);

    expect(invoiceEntityFromJson(inv2.toJson()).versi, 4);
    expect(hutangPiutangEntityFromJson(hp2.toJson()).versi, 5);
    expect(purchaseOrderEntityFromJson(po2.toJson()).versi, 6);

    // Data lama tanpa field 'versi' terbaca aman dengan default 1.
    expect(InvoiceEntity.fromFirestore('LAMA', {'nomorInvoice': 'X', 'tanggal': '2026-01-01', 'customerId': 'C'}).versi, 1);
    expect(HutangPiutangEntity.fromFirestore('LAMA', {'tipe': 'HUTANG', 'pihak': 'A', 'nominal': 1, 'tanggal': '2026-01-01'}).versi, 1);
    expect(PurchaseOrderEntity.fromFirestore('LAMA', {'nomorPO': 'P', 'supplierId': 'S', 'tanggalPesan': '2026-01-01'}).versi, 1);

    final invJsonLama = Map<String, dynamic>.from(inv.toJson())..remove('versi');
    final hpJsonLama = Map<String, dynamic>.from(hp.toJson())..remove('versi');
    final poJsonLama = Map<String, dynamic>.from(po.toJson())..remove('versi');
    expect(invoiceEntityFromJson(invJsonLama).versi, 1);
    expect(hutangPiutangEntityFromJson(hpJsonLama).versi, 1);
    expect(purchaseOrderEntityFromJson(poJsonLama).versi, 1);
  });

  test('optimisticLocking.konflikStaleWrite: update berurutan naikkan versi, penulisan dengan versi usang ditolak StateError', () {
    final store = InMemorySyncStore();

    // Invoice: v1 -> v2 -> v3, tulis ulang v1 ditolak
    const invAwal = InvoiceEntity(id: 'INV-K1', nomorInvoice: 'INV/K1', tanggal: '2026-11-10', customerId: 'C1');
    store.invoices[invAwal.id] = invAwal;
    expect(store.invoices[invAwal.id]!.versi, 1);

    final sesiA = store.invoices[invAwal.id]!;
    final sesiB = store.invoices[invAwal.id]!;

    // Sesi A menyimpan terlebih dulu -> versi naik menjadi 2.
    store.invoices[invAwal.id] = sesiA.copyWith(catatan: 'Edit Sesi A');
    expect(store.invoices[invAwal.id]!.versi, 2);

    // Sesi B mencoba menyimpan snapshot versi 1 terhadap versi aktif 2 -> ditolak.
    expect(() => store.invoices[invAwal.id] = sesiB.copyWith(catatan: 'Timpa Sesi B'), throwsStateError);
    expect(store.invoices[invAwal.id]!.catatan, 'Edit Sesi A');

    // Update dari versi aktif 2 naik menjadi 3.
    store.invoices[invAwal.id] = store.invoices[invAwal.id]!.copyWith(catatan: 'Edit Valid v2');
    expect(store.invoices[invAwal.id]!.versi, 3);

    // HutangPiutang: v1 -> v2, tulis ulang v1 ditolak
    const hpAwal = HutangPiutangEntity(id: 'HP-K1', tipe: 'HUTANG', pihak: 'S1', nominal: 50000, tanggal: '2026-11-10');
    store.hutangPiutangs[hpAwal.id] = hpAwal;
    final hpB = store.hutangPiutangs[hpAwal.id]!;
    store.hutangPiutangs[hpAwal.id] = hpB.copyWith(nominal: 60000);
    expect(store.hutangPiutangs[hpAwal.id]!.versi, 2);
    expect(() => store.hutangPiutangs[hpAwal.id] = hpB.copyWith(nominal: 70000), throwsStateError);
    expect(store.hutangPiutangs[hpAwal.id]!.nominal, 60000);

    // PurchaseOrder: v1 -> v2, tulis ulang v1 ditolak
    const poAwal = PurchaseOrderEntity(id: 'PO-K1', nomorPO: 'PO/K1', supplierId: 'S1', tanggalPesan: '2026-11-10');
    store.purchaseOrders[poAwal.id] = poAwal;
    final poB = store.purchaseOrders[poAwal.id]!;
    store.purchaseOrders[poAwal.id] = poB.copyWith(catatan: 'PO Edit 1');
    expect(store.purchaseOrders[poAwal.id]!.versi, 2);
    expect(() => store.purchaseOrders[poAwal.id] = poB.copyWith(catatan: 'PO Usang'), throwsStateError);
    expect(store.purchaseOrders[poAwal.id]!.catatan, 'PO Edit 1');
  });
}
