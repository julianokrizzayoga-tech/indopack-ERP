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
import 'package:gudangku/ui/screens/buat_invoice.dart';
import 'package:gudangku/ui/screens/dashboard.dart';
import 'package:gudangku/ui/screens/hpp.dart';
import 'package:gudangku/ui/screens/invoices.dart';
import 'package:gudangku/ui/screens/order_detail.dart';
import 'package:gudangku/ui/screens/produksi.dart';
import 'package:gudangku/ui/screens/restock.dart';
import 'package:gudangku/ui/screens/sistem.dart';
import 'package:gudangku/ui/screens/stok.dart';
import 'package:gudangku/ui/screens/surat_jalan.dart';
import 'package:gudangku/ui/screens/kontak.dart';
import 'package:gudangku/ui/screens/laporan.dart';
import 'package:gudangku/ui/screens/uang.dart';
import 'package:gudangku/ui/screens/lainnya.dart';
import 'package:gudangku/ui/screens/login.dart';
import 'package:gudangku/ui/screens/ekspor.dart';
import 'package:gudangku/ui/screens/backup.dart';
import 'package:gudangku/ui/screens/notif_tema.dart';
import 'package:gudangku/ui/screens/onboarding.dart';
import 'package:gudangku/ui/screens/error_screen.dart';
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

Future<void> render(WidgetTester t, String nama, Widget w, {double h = 844}) async {
  t.view.physicalSize = Size(390 * 2, h * 2);
  t.view.devicePixelRatio = 2;
  final key = GlobalKey();
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: gkTheme(),
    home: RepaintBoundary(key: key, child: w),
  ));
  await t.pump(const Duration(milliseconds: 600));
  await t.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
  });
  await t.pump(const Duration(milliseconds: 600));
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final img = await t.runAsync(() => boundary.toImage(pixelRatio: 2));
  final png = await t.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  Directory('build/tampilan').createSync(recursive: true);
  File('build/tampilan/$nama.png').writeAsBytesSync(png!.buffer.asUint8List());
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
    await gk.repo.keluarkanStokTerkirim();
    await gk.repo.postingJurnal();
  });

  testWidgets('login', (t) async => render(t, 'login', const LoginScreen()));
  testWidgets('dashboard admin', (t) async => render(t, 'dashboard_admin', const DashboardScreen(), h: 2300));
  testWidgets('invoices', (t) async => render(t, 'invoices', const InvoicesScreen(), h: 1400));
  testWidgets('order detail', (t) async => render(t, 'order_detail', const OrderDetailScreen('I-10'), h: 2400));
  testWidgets('buat invoice', (t) async => render(t, 'buat_invoice', const BuatInvoiceScreen(dariInvoice: 'I-11'), h: 2600));
  testWidgets('produksi', (t) async => render(t, 'produksi', const ProduksiScreen(), h: 1500));
  testWidgets('tugas saya', (t) async => render(t, 'tugas_saya', const TugasSayaScreen(), h: 1100));
  testWidgets('tugas detail', (t) async => render(t, 'tugas_detail', TugasDetailScreen(gk.db.store.productionTasks.keys.first), h: 1600));
  testWidgets('stok', (t) async => render(t, 'stok', const StokScreen(), h: 1500));
  testWidgets('produk detail', (t) async => render(t, 'produk_detail', const ProdukDetailScreen('PP-PPI12-F-BNG'), h: 1500));
  testWidgets('produk form', (t) async => render(t, 'produk_form', const ProdukFormScreen(), h: 1600));
  testWidgets('po baru', (t) async => render(t, 'po_baru', const POBaruScreen(), h: 1600));
  testWidgets('lainnya', (t) async => render(t, 'lainnya', const LainnyaScreen(), h: 1060));
  testWidgets('cashflow', (t) async => render(t, 'cashflow', const CashflowScreen(), h: 1600));
  testWidgets('hutang piutang', (t) async => render(t, 'hutang_piutang', const HutangPiutangScreen(), h: 1300));
  testWidgets('piutang', (t) async => render(t, 'piutang', const HutangPiutangScreen(piutang: true), h: 1300));
  testWidgets('modal', (t) async => render(t, 'modal', const ModalDividenScreen()));
  testWidgets('rekonsiliasi', (t) async => render(t, 'rekonsiliasi', const RekonsiliasiScreen()));
  testWidgets('tagihan lain', (t) async => render(t, 'tagihan_lain', const TagihanLainScreen(), h: 1300));
  testWidgets('laporan staf', (t) async => render(t, 'laporan_staf', const LaporanScreen()));
  testWidgets('laba rugi', (t) async => render(t, 'laba_rugi', const LabaRugiScreen(), h: 1500));
  testWidgets('neraca', (t) async => render(t, 'neraca', const NeracaScreen(), h: 1300));
  testWidgets('jurnal', (t) async => render(t, 'jurnal', const JurnalScreen(), h: 1800));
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
  testWidgets('notifikasi', (t) async => render(t, 'notifikasi', const NotifikasiScreen()));
  testWidgets('log', (t) async => render(t, 'log', const LogScreen(), h: 1300));
  group('owner', () {
    setUp(() => FirebaseAuthManager.testEmailOverride = 'julianokrizzayoga@gmail.com');
    tearDown(() => FirebaseAuthManager.testEmailOverride = null);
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
  testWidgets('kunci periode', (t) async => render(t, 'kunci_periode', const KunciPeriodeScreen()));
}

