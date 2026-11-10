import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/helpers.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/core/mutasi_bank.dart';

void main() {
  group('rekonsiliasi.pencocokanKetat', () {
    late IndopackRepository repo;

    setUp(() {
      repo = IndopackRepository(AppDatabase());
      repo.db.bankMutations.clear();
      repo.db.store.cashflowTransactions.clear();
    });

    test('rekonsiliasi.pencocokanTunggal: satu calon pasangan kas dicocokkan otomatis', () async {
      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'CSH-1',
        tanggal: '2026-11-05',
        nominal: 250000,
        tipe: 'MASUK',
        kategori: 'Penjualan',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));

      await repo.imporMutasiBank(const [
        BarisMutasiBank(tanggal: '2026-11-05', nominal: 250000, masuk: true, keterangan: 'TRSF DARI PELANGGAN A'),
      ], rekening: 'BCA');

      final mutasi = repo.db.bankMutations.single;
      expect(mutasi.isMatched, isTrue);
      expect(mutasi.matchedTransactionId, 'CSH-1');
    });

    test('rekonsiliasi.pencocokanGanda: bila ada >1 kas calon pasangan, jangan pasangkan otomatis', () async {
      // Dua transaksi kas pada tanggal dan nominal sama
      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'CSH-A',
        tanggal: '2026-11-05',
        nominal: 100000,
        tipe: 'MASUK',
        kategori: 'Penjualan Kopi',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));
      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'CSH-B',
        tanggal: '2026-11-05',
        nominal: 100000,
        tipe: 'MASUK',
        kategori: 'Penjualan Teh',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));

      // Satu baris mutasi bank diimpor
      await repo.imporMutasiBank(const [
        BarisMutasiBank(tanggal: '2026-11-05', nominal: 100000, masuk: true, keterangan: 'TRSF MASUK 100RB'),
      ], rekening: 'BCA');

      final mutasi = repo.db.bankMutations.single;
      expect(mutasi.isMatched, isFalse, reason: 'Ada 2 kas calon pasangan, tidak boleh dipasangkan otomatis');
      expect(mutasi.matchedTransactionId, isNull);

      final calon = repo.calonPasanganKas(mutasi);
      expect(calon.length, 2);
      expect(calon.map((c) => c.id).toSet(), {'CSH-A', 'CSH-B'});
    });

    test('rekonsiliasi.pasangkanManual: admin memilih pasangan kas secara manual dan mutasi menjadi cocok', () async {
      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'CSH-X1',
        tanggal: '2026-11-05',
        nominal: 50000,
        tipe: 'KELUAR',
        kategori: 'Bensin',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));
      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'CSH-X2',
        tanggal: '2026-11-05',
        nominal: 50000,
        tipe: 'KELUAR',
        kategori: 'Parkir',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));

      await repo.imporMutasiBank(const [
        BarisMutasiBank(tanggal: '2026-11-05', nominal: 50000, masuk: false, keterangan: 'DEBIT BENSIN SPBU'),
      ], rekening: 'BCA');

      final mutasi = repo.db.bankMutations.single;
      expect(mutasi.isMatched, isFalse);

      // Admin memasangkan dengan CSH-X1 secara manual
      await repo.pasangkanMutasiDenganKas(mutasi.id, 'CSH-X1');

      final mutasiSetelah = repo.db.bankMutations.single;
      expect(mutasiSetelah.isMatched, isTrue);
      expect(mutasiSetelah.matchedTransactionId, 'CSH-X1');

      // Jalankan rekonsiliasi ulang, pastikan pasangan tetap tersimpan
      await repo.runPersistentBankReconciliation();
      final mutasiFinal = repo.db.bankMutations.single;
      expect(mutasiFinal.isMatched, isTrue);
      expect(mutasiFinal.matchedTransactionId, 'CSH-X1');
    });
  });
}
