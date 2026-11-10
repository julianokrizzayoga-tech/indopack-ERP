import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/kategori_kas.dart';
import 'package:gudangku/main.dart';

void main() {
  CashflowTransactionEntity kas(String id, String kategori, {String tipe = 'KELUAR', String? invoiceId}) =>
      CashflowTransactionEntity(id: id, tanggal: '2026-11-01', nominal: 1, kategori: kategori, tipe: tipe, metodePembayaran: 'Transfer Bank', keterangan: '-', invoiceId: invoiceId);

  test('kategori.sering: terbanyak dulu, seri dimenangkan yang terakhir dipakai, kas invoice tidak ikut', () {
    final l = [
      kas('1', 'Listrik'), kas('2', 'Listrik'), kas('3', 'Gaji'), kas('4', 'Sewa'), kas('5', 'Gaji'), kas('6', 'Listrik'),
      kas('7', 'Penjualan', tipe: 'MASUK', invoiceId: 'I'), kas('8', 'Bunga bank', tipe: 'MASUK'),
    ];
    expect(urutKategoriSering(l, false), ['Listrik', 'Gaji', 'Sewa']);
    expect(urutKategoriSering(l, true), ['Bunga bank']);
  });

  test('kategori.mutasi: saran mutasi memakai kategori tersering untuk kata kunci yang sama', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final r = IndopackRepository(AppDatabase());
    await r.imporMutasiBank(const [
      BarisMutasiBank(tanggal: '2026-11-01', nominal: 100, masuk: false, keterangan: 'TRSF DB PLN 1'),
      BarisMutasiBank(tanggal: '2026-11-02', nominal: 200, masuk: false, keterangan: 'TRSF DB PLN 2'),
      BarisMutasiBank(tanggal: '2026-11-03', nominal: 300, masuk: false, keterangan: 'TRSF DB PLN 3'),
      BarisMutasiBank(tanggal: '2026-11-04', nominal: 400, masuk: false, keterangan: 'TRSF DB PLN 4'),
    ], rekening: 'BCA');
    final m = r.db.bankMutations;
    await r.catatMutasiKeKas([
      (mutasiId: m[0].id, kategori: 'Listrik', keterangan: ''),
      (mutasiId: m[1].id, kategori: 'Listrik', keterangan: ''),
      (mutasiId: m[2].id, kategori: 'Lainnya', keterangan: ''), // sekali salah pilih
    ]);
    expect(r.saranKategoriMutasi(r.db.bankMutations[3]), 'Listrik');
  });

  test('mutasi.tutupBuku: satu baris di periode tutup buku membatalkan seluruh catat massal', () async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final r = IndopackRepository(AppDatabase());
    await r.tutupBuku('2026-10-31', '2026-11-05');
    await r.imporMutasiBank(const [
      BarisMutasiBank(tanggal: '2026-11-03', nominal: 100, masuk: false, keterangan: 'TRSF DB PLN'),
      BarisMutasiBank(tanggal: '2026-10-30', nominal: 200, masuk: false, keterangan: 'TRSF DB SEWA'),
    ], rekening: 'BCA');
    final m = r.db.bankMutations;
    await expectLater(
      r.catatMutasiKeKas([(mutasiId: m[0].id, kategori: 'Listrik', keterangan: ''), (mutasiId: m[1].id, kategori: 'Sewa', keterangan: '')]),
      throwsArgumentError,
    );
    expect(r.db.store.cashflowTransactions, isEmpty, reason: 'tidak ada yang tercatat setengah jalan');
  });
}
