import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';

import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/helpers.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/core/kemas.dart';
import 'package:gudangku/core/payment_methods.dart';
import 'package:gudangku/core/pdf_service.dart';
import 'package:gudangku/core/pesan_wa.dart';
import 'package:gudangku/core/template_chat.dart';

String _teksPdf(Uint8List bytes) {
  final raw = latin1.decode(bytes);
  final sb = StringBuffer();
  final re = RegExp(r'stream\r?\n([\s\S]*?)\r?\nendstream');
  for (final m in re.allMatches(raw)) {
    final chunk = latin1.encode(m.group(1)!);
    try {
      final dec = latin1.decode(zlib.decode(chunk), allowInvalid: true);
      final lit = RegExp(r'\((?:\\.|[^\\)])*\)');
      for (final lm in lit.allMatches(dec)) {
        final s = lm.group(0)!;
        sb
          ..write(s.substring(1, s.length - 1).replaceAll(r'\(', '(').replaceAll(r'\)', ')').replaceAll(r'\\', r'\'))
          ..write(' ');
      }
    } catch (_) {}
  }
  return sb.toString();
}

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
      final tpl = InvoiceTemplate.defaults(const CompanyProfileEntity(
        namaBank: 'BANK BCA',
        atasNama: 'ANDRIANSYAH',
        nomorRekening: '0450940534',
      ));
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

    test('pdf.invoice: diskon nominal, PPN, cicilan 3x, proforma DP, dan tutup tidak ganda', () async {
      // 1. Dua cup memakai tutup kode sama -> tutup hanya muncul 1 kali, diskon nominal tanpa persen tampil.
      const inv1 = InvoiceEntity(
        id: 'I-1',
        nomorInvoice: 'INV/IPL/11/26/0001',
        customerId: 'C-1',
        tanggal: '2026-11-10',
        subtotal: 3750000,
        diskonPersen: 0,
        diskonNominal: 150000,
        ppnPersen: 11,
        ppnTermasuk: false,
        totalAkhir: 3996000,
        downPayment: 1500000,
      );
      const items1 = [
        InvoiceItemEntity(
          id: 'IT-1',
          invoiceId: 'I-1',
          kodeBarang: 'CUP-16-A',
          namaBarang: 'Cup 16oz Desain A',
          qty: 1000,
          hargaSatuan: 1600,
          subtotal: 1600000,
          itemType: 'BODY',
          pairedKodeBarang: 'LID-95',
        ),
        InvoiceItemEntity(
          id: 'IT-2',
          invoiceId: 'I-1',
          kodeBarang: 'CUP-16-B',
          namaBarang: 'Cup 16oz Desain B',
          qty: 1000,
          hargaSatuan: 1600,
          subtotal: 1600000,
          itemType: 'BODY',
          pairedKodeBarang: 'LID-95',
        ),
        InvoiceItemEntity(
          id: 'IT-3',
          invoiceId: 'I-1',
          kodeBarang: 'LID-95',
          namaBarang: 'Tutup Dome 95',
          qty: 1000,
          hargaSatuan: 550,
          subtotal: 550000,
          itemType: 'TUTUP',
        ),
      ];
      // Proforma (belum ada pembayaran masuk, DP rencana 1.500.000): sisa tagihan setelah DP = 2.496.000
      final pdfProforma = _teksPdf(await PdfService.generateInvoicePdfBytes(
        details: const InvoiceWithDetails(
          invoice: inv1,
          customer: CustomerEntity(id: 'C-1', namaCustomer: 'Rina', namaBisnis: 'Kopi Rina'),
          items: items1,
          payments: [],
          suratJalan: null,
          totalPaid: 0,
          remainingBalance: 3996000,
          paymentStatus: 'Belum Bayar',
        ),
        logo: Uint8List(0),
      ));
      expect('Tutup Dome 95'.allMatches(pdfProforma).length, 1);
      expect(pdfProforma, contains('DISKON'));
      expect(pdfProforma, contains('- Rp 150.000'));
      expect(pdfProforma, contains('DPP'));
      expect(pdfProforma, contains('PPN (11%)'));
      expect(pdfProforma, contains('Rp 396.000'));
      expect(pdfProforma, contains('Rp 1.500.000'));
      expect(pdfProforma, contains('Rp 2.496.000'));

      // 2. Cicilan 3 tahap (DP + Pembayaran 2 + Pelunasan) + diskon persen bulat
      const inv2 = InvoiceEntity(
        id: 'I-2',
        nomorInvoice: 'INV/IPL/11/26/0002',
        customerId: 'C-1',
        tanggal: '2026-11-10',
        subtotal: 5000000,
        diskonPersen: 5,
        diskonNominal: 250000,
        totalAkhir: 4750000,
        downPayment: 2000000,
      );
      final payments2 = const <PaymentEntity>[
        PaymentEntity(id: 'P1', invoiceId: 'I-2', jumlah: 2000000, tanggal: '2026-11-10', catatan: 'DP'),
        PaymentEntity(id: 'P2', invoiceId: 'I-2', jumlah: 1500000, tanggal: '2026-11-12', catatan: 'Pembayaran 2'),
        PaymentEntity(id: 'P3', invoiceId: 'I-2', jumlah: 1250000, tanggal: '2026-11-15', catatan: 'Pelunasan'),
      ];
      final pdfCicil = _teksPdf(await PdfService.generateInvoicePdfBytes(
        details: InvoiceWithDetails(
          invoice: inv2,
          customer: const CustomerEntity(id: 'C-1', namaCustomer: 'Rina'),
          items: const [
            InvoiceItemEntity(id: 'IT-A', invoiceId: 'I-2', kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qty: 5000, hargaSatuan: 1000, subtotal: 5000000),
          ],
          payments: payments2,
          suratJalan: null,
          totalPaid: 4750000,
          remainingBalance: 0,
          paymentStatus: 'Lunas',
        ),
        logo: Uint8List(0),
      ));
      expect(pdfCicil, contains('DISKON (5%)'));
      expect(pdfCicil, contains('DOWN PAYMENT'));
      expect(pdfCicil, contains('PEMBAYARAN 2'));
      expect(pdfCicil, contains('PELUNASAN'));
      expect(pdfCicil, contains('SISA TAGIHAN'));
      expect(pdfCicil, contains('Rp 0'));

      // 3. Rekening utama dengan nomor kosong / tunai kembali ke default profil
      final tplTunai = InvoiceTemplate.load(
        profile: const CompanyProfileEntity(namaBank: 'BANK BCA', atasNama: 'ANDRIANSYAH', nomorRekening: '0450940534'),
        utama: const PaymentMethod(id: 'kas', nama: 'Kas Tunai', jenis: 'TUNAI', nomorRekening: '', atasNama: ''),
      );
      expect(tplTunai.bankName, 'BANK BCA');
      expect(tplTunai.accountNumber, '0450940534');
      expect(tplTunai.accountHolder, 'ANDRIANSYAH');
    });

    test('pdf.surat_jalan: draft rincian kosong, sablon satu warna, dan tutup sebagian', () async {
      final sjBytes = await PdfService.generateSuratJalanPdfBytes(
        suratJalan: const SuratJalanEntity(
          id: 'SJ-DRF',
          nomorSuratJalan: 'SJ/IPL/2611/DRAFT',
          invoiceId: 'I-SJ',
          tanggal: '2026-11-10',
          rincian: {},
        ),
        invoice: const InvoiceEntity(id: 'I-SJ', nomorInvoice: 'INV/IPL/11/26/0009', customerId: 'C', tanggal: '2026-11-10', subtotal: 1000000, totalAkhir: 1000000),
        customer: const CustomerEntity(id: 'C', namaCustomer: 'Budi', alamat: 'Jl. Raya 1'),
        items: const [
          InvoiceItemEntity(
            id: 'ISJ-1',
            invoiceId: 'I-SJ',
            kodeBarang: 'CUP-12',
            namaBarang: 'Cup 12oz',
            qty: 1000,
            hargaSatuan: 1000,
            subtotal: 1000000,
            printSablon: '1 Warna',
            warnaSablon: 'Hitam',
            warnaSablon2: '',
            warnaTutup: 'Putih',
            qtyTutup: 500,
          ),
        ],
        logo: Uint8List(0),
      );
      final sjTeks = _teksPdf(sjBytes);
      expect(sjTeks, contains('Cup 12oz [Sablon: 1 Warna Hitam] [Tutup: Putih 500 pcs]'));
      expect(sjTeks, isNot(contains('Hitam +')));
    });

    test('pdf.po: telepon profil dan total PO menambah ongkir saat diterima', () async {
      final poBytes = await PdfService.generatePurchaseOrderPdfBytes(
        po: const PurchaseOrderEntity(
          id: 'PO-1',
          nomorPO: 'PO/IPL/2611/001',
          supplierId: 'SUP-1',
          tanggalPesan: '2026-11-10',
          status: 'Diterima',
          totalHarga: 5250000,
          ongkir: 150000,
        ),
        items: const [
          PurchaseOrderItemEntity(id: 'PI-1', poId: 'PO-1', kodeBarang: 'CUP', namaBarang: 'Cup 16oz', qty: 15000, hargaSatuan: 350, subtotal: 5250000),
        ],
        profile: const CompanyProfileEntity(telepon: '0811-2233-4455'),
        logo: Uint8List(0),
      );
      final poTeks = _teksPdf(poBytes);
      expect(poTeks, contains('Telp/WA: 0811-2233-4455'));
      expect(poTeks, contains('Rp 5.250.000'));
      expect(poTeks, contains('Rp 150.000'));
      expect(poTeks, contains('Rp 5.400.000'));
    });

    test('pdf.hp_invoice: catatan tampil dan rekening kosong kembali ke bawaan', () async {
      final hpBytes = await PdfService.generateHpInvoicePdfBytes(
        data: const HpInvoiceData(
          nomorInvoice: 'FAK-001',
          tipe: 'HUTANG',
          pihak: 'CV Plastik Jaya',
          tanggal: '2026-11-10',
          jatuhTempo: '2026-12-10',
          items: [HpInvoiceItem(deskripsi: 'Tagihan PO', totalNominal: 2000000, isLumpSum: true)],
          dpNominal: 500000,
          catatan: 'Harap lunasi sebelum jatuh tempo',
        ),
        rekeningUtama: const PaymentMethod(id: 'bca', nama: 'Bank BCA', jenis: 'BANK', nomorRekening: '', atasNama: ''),
        logo: Uint8List(0),
      );
      final hpTeks = _teksPdf(hpBytes);
      expect(hpTeks, contains('FAK-001'));
      expect(hpTeks, contains('No. Rek: 0450940534'));
      expect(hpTeks, contains('Catatan : Harap lunasi sebelum jatuh tempo'));
      expect(hpTeks, contains('Rp 1.500.000'));
    });

    test('pdf.label_dus: nomor koli dan nama penerima pada label dus', () async {
      final labelBytes = await PdfService.labelDusPdf(
        invoice: const InvoiceEntity(id: 'I-LBL', nomorInvoice: 'INV/IPL/11/26/0001', customerId: 'C-1', tanggal: '2026-11-10'),
        customer: const CustomerEntity(id: 'C-1', namaCustomer: 'Kopi Senandika', phone: '08123456789', alamat: 'Jl. Siliwangi 21, Pamulang'),
        nomorSj: 'SJ/IPL/2611/001',
        koli: const <KoliKirim>[
          (isi: 'Cup 16oz · 1.000 pcs', p: 60.0, l: 40.0, t: 50.0, kg: 12.0, kosong: 0.6, nilai: 1600000.0, timbang: true),
          (isi: 'Tutup Dome · 1.000 pcs', p: 50.0, l: 30.0, t: 40.0, kg: 6.0, kosong: 0.4, nilai: 550000.0, timbang: true),
        ],
      );
      final labelTeks = _teksPdf(labelBytes);
      expect(labelTeks, contains('KOLI 1 / 2'));
      expect(labelTeks, contains('KOLI 2 / 2'));
      expect(labelTeks, contains('Kopi Senandika'));
    });

    test('pdf.slip_gaji: bruto, potong kasbon, dan gaji diterima di teks slip', () {
      final slip = RincianGaji(
        karyawan: const KaryawanEntity(id: 'K-1', nama: 'Ahmad', peran: 'Operator Sablon', skema: 'BULANAN', siklus: 'BULANAN', gajiPokok: 3500000),
        periode: '2026-11',
        labelPeriode: 'November 2026',
        hari: 25,
        pokok: 3500000,
        ketPokok: 'Bulanan',
        tunjangan: 300000,
        lembur: 200000,
        bonus: 100000,
        potongan: 50000,
      )..kasbon = 250000;
      expect(slip.bruto, 4050000);
      expect(slip.dibayar, 3800000);
      final slipTeks = slip.teksSlip('INDOPACK LESTARI');
      expect(slipTeks, contains('*Total gaji: Rp 4.050.000*'));
      expect(slipTeks, contains('Potong kasbon: −Rp 250.000'));
      expect(slipTeks, contains('*Diterima: Rp 3.800.000*'));
    });

    test('pdf.teks_wa: penawaran tutup tidak ganda, pengingat kas tunai, dan teks PO', () {
      const itemsWa = [
        InvoiceItemEntity(id: 'W-A', invoiceId: 'W-1', kodeBarang: 'CUP-1', namaBarang: 'Cup A', qty: 1000, hargaSatuan: 1600, subtotal: 1600000, itemType: 'BODY', pairedKodeBarang: 'LID-95'),
        InvoiceItemEntity(id: 'W-B', invoiceId: 'W-1', kodeBarang: 'CUP-2', namaBarang: 'Cup B', qty: 1000, hargaSatuan: 1600, subtotal: 1600000, itemType: 'BODY', pairedKodeBarang: 'LID-95'),
        InvoiceItemEntity(id: 'W-C', invoiceId: 'W-1', kodeBarang: 'LID-95', namaBarang: 'Tutup Dome 95', qty: 1000, hargaSatuan: 550, subtotal: 550000, itemType: 'TUTUP'),
      ];
      final waPenawaran = PenawaranHarga.buildPesan(
        const InvoiceWithDetails(
          invoice: InvoiceEntity(
            id: 'W-1',
            nomorInvoice: 'INV/IPL/11/26/0010',
            customerId: 'C-1',
            tanggal: '2026-11-10',
            subtotal: 3750000,
            diskonPersen: 10,
            diskonNominal: 0,
            ppnPersen: 11,
            totalAkhir: 3746250,
          ),
          customer: CustomerEntity(id: 'C-1', namaCustomer: 'Rina'),
          items: itemsWa,
          payments: [],
          suratJalan: null,
          totalPaid: 0,
          remainingBalance: 3746250,
          paymentStatus: 'Belum Bayar',
        ),
        '17/11/2026',
      );
      expect('Tutup Dome 95'.allMatches(waPenawaran).length, 1);
      expect(waPenawaran, contains('Diskon (10%): -Rp 375.000'));
      expect(waPenawaran, contains('DPP: Rp 3.375.000'));
      expect(waPenawaran, contains('PPN (11%): Rp 371.250'));

      final waIngatKosong = PengingatTagihan.pesanPengingat(
        'Rina',
        'INV-1',
        500000,
        '2026-11-20',
        '2026-11-10',
        const RekeningWa('Kas Tunai', '', ''),
      );
      expect(waIngatKosong, isNot(contains('ditransfer ke')));

      final waPo = teksChat('po', {
        'supplier': 'CV Plastik Jaya',
        'nomor': 'PO/IPL/2611/001',
        'rincian': '- Cup 16oz: 10.000 pcs',
        'total': 'Rp 3.500.000',
        'estimasi': 'Estimasi kirim: 15/11/2026',
      });
      expect(waPo, contains('PO/IPL/2611/001'));
      expect(waPo, contains('Rp 3.500.000'));
    });
  });
}
