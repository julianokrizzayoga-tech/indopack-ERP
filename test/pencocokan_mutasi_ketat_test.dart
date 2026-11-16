import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/helpers.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/core/mutasi_bayar.dart';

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

    test('J13: toleransi ±3 hari kerja lintas akhir pekan cocok, >3 hari kerja tidak cocok', () async {
      // Jumat 2026-11-06 vs Selasa 2026-11-10 = 2 hari kerja (Senin, Selasa) -> cocok
      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'CSH-JUMAT',
        tanggal: '2026-11-06',
        nominal: 750000,
        tipe: 'MASUK',
        kategori: 'Penjualan',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));
      // Senin 2026-11-02 vs Senin 2026-11-09 = 5 hari kerja -> di luar batas ±3 hari kerja
      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'CSH-LEWAT',
        tanggal: '2026-11-02',
        nominal: 880000,
        tipe: 'MASUK',
        kategori: 'Penjualan',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));

      await repo.imporMutasiBank(const [
        BarisMutasiBank(tanggal: '2026-11-10', nominal: 750000, masuk: true, keterangan: 'CR KLIRING WEEKEND'),
        BarisMutasiBank(tanggal: '2026-11-09', nominal: 880000, masuk: true, keterangan: 'CR TERLALU JAUH'),
      ], rekening: 'BCA');

      final mCocok = repo.db.bankMutations.firstWhere((m) => m.nominal == 750000);
      final mJauh = repo.db.bankMutations.firstWhere((m) => m.nominal == 880000);
      expect(mCocok.isMatched, isTrue);
      expect(mCocok.matchedTransactionId, 'CSH-JUMAT');
      expect(mJauh.isMatched, isFalse);
    });

    test('J13: dua mutasi Rp 2 juta dipasangkan 1-ke-1 ke dua invoice Rp 2 juta tanpa dobel pasang', () async {
      repo.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Toko Satu', bolehTanpaDp: true);
      repo.db.store.customers['C2'] = const CustomerEntity(id: 'C2', namaCustomer: 'Toko Dua', bolehTanpaDp: true);
      repo.db.store.invoices['INV-1'] = const InvoiceEntity(
        id: 'INV-1',
        nomorInvoice: 'INV/2611/001',
        tanggal: '2026-11-05',
        customerId: 'C1',
        subtotal: 2000000,
        totalAkhir: 2000000,
        remainingAmount: 2000000,
        statusApproval: 'Disetujui',
        statusPesanan: 'Dikirim',
      );
      repo.db.store.invoices['INV-2'] = const InvoiceEntity(
        id: 'INV-2',
        nomorInvoice: 'INV/2611/002',
        tanggal: '2026-11-06',
        customerId: 'C2',
        subtotal: 2000000,
        totalAkhir: 2000000,
        remainingAmount: 2000000,
        statusApproval: 'Disetujui',
        statusPesanan: 'Dikirim',
      );

      await repo.imporMutasiBank(const [
        BarisMutasiBank(tanggal: '2026-11-06', nominal: 2000000, masuk: true, keterangan: 'TRSF MASUK 2JT A'),
        BarisMutasiBank(tanggal: '2026-11-07', nominal: 2000000, masuk: true, keterangan: 'TRSF MASUK 2JT B'),
      ], rekening: 'BCA');

      final pasangan = repo.pasangkanMutasiKeInvoice();
      expect(pasangan.length, 2);
      expect(pasangan.values.map((i) => i.id).toSet(), {'INV-1', 'INV-2'});

      final terlunas = await repo.lunasiOtomatisDariMutasi();
      expect(terlunas, 2);
      expect(repo.db.bankMutations.every((m) => m.isMatched), isTrue);
      expect(repo.db.store.invoices['INV-1']!.remainingAmount, 0.0);
      expect(repo.db.store.invoices['INV-2']!.remainingAmount, 0.0);
    });
  });
}
