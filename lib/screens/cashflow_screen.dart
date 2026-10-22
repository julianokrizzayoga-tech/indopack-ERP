part of '../main.dart';

class CashflowScreen extends StatefulWidget {
  const CashflowScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<CashflowScreen> createState() => _CashflowScreenState();
}

class _CashflowScreenState extends State<CashflowScreen> {
  late int _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final overduePo = app.pos.where((p) => p.stage == PoStage.invoiced && !p.paid).firstOrNull ?? app.pos.last;
        final rec = app.receivables.first;

        return SoftPage(
          title: 'Cashflow',
          subtitle: 'Buku kas · Hutang Piutang',
          leading: Navigator.canPop(context) ? const BackBtn() : null,
          actions: [
            IconButton(
              tooltip: 'Ekspor buku kas Excel',
              onPressed: () => toast(context, 'Buku kas diekspor ke format Excel Akuntan (.xlsx)'),
              icon: const Icon(Icons.download_rounded),
            ),
          ],
          children: [
            Entrance(
              index: 0,
              child: ChipToggle<int>(
                value: _tab,
                onChanged: (v) => setState(() => _tab = v),
                items: const [
                  (0, 'Buku Kas'),
                  (1, 'Hutang Piutang'),
                  (2, 'Laba Rugi'),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ── Kartu Hero Saldo Kas (Gelap) ──
            Entrance(
              index: 1,
              child: Panel(
                leaf: 68,
                gradient: GK.inkGradient,
                glowColor: GK.ink,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Saldo kas · semua rekening', style: TextStyle(color: Color(0xFFD3D1CC), fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(
                      rp(app.cashBalance),
                      style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1),
                    ),
                    Container(height: 1, color: const Color(0x33FFFFFF), margin: const EdgeInsets.only(top: 14, bottom: 12)),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.south_west_rounded, size: 16, color: Color(0xFF9FE3C6)),
                                  SizedBox(width: 4),
                                  Text('Masuk Okt', style: TextStyle(color: Color(0xFF9FE3C6), fontSize: 12, fontWeight: FontWeight.w700)),
                                ],
                              ),
                              Text(rpRingkas(app.cashInMonth),
                                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.north_east_rounded, size: 16, color: Color(0xFFFFB4B0)),
                                  SizedBox(width: 4),
                                  Text('Keluar Okt', style: TextStyle(color: Color(0xFFFFB4B0), fontSize: 12, fontWeight: FontWeight.w700)),
                                ],
                              ),
                              Text(rpRingkas(app.cashOutMonth),
                                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            if (_tab == 0 || _tab == 1) ...[
              if (_tab == 0) ...[
                // ── Hari ini ──
                Entrance(
                  index: 2,
                  child: TitleView(
                    'Hari ini',
                    action: 'Catat kas',
                    onAction: () => showCatatKasDialog(context),
                  ),
                ),
                Entrance(
                  index: 3,
                  child: Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        for (var i = 0; i < app.cashEntries.length; i++) ...[
                          if (i > 0) const SoftDivider(),
                          _CashTxRow(entry: app.cashEntries[i]),
                        ],
                      ],
                    ),
                  ),
                ),
              ],

              // ── Hutang jatuh tempo ──
              Entrance(
                index: 4,
                child: TitleView(
                  'Hutang jatuh tempo',
                  action: '3 supplier',
                  onAction: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const UtangScreen())),
                ),
              ),
              Entrance(
                index: 5,
                child: Panel(
                  leaf: 48,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Monogram(overduePo.vendor.initials, size: 44),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(overduePo.vendor.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                Text(overduePo.invoiceNo ?? overduePo.code, style: mono(size: 12, color: GK.brandDeep)),
                              ],
                            ),
                          ),
                          const Pill.brand('Lewat 4 hari', icon: Icons.error_rounded),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Sisa hutang', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
                                Text(rp(overduePo.payable), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 16)),
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BayarUtangScreen(po: overduePo))),
                            child: const Text('Bayar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // ── Piutang customer ──
              Entrance(
                index: 6,
                child: TitleView(
                  'Piutang customer',
                  action: 'Umur piutang',
                  onAction: () => toast(context, 'Menampilkan analisis umur piutang (0–30, 31–60, >60 hari)'),
                ),
              ),
              Entrance(
                index: 7,
                child: Panel(
                  leaf: 48,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Monogram(rec.initials, size: 44, gradient: GK.amberGradient),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(rec.customerName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                Text(rec.termLabel, style: const TextStyle(fontSize: 12, color: GK.muted)),
                              ],
                            ),
                          ),
                          Pill.amber('${(rec.paidRatio * 100).round()}% dibayar'),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: rec.paidRatio,
                          minHeight: 6,
                          backgroundColor: GK.amberMid.withValues(alpha: 0.18),
                          color: GK.amberMid,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Sisa piutang', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
                                Text(rp(rec.remaining), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 16)),
                            onPressed: () => toast(context, 'Pengingat tagihan dikirim ke WhatsApp ${rec.customerName}'),
                            icon: const Icon(Icons.chat_outlined, size: 18),
                            label: const Text('Ingatkan WA'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (_tab == 1) ...[
                const TitleView('Hutang jasa sablon & fee marketing'),
                Panel(
                  leaf: 40,
                  child: Column(
                    children: [
                      const KV('HTG-SABLON-PRD118 (Iqbal)', 'Rp 70.420', icon: Icons.precision_manufacturing_outlined),
                      const KV('HTG-FEE-IN0010 (Muslim 6%)', 'Rp 144.000', icon: Icons.campaign_outlined),
                      const KV('HTG-LEBIH (Kredit customer)', 'Rp 0', icon: Icons.card_giftcard_outlined),
                    ],
                  ),
                ),
              ],
            ] else ...[
              // ── Tab 2: Laba Rugi & Jurnal Akuntansi ──
              const TitleView('Laporan Laba Rugi · Oktober 2026'),
              const Panel(
                leaf: 48,
                child: Column(
                  children: [
                    KV('4100 · Penjualan (diakui saat kirim SJ)', 'Rp 32.665.000', strong: true),
                    KV('5100 · HPP Barang & Bahan (FIFO)', '-Rp 24.650.000'),
                    KV('5200 · Biaya Jasa Sablon (Iqbal)', '-Rp 1.207.500'),
                    SoftDivider(),
                    KV('Laba Kotor', 'Rp 6.807.500', strong: true, valueColor: GK.success),
                    KV('6100 · Komisi Marketing (Muslim)', '-Rp 980.000'),
                    KV('6200 · Ongkir Pesanan & Operasional', '-Rp 640.000'),
                    KV('6300 · Penyusutan Aset & Screen', '-Rp 185.000'),
                    SoftDivider(),
                    KV('Laba Bersih Operasional', 'Rp 5.002.500', strong: true, valueColor: GK.brand),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: GK.muted),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Setoran modal & dividen investor (Andre) dicatat di Ekuitas dan tidak masuk perhitungan Laba Rugi.',
                      style: TextStyle(fontSize: 12, color: GK.muted),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _CashTxRow extends StatelessWidget {
  const _CashTxRow({required this.entry});
  final CashEntry entry;

  @override
  Widget build(BuildContext context) {
    final iconBg = entry.isIn ? GK.successSoft : GK.brandSoft;
    final iconColor = entry.isIn ? GK.success : GK.brand;
    final iconData = entry.isShipping
        ? Icons.local_shipping_outlined
        : (entry.isIn ? Icons.south_west_rounded : Icons.north_east_rounded);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
            child: Icon(iconData, size: 20, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 12, color: GK.muted),
                    children: [
                      TextSpan(text: entry.subtitle),
                      if (entry.codeRef != null) ...[
                        const TextSpan(text: ' · '),
                        TextSpan(text: entry.codeRef, style: mono(size: 12, color: GK.brandDeep)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${entry.isIn ? '+' : '−'}${angka(entry.amount)}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: entry.isIn ? GK.success : GK.ink,
            ),
          ),
        ],
      ),
    );
  }
}

void showCatatKasDialog(BuildContext context) {
  final titleCtrl = TextEditingController();
  final amountCtrl = TextEditingController();
  var isIn = false;
  showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Catat kas masuk / keluar'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ChipToggle<bool>(
              value: isIn,
              onChanged: (v) => setDialog(() => isIn = v),
              items: const [(false, 'Kas Keluar'), (true, 'Kas Masuk')],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Keterangan', hintText: 'mis. Makan/bensin Iqbal, Setoran modal'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Nominal', prefixText: 'Rp '),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
          FilledButton(
            onPressed: () {
              final amt = parseAngka(amountCtrl.text);
              if (titleCtrl.text.trim().isEmpty || amt <= 0) return;
              app.addCashEntry(
                CashEntry(
                  title: titleCtrl.text.trim(),
                  subtitle: 'Rekening Utama · Hari ini',
                  amount: amt,
                  isIn: isIn,
                ),
              );
              Navigator.of(ctx).pop();
              toast(context, 'Transaksi kas ${rp(amt)} tersimpan & dijurnal');
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}
