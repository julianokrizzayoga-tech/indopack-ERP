part of '../main.dart';

class ProduksiScreen extends StatefulWidget {
  const ProduksiScreen({super.key});

  @override
  State<ProduksiScreen> createState() => _ProduksiScreenState();
}

class _ProduksiScreenState extends State<ProduksiScreen> {
  int _selectedDay = 0;

  void _showOvertimeDialog(BuildContext context, WorkDaySchedule day) {
    var hours = day.capacityHours;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('Atur jam kerja · ${day.shortDay}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(day.fullDateLabel, style: const TextStyle(color: GK.muted, fontSize: 13)),
              const SizedBox(height: 16),
              Counter(
                label: 'Kapasitas jam kerja (jam)',
                value: hours.round(),
                min: 0,
                max: 16,
                onChanged: (v) => setDialog(() => hours = v.toDouble()),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(label: const Text('Normal 10j'), onPressed: () => setDialog(() => hours = 10)),
                  ActionChip(label: const Text('Lembur +2j (12j)'), onPressed: () => setDialog(() => hours = 12)),
                  ActionChip(label: const Text('Sabtu 4j'), onPressed: () => setDialog(() => hours = 4)),
                  ActionChip(label: const Text('Libur (0j)'), onPressed: () => setDialog(() => hours = 0)),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
            FilledButton(
              onPressed: () {
                day.capacityHours = hours;
                day.isOvertime = hours > 10 || (day.shortDay == 'Sab' && hours > 0);
                if (day.shortDay == 'Sab') {
                  day.dateLabel = hours > 0 ? 'lembur ${hours.round()}j' : 'Libur';
                }
                app.touch();
                Navigator.of(ctx).pop();
                toast(context, 'Jam kerja ${day.fullDateLabel} diatur ${hours.round()} jam');
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showLateDialog(BuildContext context, ProductionTaskItem task) {
    const reasons = [
      'Screen bermasalah / afdruk ulang',
      'Cat belum kering (cuaca lembap)',
      'Tunggu konfirmasi desain customer',
      'Listrik padam / mesin kendala',
      'Lainnya',
    ];
    var chosen = reasons.first;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Alasan terlambat / kendala'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final r in reasons)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(
                    chosen == r ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    color: chosen == r ? GK.brand : GK.muted,
                  ),
                  title: Text(r, style: const TextStyle(fontSize: 14)),
                  onTap: () => setDialog(() => chosen = r),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
            FilledButton(
              onPressed: () {
                task.lateReason = chosen;
                app.touch();
                Navigator.of(ctx).pop();
                toast(context, 'Kendala ${task.code} dicatat: $chosen');
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showFinishDialog(BuildContext context, ProductionTaskItem task) {
    var reject = task.rejectCount;
    var extra = task.extraPrinted;
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) {
          final totalPrinted = task.qty + reject + extra;
          final iqbalFee = totalPrinted * app.sablonTariffPcs;
          return AlertDialog(
            title: Text('Selesaikan ${task.code}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${task.customerName} · ${task.productLabel}', style: const TextStyle(fontSize: 13, color: GK.muted)),
                const SizedBox(height: 14),
                Counter(
                  label: 'Reject sablon (pcs)',
                  value: reject,
                  max: 500,
                  danger: true,
                  onChanged: (v) => setDialog(() => reject = v),
                ),
                const SizedBox(height: 12),
                Counter(
                  label: 'Cup lebih / sisa sablon customer (pcs)',
                  value: extra,
                  max: 500,
                  step: 10,
                  onChanged: (v) => setDialog(() => extra = v),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: GK.ground, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      const Icon(Icons.payments_outlined, size: 18, color: GK.brand),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Hutang jasa sablon Iqbal otomatis: ${angka(totalPrinted)} pcs × Rp ${app.sablonTariffPcs} = ${rp(iqbalFee)}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
              FilledButton.icon(
                onPressed: () {
                  task
                    ..status = ProdTaskStatus.done
                    ..rejectCount = reject
                    ..extraPrinted = extra;
                  app.touch();
                  Navigator.of(ctx).pop();
                  toast(context, '${task.code} selesai · Hutang sablon Iqbal ${rp(iqbalFee)} tercatat');
                },
                icon: const Icon(Icons.done_all_rounded, size: 18),
                label: const Text('Selesai'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showUrgentImpactDialog(BuildContext context, ProductionTaskItem task) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Jadikan pesanan Urgent?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Memajukan ${task.customerName} (${task.productLabel}, ${task.totalHours.round()} jam) ke antrean hari ini akan menggeser pesanan berikut:',
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: GK.amberSoft, borderRadius: BorderRadius.circular(12)),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: GK.amber),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Kumintang Coffee (PRD-119) bergeser sebagian ke Jumat 23 Okt (estimasi mundur 1 hari).',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: GK.amber),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
          FilledButton.icon(
            onPressed: () {
              task.urgent = true;
              task.status = ProdTaskStatus.inProgress;
              app.productionTasks.remove(task);
              app.productionTasks.insert(1, task);
              app.touch();
              Navigator.of(ctx).pop();
              toast(context, '${task.code} dijadikan Urgent dan dimajukan ke hari ini');
            },
            icon: const Icon(Icons.bolt_rounded, size: 18),
            label: const Text('Konfirmasi Urgent'),
          ),
        ],
      ),
    );
  }

  void _showOperatorReportSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Laporan Kinerja Produksi', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const Text('Kecepatan nyata & tarif mitra sablon bulan ini', style: TextStyle(fontSize: 13, color: GK.muted)),
              const SizedBox(height: 14),
              const Panel(
                leaf: 40,
                child: Column(
                  children: [
                    KV('Mitra sablon (Iqbal)', '34.500 pcs · Rp 1.207.500', strong: true),
                    KV('Kecepatan nyata Cup', '1.040 pcs / jam (standar 1.000)'),
                    KV('Kecepatan nyata Bowl', '515 pcs / jam (standar 500)'),
                    KV('Rata-rata afdruk screen', '1,3 jam / tugas'),
                    KV('Tingkat reject bulan ini', '0,42% (145 pcs)'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLeftoverSheet(BuildContext context) {
    final withLeftover = app.customers.where((c) => c.leftoverCups > 0).toList();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Sisa sablon customer', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const Text('Cup berlogo lebih yang disimpan untuk pesanan berikutnya',
                  style: TextStyle(fontSize: 13, color: GK.muted)),
              const SizedBox(height: 14),
              for (final c in withLeftover)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    child: Row(
                      children: [
                        Monogram(c.initials, size: 42, gradient: GK.amberGradient),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.business, style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('${c.name} · ${c.branch}', style: const TextStyle(fontSize: 12, color: GK.muted)),
                            ],
                          ),
                        ),
                        Pill.amber('${c.leftoverCups} pcs'),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final days = app.workDays;
        final currentDay = days[_selectedDay.clamp(0, days.length - 1)];
        final remPcs = (currentDay.remainingHours * 1000).round();

        return SoftPage(
          title: 'Produksi',
          subtitle: 'Jadwal sablon · 10 jam/hari, Sen–Jum',
          bottomInset: 130,
          actions: [
            IconButton(
              tooltip: 'Salin jadwal ke WhatsApp',
              onPressed: () => toast(context, 'Jadwal sablon ${currentDay.fullDateLabel} disalin untuk WhatsApp'),
              icon: const Icon(Icons.content_copy_rounded),
            ),
            IconButton(
              tooltip: 'Laporan kinerja operator',
              onPressed: () => _showOperatorReportSheet(context),
              icon: const Icon(Icons.insights_rounded),
            ),
          ],
          children: [
            // ── Pemilih 5 hari ──
            Entrance(
              index: 0,
              child: Row(
                children: [
                  for (var i = 0; i < days.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: _DayPillButton(
                        day: days[i],
                        selected: i == _selectedDay,
                        onTap: () => setState(() => _selectedDay = i),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ── Kartu Hero Kapasitas Jam ──
            Entrance(
              index: 1,
              child: Panel(
                leaf: 68,
                gradient: GK.redGradient,
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(currentDay.fullDateLabel, style: const TextStyle(color: GK.onBrand, fontWeight: FontWeight.w600)),
                          Text(
                            '${currentDay.usedHours.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')} / ${currentDay.capacityHours.round()} jam',
                            style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'Sisa ${currentDay.remainingHours.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')} jam · muat ±${angka(remPcs)} pcs',
                            style: const TextStyle(color: GK.onBrand, fontSize: 13),
                          ),
                          const SizedBox(height: 14),
                          Material(
                            color: Colors.white,
                            shape: const StadiumBorder(),
                            child: InkWell(
                              customBorder: const StadiumBorder(),
                              onTap: () => _showOvertimeDialog(context, currentDay),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.more_time_rounded, size: 18, color: GK.brand),
                                    SizedBox(width: 6),
                                    Text('Atur lembur', style: TextStyle(color: GK.brand, fontWeight: FontWeight.w800, fontSize: 14)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ArcRing(
                      value: currentDay.ratio,
                      size: 104,
                      color: Colors.white,
                      track: const Color(0x40FFFFFF),
                      child: Text(
                        '${(currentDay.ratio * 100).round()}%',
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Urutan kerja ──
            Entrance(
              index: 2,
              child: TitleView(
                'Urutan kerja',
                action: 'Susun ulang',
                onAction: () => toast(context, 'Antrean diurutkan: Dikerjakan → Urgent → Deadline → Manual'),
              ),
            ),

            for (var i = 0; i < app.productionTasks.length; i++)
              Entrance(
                index: i + 3,
                child: _TimelineTaskRow(
                  index: i,
                  isLast: i == app.productionTasks.length - 1,
                  task: app.productionTasks[i],
                  onLate: () => _showLateDialog(context, app.productionTasks[i]),
                  onFinish: () => _showFinishDialog(context, app.productionTasks[i]),
                  onMakeUrgent: () => _showUrgentImpactDialog(context, app.productionTasks[i]),
                ),
              ),

            // ── Sisa sablon customer ──
            const Entrance(index: 7, child: TitleView('Sisa sablon customer')),
            Entrance(
              index: 8,
              child: Panel(
                onTap: () => _showLeftoverSheet(context),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: GK.amberSoft, borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.inventory_2_rounded, color: GK.amber),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('3 customer punya cup lebih', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          Text('Kumintang 150 · Jowkowee 80 · Senja 40', style: TextStyle(fontSize: 12, color: GK.muted)),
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

class _DayPillButton extends StatelessWidget {
  const _DayPillButton({required this.day, required this.selected, required this.onTap});
  final WorkDaySchedule day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: selected ? GK.brand : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: selected ? GK.glow(GK.brand) : GK.shadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              children: [
                Text(
                  day.shortDay,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: selected ? Colors.white : GK.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  day.dateLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: selected ? GK.onBrand : GK.muted),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: day.ratio,
                      minHeight: 4,
                      backgroundColor: selected ? Colors.white.withValues(alpha: 0.3) : GK.brand.withValues(alpha: 0.18),
                      color: selected ? Colors.white : GK.brand,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineTaskRow extends StatelessWidget {
  const _TimelineTaskRow({
    required this.index,
    required this.isLast,
    required this.task,
    required this.onLate,
    required this.onFinish,
    required this.onMakeUrgent,
  });

  final int index;
  final bool isLast;
  final ProductionTaskItem task;
  final VoidCallback onLate;
  final VoidCallback onFinish;
  final VoidCallback onMakeUrgent;

  @override
  Widget build(BuildContext context) {
    final isDone = task.status == ProdTaskStatus.done;
    final isNow = task.status == ProdTaskStatus.inProgress;
    final isWaitDp = task.status == ProdTaskStatus.waitingDp;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Rail kiri
          SizedBox(
            width: 32,
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: isDone ? GK.greenGradient : (isNow ? GK.redGradient : null),
                    color: isDone || isNow ? null : Colors.white,
                    boxShadow: isDone || isNow ? null : GK.shadow,
                  ),
                  alignment: Alignment.center,
                  child: isDone
                      ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
                      : (isNow
                          ? const Icon(Icons.play_arrow_rounded, size: 17, color: Colors.white)
                          : Text('${index + 1}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: GK.muted))),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 3,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(color: GK.line, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Kartu tugas
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: Panel(
                leaf: 48,
                selected: isNow,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(task.productLabel, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                        ),
                        switch (task.status) {
                          ProdTaskStatus.done => const Pill('Selesai', icon: Icons.check_circle_rounded),
                          ProdTaskStatus.inProgress => const Pill.sky('Dikerjakan', icon: Icons.precision_manufacturing_rounded),
                          ProdTaskStatus.waitingDp => const Pill.amber('Tunggu DP', icon: Icons.hourglass_top_rounded),
                          ProdTaskStatus.overflow => const Pill.brand('Lewat jatah', icon: Icons.error_rounded),
                        },
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        style: const TextStyle(fontSize: 12, color: GK.muted),
                        children: [
                          TextSpan(text: '${task.customerName} · '),
                          TextSpan(text: task.code, style: mono(size: 12, color: GK.brandDeep)),
                        ],
                      ),
                    ),
                    if (isDone) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${task.timeRange ?? '08.00–11.00'} · ${task.totalHours.round()} jam · operator ${task.operatorName} · reject ${task.rejectCount}',
                        style: const TextStyle(fontSize: 12, color: GK.muted),
                      ),
                    ] else if (isNow) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: SizedBox(
                          height: 10,
                          child: Row(
                            children: [
                              Expanded(flex: task.screenHours.round(), child: Container(color: GK.amberMid)),
                              const SizedBox(width: 2),
                              Expanded(flex: task.printHours.round(), child: Container(color: GK.brand)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          _LegendDot(
                            color: GK.amberMid,
                            label: 'Screen ${task.isNewLogo ? 'logo baru' : 'lama'} ${task.screenHours.round()} j',
                          ),
                          const SizedBox(width: 14),
                          _LegendDot(
                            color: GK.brand,
                            label: 'Cetak ${task.printHours.round()} j',
                          ),
                        ],
                      ),
                      if (task.lateReason != null) ...[
                        const SizedBox(height: 8),
                        Pill.amber('Kendala: ${task.lateReason}', icon: Icons.info_outline_rounded),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                              onPressed: onLate,
                              child: const Text('Telat?'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                              onPressed: onFinish,
                              icon: const Icon(Icons.done_all_rounded, size: 18),
                              label: const Text('Selesai'),
                            ),
                          ),
                        ],
                      ),
                    ] else if (isWaitDp) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Mulai setelah DP · ${task.totalHours.round()} jam (screen ${task.screenHours.round()} j + cetak ${task.printHours.round()} j)',
                        style: const TextStyle(fontSize: 12, color: GK.muted),
                      ),
                    ] else ...[
                      const SizedBox(height: 6),
                      Text(
                        'Butuh ${task.totalHours.round()} j, sisa hari ini 0 → pindah ke Jumat',
                        style: const TextStyle(fontSize: 12, color: GK.muted),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: onMakeUrgent,
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: const Text('Jadikan urgent'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
