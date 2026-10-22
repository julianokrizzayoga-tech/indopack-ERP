part of '../main.dart';

class UtangScreen extends StatelessWidget {
  const UtangScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final waiting = app.pos.where((p) => p.stage == PoStage.received).toList();
        final running = app.pos.where((p) => p.stage == PoStage.invoiced && !p.paid).toList()
          ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
        final waitingTotal = waiting.fold(0, (s, p) => s + p.payable);
        final runningTotal = running.fold(0, (s, p) => s + p.payable);
        final total = waitingTotal + runningTotal;

        return SoftPage(
          title: 'Utang supplier',
          subtitle: 'Faktur & jatuh tempo',
          leading: const BackBtn(),
          children: [
            Entrance(
              index: 0,
              child: Panel(
                leaf: 68,
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(children: [
                        AccentStat(label: 'Total utang terbuka', value: rp(total), icon: Icons.account_balance_wallet_rounded),
                        const SizedBox(height: 14),
                        AccentStat(
                          label: 'Belum ada faktur',
                          value: rp(waitingTotal),
                          note: '${waiting.length} penerimaan',
                          color: GK.amberMid,
                        ),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    ArcRing(
                      value: total == 0 ? 0 : runningTotal / total,
                      color: GK.brand,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('${running.length}/${running.length + waiting.length}',
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: GK.brand)),
                        const Text('ada faktur', style: TextStyle(fontSize: 11, color: GK.muted, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ],
                ),
              ),
            ),
            Entrance(index: 1, child: TitleView('Menunggu faktur · ${waiting.length}')),
            if (waiting.isEmpty)
              const Text('Semua barang masuk sudah punya faktur.', style: TextStyle(color: GK.muted)),
            for (var i = 0; i < waiting.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Entrance(
                  index: i + 2,
                  child: Panel(
                    leaf: 40,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => LengkapiFakturScreen(po: waiting[i])),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(gradient: GK.amberGradient, borderRadius: BorderRadius.circular(16)),
                          child: const Icon(Icons.pending_actions_rounded, color: Colors.white),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(waiting[i].vendor.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                              Text(waiting[i].code, style: mono(size: 12, color: GK.muted, weight: FontWeight.w500)),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(rp(waiting[i].payable), style: const TextStyle(fontWeight: FontWeight.w800)),
                              const Text('Isi faktur', style: TextStyle(fontSize: 12, color: GK.brand, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Entrance(index: 4, child: TitleView('Jatuh tempo · ${running.length}')),
            for (var i = 0; i < running.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Entrance(index: i + 5, child: _DueTile(po: running[i])),
              ),
          ],
        );
      },
    );
  }
}

class _DueTile extends StatelessWidget {
  const _DueTile({required this.po});
  final PurchaseOrder po;

  @override
  Widget build(BuildContext context) {
    final days = po.dueDate!.difference(DateTime.now()).inDays;
    final overdue = days < 0;
    final soon = !overdue && days <= 7;
    final term = po.vendor.termDays;
    final left = overdue ? 0.0 : (days / term).clamp(0.0, 1.0).toDouble();
    final color = overdue ? GK.brand : (soon ? GK.amberMid : GK.success);
    return Panel(
      child: Row(
        children: [
          ArcRing(
            value: left,
            size: 60,
            stroke: 6,
            color: color,
            track: color.withValues(alpha: 0.15),
            child: Text(overdue ? '!' : '$days', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(po.vendor.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Text('${po.invoiceNo}', style: mono(size: 12, color: GK.muted, weight: FontWeight.w500)),
                const SizedBox(height: 4),
                Text(
                  overdue ? 'Lewat ${-days} hari dari ${tglPendek(po.dueDate!)}' : 'Tempo ${tgl(po.dueDate!)} · $days hari lagi',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: overdue ? GK.brand : (soon ? GK.amber : GK.success)),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(rp(po.payable), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BayarUtangScreen(po: po))),
                child: const Text('Bayar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
