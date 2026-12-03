// Bukan tes perilaku: merender layar ke PNG (build/tampilan) supaya tampilan bisa dicek tanpa HP & login.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gudangku/main.dart';
import 'package:gudangku/ui/app.dart';
import 'package:gudangku/ui/kit.dart';
import 'package:gudangku/ui/routes.dart';
import 'package:gudangku/core/aturan_mutasi.dart';
import 'package:gudangku/ui/screens/aturan_mutasi.dart';
import 'package:gudangku/core/laporan_indopack.dart';
import 'package:gudangku/core/pdf_service.dart';
import 'package:gudangku/core/opname.dart';
import 'package:gudangku/ui/screens/opname_acc.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:gudangku/core/catat_galat.dart';
import 'package:gudangku/ui/screens/galat_sinkron.dart';
import 'package:gudangku/ui/screens/tindak_lanjut.dart';
import 'package:gudangku/ui/screens/asisten_ai.dart';
import 'package:gudangku/ui/screens/etalase.dart';
import 'package:gudangku/ui/screens/buat_invoice.dart';
import 'package:gudangku/ui/screens/kemasan_sheet.dart';
import 'package:gudangku/ui/screens/ongkir_sheet.dart';
import 'package:gudangku/ui/screens/template_chat.dart';
import 'package:gudangku/ui/screens/dashboard.dart';
import 'package:gudangku/ui/screens/hpp.dart';
import 'package:gudangku/ui/screens/invoices.dart';
import 'package:gudangku/ui/screens/order_detail.dart';
import 'package:gudangku/ui/screens/gantt_produksi.dart';
import 'package:gudangku/ui/screens/papan_produksi.dart';
import 'package:gudangku/ui/screens/pemeliharaan_mesin.dart';
import 'package:gudangku/ui/screens/log_afkir_scrap.dart';
import 'package:gudangku/ui/screens/rak_screen_cetakan.dart';
import 'package:gudangku/ui/screens/lacak_batch_qr.dart';
import 'package:gudangku/ui/screens/produksi.dart';
import 'package:gudangku/ui/screens/restock.dart';
import 'package:gudangku/ui/screens/sistem.dart';
import 'package:gudangku/ui/screens/stok.dart';
import 'package:gudangku/ui/screens/surat_jalan.dart';
import 'package:gudangku/ui/screens/kontak.dart';
import 'package:gudangku/ui/screens/laporan.dart';
import 'package:gudangku/ui/screens/uang.dart';
import 'package:gudangku/ui/screens/lainnya.dart';
import 'package:gudangku/core/payment_methods.dart';
import 'package:gudangku/ui/shell.dart';
import 'package:gudangku/ui/screens/order_sheets.dart';
import 'package:gudangku/ui/screens/login.dart';
import 'package:gudangku/ui/screens/ekspor.dart';
import 'package:gudangku/ui/screens/backup.dart';
import 'package:gudangku/ui/screens/notif_tema.dart';
import 'package:gudangku/ui/screens/onboarding.dart';
import 'package:gudangku/ui/screens/error_screen.dart';
import 'package:gudangku/ui/screens/grafik.dart';
import 'package:gudangku/ui/screens/gaji.dart';
import 'package:gudangku/core/impor_indopack.dart';
import 'package:gudangku/ui/screens/impor_indopack.dart';
import 'package:gudangku/core/analitik.dart';
import 'package:hive_ce/hive.dart';

import 'contoh_data.dart';

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(File(f).readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await loader.load();
}

Future<void> _icons() async {
  // Font ikon Material dari SDK Flutter, supaya ikon tampil di PNG (bukan kotak).
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? r'C:\Users\JULIAN~1\.tools\flutter';
  final f = File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (f.existsSync()) await _font('MaterialIcons', [f.path]);
}

/// Render layar ke `build/tampilan/<nama>.png` dan simpan semua teksnya ke `<nama>.txt` (untuk dibandingkan dengan artboard).
/// [buka] dipanggil setelah frame pertama untuk membuka sheet/dialog di atas layar.
// Audit tampilan HP kecil / huruf besar: flutter test --dart-define=LEBAR=360 --dart-define=SKALA=1.3
final _lebar = double.tryParse(const String.fromEnvironment('LEBAR')) ?? 390;
final _skala = double.tryParse(const String.fromEnvironment('SKALA')) ?? 1.0;

Future<void> render(WidgetTester t, String nama, Widget w, {double h = 844, Future<void> Function(BuildContext)? buka, Future<void> Function(WidgetTester)? lakukan}) async {
  GK.gelap = const bool.fromEnvironment('GELAP'); // audit mode gelap: --dart-define=GELAP=true
  t.view.physicalSize = Size(_lebar * 2, h * 2);
  t.view.devicePixelRatio = 2;
  final key = GlobalKey();
  await t.pumpWidget(RepaintBoundary(
    key: key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: gkTheme(),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(_skala)), child: child!),
      home: buka == null ? w : _Pembuka(w, buka),
    ),
  ));
  await t.pump(const Duration(milliseconds: 600));
  await t.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
  });
  await t.pump(const Duration(milliseconds: 600));
  await t.pump(const Duration(milliseconds: 600));
  if (lakukan != null) await lakukan(t);
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final img = await t.runAsync(() => boundary.toImage(pixelRatio: 2));
  final png = await t.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  Directory('build/tampilan').createSync(recursive: true);
  File('build/tampilan/$nama.png').writeAsBytesSync(png!.buffer.asUint8List());
  _pastikanTeksTidakTerjepit(t, nama);
  final teks = <String>{
    for (final e in t.allElements)
      if (e.widget is RichText) (e.widget as RichText).text.toPlainText().trim(),
  }..removeWhere((x) => x.isEmpty);
  File('build/tampilan/$nama.txt').writeAsStringSync(teks.join('\n'));
}

/// Penjaga tampilan: teks panjang yang terjepit jadi satu huruf per baris langsung menggagalkan test.
void _pastikanTeksTidakTerjepit(WidgetTester t, String nama) {
  final terjepit = <String>[];
  for (final e in t.allElements) {
    final r = e.renderObject;
    if (e.widget is! RichText || r is! RenderParagraph || !r.hasSize) continue;
    final isi = r.text.toPlainText().trim();
    final tinggiBaris = (r.text.style?.fontSize ?? 14) * 1.2;
    if (isi.length >= 6 && r.size.width < 64 && r.size.height >= tinggiBaris * 3) terjepit.add(isi);
    if (isi.length >= 4 && r.size.width < 20) terjepit.add(isi); // tombol yang terlalu sempit sampai labelnya hilang
  }
  expect(terjepit, isEmpty, reason: '$nama: teks terjepit');
}

class _Pembuka extends StatefulWidget {
  const _Pembuka(this.w, this.buka);
  final Widget w;
  final Future<void> Function(BuildContext) buka;

  @override
  State<_Pembuka> createState() => _PembukaState();
}

class _PembukaState extends State<_Pembuka> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.buka(context));
  }

  @override
  Widget build(BuildContext context) => widget.w;
}

void main() {
  setUpAll(() async {
    FirestoreSyncManager.disableCloudForTesting = true;
    await _font('PlusJakartaSans', [
      'assets/fonts/jakarta_regular.ttf',
      'assets/fonts/jakarta_medium.ttf',
      'assets/fonts/jakarta_semibold.ttf',
      'assets/fonts/jakarta_bold.ttf',
      'assets/fonts/jakarta_extrabold.ttf',
    ]);
    await _font('JetBrainsMono', ['assets/fonts/jetbrains_mono_semibold.ttf']);
    await _icons();
    final dir = await Directory.systemTemp.createTemp('gk_tampilan');
    Hive.init(dir.path);
    daftarRute();
    await gk.initUntukTes(dir.path);
    await isiContohData(gk.repo);
    await gk.rekening.save(const [
      PaymentMethod(id: 'PM-BCA', nama: 'BCA Utama', jenis: 'BANK', nomorRekening: '0450940534', atasNama: 'Indopack Lestari', utama: true),
      PaymentMethod(id: 'PM-KAS', nama: 'Kas Tunai', jenis: 'TUNAI'),
    ]);
    await gk.repo.keluarkanStokTerkirim();
    await gk.repo.postingJurnal();
  });

  testWidgets('login', (t) async => render(t, 'login', const LoginScreen()));
  testWidgets('dashboard admin', (t) async => render(t, 'dashboard_admin', const DashboardScreen(), h: 2700));
  testWidgets('invoices', (t) async => render(t, 'invoices', const InvoicesScreen(), h: 1400));
  testWidgets('order detail', (t) async => render(t, 'order_detail', const OrderDetailScreen('I-10'), h: 2400));
  testWidgets('buat invoice bertutup', (t) async {
    await render(t, 'buat_invoice_tutup', const BuatInvoiceScreen(dariInvoice: 'I-11'), h: 2600, lakukan: (t) async {
      await t.tap(find.text('Tutup').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Cap Flip 95mm White'));
      await t.pumpAndSettle();
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 600));
    });
    expect(find.text('Cap Flip 95mm White'), findsOneWidget);
  });
  testWidgets('buat invoice', (t) async => render(t, 'buat_invoice', const BuatInvoiceScreen(dariInvoice: 'I-11'), h: 2600));
  testWidgets('produksi', (t) async => render(t, 'produksi', const ProduksiScreen(), h: 1500));
  testWidgets('tugas saya', (t) async => render(t, 'tugas_saya', const TugasSayaScreen(), h: 1100));
  testWidgets('tugas saya aktif', (t) async {
    final cand = gk.db.store.productionTasks.values.where((x) => x.status != 'Selesai').first;
    final old = cand;
    gk.db.store.productionTasks[cand.id] = cand.copyWith(status: 'Proses', mulaiTimestamp: DateTime.now().subtract(const Duration(minutes: 45)).millisecondsSinceEpoch, qtyJadi: (cand.qtyTarget * 0.4).round());
    try {
      await render(t, 'tugas_saya_aktif', const TugasSayaScreen(), h: 1250);
    } finally {
      gk.db.store.productionTasks[old.id] = old;
      await t.pump(const Duration(milliseconds: 350));
    }
  });
  testWidgets('tugas detail', (t) async => render(t, 'tugas_detail', TugasDetailScreen(gk.db.store.productionTasks.keys.first), h: 1600));
  testWidgets('stok', (t) async => render(t, 'stok', const StokScreen(), h: 1500));
  testWidgets('produk detail', (t) async => render(t, 'produk_detail', const ProdukDetailScreen('PP-PPI12-F-BNG'), h: 1500));
  testWidgets('retur ke supplier', (t) async => render(t, 'retur_supplier', const ProdukDetailScreen('PP-PPI12-F-BNG'), h: 1500, lakukan: (t) async {
        await t.ensureVisible(find.text('Retur ke supplier'));
        await t.tap(find.text('Retur ke supplier'));
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 400));
        }
        expect(find.text('Catat retur'), findsOneWidget);
      }));
  testWidgets('produk form', (t) async => render(t, 'produk_form', const ProdukFormScreen(), h: 1600));
  testWidgets('po baru', (t) async => render(t, 'po_baru', const POBaruScreen(), h: 1600));
  testWidgets('barang masuk', (t) async => render(t, 'barang_masuk', const BarangMasukScreen(kode: 'PP-PPI12-F-BNG'), h: 1500));
  testWidgets('lainnya', (t) async => render(t, 'lainnya', const LainnyaScreen(), h: 1060));
  testWidgets('cashflow', (t) async => render(t, 'cashflow', const CashflowScreen(), h: 1600));
  testWidgets('hutang piutang', (t) async => render(t, 'hutang_piutang', const HutangPiutangScreen(), h: 1300));
  testWidgets('piutang', (t) async => render(t, 'piutang', const HutangPiutangScreen(piutang: true), h: 1300));
  testWidgets('modal', (t) async => render(t, 'modal', const ModalDividenScreen()));
  testWidgets('rekonsiliasi', (t) async {
    await t.runAsync(() => gk.repo.imporMutasiBank(const [
          BarisMutasiBank(tanggal: '2026-10-21', nominal: 15000, masuk: false, keterangan: 'BIAYA ADM', saldo: 12500000),
          BarisMutasiBank(tanggal: '2026-10-21', nominal: 412000, masuk: false, keterangan: 'TRSF E-BANKING DB PLN 55120031 GUDANG', saldo: 12515000),
          BarisMutasiBank(tanggal: '2026-10-20', nominal: 3250000, masuk: true, keterangan: 'TRSF E-BANKING CR 2010 KUMINTANG', saldo: 12927000),
        ], rekening: 'BCA Utama'));
    await render(t, 'rekonsiliasi', const RekonsiliasiScreen(), h: 1300);
  });
  testWidgets('kategori beban', (t) async => render(t, 'kategori_beban', const KategoriBebanScreen(), h: 1500));
  testWidgets('beban rutin', (t) async {
    await t.runAsync(() => gk.repo.simpanBebanRutin(const [
          BebanRutin('Gaji operator', 'Gaji', 4500000, 1),
          BebanRutin('Sewa gudang', 'Sewa', 3000000, 28),
        ]));
    await render(t, 'beban_rutin', const BebanRutinScreen(), h: 900);
  });
  testWidgets('nilai stok per tanggal', (t) async => render(t, 'nilai_stok', const NilaiStokScreen(), h: 1300));
  testWidgets('ppn bulanan', (t) async => render(t, 'ppn', const PpnScreen(), h: 900));
  testWidgets('kelengkapan barang', (t) async => render(t, 'kelengkapan_barang', const KelengkapanBarangScreen(), h: 1400));
  testWidgets('tindak lanjut', (t) async => render(t, 'tindak_lanjut', const TindakLanjutScreen(), h: 1000));
  testWidgets('acc opname', (t) async {
    final kode = gk.db.store.products.keys.first;
    final stok = gk.db.store.products[kode]!.stockQty;
    final p = PermintaanOpname(id: 'OPN-UJI', kodeBarang: kode, hitungan: stok - 300, sistemSaatHitung: stok, alasan: 'Rusak', nilai: 120000, oleh: 'admin@indopack', tanggal: '2026-11-04');
    await render(t, 'acc_opname', Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: Align(alignment: Alignment.topCenter, child: KartuAccOpname(p)))), h: 500);
  });
  testWidgets('galat sinkron', (t) async {
    catatGalat('syncInvoice', FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied', message: 'Missing or insufficient permissions.'));
    catatGalat('dengar opname_permintaan', FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
    antreanKirimUlang.value = const [BarisGagal(table: 'invoices', key: 'INV1')];
    await render(t, 'galat_lencana', const DashboardScreen(), h: 500);
    await render(t, 'galat_sinkron', const SizedBox(), h: 600, buka: bukaGalatSinkron);
    antreanKirimUlang.value = const [];
    bersihkanGalat();
  });
  testWidgets('pencatat tampil', (t) async {
    const staf = 'rafkazrul@gmail.com';
    final store = gk.db.store;
    final kas = store.cashflowTransactions.values.first;
    final bayar = store.payments.values.firstWhere((p) => p.invoiceId == 'I-10');
    await t.runAsync(() async {
      store.cashflowTransactions[kas.id] = kas.copyWith(oleh: staf);
      store.payments[bayar.id] = bayar.copyWith(oleh: staf);
    });
    await render(t, 'oleh_kas', const CashflowScreen(), h: 1700);
    await render(t, 'oleh_bayar', const OrderDetailScreen('I-10'), h: 1500);
    await t.runAsync(() async {
      store.cashflowTransactions[kas.id] = kas;
      store.payments[bayar.id] = bayar;
    });
  });
  testWidgets('kartu surat jalan dan PDF', (t) async {
    final store = gk.db.store;
    final inv = store.invoices.values.first;
    final sj = SuratJalanEntity(id: 'SJ-UJI', nomorSuratJalan: 'SJ/IPL/2611/001', invoiceId: inv.id, tanggal: '2026-11-05', namaKurir: 'J&T Cargo', noResi: 'JT123456789', ongkir: 50000, oleh: 'rafkazrul@gmail.com');
    await t.runAsync(() async => store.suratJalans[sj.id] = sj);
    await render(t, 'surat_jalan_kartu', const SuratJalanListScreen(), h: 1400);
    final bytes = await t.runAsync(() => PdfService.generateSuratJalanPdfBytes(
          suratJalan: sj,
          invoice: inv,
          customer: store.customers[inv.customerId],
          items: store.invoiceItems.values.where((i) => i.invoiceId == inv.id).toList(),
        ));
    File('build/tampilan/surat_jalan.pdf').writeAsBytesSync(bytes!);
    await t.runAsync(() async => store.suratJalans.remove(sj.id));
  });
  testWidgets('contoh excel format Indopack', (t) async {
    Directory('build/tampilan').createSync(recursive: true);
    final logo = File('assets/logo_ipl.png').readAsBytesSync();
    File('build/tampilan/data_stok_indopack.xlsx').writeAsBytesSync(buatStokIndopack(gk.repo, '2026-10-05', '2026-11-04', logo: logo));
    File('build/tampilan/data_pembukuan_indopack.xlsx').writeAsBytesSync(buatPembukuanIndopack(gk.repo, '2026-10-05', '2026-11-04', logo: logo));
  });
  testWidgets('tutup opname', (t) async {
    final kode = gk.db.store.products.keys.first;
    final stok = gk.db.store.products[kode]!.stockQty;
    await render(t, 'tutup_opname', const SizedBox(), h: 700, buka: (c) => tutupOpnameSheet(c, gk.repo.barisOpname({kode: stok - 300}, {kode: stok})));
  });
  testWidgets('aturan mutasi', (t) async {
    await t.runAsync(() async {
      await gk.repo.simpanAturanMutasi(const [
        AturanMutasi(kata: 'PLN', masuk: false, kategori: 'Listrik', keterangan: 'Bayar listrik'),
        AturanMutasi(kata: 'SPBU', masuk: false, kategori: 'Bensin & ongkir'),
      ]);
      await gk.repo.imporMutasiBank(const [
        BarisMutasiBank(tanggal: '2026-11-03', nominal: 512345, masuk: false, keterangan: 'TRSF E-BANKING DB PLN 88123'),
        BarisMutasiBank(tanggal: '2026-11-03', nominal: 150125, masuk: false, keterangan: 'DEBIT SPBU PERTAMINA 3412'),
        BarisMutasiBank(tanggal: '2026-11-03', nominal: 77777, masuk: false, keterangan: 'TRSF KE BUDI SANTOSO'),
      ], rekening: 'BCA Utama');
    });
    await render(t, 'aturan_mutasi', const RekonsiliasiScreen(), h: 1400);
    await render(t, 'aturan_mutasi_sheet', const RekonsiliasiScreen(), h: 900, buka: aturanMutasiSheet);
  });
  testWidgets('tindak lanjut terisi', (t) async {
    final kini = DateTime.now();
    await t.runAsync(() async {
      for (final (id, telat) in [('TL-1', 20), ('TL-2', 8), ('TL-3', -1)]) {
        gk.db.store.invoices[id] = InvoiceEntity(
          id: id, nomorInvoice: 'INV/IPL/11/26/$id', customerId: gk.db.store.customers.keys.first, tanggal: '2026-10-01',
          subtotal: 2500000, totalAkhir: 2500000, remainingAmount: 2500000, statusApproval: 'Disetujui', statusPesanan: 'Dikirim',
          tanggalKirim: '2026-10-05', dueDate: kini.subtract(Duration(days: telat)).millisecondsSinceEpoch);
      }
    });
    await render(t, 'tindak_lanjut_isi', const TindakLanjutScreen(), h: 1000);
    await t.runAsync(() async {
      for (final id in ['TL-1', 'TL-2', 'TL-3']) {
        gk.db.store.invoices.remove(id);
      }
    });
  });
  testWidgets('papan produksi', (t) async => render(t, 'papan_produksi', const PapanProduksiScreen(), h: 1400));
  testWidgets('gantt produksi', (t) async => render(t, 'gantt_produksi', const GanttProduksiScreen(), h: 900));
  testWidgets('pemeliharaan mesin', (t) async => render(t, 'pemeliharaan_mesin', const PemeliharaanMesinScreen(), h: 1100));
  testWidgets('log afkir scrap', (t) async => render(t, 'log_afkir', const LogAfkirScrapScreen(), h: 1100));
  testWidgets('rak screen cetakan', (t) async => render(t, 'rak_screen', const RakScreenCetakanScreen(), h: 1100));
  testWidgets('lacak batch qr', (t) async => render(t, 'lacak_batch', const LacakBatchQrScreen(), h: 1150));
  testWidgets('penyesuaian harga', (t) async {
    final sp = gk.db.specialPrices.values.firstOrNull;
    if (sp != null) await t.runAsync(() => gk.repo.saveCustomerSpecialPrice(sp.customerId, sp.kodeBarang, 1));
    await render(t, 'penyesuaian_harga', const PenyesuaianHargaScreen(), h: 900);
  });
  testWidgets('gaji', (t) async {
    await t.runAsync(() async {
      await gk.repo.simpanKaryawan(const KaryawanEntity(id: 'K1', nama: 'Dodi', skema: 'BORONGAN', tarifPcs: 40, tunjangan: 100000));
      await gk.repo.simpanKaryawan(const KaryawanEntity(id: 'K2', nama: 'Sari', peran: 'Admin', gajiPokok: 3500000, tunjangan: 250000));
      await gk.repo.beriKasbon(const KaryawanEntity(id: 'K2', nama: 'Sari'), 300000);
    });
    await render(t, 'gaji', const GajiScreen(), h: 1500);
  });
  for (final j in JenisGrafik.values) {
    testWidgets('grafik ${j.name}', (t) async => render(t, 'grafik_${j.name}', GrafikScreen(j), h: 1300));
  }
  testWidgets('tagihan lain', (t) async => render(t, 'tagihan_lain', const TagihanLainScreen(), h: 1300));
  testWidgets('laporan staf', (t) async => render(t, 'laporan_staf', const LaporanScreen()));
  testWidgets('laba rugi', (t) async => render(t, 'laba_rugi', const LabaRugiScreen(), h: 1500));
  testWidgets('neraca', (t) async => render(t, 'neraca', const NeracaScreen(), h: 1300));
  testWidgets('jurnal', (t) async => render(t, 'jurnal', const JurnalScreen(), h: 1800));
  testWidgets('buku besar', (t) async => render(t, 'buku_besar', const JurnalScreen(), h: 1400, lakukan: (t) async {
        await t.tap(find.text('Buku besar').last);
        await t.pump(const Duration(milliseconds: 600));
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await t.pump(const Duration(milliseconds: 600));
      }));
  testWidgets('laba pesanan', (t) async => render(t, 'laba_pesanan', const LabaPesananScreen(), h: 1300));
  testWidgets('analisis customer', (t) async => render(t, 'analisis_customer', const LabaPesananScreen(customer: true), h: 1100));
  testWidgets('laporan produksi', (t) async => render(t, 'laporan_produksi', const LaporanProduksiScreen(), h: 1300));
  testWidgets('stok lambat', (t) async => render(t, 'stok_lambat', const StokLambatScreen()));
  testWidgets('customers', (t) async => render(t, 'customers', const CustomersScreen(), h: 1100));
  testWidgets('customer detail', (t) async => render(t, 'customer_detail', const CustomerDetailScreen('C-KUM'), h: 1500));
  testWidgets('customer form', (t) async => render(t, 'customer_form', const CustomerFormScreen(), h: 1200));
  testWidgets('prospek', (t) async => render(t, 'prospek', const ProspekScreen(), h: 1100));
  testWidgets('suppliers', (t) async => render(t, 'suppliers', const SuppliersScreen()));
  testWidgets('supplier detail', (t) async => render(t, 'supplier_detail', const SupplierDetailScreen('S-PJ'), h: 1400));
  testWidgets('supplier form', (t) async => render(t, 'supplier_form', const SupplierFormScreen(), h: 1300));
  testWidgets('hpp customer', (t) async {
    await t.runAsync(() => gk.repo.simpanHppCustomer(const HppCustomerEntity(customerId: 'C-KUM', kodeBarang: 'PP-PPI12-F-BNG', modalSablon: 120, hargaJual: 1150, catatan: '[PILAR_TAMBAHAN:Dus=15]')));
    await render(t, 'hpp_customer', const HppCustomerScreen(customerId: 'C-KUM'));
  });
  testWidgets('surat jalan', (t) async => render(t, 'surat_jalan', const SuratJalanListScreen(), h: 1100));
  testWidgets('pod terima', (t) async {
    final inv = gk.db.store.invoices.values.first;
    final sj = SuratJalanEntity(id: 'SJ-POD-UJI', nomorSuratJalan: 'SJ/IPL/2612/001', invoiceId: inv.id, tanggal: '2026-12-03', namaKurir: 'Agus Driver', ekspedisi: 'Armada Pabrik', createdAt: DateTime.now().millisecondsSinceEpoch);
    await render(t, 'pod_terima', const LainnyaScreen(), h: 1100, buka: (c) => terimaSheet(c, sj));
  });
  testWidgets('notifikasi', (t) async => render(t, 'notifikasi', const NotifikasiScreen()));
  testWidgets('log', (t) async => render(t, 'log', const LogScreen(), h: 1300));
  group('owner', () {
    setUp(() => FirebaseAuthManager.testEmailOverride = 'julianokrizzayoga@gmail.com');
    tearDown(() => FirebaseAuthManager.testEmailOverride = null);
    testWidgets('dashboard owner', (t) async => render(t, 'dashboard_owner', const DashboardScreen(), h: 2700));
    testWidgets('kerangka app', (t) async => render(t, 'kerangka', const HomeShell(), h: 900));
    testWidgets('laporan owner', (t) async => render(t, 'laporan_owner', const LaporanScreen(), h: 1400));
    testWidgets('persetujuan', (t) async => render(t, 'persetujuan', const PersetujuanScreen(), h: 1300));
    testWidgets('pengaturan', (t) async => render(t, 'pengaturan', const PengaturanScreen(), h: 1000));
    testWidgets('profil usaha', (t) async => render(t, 'profil_usaha', const ProfilUsahaScreen(), h: 2000));
    testWidgets('rekening', (t) async => render(t, 'rekening', const RekeningScreen()));
    testWidgets('aturan produksi', (t) async => render(t, 'aturan_produksi', const AturanProduksiScreen(), h: 1900));
    testWidgets('staf', (t) async => render(t, 'staf', const StafScreen()));
    testWidgets('backup', (t) async => render(t, 'backup', const BackupScreen(), h: 1150));
  });
  testWidgets('ekspor', (t) async => render(t, 'ekspor', const EksporScreen(), h: 1200));
  testWidgets('notif tema', (t) async => render(t, 'notif_tema', const NotifTemaScreen(), h: 1250));
  testWidgets('onboarding', (t) async => render(t, 'onboarding', const OnboardingScreen(), h: 844));
  testWidgets('error screen', (t) async => render(t, 'error_screen', const ErrorScreen(), h: 844));
  group('sheet & layar tambahan', () {
    late InvoiceWithDetails d;
    setUp(() async => d = (await gk.repo.getInvoiceWithDetails('I-10'))!);
    ProductionTaskEntity tugas() => gk.db.store.productionTasks.values.first;
    final layar = const LainnyaScreen();
    testWidgets('catat bayar', (t) async => render(t, 'catat_bayar', layar, h: 1100, buka: (c) => catatBayarSheet(c, d)));
    testWidgets('kirim wa', (t) async => render(t, 'kirim_wa', layar, h: 1100, buka: (c) => kirimWaSheet(c, d)));
    testWidgets('retur', (t) async => render(t, 'retur', layar, h: 1100, buka: (c) => returSheet(c, d)));
    testWidgets('batal', (t) async => render(t, 'batal', layar, buka: (c) => batalDialog(c, d)));
    testWidgets('surat jalan sheet', (t) async => render(t, 'surat_jalan_sheet', layar, h: 1000, buka: (c) => suratJalanSheet(c, d)));
    testWidgets('selesai tugas', (t) async => render(t, 'selesai_tugas', layar, h: 1100, buka: (c) => selesaiSheet(c, tugas())));
    testWidgets('alasan telat', (t) async => render(t, 'alasan_telat', layar, buka: (c) => alasanTelatSheet(c, tugas())));
    testWidgets('urgent', (t) async => render(t, 'urgent', layar, buka: (c) => urgentDialog(c, tugas())));
    testWidgets('pecah tugas', (t) async => render(t, 'pecah_tugas', layar, h: 1000, buka: (c) => pecahTugasSheet(c, tugas())));
    testWidgets('atur jam', (t) async => render(t, 'atur_jam', layar, buka: (c) => aturJamSheet(c, LocalDate.now())));
    testWidgets('tugas manual', (t) async => render(t, 'tugas_manual', layar, h: 1000, buka: tugasManualSheet));
    testWidgets('catat kas', (t) async => render(t, 'catat_kas', layar, h: 1000, buka: catatKasSheet));
    testWidgets('transfer', (t) async => render(t, 'transfer', layar, h: 1000, buka: transferSheet));
    testWidgets('bayar hutang', (t) async => render(t, 'bayar_hutang', layar, h: 1000, buka: (c) => bayarHutangSheet(c, gk.db.store.hutangPiutangs['HTG-1']!)));
    testWidgets('faktur', (t) async {
      await render(t, 'faktur', layar, h: 1000, buka: (c) => fakturSheet(c, gk.db.store.purchaseOrders['PO-1']!));
      expect(find.text('Faktur supplier'), findsOneWidget);
      expect(find.text('Harga di faktur / pcs'), findsOneWidget);
      expect(find.text('Diskon %'), findsOneWidget);
    });
    testWidgets('quick add', (t) async => render(t, 'quick_add', layar, buka: (c) async => showQuickAdd(c)));
    testWidgets('restock', (t) async => render(t, 'restock', const RestockScreen(), h: 1300));
    testWidgets('riwayat restock', (t) async => render(t, 'riwayat_restock', const RiwayatRestockScreen(), h: 1300));
    testWidgets('po detail', (t) async => render(t, 'po_detail', const PODetailScreen('PO-1'), h: 1300));
    testWidgets('angka counter bisa diketik manual dan tetap di dalam batas', (t) async {
      var nilai = 500;
      await t.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(builder: (_, set) => GkCounter(label: 'Jumlah', value: nilai, max: 9000, onChanged: (v) => set(() => nilai = v))))));
      Future<void> ketik(String isi) async {
        await t.tap(find.byType(InkWell).at(1));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextFormField), isi);
        await t.tap(find.text('Simpan'));
        await t.pumpAndSettle();
      }

      await ketik('1.250');
      expect(nilai, 1250);
      await ketik('99999');
      expect(nilai, 9000);
    });
    testWidgets('isian pilihan: ketuk muncul daftar, ketik menyaring, nilai baru boleh', (t) async {
      final c = TextEditingController();
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [GkPilihan(label: 'Material', controller: c, pilihan: const ['PET', 'PP'])]))));
      expect(find.text('PET'), findsNothing);
      await t.tap(find.byType(TextFormField));
      await t.pump();
      expect(find.text('PET'), findsOneWidget);
      expect(find.text('PP'), findsOneWidget);
      await t.tap(find.text('PET'));
      await t.pump();
      expect(c.text, 'PET');
      expect(find.text('PP'), findsNothing);
      await t.enterText(find.byType(TextFormField), 'P');
      await t.pump();
      expect(find.text('PP'), findsOneWidget);
      await t.enterText(find.byType(TextFormField), 'Kertas');
      await t.pump();
      expect(find.text('PP'), findsNothing);
      expect(c.text, 'Kertas');
      await t.tap(find.text('Tambah Material'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).last, 'Kraft');
      await t.tap(find.text('Tambah'));
      await t.pumpAndSettle();
      expect(c.text, 'Kraft');
    });
    testWidgets('mesin berhenti', (t) async => render(t, 'mesin_berhenti', const SizedBox(), h: 900, buka: (c) => mesinBerhentiSheet(c)));
    testWidgets('hitung muatan', (t) async {
      final p = gk.db.store.products.values.first;
      gk.db.store.products[p.kodeBarang] = p.copyWith(uomDusToPcs: 2000, dusPanjang: 60, dusLebar: 37, dusTinggi: 37, dusBerat: 4.9);
      await render(t, 'hitung_muatan', const SizedBox(), h: 1000, buka: bandingkanOngkirSheet);
    });
    testWidgets('template chat', (t) async => render(t, 'template_chat', const TemplateChatScreen(), h: 1100));
    testWidgets('asisten ai', (t) async => render(t, 'asisten_ai', const AsistenAiScreen(), h: 900));
    testWidgets('etalase', (t) async => render(t, 'etalase', const EtalaseScreen(), h: 1300));
    testWidgets('kemasan baru', (t) async => render(t, 'kemasan_baru', const SizedBox(), h: 1300, buka: (c) => ubahKemasanSheet(c, null)));
    testWidgets('terima barang', (t) async {
      await gk.repo.simpanPenawaran(const PenawaranSupplierEntity(
        id: 'PNW-TB-1',
        supplier: 'CV Plastik Jaya',
        kodeBarang: 'PP-PPI12-F-BNG',
        harga: 1000,
        berlakuSampai: '2026-12-31',
        tanggal: '2026-10-01',
      ));
      const poTb = PurchaseOrderEntity(
        id: 'PO-TB',
        nomorPO: 'PO/IPL/2610/003',
        supplierId: 'S-PJ',
        tanggalPesan: '2026-10-25',
        status: 'Dikirim Supplier',
        totalHarga: 5250000,
      );
      const itemTb = PurchaseOrderItemEntity(
        id: 'PO-TB-0',
        poId: 'PO-TB',
        kodeBarang: 'PP-PPI12-F-BNG',
        namaBarang: 'PP Inject 12 oz',
        qty: 5000,
        hargaSatuan: 1050,
        subtotal: 5250000,
      );
      gk.db.store.purchaseOrders[poTb.id] = poTb;
      gk.db.store.purchaseOrderItems[itemTb.id] = itemTb;
      await render(t, 'terima_barang', const TerimaBarangScreen(poId: 'PO-TB'), h: 1400, lakukan: (t) async {
        await t.enterText(find.widgetWithText(GkField, 'Ongkir pabrik (dibagi ke modal per pcs)'), '50000');
        await t.pumpAndSettle();
      });
      expect(find.text('Perbarui penawaran supplier ke harga ini?'), findsOneWidget);
      expect(find.text('Menurut nilai barang'), findsOneWidget);
    });
    testWidgets('stok opname', (t) async => render(t, 'stok_opname', const StokOpnameScreen(), h: 1300));
    testWidgets('master list', (t) async => render(t, 'master_list', const MasterListScreen(), h: 1300));
    testWidgets('sisa sablon', (t) async => render(t, 'sisa_sablon', const SisaSablonScreen()));
    testWidgets('banding harga', (t) async {
      await render(t, 'banding_harga', const POBaruScreen(), h: 1200, lakukan: (t) async {
        await t.tap(find.text('Bandingkan harga').first);
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 300));
        }
      });
      expect(find.text('Harga bersih'), findsWidgets);
    });
    testWidgets('penawaran supplier', (t) async {
      const p = PenawaranSupplierEntity(
        id: 'PNW-1',
        supplier: 'CV Plastik Jaya',
        kodeBarang: 'PP-PPI12-F-BNG',
        harga: 1050,
        diskonPersen: 5,
        berlakuSampai: '2026-12-31',
        tanggal: '2026-11-10',
      );
      await render(t, 'penawaran_supplier', const SizedBox(), h: 1000, buka: (c) => penawaranSheet(c, p.supplier, lama: p));
      expect(find.text('Diskon %'), findsOneWidget);
    });
  });
  testWidgets('kunci periode', (t) async => render(t, 'kunci_periode', const KunciPeriodeScreen()));

  group('impor indopack', () {
    DataImporIndopack baca() => bacaImporIndopack(File('test/fixtures/pembukuan_indopack.xlsx').readAsBytesSync(), File('test/fixtures/stok_indopack.xlsx').readAsBytesSync());
    testWidgets('impor_pilih_file', (t) async => render(t, 'impor_pilih_file', const ImporIndopackScreen(owner: true), h: 900));
    testWidgets('impor_bukan_owner', (t) async => render(t, 'impor_bukan_owner', const ImporIndopackScreen(owner: false), h: 500));
    testWidgets('impor_layar_cek', (t) async {
      final d = await t.runAsync(() async => baca());
      await render(t, 'impor_layar_cek', ImporIndopackScreen(data: d, owner: true), h: 6200);
      expect(find.text('Sama dengan Excel'), findsNWidgets(4));
    });
    // Terakhir: data impor masuk ke gk.repo, jadi tidak mengganggu render lain.
    testWidgets('impor_invoice_detail', (t) async {
      FirebaseAuthManager.testEmailOverride = FirebaseAuthManager.ownerEmails.first;
      addTearDown(() => FirebaseAuthManager.testEmailOverride = null);
      final d = (await t.runAsync(() async => baca()))!;
      final p = PilihanImpor.awal(d);
      await t.runAsync(() => gk.repo.simpanImporIndopack(d, p, owner: true));
      const id = '${ID_INVOICE_IMPOR}IN-IPL-10-26-291361';
      await render(t, 'impor_invoice_detail', const OrderDetailScreen(id), h: 1700);
      expect(find.text('Ubah status pembukaan'), findsOneWidget);
      await render(t, 'impor_ubah_status', const OrderDetailScreen(id), h: 1700, buka: (c) => ubahStatusPembukaanSheet(c, id));
      expect(find.text('Belum diproduksi'), findsWidgets);
    });
  });
}

