import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  group('H8 (P2-8): Optimasi indeks O(N) pada posting jurnal', () {
    test('posting jurnal dengan 500 tasks dan references berjalan konsisten dan cepat', () async {
      FirestoreSyncManager.disableCloudForTesting = true;
      final r = IndopackRepository(AppDatabase());

      // Setup 500 tasks dan 500 cross references
      for (var i = 1; i <= 500; i++) {
        final taskId = 'TASK-$i';
        final invId = 'INV-$i';
        r.db.store.productionTasks[taskId] = ProductionTaskEntity(
          id: taskId,
          nomorTask: 'PRD-$i',
          kodeBarang: 'CUP-H8',
          namaBarang: 'Cup H8',
          qtyTarget: 1000,
          deadlineTanggal: '2026-11-20',
          deadlineJam: '17:00',
          urgency: 'Sedang',
          isAutoMTO: false,
          status: 'Proses',
        );
        r.db.taskInvoiceRefs.add(
          ProductionTaskInvoiceCrossRef(
            taskId: taskId,
            invoiceId: invId,
            qtyDefisit: 0,
          ),
        );
      }

      // Tambahkan mutasi retur supplier untuk verifikasi kreditReturPerMutasi
      r.db.stockMovements.add(
        const StockMovementEntity(
          id: 999,
          tanggal: '2026-11-15 10:00:00',
          kodeBarang: 'CUP-H8',
          tipe: 'RETUR_KELUAR',
          qty: 100,
          referensi: 'Retur ke supplier test',
          saldoSetelah: 900,
          hargaSatuan: 500.0,
        ),
      );
      r.db.store.hutangPiutangs['${prefixPiutangReturSupplier}999'] = const HutangPiutangEntity(
        id: '${prefixPiutangReturSupplier}999',
        tipe: 'PIUTANG',
        pihak: 'Supplier Test',
        nominal: 45000.0, // modal 50.000 vs piutang 45.000 => selisih 5.000
        tanggal: '2026-11-15',
      );

      final sw = Stopwatch()..start();
      final count = await r.postingJurnal('2026-11-15');
      sw.stop();

      expect(sw.elapsedMilliseconds, lessThan(2000),
          reason: 'Posting 500 items dengan indeks O(N) harus selesai < 2 detik');
      expect(count, greaterThan(0),
          reason: 'Harus ada jurnal yang terposting');

      // Verifikasi jurnal selisih retur berhasil terposting dengan selisih 5.000
      final jSelisih = r.db.store.jurnals.values
          .where((j) => j.kunci.startsWith('RETUR-SELISIH-999'))
          .firstOrNull;
      expect(jSelisih, isNotNull,
          reason: 'Jurnal selisih retur supplier harus terbit');
    });
  });
}
