import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/jadwal_tentatif.dart';
import 'package:gudangku/main.dart';
import 'package:gudangku/ui/app.dart';
import 'package:gudangku/ui/screens/gantt_produksi.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.serviceOverride = null;
  });

  test('I8: ProductionTaskEntity mendukung flag tentatif dengan default false', () {
    const def = ProductionTaskEntity(
      id: 'T0',
      nomorTask: 'SPK-0',
      kodeBarang: 'CUP14',
      namaBarang: 'Cup 14oz',
      qtyTarget: 100,
      deadlineTanggal: '2026-11-20',
    );
    expect(def.tentatif, isFalse);

    final ten = def.copyWith(tentatif: true);
    expect(ten.tentatif, isTrue);
    expect(
      ProductionTaskEntity.fromFirestore('T0', ten.toFirestoreMap()).tentatif,
      isTrue,
    );
    expect(productionTaskEntityFromJson(ten.toJson()).tentatif, isTrue);

    final legacyJson = Map<String, dynamic>.from(def.toJson())..remove('tentatif');
    expect(productionTaskEntityFromJson(legacyJson).tentatif, isFalse);
  });

  test('I8: invoiceMenungguAcc & tugasTentatif memasukkan pesanan Menunggu Persetujuan tanpa mendorong tugas pasti', () {
    final repo = IndopackRepository(AppDatabase());
    repo.db.store.invoices['INV-ACC'] = const InvoiceEntity(
      id: 'INV-ACC',
      nomorInvoice: 'INV/ACC/01',
      tanggal: '2026-11-15',
      customerId: 'CUST-A',
      statusApproval: 'Menunggu Persetujuan',
      statusPesanan: 'Diproses',
      deadlineTanggal: '2026-11-18',
      createdAt: 1000,
    );
    repo.db.store.invoiceItems['IT-ACC'] = const InvoiceItemEntity(
      id: 'IT-ACC',
      invoiceId: 'INV-ACC',
      kodeBarang: 'CUP14',
      namaBarang: 'Cup 14oz',
      qty: 1500,
      printSablon: '2 Warna',
    );
    // Batal tidak boleh masuk
    repo.db.store.invoices['INV-BATAL'] = const InvoiceEntity(
      id: 'INV-BATAL',
      nomorInvoice: 'INV/BTL/01',
      tanggal: '2026-11-15',
      customerId: 'CUST-A',
      statusApproval: 'Menunggu Persetujuan',
      statusPesanan: 'Batal',
      deadlineTanggal: '2026-11-17',
    );

    final accList = repo.invoiceMenungguAcc();
    expect(accList.map((e) => e.id).toList(), ['INV-ACC']);

    final tentatif = repo.tugasTentatif();
    expect(tentatif.length, 1);
    expect(tentatif.first.id, 'TENTATIF-INV-ACC-0');
    expect(tentatif.first.tentatif, isTrue);
    expect(tentatif.first.status, 'TENTATIF');

    // Tugas pasti deadline lebih lambat tetap didahulukan sebelum tugas tentatif
    const pasti = ProductionTaskEntity(
      id: 'TSK-PASTI',
      nomorTask: 'SPK-PASTI',
      kodeBarang: 'CUP14',
      namaBarang: 'Cup 14oz',
      qtyTarget: 1000,
      deadlineTanggal: '2026-11-28',
    );
    final urutan = repo.urutkanAntrean([tentatif.first, pasti]);
    expect(urutan.map((t) => t.id).toList(), ['TSK-PASTI', 'TENTATIF-INV-ACC-0']);
  });

  group('J4: jadwal tentatif pesanan belum DP & GanttProduksiScreen', () {
    setUpAll(() async {
      final dir = await Directory.systemTemp.createTemp('gk_j4_gantt_test');
      await gk.initUntukTes(dir.path);
    });

    testWidgets('J4: pesanan belum DP masuk cekJadwalPesanan dan tampil pudar berlabel Tentatif di Gantt tanpa menggeser tugas pasti', (tester) async {
      gk.db.store.invoices.clear();
      gk.db.store.invoiceItems.clear();
      gk.db.store.productionTasks.clear();
      gk.db.store.payments.clear();
      gk.db.taskInvoiceRefs.clear();

      final hariIni = LocalDate.now();
      final besok = hariIni.plusDays(1);
      final deadlineTentatif = isoTanggalDt(DateTime(hariIni.year, hariIni.month, hariIni.day));
      final deadlinePasti = isoTanggalDt(DateTime(besok.year, besok.month, besok.day));

      gk.db.store.customers['C-DP'] = const CustomerEntity(id: 'C-DP', namaCustomer: 'Cust DP', bolehTanpaDp: false);
      // Pesanan disetujui belum DP -> menjadi tugas tentatif
      gk.db.store.invoices['INV-BELUM-DP'] = InvoiceEntity(
        id: 'INV-BELUM-DP',
        nomorInvoice: 'INV/DP/01',
        tanggal: deadlineTentatif,
        customerId: 'C-DP',
        statusApproval: 'Disetujui',
        statusPesanan: 'Diproses',
        produksiTanpaDp: false,
        deadlineTanggal: deadlineTentatif,
        createdAt: 100,
      );
      gk.db.store.invoiceItems['IT-DP'] = const InvoiceItemEntity(
        id: 'IT-DP',
        invoiceId: 'INV-BELUM-DP',
        kodeBarang: 'CUP14',
        namaBarang: 'Cup 14oz Tentatif',
        qty: 5000,
        printSablon: '1 Warna',
      );
      // Tugas pasti
      gk.db.store.productionTasks['TSK-1'] = ProductionTaskEntity(
        id: 'TSK-1',
        nomorTask: 'SPK-01',
        kodeBarang: 'CUP16',
        namaBarang: 'Cup 16oz Pasti',
        qtyTarget: 2000,
        deadlineTanggal: deadlinePasti,
        status: 'Menunggu',
      );

      final cek = await gk.repo.cekJadwalPesanan([('Cup Baru', 2000)], 'C-DP', deadlinePasti, dari: hariIni);
      expect(cek.jamPesanan, greaterThan(0));
      // Tidak menggeser tugas pasti menjadi telat (karena tentatif dijadwalkan di belakang pasti)
      expect(cek.terdampak.any((t) => t.id == 'TSK-1'), isFalse);

      await tester.pumpWidget(const MaterialApp(home: GanttProduksiScreen()));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('Tentatif'), findsWidgets);
      final materialBar = tester.widgetList<Material>(find.byType(Material)).where((m) {
        final c = m.color;
        return c != null && c.a < 0.99 && c.a > 0.1;
      }).toList();
      expect(materialBar, isNotEmpty, reason: 'Bar tentatif di Gantt harus berwarna pudar (alpha < 1)');
    });
  });
}

String isoTanggalDt(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
