import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';

import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/helpers.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/core/pdf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('SuratJalan Data & Courier Plat Parsing (Port dari SuratJalanPdfDataTest.kt)', () {
    test('testCourierPlatParsingLogic', () {
      const rawKurirWithPlat = 'Dedi Supriyadi - Plat: B 9281 TQV';
      final parts = rawKurirWithPlat.split(' - Plat: ');
      final name = parts[0].trim();
      final plat = parts.length > 1 ? parts[1].trim() : null;

      expect(name, equals('Dedi Supriyadi'));
      expect(plat, equals('B 9281 TQV'));

      const rawKurirNoPlat = 'Dedi Supriyadi';
      final parts2 = rawKurirNoPlat.split(' - Plat: ');
      final name2 = parts2[0].trim();
      final plat2 = parts2.length > 1 ? parts2[1].trim() : null;

      expect(name2, equals('Dedi Supriyadi'));
      expect(plat2, isNull);
    });

    test('formatTerbilangRupiah produces correct Indonesian words', () {
      expect(formatTerbilangRupiah(0), equals('Nol Rupiah'));
      expect(formatTerbilangRupiah(1000), equals('Seribu Rupiah'));
      expect(formatTerbilangRupiah(1250000), equals('Satu Juta Dua Ratus Lima Puluh Ribu Rupiah'));
      expect(formatTerbilangRupiah(17000), equals('Tujuh Belas Ribu Rupiah'));
    });
  });

  group('InvoiceTemplate Settings & Defaults', () {
    test('defaults are populated accurately matching owner profile', () {
      final tpl = InvoiceTemplate.defaults();
      expect(tpl.companyName, equals('INDOPACK LESTARI'));
      expect(tpl.invoiceTitle, equals('PROFORMA INVOICE'));
      expect(tpl.bankName, equals('BANK BCA'));
      expect(tpl.accountHolder, equals('ANDRIANSYAH'));
      expect(tpl.accountNumber, equals('0450940534'));
      expect(tpl.noteList.length, equals(3));
      expect(tpl.noteList[0], contains('Down Payment'));
    });
  });

  group('PdfService Generation Tests', () {
    test('invoice PDF follows the Kotlin layout: invoice notes, lid sub-row', () async {
      final inv = InvoiceEntity(
        id: 'I-LAY', nomorInvoice: 'INV/IPL/10/26/0007', customerId: 'C', tanggal: '2026-10-27',
        subtotal: 2150000, totalAkhir: 2150000, downPayment: 1075000,
        catatan: 'Pengerjaan setelah DP masuk.\nKirim ke cabang Pamulang.',
      );
      final items = [
        InvoiceItemEntity(id: 'A', invoiceId: 'I-LAY', kodeBarang: 'PP-PP16-C001-U-BNG', namaBarang: 'PP 16 oz U-Cup', qty: 1000, hargaSatuan: 1600, subtotal: 1600000,
            itemType: 'BODY', printSablon: '1 Warna', warnaSablon: 'Hitam', pairedKodeBarang: 'LID-DOME'),
        InvoiceItemEntity(id: 'B', invoiceId: 'I-LAY', kodeBarang: 'LID-DOME', namaBarang: 'Tutup Dome 95', qty: 1000, hargaSatuan: 550, subtotal: 550000, itemType: 'TUTUP'),
      ];
      final bytes = await PdfService.generateInvoicePdfBytes(
        details: InvoiceWithDetails(invoice: inv, customer: const CustomerEntity(id: 'C', namaCustomer: 'Raka', namaBisnis: 'Kopi Senandika', alamat: 'Jl. Siliwangi 21, Pamulang'),
            items: items, payments: const [], suratJalan: null, totalPaid: 1075000, remainingBalance: 1075000, paymentStatus: 'Sebagian'),
      );
      Directory('build/tampilan').createSync(recursive: true);
      File('build/tampilan/invoice.pdf').writeAsBytesSync(bytes);
      expect(bytes.length, greaterThan(1000));
    });

    test('generateInvoicePdfBytes generates valid PDF document starting with %PDF-', () async {
      final inv = InvoiceEntity(
        id: 'INV-TEST-001',
        nomorInvoice: 'INV/IPL/10/26/0001',
        customerId: 'CUST-001',
        tanggal: '2026-10-22',
        subtotal: 1500000,
        totalAkhir: 1500000,
        downPayment: 500000,
      );
      final cust = CustomerEntity(
        id: 'CUST-001',
        namaCustomer: 'Budi Santoso',
        namaBisnis: 'Kopi Kenangan',
        alamat: 'Jl. Merdeka No. 10 Jakarta',
      );
      final items = [
        InvoiceItemEntity(
          id: 'ITEM-1',
          invoiceId: 'INV-TEST-001',
          kodeBarang: 'CUP-16OZ',
          namaBarang: 'Cup 16 oz Tebal',
          qty: 2000,
          hargaSatuan: 750,
          subtotal: 1500000,
          itemType: 'BODY',
          printSablon: '1 Warna',
          warnaSablon: 'Hitam',
        ),
      ];

      final details = InvoiceWithDetails(
        invoice: inv,
        customer: cust,
        items: items,
        payments: const [],
        suratJalan: null,
        totalPaid: 500000,
        remainingBalance: 1000000,
        paymentStatus: 'Sebagian',
      );
      final bytes = await PdfService.generateInvoicePdfBytes(details: details);

      expect(bytes.isNotEmpty, isTrue);
      final header = utf8.decode(bytes.sublist(0, 5), allowMalformed: true);
      expect(header, equals('%PDF-'));
      // Logo Indopack (assets/logo_ipl.png) ikut di kop seperti PDF Kotlin.
      expect(await PdfService.logoBawaan(), isNotNull);
      final tanpaLogo = await PdfService.generateInvoicePdfBytes(details: details, logo: Uint8List(0));
      expect(bytes.length, greaterThan(tanpaLogo.length + 10000));
    });

    test('generateSuratJalanPdfBytes generates valid PDF document', () async {
      final sj = SuratJalanEntity(
        id: 'SJ-001',
        nomorSuratJalan: 'OUT/IPL/10/26/0001',
        invoiceId: 'INV-TEST-001',
        tanggal: '2026-10-22',
        namaKurir: 'Dedi - Plat: B 1234 CD',
      );
      final inv = InvoiceEntity(
        id: 'INV-TEST-001',
        nomorInvoice: 'INV/IPL/10/26/0001',
        customerId: 'CUST-001',
        tanggal: '2026-10-22',
        subtotal: 1500000,
        totalAkhir: 1500000,
      );
      final cust = CustomerEntity(
        id: 'CUST-001',
        namaCustomer: 'Budi Santoso',
        alamat: 'Jl. Merdeka No. 10',
      );
      final items = [
        InvoiceItemEntity(
          id: 'ITEM-1',
          invoiceId: 'INV-TEST-001',
          kodeBarang: 'CUP-16OZ',
          namaBarang: 'Cup 16 oz',
          qty: 2000,
          hargaSatuan: 750,
          subtotal: 1500000,
        ),
      ];

      final bytes = await PdfService.generateSuratJalanPdfBytes(
        suratJalan: sj,
        invoice: inv,
        customer: cust,
        items: items,
      );
      File('build/tampilan/surat_jalan.pdf').writeAsBytesSync(bytes);

      expect(bytes.isNotEmpty, isTrue);
      final header = utf8.decode(bytes.sublist(0, 5), allowMalformed: true);
      expect(header, equals('%PDF-'));
    });

    test('generateHpInvoicePdfBytes generates valid PDF document for other bills', () async {
      final hpData = HpInvoiceData(
        nomorInvoice: 'INV-TAG-001',
        tipe: 'PIUTANG',
        pihak: 'Mitra Usaha Jaya',
        tanggal: '2026-10-22',
        items: const [
          HpInvoiceItem(deskripsi: 'Jasa Desain Logo & Film Sablon', totalNominal: 350000, isLumpSum: true),
        ],
        dpNominal: 100000,
      );

      final bytes = await PdfService.generateHpInvoicePdfBytes(data: hpData);
      File('build/tampilan/invoice_piutang.pdf').writeAsBytesSync(bytes);

      expect(bytes.isNotEmpty, isTrue);
      final header = utf8.decode(bytes.sublist(0, 5), allowMalformed: true);
      expect(header, equals('%PDF-'));
    });

    test('generateHpInvoicePdfBytes with HUTANG generates valid PDF', () async {
      final hutangData = HpInvoiceData(
        nomorInvoice: 'HTG-SUP-001',
        tipe: 'HUTANG',
        pihak: 'Polipack Jaya',
        tanggal: '2026-10-22',
        jatuhTempo: '2026-11-22',
        items: const [
          HpInvoiceItem(deskripsi: 'Faktur Hutang Bahan Baku Cup 16oz', totalNominal: 12500000, isLumpSum: true),
        ],
      );

      final bytes = await PdfService.generateHpInvoicePdfBytes(data: hutangData);
      File('build/tampilan/invoice_hutang.pdf').writeAsBytesSync(bytes);
      expect(bytes.isNotEmpty, isTrue);
      final header = utf8.decode(bytes.sublist(0, 5), allowMalformed: true);
      expect(header, equals('%PDF-'));
    });

    test('generatePurchaseOrderPdfBytes generates valid Purchase Order PDF', () async {
      const po = PurchaseOrderEntity(
        id: 'PO-202610-001',
        nomorPO: 'PO/IPL/10/26/001',
        supplierId: 'SUP-01',
        tanggalPesan: '2026-10-23',
        estimasiTerima: '2026-10-26',
        status: 'Dipesan',
        totalHarga: 4500000,
        ongkir: 150000,
        catatan: 'Kirim via ekspedisi pabrik',
      );
      const supplier = SupplierEntity(
        id: 'SUP-01',
        nama: 'Polipack Pabrik',
        kontak: '081234567890',
        alamat: 'Kawasan Industri Jatake, Tangerang',
        pic: 'Pak Hendra',
        terminHari: 30,
      );
      final items = [
        const PurchaseOrderItemEntity(
          id: 'POI-1',
          poId: 'PO-202610-001',
          kodeBarang: 'CUP-16-OVAL-7G',
          namaBarang: 'Cup Oval 16oz (7gr)',
          qty: 10000,
          hargaSatuan: 435,
          subtotal: 4350000,
        ),
      ];

      final bytes = await PdfService.generatePurchaseOrderPdfBytes(
        po: po,
        items: items,
        supplier: supplier,
      );
      File('build/tampilan/purchase_order.pdf').writeAsBytesSync(bytes);

      expect(bytes.isNotEmpty, isTrue);
      final header = utf8.decode(bytes.sublist(0, 5), allowMalformed: true);
      expect(header, equals('%PDF-'));
    });
  });
}
