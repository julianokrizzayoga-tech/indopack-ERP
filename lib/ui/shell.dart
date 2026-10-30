// Kerangka app: login → bar bawah 5 slot (Dashboard · Invoices · + · Produksi · Lainnya), operator 3 tab.
import 'package:flutter/material.dart';

import 'app.dart';
import 'kit.dart';
import 'nav.dart';
import 'screens/dashboard.dart';
import 'screens/lainnya.dart';
import 'screens/login.dart';
import 'widgets.dart';

class Gate extends StatelessWidget {
  const Gate({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        if (!gk.ready) return const Scaffold(body: Center(child: CircularProgressIndicator(color: GK.red)));
        if (!gk.loggedIn) return const LoginScreen();
        return const HomeShell();
      });
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    pindahTab = (t) => setState(() => _tab = t);
  }

  @override
  Widget build(BuildContext context) {
    final operator = gk.isOperator;
    final pages = operator
        ? [halaman('tugas_saya'), halaman('production'), const AkunScreen()]
        : [const DashboardScreen(), halaman('invoices'), halaman('production'), const LainnyaScreen()];
    final tab = _tab.clamp(0, pages.length - 1);
    final approval = gk.isOwner
        ? gk.db.store.invoices.values.where((i) => i.statusApproval == 'Menunggu Persetujuan').length
        : 0;
    return Scaffold(
      backgroundColor: GK.ground,
      body: IndexedStack(index: tab, children: pages),
      extendBody: true,
      bottomNavigationBar: NotchedBottomBar(
        index: tab,
        onTap: (i) => setState(() => _tab = i),
        onAdd: operator ? null : () => showQuickAdd(context),
        items: operator
            ? const [
                NavItem('Tugas saya', Icons.task_alt_outlined, Icons.task_alt_rounded),
                NavItem('Jadwal', Icons.calendar_month_outlined, Icons.calendar_month_rounded),
                NavItem('Akun', Icons.person_outline_rounded, Icons.person_rounded),
              ]
            : [
                const NavItem('Dashboard', Icons.space_dashboard_outlined, Icons.space_dashboard_rounded),
                const NavItem('Invoices', Icons.receipt_long_outlined, Icons.receipt_long_rounded),
                const NavItem('Produksi', Icons.precision_manufacturing_outlined, Icons.precision_manufacturing_rounded),
                NavItem('Lainnya', Icons.apps_outlined, Icons.apps_rounded, badge: approval),
              ],
      ),
    );
  }
}

/// Layar terdaftar untuk sebuah rute, atau placeholder bila belum dibuat.
Widget halaman(String rute) => halamanRute[rute]?.call() ?? Segera(rute);

/// Sheet tombol + (artboard B-QuickAdd): 8 aksi harian.
void showQuickAdd(BuildContext context) {
  showGkSheet<void>(
    context,
    title: 'Buat baru',
    builder: (context) {
      void buka(String rute) {
        Navigator.pop(context);
        bukaRute(context, rute);
      }

      return Column(children: [
        GridView.count(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.15,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            QuickTile(tone: Tone.red, icon: Icons.receipt_long_rounded, title: 'Invoice', sub: 'Pesanan sablon / penawaran', onTap: () => buka('invoice_baru')),
            QuickTile(tone: Tone.amber, icon: Icons.request_quote_rounded, title: 'Catat bayar', sub: 'DP, pembayaran 2, pelunasan', onTap: () => buka('catat_bayar')),
            QuickTile(tone: Tone.ok, icon: Icons.inventory_rounded, title: 'Terima barang', sub: 'Dari PO yang sudah dikirim', onTap: () => buka('terima_barang')),
            QuickTile(tone: Tone.ink, icon: Icons.local_shipping_rounded, title: 'PO supplier', sub: 'Restock cup & tutup', onTap: () => buka('po_baru')),
          ],
        ),
        const SizedBox(height: 12),
        GkList(children: [
          GkTile(
            leading: const IconBox(Icons.payments_outlined, soft: Soft.gray),
            title: 'Catat kas',
            sub: 'Uang masuk / keluar manual',
            trailing: const Icon(Icons.chevron_right_rounded, color: GK.hint),
            onTap: () => buka('catat_kas'),
          ),
          GkTile(
            leading: const IconBox(Icons.add_task_rounded, soft: Soft.gray),
            title: 'Tugas produksi manual',
            sub: 'Di luar invoice, mis. sampel',
            trailing: const Icon(Icons.chevron_right_rounded, color: GK.hint),
            onTap: () => buka('tugas_manual'),
          ),
          GkTile(
            leading: const IconBox(Icons.chat_outlined, soft: Soft.ok),
            title: 'Penawaran via WA',
            sub: 'Simpan sebagai draft invoice',
            trailing: const Icon(Icons.chevron_right_rounded, color: GK.hint),
            onTap: () => buka('penawaran'),
          ),
          GkTile(
            leading: const IconBox(Icons.person_add_outlined, soft: Soft.gray),
            title: 'Customer baru',
            trailing: const Icon(Icons.chevron_right_rounded, color: GK.hint),
            onTap: () => buka('customer_baru'),
          ),
        ]),
      ]);
    },
  );
}
