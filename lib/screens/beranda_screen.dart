part of '../main.dart';

const _hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

class BerandaScreen extends StatelessWidget {
  const BerandaScreen({super.key, required this.onOpenTab});
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final now = DateTime.now();
        final active = app.pos.where((p) => p.stage != PoStage.invoiced).toList();
        final activeValue = active.fold(0, (s, p) => s + p.orderTotal);
        final debtPos = app.pos.where((p) => !p.paid && (p.stage == PoStage.received || p.stage == PoStage.invoiced)).toList();
        final debt = debtPos.fold(0, (s, p) => s + p.payable);
        final dues = debtPos.where((p) => p.dueDate != null).map((p) => p.dueDate!).toList()..sort();
        final receivedRatio = app.pos.isEmpty ? 0.0 : debtPos.length / app.pos.length;
        int count(PoStage s) => active.where((p) => p.stage == s).length;
        final n = active.isEmpty ? 1 : active.length;
        final low = app.stock.where((s) => s.stock < 1000).toList();
        final watch = app.stock.firstWhere((s) => s.stock > 0 && s.stock < 1000, orElse: () => app.stock.first);

        final tasks = <_Task>[
          for (final p in app.pos.where((p) => p.stage == PoStage.sent))
            _Task(Icons.inventory_rounded, 'Terima barang', p.vendor.name, rpRingkas(p.orderTotal), GK.redGradient, GK.brand,
                () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TerimaBarangScreen(po: p)))),
          for (final p in app.pos.where((p) => p.stage == PoStage.received))
            _Task(Icons.receipt_rounded, 'Isi faktur', p.vendor.name, rpRingkas(p.receivedTotal), GK.amberGradient, GK.amberMid,
                () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LengkapiFakturScreen(po: p)))),
          for (final p in app.pos.where((p) => p.stage == PoStage.draft))
            _Task(Icons.send_rounded, 'Kirim PO', p.vendor.name, rpRingkas(p.orderTotal), GK.greenGradient, GK.success, () {
              p.stage = PoStage.sent;
              app.touch();
              toast(context, '${p.code} terkirim ke ${p.vendor.name}');
            }),
        ];

        return SoftPage(
          title: 'Beranda',
          subtitle: '${_hari[now.weekday - 1]}, ${tgl(now)}',
          bottomInset: 130,
          actions: [
            IconButton(
              tooltip: 'Notifikasi',
              onPressed: () => toast(context, '${tasks.length} tugas menunggu'),
              icon: Badge(
                isLabelVisible: tasks.isNotEmpty,
                label: Text('${tasks.length}'),
                backgroundColor: GK.brand,
                child: const Icon(Icons.notifications_none_rounded),
              ),
            ),
          ],
          children: [
            Entrance(index: 0, child: TitleView('Ringkasan gudang', action: 'Restock', onAction: () => onOpenTab(1))),
            Entrance(
              index: 1,
              child: Panel(
                leaf: 68,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                AccentStat(
                                  label: 'PO berjalan',
                                  value: rp(activeValue),
                                  note: '${active.length} PO aktif',
                                  icon: Icons.inventory_2_rounded,
                                ),
                                const SizedBox(height: 14),
                                AccentStat(
                                  label: 'Utang supplier',
                                  value: rp(debt),
                                  note: dues.isEmpty ? 'Belum ada jatuh tempo' : 'Tempo terdekat ${tglPendek(dues.first)}',
                                  color: GK.amberMid,
                                  icon: Icons.account_balance_wallet_rounded,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          ArcRing(
                            value: receivedRatio,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(persen(receivedRatio).replaceAll(',0', ''),
                                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: GK.brand)),
                                const Text('PO diterima', style: TextStyle(fontSize: 11, color: GK.muted, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8), child: SoftDivider()),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 4, 24, 18),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          MiniMeter(label: '${count(PoStage.draft)}', value: count(PoStage.draft) / n, caption: 'Draft', color: GK.success),
                          MiniMeter(label: '${count(PoStage.sent)}', value: count(PoStage.sent) / n, caption: 'Di vendor'),
                          MiniMeter(
                              label: '${count(PoStage.received)}',
                              value: count(PoStage.received) / n,
                              caption: 'Butuh faktur',
                              color: GK.amberMid),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Entrance(index: 2, child: TitleView('Perlu tindakan', action: '${tasks.length} tugas')),
            Entrance(
              index: 3,
              child: SizedBox(
                height: 212,
                child: tasks.isEmpty
                    ? const Center(child: Text('Semua beres untuk hari ini.', style: TextStyle(color: GK.muted)))
                    : ListView.builder(
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        itemCount: tasks.length,
                        itemBuilder: (context, i) => _TaskCard(task: tasks[i]),
                      ),
              ),
            ),
            Entrance(index: 4, child: TitleView('Stok gudang', action: '${low.length} menipis')),
            Entrance(
              index: 5,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Panel(
                      leaf: 48,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final s in app.stock.take(4)) ...[
                            _StockRow(item: s),
                            if (s != app.stock.take(4).last) const SizedBox(height: 12),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Panel(
                    padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                    child: Column(
                      children: [
                        WaveGlass(level: (watch.stock / 5000).clamp(0.08, 1.0).toDouble()),
                        const SizedBox(height: 10),
                        Text(angka(watch.stock), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: GK.amber)),
                        const SizedBox(width: 70, child: Text('pcs tersisa', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: GK.muted))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Entrance(
              index: 6,
              child: Panel(
                gradient: GK.redGradient,
                leaf: 68,
                padding: const EdgeInsets.all(18),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuatInvoiceScreen())),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Draft invoice', style: TextStyle(color: GK.onBrand, fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    const Text('Lanjutkan INV/IPL/10/26/0012',
                        style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 26),
                    Row(
                      children: [
                        const Icon(Icons.storefront_rounded, color: GK.onBrand, size: 18),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text('Toko Kopi Jowkowee · 2 barang', style: TextStyle(color: GK.onBrand, fontSize: 13)),
                        ),
                        Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: Color(0x40000000), offset: Offset(4, 6), blurRadius: 10)],
                          ),
                          child: const Icon(Icons.arrow_forward_rounded, color: GK.brand),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Entrance(
              index: 7,
              child: Panel(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const UtangScreen())),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(gradient: GK.amberGradient, borderRadius: BorderRadius.circular(16)),
                      child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Utang & jatuh tempo', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          Text('${debtPos.length} faktur supplier · ${rp(debt)}', style: const TextStyle(fontSize: 13, color: GK.muted)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: GK.muted),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Task {
  const _Task(this.icon, this.title, this.subtitle, this.amount, this.gradient, this.glow, this.onTap);
  final IconData icon;
  final String title, subtitle, amount;
  final Gradient gradient;
  final Color glow;
  final VoidCallback onTap;
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task});
  final _Task task;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 148,
      child: Stack(
        children: [
          Positioned.fill(
            top: 30,
            right: 14,
            bottom: 14,
            child: Panel(
              gradient: task.gradient,
              glowColor: task.glow,
              leaf: 54,
              padding: const EdgeInsets.fromLTRB(14, 44, 12, 14),
              onTap: task.onTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(task.title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(task.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.3)),
                  const Spacer(),
                  Text(task.amount, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            child: IgnorePointer(
              child: Container(
                width: 76,
                height: 76,
                decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle),
              ),
            ),
          ),
          Positioned(
            top: 6,
            left: 10,
            child: IgnorePointer(
              child: Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x332C2C2A), offset: Offset(2, 4), blurRadius: 8)],
                ),
                child: Icon(task.icon, color: task.glow),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StockRow extends StatelessWidget {
  const _StockRow({required this.item});
  final StockItem item;

  @override
  Widget build(BuildContext context) {
    final empty = item.stock == 0;
    final low = !empty && item.stock < 1000;
    final color = empty ? GK.brand : (low ? GK.amberMid : GK.success);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
            Text(empty ? 'Habis' : angka(item.stock),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: empty ? GK.brand : (low ? GK.amber : GK.success))),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (item.stock / 20000).clamp(0.0, 1.0).toDouble(),
            minHeight: 4,
            backgroundColor: color.withOpacity(0.18),
            color: color,
          ),
        ),
      ],
    );
  }
}
