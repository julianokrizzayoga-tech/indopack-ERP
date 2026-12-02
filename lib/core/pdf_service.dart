import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'entities.dart';
import 'helpers.dart';
import 'indopack_repository.dart';
import 'label_faktur.dart';
import 'local_db.dart';
import 'payment_methods.dart';
import 'kemas.dart';
import 'pdf_surat_service.dart';
export 'pdf_surat_service.dart';

/// InvoiceTemplate
/// Port dari InvoiceTemplateSettings.kt
class InvoiceTemplate {
  const InvoiceTemplate({
    required this.companyName,
    required this.invoiceTitle,
    required this.street,
    required this.cityPostal,
    required this.bankName,
    required this.accountHolder,
    required this.accountNumber,
    required this.notes,
  });

  final String companyName;
  final String invoiceTitle;
  final String street;
  final String cityPostal;
  final String bankName;
  final String accountHolder;
  final String accountNumber;
  final String notes;

  List<String> get noteList => notes
      .split('\n')
      .map((it) => it.trim())
      .where((it) => it.isNotEmpty)
      .toList();

  static const String defaultNotes =
      'Pengerjaan akan dilakukan setelah Down Payment dikonfirmasi.\n'
      'Pengerjaan akan dilakukan dalam waktu 3-4 hari.\n'
      'Sisa tagihan harus dikirimkan setelah barang diterima.';

  static InvoiceTemplate defaults([CompanyProfileEntity? profile]) => InvoiceTemplate(
        companyName: profile?.namaPerusahaan ?? 'INDOPACK LESTARI',
        invoiceTitle: 'PROFORMA INVOICE',
        street: 'Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5',
        cityPostal: 'Kelurahan Sukamantri, Pasarkemis, Kab. Tangerang 15560',
        bankName: (profile?.namaBank ?? '').trim().isNotEmpty ? profile!.namaBank.trim() : '-',
        accountHolder: (profile?.atasNama ?? '').trim().isNotEmpty ? profile!.atasNama.trim() : (profile?.namaPerusahaan ?? 'PT IndoPack Lestari'),
        accountNumber: (profile?.nomorRekening ?? '').trim().isNotEmpty ? profile!.nomorRekening.trim() : 'Belum diatur',
        notes: defaultNotes,
      );

  static InvoiceTemplate load({LocalDb? localDb, CompanyProfileEntity? profile, PaymentMethod? utama}) {
    final d = defaults(profile);
    final box = localDb?.box;
    final rek = (utama != null && !utama.tunai) ? utama : null;
    final bankName = (rek != null && rek.nama.isNotEmpty)
        ? rek.nama
        : box?.get('tpl_bankName') as String? ?? d.bankName;
    final accountHolder = (rek != null && rek.atasNama.isNotEmpty)
        ? rek.atasNama
        : box?.get('tpl_accountHolder') as String? ?? d.accountHolder;
    final accountNumber = (rek != null && rek.nomorRekening.isNotEmpty)
        ? rek.nomorRekening
        : box?.get('tpl_accountNumber') as String? ?? d.accountNumber;

    return InvoiceTemplate(
      companyName: box?.get('tpl_companyName') as String? ?? d.companyName,
      invoiceTitle: box?.get('tpl_invoiceTitle') as String? ?? d.invoiceTitle,
      street: box?.get('tpl_street') as String? ?? d.street,
      cityPostal: box?.get('tpl_cityPostal') as String? ?? d.cityPostal,
      bankName: bankName,
      accountHolder: accountHolder,
      accountNumber: accountNumber,
      notes: box?.get('tpl_notes') as String? ?? d.notes,
    );
  }

  static Future<void> save(LocalDb localDb, InvoiceTemplate t) async {
    final box = localDb.box;
    await box.put('tpl_companyName', t.companyName.trim());
    await box.put('tpl_invoiceTitle', t.invoiceTitle.trim());
    await box.put('tpl_street', t.street.trim());
    await box.put('tpl_cityPostal', t.cityPostal.trim());
    await box.put('tpl_bankName', t.bankName.trim());
    await box.put('tpl_accountHolder', t.accountHolder.trim());
    await box.put('tpl_accountNumber', t.accountNumber.trim());
    await box.put('tpl_notes', t.notes.trim());
  }
}

/// Data class untuk invoice tagihan lain (Hutang / Piutang)
/// Port dari HpInvoicePdfGenerator.kt
class HpInvoiceItem {
  const HpInvoiceItem({
    required this.deskripsi,
    this.qty = 1.0,
    this.satuan = '',
    this.hargaSatuan = 0.0,
    this.isLumpSum = false,
    this.totalNominal = 0.0,
  });

  final String deskripsi;
  final double qty;
  final String satuan;
  final double hargaSatuan;
  final bool isLumpSum;
  final double totalNominal;

  double get subtotal => isLumpSum ? totalNominal : (qty * hargaSatuan);
}

class HpInvoiceData {
  const HpInvoiceData({
    required this.nomorInvoice,
    required this.tipe, // "PIUTANG" atau "HUTANG"
    required this.pihak,
    this.pihakKontak = '',
    this.pihakAlamat = '',
    required this.tanggal,
    this.jatuhTempo,
    required this.items,
    this.diskon = 0.0,
    this.catatan = '',
    this.status = 'Belum Bayar',
    this.dpNominal = 0.0,
    this.dpTanggal,
    this.pelunasanNominal = 0.0,
    this.pelunasanTanggal,
  });

  final String nomorInvoice;
  final String tipe;
  final String pihak;
  final String pihakKontak;
  final String pihakAlamat;
  final String tanggal;
  final String? jatuhTempo;
  final List<HpInvoiceItem> items;
  final double diskon;
  final String catatan;
  final String status;
  final double dpNominal;
  final String? dpTanggal;
  final double pelunasanNominal;
  final String? pelunasanTanggal;

  double get subtotal => items.fold(0.0, (sum, it) => sum + it.subtotal);
  double get total => (subtotal - diskon) < 0 ? 0.0 : (subtotal - diskon);
  double get totalDibayar => dpNominal + pelunasanNominal;
  double get sisaTagihan => (total - totalDibayar) < 0 ? 0.0 : (total - totalDibayar);
}

/// PdfService
/// Port dari PdfService.kt, SuratJalanPdfGenerator.kt, dan HpInvoicePdfGenerator.kt
class PdfService {
  /// Logo bawaan (salinan res/drawable/logo_ipl.png app Kotlin). Null bila aset tidak tersedia.
  static Future<Uint8List?> logoBawaan() async {
    try {
      return (await rootBundle.load('assets/logo_ipl.png')).buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  static final PdfColor yellowHeader = PdfColor.fromHex('#F2C230');

  // ---------------------------------------------------------------------------
  // 1. INVOICE PDF GENERATOR
  // ---------------------------------------------------------------------------
  static Future<Uint8List> generateInvoicePdfBytes({
    required InvoiceWithDetails details,
    InvoiceTemplate? template,
    CompanyProfileEntity? profile,
    Uint8List? logo,
  }) async {
    final pdf = pw.Document();
    final tpl = template ?? InvoiceTemplate.defaults(profile);
    logo ??= await logoBawaan();
    final inv = details.invoice;
    final cust = details.customer;

    final customerName = cust == null
        ? 'Pelanggan Umum'
        : (cust.namaBisnis != null && cust.namaBisnis!.isNotEmpty)
            ? '${cust.namaCustomer} (${cust.namaBisnis})'
            : cust.namaCustomer;

    final alamatTujuan = inv.alamatTujuan(cust) ?? cust?.alamat ?? '-';

    // Tata letak = PdfService.kt (generateInvoicePdf): margin 40, huruf 9/8/16, header tabel kuning
    // tanpa garis sel, tutup jadi sub-baris di bawah cup-nya, catatan selebar halaman lalu tanda tangan.
    const normal = pw.TextStyle(fontSize: 9);
    final bold = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold);
    const kecil = pw.TextStyle(fontSize: 8, color: PdfColors.grey800);
    // Widget PDF tidak boleh dipakai ulang di beberapa tempat: buat baru tiap garis.
    pw.Widget putus() => pw.Divider(thickness: 0.7, height: 1, borderStyle: pw.BorderStyle.dashed);

    String keterangan(InvoiceItemEntity it) {
      var d = labelBarangFaktur(it.namaBarang, kode: it.kodeBarang);
      if ((it.printSablon ?? '').isNotEmpty && it.printSablon != 'Polos') {
        final warna = (it.warnaSablon2 != null && it.warnaSablon2!.isNotEmpty && it.warnaSablon2 != '-')
            ? '${it.warnaSablon ?? '-'} + ${it.warnaSablon2}'
            : it.warnaSablon ?? '';
        d = '$d [${it.printSablon} $warna]'.trim();
      }
      if ((it.warnaTutup ?? '').isNotEmpty && it.warnaTutup != '-') {
        final q = it.qtyTutup > 0 && it.qtyTutup != it.qty ? ' ${Formatters.formatNumber(it.qtyTutup)} pcs' : '';
        d = '$d [Tutup: ${labelBarangFaktur(it.warnaTutup!)}$q]';
      }
      return d;
    }

    // Urutan baris seperti Kotlin: cup (BODY) + tutup pasangannya, lalu barang lain yang belum tampil.
    final body = details.items.where((it) => it.itemType.toUpperCase() == 'BODY').toList();
    final lain = details.items.where((it) => it.itemType.toUpperCase() != 'BODY').toList();
    final sudahTampil = <String>{};
    final baris = <(String, InvoiceItemEntity, String)>[];
    var no = 1;
    for (final b in body) {
      sudahTampil.add(b.id);
      baris.add(('${no++}.', b, keterangan(b)));
      final tutup = details.items
          .where((x) => x.itemType.toUpperCase() == 'TUTUP' && x.kodeBarang == b.pairedKodeBarang && sudahTampil.add(x.id))
          .firstOrNull;
      if (tutup != null) {
        final nama = labelBarangFaktur(tutup.namaBarang, kode: tutup.kodeBarang);
        baris.add(('', tutup, nama.toLowerCase().startsWith('tutup') ? nama : 'Tutup: $nama'));
      }
    }
    for (final x in lain) {
      if (!sudahTampil.add(x.id)) continue;
      baris.add(('${no++}.', x, labelBarangFaktur(x.namaBarang, kode: x.kodeBarang)));
    }

    // Catatan yang dicentang di invoice ini; invoice lama tanpa catatan memakai catatan default Pengaturan.
    final catatanInvoice = (inv.catatan ?? '').split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final notes = catatanInvoice.isNotEmpty ? catatanInvoice : tpl.noteList;

    pw.Widget sel(String t, {pw.TextStyle? style, pw.TextAlign align = pw.TextAlign.left}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          child: pw.Text(t, style: style ?? normal, textAlign: align),
        );
    pw.Widget nilai(String k, String v, {bool tebal = false}) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: pw.Row(children: [
            pw.Expanded(child: pw.Text(k, style: tebal ? bold : normal)),
            pw.Text(v, style: tebal ? bold : normal),
          ]),
        );

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 30),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header: logo kiri atas (lebar 200), judul + tanggal + nomor rata kanan
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  if (logo != null && logo.isNotEmpty)
                    pw.Image(pw.MemoryImage(logo), width: 200)
                  else
                    pw.Text(tpl.companyName,
                        style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#8B1A1A'))),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.SizedBox(height: 4),
                      pw.Text(tpl.invoiceTitle, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 2),
                      pw.Text('Tanggal : ${Formatters.formatDateIndo(inv.tanggal)}', style: kecil),
                      pw.Text('No : ${inv.nomorInvoice}', style: kecil),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 4),
              for (final l in [tpl.street, tpl.cityPostal].where((l) => l.trim().isNotEmpty)) pw.Text(l.trim(), style: kecil),
              pw.SizedBox(height: 6),
              pw.Divider(thickness: 0.7, height: 1, color: PdfColors.black),
              pw.SizedBox(height: 12),

              // Kepada
              pw.Row(children: [pw.Text('Kepada : ', style: normal), pw.Text(customerName, style: bold)]),
              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 15, top: 3),
                child: pw.Text(alamatTujuan, style: kecil),
              ),
              if ((cust?.npwp ?? '').isNotEmpty)
                pw.Padding(padding: const pw.EdgeInsets.only(left: 15, top: 2), child: pw.Text('NPWP: ${cust!.npwp}', style: kecil)),
              pw.SizedBox(height: 6),
              putus(),
              pw.SizedBox(height: 10),

              // Tabel barang: header kuning, baris tanpa garis sel
              pw.Table(
                columnWidths: const {
                  0: pw.FixedColumnWidth(20),
                  1: pw.FixedColumnWidth(110),
                  2: pw.FlexColumnWidth(),
                  3: pw.FixedColumnWidth(36),
                  4: pw.FixedColumnWidth(28),
                  5: pw.FixedColumnWidth(73),
                  6: pw.FixedColumnWidth(88),
                },
                children: [
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: yellowHeader),
                    children: [
                      sel('No.', style: bold),
                      sel('Kode', style: bold),
                      sel('Keterangan', style: bold),
                      sel('Qty', style: bold),
                      sel('Unit', style: bold),
                      sel('Price', style: bold, align: pw.TextAlign.right),
                      sel('Total', style: bold, align: pw.TextAlign.right),
                    ],
                  ),
                  for (final (n, it, ket) in baris)
                    pw.TableRow(children: [
                      sel(n),
                      sel(it.kodeBarang),
                      sel(ket),
                      sel(Formatters.formatNumber(it.qty)),
                      sel(it.unit),
                      sel(Formatters.formatRupiah(it.hargaSatuan), align: pw.TextAlign.right),
                      sel(Formatters.formatRupiah(it.subtotal), align: pw.TextAlign.right),
                    ]),
                ],
              ),
              pw.SizedBox(height: 4),
              putus(),
              pw.SizedBox(height: 12),

              // Kiri: rekening transfer (teks biasa). Kanan: subtotal, total, DP, sisa.
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Pembayaran Transfer :', style: bold),
                        pw.SizedBox(height: 2),
                        pw.Text('Bank: ${tpl.bankName}', style: normal),
                        pw.Text('A/N: ${tpl.accountHolder}', style: normal),
                        pw.Text('No. Rek: ${tpl.accountNumber}', style: bold),
                      ],
                    ),
                  ),
                  pw.SizedBox(
                    width: 225,
                    child: pw.Builder(builder: (_) {
                      final nominalDiskon = inv.diskonNominal > 0
                          ? inv.diskonNominal
                          : (inv.diskonPersen > 0 ? (inv.subtotal * inv.diskonPersen / 100).roundToDouble() : 0.0);
                      final labelDiskon = inv.diskonPersen > 0
                          ? 'DISKON (${inv.diskonPersen % 1 == 0 ? inv.diskonPersen.toInt() : inv.diskonPersen}%)'
                          : 'DISKON';
                      final bayar = details.payments.where((p) => p.metode != METODE_KREDIT_RETUR && p.jumlah > 0).toList();
                      final kreditRetur = details.payments.where((p) => p.metode == METODE_KREDIT_RETUR && p.jumlah > 0).toList();
                      const labelBayar = ['DOWN PAYMENT', 'PEMBAYARAN 2', 'PELUNASAN'];
                      return pw.Column(children: [
                        nilai('SUB TOTAL', Formatters.formatRupiah(inv.subtotal), tebal: true),
                        if (nominalDiskon > 0 || inv.diskonPersen > 0)
                          nilai(labelDiskon, '- ${Formatters.formatRupiah(nominalDiskon)}'),
                        // DPP + PPN hanya bila invoice dibuat saat PKP aktif.
                        if (inv.ppnPersen > 0) ...[
                          nilai('DPP', Formatters.formatRupiah(inv.dpp)),
                          nilai('PPN (${inv.ppnPersen % 1 == 0 ? inv.ppnPersen.toInt() : inv.ppnPersen}%)', Formatters.formatRupiah(inv.ppnNominal)),
                        ],
                        nilai('TOTAL ${tpl.invoiceTitle}', Formatters.formatRupiah(inv.totalAkhir), tebal: true),
                        if (bayar.length > 1 || kreditRetur.isNotEmpty) ...[
                          for (var i = 0; i < bayar.length; i++)
                            nilai(i < labelBayar.length ? labelBayar[i] : 'PEMBAYARAN ${i + 1}', Formatters.formatRupiah(bayar[i].jumlah)),
                          for (final kr in kreditRetur)
                            nilai('KREDIT RETUR', Formatters.formatRupiah(kr.jumlah)),
                          nilai('SISA TAGIHAN', Formatters.formatRupiah(details.remainingBalance), tebal: true),
                        ] else if (details.totalPaid > 0) ...[
                          nilai('DOWN PAYMENT', Formatters.formatRupiah(details.totalPaid)),
                          nilai('SISA TAGIHAN', Formatters.formatRupiah(details.remainingBalance), tebal: true),
                        ] else if (inv.downPayment > 0) ...[
                          nilai('DOWN PAYMENT', Formatters.formatRupiah(inv.downPayment)),
                          nilai('SISA TAGIHAN', Formatters.formatRupiah((inv.totalAkhir - inv.downPayment).clamp(0.0, double.infinity)), tebal: true),
                        ],
                      ]);
                    }),
                  ),
                ],
              ),
              pw.SizedBox(height: 6),
              putus(),
              pw.SizedBox(height: 6),
              pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('Terbilang : ', style: normal),
                pw.Expanded(child: pw.Text(formatTerbilangRupiah(inv.totalAkhir), style: bold)),
              ]),
              pw.SizedBox(height: 6),
              putus(),
              pw.SizedBox(height: 12),

              // Catatan selebar halaman: "Note :" lalu daftar bernomor
              if (notes.isNotEmpty)
                pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.SizedBox(width: 28, child: pw.Text('Note', style: normal)),
                  pw.SizedBox(width: 8, child: pw.Text(':', style: normal)),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < notes.length; i++)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(bottom: 2),
                            child: pw.Text('${i + 1}. ${notes[i]}', style: kecil),
                          ),
                      ],
                    ),
                  ),
                ]),

              // Tanda tangan di bawah catatan
              pw.SizedBox(height: 40),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Yang Menerima (Nama Jelas)', style: normal),
                  pw.Text('Bagian Penjualan', style: normal),
                ],
              ),
              pw.SizedBox(height: 60),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Container(width: 160, height: 0.7, color: PdfColors.black),
                  pw.Container(width: 160, height: 0.7, color: PdfColors.black),
                ],
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  // ---------------------------------------------------------------------------
  // 2. SURAT JALAN PDF GENERATOR
  // ---------------------------------------------------------------------------
  static pw.Widget _selSj(String t, {bool tebal = false, pw.TextAlign align = pw.TextAlign.left}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
        child: pw.Text(t, textAlign: align, style: pw.TextStyle(fontSize: 8.5, fontWeight: tebal ? pw.FontWeight.bold : pw.FontWeight.normal)),
      );

  static Future<Uint8List> generateSuratJalanPdfBytes({
    required SuratJalanEntity suratJalan,
    required InvoiceEntity invoice,
    required CustomerEntity? customer,
    required List<InvoiceItemEntity> items,
    CompanyProfileEntity? profile,
    Uint8List? logo,
  }) async {
    logo ??= await logoBawaan();
    // Kirim sebagian: hanya barang & pcs di surat jalan ini.
    final rin = suratJalan.rincian;
    final barisSj = (rin == null || rin.isEmpty)
        ? items
        : [
            for (final it in items)
              if ((rin[it.id] ?? 0) > 0) it.copyWith(qty: rin[it.id], qtyTutup: it.qty > 0 ? (it.qtyTutup * rin[it.id]! / it.qty).round() : 0),
          ];
    final pdf = pw.Document();
    final customerName = customer == null
        ? 'Pelanggan Umum'
        : (customer.namaBisnis != null && customer.namaBisnis!.isNotEmpty)
            ? '${customer.namaCustomer} (${customer.namaBisnis})'
            : customer.namaCustomer;

    final alamatTujuan = invoice.alamatTujuan(customer) ?? customer?.alamat ?? '-';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      // Logo Indopack lebar 180pt seperti SuratJalanPdfGenerator.kt; nama usaha bila logo tidak ada.
                      if (logo != null && logo.isNotEmpty)
                        pw.Image(pw.MemoryImage(logo), width: 180)
                      else
                        pw.Text(
                          profile?.namaPerusahaan ?? 'INDOPACK LESTARI',
                          style: pw.TextStyle(
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('#8B1A1A'),
                          ),
                        ),
                      pw.SizedBox(height: 4),
                      pw.Text('Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5',
                          style: const pw.TextStyle(fontSize: 8)),
                      pw.Text('Kelurahan Sukamantri, Pasarkemis, Kab. Tangerang 15560',
                          style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('SURAT JALAN',
                          style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 4),
                      pw.Text('Tanggal : ${Formatters.formatDateIndo(suratJalan.tanggal)}',
                          style: const pw.TextStyle(fontSize: 8)),
                      pw.Text('No : ${suratJalan.nomorSuratJalan}',
                          style: const pw.TextStyle(fontSize: 8)),
                      pw.Text('Ref. Invoice : ${invoice.nomorInvoice}',
                          style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 0.8),
              pw.SizedBox(height: 6),

              // Blok "Kepada" dan tabel sama dengan SuratJalanPdfGenerator.kt: header kuning, baris tanpa garis sel.
              pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('Kepada : ', style: const pw.TextStyle(fontSize: 9)),
                pw.Expanded(
                  child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                    pw.Text(customerName, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                    pw.Text(alamatTujuan, style: const pw.TextStyle(fontSize: 8)),
                  ]),
                ),
              ]),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 0.7, height: 1, borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 10),

              // Surat jalan tidak menampilkan harga.
              pw.Table(
                columnWidths: const {
                  0: pw.FixedColumnWidth(24),
                  1: pw.FixedColumnWidth(110),
                  2: pw.FlexColumnWidth(),
                  3: pw.FixedColumnWidth(52),
                  4: pw.FixedColumnWidth(36),
                },
                children: [
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: yellowHeader),
                    children: [
                      _selSj('No.', tebal: true),
                      _selSj('Kode', tebal: true),
                      _selSj('Keterangan', tebal: true),
                      _selSj('Qty', tebal: true, align: pw.TextAlign.right),
                      _selSj('Unit', tebal: true),
                    ],
                  ),
                  ...barisSj.asMap().entries.map((entry) {
                    final it = entry.value;
                    String desc = it.namaBarang;
                    if (it.printSablon != null && it.printSablon != 'Polos' && it.printSablon!.isNotEmpty) {
                      final warna = (it.warnaSablon2 != null && it.warnaSablon2!.isNotEmpty && it.warnaSablon2 != '-')
                          ? '${it.warnaSablon ?? '-'} + ${it.warnaSablon2}'
                          : it.warnaSablon ?? '';
                      desc = '$desc [Sablon: ${it.printSablon} $warna]'.trim();
                    }
                    if (it.warnaTutup != null && it.warnaTutup != '-' && it.warnaTutup!.isNotEmpty) {
                      final q = it.qtyTutup > 0 && it.qtyTutup != it.qty ? ' ${Formatters.formatNumber(it.qtyTutup)} pcs' : '';
                      desc = '$desc [Tutup: ${it.warnaTutup}$q]';
                    }
                    return pw.TableRow(children: [
                      _selSj('${entry.key + 1}.'),
                      _selSj(it.kodeBarang),
                      _selSj(desc),
                      _selSj(Formatters.formatNumber(it.qty), align: pw.TextAlign.right),
                      _selSj(it.unit),
                    ]);
                  }),
                ],
              ),
              pw.SizedBox(height: 6),
              pw.Divider(thickness: 0.7, height: 1, borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 8),
              pw.Text(
                'Kurir / Ekspedisi : ${suratJalan.namaKurir ?? "-"}${(suratJalan.platNomor ?? '').trim().isNotEmpty ? ' · Plat: ${suratJalan.platNomor!.trim()}' : ''}',
                style: const pw.TextStyle(fontSize: 8.5),
              ),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 0.7, height: 1, borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 10),

              // Template surat jalan Kotlin (SuratJalanPdfGenerator): catatan, tanda tangan 4 kolom,
              // jam datang/keluar, lalu kotak Perhatian di bawah.
              // Kotlin memakai kolom catatan juga sebagai penanda status (CLOSED/OPEN): jangan dicetak.
              if ((suratJalan.catatan ?? '').trim().isNotEmpty && !{'CLOSED', 'OPEN'}.contains(suratJalan.catatan!.trim().toUpperCase())) ...[
                pw.Text('Catatan : ${suratJalan.catatan!.trim()}', style: const pw.TextStyle(fontSize: 8.2)),
                pw.SizedBox(height: 10),
              ],
              pw.SizedBox(height: 6),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  _signatureBlock('Penerima', '( ........................... )'),
                  _signatureBlock('TTD Pengangkut', '( ........................... )'),
                  _signatureBlock('Kepala Gudang', '( ........................... )'),
                  _signatureBlock('Hormat Kami', '( Indopack Lestari )'),
                ],
              ),
              pw.SizedBox(height: 14),
              pw.Text('Jam Datang : ........................', style: const pw.TextStyle(fontSize: 8)),
              pw.SizedBox(height: 6),
              pw.Text('Jam Keluar : ${suratJalan.jamKeluar ?? '........................'}', style: const pw.TextStyle(fontSize: 8)),
              pw.SizedBox(height: 14),
              // Sama dengan drawPerhatianBox Kotlin: kotak abu netral, judul hitam di baris sendiri.
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#F9FAFB'),
                  border: pw.Border.all(color: PdfColor.fromHex('#9CA3AF'), width: 0.75),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                ),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text('PERHATIAN :', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.black)),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Barang yang sudah diterima tidak dapat ditukar / dikembalikan. '
                    'Klaim hanya dilayani dalam waktu 3 (Tiga) hari setelah barang diterima',
                    style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#1F2937')),
                  ),
                ]),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  // ---------------------------------------------------------------------------
  // 3. TAGIHAN LAIN (HP INVOICE) PDF GENERATOR
  // ---------------------------------------------------------------------------
  static Future<Uint8List> generateHpInvoicePdfBytes({
    required HpInvoiceData data,
    CompanyProfileEntity? profile,
    PaymentMethod? rekeningUtama,
    Uint8List? logo,
  }) async {
    logo ??= await logoBawaan();
    final pdf = pw.Document();
    final rek = (rekeningUtama != null && !rekeningUtama.tunai) ? rekeningUtama : null;
    final bankName = (rek != null && rek.nama.isNotEmpty)
        ? rek.nama
        : (profile != null && profile.namaBank.isNotEmpty ? profile.namaBank : 'BANK BCA');
    final accountHolder = (rek != null && rek.atasNama.isNotEmpty)
        ? rek.atasNama
        : (profile != null && profile.atasNama.isNotEmpty ? profile.atasNama : 'ANDRIANSYAH');
    final accountNumber = (rek != null && rek.nomorRekening.isNotEmpty)
        ? rek.nomorRekening
        : (profile != null && profile.nomorRekening.isNotEmpty ? profile.nomorRekening : '0450940534');

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      // Logo Indopack lebar 180pt seperti SuratJalanPdfGenerator.kt; nama usaha bila logo tidak ada.
                      if (logo != null && logo.isNotEmpty)
                        pw.Image(pw.MemoryImage(logo), width: 180)
                      else
                        pw.Text(
                          profile?.namaPerusahaan ?? 'INDOPACK LESTARI',
                          style: pw.TextStyle(
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('#8B1A1A'),
                          ),
                        ),
                      pw.SizedBox(height: 4),
                      pw.Text('Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5',
                          style: const pw.TextStyle(fontSize: 8)),
                      pw.Text('Kelurahan Sukamantri, Pasarkemis, Kab. Tangerang 15560',
                          style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                          data.tipe == 'HUTANG' ? 'FAKTUR PENGAKUAN HUTANG' : 'INVOICE TAGIHAN LAIN',
                          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 4),
                      pw.Text('Tanggal : ${Formatters.formatDateIndo(data.tanggal)}',
                          style: const pw.TextStyle(fontSize: 8)),
                      pw.Text('No : ${data.nomorInvoice}', style: const pw.TextStyle(fontSize: 8)),
                      if (data.jatuhTempo != null)
                        pw.Text('Jatuh Tempo : ${Formatters.formatDateIndo(data.jatuhTempo!)}',
                            style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 0.8),
              pw.SizedBox(height: 6),

              // Pihak
              pw.Row(
                children: [
                  pw.Text(data.tipe == 'HUTANG' ? 'Supplier / Kreditur : ' : 'Kepada : ',
                      style: const pw.TextStyle(fontSize: 9)),
                  pw.Text(data.pihak, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                ],
              ),
              if (data.pihakAlamat.isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 42, top: 2),
                  child: pw.Text(data.pihakAlamat, style: const pw.TextStyle(fontSize: 8)),
                ),
              pw.SizedBox(height: 10),

              // Items Table
              pw.Table(
                border: data.tipe == 'HUTANG'
                    ? null
                    : pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
                children: [
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: yellowHeader),
                    children: [
                      _th('No.', width: 25, align: pw.TextAlign.center),
                      _th('Deskripsi / Item Tagihan'),
                      _th('Qty', width: 45, align: pw.TextAlign.right),
                      _th('Satuan', width: 45, align: pw.TextAlign.center),
                      _th('Harga Satuan', width: 75, align: pw.TextAlign.right),
                      _th('Total', width: 85, align: pw.TextAlign.right),
                    ],
                  ),
                  ...data.items.asMap().entries.map((entry) {
                    final idx = entry.key + 1;
                    final it = entry.value;
                    return pw.TableRow(
                      children: [
                        _td('$idx.', align: pw.TextAlign.center),
                        _td(it.deskripsi),
                        _td(it.isLumpSum ? '-' : Formatters.formatNumber(it.qty.toInt()),
                            align: pw.TextAlign.right),
                        _td(it.isLumpSum ? 'Ls' : it.satuan, align: pw.TextAlign.center),
                        _td(it.isLumpSum ? '-' : Formatters.formatRupiah(it.hargaSatuan),
                            align: pw.TextAlign.right),
                        _td(Formatters.formatRupiah(it.subtotal), align: pw.TextAlign.right),
                      ],
                    );
                  }),
                ],
              ),
              pw.SizedBox(height: 10),

              // Summary
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Container(
                    width: 220,
                    padding: data.tipe == 'HUTANG' ? pw.EdgeInsets.zero : const pw.EdgeInsets.all(8),
                    decoration: data.tipe == 'HUTANG' ? null : pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Rekening Pembayaran :',
                            style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 3),
                        pw.Text('Bank: $bankName', style: const pw.TextStyle(fontSize: 8)),
                        pw.Text('A/N: $accountHolder', style: const pw.TextStyle(fontSize: 8)),
                        pw.Text('No. Rek: $accountNumber',
                            style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                      ],
                    ),
                  ),
                  pw.Container(
                    width: 220,
                    child: pw.Column(
                      children: [
                        _kv('SUB TOTAL', Formatters.formatRupiah(data.subtotal), bold: true),
                        if (data.diskon > 0) _kv('DISKON', '- ${Formatters.formatRupiah(data.diskon)}'),
                        _kv('TOTAL TAGIHAN', Formatters.formatRupiah(data.total), bold: true),
                        if (data.totalDibayar > 0) ...[
                          _kv('DIBAYAR', Formatters.formatRupiah(data.totalDibayar)),
                          _kv('SISA TAGIHAN', Formatters.formatRupiah(data.sisaTagihan), bold: true),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 10),

              // Terbilang
              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
              pw.Row(
                children: [
                  pw.Text('Terbilang : ', style: const pw.TextStyle(fontSize: 8.5)),
                  pw.Expanded(
                    child: pw.Text(
                      formatTerbilangRupiah(data.total),
                      style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                    ),
                  ),
                ],
              ),
              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
              pw.SizedBox(height: 12),
              if (data.catatan.trim().isNotEmpty) ...[
                pw.Text('Catatan : ${data.catatan.trim()}', style: const pw.TextStyle(fontSize: 8)),
                pw.SizedBox(height: 12),
              ],

              // Signatures
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  _signatureBlock('Yang Menerima', '(....................................)'),
                  _signatureBlock('Bagian Keuangan', '( ........................... )'),
                ],
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  // ---------------------------------------------------------------------------
  // SHARING & PRINTING HELPERS
  // ---------------------------------------------------------------------------
  static Future<void> shareInvoicePdf(
    InvoiceWithDetails details, {
    InvoiceTemplate? template,
    CompanyProfileEntity? profile,
  }) async {
    final bytes = await generateInvoicePdfBytes(
      details: details,
      template: template,
      profile: profile,
    );
    final safeNomor = details.invoice.nomorInvoice.replaceAll('/', '_').replaceAll('\\', '_');
    await Printing.sharePdf(bytes: bytes, filename: 'INV_$safeNomor.pdf');
  }

  static Future<void> printInvoicePdf(
    InvoiceWithDetails details, {
    InvoiceTemplate? template,
    CompanyProfileEntity? profile,
  }) async {
    final bytes = await generateInvoicePdfBytes(
      details: details,
      template: template,
      profile: profile,
    );
    await Printing.layoutPdf(onLayout: (_) => bytes);
  }

  /// Label dus A6 untuk ekspedisi: satu halaman per dus (kepada, dari, isi, dus ke-n, ukuran & berat).
  /// Stiker dus untuk loket ekspedisi: ukuran, berat timbang, berat volume (P x L x T / pembagi) dan berat ditagih,
  /// supaya petugas tinggal tempel tanpa mengukur & menimbang lagi. Halaman terakhir = rekap semua koli.
  static Future<Uint8List> labelDusPdf({
    required InvoiceEntity invoice,
    required CustomerEntity? customer,
    required List<KoliKirim> koli,
    CompanyProfileEntity? profile,
    String? nomorSj,
    AturanEkspedisi aturan = aturanBawaan,
    bool ongkirDibayarPenerima = false,
  }) async {
    final pdf = pw.Document();
    final alamat = invoice.alamatTujuan(customer) ?? customer?.alamat ?? '-';
    String kg(double v) => '${v.toStringAsFixed(v < 10 ? 2 : 1).replaceAll('.', ',')} kg';
    final total = koli.length;
    final pengirim = (profile?.namaPerusahaan ?? '').isNotEmpty ? profile!.namaPerusahaan : 'Indopack Lestari';
    const abu = pw.TextStyle(fontSize: 8, color: PdfColors.grey700);
    pw.Widget kotak(String label, String nilai, {bool besar = false}) => pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(5),
            decoration: pw.BoxDecoration(border: pw.Border.all(width: besar ? 1.6 : 0.8)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(label, style: abu),
              pw.Text(nilai, style: pw.TextStyle(fontSize: besar ? 15 : 11, fontWeight: pw.FontWeight.bold)),
            ]),
          ),
        );

    for (var i = 0; i < koli.length; i++) {
      final k = koli[i];
      final volKg = volumeKoli(k) / aturan.pembagi;
      final tagih = tagihKoli(k, aturan);
      final beratPerkiraan = !k.timbang;
      pdf.addPage(pw.Page(
        pageFormat: PdfPageFormat.a6,
        margin: const pw.EdgeInsets.all(16),
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text([invoice.nomorInvoice, ?nomorSj].join(' · '), style: const pw.TextStyle(fontSize: 8)),
            pw.Text('KOLI ${i + 1} / $total', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          ]),
          pw.Divider(height: 8),
          pw.Text('KEPADA', style: abu),
          pw.Text(customer?.namaCustomer ?? 'Pelanggan', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.Text(alamat, style: const pw.TextStyle(fontSize: 9), maxLines: 4),
          if ((customer?.phone ?? '').isNotEmpty) pw.Text('Telp ${customer!.phone}', style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 5),
          pw.Text('DARI', style: abu),
          pw.Text([pengirim, if ((profile?.telepon ?? '').isNotEmpty) profile!.telepon].join(' · '), style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
          pw.Divider(height: 8),
          pw.Text(k.isi, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold), maxLines: 3),
          pw.SizedBox(height: 4),
          if (ongkirDibayarPenerima)
            pw.Container(
              width: double.infinity,
              margin: const pw.EdgeInsets.only(bottom: 4),
              padding: const pw.EdgeInsets.all(4),
              color: PdfColors.black,
              child: pw.Text('ONGKIR DIBAYAR PENERIMA', textAlign: pw.TextAlign.center, style: pw.TextStyle(color: PdfColors.white, fontSize: 11, fontWeight: pw.FontWeight.bold)),
            ),
          pw.Text('DATA EKSPEDISI', style: abu),
          pw.SizedBox(height: 2),
          pw.Row(children: [kotak('Ukuran (P x L x T)', ukuranKoli(k))]),
          pw.Row(children: [
            kotak(beratPerkiraan ? 'Berat (perkiraan)' : 'Berat timbang', k.kg > 0 ? kg(k.kg) : '-'),
            kotak('Berat volume (/${aturan.pembagi})', volumeKoli(k) > 0 ? kg(volKg) : '-'),
          ]),
          pw.Row(children: [kotak('BERAT DITAGIH', tagih > 0 ? '$tagih kg' : '-', besar: true)]),
          if (beratPerkiraan) pw.Text('Berat dihitung, belum dari timbangan: mohon ditimbang di loket.', style: abu),
          pw.Spacer(),
          pw.Text('Jangan dibanting · jangan ditumpuk terbalik', style: abu),
        ]),
      ));
    }

    // Rekap untuk petugas loket: semua koli dalam satu halaman.
    if (koli.isNotEmpty) {
      var tBerat = 0.0, tVol = 0.0;
      final baris = <List<String>>[];
      for (var i = 0; i < koli.length; i++) {
        final k = koli[i];
        tBerat += k.kg;
        tVol += volumeKoli(k);
        baris.add(['${i + 1}', k.isi, ukuranKoli(k), kg(k.kg), kg(volumeKoli(k) / aturan.pembagi), '${tagihKoli(k, aturan)} kg']);
      }
      pdf.addPage(pw.Page(
        pageFormat: PdfPageFormat.a6.landscape,
        margin: const pw.EdgeInsets.all(14),
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('REKAP KOLI · ${invoice.nomorInvoice}${nomorSj == null ? '' : ' · $nomorSj'}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.Text('${customer?.namaCustomer ?? 'Pelanggan'} · $total koli${ongkirDibayarPenerima ? ' · ONGKIR DIBAYAR PENERIMA' : ''}', style: const pw.TextStyle(fontSize: 8)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['No', 'Isi', 'Ukuran', 'Timbang', 'Volume', 'Ditagih'],
            data: [
              ...baris,
              ['', 'TOTAL', '${(tVol / 1e6).toStringAsFixed(3).replaceAll('.', ',')} m3', kg(tBerat), kg(tVol / aturan.pembagi), '${tagihTotal(koli, aturan)} kg'],
            ],
            headerStyle: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 7),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          ),
        ]),
      ));
    }
    return pdf.save();
  }

  static Future<void> shareSuratJalanPdf({
    required SuratJalanEntity suratJalan,
    required InvoiceEntity invoice,
    required CustomerEntity? customer,
    required List<InvoiceItemEntity> items,
    CompanyProfileEntity? profile,
  }) async {
    final bytes = await generateSuratJalanPdfBytes(
      suratJalan: suratJalan,
      invoice: invoice,
      customer: customer,
      items: items,
      profile: profile,
    );
    final safeNomor = suratJalan.nomorSuratJalan.replaceAll('/', '_').replaceAll('\\', '_');
    await Printing.sharePdf(bytes: bytes, filename: 'SJ_$safeNomor.pdf');
  }

  static Future<void> printSuratJalanPdf({
    required SuratJalanEntity suratJalan,
    required InvoiceEntity invoice,
    required CustomerEntity? customer,
    required List<InvoiceItemEntity> items,
    CompanyProfileEntity? profile,
  }) async {
    final bytes = await generateSuratJalanPdfBytes(
      suratJalan: suratJalan,
      invoice: invoice,
      customer: customer,
      items: items,
      profile: profile,
    );
    await Printing.layoutPdf(onLayout: (_) => bytes);
  }

  static Future<void> shareHpInvoicePdf({
    required HpInvoiceData data,
    CompanyProfileEntity? profile,
    PaymentMethod? rekeningUtama,
  }) async {
    final bytes = await generateHpInvoicePdfBytes(
      data: data,
      profile: profile,
      rekeningUtama: rekeningUtama,
    );
    final safeNomor = data.nomorInvoice.replaceAll('/', '_').replaceAll('\\', '_');
    await Printing.sharePdf(bytes: bytes, filename: 'INV_$safeNomor.pdf');
  }

  static Future<void> printHpInvoicePdf({
    required HpInvoiceData data,
    CompanyProfileEntity? profile,
    PaymentMethod? rekeningUtama,
  }) async {
    final bytes = await generateHpInvoicePdfBytes(
      data: data,
      profile: profile,
      rekeningUtama: rekeningUtama,
    );
    await Printing.layoutPdf(onLayout: (_) => bytes);
  }

  // ---------------------------------------------------------------------------
  // 4. PURCHASE ORDER (PO) PDF GENERATOR
  // ---------------------------------------------------------------------------
  static Future<Uint8List> generatePurchaseOrderPdfBytes({
    required PurchaseOrderEntity po,
    required List<PurchaseOrderItemEntity> items,
    SupplierEntity? supplier,
    CompanyProfileEntity? profile,
    Uint8List? logo,
  }) async {
    logo ??= await logoBawaan();
    final pdf = pw.Document();

    final supplierNama = supplier?.nama ?? po.supplierId;
    final supplierKontak = supplier?.kontak ?? '-';
    final supplierAlamat = (supplier?.alamat.isNotEmpty ?? false) ? supplier!.alamat : '-';
    final supplierPic = supplier?.pic ?? '-';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      if (logo != null && logo.isNotEmpty)
                        pw.Image(pw.MemoryImage(logo), width: 180)
                      else
                        pw.Text(
                          profile?.namaPerusahaan ?? 'PT INDOPACK LESTARI',
                          style: pw.TextStyle(
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('#8B1A1A'),
                          ),
                        ),
                      pw.SizedBox(height: 4),
                      pw.Text('Jln Edelweis Blok KA No. 27 Bumi Indah Tahap 5',
                          style: const pw.TextStyle(fontSize: 8)),
                      pw.Text('Kelurahan Sukamantri, Pasarkemis, Kab. Tangerang 15560',
                          style: const pw.TextStyle(fontSize: 8)),
                      pw.Text('Telp/WA: ${(profile?.telepon ?? '').trim().isNotEmpty ? profile!.telepon.trim() : '0812-8888-2831'}',
                          style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('SURAT PESANAN PEMBELIAN',
                          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                      pw.Text('PURCHASE ORDER',
                          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                      pw.SizedBox(height: 4),
                      pw.Text('No. PO : ${po.nomorPO}', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                      pw.Text('Tanggal Pesan : ${Formatters.formatDateIndo(po.tanggalPesan)}',
                          style: const pw.TextStyle(fontSize: 8)),
                      if (po.estimasiTerima != null && po.estimasiTerima!.isNotEmpty)
                        pw.Text('Estimasi Kirim : ${Formatters.formatDateIndo(po.estimasiTerima!)}',
                            style: const pw.TextStyle(fontSize: 8)),
                      pw.Text('Status : ${po.status.toUpperCase()}',
                          style: const pw.TextStyle(fontSize: 8)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 0.8),
              pw.SizedBox(height: 6),

              // Info Supplier
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    flex: 6,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('KEPADA SUPPLIER / PABRIK:',
                            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                        pw.SizedBox(height: 2),
                        pw.Text(supplierNama, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                        pw.Text(supplierAlamat, style: const pw.TextStyle(fontSize: 8)),
                      ],
                    ),
                  ),
                  pw.Expanded(
                    flex: 4,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('KONTAK / PIC:',
                            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                        pw.SizedBox(height: 2),
                        pw.Text('PIC: $supplierPic', style: const pw.TextStyle(fontSize: 8)),
                        pw.Text('Telp/WA: $supplierKontak', style: const pw.TextStyle(fontSize: 8)),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 10),

              // Daftar barang: baris biasa, tanpa tabel (permintaan owner).
              pw.Container(
                width: double.infinity,
                color: yellowHeader,
                padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: pw.Text('BARANG YANG DIPESAN:', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
              ),
              pw.SizedBox(height: 6),
              ...items.asMap().entries.map((entry) {
                final it = entry.value;
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 7),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(width: 18, child: pw.Text('${entry.key + 1}.', style: const pw.TextStyle(fontSize: 9))),
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text('${it.namaBarang} (${it.kodeBarang})', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                            pw.Text('${Formatters.formatNumber(it.qty)} pcs x ${Formatters.formatRupiah(it.hargaSatuan)}', style: const pw.TextStyle(fontSize: 8)),
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 8),
                      pw.Text(Formatters.formatRupiah(it.subtotal), style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                );
              }),
              pw.Divider(thickness: 0.5),
              pw.SizedBox(height: 8),

              // Summary & Catatan
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    flex: 6,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        if (po.catatan != null && po.catatan!.trim().isNotEmpty) ...[
                          pw.Text('Catatan Pesanan:', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                          pw.Text(po.catatan!.trim(), style: const pw.TextStyle(fontSize: 8)),
                          pw.SizedBox(height: 4),
                        ],
                        pw.Text('Instruksi Pengiriman & Penerimaan:',
                            style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
                        pw.Text(
                          '1. Sertakan Surat Jalan resmi pabrik dengan mencantumkan Nomor PO ini.\n'
                          '2. Fisik barang akan dihitung dan diinspeksi saat serah terima di gudang Indopack.\n'
                          '3. Faktur / Invoice penagihan harap dilampirkan bersama surat jalan yang telah ditandatangani.',
                          style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 16),
                  pw.Expanded(
                    flex: 4,
                    child: pw.Builder(builder: (_) {
                      final sub = items.fold(0.0, (a, b) => a + b.subtotal);
                      final totalPo = (po.ongkir > 0 && (po.totalHarga - sub).abs() < 0.5)
                          ? sub + po.ongkir
                          : (po.totalHarga > 0 ? po.totalHarga : sub + po.ongkir);
                      return pw.Column(
                        children: [
                          _kv('Subtotal :', Formatters.formatRupiah(sub)),
                          if (po.ongkir > 0)
                            _kv('Ongkir Pabrik :', Formatters.formatRupiah(po.ongkir)),
                          pw.Divider(thickness: 0.5),
                          _kv('Total PO :', Formatters.formatRupiah(totalPo), bold: true),
                        ],
                      );
                    }),
                  ),
                ],
              ),
              pw.SizedBox(height: 38),

              // Tanda Tangan
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  _signatureBlock('Dipesan Oleh (Purchasing)', '( ${profile?.atasNama ?? "Indopack Lestari"} )'),
                  _signatureBlock('Disetujui Oleh (Supplier)', '( $supplierNama )'),
                ],
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static Future<void> sharePurchaseOrderPdf({
    required PurchaseOrderEntity po,
    required List<PurchaseOrderItemEntity> items,
    SupplierEntity? supplier,
    CompanyProfileEntity? profile,
  }) async {
    final bytes = await generatePurchaseOrderPdfBytes(
      po: po,
      items: items,
      supplier: supplier,
      profile: profile,
    );
    final safeNomor = po.nomorPO.replaceAll('/', '_').replaceAll('\\', '_');
    await Printing.sharePdf(bytes: bytes, filename: 'PO_$safeNomor.pdf');
  }

  static Future<void> printPurchaseOrderPdf({
    required PurchaseOrderEntity po,
    required List<PurchaseOrderItemEntity> items,
    SupplierEntity? supplier,
    CompanyProfileEntity? profile,
  }) async {
    final bytes = await generatePurchaseOrderPdfBytes(
      po: po,
      items: items,
      supplier: supplier,
      profile: profile,
    );
    await Printing.layoutPdf(onLayout: (_) => bytes);
  }

  // ---------------------------------------------------------------------------
  // PENAWARAN HARGA (QUOTATION) & SURAT PENUNJUKAN MARKETING
  // ---------------------------------------------------------------------------
  static Future<Uint8List> generateQuotationPdfBytes({
    required QuotationData data,
    QuotationTemplate? template,
    Uint8List? logo,
  }) =>
      PdfSuratGenerator.generateQuotationPdfBytes(data: data, template: template, logo: logo);

  static Future<void> printQuotationPdf({
    required QuotationData data,
    QuotationTemplate? template,
    Uint8List? logo,
  }) async {
    final bytes = await generateQuotationPdfBytes(data: data, template: template, logo: logo);
    await Printing.layoutPdf(onLayout: (_) => bytes);
  }

  static Future<void> shareQuotationPdf({
    required QuotationData data,
    QuotationTemplate? template,
    Uint8List? logo,
  }) async {
    final bytes = await generateQuotationPdfBytes(data: data, template: template, logo: logo);
    await Printing.sharePdf(bytes: bytes, filename: 'Quotation_${data.nomorQuotation.replaceAll('/', '_')}.pdf');
  }

  static Future<Uint8List> generateSuratMarketingPdfBytes({
    required List<MarketingAgentData> daftarMarketing,
    SuratMarketingTemplate? template,
    Uint8List? logo,
  }) =>
      PdfSuratGenerator.generateSuratMarketingPdfBytes(daftarMarketing: daftarMarketing, template: template, logo: logo);

  static Future<void> printSuratMarketingPdf({
    required List<MarketingAgentData> daftarMarketing,
    SuratMarketingTemplate? template,
    Uint8List? logo,
  }) async {
    final bytes = await generateSuratMarketingPdfBytes(daftarMarketing: daftarMarketing, template: template, logo: logo);
    await Printing.layoutPdf(onLayout: (_) => bytes);
  }

  static Future<void> shareSuratMarketingPdf({
    required List<MarketingAgentData> daftarMarketing,
    SuratMarketingTemplate? template,
    Uint8List? logo,
  }) async {
    final bytes = await generateSuratMarketingPdfBytes(daftarMarketing: daftarMarketing, template: template, logo: logo);
    await Printing.sharePdf(bytes: bytes, filename: 'Surat_Penunjukan_Marketing.pdf');
  }

  static Future<Uint8List> generateCompanyIntroPdfBytes({
    required QuotationData data,
    QuotationTemplate? template,
    Uint8List? logo,
  }) =>
      PdfSuratGenerator.generateCompanyIntroPdfBytes(data: data, template: template, logo: logo);

  static Future<void> printCompanyIntroPdf({
    required QuotationData data,
    QuotationTemplate? template,
    Uint8List? logo,
  }) async {
    final bytes = await generateCompanyIntroPdfBytes(data: data, template: template, logo: logo);
    await Printing.layoutPdf(onLayout: (_) => bytes);
  }

  static Future<void> shareCompanyIntroPdf({
    required QuotationData data,
    QuotationTemplate? template,
    Uint8List? logo,
  }) async {
    final bytes = await generateCompanyIntroPdfBytes(data: data, template: template, logo: logo);
    final cleanNo = data.nomorQuotation.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    await Printing.sharePdf(bytes: bytes, filename: 'Surat_Perkenalan_$cleanNo.pdf');
  }

  // ---------------------------------------------------------------------------
  // HELPER WIDGETS
  // ---------------------------------------------------------------------------
  static pw.Widget _th(String text, {double? width, pw.TextAlign align = pw.TextAlign.left}) {
    final w = pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
      ),
    );
    return width != null ? pw.Container(width: width, child: w) : w;
  }

  static pw.Widget _td(String text, {pw.TextAlign align = pw.TextAlign.left}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: pw.Text(
        text,
        textAlign: align,
        style: const pw.TextStyle(fontSize: 7.5),
      ),
    );
  }

  static pw.Widget _kv(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _signatureBlock(String title, String placeholder) {
    return pw.Column(
      children: [
        pw.Text(title, style: const pw.TextStyle(fontSize: 8)),
        pw.SizedBox(height: 38),
        pw.Text(placeholder, style: const pw.TextStyle(fontSize: 8)),
      ],
    );
  }
}
