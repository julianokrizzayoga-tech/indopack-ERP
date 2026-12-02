import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';
import 'package:gudangku/ui/app.dart';
import 'package:gudangku/ui/format.dart';
import 'package:gudangku/ui/kit.dart';
import 'package:gudangku/ui/screens/buat_invoice.dart';
import 'package:hive_ce/hive.dart';

void main() {
  setUp(() {
    FirestoreSyncManager.disableCloudForTesting = true;
    FirestoreSyncManager.onSyncWrite = null;
  });

  test('customer.terminHari: defaultPaymentTermDays dan terminHari membaca terminDefault dan param terminHari', () {
    const c1 = CustomerEntity(id: 'C1', namaCustomer: 'Toko 14 Hari', terminDefault: 'tempo14');
    const c2 = CustomerEntity(id: 'C2', namaCustomer: 'Toko 14 Hari B', terminHari: 14);
    const c3 = CustomerEntity(id: 'C3', namaCustomer: 'Toko Cash');

    expect(c1.terminHari, 14);
    expect(c1.defaultPaymentTermDays, 14);
    expect(c1.kodeTerminDefault, 'TEMPO_14');

    expect(c2.terminHari, 14);
    expect(c2.defaultPaymentTermDays, 14);
    expect(c2.terminDefault, 'tempo14');
    expect(c2.kodeTerminDefault, 'TEMPO_14');

    expect(c3.terminHari, 0);
    expect(c3.defaultPaymentTermDays, 0);
  });

  test('invoice.autoDueDate: customer termin 14 hari mengisi paymentTerms TEMPO_14 dan dueDate tanggal + 14 hari kerja', () async {
    final r = IndopackRepository(AppDatabase());
    await r.saveProduct(
      const ProductEntity(kodeBarang: 'CUP', namaBarang: 'Cup 14oz', stockQty: 5000, hargaBeli: 100),
      isNew: true,
    );
    await r.saveCustomer(const CustomerEntity(
      id: 'C-TEMPO',
      namaCustomer: 'Cafe Tempo',
      terminHari: 14,
      bolehTanpaDp: true,
    ));

    // 2026-11-02 adalah Senin; maju 14 hari kerja (Senin-Sabtu) melewati 2 hari Minggu (8 & 15 Nov) -> 18 Nov 2026.
    final diharapkan = JadwalProduksi.majuHariKerja(
      DateTime(2026, 11, 2),
      14,
      r.aturanJadwal(null),
    ).millisecondsSinceEpoch;

    await r.createInvoiceAtomic(
      const InvoiceEntity(
        id: 'INV-T14',
        nomorInvoice: 'INV/T/14',
        tanggal: '2026-11-02',
        customerId: 'C-TEMPO',
        subtotal: 500000,
        totalAkhir: 500000,
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-T14',
          invoiceId: 'INV-T14',
          kodeBarang: 'CUP',
          namaBarang: 'Cup 14oz',
          qty: 1000,
          hargaSatuan: 500,
          subtotal: 500000,
          totalModalPerPcs: 100,
        ),
      ],
    );

    final inv = r.db.store.invoices['INV-T14']!;
    expect(inv.paymentTerms, 'TEMPO_14');
    expect(inv.dueDate, diharapkan);

    // saveDraftInvoice juga otomatis mengisi dueDate dan paymentTerms dari customer.
    await r.saveDraftInvoice(
      const InvoiceEntity(
        id: 'INV-D14',
        nomorInvoice: 'INV/D/14',
        tanggal: '2026-11-02',
        customerId: 'C-TEMPO',
        subtotal: 500000,
        totalAkhir: 500000,
      ),
      const [
        InvoiceItemEntity(
          id: 'IT-D14',
          invoiceId: 'INV-D14',
          kodeBarang: 'CUP',
          namaBarang: 'Cup 14oz',
          qty: 1000,
          hargaSatuan: 500,
          subtotal: 500000,
          totalModalPerPcs: 100,
        ),
      ],
    );

    final draft = r.db.store.invoices['INV-D14']!;
    expect(draft.paymentTerms, 'TEMPO_14');
    expect(draft.dueDate, diharapkan);
  });

  testWidgets('buatInvoice.uiTermin: memilih customer 14 hari menampilkan Tempo 14 hari dan jatuh tempo bayar + 14 hari kerja', (t) async {
    const cust = CustomerEntity(
      id: 'C-UI-14',
      namaCustomer: 'Resto Tempo UI',
      terminHari: 14,
      bolehTanpaDp: true,
    );
    late Directory dir;
    late String expectedText;
    await t.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('gk_termin_ui');
      await gk.initUntukTes(dir.path);
      await gk.repo.saveCustomer(cust);
      await gk.local.flush();
      final dueMillis = gk.repo.hitungDueDateTermin(Formatters.getCurrentDateStr(), 'TEMPO_14', customer: cust)!;
      expectedText = tglHari(DateTime.fromMillisecondsSinceEpoch(dueMillis));
    });
    try {
      t.view.physicalSize = const Size(900, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);

      await t.pumpWidget(MaterialApp(
        theme: gkTheme(),
        home: const BuatInvoiceScreen(customerId: 'C-UI-14'),
      ));
      await t.pumpAndSettle();

      expect(find.textContaining('Tempo 14 hari'), findsWidgets);
      expect(find.text('Jatuh tempo bayar'), findsWidgets);
      expect(find.text(expectedText), findsWidgets);
    } finally {
      await t.runAsync(() async {
        await gk.local.flush();
        await Hive.close();
        await dir.delete(recursive: true);
      });
    }
  });
}
