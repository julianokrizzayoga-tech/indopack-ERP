import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';
import 'package:gudangku/ui/app.dart';
import 'package:gudangku/ui/routes.dart';
import 'package:gudangku/ui/screens/order_detail.dart';
import 'package:gudangku/ui/screens/restock.dart';
import 'package:gudangku/ui/screens/uang.dart';

void main() {
  setUpAll(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    final dir = await Directory.systemTemp.createTemp('gk_j6_jurnal_nav');
    await gk.initUntukTes(dir.path);
    daftarRute();
  });

  setUp(() {
    gk.db.store.invoices.clear();
    gk.db.store.invoiceItems.clear();
    gk.db.store.purchaseOrders.clear();
    gk.db.store.purchaseOrderItems.clear();
    gk.db.store.cashflowTransactions.clear();
    gk.db.store.hutangPiutangs.clear();
    gk.db.store.jurnals.clear();
    gk.db.store.jurnalBaris.clear();
    gk.db.store.customers.clear();
    gk.db.store.suppliers.clear();
    gk.db.store.customers['C1'] = const CustomerEntity(id: 'C1', namaCustomer: 'Toko Jaya');
    gk.db.store.suppliers['S1'] = const SupplierEntity(id: 'S1', nama: 'Pabrik Cup');
  });

  void tambahJurnal({
    required String id,
    required String tanggal,
    required String ref,
    required String ket,
    required String akunD,
    required String akunK,
    required double nominal,
    String? pesanan,
  }) {
    gk.db.store.jurnals[id] = JurnalEntity(
      id: id,
      kunci: id,
      versi: 1,
      tanggal: tanggal,
      referensi: ref,
      keterangan: ket,
      dibalikDari: null,
      sidikJari: '',
    );
    gk.db.store.jurnalBaris.addAll([
      JurnalBarisEntity(id: '$id-0', jurnalId: id, akun: akunD, debit: nominal, kredit: 0, pesanan: pesanan),
      JurnalBarisEntity(id: '$id-1', jurnalId: id, akun: akunK, debit: 0, kredit: nominal, pesanan: pesanan),
    ]);
  }

  testWidgets('J6: tombol Lihat jurnal dari OrderDetailScreen memfilter jurnal invoice terkait (termasuk pesanan=inv.id)', (tester) async {
    const inv = InvoiceEntity(
      id: 'INV-1',
      nomorInvoice: 'INV/2611/001',
      tanggal: '2026-11-10',
      customerId: 'C1',
      subtotal: 500000,
      totalAkhir: 500000,
      statusApproval: 'Disetujui',
      statusPesanan: 'Dikirim',
      tanggalKirim: '2026-11-11',
    );
    gk.db.store.invoices[inv.id] = inv;
    tambahJurnal(
      id: 'J-JUAL-1',
      tanggal: '2026-11-11',
      ref: 'INV/2611/001',
      ket: 'Penjualan Toko Jaya',
      akunD: Akun.PIUTANG_USAHA,
      akunK: Akun.PENJUALAN,
      nominal: 500000,
      pesanan: 'INV-1',
    );
    tambahJurnal(
      id: 'J-SABLON-1',
      tanggal: '2026-11-10',
      ref: 'SPK-99',
      ket: 'Jasa sablon pesanan cup',
      akunD: Akun.JASA_SABLON,
      akunK: Akun.UTANG_USAHA,
      nominal: 40000,
      pesanan: 'INV-1',
    );
    tambahJurnal(
      id: 'J-LAIN',
      tanggal: '2026-11-10',
      ref: 'INV/2611/999',
      ket: 'Transaksi lain tidak terkait',
      akunD: Akun.BIAYA_OPERASIONAL,
      akunK: Akun.KAS,
      nominal: 99000,
    );

    await tester.pumpWidget(const MaterialApp(home: OrderDetailScreen('INV-1')));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Lihat jurnal'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Penjualan Toko Jaya'), findsOneWidget);
    expect(find.textContaining('Jasa sablon pesanan cup'), findsOneWidget);
    expect(find.textContaining('Transaksi lain tidak terkait'), findsNothing);
  });

  testWidgets('J6: tombol Lihat jurnal dari PODetailScreen memfilter jurnal PO terkait', (tester) async {
    const po = PurchaseOrderEntity(
      id: 'PO-1',
      nomorPO: 'PO/2611/001',
      supplierId: 'S1',
      tanggalPesan: '2026-11-05',
      status: 'Diterima',
      totalHarga: 1000000,
    );
    gk.db.store.purchaseOrders[po.id] = po;
    gk.db.store.hutangPiutangs['HTG-PO-1'] = const HutangPiutangEntity(
      id: 'HTG-PO-1',
      tipe: 'HUTANG',
      pihak: 'Pabrik Cup',
      pihakId: 'S1',
      poId: 'PO-1',
      keterangan: 'Tagihan supplier FK-1',
      nominal: 1000000,
      tanggal: '2026-11-06',
      statusFaktur: 'TERBIT',
    );

    tambahJurnal(
      id: 'J-PO-TERIMA',
      tanggal: '2026-11-05',
      ref: 'PO/2611/001',
      ket: 'Penerimaan PO/2611/001',
      akunD: Akun.PERSEDIAAN,
      akunK: Akun.PEMBELIAN_BELUM_DITAGIH,
      nominal: 1000000,
    );
    tambahJurnal(
      id: 'J-PO-FAKTUR',
      tanggal: '2026-11-06',
      ref: 'FK-1',
      ket: 'Faktur supplier FK-1',
      akunD: Akun.PEMBELIAN_BELUM_DITAGIH,
      akunK: Akun.UTANG_USAHA,
      nominal: 1000000,
      pesanan: 'PO-1',
    );
    tambahJurnal(
      id: 'J-LAIN-PO',
      tanggal: '2026-11-06',
      ref: 'LAIN-REF',
      ket: 'Beban umum non PO',
      akunD: Akun.BIAYA_OPERASIONAL,
      akunK: Akun.KAS,
      nominal: 50000,
    );

    await tester.pumpWidget(const MaterialApp(home: PODetailScreen('PO-1')));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Lihat jurnal'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Penerimaan PO/2611/001'), findsOneWidget);
    expect(find.textContaining('Faktur supplier FK-1'), findsOneWidget);
    expect(find.textContaining('Beban umum non PO'), findsNothing);
  });

  testWidgets('J6: tombol Lihat jurnal dari detail transaksi kas membuka jurnal terfilter transaksi tersebut', (tester) async {
    const tx = CashflowTransactionEntity(
      id: 'CSH-LISTRIK-1',
      tanggal: '2026-11-12',
      nominal: 250000,
      kategori: 'Listrik',
      tipe: 'KELUAR',
      sumberDana: 'BCA',
      metodePembayaran: 'Transfer Bank',
      keterangan: 'Bayar listrik November',
      statusApproval: 'Disetujui',
    );
    gk.db.store.cashflowTransactions[tx.id] = tx;
    tambahJurnal(
      id: 'KAS-CSH-LISTRIK-1',
      tanggal: '2026-11-12',
      ref: 'Listrik',
      ket: 'Bayar listrik November',
      akunD: Akun.BIAYA_OPERASIONAL,
      akunK: Akun.KAS,
      nominal: 250000,
    );
    tambahJurnal(
      id: 'KAS-CSH-LAIN',
      tanggal: '2026-11-12',
      ref: 'Air',
      ket: 'Bayar air PDAM',
      akunD: Akun.BIAYA_OPERASIONAL,
      akunK: Akun.KAS,
      nominal: 75000,
    );

    await tester.pumpWidget(const MaterialApp(home: CashflowScreen()));
    await tester.pumpAndSettle();

    final item = find.textContaining('Bayar listrik November');
    await tester.scrollUntilVisible(item, 200, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -140));
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lihat jurnal'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Bayar listrik November'), findsOneWidget);
    expect(find.textContaining('Bayar air PDAM'), findsNothing);
  });
}
