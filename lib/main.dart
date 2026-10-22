// GudangKu Admin (Flutter) — dipecah dari desain DartPad owner; satu library, file lain lewat `part`.
import 'dart:async';
import 'dart:math' as math;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'core/auth_manager.dart';
import 'core/entities.dart';
import 'core/firebase_options.dart';
import 'core/firestore_sync_manager.dart';

export 'core/akuntansi.dart';
export 'core/auth_manager.dart';
export 'core/entities.dart';
export 'core/firebase_options.dart';
export 'core/firestore_sync_manager.dart';
export 'core/helpers.dart';
export 'core/indopack_repository.dart';
export 'core/jadwal_produksi.dart';

part 'core/format.dart';
part 'core/theme.dart';
part 'core/data.dart';
part 'core/widgets.dart';
part 'screens/bayar_utang_screen.dart';
part 'screens/beranda_screen.dart';
part 'screens/buat_invoice_screen.dart';
part 'screens/buat_po_screen.dart';
part 'screens/cashflow_screen.dart';
part 'screens/lainnya_screen.dart';
part 'screens/lengkapi_faktur_screen.dart';
part 'screens/penjualan_screen.dart';
part 'screens/pilih_barang_sheet.dart';
part 'screens/produksi_screen.dart';
part 'screens/restock_screen.dart';
part 'screens/stok_screen.dart';
part 'screens/supplier_screens.dart';
part 'screens/tambah_supplier_screen.dart';
part 'screens/terima_barang_screen.dart';
part 'screens/utang_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {
    // Tetap jalan mulus secara Offline-First bila lingkungan lokal/test tanpa koneksi
  }
  await app.initFirebaseAndSync();
  runApp(const GudangKuApp());
}

class GudangKuApp extends StatelessWidget {
  const GudangKuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GudangKu Admin',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: [
          DashboardScreen(onOpenTab: _go),
          const PenjualanScreen(),
          const ProduksiScreen(),
          const LainnyaScreen(),
        ],
      ),
      bottomNavigationBar: NotchedNav(index: _index, onTap: _go, onAdd: () => showQuickAdd(context)),
    );
  }
}

// ═════════════════════════ Bottom bar berlekuk ═════════════════════════

class NotchedNav extends StatelessWidget {
  const NotchedNav({super.key, required this.index, required this.onTap, required this.onAdd});
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;

  static const _items = [
    (Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Dashboard'),
    (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Invoices'),
    (Icons.precision_manufacturing_outlined, Icons.precision_manufacturing_rounded, 'Produksi'),
    (Icons.apps_outlined, Icons.apps_rounded, 'Lainnya'),
  ];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    const barH = 66.0;
    Widget tab(int i) {
      final (icon, active, label) = _items[i];
      final on = i == index;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          label: label,
          child: InkResponse(
            onTap: () => onTap(i),
            radius: 36,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedScale(
                  scale: on ? 1.1 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(on ? active : icon, color: on ? GK.brand : GK.muted, size: 26),
                ),
                const SizedBox(height: 3),
                Text(label,
                    style: TextStyle(fontSize: 11, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? GK.brand : GK.muted)),
                const SizedBox(height: 3),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: on ? 6 : 0,
                  height: 6,
                  decoration: const BoxDecoration(color: GK.brand, shape: BoxShape.circle),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: barH + bottom + 31, // tombol + berpusat tepat di tepi atas bar
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: PhysicalShape(
              clipper: _NotchClipper(),
              color: Colors.white,
              elevation: 16,
              shadowColor: const Color(0x662C2C2A),
              child: Padding(
                padding: EdgeInsets.only(bottom: bottom),
                child: SizedBox(
                  height: barH,
                  child: Row(children: [tab(0), tab(1), const SizedBox(width: 84), tab(2), tab(3)]),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(
              child: Tooltip(
                message: 'Buat baru',
                child: Container(
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: GK.redGradient, boxShadow: GK.glow(GK.brand)),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onAdd,
                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 32),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotchClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    const r = 40.0; // radius lekukan (tombol 31 + jarak 9)
    const corner = 30.0;
    const a = 0.42; // sudut awal lengkung (radian dari horizontal)
    final c = size.width / 2;
    final p = Path()
      ..moveTo(0, corner)
      ..quadraticBezierTo(0, 0, corner, 0)
      ..lineTo(c - r - 14, 0)
      ..quadraticBezierTo(c - r - 2, 0, c - r * math.cos(a), r * math.sin(a))
      ..arcTo(Rect.fromCircle(center: Offset(c, 0), radius: r), math.pi - a, -(math.pi - 2 * a), false)
      ..quadraticBezierTo(c + r + 2, 0, c + r + 14, 0)
      ..lineTo(size.width - corner, 0)
      ..quadraticBezierTo(size.width, 0, size.width, corner)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    return p;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

// ═════════════════════════ Menu tombol + (QuickAdd.dc.html) ═════════════════════════

void showQuickAdd(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (sheet) {
      Widget tile(IconData icon, String title, String sub, Gradient g, Color glow, VoidCallback onTap) => Expanded(
            child: Panel(
              gradient: g,
              glowColor: glow,
              leaf: 40,
              onTap: () {
                Navigator.of(sheet).pop();
                onTap();
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle),
                    child: Icon(icon, color: Colors.white),
                  ),
                  const SizedBox(height: 14),
                  Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: Colors.white, fontSize: 12)),
                ],
              ),
            ),
          );

      Widget rowAction(IconData icon, String title, String? sub, VoidCallback onTap) => Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () {
              Navigator.of(sheet).pop();
              onTap();
            },
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: GK.brandSoft, borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: GK.brand, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                      if (sub != null) Text(sub, style: const TextStyle(fontSize: 12, color: GK.muted)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: GK.muted),
              ],
            ),
          );

      final waiting = app.pos.where((p) => p.stage == PoStage.sent).toList();
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 14),
                child: Text('Buat baru', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ),
              Row(children: [
                tile(Icons.receipt_long_rounded, 'Invoice', 'Jual ke customer', GK.redGradient, GK.brand, () {
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuatInvoiceScreen()));
                }),
                const SizedBox(width: 12),
                tile(Icons.add_shopping_cart_rounded, 'PO', 'Beli ke supplier', GK.greenGradient, GK.success, () {
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuatPoScreen()));
                }),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                tile(
                  Icons.inventory_rounded,
                  'Terima barang',
                  waiting.isEmpty ? 'Tidak ada PO' : waiting.first.code,
                  GK.amberGradient,
                  GK.amberMid,
                  () {
                    if (waiting.isEmpty) return toast(context, 'Belum ada PO yang menunggu barang');
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TerimaBarangScreen(po: waiting.first)));
                  },
                ),
                const SizedBox(width: 12),
                tile(
                  Icons.storefront_rounded,
                  'Supplier',
                  'Tambah vendor',
                  GK.inkGradient,
                  GK.ink,
                  () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TambahSupplierScreen())),
                ),
              ]),
              const SizedBox(height: 12),
              rowAction(Icons.payments_rounded, 'Catat kas & pembayaran', 'Uang masuk/keluar, DP, atau pelunasan', () {
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CashflowScreen()));
              }),
              const SizedBox(height: 10),
              rowAction(Icons.chat_outlined, 'Penawaran via WA', 'Kirim harga tanpa bikin invoice', () {
                toast(context, 'Template penawaran WA siap dikirim ke customer');
              }),
              const SizedBox(height: 10),
              rowAction(Icons.person_add_alt_1_outlined, 'Customer baru', null, () {
                showCustomerBaruDialog(context);
              }),
            ],
          ),
        ),
      );
    },
  );
}

void showCustomerBaruDialog(BuildContext context) {
  final businessCtrl = TextEditingController();
  final nameCtrl = TextEditingController();
  final cityCtrl = TextEditingController(text: 'Tangerang');
  var term = 7;
  showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Customer baru'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: businessCtrl, decoration: const InputDecoration(labelText: 'Nama usaha / brand')),
            const SizedBox(height: 10),
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nama PIC')),
            const SizedBox(height: 10),
            TextField(
              controller: cityCtrl,
              decoration: const InputDecoration(labelText: 'Kota / cabang', helperText: 'Saran kota: Tangerang, Serpong, Pamulang, BSD'),
            ),
            const SizedBox(height: 12),
            ChipToggle<int>(
              value: term,
              onChanged: (v) => setDialog(() => term = v),
              items: const [(0, 'Tunai'), (7, 'Tempo 7h'), (14, 'Tempo 14h')],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
          FilledButton(
            onPressed: () {
              if (businessCtrl.text.trim().isEmpty) return;
              app.customers.insert(
                0,
                Customer(
                  name: nameCtrl.text.trim().isEmpty ? 'Pemilik' : nameCtrl.text.trim(),
                  business: businessCtrl.text.trim(),
                  branch: cityCtrl.text.trim().isEmpty ? 'Tangerang' : cityCtrl.text.trim(),
                  termDays: term,
                  isNewLogo: true,
                ),
              );
              app.touch();
              Navigator.of(ctx).pop();
              toast(context, '${businessCtrl.text.trim()} ditambahkan ke daftar customer');
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}
