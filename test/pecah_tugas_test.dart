import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';

void main() {
  late IndopackRepository repo;

  setUp(() {
    repo = IndopackRepository(AppDatabase());
  });

  test('pecah_tugas.jam: screen hanya dihitung di lot pertama', () async {
    const aturan = JadwalAturan(
      jamScreenBaru: 2.0,
      jamScreenAda: 1.0,
      pcsPerJamCup: 1000,
    );
    await repo.saveCompanyProfile((repo.db.store.companyProfile ?? const CompanyProfileEntity()).copyWith(
      jamScreenBaru: 2.0,
      jamScreenAda: 1.0,
      pcsPerJamCup: 1000,
      jamKerjaPerHari: 10.0,
    ));

    const taskAwal = ProductionTaskEntity(
      id: 'TASK-BESAR',
      nomorTask: 'PRD-100',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 12oz',
      qtyTarget: 10000,
      deadlineTanggal: '2026-10-25',
      status: 'Menunggu',
      logoBaru: true,
    );
    await repo.saveProductionTask(taskAwal);

    // Sebelum dipecah: 2 jam screen + 10 jam cetak = 12 jam
    final jamAwal = repo.jamTask(taskAwal, aturan);
    expect(jamAwal, closeTo(12.0, 1e-9));

    // Pecah menjadi 2 lot: [6000, 4000]
    final hasilLot = await repo.pecahTugasProduksi('TASK-BESAR', [6000, 4000]);
    expect(hasilLot.length, 2);

    final lot1 = repo.db.store.productionTasks['TASK-BESAR']!;
    final lot2 = repo.db.store.productionTasks['TASK-BESAR_L2']!;

    expect(lot1.nomorTask, 'PRD-100/L1');
    expect(lot1.qtyTarget, 6000);
    expect(lot1.logoBaru, isTrue);

    expect(lot2.nomorTask, 'PRD-100/L2');
    expect(lot2.qtyTarget, 4000);
    expect(lot2.ikutTugas, lot1.id);

    // Jam Lot 1: 2 jam screen + 6 jam cetak = 8 jam
    final jamLot1 = repo.jamTask(lot1, aturan);
    expect(jamLot1, closeTo(8.0, 1e-9));

    // Jam Lot 2: screen 0 (karena ikutTugas merujuk lot 1 yang belum selesai) + 4 jam cetak = 4 jam
    final jamLot2 = repo.jamTask(lot2, aturan);
    expect(jamLot2, closeTo(4.0, 1e-9));

    // Total jam gabungan lot 1 + lot 2 tetap 12 jam (screen hanya dihitung 1x di lot pertama)
    expect(jamLot1 + jamLot2, closeTo(12.0, 1e-9));
  });

  test('pecah_tugas.invoice: tautan ke invoice disalin untuk semua lot pecahan', () async {
    const inv = InvoiceEntity(
      id: 'INV-1',
      nomorInvoice: 'INV-001',
      tanggal: '2026-10-21',
      customerId: 'CUST-1',
      statusApproval: 'Disetujui',
      statusPesanan: 'Diproses',
      produksiTanpaDp: true,
    );
    repo.db.store.invoices[inv.id] = inv;

    const task = ProductionTaskEntity(
      id: 'T-INV',
      nomorTask: 'PRD-200',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 12oz',
      qtyTarget: 8000,
      deadlineTanggal: '2026-10-25',
      status: 'Menunggu',
    );
    await repo.saveProductionTask(task);

    // Tautkan task ke invoice
    final refAwal = ProductionTaskInvoiceCrossRef(
      taskId: task.id,
      invoiceId: inv.id,
      qtyDefisit: 8000,
    );
    repo.db.taskInvoiceRefs.add(refAwal);

    // Pecah menjadi 3 lot: [3000, 3000, 2000]
    final pecahan = await repo.pecahTugasProduksi('T-INV', [3000, 3000, 2000]);
    expect(pecahan.length, 3);

    final refsInv = repo.db.taskInvoiceRefs.where((r) => r.invoiceId == 'INV-1').toList();
    expect(refsInv.length, 3);
    expect(refsInv.map((r) => r.taskId).toSet(), {'T-INV', 'T-INV_L2', 'T-INV_L3'});
    expect(refsInv.firstWhere((r) => r.taskId == 'T-INV').qtyDefisit, 3000);
    expect(refsInv.firstWhere((r) => r.taskId == 'T-INV_L2').qtyDefisit, 3000);
    expect(refsInv.firstWhere((r) => r.taskId == 'T-INV_L3').qtyDefisit, 2000);

    // Jika baru 1 lot selesai, invoice belum siap kirim
    await repo.saveProductionTask(repo.db.store.productionTasks['T-INV']!.copyWith(status: 'Selesai'));
    expect(repo.siapDikirim(inv), isFalse);

    // Jika lot 2 selesai tapi lot 3 belum, belum siap kirim
    await repo.saveProductionTask(repo.db.store.productionTasks['T-INV_L2']!.copyWith(status: 'Selesai'));
    expect(repo.siapDikirim(inv), isFalse);

    // Jika semua lot selesai, invoice siap kirim
    await repo.saveProductionTask(repo.db.store.productionTasks['T-INV_L3']!.copyWith(status: 'Selesai'));
    expect(repo.siapDikirim(inv), isTrue);
  });

  test('pecah_tugas.validasi: menolak lot kurang dari 2 atau total qty tidak sama', () async {
    const task = ProductionTaskEntity(
      id: 'T-VAL',
      nomorTask: 'PRD-300',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 12oz',
      qtyTarget: 5000,
      deadlineTanggal: '2026-10-25',
      status: 'Menunggu',
    );
    await repo.saveProductionTask(task);

    // Kurang dari 2 lot
    expect(() => repo.pecahTugasProduksi('T-VAL', [5000]), throwsArgumentError);

    // Total tidak sama dengan qty target
    expect(() => repo.pecahTugasProduksi('T-VAL', [2000, 2000]), throwsArgumentError);

    // Qty lot <= 0
    expect(() => repo.pecahTugasProduksi('T-VAL', [5000, 0]), throwsArgumentError);
  });

  test('pecah_tugas.kapasitas: isOrderBesar bernilai true saat jam melebihi 2 hari kapasitas', () {
    const aturan = JadwalAturan(jamKerjaPerHari: 10.0);
    // 2 hari kapasitas = 20 jam
    expect(repo.isOrderBesar(19.5, aturan), isFalse);
    expect(repo.isOrderBesar(20.0, aturan), isFalse);
    expect(repo.isOrderBesar(20.5, aturan), isTrue);
  });

  test('J5: order 50.000 pcs memberi peringatan > 2 hari dan lot 2-3 tetap nol screen setelah lot 1 selesai', () async {
    const aturan = JadwalAturan(
      jamScreenBaru: 2.0,
      jamScreenAda: 1.0,
      pcsPerJamCup: 1000,
      jamKerjaPerHari: 8.0,
    );
    const task = ProductionTaskEntity(
      id: 'T-50K',
      nomorTask: 'PRD-500',
      kodeBarang: 'CUP-1',
      namaBarang: 'Cup 14oz',
      qtyTarget: 50000,
      deadlineTanggal: '2026-10-30',
      status: 'Menunggu',
      logoBaru: true,
    );
    await repo.saveProductionTask(task);

    // Peringatan muncul karena 52 jam > 16 jam (2 hari kapasitas)
    final peringatan = repo.peringatanOrderBesar(task, aturan);
    expect(peringatan, isNotNull);
    expect(peringatan, contains('2 hari'));

    final pecahan = await repo.pecahTugasProduksi('T-50K', [20000, 20000, 10000]);
    expect(pecahan.length, 3);

    // Tandai Lot 1 selesai: Lot 2 dan Lot 3 tidak boleh mendapat jam screen lagi
    await repo.saveProductionTask(pecahan[0].copyWith(status: 'Selesai'));

    final jam1 = repo.jamTask(repo.db.store.productionTasks['T-50K']!, aturan);
    final jam2 = repo.jamTask(repo.db.store.productionTasks['T-50K_L2']!, aturan);
    final jam3 = repo.jamTask(repo.db.store.productionTasks['T-50K_L3']!, aturan);

    expect(jam1, closeTo(22.0, 1e-9)); // 2 jam screen + 20 jam cetak
    expect(jam2, closeTo(20.0, 1e-9)); // 0 jam screen + 20 jam cetak
    expect(jam3, closeTo(10.0, 1e-9)); // 0 jam screen + 10 jam cetak
    expect(jam1 + jam2 + jam3, closeTo(52.0, 1e-9));
  });
}
