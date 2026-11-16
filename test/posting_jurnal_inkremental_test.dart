import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.serviceOverride = null;
  });

  test('I4: ChangeLog melacak jurnalDirty & mutasiStokDirty dan bersihkanJurnalDirty', () async {
    final db = AppDatabase();
    db.store.invoices['INV-1'] = const InvoiceEntity(
      id: 'INV-1',
      nomorInvoice: 'INV/001',
      tanggal: '2026-11-10',
      customerId: 'C1',
    );
    expect(db.log.jurnalDirty['invoices'], contains('INV-1'));
    expect(db.log.mutasiStokDirty, isFalse);

    db.stockMovements.add(const StockMovementEntity(
      id: 1,
      tanggal: '2026-11-10',
      kodeBarang: 'CUP',
      tipe: 'MASUK',
      qty: 10,
      referensi: 'Uji',
      saldoSetelah: 10,
    ));
    expect(db.log.mutasiStokDirty, isTrue);

    db.log.bersihkanJurnalDirty();
    expect(db.log.jurnalDirty, isEmpty);
    expect(db.log.mutasiStokDirty, isFalse);
  });

  test('I4: postingJurnalInkremental lewati saat bersih, hitung delta saat 1 transaksi berubah, hasil identik penuh', () async {
    final repoInc = IndopackRepository(AppDatabase());
    final repoFull = IndopackRepository(AppDatabase());

    Future<void> seedAwal(IndopackRepository r) async {
      await r.saveProduct(
        const ProductEntity(
          kodeBarang: 'CUP12',
          namaBarang: 'Cup 12oz',
          stockQty: 1000,
          hargaBeli: 100,
          moq: 0,
        ),
        isNew: true,
      );
      await r.saveCustomer(
        const CustomerEntity(id: 'C1', namaCustomer: 'Toko Satu'),
      );
      for (var i = 1; i <= 5; i++) {
        await r.createInvoiceAtomic(
          InvoiceEntity(
            id: 'INV-$i',
            nomorInvoice: 'INV/00$i',
            tanggal: '2026-11-0$i',
            tanggalKirim: '2026-11-0$i',
            customerId: 'C1',
            subtotal: 100000.0 * i,
            totalAkhir: 100000.0 * i,
            statusApproval: 'Disetujui',
          ),
          [
            InvoiceItemEntity(
              id: 'IT-$i',
              invoiceId: 'INV-$i',
              kodeBarang: 'CUP12',
              namaBarang: 'Cup 12oz',
              qty: 100,
              hargaSatuan: 1000.0 * i,
              subtotal: 100000.0 * i,
              totalModalPerPcs: 100,
            ),
          ],
        );
      }
      r.db.store.cashflowTransactions['KAS-1'] = const CashflowTransactionEntity(
        id: 'KAS-1',
        tanggal: '2026-11-06',
        tipe: 'KELUAR',
        kategori: 'Listrik',
        nominal: 250000,
        keterangan: 'Bayar listrik',
      );
    }

    await seedAwal(repoInc);
    await seedAwal(repoFull);

    final posted1 = await repoInc.postingJurnalInkremental('2026-11-15');
    expect(posted1, greaterThan(0));
    expect(repoInc.jumlahRencanaTerakhir, greaterThanOrEqualTo(6));
    expect(repoInc.db.log.jurnalDirty, isEmpty);

    // Panggil lagi tanpa perubahan -> 0 rencana dihitung ulang, 0 jurnal diposting
    final postedIdle = await repoInc.postingJurnalInkremental('2026-11-15');
    expect(postedIdle, 0);
    expect(repoInc.jumlahRencanaTerakhir, 0);

    // Tambah 1 cashflow baru -> hanya 1 entitas yang dihitung ulang
    const txBaru = CashflowTransactionEntity(
      id: 'KAS-2',
      tanggal: '2026-11-12',
      tipe: 'KELUAR',
      kategori: 'Gaji',
      nominal: 500000,
      keterangan: 'Gaji harian',
    );
    repoInc.db.store.cashflowTransactions['KAS-2'] = txBaru;
    repoFull.db.store.cashflowTransactions['KAS-2'] = txBaru;

    final postedDelta = await repoInc.postingJurnalInkremental('2026-11-15');
    expect(postedDelta, 1);
    expect(repoInc.jumlahRencanaTerakhir, 1);

    await repoFull.postingJurnal('2026-11-15');

    // Paritas penuh 100% terhadap postingJurnal penuh
    final incLap = await repoInc.laporanJurnal('2026-11-01', '2026-11-30');
    final fullLap = await repoFull.laporanJurnal('2026-11-01', '2026-11-30');
    expect(incLap, isNotNull);
    expect(fullLap, isNotNull);
    expect(
      {for (final s in incLap!.laporan.neracaSaldo) s.akun: s.saldo},
      {for (final s in fullLap!.laporan.neracaSaldo) s.akun: s.saldo},
    );
  });
}
