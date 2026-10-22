part of '../main.dart';

const _hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.onOpenTab});
  final ValueChanged<int> onOpenTab;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

typedef BerandaScreen = DashboardScreen;

class _DashboardScreenState extends State<DashboardScreen> {
  String _range = 'Bulan ini';
  bool _showSalesTable = false;
  int? _selectedDayIndex;

  // Data omset per rentang waktu
  static const _rangeStats = <String, (int omset, String delta, bool up, int invCount, String paidLabel, String marginLabel, String grossProfit)>{
    '7 hari': (8450000, '+6,4%', true, 6, 'Rp 6,9 jt', '21,2%', 'Rp 1,8 jt'),
    '30 hari': (34120000, '+2,1%', true, 25, 'Rp 28,9 jt', '20,9%', 'Rp 7,1 jt'),
    'Bulan ini': (32665000, '−3,8%', false, 23, 'Rp 27,4 jt', '20,8%', 'Rp 6,8 jt'),
    '3 bulan': (96400000, '+8,5%', true, 68, 'Rp 89,2 jt', '21,5%', 'Rp 20,7 jt'),
  };

  // 21 titik penjualan harian (1 Okt - 21 Okt, dalam juta Rp) sesuai SVG Main.dc.html
  static const _dailySalesJt = <double>[
    2.37, 2.57, 1.24, 0.49, 1.58, 1.50, 1.47,
    2.11, 2.12, 1.59, 0.66, 2.10, 1.62, 2.09,
    1.83, 1.59, 1.13, 0.47, 1.35, 1.15, 1.61,
  ];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final now = DateTime.now();
        final stats = _rangeStats[_range] ?? _rangeStats['Bulan ini']!;
        final usedHours = app.workDays.isEmpty ? 6.5 : app.workDays.first.usedHours;
        final capHours = app.workDays.isEmpty ? 10.0 : app.workDays.first.capacityHours;
        final remHours = (capHours - usedHours).clamp(0.0, 24.0);
        final activeProd = app.productionTasks.where((t) => t.status == ProdTaskStatus.inProgress).firstOrNull;
        final approvalNeeded = app.invoices.where((i) => i.needsOwnerApproval).length + 1;

        final tasks = <_Task>[
          _Task(
            Icons.local_shipping_rounded,
            'Belum dikirim',
            '2 pesanan > 7 hari',
            'Cek SJ',
            GK.redGradient,
            GK.brand,
            () => widget.onOpenTab(1),
          ),
          _Task(
            Icons.receipt_rounded,
            'Hutang jatuh tempo',
            'CV Plastik Jaya',
            'Rp 1,9 jt',
            GK.amberGradient,
            GK.amberMid,
            () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CashflowScreen(initialTab: 1))),
          ),
          _Task(
            Icons.inventory_rounded,
            'Stok minimal',
            '3 barang perlu PO',
            'Buat PO',
            GK.greenGradient,
            GK.success,
            () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RestockScreen())),
          ),
          _Task(
            Icons.hourglass_top_rounded,
            'Menunggu DP',
            'Kedai Teh Senja',
            'Rp 960 rb',
            GK.inkGradient,
            GK.ink,
            () => widget.onOpenTab(1),
          ),
        ];

        return SoftPage(
          title: 'Dashboard',
          subtitle: '${_hari[now.weekday - 1]}, ${tgl(now)}',
          bottomInset: 130,
          actions: [
            IconButton(
              tooltip: 'Persetujuan Owner, $approvalNeeded menunggu',
              onPressed: () => showPersetujuanSheet(context),
              icon: Badge(
                isLabelVisible: approvalNeeded > 0,
                label: Text('$approvalNeeded'),
                backgroundColor: GK.brand,
                child: const Icon(Icons.verified_user_outlined),
              ),
            ),
            IconButton(
              tooltip: 'Notifikasi, ${tasks.length} tugas',
              onPressed: () => toast(context, '${tasks.length} tugas perlu tindakan hari ini'),
              icon: Badge(
                isLabelVisible: tasks.isNotEmpty,
                label: Text('${tasks.length}'),
                backgroundColor: GK.brand,
                child: const Icon(Icons.notifications_none_rounded),
              ),
            ),
          ],
          children: [
            Entrance(
              index: 0,
              child: ChipToggle<String>(
                value: _range,
                onChanged: (v) => setState(() => _range = v),
                items: const [
                  ('7 hari', '7 hari'),
                  ('30 hari', '30 hari'),
                  ('Bulan ini', 'Bulan ini'),
                  ('3 bulan', '3 bulan'),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ── Kartu Hero Omset ──
            Entrance(
              index: 1,
              child: Panel(
                leaf: 68,
                gradient: GK.redGradient,
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                onTap: () => widget.onOpenTab(1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Omset · $_range', style: const TextStyle(color: GK.onBrand, fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 4),
                    Text(
                      rp(stats.$1),
                      style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1.1),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(stats.$3 ? Icons.trending_up_rounded : Icons.trending_down_rounded, size: 16, color: GK.brand),
                              const SizedBox(width: 4),
                              Text(stats.$2, style: const TextStyle(color: GK.brand, fontWeight: FontWeight.w800, fontSize: 13)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text('vs periode lalu', style: TextStyle(color: GK.onBrand, fontSize: 12)),
                      ],
                    ),
                    Container(height: 1, color: const Color(0x33FFFFFF), margin: const EdgeInsets.only(top: 16, bottom: 12)),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${stats.$4}', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                              const Text('invoice', style: TextStyle(color: GK.onBrand, fontSize: 12)),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(stats.$5, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                              const Text('sudah lunas', style: TextStyle(color: GK.onBrand, fontSize: 12)),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(stats.$6, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                              const Text('margin kotor', style: TextStyle(color: GK.onBrand, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // ── Grid 2x2 KPI ──
            Entrance(
              index: 2,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _StatCard(
                          icon: Icons.savings_rounded,
                          iconBg: const Color(0x1F047857),
                          iconColor: GK.success,
                          value: stats.$7,
                          label: 'Laba kotor',
                          pill: const Pill('1,2%', icon: Icons.arrow_upward_rounded),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CashflowScreen(initialTab: 2))),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatCard(
                          icon: Icons.account_balance_wallet_rounded,
                          iconBg: const Color(0x1F2A78D6),
                          iconColor: GK.blue,
                          value: rpRingkas(app.cashBalance),
                          label: 'Saldo kas',
                          pill: const Pill.sky('Rekening Utama', icon: Icons.sync_rounded),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CashflowScreen())),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _StatCard(
                          icon: Icons.call_received_rounded,
                          iconBg: const Color(0x1FB45309),
                          iconColor: GK.amberMid,
                          value: 'Rp 6,2 jt',
                          label: 'Piutang customer',
                          pill: const Pill.amber('3 belum lunas', icon: Icons.schedule_rounded),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CashflowScreen(initialTab: 1))),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatCard(
                          icon: Icons.call_made_rounded,
                          iconBg: const Color(0x1FB61722),
                          iconColor: GK.brand,
                          value: 'Rp 3,5 jt',
                          label: 'Hutang supplier',
                          pill: const Pill.brand('1 lewat tempo', icon: Icons.error_rounded),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const UtangScreen())),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── Produksi hari ini ──
            Entrance(
              index: 3,
              child: TitleView('Produksi hari ini', action: 'Jadwal', onAction: () => widget.onOpenTab(2)),
            ),
            Entrance(
              index: 4,
              child: Panel(
                leaf: 48,
                padding: EdgeInsets.zero,
                onTap: () => widget.onOpenTab(2),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                      child: Row(
                        children: [
                          ArcRing(
                            value: capHours <= 0 ? 0 : usedHours / capHours,
                            size: 104,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  usedHours.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ','),
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  'dari ${capHours.round()} jam',
                                  style: const TextStyle(fontSize: 12, color: GK.muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AccentStat(
                                  label: 'Sisa kapasitas',
                                  value: '${remHours.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')} jam',
                                  color: GK.success,
                                ),
                                const SizedBox(height: 10),
                                AccentStat(
                                  label: 'Sedang dikerjakan',
                                  value: activeProd?.productLabel ?? 'PP Inject 14oz · 5.000',
                                  color: GK.brand,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 24), child: SoftDivider()),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 18),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          MiniMeter(label: '${app.productionTasks.length}', value: 0.60, caption: 'tugas hari ini', color: GK.brand),
                          const MiniMeter(label: '1', value: 0.25, caption: 'telat', color: GK.amberMid),
                          const MiniMeter(label: '2 jam', value: 0.20, caption: 'lembur Sabtu', color: GK.success),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Perlu tindakan ──
            Entrance(
              index: 5,
              child: TitleView('Perlu tindakan', action: '${tasks.length} tugas', onAction: () => widget.onOpenTab(1)),
            ),
            Entrance(
              index: 6,
              child: SizedBox(
                height: 212,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  itemCount: tasks.length,
                  itemBuilder: (context, i) => _TaskCard(task: tasks[i]),
                ),
              ),
            ),

            // ── Tren penjualan ──
            const Entrance(index: 7, child: TitleView('Tren penjualan')),
            Entrance(
              index: 8,
              child: Panel(
                leaf: 48,
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Penjualan harian', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                Text(
                                  _selectedDayIndex == null
                                      ? 'Ketuk grafik untuk lihat per hari'
                                      : '${_selectedDayIndex! + 1} Okt 2026 · Rp ${(_dailySalesJt[_selectedDayIndex!] * 1000000).round() ~/ 1000}.000',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _selectedDayIndex == null ? GK.muted : GK.brand,
                                    fontWeight: _selectedDayIndex == null ? FontWeight.w500 : FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _showSalesTable = !_showSalesTable),
                          icon: Icon(_showSalesTable ? Icons.show_chart_rounded : Icons.table_rows_rounded, size: 18),
                          label: Text(_showSalesTable ? 'Grafik' : 'Tabel', style: const TextStyle(fontSize: 14)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_showSalesTable)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Column(
                          children: [
                            for (final i in [20, 19, 18, 17, 16, 15, 13, 11])
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Row(
                                  children: [
                                    Text('${i + 1} Okt 2026', style: const TextStyle(fontSize: 13, color: GK.muted)),
                                    const Spacer(),
                                    Text(rp((_dailySalesJt[i] * 1000000).round()),
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _DailySalesChart(
                          values: _dailySalesJt,
                          selectedIndex: _selectedDayIndex ?? (_dailySalesJt.length - 1),
                          onSelect: (idx) => setState(() => _selectedDayIndex = idx),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ── Produk terlaris ──
            TitleView(
              'Produk terlaris',
              action: 'Bulan ini',
              onAction: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StokScreen())),
            ),
            Panel(
              leaf: 48,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: const Column(
                children: [
                  _TopProductRow(name: 'PP Inject 12 oz', marginText: 'Margin 21,4%', ratio: 1.0, valueText: '12,4 jt'),
                  _TopProductRow(name: 'PP Inject 16 oz', marginText: 'Margin 19,8%', ratio: 0.58, valueText: '7,2 jt'),
                  _TopProductRow(name: 'Paper Bowl 500ml', marginText: 'Margin 23,1%', ratio: 0.47, valueText: '5,9 jt'),
                  _TopProductRow(
                    name: 'PET 12 oz Datar',
                    marginText: 'Margin 14,5%',
                    ratio: 0.26,
                    valueText: '3,3 jt',
                    warn: true,
                  ),
                ],
              ),
            ),

            // ── Arus kas 4 minggu ke depan ──
            TitleView(
              'Arus kas 4 minggu ke depan',
              action: 'Cashflow',
              onAction: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CashflowScreen())),
            ),
            Panel(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('Piutang masuk vs hutang keluar', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                  const Text('Dari jatuh tempo · angka bawah = selisih', style: TextStyle(fontSize: 12, color: GK.muted)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _LegendDot(color: GK.blue, label: 'Piutang masuk'),
                      const SizedBox(width: 14),
                      _LegendDot(color: GK.brand, label: 'Hutang keluar'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: _CashForecastChart(),
                  ),
                ],
              ),
            ),

            // ── Kesehatan stok ──
            TitleView(
              'Kesehatan stok',
              action: '42 SKU',
              onAction: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StokScreen())),
            ),
            Panel(
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 14,
                      child: Row(
                        children: [
                          Expanded(flex: 36, child: Container(color: GK.success)),
                          const SizedBox(width: 2),
                          Expanded(flex: 4, child: Container(color: GK.amberMid)),
                          const SizedBox(width: 2),
                          Expanded(flex: 2, child: Container(color: GK.brandDeep)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      _StockHealthCount(icon: Icons.check_circle_rounded, color: GK.success, count: '36', label: 'aman'),
                      SizedBox(width: 16),
                      _StockHealthCount(icon: Icons.warning_rounded, color: GK.amberMid, count: '4', label: 'menipis'),
                      SizedBox(width: 16),
                      _StockHealthCount(icon: Icons.error_rounded, color: GK.brandDeep, count: '2', label: 'habis'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const SoftDivider(),
                  const SizedBox(height: 8),
                  _LowStockActionRow(
                    icon: Icons.error_rounded,
                    color: GK.brandDeep,
                    name: 'PET 12 oz Datar',
                    sub: 'Habis · min 1.000',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuatPoScreen())),
                  ),
                  _LowStockActionRow(
                    icon: Icons.warning_rounded,
                    color: GK.amberMid,
                    name: 'PP Inject 12 oz Oval',
                    sub: 'Sisa 900 · min 2.000',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuatPoScreen())),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.value,
    required this.label,
    required this.pill,
    this.onTap,
  });

  final IconData icon;
  final Color iconBg, iconColor;
  final String value, label;
  final Widget pill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          pill,
        ],
      ),
    );
  }
}

class _TopProductRow extends StatelessWidget {
  const _TopProductRow({
    required this.name,
    required this.marginText,
    required this.ratio,
    required this.valueText,
    this.warn = false,
  });

  final String name, marginText, valueText;
  final double ratio;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
              warn
                  ? Pill.amber(marginText, icon: Icons.warning_amber_rounded)
                  : Pill(marginText),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, c) {
              final maxBarW = (c.maxWidth - 64).clamp(40.0, 400.0);
              return Row(
                children: [
                  Container(
                    width: maxBarW * ratio,
                    height: 12,
                    decoration: const BoxDecoration(
                      color: GK.brand,
                      borderRadius: BorderRadius.horizontal(right: Radius.circular(4)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(valueText, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _StockHealthCount extends StatelessWidget {
  const _StockHealthCount({required this.icon, required this.color, required this.count, required this.label});
  final IconData icon;
  final Color color;
  final String count, label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(count, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 13, color: GK.muted)),
      ],
    );
  }
}

class _LowStockActionRow extends StatelessWidget {
  const _LowStockActionRow({
    required this.icon,
    required this.color,
    required this.name,
    required this.sub,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String name, sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              Text(sub, style: const TextStyle(fontSize: 12, color: GK.muted)),
            ],
          ),
        ),
        TextButton(onPressed: onTap, child: const Text('Buat PO')),
      ],
    );
  }
}

/// Grafik garis + area penjualan harian (1 - 21 Okt) persis Main.dc.html.
class _DailySalesChart extends StatelessWidget {
  const _DailySalesChart({required this.values, required this.selectedIndex, required this.onSelect});
  final List<double> values;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 310 / 180,
      child: LayoutBuilder(
        builder: (context, c) {
          void handleTap(Offset pos) {
            const leftPad = 40.0;
            final chartW = c.maxWidth - leftPad - 6;
            if (chartW <= 0) return;
            final rel = ((pos.dx - leftPad) / chartW).clamp(0.0, 1.0);
            final idx = (rel * (values.length - 1)).round();
            onSelect(idx);
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => handleTap(d.localPosition),
            onHorizontalDragUpdate: (d) => handleTap(d.localPosition),
            child: CustomPaint(
              size: Size(c.maxWidth, c.maxHeight),
              painter: _DailySalesPainter(values: values, selectedIndex: selectedIndex),
            ),
          );
        },
      ),
    );
  }
}

class _DailySalesPainter extends CustomPainter {
  _DailySalesPainter({required this.values, required this.selectedIndex});
  final List<double> values;
  final int selectedIndex;

  void _drawText(Canvas canvas, String text, Offset offset,
      {TextAlign align = TextAlign.left, FontWeight weight = FontWeight.w600, Color color = GK.muted}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 11, fontWeight: weight, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.right => offset.dx - tp.width,
      TextAlign.center => offset.dx - tp.width / 2,
      _ => offset.dx,
    };
    tp.paint(canvas, Offset(dx, offset.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 310.0;
    final sy = size.height / 180.0;

    final gridPaint = Paint()
      ..color = const Color(0xFFEDEAE4)
      ..strokeWidth = 1;

    for (final (y, label) in [(158.0, '0'), (83.0, '2,5 jt'), (8.0, '5 jt')]) {
      canvas.drawLine(Offset(40 * sx, y * sy), Offset(310 * sx, y * sy), gridPaint);
      _drawText(canvas, label, Offset(32 * sx, y * sy), align: TextAlign.right);
    }

    _drawText(canvas, '1 Okt', Offset(40 * sx, 171 * sy));
    _drawText(canvas, '11 Okt', Offset(172 * sx, 171 * sy), align: TextAlign.center);
    _drawText(canvas, '21 Okt', Offset(304 * sx, 171 * sy), align: TextAlign.right);

    if (values.isEmpty) return;

    final pts = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = (40 + i * (264 / (values.length - 1))) * sx;
      final y = (158 - (values[i] / 5.0) * 150) * sy;
      pts.add(Offset(x, y));
    }

    final fillPath = Path()..moveTo(pts.first.dx, 158 * sy);
    for (final p in pts) {
      fillPath.lineTo(p.dx, p.dy);
    }
    fillPath
      ..lineTo(pts.last.dx, 158 * sy)
      ..close();

    canvas.drawPath(fillPath, Paint()..color = GK.brand.withValues(alpha: 0.10));

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      linePath.lineTo(pts[i].dx, pts[i].dy);
    }
    canvas.drawPath(
      linePath,
      Paint()
        ..color = GK.brand
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );

    final sel = pts[selectedIndex.clamp(0, pts.length - 1)];
    canvas.drawCircle(sel, 6, Paint()..color = Colors.white);
    canvas.drawCircle(sel, 4, Paint()..color = GK.brand);
  }

  @override
  bool shouldRepaint(covariant _DailySalesPainter old) => old.selectedIndex != selectedIndex;
}

/// Grafik batang arus kas 4 minggu ke depan (Piutang masuk vs Hutang keluar).
class _CashForecastChart extends StatelessWidget {
  const _CashForecastChart();

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 310 / 200,
      child: CustomPaint(
        painter: _CashForecastPainter(),
      ),
    );
  }
}

class _CashForecastPainter extends CustomPainter {
  void _drawText(Canvas canvas, String text, Offset offset,
      {TextAlign align = TextAlign.left, FontWeight weight = FontWeight.w600, Color color = GK.muted}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 11, fontWeight: weight, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.right => offset.dx - tp.width,
      TextAlign.center => offset.dx - tp.width / 2,
      _ => offset.dx,
    };
    tp.paint(canvas, Offset(dx, offset.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 310.0;
    final sy = size.height / 200.0;

    final gridPaint = Paint()
      ..color = const Color(0xFFEDEAE4)
      ..strokeWidth = 1;

    canvas.drawLine(Offset(40 * sx, 6 * sy), Offset(310 * sx, 6 * sy), gridPaint);
    _drawText(canvas, '10 jt', Offset(32 * sx, 8 * sy), align: TextAlign.right);

    canvas.drawLine(Offset(40 * sx, 166 * sy), Offset(310 * sx, 166 * sy), gridPaint);
    _drawText(canvas, '-10 jt', Offset(32 * sx, 168 * sy), align: TextAlign.right);

    canvas.drawLine(
      Offset(40 * sx, 86 * sy),
      Offset(310 * sx, 86 * sy),
      Paint()
        ..color = const Color(0xFFA5A29C)
        ..strokeWidth = 1,
    );
    _drawText(canvas, '0', Offset(32 * sx, 86 * sy), align: TextAlign.right);

    const weeks = [
      (62.75, 44.8, 40.2, 10.4, 73.8, '22 Okt', '+3,7 jt'),
      (130.25, 63.6, 21.4, 22.4, 141.2, '29 Okt', '−125 rb'),
      (197.75, 74.0, 11.0, 16.6, 208.8, '5 Nov', '−700 rb'),
      (265.25, 57.2, 27.8, 6.2, 276.2, '12 Nov', '+2,7 jt'),
    ];

    final inPaint = Paint()..color = GK.blue;
    final outPaint = Paint()..color = GK.brand;

    for (final (x, inY, inH, outH, cx, dateLbl, diffLbl) in weeks) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x * sx, inY * sy, 22 * sx, inH * sy), const Radius.circular(4)),
        inPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x * sx, 87 * sy, 22 * sx, outH * sy), const Radius.circular(4)),
        outPaint,
      );
      _drawText(canvas, dateLbl, Offset(cx * sx, 178 * sy), align: TextAlign.center);
      _drawText(canvas, diffLbl, Offset(cx * sx, 192 * sy), align: TextAlign.center, weight: FontWeight.w800, color: GK.ink);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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

void showPersetujuanSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final pending = app.invoices.where((i) => i.needsOwnerApproval).toList();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Persetujuan Owner', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const Text('Margin < 10%, order di bawah MOQ, atau produksi tanpa DP',
                    style: TextStyle(fontSize: 13, color: GK.muted)),
                const SizedBox(height: 14),
                for (final inv in pending)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel(
                      leaf: 40,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Monogram(inv.initials, size: 42),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(inv.customerName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                    Text(inv.code, style: mono(size: 12, color: GK.brandDeep)),
                                  ],
                                ),
                              ),
                              Text(rp(inv.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Pill.amber(inv.approvalReason ?? 'Perlu persetujuan Owner', icon: Icons.verified_user_outlined),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                                  onPressed: () {
                                    Navigator.of(ctx).pop();
                                    toast(context, '${inv.code} ditolak');
                                  },
                                  child: const Text('Tolak'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                                  onPressed: () {
                                    inv.needsOwnerApproval = false;
                                    inv.stage = InvoiceStage.waitingDp;
                                    app.touch();
                                    setSheet(() {});
                                    toast(context, '${inv.code} disetujui Owner (accOwner)');
                                  },
                                  icon: const Icon(Icons.check_rounded, size: 18),
                                  label: const Text('Setujui'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                Panel(
                  leaf: 40,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Monogram('KS', size: 42, gradient: GK.amberGradient),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Kedai Teh Senja', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                Text('IN/IPL/10/26/0011', style: mono(size: 12, color: GK.brandDeep)),
                              ],
                            ),
                          ),
                          const Pill.amber('Tanpa DP'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text('Izin khusus mulai sablon sebelum DP masuk (Owner-only).',
                          style: TextStyle(fontSize: 13, color: GK.muted)),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            toast(context, 'Produksi tanpa DP diizinkan untuk Kedai Teh Senja');
                          },
                          icon: const Icon(Icons.verified_user_rounded, size: 18),
                          label: const Text('Izinkan produksi tanpa DP'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
