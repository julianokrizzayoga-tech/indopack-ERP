import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('kredit.retur: kredit tetap terpakai walau customer diganti nama', () async {
    final r = IndopackRepository(AppDatabase());
    r.db.store.customers['C1'] = const CustomerEntity(
      id: 'C1', namaCustomer: 'Toko Maju', phone: '08123',
    );
    r.db.store.products['CUP'] = const ProductEntity(
      kodeBarang: 'CUP', namaBarang: 'Cup 16oz', stockQty: 500,
      hargaBeli: 100, harga: 200,
    );
    // Buat invoice 1 10jt, sudah lunas dan dikirim
    r.db.store.invoices['INV-1'] = const InvoiceEntity(
      id: 'INV-1', nomorInvoice: 'INV-001', tanggal: '2026-11-01',
      customerId: 'C1', subtotal: 10000000, diskonPersen: 0,
      diskonNominal: 0, downPayment: 0, totalAkhir: 10000000,
      statusPesanan: 'Disetujui', statusApproval: 'Disetujui',
      tanggalKirim: '2026-11-02',
    );
    r.db.store.invoiceItems['INV-1-CUP'] = const InvoiceItemEntity(
      id: 'INV-1-CUP', invoiceId: 'INV-1', kodeBarang: 'CUP',
      namaBarang: 'Cup 16oz', qty: 1000, hargaSatuan: 10000,
    );
    r.db.store.payments['PAY-1'] = const PaymentEntity(
      id: 'PAY-1', invoiceId: 'INV-1', tanggal: '2026-11-01',
      jumlah: 10000000, metode: 'Transfer Bank',
    );

    // Retur barang 100 pcs selesai -> otomatis terbit kredit retur 1jt
    await r.saveReturBarang(const ReturBarangEntity(
      id: 'R1', invoiceIdAsal: 'INV-1', kodeBarang: 'CUP',
      qty: 100, tanggal: '2026-11-05', alasan: 'Pecah',
      status: 'Selesai',
    ));

    // Verifikasi kredit retur terbit
    final hpRetur = r.db.store.hutangPiutangs['HTG-RETUR-R1'];
    expect(hpRetur, isNotNull);
    expect(hpRetur!.nominal, 1000000);
    // pihakId harus tersimpan di HutangPiutang
    expect(hpRetur.pihakId, 'C1', reason: 'pihakId harus tercatat saat retur customer');

    // Ganti nama customer
    r.db.store.customers['C1'] = const CustomerEntity(
      id: 'C1', namaCustomer: 'Toko Maju Jaya Abadi', phone: '08123',
    );

    // Buat invoice kedua untuk customer C1
    r.db.store.invoices['INV-2'] = const InvoiceEntity(
      id: 'INV-2', nomorInvoice: 'INV-002', tanggal: '2026-11-10',
      customerId: 'C1', subtotal: 2000000, diskonPersen: 0,
      diskonNominal: 0, downPayment: 0, totalAkhir: 2000000,
      remainingAmount: 2000000,
      statusPesanan: 'Disetujui', statusApproval: 'Disetujui',
    );

    // Hapus returBarangs dari memory untuk mensimulasikan data yang dicocokkan langsung dari HP
    r.db.store.returBarangs.clear();

    // Cek saldo kredit setelah ganti nama — harus tetap 1jt karena ada pihakId
    final sisaKredit = await r.kreditReturCustomer('C1');
    expect(sisaKredit, 1000000,
        reason: 'kredit retur harus tetap ditemukan setelah customer diganti nama lewat pihakId');

    // Pakai kredit retur di invoice kedua
    final dipakai = await r.pakaiKreditRetur('INV-2');
    expect(dipakai, 1000000);
  });
}
