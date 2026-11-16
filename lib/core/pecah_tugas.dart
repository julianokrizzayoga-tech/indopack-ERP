import 'entities.dart';
import 'firestore_sync_manager.dart';
import 'indopack_repository.dart';
import 'jadwal_produksi.dart';

extension PecahTugas on IndopackRepository {
  /// Memeriksa apakah satu order melebihi 2 hari kapasitas kerja.
  bool isOrderBesar(double jamPesanan, [JadwalAturan? aturan]) {
    final a = aturan ?? aturanJadwal(db.store.companyProfile);
    final batas2Hari = 2 * a.jamKerjaPerHari;
    return jamPesanan > batas2Hari;
  }

  /// Peringatan jika [task] memakan kapasitas produksi lebih dari 2 hari kerja dan disarankan dipecah per lot.
  String? peringatanOrderBesar(ProductionTaskEntity task, [JadwalAturan? aturan]) {
    final a = aturan ?? aturanJadwal(db.store.companyProfile);
    final jam = jamTask(task, a);
    if (!isOrderBesar(jam, a)) return null;
    final batasHari = 2 * a.jamKerjaPerHari;
    return 'Order besar (${jam.toStringAsFixed(1)} jam > kapasitas 2 hari ${batasHari.toStringAsFixed(1)} jam). Disarankan pecah menjadi beberapa lot.';
  }

  /// Memecah satu tugas produksi menjadi beberapa lot.
  /// [lotQty] adalah daftar target qty untuk tiap pecahan (minimal 2 lot, tiap lot > 0).
  /// Total qty dari seluruh lot harus sama persis dengan sisa target tugas asli (qtyTarget - qtyJadi).
  ///
  /// Screen hanya dihitung di lot pertama. Lot berikutnya diberi `ikutTugas` menunjuk ke lot pertama
  /// sehingga di antrean produksi diletakkan tepat setelah lot pertama dan jam screen-nya 0.
  /// Tautan `taskInvoiceRefs` disalin untuk tiap lot baru dan sisa qty disesuaikan.
  Future<List<ProductionTaskEntity>> pecahTugasProduksi(String taskId, List<int> lotQty) async {
    if (lotQty.length < 2) {
      throw ArgumentError('Minimal harus dipecah menjadi 2 lot');
    }
    for (final q in lotQty) {
      if (q <= 0) throw ArgumentError('Jumlah tiap lot harus lebih dari 0');
    }
    final taskAsli = db.store.productionTasks[taskId];
    if (taskAsli == null) {
      throw ArgumentError('Tugas tidak ditemukan: $taskId');
    }
    final statusLower = taskAsli.status.toLowerCase();
    if (statusLower == 'selesai' || statusLower == 'dibatalkan' || statusLower == 'cancelled') {
      throw StateError('Tugas sudah selesai atau dibatalkan, tidak bisa dipecah');
    }
    final sisaTarget = taskAsli.qtyTarget - taskAsli.qtyJadi;
    final totalLot = lotQty.fold<int>(0, (a, b) => a + b);
    if (totalLot != sisaTarget) {
      throw ArgumentError('Total lot ($totalLot) harus sama dengan sisa target ($sisaTarget)');
    }

    // Ambil semua referensi invoice terkait tugas asli
    final refs = db.taskInvoiceRefs.where((r) => r.taskId == taskId).toList();

    final hasil = <ProductionTaskEntity>[];

    // Lot 1 memperbarui tugas asli
    final lot1Qty = taskAsli.qtyJadi + lotQty[0];
    final nomorInduk = taskAsli.nomorTask.contains('/L')
        ? taskAsli.nomorTask.split('/L').first
        : taskAsli.nomorTask;
    final task1 = taskAsli.copyWith(
      nomorTask: '$nomorInduk/L1',
      qtyTarget: lot1Qty,
    );
    await saveProductionTask(task1);
    hasil.add(task1);

    // Update qtyDefisit pada refs untuk lot 1
    for (final r in refs) {
      final index = db.taskInvoiceRefs.indexOf(r);
      if (index >= 0) {
        db.taskInvoiceRefs[index] = ProductionTaskInvoiceCrossRef(
          taskId: r.taskId,
          invoiceId: r.invoiceId,
          qtyDefisit: lot1Qty,
        );
      }
    }

    // Lot 2, 3, dst
    for (var i = 1; i < lotQty.length; i++) {
      final lotNum = i + 1;
      final lotId = '${taskId}_L$lotNum';
      final lotTask = taskAsli.copyWith(
        id: lotId,
        nomorTask: '$nomorInduk/L$lotNum',
        qtyTarget: lotQty[i],
        qtyJadi: 0,
        status: 'Menunggu',
        ikutTugas: task1.id,
        logoBaru: false,
        mulaiTimestamp: null,
        selesaiTimestamp: null,
      );
      await saveProductionTask(lotTask);
      hasil.add(lotTask);

      // Tautkan ke invoice yang sama di taskInvoiceRefs
      for (final r in refs) {
        final newRef = ProductionTaskInvoiceCrossRef(
          taskId: lotId,
          invoiceId: r.invoiceId,
          qtyDefisit: lotQty[i],
        );
        db.taskInvoiceRefs.add(newRef);
        await FirestoreSyncManager.syncDoc('task_invoice_refs', '${newRef.taskId}__${newRef.invoiceId}', newRef.toJson());
      }
    }

    return hasil;
  }
}
