import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() => FirestoreSyncManager.disableCloudForTesting = true);

  test('J12: cek konsistensi Piutang Usaha vs sisa invoice menyebut nomor invoice penyebab selisih', () async {
    final r = IndopackRepository(AppDatabase());

    r.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Toko Satu', bolehTanpaDp: true);
    r.db.store.customers['C2'] = const CustomerEntity(id: 'C2', namaCustomer: 'Toko Dua', bolehTanpaDp: true);

    await r.saveProduct(
      const ProductEntity(kodeBarang: 'CUP-1', namaBarang: 'Cup 1', hargaBeli: 100, harga: 200, stockQty: 2000),
      isNew: true,
    );
    await r.recordIncomingStockBatch(
      kodeBarang: 'CUP-1',
      qty: 2000,
      hppSatuan: 100,
      noPoOrRef: 'STOK-AWAL',
    );

    // INV-OK normal: terkirim 1.000 x 200 = 200.000, dijurnal seimbang
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-OK',
        nomorInvoice: 'INV/2611/001',
        tanggal: '2026-11-05',
        customerId: 'C1',
        subtotal: 200000,
        totalAkhir: 200000,
        statusPesanan: 'Diproses',
        createdAt: 1,
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-OK',
          invoiceId: 'INV-OK',
          no: 1,
          kodeBarang: 'CUP-1',
          namaBarang: 'Cup 1',
          qty: 1000,
          hargaSatuan: 200,
          subtotal: 200000,
          printSablon: 'Polos',
        ),
      ],
    );
    await r.approveInvoice('INV-OK');
    await r.kirimPesanan(invoiceId: 'INV-OK', namaKurir: 'Kurir', fotoKurir: 'sj.jpg', tanggal: '2026-11-06');

    // INV-BERMASALAH: terkirim 500 x 200 = 100.000, lalu ada jurnal piutang salah nominal pada 1200
    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-SLH',
        nomorInvoice: 'INV/2611/002',
        tanggal: '2026-11-07',
        customerId: 'C2',
        subtotal: 100000,
        totalAkhir: 100000,
        statusPesanan: 'Diproses',
        createdAt: 2,
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-SLH',
          invoiceId: 'INV-SLH',
          no: 1,
          kodeBarang: 'CUP-1',
          namaBarang: 'Cup 1',
          qty: 500,
          hargaSatuan: 200,
          subtotal: 100000,
          printSablon: 'Polos',
        ),
      ],
    );
    await r.approveInvoice('INV-SLH');
    await r.kirimPesanan(invoiceId: 'INV-SLH', namaKurir: 'Kurir', fotoKurir: 'sj2.jpg', tanggal: '2026-11-08');

    await r.postingJurnal('2026-11-30');

    // Simulasikan selisih pada akun 1200 khusus untuk INV-SLH (misal jurnal koreksi manual +50.000)
    r.db.store.jurnals['J-KOREKSI-1200'] = JurnalEntity(
      id: 'J-KOREKSI-1200',
      kunci: 'MANUAL-KOREKSI',
      versi: 1,
      tanggal: '2026-11-10',
      referensi: 'INV/2611/002',
      keterangan: 'Koreksi salah nominal',
      dibalikDari: null,
      sidikJari: '',
    );
    r.db.store.jurnalBaris.addAll([
      JurnalBarisEntity(id: 'JK-1', jurnalId: 'J-KOREKSI-1200', akun: Akun.PIUTANG_USAHA, debit: 50000, kredit: 0, pesanan: 'INV-SLH'),
      JurnalBarisEntity(id: 'JK-2', jurnalId: 'J-KOREKSI-1200', akun: Akun.PENDAPATAN_LAIN, debit: 0, kredit: 50000, pesanan: 'INV-SLH'),
    ]);

    final lap = (await r.laporanJurnal('2026-11-01', '2026-11-30'))!;
    final cekPiutang = lap.cek.firstWhere((c) => c.nama == 'Piutang Usaha vs sisa invoice');

    expect(cekPiutang.cocok, isFalse);
    expect(cekPiutang.selisih, closeTo(50000.0, 1.0));
    expect(cekPiutang.catatan, contains('INV/2611/002'));
    expect(cekPiutang.catatan, isNot(contains('INV/2611/001')));
  });
}
