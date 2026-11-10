import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/menunggu_barang.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;
  final senin = LocalDate.parse('2026-11-09');

  ProductionTaskEntity tugas(String id, String kode, int qty, String deadline) => ProductionTaskEntity(
      id: id, nomorTask: id, kodeBarang: kode, namaBarang: 'Cup 16oz', qtyTarget: qty, deadlineTanggal: deadline, logoBaru: false, createdAt: id.codeUnitAt(0));

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    await r.saveCompanyProfile(const CompanyProfileEntity(id: 1, hariKirim: 0));
    await r.saveProduct(const ProductEntity(kodeBarang: 'ADA', namaBarang: 'Cup ada', stockQty: 10000), isNew: true);
    await r.saveProduct(const ProductEntity(kodeBarang: 'KOSONG', namaBarang: 'Cup kosong', stockQty: 0), isNew: true);
  });

  test('menunggu.tanpaPo: cup kurang tidak mendahului tugas yang cupnya ada', () {
    final a = tugas('A', 'KOSONG', 1000, '2026-11-10'); // deadline lebih awal, tapi cup belum ada
    final b = tugas('B', 'ADA', 1000, '2026-11-13');
    final h = r.susunJadwal([a, b], r.db.store.companyProfile, senin);
    expect(h.tugas.map((t) => t.task.id), ['B', 'A']);
  });

  test('menunggu.po: tugas cup kurang baru mulai saat perkiraan datang PO', () async {
    await r.createPurchaseOrder(
      const PurchaseOrderEntity(id: 'PO1', nomorPO: 'PO1', supplierId: 'S', tanggalPesan: '2026-11-09', estimasiTerima: '2026-11-11', status: 'Dikirim Supplier'),
      [const PurchaseOrderItemEntity(id: 'PO1-0', poId: 'PO1', kodeBarang: 'KOSONG', namaBarang: 'Cup kosong', qty: 5000, hargaSatuan: 1000, subtotal: 5000000)],
    );
    final a = tugas('A', 'KOSONG', 1000, '2026-11-13');
    final b = tugas('B', 'ADA', 1000, '2026-11-13');
    final h = r.susunJadwal([a, b], r.db.store.companyProfile, senin);
    expect(h.untuk('A')!.rencana.mulaiPada, DateTime(2026, 11, 11, 9));
    expect(h.untuk('B')!.rencana.mulaiPada, DateTime(2026, 11, 9, 9), reason: 'tugas lain tidak ikut menunggu');
    expect(r.perkiraanDatang('KOSONG', r.aturanJadwal(r.db.store.companyProfile)), DateTime(2026, 11, 11, 9));
  });

  test('menunggu.tindakan: pesanan dengan cup kurang tidak Urgent dan muncul di Perlu Tindakan', () async {
    r.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Kopi A', bolehTanpaDp: true);
    const inv = InvoiceEntity(
        id: 'I', nomorInvoice: 'I', tanggal: '2026-11-09', customerId: 'C1', subtotal: 1500000, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 1500000, statusPesanan: 'Diproses', createdAt: 1);
    await r.createInvoiceAtomic(inv, [
      const InvoiceItemEntity(id: 'I-1', invoiceId: 'I', no: 1, kodeBarang: 'KOSONG', namaBarang: 'Cup kosong', qty: 1000, hargaSatuan: 1500, subtotal: 1500000, printSablon: 'Sablon 1 Warna'),
    ]);
    final t = r.getActiveProductionTasks().single;
    expect(t.urgency, isNot('Urgent'));
    final tindakan = await r.perluTindakan('2026-11-09');
    expect(tindakan.where((x) => x.judul == 'Cup kurang untuk produksi').single.rute, 'stock/restock');
  });
}
