import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  group('H7 (P2-7): Field terstruktur sumber transaksi jurnal', () {
    test('HutangPiutangEntity dan StockMovementEntity mendukung sumberTipe, sumberId, dan invoiceId', () async {
      final hp = const HutangPiutangEntity(
        id: 'HP-TEST-01',
        tipe: 'HUTANG',
        pihak: 'Mitra Test',
        nominal: 50000.0,
        tanggal: '2026-11-15',
        sumberTipe: 'PRODUKSI',
        sumberId: 'TASK-101',
        invoiceId: 'INV-101',
      );

      expect(hp.sumberTipe, 'PRODUKSI');
      expect(hp.sumberId, 'TASK-101');
      expect(hp.invoiceId, 'INV-101');

      final map = hp.toFirestoreMap();
      expect(map['sumberTipe'], 'PRODUKSI');
      expect(map['sumberId'], 'TASK-101');
      expect(map['invoiceId'], 'INV-101');

      final hp2 = HutangPiutangEntity.fromFirestore('HP-TEST-01', map);
      expect(hp2.sumberTipe, 'PRODUKSI');
      expect(hp2.sumberId, 'TASK-101');
      expect(hp2.invoiceId, 'INV-101');

      final m = const StockMovementEntity(
        id: 1,
        tanggal: '2026-11-15 10:00:00',
        kodeBarang: 'CUP-01',
        tipe: 'KELUAR',
        qty: 10,
        referensi: 'Pemakaian produksi PRD-01',
        saldoSetelah: 90,
        sumberTipe: 'PRODUKSI',
        sumberId: 'PRD-01',
        invoiceId: 'INV-101',
      );

      expect(m.sumberTipe, 'PRODUKSI');
      expect(m.sumberId, 'PRD-01');
      expect(m.invoiceId, 'INV-101');
    });

    test('migrasiSumberTransaksiJurnal mengisi field terstruktur pada data lama', () async {
      final r = IndopackRepository(AppDatabase());

      r.db.store.productionTasks['TASK-01'] = const ProductionTaskEntity(
        id: 'TASK-01',
        nomorTask: 'PRD-TASK-01',
        kodeBarang: 'CUP-01',
        namaBarang: 'Cup 01',
        qtyTarget: 1000,
        deadlineTanggal: '2026-11-20',
        deadlineJam: '17:00',
        urgency: 'Sedang',
        isAutoMTO: false,
        status: 'Proses',
      );
      r.db.taskInvoiceRefs.add(
        ProductionTaskInvoiceCrossRef(taskId: 'TASK-01', invoiceId: 'INV-SABLON-01', qtyDefisit: 0),
      );

      // Data lama tanpa sumberTipe/invoiceId
      r.db.store.hutangPiutangs['HTG-SABLON-TASK-01'] = const HutangPiutangEntity(
        id: 'HTG-SABLON-TASK-01',
        tipe: 'HUTANG',
        pihak: 'Tukang Sablon',
        nominal: 50000.0,
        tanggal: '2026-11-15',
      );
      r.db.store.hutangPiutangs['HTG-FEE-INV-FEE-01'] = const HutangPiutangEntity(
        id: 'HTG-FEE-INV-FEE-01',
        tipe: 'HUTANG',
        pihak: 'Marketing A',
        nominal: 25000.0,
        tanggal: '2026-11-15',
      );

      r.db.stockMovements.add(const StockMovementEntity(
        id: 101,
        tanggal: '2026-11-15 10:00:00',
        kodeBarang: 'CUP-01',
        tipe: 'KELUAR',
        qty: 50,
        referensi: 'Pemakaian produksi PRD-TASK-01',
        saldoSetelah: 500,
      ));

      final migrated = await r.migrasiSumberTransaksiJurnal();
      expect(migrated, 3, reason: 'Tiga entitas lama harus dimigrasi');

      final hpSablon = r.db.store.hutangPiutangs['HTG-SABLON-TASK-01']!;
      expect(hpSablon.sumberTipe, 'PRODUKSI');
      expect(hpSablon.sumberId, 'TASK-01');
      expect(hpSablon.invoiceId, 'INV-SABLON-01');

      final hpFee = r.db.store.hutangPiutangs['HTG-FEE-INV-FEE-01']!;
      expect(hpFee.sumberTipe, 'INVOICE');
      expect(hpFee.sumberId, 'INV-FEE-01');
      expect(hpFee.invoiceId, 'INV-FEE-01');

      final mov = r.db.stockMovements.firstWhere((m) => m.id == 101);
      expect(mov.sumberTipe, 'PRODUKSI');
      expect(mov.sumberId, 'PRD-TASK-01');
      expect(mov.invoiceId, 'INV-SABLON-01');
    });
  });
}
