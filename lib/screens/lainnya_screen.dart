part of '../main.dart';

class LainnyaScreen extends StatelessWidget {
  const LainnyaScreen({super.key});

  void _openInfoSheet(BuildContext context, String title, String subtitle, List<Widget> items) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text(subtitle, style: const TextStyle(fontSize: 13, color: GK.muted)),
              const SizedBox(height: 14),
              ...items,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => SoftPage(
        title: 'Lainnya',
        subtitle: 'Semua menu GudangKu',
        bottomInset: 130,
        children: [
          Entrance(
            index: 0,
            child: Panel(
              gradient: GK.inkGradient,
              glowColor: GK.ink,
              leaf: 40,
              onTap: () => _showAuthAndSyncSheet(context),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(
                      color: Color(0x28FFFFFF),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.cloud_sync_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              app.currentUserRole.displayName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (app.isOwnerAccount) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: GK.brand,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: const Text(
                                  'OWNER',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${app.currentUserEmail} · ${app.syncStatusLabel}',
                          style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white),
                ],
              ),
            ),
          ),
          const Entrance(index: 1, child: TitleView('Barang & supplier')),
        Entrance(
          index: 1,
          child: _ModuleGrid(
            items: [
              _ModItem(
                icon: Icons.inventory_2_rounded,
                label: 'Stok',
                gradient: GK.greenGradient,
                badge: '6',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StokScreen())),
              ),
              _ModItem(
                icon: Icons.local_shipping_rounded,
                label: 'Restock',
                gradient: GK.redGradient,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RestockScreen())),
              ),
              _ModItem(
                icon: Icons.storefront_rounded,
                label: 'Supplier',
                gradient: GK.skyGradient,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SupplierListScreen())),
              ),
              _ModItem(
                icon: Icons.fact_check_rounded,
                label: 'Stok opname',
                gradient: GK.amberGradient,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StokScreen())),
              ),
              _ModItem(
                icon: Icons.photo_library_rounded,
                label: 'Desain customer',
                gradient: GK.inkGradient,
                onTap: () => _openInfoSheet(
                  context,
                  'Galeri Desain & Area Cetak',
                  'Pengecekan ukuran logo terhadap area cetak cup/bowl',
                  [
                    for (final c in app.customers)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Panel(
                          child: Row(
                            children: [
                              const Icon(Icons.image_outlined, color: GK.success),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(c.business, style: const TextStyle(fontWeight: FontWeight.w800)),
                                    Text('${c.logoFile} · muat area cetak', style: const TextStyle(fontSize: 12, color: GK.muted)),
                                  ],
                                ),
                              ),
                              Pill.gray(c.isNewLogo ? 'Logo baru' : 'Screen ada'),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              _ModItem(
                icon: Icons.group_rounded,
                label: 'Customer',
                gradient: GK.greenGradient,
                onTap: () => _openInfoSheet(
                  context,
                  'Customer & HPP per Customer',
                  'Harga saran (target margin 20%) & kebiasaan pesanan terakhir',
                  [
                    for (final c in app.customers)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Panel(
                          child: Row(
                            children: [
                              Monogram(c.initials, size: 42, gradient: GK.skyGradient),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(c.business, style: const TextStyle(fontWeight: FontWeight.w800)),
                                    Text('${c.name} · ${c.branch} · Sablon ${c.defaultColors.join("/")}',
                                        style: const TextStyle(fontSize: 12, color: GK.muted)),
                                  ],
                                ),
                              ),
                              c.termDays == 0 ? const Pill.gray('Tunai') : Pill.sky('Tempo ${c.termDays}h'),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Entrance(index: 2, child: TitleView('Uang')),
        Entrance(
          index: 3,
          child: _ModuleGrid(
            items: [
              _ModItem(
                icon: Icons.account_balance_wallet_rounded,
                label: 'Cashflow',
                gradient: GK.inkGradient,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CashflowScreen(initialTab: 0))),
              ),
              _ModItem(
                icon: Icons.swap_horiz_rounded,
                label: 'Hutang Piutang',
                gradient: GK.amberGradient,
                badge: '1',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CashflowScreen(initialTab: 1))),
              ),
              _ModItem(
                icon: Icons.bar_chart_rounded,
                label: 'Laporan',
                gradient: GK.skyGradient,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CashflowScreen(initialTab: 2))),
              ),
            ],
          ),
        ),
        const Entrance(index: 4, child: TitleView('Toko')),
        Entrance(
          index: 5,
          child: _ModuleGrid(
            items: [
              _ModItem(
                icon: Icons.verified_user_rounded,
                label: 'Persetujuan',
                gradient: GK.redGradient,
                badge: '2',
                onTap: () => showPersetujuanSheet(context),
              ),
              _ModItem(
                icon: Icons.filter_alt_rounded,
                label: 'Prospek',
                gradient: GK.greenGradient,
                onTap: () => _openInfoSheet(
                  context,
                  'Prospek CRM (Pipeline)',
                  'Calon customer B2B & tindak lanjut penawaran WA',
                  const [
                    Panel(
                      child: Column(
                        children: [
                          KV('Kopi Kenangan Senja (Tangerang)', 'Minta sampel 14oz', strong: true),
                          KV('Boba Nusantara (Serpong)', 'Negosiasi MOQ 2.000 pcs'),
                          KV('Mie Ayam Pak Gembul (BSD)', 'Tunggu desain logo'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _ModItem(
                icon: Icons.settings_rounded,
                label: 'Pengaturan',
                gradient: GK.inkGradient,
                onTap: () => _openInfoSheet(
                  context,
                  'Pengaturan GudangKu',
                  'Aturan produksi, mitra sablon, kunci periode & backup terenkripsi',
                  const [
                    Panel(
                      leaf: 40,
                      child: Column(
                        children: [
                          KV('Mitra sablon (Iqbal)', 'Rp 35 / pcs', icon: Icons.precision_manufacturing_outlined),
                          KV('Kapasitas kerja', '10 jam/hari · Sen–Jum', icon: Icons.schedule_rounded),
                          KV('Kecepatan standar', 'Cup 1.000/j · Bowl 500/j', icon: Icons.speed_rounded),
                          KV('Cloud Backup (AES-GCM)', 'Aktif · Harian otomatis', icon: Icons.cloud_done_outlined),
                          KV('Kunci Periode Akuntansi', 'September 2026 terkunci', icon: Icons.lock_outline_rounded),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  }

  void _showAuthAndSyncSheet(BuildContext context) {
    final emailCtrl = TextEditingController(
      text: app.currentUserEmail == 'Guest'
          ? 'andrisyah484@gmail.com'
          : app.currentUserEmail,
    );
    final passCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Akun & Sinkronisasi Cloud',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const Text(
                    'Firebase Auth & Cloud Firestore (project: indopack-lestari)',
                    style: TextStyle(fontSize: 13, color: GK.muted),
                  ),
                  const SizedBox(height: 14),
                  Panel(
                    color: GK.ground,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        KV('Akun aktif', app.currentUserEmail, strong: true),
                        KV('Peran (Role)', app.currentUserRole.displayName),
                        KV('Hak Owner (ACC)', app.isOwnerAccount ? 'Ya · Akun Owner' : 'Bukan Owner'),
                        KV('Status Cloud', app.syncStatusLabel),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Ganti Peran Tampilan (Role)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  ChipToggle<UserRole>(
                    value: app.currentUserRole,
                    onChanged: (r) async {
                      await app.switchRole(r);
                      setSheet(() {});
                    },
                    items: const [
                      (UserRole.SUPER_ADMIN, 'Super Admin'),
                      (UserRole.OPERATOR, 'Operator'),
                      (UserRole.AKUNTAN, 'Akuntan'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Email akun (Owner / Staff)',
                      hintText: 'andrisyah484@gmail.com / rafkazrul@gmail.com',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Password Firebase Auth',
                      hintText: 'Kosongkan untuk simulasi sesi lokal',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await app.signOutCloud();
                            if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                            if (context.mounted) {
                              toast(context, 'Keluar dari sesi akun');
                            }
                          },
                          icon: const Icon(Icons.logout_rounded, size: 18),
                          label: const Text('Logout'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: () async {
                            final msg = await app.signInCloud(
                              emailCtrl.text,
                              passCtrl.text,
                            );
                            if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                            if (context.mounted) toast(context, msg);
                          },
                          icon: const Icon(Icons.cloud_done_rounded, size: 18),
                          label: const Text('Masuk & Sinkronkan'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModItem {
  const _ModItem({
    required this.icon,
    required this.label,
    required this.gradient,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String label;
  final Gradient gradient;
  final VoidCallback onTap;
  final String? badge;
}

class _ModuleGrid extends StatelessWidget {
  const _ModuleGrid({required this.items});
  final List<_ModItem> items;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 3) {
      if (i > 0) rows.add(const SizedBox(height: 12));
      rows.add(
        Row(
          children: [
            for (var j = 0; j < 3; j++) ...[
              if (j > 0) const SizedBox(width: 12),
              Expanded(
                child: i + j < items.length ? _ModCard(item: items[i + j]) : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(children: rows);
  }
}

class _ModCard extends StatelessWidget {
  const _ModCard({required this.item});
  final _ModItem item;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SizedBox(
          width: double.infinity,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
            onTap: item.onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(gradient: item.gradient, borderRadius: BorderRadius.circular(14)),
                  child: Icon(item.icon, color: Colors.white, size: 22),
                ),
                const SizedBox(height: 8),
                Text(
                  item.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: GK.ink),
                ),
              ],
            ),
          ),
        ),
        if (item.badge != null)
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: GK.brand, borderRadius: BorderRadius.circular(99)),
              child: Text(item.badge!, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
            ),
          ),
      ],
    );
  }
}
