import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/core/entities.dart';
import 'package:gudangku/core/indopack_repository.dart';
import 'package:gudangku/core/local_db.dart';
import 'package:gudangku/core/pdf_service.dart';
import 'package:gudangku/core/pdf_surat_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late LocalDb localDb;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pdf_test_');
    localDb = await LocalDb.open(AppDatabase(), path: tempDir.path);
  });

  tearDown(() async {
    await localDb.box.close();
    await tempDir.delete(recursive: true);
  });

  group('PDF Penawaran Harga (Quotation) - 1:1 Template', () {
    test('generateQuotationPdfBytes menghasilkan bytes valid dan tidak kosong', () async {
      final quotationData = QuotationData(
        nomorQuotation: 'IPL/QT/XI/2026/001',
        tanggal: '14 November 2026',
        berlakuSampai: '28 November 2026',
        namaCustomer: 'Resto Kopi Lestari',
        picCustomer: 'Budi Santoso',
        telpCustomer: '0812-3456-7890',
        alamatKirim: 'Padang, Sumatera Barat',
        items: const [
          QuotationItemData(
            namaProduk: 'Cup PP Inject 14 oz Flat',
            spesifikasi: 'Cap Sambung · Sablon 1 warna · Ø 90 mm · 400 ml',
            qty: 1000,
            hargaSatuan: 1100.0,
            jumlah: 1100000.0,
          ),
          QuotationItemData(
            namaProduk: 'Cup PET 14 oz Flat',
            spesifikasi: 'Sippy Lid · Sablon 1 warna · Ø 92.5 mm · 410 ml',
            qty: 1000,
            hargaSatuan: 820.0,
            jumlah: 820000.0,
          ),
          QuotationItemData(
            namaProduk: 'Cup PP 14 oz Flat',
            spesifikasi: 'Sippy Lid · Sablon 1 warna · Ø 93 mm · 420 ml',
            qty: 1000,
            hargaSatuan: 650.0,
            jumlah: 650000.0,
          ),
        ],
        ongkosKirim: 0,
        tarifPpn: 0,
      );

      final bytes = await PdfSuratGenerator.generateQuotationPdfBytes(
        data: quotationData,
      );

      expect(bytes, isNotEmpty);
      expect(bytes.length, greaterThan(1500));
      // Pastikan header magic PDF '%PDF'
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });

    test('QuotationData.fromInvoice membentuk struktur quotation lengkap dari InvoiceWithDetails', () {
      const inv = InvoiceEntity(
        id: 'INV-001',
        nomorInvoice: 'IPL/2026/045',
        customerId: 'CUST-1',
        tanggal: '2026-11-14',
        subtotal: 800000,
        totalAkhir: 850000,
        alamatKirim: 'Jl. Pemuda No. 10, Padang',
      );
      const cust = CustomerEntity(
        id: 'CUST-1',
        namaCustomer: 'Budi Santoso',
        namaBisnis: 'Kopi Kenangan Indah',
        phone: '08123456789',
        alamat: 'Jl. Pemuda No. 10, Padang',
      );
      const items = [
        InvoiceItemEntity(
          id: 'IT-1',
          invoiceId: 'INV-001',
          no: 1,
          kodeBarang: 'CUP-14-PP',
          namaBarang: 'Cup PP 14 oz Flat',
          qty: 1000,
          hargaSatuan: 650.0,
          subtotal: 650000.0,
          printSablon: 'Sablon 1 warna',
          warnaSablon: 'Hitam',
          pairedKodeBarang: 'TUTUP-SIPPY-93',
          itemType: 'BODY',
        ),
        InvoiceItemEntity(
          id: 'IT-2',
          invoiceId: 'INV-001',
          no: 2,
          kodeBarang: 'TUTUP-SIPPY-93',
          namaBarang: 'Sippy Lid 93 mm',
          qty: 1000,
          hargaSatuan: 150.0,
          subtotal: 150000.0,
          itemType: 'TUTUP',
        ),
      ];

      const details = InvoiceWithDetails(
        invoice: inv,
        customer: cust,
        items: items,
        payments: [],
        suratJalan: null,
        totalPaid: 0,
        remainingBalance: 850000,
        paymentStatus: 'Belum Bayar',
      );
      final q = QuotationData.fromInvoice(details, masaBerlakuHari: 14);

      expect(q.namaCustomer, 'Kopi Kenangan Indah');
      expect(q.picCustomer, 'Budi Santoso');
      expect(q.alamatKirim, 'Jl. Pemuda No. 10, Padang');
      expect(q.items.length, 1); // Tutup dipasangkan sebagai spesifikasi di bawah body
      expect(q.items.first.namaProduk, 'Cup PP 14 oz Flat');
      expect(q.items.first.spesifikasi, contains('Sippy Lid 93 mm'));
      expect(q.items.first.spesifikasi, contains('Sablon 1 warna'));
      expect(q.ongkosKirim, 50000); // 850000 - 800000
      expect(q.total, 850000);
    });

    test('QuotationTemplate load & save persistensi di LocalDb', () async {
      final tpl = QuotationTemplate.load(localDb: localDb);
      expect(tpl.companyName, 'INDOPACK LESTARI');
      expect(tpl.masaBerlakuHari, 14);

      final custom = QuotationTemplate(
        companyName: 'INDOPACK LESTARI CABANG',
        tagline: 'PREMIUM PACKAGING',
        street: 'Jl. Merdeka No. 1',
        cityPostal: 'Padang 25000',
        phone: '0811-2233-4455',
        instagram: '@indopack_padang',
        bankName: 'MANDIRI',
        accountNumber: '1234567890',
        accountHolder: 'ANDRIANSYAH',
        catatanRekening: 'Transfer hanya ke rekening Mandiri resmi.',
        masaBerlakuHari: 21,
        syaratKetentuan: const ['S&K khusus 1', 'S&K khusus 2'],
        namaPenandatangan: 'ANDRIANSYAH S.T.',
        jabatanPenandatangan: 'Direktur Utama',
        kotaTtd: 'Padang',
      );
      await QuotationTemplate.save(localDb, custom);

      final reloaded = QuotationTemplate.load(localDb: localDb);
      expect(reloaded.companyName, 'INDOPACK LESTARI CABANG');
      expect(reloaded.bankName, 'MANDIRI');
      expect(reloaded.masaBerlakuHari, 21);
      expect(reloaded.syaratKetentuan.length, 2);
    });
  });

  group('PDF Surat Keterangan Penunjukan Marketing - 1:1 Template', () {
    test('generateSuratMarketingPdfBytes menghasilkan multi-page PDF untuk beberapa marketing', () async {
      final agents = const [
        MarketingAgentData(
          id: 'MKT-01',
          nama: 'ANGGA PUTRA',
          alamat: 'Jl. Air Camar No. 28, RT 002 / RW 008, Kel. Parak Gadang Timur, Kota Padang',
          noHp: '0853-5885-2906',
          wilayah: 'SUMATERA BARAT',
        ),
        MarketingAgentData(
          id: 'MKT-02',
          nama: 'RAHMAT',
          alamat: 'Komplek Dangau Teduh No. 31, Kel. Banda Buek, Kota Padang',
          noHp: '0813-6348-4419',
          wilayah: 'SUMATERA BARAT',
        ),
      ];

      final bytes = await PdfSuratGenerator.generateSuratMarketingPdfBytes(
        daftarMarketing: agents,
      );

      expect(bytes, isNotEmpty);
      expect(bytes.length, greaterThan(2000));
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });

    test('SuratMarketingTemplate load & save persistensi di LocalDb', () async {
      final tpl = SuratMarketingTemplate.load(
        localDb: localDb,
        profile: const CompanyProfileEntity(atasNama: 'ANDRIANSYAH'),
      );
      expect(tpl.companyName, 'INDOPACK LESTARI');
      expect(tpl.namaPenandatangan, 'ANDRIANSYAH');
      expect(tpl.ruangLingkup.length, 4);
      expect(tpl.ketentuan.length, 4);

      final custom = SuratMarketingTemplate(
        companyName: 'INDOPACK LESTARI',
        street: 'Jl. Baru No. 10',
        cityPostal: 'Tangerang 15560',
        phone: '0812-2159-7750',
        instagram: '@indopack_lestari',
        namaPenandatangan: 'ANDRIANSYAH',
        jabatanPenandatangan: 'Owner & Founder',
        alamatUsaha: 'Jl. Baru No. 10, Tangerang',
        bankName: 'BCA',
        accountNumber: '0450940534',
        accountHolder: 'ANDRIANSYAH',
        ruangLingkup: const ['Lingkup 1', 'Lingkup 2'],
        ketentuan: const ['Ketentuan 1', 'Ketentuan 2'],
        kotaSurat: 'Tangerang',
      );
      await SuratMarketingTemplate.save(localDb, custom);

      final reloaded = SuratMarketingTemplate.load(localDb: localDb);
      expect(reloaded.jabatanPenandatangan, 'Owner & Founder');
      expect(reloaded.ruangLingkup.length, 2);
    });
  });
}
