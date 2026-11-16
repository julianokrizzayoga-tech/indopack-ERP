import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/firestore_sync_manager.dart';
import 'package:gudangku/core/helpers.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/ui/app.dart';
import 'package:gudangku/ui/screens/uang.dart';

void main() {
  group('mutasiBank.parseSaldo', () {
    test('mutasiBank.parseSaldo: membaca kolom saldo bila ada pada format debit kredit', () {
      const csv = '''Tanggal;Keterangan;Debit;Kredit;Saldo
01/11/2026;Setoran Modal;0;10.000.000;10.000.000,00
02/11/2026;Beli Bahan;2.500.000;0;7.500.000,00''';

      final hasil = ImporMutasiBank.parseCsv(csv);
      expect(hasil.length, 2);
      expect(hasil[0].tanggal, '2026-11-01');
      expect(hasil[0].nominal, 10000000);
      expect(hasil[0].masuk, isTrue);
      expect(hasil[0].saldo, 10000000.0);

      expect(hasil[1].tanggal, '2026-11-02');
      expect(hasil[1].nominal, 2500000);
      expect(hasil[1].masuk, isFalse);
      expect(hasil[1].saldo, 7500000.0);
    });

    test('mutasiBank.parseSaldo: membaca kolom balance pada format satu kolom jumlah', () {
      const csv = '''Date,Description,Amount,Balance
2026-11-05,Payment IN,5000000 CR,15000000
2026-11-06,Electricity,250000 DB,14750000''';

      final hasil = ImporMutasiBank.parseCsv(csv);
      expect(hasil.length, 2);
      expect(hasil[0].nominal, 5000000);
      expect(hasil[0].masuk, isTrue);
      expect(hasil[0].saldo, 15000000.0);

      expect(hasil[1].nominal, 250000);
      expect(hasil[1].masuk, isFalse);
      expect(hasil[1].saldo, 14750000.0);
    });

    test('mutasiBank.parseSaldoTanpaKolom: kolom saldo bernilai null jika tidak ada di csv', () {
      const csv = '''Tanggal,Keterangan,Jumlah
2026-11-01,Transfer Masuk,1000000 CR
2026-11-02,Biaya Adm,15000 DB''';

      final hasil = ImporMutasiBank.parseCsv(csv);
      expect(hasil.length, 2);
      expect(hasil[0].saldo, isNull);
      expect(hasil[1].saldo, isNull);
    });
  });

  group('mutasiBank.cekSaldoKoran', () {
    late IndopackRepository repo;

    setUp(() {
      repo = IndopackRepository(AppDatabase());
      repo.db.bankMutations.clear();
      repo.db.store.cashflowTransactions.clear();
    });

    test('mutasiBank.cekSaldoKoran: menghitung saldo bank vs saldo app dan selisih pada tanggal mutasi terakhir', () async {
      await repo.imporMutasiBank(const [
        BarisMutasiBank(tanggal: '2026-11-01', nominal: 10000000, masuk: true, keterangan: 'SETORAN', saldo: 10000000),
        BarisMutasiBank(tanggal: '2026-11-03', nominal: 2000000, masuk: false, keterangan: 'BELI STOK', saldo: 8000000),
      ], rekening: 'BCA');

      // Transaksi app sampai tanggal 2026-11-03
      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'TX-1',
        tanggal: '2026-11-01',
        nominal: 10000000,
        kategori: 'Saldo Awal',
        tipe: 'MASUK',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));
      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'TX-2',
        tanggal: '2026-11-02',
        nominal: 1500000,
        kategori: 'Bahan Baku',
        tipe: 'KELUAR',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));
      // Transaksi sesudah tanggal 2026-11-03 tidak boleh dihitung
      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'TX-3',
        tanggal: '2026-11-04',
        nominal: 500000,
        kategori: 'Listrik',
        tipe: 'KELUAR',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));

      final info = repo.cekSaldoRekeningKoran('BCA');
      expect(info, isNotNull);
      expect(info!.rekening, 'BCA');
      expect(info.tanggal, '2026-11-03');
      expect(info.saldoBank, 8000000.0);
      // Saldo app per 2026-11-03 = 10.000.000 - 1.500.000 = 8.500.000
      expect(info.saldoApp, 8500000.0);
      // Selisih = 8.000.000 - 8.500.000 = -500.000
      expect(info.selisih, -500000.0);
    });

    test('mutasiBank.cekSaldoKoranCocok: selisih bernilai 0 bila saldo bank cocok dengan saldo app', () async {
      await repo.imporMutasiBank(const [
        BarisMutasiBank(tanggal: '2026-11-01', nominal: 5000000, masuk: true, keterangan: 'SALDO AWAL', saldo: 5000000),
      ], rekening: 'Mandiri');

      await repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'TX-M1',
        tanggal: '2026-11-01',
        nominal: 5000000,
        kategori: 'Saldo Awal',
        tipe: 'MASUK',
        sumberDana: 'Mandiri',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      ));

      final info = repo.cekSaldoRekeningKoran('Mandiri');
      expect(info, isNotNull);
      expect(info!.saldoBank, 5000000.0);
      expect(info.saldoApp, 5000000.0);
      expect(info.selisih, 0.0);
    });
  });

  group('mutasiBank.tampilanRekonsiliasi', () {
    setUpAll(() async {
      final dir = await Directory.systemTemp.createTemp('gk_saldo_test');
      await gk.initUntukTes(dir.path);
    });

    testWidgets('mutasiBank.tampilanRekonsiliasi: menampilkan saldo bank vs saldo app di layar rekonsiliasi', (tester) async {
      gk.db.bankMutations.clear();
      gk.db.store.cashflowTransactions.clear();
      await tester.runAsync(() => gk.repo.imporMutasiBank(const [
        BarisMutasiBank(tanggal: '2026-11-10', nominal: 1000000, masuk: true, keterangan: 'TEST CR', saldo: 10000000),
      ], rekening: 'BCA'));

      await tester.runAsync(() => gk.repo.recordManualCashflow(CashflowTransactionEntity(
        id: 'TX-UI',
        tanggal: '2026-11-10',
        nominal: 9500000,
        kategori: 'Saldo Awal',
        tipe: 'MASUK',
        sumberDana: 'BCA',
        metodePembayaran: 'Transfer Bank',
        statusApproval: 'Disetujui',
      )));

      await tester.pumpWidget(const MaterialApp(home: RekonsiliasiScreen()));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.textContaining('Saldo bank Rp 10.000.000 vs saldo app Rp 9.500.000, selisih Rp 500.000'), findsOneWidget);
    });
  });

  test('J14: cekSaldoRekeningKoran menyertakan daftar mutasi belumCocok dan imporMutasiBank menyinkronkan mutasi', () async {
    final mockSync = MockSyncService();
    FirestoreSyncManager.serviceOverride = mockSync;
    addTearDown(() => FirestoreSyncManager.serviceOverride = null);

    final repo = IndopackRepository(AppDatabase());
    await repo.recordManualCashflow(CashflowTransactionEntity(
      id: 'TX-COCOK',
      tanggal: '2026-11-01',
      nominal: 10000000,
      kategori: 'Saldo Awal',
      tipe: 'MASUK',
      sumberDana: 'BCA',
      metodePembayaran: 'Transfer Bank',
      statusApproval: 'Disetujui',
    ));

    await repo.imporMutasiBank(const [
      BarisMutasiBank(tanggal: '2026-11-01', nominal: 10000000, masuk: true, keterangan: 'SETORAN', saldo: 10000000),
      BarisMutasiBank(tanggal: '2026-11-03', nominal: 500000, masuk: false, keterangan: 'BIAYA ADM BELUM DICATAT', saldo: 9500000),
    ], rekening: 'BCA');

    final info = repo.cekSaldoRekeningKoran('BCA');
    expect(info, isNotNull);
    expect(info!.selisih, -500000.0);
    expect(info.belumCocok.length, 1);
    expect(info.belumCocok.single.nominal, 500000);
    expect(info.belumCocok.single.keterangan, contains('BIAYA ADM BELUM DICATAT'));

    // Mutasi bank yang baru diimpor ikut disinkronkan melalui SyncService / FirestoreSyncManager
    expect(mockSync.ops.where((o) => o.collection == 'bank_mutations').length, 2);
  });
}
