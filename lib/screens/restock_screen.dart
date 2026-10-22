part of '../main.dart';

class RestockScreen extends StatefulWidget {
  const RestockScreen({super.key});

  @override
  State<RestockScreen> createState() => _RestockScreenState();
}

class _RestockScreenState extends State<RestockScreen> {
  PoStage? _filter;
  String _q = '';

  void _showComparePrices(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            const Text('Perbandingan Harga Supplier', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const Text('Harga per pcs & lead time pengiriman', style: TextStyle(fontSize: 13, color: GK.muted)),
            const SizedBox(height: 12),
            for (final v in app.vendors)
              for (final p in v.prices)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    child: Row(
                      children: [
                        Monogram(v.initials, size: 40),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('${v.name} · Min. ${p.minOrderDus} dus · Lead ${p.leadDays} hr',
                                  style: const TextStyle(fontSize: 12, color: GK.muted)),
                            ],
                          ),
                        ),
                        Text('${rp(p.pricePcs)}/pcs', style: const TextStyle(fontWeight: FontWeight.w800, color: GK.brand)),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final active = app.pos.where((p) => p.stage != PoStage.invoiced).toList();
        int count(PoStage s) => active.where((p) => p.stage == s).length;
        final q = _q.toLowerCase();
        final shown = active
            .where((p) => _filter == null || p.stage == _filter)
            .where((p) => q.isEmpty || '${p.code} ${p.vendor.name}'.toLowerCase().contains(q))
            .toList();

        return SoftPage(
          title: 'Restock',
          subtitle: 'Purchase order & barang masuk',
          leading: Navigator.canPop(context) ? const BackBtn() : null,
          bottomInset: 130,
          actions: [
            IconButton(
              tooltip: 'Bandingkan harga supplier',
              icon: const Icon(Icons.compare_arrows_rounded),
              onPressed: () => _showComparePrices(context),
            ),
            IconButton(
              tooltip: 'Riwayat PO',
              icon: const Icon(Icons.history_rounded),
              onPressed: () => _showHistory(context),
            ),
          ],
          children: [
            Entrance(index: 0, child: _SearchBar(onChanged: (v) => setState(() => _q = v))),
            const SizedBox(height: 18),
            Entrance(
              index: 1,
              child: ChipToggle<PoStage?>(
                value: _filter,
                onChanged: (v) => setState(() => _filter = v),
                items: [
                  (null, 'Semua ${active.length}'),
                  (PoStage.draft, 'Draft ${count(PoStage.draft)}'),
                  (PoStage.sent, 'Di vendor ${count(PoStage.sent)}'),
                  (PoStage.received, 'Menunggu faktur ${count(PoStage.received)}'),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (shown.isEmpty)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Text('Tidak ada PO yang cocok.', textAlign: TextAlign.center, style: TextStyle(color: GK.muted)),
              ),
            for (var i = 0; i < shown.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Entrance(index: i + 2, child: _PoCard(po: shown[i])),
              ),
          ],
        );
      },
    );
  }

  void _showHistory(BuildContext context) {
    final done = app.pos.where((p) => p.stage == PoStage.invoiced).toList();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            const Text('Riwayat PO', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            for (final p in done)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Row(
                    children: [
                      Monogram(p.vendor.initials, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.code, style: mono(size: 12, color: GK.brandDeep)),
                            Text(p.vendor.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                      Text(rp(p.payable), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bar cari bergaya kapsul + tombol bulat merah.
class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.onChanged});
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(38), boxShadow: GK.shadow),
            child: TextField(
              onChanged: onChanged,
              decoration: InputDecoration(
                hintText: 'Cari nomor PO atau supplier',
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(38), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(38), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(38),
                  borderSide: const BorderSide(color: GK.brand, width: 2),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: GK.redGradient, boxShadow: GK.glow(GK.brand)),
          child: const Icon(Icons.search_rounded, color: Colors.white),
        ),
      ],
    );
  }
}

class _PoCard extends StatelessWidget {
  const _PoCard({required this.po});
  final PurchaseOrder po;

  @override
  Widget build(BuildContext context) {
    final isReceived = po.stage == PoStage.received;
    return Panel(
      leaf: 48,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 4, 0),
            child: Row(
              children: [
                Monogram(po.vendor.initials, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(po.vendor.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(po.code, style: mono(size: 12, color: GK.brandDeep)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Opsi PO',
                  icon: const Icon(Icons.more_vert_rounded, color: GK.muted),
                  onSelected: (v) => toast(context, '$v · ${po.code}'),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'Ubah PO', child: Text('Ubah PO')),
                    PopupMenuItem(value: 'Kirim ulang via WA', child: Text('Kirim ulang via WA')),
                    PopupMenuItem(value: 'Batalkan PO', child: Text('Batalkan PO')),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              Pill.gray('${po.items.length} barang · ${po.totalDus} dus', icon: Icons.inventory_2_outlined),
              if (po.extraCost > 0)
                Pill.gray('Ongkir pabrik ${rp(po.extraCost)}', icon: Icons.local_shipping_outlined)
              else
                Pill.gray('Dibuat ${tglPendek(po.created)}', icon: Icons.event_outlined),
              if (po.leadDaysLabel != null)
                Pill.gray(po.leadDaysLabel!, icon: Icons.schedule_rounded),
            ]),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(12, 18, 12, 16), child: StageTrack(po.stage)),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 24), child: SoftDivider()),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: AccentStat(
                    label: isReceived ? 'Nilai diterima' : 'Total PO',
                    value: rp(isReceived ? po.receivedTotal : po.orderTotal),
                    note: po.stage.waiting,
                    color: switch (po.stage) {
                      PoStage.draft => GK.success,
                      PoStage.sent => GK.brand,
                      _ => GK.amberMid,
                    },
                  ),
                ),
                const SizedBox(width: 8),
                _action(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(BuildContext context) {
    final style = FilledButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 16));
    switch (po.stage) {
      case PoStage.draft:
        return FilledButton.icon(
          style: style,
          onPressed: () {
            po.stage = PoStage.sent;
            app.touch();
            toast(context, '${po.code} terkirim ke ${po.vendor.name}');
          },
          icon: const Icon(Icons.chat_outlined, size: 18),
          label: const Text('Kirim WA'),
        );
      case PoStage.sent:
        return FilledButton(
          style: style,
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TerimaBarangScreen(po: po))),
          child: const Text('Terima'),
        );
      case PoStage.received:
        return FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: GK.amberMid,
            minimumSize: const Size(0, 46),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LengkapiFakturScreen(po: po))),
          child: const Text('Isi faktur'),
        );
      case PoStage.invoiced:
        return const Pill('Selesai', icon: Icons.check_rounded);
    }
  }
}
