import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/neraca_jurnal.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository r;

  setUp(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    r = IndopackRepository(AppDatabase());
    await r.saveProduct(const ProductEntity(kodeBarang: 'PET12', namaBarang: 'PET 12 oz', hargaBeli: 1000, stockQty: 5000), isNew: true);
    r.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Kopi A');
  });

  test('neraca.dariJurnal: invoice belum dikirim tidak jadi piutang, kas dan modal dari jurnal', () async {
    await r.recordManualCashflow(const CashflowTransactionEntity(
        id: 'K1', tanggal: '2026-11-01', nominal: 1000000, kategori: 'Setoran Modal', tipe: 'MASUK', metodePembayaran: 'Transfer Bank', keterangan: 'Modal'));
    const inv = InvoiceEntity(
        id: 'A', nomorInvoice: 'A', tanggal: '2026-11-09', customerId: 'C1', subtotal: 1500000, diskonPersen: 0, diskonNominal: 0, downPayment: 0, totalAkhir: 1500000, statusPesanan: 'Diproses', createdAt: 1);
    await r.createInvoiceAtomic(inv, [
      const InvoiceItemEntity(id: 'A-1', invoiceId: 'A', no: 1, kodeBarang: 'PET12', namaBarang: 'PET 12 oz', qty: 1000, hargaSatuan: 1500, subtotal: 1500000, printSablon: 'Sablon 1 Warna'),
    ]);
    await r.postingJurnal('2026-11-09');

    final now = DateTime.now();
    final akhirBulan = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final n = await r.neracaKekayaan(akhirBulan);
    expect(n.kas, closeTo(1000000, 0.5));
    expect(n.piutang, closeTo(0, 0.5), reason: 'jurnal baru mengakui piutang saat barang dikirim');
    expect(n.modalDisetor, closeTo(6000000, 0.5), reason: 'setoran 1 jt + saldo awal stok 5.000 × Rp1.000');
    expect(n.persediaan, closeTo(5000000, 0.5));
    expect(n.totalAset - n.utang, closeTo(n.kas + n.persediaan + n.asetLain + n.piutang - n.utang, 0.5));
  });

  test('cek.stokBatch: keterangan cek persediaan menyebut barang yang stoknya tidak sama dengan batch', () async {
    r.db.store.products['PET12'] = r.db.store.products['PET12']!.copyWith(stockQty: 4000); // berubah tanpa mutasi/batch
    await r.postingJurnal('2026-11-09');
    final cek = (await r.laporanJurnal('2026-01-01', '2026-12-31'))!.cek.firstWhere((c) => c.nama == 'Persediaan vs nilai FIFO');
    expect(cek.catatan, contains('PET12 stok 4000 vs batch 5000'));
  });
}
