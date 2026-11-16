import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'entities.dart';
import 'helpers.dart';
import 'indopack_repository.dart';
import 'local_db.dart';
import 'payment_methods.dart';

// Maroon brand Indopack Lestari (sesuai dokumen acuan)
final PdfColor _maroon = PdfColor.fromHex('#8B261D');
final PdfColor _maroonSoft = PdfColor.fromHex('#FDF5F5');
final PdfColor _abuGaris = PdfColor.fromHex('#CCCCCC');
final PdfColor _abuLatar = PdfColor.fromHex('#F7F7F7');

const _bulanRomawi = ['', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII'];

const _namaBulanIndo = [
  '',
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember'
];

String formatTanggalLengkapIndo(DateTime d) => '${d.day} ${_namaBulanIndo[d.month]} ${d.year}';

/// Template untuk Dokumen Penawaran Harga (Quotation)
class QuotationTemplate {
  const QuotationTemplate({
    required this.companyName,
    required this.tagline,
    required this.street,
    required this.cityPostal,
    required this.phone,
    required this.instagram,
    required this.bankName,
    required this.accountNumber,
    required this.accountHolder,
    required this.catatanRekening,
    required this.masaBerlakuHari,
    required this.syaratKetentuan,
    required this.namaPenandatangan,
    required this.jabatanPenandatangan,
    required this.kotaTtd,
  });

  final String companyName;
  final String tagline;
  final String street;
  final String cityPostal;
  final String phone;
  final String instagram;
  final String bankName;
  final String accountNumber;
  final String accountHolder;
  final String catatanRekening;
  final int masaBerlakuHari;
  final List<String> syaratKetentuan;
  final String namaPenandatangan;
  final String jabatanPenandatangan;
  final String kotaTtd;

  static const List<String> bawaanSyaratKetentuan = [
    'Masa berlaku penawaran 14 hari sejak tanggal penawaran. Setelah itu harga dapat berubah sewaktu-waktu dan tidak mengikat.',
    'Harga satuan sudah termasuk sablon sesuai keterangan pada tabel dan biaya pengiriman ke alamat tujuan di atas.',
    'Minimum order (MOQ) 1.000 pcs per item.',
    'Term of payment : transfer sebelum pengiriman.',
    'Estimasi pengerjaan printing 3-7 hari kerja, dihitung sejak mockup disetujui dan pembayaran diterima.',
    'Revisi mockup maksimal 2 kali.',
  ];

  static QuotationTemplate defaults([CompanyProfileEntity? profile]) => QuotationTemplate(
        companyName: profile?.namaPerusahaan ?? 'INDOPACK LESTARI',
        tagline: 'TRUSTED PACKING & CUP PARTNER',
        street: 'Jl. Edelweis Blok KA No. 26, Bumi Indah Tahap 5',
        cityPostal: 'Kel. Sukamantri, Pasarkemis, Kab. Tangerang 15560',
        phone: 'WhatsApp 0812-2159-7750',
        instagram: '@indopack_lestari',
        bankName: profile?.namaBank ?? 'BCA',
        accountNumber: profile?.nomorRekening ?? '0450940534',
        accountHolder: profile?.atasNama ?? 'ANDRIANSYAH (Pemilik Indopack Lestari)',
        catatanRekening:
            'Seluruh transaksi hanya dilakukan ke rekening di atas. Pembayaran ke rekening lain tidak menjadi tanggung jawab Indopack Lestari.',
        masaBerlakuHari: 14,
        syaratKetentuan: bawaanSyaratKetentuan,
        namaPenandatangan: 'ANDRIANSYAH',
        jabatanPenandatangan: 'Pemilik Indopack Lestari',
        kotaTtd: 'Tangerang',
      );

  static QuotationTemplate load({LocalDb? localDb, CompanyProfileEntity? profile, PaymentMethod? utama}) {
    final d = defaults(profile);
    final box = localDb?.box;
    final rek = (utama != null && !utama.tunai) ? utama : null;
    final bankName = (rek != null && rek.nama.isNotEmpty) ? rek.nama : (box?.get('qt_bankName') as String? ?? d.bankName);
    final accountHolder = (rek != null && rek.atasNama.isNotEmpty)
        ? '${rek.atasNama} (Pemilik Indopack Lestari)'
        : (box?.get('qt_accountHolder') as String? ?? d.accountHolder);
    final accountNumber = (rek != null && rek.nomorRekening.isNotEmpty)
        ? rek.nomorRekening
        : (box?.get('qt_accountNumber') as String? ?? d.accountNumber);

    final rawSk = box?.get('qt_syaratKetentuan');
    final List<String> sk = (rawSk is List && rawSk.isNotEmpty) ? rawSk.cast<String>() : d.syaratKetentuan;

    return QuotationTemplate(
      companyName: box?.get('qt_companyName') as String? ?? d.companyName,
      tagline: box?.get('qt_tagline') as String? ?? d.tagline,
      street: box?.get('qt_street') as String? ?? d.street,
      cityPostal: box?.get('qt_cityPostal') as String? ?? d.cityPostal,
      phone: box?.get('qt_phone') as String? ?? d.phone,
      instagram: box?.get('qt_instagram') as String? ?? d.instagram,
      bankName: bankName,
      accountNumber: accountNumber,
      accountHolder: accountHolder,
      catatanRekening: box?.get('qt_catatanRekening') as String? ?? d.catatanRekening,
      masaBerlakuHari: (box?.get('qt_masaBerlakuHari') as num?)?.toInt() ?? d.masaBerlakuHari,
      syaratKetentuan: sk,
      namaPenandatangan: box?.get('qt_namaPenandatangan') as String? ?? d.namaPenandatangan,
      jabatanPenandatangan: box?.get('qt_jabatanPenandatangan') as String? ?? d.jabatanPenandatangan,
      kotaTtd: box?.get('qt_kotaTtd') as String? ?? d.kotaTtd,
    );
  }

  static Future<void> save(LocalDb localDb, QuotationTemplate t) async {
    final box = localDb.box;
    await box.put('qt_companyName', t.companyName.trim());
    await box.put('qt_tagline', t.tagline.trim());
    await box.put('qt_street', t.street.trim());
    await box.put('qt_cityPostal', t.cityPostal.trim());
    await box.put('qt_phone', t.phone.trim());
    await box.put('qt_instagram', t.instagram.trim());
    await box.put('qt_bankName', t.bankName.trim());
    await box.put('qt_accountNumber', t.accountNumber.trim());
    await box.put('qt_accountHolder', t.accountHolder.trim());
    await box.put('qt_catatanRekening', t.catatanRekening.trim());
    await box.put('qt_masaBerlakuHari', t.masaBerlakuHari);
    await box.put('qt_syaratKetentuan', t.syaratKetentuan);
    await box.put('qt_namaPenandatangan', t.namaPenandatangan.trim());
    await box.put('qt_jabatanPenandatangan', t.jabatanPenandatangan.trim());
    await box.put('qt_kotaTtd', t.kotaTtd.trim());
  }
}

/// Data Baris Barang pada Penawaran Harga
class QuotationItemData {
  const QuotationItemData({
    required this.namaProduk,
    this.spesifikasi = '',
    required this.qty,
    required this.hargaSatuan,
    required this.jumlah,
  });

  final String namaProduk;
  final String spesifikasi;
  final int qty;
  final double hargaSatuan;
  final double jumlah;
}

/// Data Lengkap Penawaran Harga (Quotation)
class QuotationData {
  const QuotationData({
    required this.nomorQuotation,
    required this.tanggal,
    required this.berlakuSampai,
    required this.namaCustomer,
    this.picCustomer,
    this.telpCustomer,
    this.alamatKirim,
    this.perihal = 'Penawaran Harga Produk Packaging',
    required this.items,
    this.ongkosKirim,
    this.tarifPpn = 0.0,
    this.totalOverride,
  });

  final String nomorQuotation;
  final String tanggal;
  final String berlakuSampai;
  final String namaCustomer;
  final String? picCustomer;
  final String? telpCustomer;
  final String? alamatKirim;
  final String perihal;
  final List<QuotationItemData> items;
  final double? ongkosKirim;
  final double tarifPpn;
  final double? totalOverride;

  double get subtotal => items.fold(0.0, (sum, it) => sum + it.jumlah);
  double get ppnNominal => tarifPpn > 0 ? (subtotal * tarifPpn / 100).roundToDouble() : 0.0;
  double get total => totalOverride ?? (subtotal + (ongkosKirim ?? 0.0) + ppnNominal);

  /// Konversi dari InvoiceWithDetails (Odoo-style: buat penawaran langsung dari invoice / draft)
  factory QuotationData.fromInvoice(
    InvoiceWithDetails d, {
    int masaBerlakuHari = 14,
    String? nomorQuotationCustom,
  }) {
    final inv = d.invoice;
    final cust = d.customer;
    final now = DateTime.tryParse(inv.tanggal) ?? DateTime.now();
    final validUntil = now.add(Duration(days: masaBerlakuHari));

    final romawi = (now.month >= 1 && now.month <= 12) ? _bulanRomawi[now.month] : 'XI';
    final urut = inv.nomorInvoice.split('/').last;
    final autoNomor = nomorQuotationCustom ?? 'IPL/QT/$romawi/${now.year}/$urut';

    final qItems = <QuotationItemData>[];
    // Kelompokkan cup (BODY) dan pasangannya (TUTUP) seperti pada template
    final body = d.items.where((it) => it.itemType.toUpperCase() == 'BODY').toList();
    final lain = d.items.where((it) => it.itemType.toUpperCase() != 'BODY').toList();
    final terpakai = <String>{};

    for (final b in body) {
      terpakai.add(b.id);
      final specs = <String>[];
      final tutup = d.items
          .where((x) => x.itemType.toUpperCase() == 'TUTUP' && x.kodeBarang == b.pairedKodeBarang && terpakai.add(x.id))
          .firstOrNull;

      if (tutup != null) {
        specs.add(tutup.namaBarang);
      } else if ((b.pairedKodeBarang ?? '').isNotEmpty) {
        specs.add('Tutup ${b.pairedKodeBarang}');
      }

      if ((b.printSablon ?? '').isNotEmpty && b.printSablon != 'Polos') {
        specs.add(b.printSablon!);
      }
      if ((b.warnaSablon ?? '').isNotEmpty && b.warnaSablon != '-') {
        specs.add(b.warnaSablon!);
      }

      qItems.add(
        QuotationItemData(
          namaProduk: b.namaBarang,
          spesifikasi: specs.join(' · '),
          qty: b.qty,
          hargaSatuan: b.hargaSatuan,
          jumlah: b.subtotal,
        ),
      );
    }

    for (final x in lain) {
      if (!terpakai.add(x.id)) continue;
      qItems.add(
        QuotationItemData(
          namaProduk: x.namaBarang,
          spesifikasi: x.itemType == 'TUTUP' ? 'Tutup pelengkap' : '',
          qty: x.qty,
          hargaSatuan: x.hargaSatuan,
          jumlah: x.subtotal,
        ),
      );
    }

    final selisih = inv.totalAkhir - (inv.subtotal + inv.ppnNominal);
    final ongkir = selisih > 0 ? selisih : null;

    return QuotationData(
      nomorQuotation: autoNomor,
      tanggal: formatTanggalLengkapIndo(now),
      berlakuSampai: formatTanggalLengkapIndo(validUntil),
      namaCustomer: cust?.namaBisnis?.trim().isNotEmpty == true ? cust!.namaBisnis! : (cust?.namaCustomer ?? 'Pelanggan'),
      picCustomer: cust?.namaBisnis?.trim().isNotEmpty == true ? cust!.namaCustomer : null,
      telpCustomer: cust?.phone,
      alamatKirim: inv.alamatTujuan(cust) ?? '',
      items: qItems,
      ongkosKirim: ongkir,
      tarifPpn: inv.ppnPersen,
      totalOverride: inv.totalAkhir > 0 ? inv.totalAkhir : null,
    );
  }
}

/// Template untuk Surat Keterangan Penunjukan Marketing
class SuratMarketingTemplate {
  const SuratMarketingTemplate({
    required this.companyName,
    required this.street,
    required this.cityPostal,
    required this.phone,
    required this.instagram,
    required this.namaPenandatangan,
    required this.jabatanPenandatangan,
    required this.alamatUsaha,
    required this.bankName,
    required this.accountNumber,
    required this.accountHolder,
    required this.ruangLingkup,
    required this.ketentuan,
    required this.kotaSurat,
  });

  final String companyName;
  final String street;
  final String cityPostal;
  final String phone;
  final String instagram;
  final String namaPenandatangan;
  final String jabatanPenandatangan;
  final String alamatUsaha;
  final String bankName;
  final String accountNumber;
  final String accountHolder;
  final List<String> ruangLingkup;
  final List<String> ketentuan;
  final String kotaSurat;

  static const List<String> bawaanRuangLingkup = [
    'Memperkenalkan dan memasarkan produk Indopack Lestari (cup, bowl dan lid paper / PP / PET dengan cetak custom) kepada calon pelanggan di wilayah {WILAYAH}.',
    'Menyampaikan katalog dan penawaran harga sesuai price list resmi Indopack Lestari yang berlaku.',
    'Menerima permintaan dan pemesanan dari pelanggan, lalu meneruskannya kepada Indopack Lestari untuk diproses.',
    'Menjalin dan menjaga hubungan baik dengan calon pelanggan maupun pelanggan di wilayah tersebut.',
  ];

  static const List<String> bawaanKetentuan = [
    'Wilayah kerja meliputi seluruh {WILAYAH} tanpa pembagian wilayah. Penunjukan ini tidak bersifat eksklusif.',
    'Harga, ketentuan pemesanan (minimum order 1.000 pcs per item) dan syarat penjualan mengikuti price list resmi Indopack Lestari. Marketing tidak berwenang mengubahnya, memberi diskon di luar price list, menerima pembayaran tunai, maupun membuat perjanjian atau utang atas nama Indopack Lestari tanpa persetujuan tertulis.',
    'Marketing dalam menjalankan tugasnya wajib bersikap jujur, sopan, dan menjaga nama baik Indopack Lestari.',
    'Surat ini berlaku sejak tanggal ditetapkan sampai dengan adanya pemberitahuan lebih lanjut dari Indopack Lestari, dan dapat dicabut sewaktu-waktu apabila diperlukan.',
  ];

  static SuratMarketingTemplate defaults([CompanyProfileEntity? profile]) => SuratMarketingTemplate(
        companyName: profile?.namaPerusahaan ?? 'INDOPACK LESTARI',
        street: 'Jl. Edelweis Blok KA No. 26, Bumi Indah Tahap 5',
        cityPostal: 'Kel. Sukamantri, Pasarkemis, Kab. Tangerang 15560',
        phone: 'WhatsApp: 0812-2159-7750',
        instagram: 'Instagram: @indopack_lestari',
        namaPenandatangan: 'ANDRIANSYAH',
        jabatanPenandatangan: 'Pemilik Indopack Lestari',
        alamatUsaha:
            'Jl. Edelweis Blok KA No. 26, Bumi Indah Tahap 5, Kel. Sukamantri, Kec. Pasarkemis, Kab. Tangerang 15560',
        bankName: profile?.namaBank ?? 'BCA',
        accountNumber: profile?.nomorRekening ?? '0450940534',
        accountHolder: profile?.atasNama ?? 'ANDRIANSYAH\n(Pemilik Indopack Lestari)',
        ruangLingkup: bawaanRuangLingkup,
        ketentuan: bawaanKetentuan,
        kotaSurat: 'Tangerang',
      );

  static SuratMarketingTemplate load({LocalDb? localDb, CompanyProfileEntity? profile, PaymentMethod? utama}) {
    final d = defaults(profile);
    final box = localDb?.box;
    final rek = (utama != null && !utama.tunai) ? utama : null;
    final bankName = (rek != null && rek.nama.isNotEmpty) ? rek.nama : (box?.get('sm_bankName') as String? ?? d.bankName);
    final accountHolder = (rek != null && rek.atasNama.isNotEmpty)
        ? '${rek.atasNama}\n(Pemilik Indopack Lestari)'
        : (box?.get('sm_accountHolder') as String? ?? d.accountHolder);
    final accountNumber = (rek != null && rek.nomorRekening.isNotEmpty)
        ? rek.nomorRekening
        : (box?.get('sm_accountNumber') as String? ?? d.accountNumber);

    final rawRl = box?.get('sm_ruangLingkup');
    final List<String> rl = (rawRl is List && rawRl.isNotEmpty) ? rawRl.cast<String>() : d.ruangLingkup;
    final rawKt = box?.get('sm_ketentuan');
    final List<String> kt = (rawKt is List && rawKt.isNotEmpty) ? rawKt.cast<String>() : d.ketentuan;

    return SuratMarketingTemplate(
      companyName: box?.get('sm_companyName') as String? ?? d.companyName,
      street: box?.get('sm_street') as String? ?? d.street,
      cityPostal: box?.get('sm_cityPostal') as String? ?? d.cityPostal,
      phone: box?.get('sm_phone') as String? ?? d.phone,
      instagram: box?.get('sm_instagram') as String? ?? d.instagram,
      namaPenandatangan: box?.get('sm_namaPenandatangan') as String? ?? d.namaPenandatangan,
      jabatanPenandatangan: box?.get('sm_jabatanPenandatangan') as String? ?? d.jabatanPenandatangan,
      alamatUsaha: box?.get('sm_alamatUsaha') as String? ?? d.alamatUsaha,
      bankName: bankName,
      accountNumber: accountNumber,
      accountHolder: accountHolder,
      ruangLingkup: rl,
      ketentuan: kt,
      kotaSurat: box?.get('sm_kotaSurat') as String? ?? d.kotaSurat,
    );
  }

  static Future<void> save(LocalDb localDb, SuratMarketingTemplate t) async {
    final box = localDb.box;
    await box.put('sm_companyName', t.companyName.trim());
    await box.put('sm_street', t.street.trim());
    await box.put('sm_cityPostal', t.cityPostal.trim());
    await box.put('sm_phone', t.phone.trim());
    await box.put('sm_instagram', t.instagram.trim());
    await box.put('sm_namaPenandatangan', t.namaPenandatangan.trim());
    await box.put('sm_jabatanPenandatangan', t.jabatanPenandatangan.trim());
    await box.put('sm_alamatUsaha', t.alamatUsaha.trim());
    await box.put('sm_bankName', t.bankName.trim());
    await box.put('sm_accountNumber', t.accountNumber.trim());
    await box.put('sm_accountHolder', t.accountHolder.trim());
    await box.put('sm_ruangLingkup', t.ruangLingkup);
    await box.put('sm_ketentuan', t.ketentuan);
    await box.put('sm_kotaSurat', t.kotaSurat.trim());
  }
}

/// Data Personel Marketing yang Diberikan Penunjukan
class MarketingAgentData {
  const MarketingAgentData({
    required this.id,
    required this.nama,
    required this.alamat,
    required this.noHp,
    required this.wilayah,
    this.nomorSurat,
    this.tanggalSurat,
    this.aktif = true,
  });

  final String id;
  final String nama;
  final String alamat;
  final String noHp;
  final String wilayah;
  final String? nomorSurat;
  final String? tanggalSurat;
  final bool aktif;

  Map<String, dynamic> toMap() => {
        'id': id,
        'nama': nama,
        'alamat': alamat,
        'noHp': noHp,
        'wilayah': wilayah,
        'nomorSurat': nomorSurat,
        'tanggalSurat': tanggalSurat,
        'aktif': aktif,
      };

  factory MarketingAgentData.fromMap(Map<dynamic, dynamic> m) => MarketingAgentData(
        id: (m['id'] as String?) ?? '',
        nama: (m['nama'] as String?) ?? '',
        alamat: (m['alamat'] as String?) ?? '',
        noHp: (m['noHp'] as String?) ?? '',
        wilayah: (m['wilayah'] as String?) ?? 'Sumatera Barat',
        nomorSurat: m['nomorSurat'] as String?,
        tanggalSurat: m['tanggalSurat'] as String?,
        aktif: (m['aktif'] as bool?) ?? true,
      );
}

/// Generator PDF untuk Penawaran Harga dan Surat Penunjukan Marketing
class PdfSuratGenerator {
  // ---------------------------------------------------------------------------
  // 1. PDF PENAWARAN HARGA (QUOTATION) - 1:1 TEMPLATE HALAMAN 1
  // ---------------------------------------------------------------------------
  static Future<Uint8List> generateQuotationPdfBytes({
    required QuotationData data,
    QuotationTemplate? template,
    Uint8List? logo,
  }) async {
    final tpl = template ?? QuotationTemplate.defaults();
    final pdf = pw.Document();

    Uint8List? logoBytes = logo;
    if (logoBytes == null || logoBytes.isEmpty) {
      try {
        final b = await rootBundle.load('assets/logo_indopack.png');
        logoBytes = b.buffer.asUint8List();
      } catch (_) {}
    }

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 36, vertical: 28),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header Perusahaan
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      if (logoBytes != null && logoBytes.isNotEmpty)
                        pw.Container(
                          width: 48,
                          height: 48,
                          margin: const pw.EdgeInsets.only(right: 10),
                          child: pw.Image(pw.MemoryImage(logoBytes)),
                        ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            tpl.companyName,
                            style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: _maroon),
                          ),
                          pw.SizedBox(height: 1),
                          pw.Text(
                            tpl.tagline,
                            style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, letterSpacing: 0.5),
                          ),
                        ],
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(tpl.street, style: const pw.TextStyle(fontSize: 7.5)),
                      pw.Text(tpl.cityPostal, style: const pw.TextStyle(fontSize: 7.5)),
                      pw.SizedBox(height: 2),
                      pw.Text('${tpl.phone}  ·  ${tpl.instagram}',
                          style: pw.TextStyle(fontSize: 7.5, color: _maroon, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              // Garis Maroon Tebal
              pw.Container(height: 3, color: _maroon),
              pw.SizedBox(height: 10),

              // Baris Judul & Nomor/Tanggal
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'PENAWARAN HARGA',
                        style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: _maroon),
                      ),
                      pw.Text(
                        'Quotation',
                        style: pw.TextStyle(fontSize: 11, fontStyle: pw.FontStyle.italic, color: PdfColors.grey700),
                      ),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: _abuGaris, width: 0.7),
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _metaRow('Nomor', data.nomorQuotation),
                        pw.SizedBox(height: 2),
                        _metaRow('Tanggal', data.tanggal),
                        pw.SizedBox(height: 2),
                        _metaRow('Berlaku s.d.', data.berlakuSampai),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 10),

              // KEPADA YTH
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: pw.BoxDecoration(
                  color: _abuLatar,
                  border: pw.Border.all(color: _abuGaris, width: 0.5),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('KEPADA YTH.',
                        style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: _maroon)),
                    pw.SizedBox(height: 2),
                    pw.Text(data.namaCustomer, style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
                    if ((data.picCustomer ?? '').isNotEmpty || (data.telpCustomer ?? '').isNotEmpty)
                      pw.Text('PIC : ${data.picCustomer ?? '-'}   ·   Telp : ${data.telpCustomer ?? '-'}',
                          style: const pw.TextStyle(fontSize: 8)),
                    if ((data.alamatKirim ?? '').isNotEmpty)
                      pw.Text('Alamat kirim : ${data.alamatKirim}', style: const pw.TextStyle(fontSize: 8)),
                  ],
                ),
              ),
              pw.SizedBox(height: 8),

              // Perihal & Pembuka
              pw.Text('Perihal : ${data.perihal}', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 2),
              pw.Text('Dengan hormat, bersama ini kami sampaikan penawaran harga produk sebagai berikut:',
                  style: const pw.TextStyle(fontSize: 8)),
              pw.SizedBox(height: 6),

              // Tabel Item Penawaran
              pw.Table(
                columnWidths: const {
                  0: pw.FixedColumnWidth(26),
                  1: pw.FlexColumnWidth(5),
                  2: pw.FixedColumnWidth(60),
                  3: pw.FixedColumnWidth(75),
                  4: pw.FixedColumnWidth(85),
                },
                border: pw.TableBorder.all(color: _abuGaris, width: 0.5),
                children: [
                  // Header Tabel
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: _maroon),
                    children: [
                      _thCell('No', align: pw.TextAlign.center),
                      _thCell('Nama Produk & Spesifikasi'),
                      _thCell('Qty (pcs)', align: pw.TextAlign.right),
                      _thCell('Harga / pcs', align: pw.TextAlign.right),
                      _thCell('Jumlah', align: pw.TextAlign.right),
                    ],
                  ),
                  // Baris-baris produk
                  for (var i = 0; i < data.items.length; i++)
                    pw.TableRow(
                      decoration: pw.BoxDecoration(color: i.isEven ? PdfColors.white : _maroonSoft),
                      children: [
                        _tdCell('${i + 1}', align: pw.TextAlign.center),
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                data.items[i].namaProduk,
                                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                              ),
                              if (data.items[i].spesifikasi.isNotEmpty)
                                pw.Text(
                                  data.items[i].spesifikasi,
                                  style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey800),
                                ),
                            ],
                          ),
                        ),
                        _tdCell(Formatters.formatNumber(data.items[i].qty), align: pw.TextAlign.right),
                        _tdCell(Formatters.formatRupiah(data.items[i].hargaSatuan), align: pw.TextAlign.right),
                        _tdCell(Formatters.formatRupiah(data.items[i].jumlah),
                            align: pw.TextAlign.right, bold: true),
                      ],
                    ),
                ],
              ),

              // Ringkasan Subtotal / Ongkir / PPN / TOTAL
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Container(
                  width: 250,
                  margin: const pw.EdgeInsets.only(top: 4),
                  child: pw.Column(
                    children: [
                      _summaryRow('Subtotal', Formatters.formatRupiah(data.subtotal)),
                      _summaryRow(
                        'Ongkos kirim (isi angka bila ditagihkan terpisah)',
                        data.ongkosKirim == null || data.ongkosKirim! <= 0
                            ? 'Termasuk'
                            : Formatters.formatRupiah(data.ongkosKirim!),
                      ),
                      _summaryRow(
                        'PPN (ubah tarif bila dikenakan)',
                        data.tarifPpn <= 0 ? '0% -' : '${data.tarifPpn.toStringAsFixed(0)}% ${Formatters.formatRupiah(data.ppnNominal)}',
                      ),
                      pw.Container(
                        margin: const pw.EdgeInsets.only(top: 2),
                        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        color: _maroon,
                        child: pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text('TOTAL',
                                style: pw.TextStyle(
                                    fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
                            pw.Text(Formatters.formatRupiah(data.total),
                                style: pw.TextStyle(
                                    fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 8),

              // SYARAT & KETENTUAN
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                color: _maroon,
                child: pw.Text(
                  'SYARAT & KETENTUAN',
                  style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                ),
              ),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(6),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: _abuGaris, width: 0.5),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < tpl.syaratKetentuan.length; i++)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(bottom: 1.5),
                        child: pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.SizedBox(
                              width: 14,
                              child: pw.Text('${i + 1}.', style: const pw.TextStyle(fontSize: 7.5)),
                            ),
                            pw.Expanded(
                              child: pw.Text(tpl.syaratKetentuan[i], style: const pw.TextStyle(fontSize: 7.5)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              pw.SizedBox(height: 6),

              // REKENING RESMI PEMBAYARAN
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: pw.BoxDecoration(
                  color: _abuLatar,
                  border: pw.Border(left: pw.BorderSide(color: _maroon, width: 4)),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('REKENING RESMI PEMBAYARAN',
                        style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: _maroon)),
                    pw.SizedBox(height: 1),
                    pw.Text(
                      '${tpl.bankName}  ${tpl.accountNumber}  a.n. ${tpl.accountHolder}',
                      style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                    ),
                    pw.SizedBox(height: 1),
                    pw.Text(
                      tpl.catatanRekening,
                      style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 6),

              pw.Text(
                'Demikian penawaran ini kami sampaikan. Atas perhatian dan kerja samanya kami ucapkan terima kasih.',
                style: const pw.TextStyle(fontSize: 7.5),
              ),
              pw.SizedBox(height: 10),

              // Tanda Tangan Dual
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Disetujui oleh pelanggan,', style: const pw.TextStyle(fontSize: 8)),
                      pw.SizedBox(height: 40),
                      pw.Container(width: 150, height: 0.5, color: PdfColors.black),
                      pw.SizedBox(height: 2),
                      pw.Text('Nama / tanda tangan / tanggal',
                          style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('Hormat kami,', style: const pw.TextStyle(fontSize: 8)),
                      pw.Text(tpl.companyName,
                          style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: _maroon)),
                      pw.SizedBox(height: 35),
                      pw.Text(tpl.namaPenandatangan,
                          style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                      pw.Text(tpl.jabatanPenandatangan, style: const pw.TextStyle(fontSize: 7.5)),
                    ],
                  ),
                ],
              ),
              pw.Spacer(),

              // Footer Bawah
              pw.Container(
                alignment: pw.Alignment.center,
                padding: const pw.EdgeInsets.only(top: 4),
                decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: PdfColors.grey400, width: 0.5))),
                child: pw.Text(
                  '${tpl.companyName}  ·  ${tpl.tagline}  ·  ${tpl.phone}  ·  Instagram ${tpl.instagram}',
                  style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  // ---------------------------------------------------------------------------
  // 2. SURAT KETERANGAN PENUNJUKAN MARKETING - 1:1 DENGAN DOKUMEN ACUAN
  // ---------------------------------------------------------------------------
  static Future<Uint8List> generateSuratMarketingPdfBytes({
    required List<MarketingAgentData> daftarMarketing,
    SuratMarketingTemplate? template,
    Uint8List? logo,
  }) async {
    final tpl = template ?? SuratMarketingTemplate.defaults();
    final pdf = pw.Document();

    Uint8List? logoBytes = logo;
    if (logoBytes == null || logoBytes.isEmpty) {
      try {
        final b = await rootBundle.load('assets/logo_indopack.png');
        logoBytes = b.buffer.asUint8List();
      } catch (_) {}
    }

    // Setiap marketing mendapatkan 1 halaman bersih
    for (final m in daftarMarketing) {
      final now = DateTime.now();
      final romawi = (now.month >= 1 && now.month <= 12) ? _bulanRomawi[now.month] : 'XI';
      final nomorSurat = (m.nomorSurat != null && m.nomorSurat!.trim().isNotEmpty)
          ? m.nomorSurat!
          : '........ / IPL / $romawi / ${now.year}';
      final tglSurat = (m.tanggalSurat != null && m.tanggalSurat!.trim().isNotEmpty)
          ? m.tanggalSurat!
          : formatTanggalLengkapIndo(now);

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(horizontal: 42, vertical: 36),
          build: (context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Header Perusahaan
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Row(
                      children: [
                        if (logoBytes != null && logoBytes.isNotEmpty)
                          pw.Container(
                            width: 50,
                            height: 50,
                            margin: const pw.EdgeInsets.only(right: 12),
                            child: pw.Image(pw.MemoryImage(logoBytes)),
                          ),
                        pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              tpl.companyName,
                              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _maroon),
                            ),
                            pw.SizedBox(height: 2),
                            pw.Text(
                              'CUSTOM PRINT PACKAGING',
                              style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, letterSpacing: 0.5),
                            ),
                          ],
                        ),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(tpl.street, style: const pw.TextStyle(fontSize: 7.5)),
                        pw.Text(tpl.cityPostal, style: const pw.TextStyle(fontSize: 7.5)),
                        pw.SizedBox(height: 2),
                        pw.Text(tpl.phone, style: const pw.TextStyle(fontSize: 7.5)),
                        pw.Text(tpl.instagram, style: const pw.TextStyle(fontSize: 7.5)),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 8),
                // Garis Ganda Maroon
                pw.Container(height: 2, color: _maroon),
                pw.SizedBox(height: 1.5),
                pw.Container(height: 0.8, color: _maroon),
                pw.SizedBox(height: 12),

                // Judul Dokumen
                pw.Center(
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'SURAT KETERANGAN PENUNJUKAN MARKETING',
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          decoration: pw.TextDecoration.underline,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text('Nomor : $nomorSurat', style: const pw.TextStyle(fontSize: 9.5)),
                    ],
                  ),
                ),
                pw.SizedBox(height: 12),

                // Yang bertanda tangan di bawah ini
                pw.Text('Yang bertanda tangan di bawah ini:', style: const pw.TextStyle(fontSize: 8.5)),
                pw.SizedBox(height: 4),
                _marketingIdentityRow('Nama', tpl.namaPenandatangan),
                _marketingIdentityRow('Jabatan', tpl.jabatanPenandatangan),
                _marketingIdentityRow('Alamat Usaha', tpl.alamatUsaha),
                pw.SizedBox(height: 10),

                // Dengan ini menunjuk dan memberikan kewenangan kepada
                pw.Text('Dengan ini menunjuk dan memberikan kewenangan kepada:',
                    style: const pw.TextStyle(fontSize: 8.5)),
                pw.SizedBox(height: 4),
                _marketingIdentityRow('Nama', m.nama.toUpperCase(), isBold: true),
                _marketingIdentityRow('Alamat', m.alamat),
                _marketingIdentityRow('No. HP / WhatsApp', m.noHp),
                pw.SizedBox(height: 6),

                // Paragraf Penunjukan & Wilayah
                pw.RichText(
                  text: pw.TextSpan(
                    style: const pw.TextStyle(fontSize: 8.5, height: 1.4),
                    children: [
                      const pw.TextSpan(text: 'sebagai '),
                      pw.TextSpan(
                          text: 'MARKETING', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _maroon)),
                      const pw.TextSpan(text: ' yang mewakili Indopack Lestari di wilayah '),
                      pw.TextSpan(
                          text: m.wilayah.toUpperCase(),
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _maroon)),
                      const pw.TextSpan(text: ', dengan ruang lingkup tugas sebagai berikut:'),
                    ],
                  ),
                ),
                pw.SizedBox(height: 4),

                // Ruang Lingkup (4 butir)
                for (var i = 0; i < tpl.ruangLingkup.length; i++)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 2.5),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.SizedBox(
                          width: 16,
                          child: pw.Text('${i + 1}.', style: const pw.TextStyle(fontSize: 8)),
                        ),
                        pw.Expanded(
                          child: pw.Text(
                            tpl.ruangLingkup[i].replaceAll('{WILAYAH}', m.wilayah),
                            style: const pw.TextStyle(fontSize: 8, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                pw.SizedBox(height: 6),

                // Ketentuan Penunjukan
                pw.Text('Ketentuan penunjukan:',
                    style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                for (var i = 0; i < tpl.ketentuan.length; i++)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 2.5),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.SizedBox(
                          width: 16,
                          child: pw.Text('${i + 1}.', style: const pw.TextStyle(fontSize: 8)),
                        ),
                        pw.Expanded(
                          child: pw.Text(
                            tpl.ketentuan[i].replaceAll('{WILAYAH}', m.wilayah),
                            style: const pw.TextStyle(fontSize: 8, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                pw.SizedBox(height: 8),

                // Kotak Rekening Resmi Pembayaran
                pw.Container(
                  width: double.infinity,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: pw.BoxDecoration(
                    color: _abuLatar,
                    border: pw.Border.all(color: _abuGaris, width: 0.7),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('REKENING RESMI PEMBAYARAN',
                          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: _maroon)),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        '${tpl.bankName}  ${tpl.accountNumber}  a.n. ${tpl.accountHolder}',
                        style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Seluruh transaksi hanya dilakukan ke rekening di atas. Pembayaran ke rekening lain '
                        '(termasuk rekening pribadi marketing) tidak menjadi tanggung jawab Indopack Lestari.',
                        style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey800),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 8),

                pw.Text(
                  'Demikian surat keterangan ini dibuat agar dapat dipergunakan sebagaimana mestinya.',
                  style: const pw.TextStyle(fontSize: 8),
                ),
                pw.SizedBox(height: 4),

                // Tanggal Surat
                pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Text('${tpl.kotaSurat}, $tglSurat', style: const pw.TextStyle(fontSize: 8.5)),
                ),
                pw.SizedBox(height: 6),

                // Tanda Tangan Dual
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Penerima Penunjukan,', style: const pw.TextStyle(fontSize: 8.5)),
                        pw.SizedBox(height: 40),
                        pw.Text(m.nama.toUpperCase(),
                            style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                        pw.Text('Marketing Wilayah ${m.wilayah}', style: const pw.TextStyle(fontSize: 8)),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('Hormat kami,', style: const pw.TextStyle(fontSize: 8.5)),
                        pw.Text(tpl.companyName,
                            style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: _maroon)),
                        pw.SizedBox(height: 6),
                        pw.Text('[ cap usaha ]',
                            style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600)),
                        pw.SizedBox(height: 22),
                        pw.Text(tpl.namaPenandatangan,
                            style: pw.TextStyle(
                                fontSize: 8.5,
                                fontWeight: pw.FontWeight.bold,
                                decoration: pw.TextDecoration.underline)),
                        pw.Text(tpl.jabatanPenandatangan, style: const pw.TextStyle(fontSize: 8)),
                      ],
                    ),
                  ],
                ),
                pw.Spacer(),

                // Footer Bawah
                pw.Container(
                  alignment: pw.Alignment.center,
                  padding: const pw.EdgeInsets.only(top: 4),
                  decoration: const pw.BoxDecoration(
                      border: pw.Border(top: pw.BorderSide(color: PdfColors.grey400, width: 0.5))),
                  child: pw.Text(
                    '${tpl.companyName}  ·  Custom Print Packaging  ·  ${tpl.instagram.replaceAll('Instagram: ', '')}',
                    style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700),
                  ),
                ),
              ],
            );
          },
        ),
      );
    }

    return pdf.save();
  }

  // ---------------------------------------------------------------------------
  // HELPER METADATA & TABLE CELLS
  // ---------------------------------------------------------------------------
  static pw.Widget _metaRow(String label, String value) {
    return pw.Row(
      children: [
        pw.SizedBox(
          width: 68,
          child: pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
        ),
        pw.Text(':', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
        pw.SizedBox(width: 4),
        pw.Text(value, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
      ],
    );
  }

  static pw.Widget _marketingIdentityRow(String label, String value, {bool isBold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 110,
            child: pw.Text(label, style: const pw.TextStyle(fontSize: 8.5)),
          ),
          pw.Text(':\t\t', style: const pw.TextStyle(fontSize: 8.5)),
          pw.Expanded(
            child: pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 8.5,
                fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _thCell(String text, {pw.TextAlign align = pw.TextAlign.left}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
      ),
    );
  }

  static pw.Widget _tdCell(String text, {pw.TextAlign align = pw.TextAlign.left, bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(fontSize: 8, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal),
      ),
    );
  }

  static pw.Widget _summaryRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5, horizontal: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Text(label, style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey800)),
          ),
          pw.Text(value, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }
}
