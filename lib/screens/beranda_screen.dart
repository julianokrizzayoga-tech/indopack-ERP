part of '../main.dart';

const _hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.onOpenTab});
  final ValueChanged<int> onOpenTab;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _range = 'Bulan ini';
  bool _showSalesTable = false;
  bool _showSalesVsBuyTable = false;
  bool _showCashTable = false;
  int? _selectedDayIndex;
  int? _selectedWeekGroup;

  static const _ranges = [
    ('7 hari', '7 hari'),
    ('30 hari', '30 hari'),
    ('Bulan ini', 'Bulan ini'),
    ('3 bulan', '3 bulan'),
  ];

  // Data 21 hari Oktober persis dari GudangKu Pine Ledger.html (#lineviz)
  static const _dailyOctSales = <int>[
    2375000,
    2565000,
    1245000,
    495000,
    1580000,
    1500000,
    1475000,
    2110000,
    2120000,
    1595000,
    660000,
    2095000,
    1620000,
    2090000,
    1830000,
    1595000,
    1125000,
    475000,
    1350000,
    1155000,
    1610000,
  ];

  static const _weeklySalesVsBuy = <(String, int, int, String, String)>[
    ('Mg 1', 11235000, 2510000, '11,2 jt', '2,5 jt'),
    ('Mg 2', 12290000, 9590000, '12,3 jt', '9,6 jt'),
    ('Mg 3', 9140000, 7835000, '9,1 jt', '7,8 jt'),
  ];

  static const _sparkProfit = <Offset>[
    Offset(2.0, 3.0),
    Offset(7.6, 21.5),
    Offset(13.2, 12.8),
    Offset(18.8, 10.3),
    Offset(24.4, 12.1),
    Offset(30.0, 16.1),
    Offset(35.6, 8.9),
    Offset(41.2, 10.2),
    Offset(46.8, 22.3),
    Offset(52.4, 15.9),
    Offset(58.0, 23.0),
  ];

  static const _sparkBuy = <Offset>[
    Offset(2.0, 12.6),
    Offset(7.6, 23.0),
    Offset(13.2, 23.0),
    Offset(18.8, 23.0),
    Offset(24.4, 23.0),
    Offset(30.0, 3.0),
    Offset(35.6, 3.2),
    Offset(41.2, 23.0),
    Offset(46.8, 23.0),
    Offset(52.4, 9.0),
    Offset(58.0, 4.5),
  ];

  static const _topProducts = <(String, String, double, String, bool)>[
    ('PP Inject 12 oz', 'Margin 21,4%', 1.000, '12,4 jt', false),
    ('PP Inject 16 oz', 'Margin 19,8%', 0.579, '7,2 jt', false),
    ('Paper Bowl 500ml', 'Margin 23,1%', 0.474, '5,9 jt', false),
    ('PP Inject 12 oz Oval', 'Margin 18,2%', 0.316, '3,9 jt', false),
    ('PET 12 oz Datar', 'Margin 14,5%', 0.263, '3,3 jt', true),
  ];

  static const _cashWeeks = <(String, double, double, String, String, String, bool)>[
    ('21 Okt', 5.15, 1.40, '5,2 jt', '1,4 jt', '+3,7 jt', true),
    ('28 Okt', 2.80, 2.90, '2,8 jt', '2,9 jt', '−125 rb', false),
    ('4 Nov', 1.50, 2.20, '1,5 jt', '2,2 jt', '−700 rb', false),
    ('11 Nov', 3.60, 0.90, '3,6 jt', '900 rb', '+2,7 jt', true),
  ];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final now = DateTime.now();
        final scale = switch (_range) {
          '7 hari' => 0.32,
          '30 hari' => 1.28,
          '3 bulan' => 3.45,
          _ => 1.0,
        };
        final omset = (32665000 * scale).round();
        final invCount = (23 * scale).round();
        final watch = app.stock.firstWhere((s) => s.stock > 0 && s.stock < 1000, orElse: () => app.stock.first);

        final tasks = <_Task>[
          for (final p in app.pos.where((p) => p.stage == PoStage.sent))
            _Task(
              Icons.inventory_rounded,
              'Terima barang',
              p.vendor.name,
              rpRingkas(p.orderTotal),
              GK.redGradient,
              GK.brand,
              () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TerimaBarangScreen(po: p))),
            ),
          for (final p in app.pos.where((p) => p.stage == PoStage.received))
            _Task(
              Icons.receipt_rounded,
              'Isi faktur',
              p.vendor.name,
              rpRingkas(p.receivedTotal),
              GK.amberGradient,
              GK.amberMid,
              () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LengkapiFakturScreen(po: p))),
            ),
          for (final p in app.pos.where((p) => p.stage == PoStage.draft))
            _Task(
              Icons.send_rounded,
              'Kirim PO',
              p.vendor.name,
              rpRingkas(p.orderTotal),
              GK.greenGradient,
              GK.success,
              () {
                p.stage = PoStage.sent;
                app.touch();
                toast(context, '${p.code} terkirim ke ${p.vendor.name}');
              },
            ),
          if (app.invoices.any((i) => i.needsOwnerApproval))
            _Task(
              Icons.verified_user_rounded,
              'Perlu ACC',
              '${app.invoices.where((i) => i.needsOwnerApproval).length} diskon khusus',
              'Rp 1,8 jt',
              GK.redGradient,
              GK.brand,
              () => showPersetujuanSheet(context),
            ),
        ];

        final sched = app.workDays.first;
        final usedHours = sched.usedHours;
        final ratioProd = (usedHours / sched.capacityHours).clamp(0.0, 1.0);

        return SoftPage(
          title: 'Dashboard',
          subtitle: '${_hari[now.weekday - 1]}, ${tgl(now)}',
          bottomInset: 130,
          actions: [
            IconButton(
              tooltip: 'Notifikasi, ${tasks.length} tugas',
              onPressed: () => showPersetujuanSheet(context),
              icon: Badge(
                isLabelVisible: tasks.isNotEmpty,
                label: Text('${tasks.length}'),
                backgroundColor: GK.brand,
                child: const Icon(Icons.notifications_none_rounded),
              ),
            ),
          ],
          children: [
            // 1. Chip rentang waktu + info data contoh
            Entrance(
              index: 0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ChipToggle<String>(
                    value: _range,
                    onChanged: (v) => setState(() => _range = v),
                    items: _ranges,
                  ),
                  const SizedBox(height: 8),
                  const Row(
                    children: [
                      Icon(Icons.science_outlined, size: 14, color: GK.muted),
                      SizedBox(width: 4),
                      Text(
                        'Data contoh · semua kartu ikut rentang ini',
                        style: TextStyle(fontSize: 12, color: GK.muted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 2. Hero Card Penjualan (persis GudangKu Pine Ledger.html)
            Entrance(
              index: 1,
              child: Panel(
                gradient: GK.redGradient,
                leaf: 68,
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                onTap: () => widget.onOpenTab(1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Penjualan · $_range',
                      style: const TextStyle(color: GK.onBrand, fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rp(omset),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.trending_down_rounded, size: 16, color: GK.brand),
                              SizedBox(width: 4),
                              Text('−3,8%', style: TextStyle(color: GK.brand, fontWeight: FontWeight.w800, fontSize: 13)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text('vs 21 hari sebelumnya', style: TextStyle(color: GK.onBrand, fontSize: 12)),
                      ],
                    ),
                    Container(
                      height: 1,
                      color: const Color(0x33FFFFFF),
                      margin: const EdgeInsets.fromLTRB(0, 16, 0, 12),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('$invCount', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                              const Text('invoice', style: TextStyle(color: GK.onBrand, fontSize: 12)),
                            ],
                          ),
                        ),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Rp 1,4 jt', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                              Text('rata-rata', style: TextStyle(color: GK.onBrand, fontSize: 12)),
                            ],
                          ),
                        ),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('20,8%', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                              Text('margin kotor', style: TextStyle(color: GK.onBrand, fontSize: 12)),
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

            // 3. Grid 2x2 KPI dengan Mini Sparkline (persis GudangKu Pine Ledger.html)
            Entrance(
              index: 2,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _DashboardStatCard(
                          icon: Icons.savings_rounded,
                          iconBg: const Color(0x1F047857),
                          iconColor: GK.success,
                          sparkPoints: _sparkProfit,
                          sparkColor: GK.success,
                          value: rpRingkas((6800000 * scale).round()),
                          label: 'Laba kotor',
                          deltaText: '1,2%',
                          deltaColor: GK.brand,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const CashflowScreen(initialTab: 2)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _DashboardStatCard(
                          icon: Icons.shopping_cart_rounded,
                          iconBg: const Color(0x1F2A78D6),
                          iconColor: GK.blue,
                          sparkPoints: _sparkBuy,
                          sparkColor: GK.blue,
                          value: rpRingkas((19900000 * scale).round()),
                          label: 'Pembelian',
                          deltaText: '9,3%',
                          deltaColor: GK.muted,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const RestockScreen()),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _DashboardStatCard(
                          icon: Icons.call_received_rounded,
                          iconBg: const Color(0x1FB45309),
                          iconColor: GK.amberMid,
                          value: 'Rp 5,2 jt',
                          label: 'Piutang customer',
                          badge: const Pill.amber('1 belum lunas', icon: Icons.schedule_rounded),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const CashflowScreen(initialTab: 1)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _DashboardStatCard(
                          icon: Icons.call_made_rounded,
                          iconBg: const Color(0x1FB61722),
                          iconColor: GK.brand,
                          value: 'Rp 3,3 jt',
                          label: 'Utang supplier',
                          badge: const Pill.brand('1 lewat tempo', icon: Icons.error_rounded),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const UtangScreen()),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 4. Tren Penjualan: Penjualan Harian (Line + Area chart) & Penjualan vs Pembelian (Grouped Bar chart)
            const Entrance(index: 3, child: TitleView('Tren penjualan')),
            Entrance(
              index: 4,
              child: Panel(
                leaf: 48,
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Penjualan harian', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                Text('Ketuk atau geser grafik untuk lihat per hari',
                                    style: TextStyle(fontSize: 12, color: GK.muted)),
                              ],
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _showSalesTable = !_showSalesTable),
                          icon: Icon(_showSalesTable ? Icons.show_chart_rounded : Icons.table_rows_rounded, size: 18),
                          label: Text(_showSalesTable ? 'Grafik' : 'Tabel'),
                        ),
                      ],
                    ),
                    if (_showSalesTable)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, right: 8),
                        child: _PineTable(
                          headers: const ['Periode', 'Penjualan'],
                          rows: const [
                            ['Mg 1', 'Rp 11.235.000'],
                            ['Mg 2', 'Rp 12.290.000'],
                            ['Mg 3', 'Rp 9.140.000'],
                          ],
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(top: 12, right: 8),
                        child: _DailyLineChart(
                          values: _dailyOctSales,
                          selectedIndex: _selectedDayIndex,
                          onSelect: (idx) => setState(() => _selectedDayIndex = idx),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Entrance(
              index: 5,
              child: Panel(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Penjualan vs pembelian', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                Text('Rupiah, per minggu', style: TextStyle(fontSize: 12, color: GK.muted)),
                              ],
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _showSalesVsBuyTable = !_showSalesVsBuyTable),
                          icon: Icon(_showSalesVsBuyTable ? Icons.show_chart_rounded : Icons.table_rows_rounded, size: 18),
                          label: Text(_showSalesVsBuyTable ? 'Grafik' : 'Tabel'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Row(
                      children: [
                        _LegendSwatch(color: GK.brand, label: 'Penjualan'),
                        SizedBox(width: 14),
                        _LegendSwatch(color: GK.blue, label: 'Pembelian'),
                      ],
                    ),
                    if (_showSalesVsBuyTable)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, right: 8),
                        child: _PineTable(
                          headers: const ['Periode', 'Jual', 'Beli'],
                          rows: [
                            for (final w in _weeklySalesVsBuy) [w.$1, w.$4, w.$5],
                          ],
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(top: 12, right: 8),
                        child: _SalesVsPurchaseBarChart(
                          groups: _weeklySalesVsBuy,
                          selectedIndex: _selectedWeekGroup,
                          onSelect: (idx) => setState(() => _selectedWeekGroup = _selectedWeekGroup == idx ? null : idx),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // 5. Produk terlaris
            Entrance(
              index: 6,
              child: TitleView(
                'Produk terlaris',
                action: 'Bulan ini',
                onAction: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StokScreen())),
              ),
            ),
            Entrance(
              index: 7,
              child: Panel(
                leaf: 48,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  children: [
                    for (final p in _topProducts)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(p.$1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                ),
                                p.$5
                                    ? Pill.amber(p.$2, icon: Icons.warning_amber_rounded)
                                    : Pill(p.$2),
                              ],
                            ),
                            const SizedBox(height: 6),
                            LayoutBuilder(
                              builder: (context, c) {
                                final maxBarW = (c.maxWidth - 56).clamp(20.0, c.maxWidth);
                                return Row(
                                  children: [
                                    Container(
                                      width: (maxBarW * p.$3).clamp(4.0, maxBarW),
                                      height: 12,
                                      decoration: const BoxDecoration(
                                        color: GK.brand,
                                        borderRadius: BorderRadius.horizontal(right: Radius.circular(4)),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(p.$4, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // 6. Arus kas 4 minggu ke depan
            const Entrance(index: 8, child: TitleView('Arus kas 4 minggu ke depan')),
            Entrance(
              index: 8,
              child: Panel(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Piutang masuk vs utang keluar',
                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                Text('Dari jatuh tempo invoice & faktur · angka bawah = selisih',
                                    style: TextStyle(fontSize: 12, color: GK.muted)),
                              ],
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _showCashTable = !_showCashTable),
                          icon: Icon(_showCashTable ? Icons.show_chart_rounded : Icons.table_rows_rounded, size: 18),
                          label: Text(_showCashTable ? 'Grafik' : 'Tabel'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Row(
                      children: [
                        _LegendSwatch(color: GK.blue, label: 'Piutang masuk'),
                        SizedBox(width: 14),
                        _LegendSwatch(color: GK.brand, label: 'Utang keluar'),
                      ],
                    ),
                    if (_showCashTable)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, right: 8),
                        child: _PineTable(
                          headers: const ['Minggu', 'Masuk', 'Keluar', 'Selisih'],
                          rows: [
                            for (final w in _cashWeeks) [w.$1, w.$4, w.$5, w.$6],
                          ],
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(top: 12, right: 8),
                        child: _CashForecastDivergingChart(weeks: _cashWeeks),
                      ),
                  ],
                ),
              ),
            ),

            // 7. Kesehatan stok (5 SKU) + WaveGlass
            Entrance(
              index: 8,
              child: TitleView(
                'Kesehatan stok',
                action: '${app.stock.length} SKU',
                onAction: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StokScreen())),
              ),
            ),
            Entrance(
              index: 8,
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        height: 14,
                        child: Row(
                          children: [
                            Expanded(flex: 3, child: Container(color: GK.success)),
                            const SizedBox(width: 2),
                            Expanded(flex: 1, child: Container(color: GK.amberMid)),
                            const SizedBox(width: 2),
                            Expanded(flex: 1, child: Container(color: GK.brandDeep)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        _StockStatDot(icon: Icons.check_circle_rounded, color: GK.success, count: '3', label: 'aman'),
                        _StockStatDot(icon: Icons.warning_rounded, color: GK.amberMid, count: '1', label: 'menipis'),
                        _StockStatDot(icon: Icons.error_rounded, color: GK.brandDeep, count: '1', label: 'habis'),
                      ],
                    ),
                    const Padding(padding: EdgeInsets.only(top: 12, bottom: 4), child: SoftDivider()),
                    Row(
                      children: [
                        const Icon(Icons.error_rounded, size: 18, color: GK.brandDeep),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('PET 12 oz Datar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                              Text('Habis', style: TextStyle(fontSize: 12, color: GK.muted)),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const BuatPoScreen()),
                          ),
                          child: const Text('Buat PO'),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        const Icon(Icons.warning_rounded, size: 18, color: GK.amberMid),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(watch.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                              Text('Sisa ${angka(watch.stock)} pcs', style: const TextStyle(fontSize: 12, color: GK.muted)),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(builder: (_) => const BuatPoScreen()),
                          ),
                          child: const Text('Buat PO'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // 8. Perlu tindakan (kartu tugas gradien dengan halo + ikon bulat melayang)
            Entrance(
              index: 8,
              child: TitleView(
                'Perlu tindakan',
                action: '${tasks.length} tugas',
                onAction: () => showPersetujuanSheet(context),
              ),
            ),
            Entrance(
              index: 8,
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

            // 9. Kapasitas Produksi Hari Ini (Main.dc.html)
            Entrance(
              index: 8,
              child: TitleView(
                'Produksi hari ini',
                action: 'Antrian',
                onAction: () => widget.onOpenTab(2),
              ),
            ),
            Entrance(
              index: 8,
              child: Panel(
                leaf: 68,
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                onTap: () => widget.onOpenTab(2),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              AccentStat(
                                label: 'Jam terpakai',
                                value: '${usedHours.toStringAsFixed(1)} / ${sched.capacityHours.toStringAsFixed(1)} jam',
                                note: 'Sisa ${(sched.capacityHours - usedHours).clamp(0, 24).toStringAsFixed(1)} jam kapasitas',
                                icon: Icons.precision_manufacturing_rounded,
                              ),
                              const SizedBox(height: 14),
                              AccentStat(
                                label: 'Antrian sablon',
                                value: '${app.productionTasks.length} SPK aktif',
                                note: 'Iqbal · Rp 35/pcs',
                                color: GK.amberMid,
                                icon: Icons.format_paint_rounded,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        ArcRing(
                          value: ratioProd,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('${(ratioProd * 100).round()}%',
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: GK.brand)),
                              const Text('kapasitas',
                                  style: TextStyle(fontSize: 11, color: GK.muted, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: SoftDivider()),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        MiniMeter(label: '1,5 jam', value: 0.35, caption: 'Buat screen', color: GK.sky),
                        MiniMeter(label: '5,0 jam', value: 0.72, caption: 'Cetak cup'),
                        MiniMeter(label: '14.200', value: 0.85, caption: 'Target pcs', color: GK.success),
                      ],
                    ),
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

class _DashboardStatCard extends StatelessWidget {
  const _DashboardStatCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.value,
    required this.label,
    this.sparkPoints,
    this.sparkColor,
    this.deltaText,
    this.deltaColor,
    this.badge,
    this.onTap,
  });

  final IconData icon;
  final Color iconBg, iconColor;
  final List<Offset>? sparkPoints;
  final Color? sparkColor;
  final String value, label;
  final String? deltaText;
  final Color? deltaColor;
  final Widget? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 36,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: iconColor, size: 20),
                ),
                if (sparkPoints != null && sparkColor != null)
                  SizedBox(
                    width: 60,
                    height: 26,
                    child: CustomPaint(
                      painter: _MiniSparkPainter(points: sparkPoints!, dotColor: sparkColor!),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          if (deltaText != null) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.arrow_downward_rounded, size: 14, color: deltaColor ?? GK.brand),
                const SizedBox(width: 2),
                Text(
                  deltaText!,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: deltaColor ?? GK.brand),
                ),
              ],
            ),
          ],
          if (badge != null) ...[
            const SizedBox(height: 8),
            badge!,
          ],
        ],
      ),
    );
  }
}

class _MiniSparkPainter extends CustomPainter {
  const _MiniSparkPainter({required this.points, required this.dotColor});
  final List<Offset> points;
  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFC9C5BD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final last = points.last;
    canvas.drawCircle(last, 4.5, Paint()..color = Colors.white);
    canvas.drawCircle(last, 3.5, Paint()..color = dotColor);
  }

  @override
  bool shouldRepaint(covariant _MiniSparkPainter oldDelegate) => false;
}

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _StockStatDot extends StatelessWidget {
  const _StockStatDot({required this.icon, required this.color, required this.count, required this.label});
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
        Text(count, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: GK.muted, fontSize: 13)),
      ],
    );
  }
}

class _PineTable extends StatelessWidget {
  const _PineTable({required this.headers, required this.rows});
  final List<String> headers;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              for (var i = 0; i < headers.length; i++)
                Expanded(
                  child: Text(
                    headers[i],
                    textAlign: i == 0 ? TextAlign.left : TextAlign.right,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: GK.muted),
                  ),
                ),
            ],
          ),
        ),
        for (final r in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFFEDEAE4))),
            ),
            child: Row(
              children: [
                for (var i = 0; i < r.length; i++)
                  Expanded(
                    child: Text(
                      r[i],
                      textAlign: i == 0 ? TextAlign.left : TextAlign.right,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: i == 0 ? FontWeight.w600 : FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DailyLineChart extends StatelessWidget {
  const _DailyLineChart({required this.values, required this.selectedIndex, required this.onSelect});
  final List<int> values;
  final int? selectedIndex;
  final ValueChanged<int?> onSelect;

  void _pick(Offset localPos, double width) {
    const left = 40.0;
    final chartW = width - left - 6;
    if (chartW <= 0) return;
    final raw = ((localPos.dx - left) / chartW * (values.length - 1)).round();
    final idx = raw.clamp(0, values.length - 1);
    onSelect(idx);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        const h = 180.0;
        final idx = selectedIndex;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _pick(d.localPosition, w),
          onHorizontalDragUpdate: (d) => _pick(d.localPosition, w),
          child: SizedBox(
            width: w,
            height: h,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                CustomPaint(
                  size: Size(w, h),
                  painter: _DailyLinePainter(values: values, selectedIndex: idx),
                ),
                if (idx != null)
                  Positioned(
                    top: -4,
                    left: ((40.0 + idx / (values.length - 1) * (w - 46.0)) - 70.0).clamp(0.0, w - 150.0),
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                        decoration: BoxDecoration(
                          color: GK.ink,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [BoxShadow(color: Color(0x332C2C2A), offset: Offset(0, 4), blurRadius: 10)],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${idx + 1} Okt 2026', style: const TextStyle(color: Color(0xFFD3D1CC), fontSize: 11)),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(width: 10, height: 2.5, color: const Color(0xFFFF8A8F)),
                                const SizedBox(width: 6),
                                Text(rp(values[idx]),
                                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
                                const SizedBox(width: 6),
                                const Text('Penjualan', style: TextStyle(color: Color(0xFFD3D1CC), fontSize: 11)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DailyLinePainter extends CustomPainter {
  const _DailyLinePainter({required this.values, required this.selectedIndex});
  final List<int> values;
  final int? selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 40.0;
    const top = 8.0;
    const chartH = 150.0;
    const maxY = 5000000.0;
    final chartW = size.width - left - 6.0;

    final gridPaint = Paint()
      ..color = const Color(0xFFEDEAE4)
      ..strokeWidth = 1;

    // 3 garis grid horizontal: 0, 2,5 jt, 5 jt
    for (final (yVal, label) in [(0.0, '0'), (2500000.0, '2,5 jt'), (5000000.0, '5 jt')]) {
      final y = top + (1 - yVal / maxY) * chartH;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(left - 8 - tp.width, y - tp.height / 2));
    }

    // Label X-axis: 1 Okt, 11 Okt, 21 Okt
    for (final (i, label, align) in [(0, '1 Okt', 0.0), (10, '11 Okt', 0.5), (20, '21 Okt', 1.0)]) {
      final x = left + (i / (values.length - 1)) * chartW;
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width * align, top + chartH + 6));
    }

    final pts = <Offset>[
      for (var i = 0; i < values.length; i++)
        Offset(
          left + (i / (values.length - 1)) * chartW,
          top + (1 - (values[i] / maxY).clamp(0.0, 1.0)) * chartH,
        ),
    ];

    final areaPath = Path()..moveTo(pts.first.dx, top + chartH);
    for (final p in pts) {
      areaPath.lineTo(p.dx, p.dy);
    }
    areaPath
      ..lineTo(pts.last.dx, top + chartH)
      ..close();

    canvas.drawPath(areaPath, Paint()..color = GK.brand.withValues(alpha: 0.10));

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
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final activeIdx = selectedIndex ?? (values.length - 1);
    final activePt = pts[activeIdx];
    if (selectedIndex != null) {
      canvas.drawLine(
        Offset(activePt.dx, top),
        Offset(activePt.dx, top + chartH),
        Paint()
          ..color = const Color(0x592C2C2A)
          ..strokeWidth = 1,
      );
    }
    canvas.drawCircle(activePt, 6, Paint()..color = Colors.white);
    canvas.drawCircle(activePt, 4, Paint()..color = GK.brand);
  }

  @override
  bool shouldRepaint(covariant _DailyLinePainter oldDelegate) => oldDelegate.selectedIndex != selectedIndex;
}

class _SalesVsPurchaseBarChart extends StatelessWidget {
  const _SalesVsPurchaseBarChart({required this.groups, required this.selectedIndex, required this.onSelect});
  final List<(String, int, int, String, String)> groups;
  final int? selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        const h = 190.0;
        final idx = selectedIndex;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            const left = 40.0;
            final groupW = (w - left) / groups.length;
            if (d.localPosition.dx < left) return;
            final gIdx = ((d.localPosition.dx - left) / groupW).floor().clamp(0, groups.length - 1);
            onSelect(gIdx);
          },
          child: SizedBox(
            width: w,
            height: h,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                CustomPaint(
                  size: Size(w, h),
                  painter: _SalesVsPurchasePainter(groups: groups, selectedIndex: idx),
                ),
                if (idx != null)
                  Positioned(
                    top: -6,
                    left: (40.0 + (idx + 0.5) * ((w - 40.0) / groups.length) - 80.0).clamp(0.0, w - 170.0),
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                        decoration: BoxDecoration(
                          color: GK.ink,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: const [BoxShadow(color: Color(0x332C2C2A), offset: Offset(0, 4), blurRadius: 10)],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(groups[idx].$1, style: const TextStyle(color: Color(0xFFD3D1CC), fontSize: 11)),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(width: 10, height: 2.5, color: const Color(0xFFFF8A8F)),
                                const SizedBox(width: 6),
                                Text(rp(groups[idx].$2),
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                                const SizedBox(width: 6),
                                const Text('Penjualan', style: TextStyle(color: Color(0xFFD3D1CC), fontSize: 11)),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(width: 10, height: 2.5, color: const Color(0xFF84B8F5)),
                                const SizedBox(width: 6),
                                Text(rp(groups[idx].$3),
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                                const SizedBox(width: 6),
                                const Text('Pembelian', style: TextStyle(color: Color(0xFFD3D1CC), fontSize: 11)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SalesVsPurchasePainter extends CustomPainter {
  const _SalesVsPurchasePainter({required this.groups, required this.selectedIndex});
  final List<(String, int, int, String, String)> groups;
  final int? selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 40.0;
    const top = 18.0;
    const bottom = 168.0;
    const chartH = bottom - top;
    const maxY = 20000000.0;

    final gridPaint = Paint()
      ..color = const Color(0xFFEDEAE4)
      ..strokeWidth = 1;

    for (final (yVal, label) in [(0.0, '0'), (10000000.0, '10 jt'), (20000000.0, '20 jt')]) {
      final y = top + (1 - yVal / maxY) * chartH;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(left - 8 - tp.width, y - tp.height / 2));
    }

    final groupW = (size.width - left) / groups.length;
    for (var i = 0; i < groups.length; i++) {
      final g = groups[i];
      final dimmed = selectedIndex != null && selectedIndex != i;
      final alpha = dimmed ? 0.35 : 1.0;
      final centerX = left + (i + 0.5) * groupW;

      final hA = (g.$2 / maxY).clamp(0.0, 1.0) * chartH;
      final hB = (g.$3 / maxY).clamp(0.0, 1.0) * chartH;

      final rectA = RRect.fromRectAndCorners(
        Rect.fromLTWH(centerX - 25, bottom - hA, 24, hA),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      final rectB = RRect.fromRectAndCorners(
        Rect.fromLTWH(centerX + 1, bottom - hB, 24, hB),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );

      canvas.drawRRect(rectA, Paint()..color = GK.brand.withValues(alpha: alpha));
      canvas.drawRRect(rectB, Paint()..color = GK.blue.withValues(alpha: alpha));

      if (i == 1) {
        final topTp = TextPainter(
          text: const TextSpan(
            text: '12,3 jt',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GK.ink),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        topTp.paint(canvas, Offset(centerX - 13 - topTp.width / 2, bottom - hA - topTp.height - 4));
      }

      final tp = TextPainter(
        text: TextSpan(
          text: g.$1,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(centerX - tp.width / 2, bottom + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _SalesVsPurchasePainter oldDelegate) => oldDelegate.selectedIndex != selectedIndex;
}

class _CashForecastDivergingChart extends StatelessWidget {
  const _CashForecastDivergingChart({required this.weeks});
  final List<(String, double, double, String, String, String, bool)> weeks;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 200,
      width: double.infinity,
      child: CustomPaint(
        painter: _CashForecastDivergingPainter(weeks: weeks),
      ),
    );
  }
}

class _CashForecastDivergingPainter extends CustomPainter {
  const _CashForecastDivergingPainter({required this.weeks});
  final List<(String, double, double, String, String, String, bool)> weeks;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 40.0;
    const topY = 6.0;
    const midY = 86.0;
    const botY = 166.0;
    const halfH = 80.0;
    const maxM = 10.0;

    final gridPaint = Paint()
      ..color = const Color(0xFFEDEAE4)
      ..strokeWidth = 1;

    for (final (y, label) in [(topY, '10 jt'), (midY, '0'), (botY, '-10 jt')]) {
      canvas.drawLine(Offset(left, y), Offset(size.width, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(left - 8 - tp.width, y - tp.height / 2));
    }

    canvas.drawLine(
      Offset(left, midY),
      Offset(size.width, midY),
      Paint()
        ..color = const Color(0xFFA5A29C)
        ..strokeWidth = 1,
    );

    final colW = (size.width - left) / weeks.length;
    for (var i = 0; i < weeks.length; i++) {
      final w = weeks[i];
      final cx = left + (i + 0.5) * colW;
      final inH = (w.$2 / maxM).clamp(0.0, 1.0) * halfH;
      final outH = (w.$3 / maxM).clamp(0.0, 1.0) * halfH;

      final inRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - 11, midY - 1 - inH, 22, inH),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
      );
      final outRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - 11, midY + 1, 22, outH),
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      );

      canvas.drawRRect(inRect, Paint()..color = GK.blue);
      canvas.drawRRect(outRect, Paint()..color = GK.brand);

      final wkTp = TextPainter(
        text: TextSpan(
          text: w.$1,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      wkTp.paint(canvas, Offset(cx - wkTp.width / 2, botY + 4));

      final diffTp = TextPainter(
        text: TextSpan(
          text: w.$6,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GK.ink),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      diffTp.paint(canvas, Offset(cx - diffTp.width / 2, botY + 18));
    }
  }

  @override
  bool shouldRepaint(covariant _CashForecastDivergingPainter oldDelegate) => false;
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
                  Text(
                    task.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.3),
                  ),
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

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ],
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
        final list = app.invoices.where((i) => i.needsOwnerApproval).toList();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Persetujuan Owner (ACC)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                const Text(
                  'Order di bawah target margin 20% atau diskon khusus memerlukan ACC Owner.',
                  style: TextStyle(fontSize: 13, color: GK.muted),
                ),
                const SizedBox(height: 14),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text('Semua pengajuan sudah di-ACC.', style: TextStyle(color: GK.muted))),
                  ),
                for (final inv in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel(
                      leaf: 40,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(inv.customerName,
                                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                    Text('${inv.code} · ${inv.approvalReason ?? '${angka(inv.qtyPcs)} pcs'}',
                                        style: const TextStyle(fontSize: 12, color: GK.muted)),
                                  ],
                                ),
                              ),
                              Pill.amber('Margin ${persen(inv.marginPct)}'),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Text(rp(inv.total),
                                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: GK.brand)),
                              ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(minimumSize: const Size(80, 42)),
                                onPressed: () {
                                  inv.needsOwnerApproval = false;
                                  app.touch();
                                  setSheet(() {});
                                  toast(context, '${inv.code} ditolak');
                                },
                                child: const Text('Tolak'),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(minimumSize: const Size(96, 42)),
                                onPressed: () {
                                  inv.needsOwnerApproval = false;
                                  app.touch();
                                  setSheet(() {});
                                  toast(context, '${inv.code} disetujui Owner');
                                },
                                icon: const Icon(Icons.check_rounded, size: 18),
                                label: const Text('ACC'),
                              ),
                            ],
                          ),
                        ],
                      ),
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
