import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('retur.diskonNominal: nilai kredit retur menerapkan diskon nominal secara proporsional', () async {
    final r = IndopackRepository(AppDatabase());

    r.db.store.customers['C1'] = const CustomerEntity(
      id: 'C1',
      namaCustomer: 'Toko Segar',
      phone: '0812345678',
    );
    r.db.store.products['CUP-16'] = const ProductEntity(
      kodeBarang: 'CUP-16',
      namaBarang: 'Cup 16oz',
      hargaBeli: 200,
      harga: 1000,
      stockQty: 5000,
    );

    // Invoice awal: 1.000 pcs CUP-16 @ Rp1.000 = subtotal Rp1.000.000
    // Diskon nominal Rp100.000, totalAkhir = Rp900.000 (nett), sudah lunas & dikirim
    r.db.store.invoices['INV-1'] = const InvoiceEntity(
      id: 'INV-1',
      nomorInvoice: 'INV-2026-001',
      tanggal: '2026-11-01',
      customerId: 'C1',
      subtotal: 1000000,
      diskonPersen: 0,
      diskonNominal: 100000,
      downPayment: 0,
      totalAkhir: 900000,
      remainingAmount: 0,
      statusPesanan: 'Selesai',
      statusApproval: 'Disetujui',
      tanggalKirim: '2026-11-02',
    );
    r.db.store.invoiceItems['INV-1-1'] = const InvoiceItemEntity(
      id: 'INV-1-1',
      invoiceId: 'INV-1',
      kodeBarang: 'CUP-16',
      namaBarang: 'Cup 16oz',
      qty: 1000,
      hargaSatuan: 1000,
      subtotal: 1000000,
    );
    r.db.store.payments['PAY-1'] = const PaymentEntity(
      id: 'PAY-1',
      invoiceId: 'INV-1',
      tanggal: '2026-11-01',
      jumlah: 900000,
      metode: 'Transfer Bank',
    );

    // Retur 100 pcs (10% dari barang invoice)
    await r.saveReturBarang(const ReturBarangEntity(
      id: 'RET-1',
      invoiceIdAsal: 'INV-1',
      kodeBarang: 'CUP-16',
      qty: 100,
      tanggal: '2026-11-05',
      alasan: 'Cacat',
      status: 'Selesai',
    ));

    final hp = r.db.store.hutangPiutangs['HTG-RETUR-RET-1'];
    expect(hp, isNotNull);

    // Kredit retur 10% dari barang harus bernilai 10% dari total nett:
    // 10% x Rp900.000 = Rp90.000, BUKAN Rp100.000 (harga kotor)
    expect(hp!.nominal, 90000,
        reason: 'retur 10% barang dari invoice berdiskon nominal menghasilkan kredit 10% dari nett');

    final updatedInv = r.db.store.invoices['INV-1']!;
    expect(updatedInv.totalAkhir, 810000);
  });
}
