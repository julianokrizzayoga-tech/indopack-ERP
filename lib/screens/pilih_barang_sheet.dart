part of '../main.dart';

Future<StockItem?> showPilihBarang(BuildContext context) {
  return showModalBottomSheet<StockItem>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    builder: (_) => const _PilihBarangSheet(),
  );
}

class _PilihBarangSheet extends StatefulWidget {
  const _PilihBarangSheet();

  @override
  State<_PilihBarangSheet> createState() => _PilihBarangSheetState();
}

class _PilihBarangSheetState extends State<_PilihBarangSheet> {
  final _q = TextEditingController();
  String _material = 'Semua';

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<StockItem> get _results {
    final terms = _q.text.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    return app.stock.where((s) {
      if (_material != 'Semua' && s.material != _material) return false;
      final hay = '${s.code} ${s.name} ${s.material} ${s.color} ${s.size} ${s.size.replaceAll(' ', '')}'.toLowerCase();
      return terms.every(hay.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    final materials = ['Semua', ...{for (final s in app.stock) s.material}];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Row(
            children: [
              const Expanded(child: Text('Pilih dari stok', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
              IconButton(tooltip: 'Tutup', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(38), boxShadow: GK.shadow),
                  child: TextField(
                    controller: _q,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Kode, nama, ukuran, warna',
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(38), borderSide: BorderSide.none),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(38), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(38), borderSide: const BorderSide(color: GK.brand, width: 2)),
                      suffixIcon: _q.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Hapus pencarian',
                              icon: const Icon(Icons.cancel_rounded, color: GK.muted),
                              onPressed: () => setState(_q.clear),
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
          ),
          const SizedBox(height: 16),
          ChipToggle<String>(
            value: _material,
            onChanged: (v) => setState(() => _material = v),
            items: [for (final m in materials) (m, m)],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
            child: Text(
              '${results.length} barang${_q.text.isEmpty ? ' di gudang' : ' cocok untuk "${_q.text}"'}',
              style: const TextStyle(fontSize: 13, color: GK.muted, fontWeight: FontWeight.w600),
            ),
          ),
          if (results.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('Tidak ketemu. Coba ketik kode, bahan, atau ukurannya saja.',
                  textAlign: TextAlign.center, style: TextStyle(color: GK.muted)),
            ),
          for (var i = 0; i < results.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Entrance(index: i, child: _StockTile(item: results[i])),
            ),
        ],
      ),
    );
  }
}

class _StockTile extends StatelessWidget {
  const _StockTile({required this.item});
  final StockItem item;

  @override
  Widget build(BuildContext context) {
    final empty = item.stock == 0;
    final low = !empty && item.stock < 1000;
    final color = empty ? GK.brand : (low ? GK.amberMid : GK.success);
    final textColor = empty ? GK.brand : (low ? GK.amber : GK.success);
    final label = empty ? 'Habis' : (low ? 'Menipis · ${angka(item.stock)}' : 'Stok ${angka(item.stock)}');

    return Opacity(
      opacity: empty ? 0.55 : 1,
      child: Panel(
        leaf: 40,
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        onTap: empty ? null : () => Navigator.of(context).pop(item),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CodeTag(item.code),
                  const SizedBox(height: 8),
                  Text(item.name.toUpperCase(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('${item.material} · ${item.color} · ${item.size}', style: const TextStyle(fontSize: 13, color: GK.muted)),
                  const SizedBox(height: 10),
                  Row(children: [
                    SizedBox(
                      width: 72,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (item.stock / 20000).clamp(0.0, 1.0).toDouble(),
                          minHeight: 4,
                          backgroundColor: color.withValues(alpha: 0.18),
                          color: color,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: textColor)),
                  ]),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(rp(item.price), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const Text('/pcs', style: TextStyle(fontSize: 12, color: GK.muted)),
                const SizedBox(height: 12),
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: empty ? null : GK.redGradient,
                    color: empty ? GK.line : null,
                  ),
                  child: Icon(empty ? Icons.block_rounded : Icons.add_rounded, color: empty ? GK.muted : Colors.white),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
