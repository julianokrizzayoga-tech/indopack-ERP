part of '../main.dart';

class StokScreen extends StatefulWidget {
  const StokScreen({super.key});

  @override
  State<StokScreen> createState() => _StokScreenState();
}

class _StokScreenState extends State<StokScreen> {
  String _filter = 'Semua';
  String _q = '';

  void _showOpnameSheet(BuildContext context) {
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
              const Text('Stok Opname Bulanan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const Text('Cek fisik gudang & bahan produksi (cat/tinta sablon)', style: TextStyle(fontSize: 13, color: GK.muted)),
              const SizedBox(height: 14),
              const Panel(
                leaf: 40,
                child: Column(
                  children: [
                    KV('Jadwal rutin', 'Setiap tanggal 25'),
                    KV('Opname terakhir', '25 Sep 2026 · Sesuai'),
                    KV('Selisih cat sablon', 'Dibukukan otomatis ke HPP (PEMAKAIAN_PRODUKSI)'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    toast(context, 'Sesi Stok Opname (OPNAME_SESI) dimulai');
                  },
                  icon: const Icon(Icons.fact_check_rounded),
                  label: const Text('Mulai sesi opname'),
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
    final q = _q.toLowerCase();
    final shown = app.stock.where((s) {
      if (_filter == 'Cup' && s.isLid) return false;
      if (_filter == 'Tutup' && !s.isLid) return false;
      if (_filter == 'Menipis' && s.stock >= s.minStock) return false;
      if (q.isEmpty) return true;
      return '${s.code} ${s.name} ${s.material} ${s.size}'.toLowerCase().contains(q);
    }).toList();

    return SoftPage(
      title: 'Stok',
      subtitle: '42 SKU · nilai Rp 48,6 jt (FIFO)',
      leading: Navigator.canPop(context) ? const BackBtn() : null,
      actions: [
        IconButton(
          tooltip: 'Stok opname',
          onPressed: () => _showOpnameSheet(context),
          icon: const Icon(Icons.fact_check_outlined),
        ),
      ],
      children: [
        Entrance(
          index: 0,
          child: Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(38), boxShadow: GK.shadow),
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v),
                    decoration: InputDecoration(
                      hintText: 'Cari nama atau kode barang',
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
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => toast(context, 'Pemindai kode barang siap'),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: GK.redGradient, boxShadow: GK.glow(GK.brand)),
                  child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Entrance(
          index: 1,
          child: ChipToggle<String>(
            value: _filter,
            onChanged: (v) => setState(() => _filter = v),
            items: const [
              ('Semua', 'Semua'),
              ('Cup', 'Cup'),
              ('Tutup', 'Tutup'),
              ('Menipis', 'Menipis 6'),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < shown.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Entrance(
              index: i + 2,
              child: _StokSkuCard(item: shown[i]),
            ),
          ),
      ],
    );
  }
}

class _StokSkuCard extends StatelessWidget {
  const _StokSkuCard({required this.item});
  final StockItem item;

  @override
  Widget build(BuildContext context) {
    final isEmpty = item.stock == 0;
    final isLow = !isEmpty && item.stock < item.minStock;
    final fillRatio = isEmpty ? 0.0 : (item.stock / 20000).clamp(0.18, 0.85);
    final fillColor = isEmpty ? Colors.transparent : (isLow ? GK.amberMid : GK.success);

    final Widget badge = isEmpty
        ? const Pill.brand('Habis', icon: Icons.error_rounded)
        : (isLow
            ? const Pill.amber('Menipis', icon: Icons.warning_amber_rounded)
            : (item.isLid
                ? const Pill.gray('Tutup')
                : const Pill('Aman', icon: Icons.check_circle_rounded)));

    final (c2Val, c2Lab) = item.inPo > 0 ? (angka(item.inPo), 'di PO') : (angka(item.reserved), 'dipesan');
    final (c3Val, c3Lab) = (isEmpty || isLow) ? (angka(item.available), 'min ${angka(item.minStock)}') : (angka(item.available), 'tersedia');

    return Panel(
      leaf: 48,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Gelas vertikal 44x96 ala Stok.dc.html
          Container(
            width: 44,
            height: 96,
            decoration: BoxDecoration(
              color: GK.ground,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: GK.line, width: 3),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: FractionallySizedBox(
                  heightFactor: fillRatio,
                  widthFactor: 1,
                  child: Container(color: fillColor.withValues(alpha: 0.78)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(item.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 8),
                    badge,
                  ],
                ),
                const SizedBox(height: 4),
                CodeTag(item.code),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _KvBox(value: angka(item.stock), label: 'fisik')),
                    const SizedBox(width: 8),
                    Expanded(child: _KvBox(value: c2Val, label: c2Lab)),
                    const SizedBox(width: 8),
                    Expanded(child: _KvBox(value: c3Val, label: c3Lab)),
                  ],
                ),
                if (item.suggestedPoDus > 0 && isLow) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuatPoScreen())),
                      icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                      label: Text('Buat PO · saran ${item.suggestedPoDus} dus'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KvBox extends StatelessWidget {
  const _KvBox({required this.value, required this.label});
  final String value, label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: GK.ground, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(fontSize: 11, color: GK.muted, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
