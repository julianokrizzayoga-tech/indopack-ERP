import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';
import 'package:gudangku/ui/app.dart';
import 'package:gudangku/ui/routes.dart';
import 'package:gudangku/ui/screens/order_sheets.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final dir = await Directory.systemTemp.createTemp('gk_batal_test');
    Hive.init(dir.path);
    daftarRute();
    await gk.initUntukTes(dir.path);
  });

  testWidgets('dialog.batal: dialog untuk invoice ber-DP tidak memuat kata kredit', (tester) async {
    const inv = InvoiceEntity(
      id: 'INV-DP',
      nomorInvoice: 'INV/2026/001',
      customerId: 'C1',
      subtotal: 1000000,
      totalAkhir: 1000000,
      remainingAmount: 500000,
      downPayment: 500000,
      statusApproval: 'Disetujui',
      statusPesanan: 'Diproses',
      tanggal: '2026-11-01',
    );
    const d = InvoiceWithDetails(
      invoice: inv,
      customer: CustomerEntity(id: 'C1', namaCustomer: 'Customer A'),
      items: [],
      payments: [],
      suratJalan: null,
      totalPaid: 500000,
      remainingBalance: 500000,
      paymentStatus: 'DP',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => batalDialog(context, d),
              child: const Text('Buka Dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka Dialog'));
    await tester.pumpAndSettle();

    // Dialog terbuka: ada teks peringatan
    expect(find.textContaining('refund', findRichText: true), findsWidgets);

    // DILARANG memuat kata "kredit" (temuan LB-5)
    expect(find.textContaining('kredit', findRichText: true), findsNothing,
        reason: 'Dialog batal tidak boleh memuat kata kredit untuk invoice yang sudah dibayar');

    // Teks harus sesuai kode: "Sudah dibayar -> catat refund dulu"
    expect(find.textContaining('catat refund dulu', findRichText: true), findsWidgets);
  });
}
