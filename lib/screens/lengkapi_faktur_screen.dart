part of '../main.dart';

class LengkapiFakturScreen extends StatefulWidget {
  const LengkapiFakturScreen({super.key, required this.po});
  final PurchaseOrder po;

  @override
  State<LengkapiFakturScreen> createState() => _LengkapiFakturScreenState();
}

class _LengkapiFakturScreenState extends State<LengkapiFakturScreen> {
  final _noCtrl = TextEditingController();
  final _extraCtrl = TextEditingController(text: '0');
  final _discCtrl = TextEditingController(text: '0');
  DateTime _date = DateTime.now();
  bool _tried = false;

  @override
  void dispose() {
    _noCtrl.dispose();
    _extraCtrl.dispose();
    _discCtrl.dispose();
    super.dispose();
  }

  int get _total => widget.po.receivedTotal + parseAngka(_extraCtrl.text) - parseAngka(_discCtrl.text);
  DateTime get _due => _date.add(Duration(days: widget.po.vendor.termDays));

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      helpText: 'Tanggal di faktur supplier',
    );
    if (d != null) setState(() => _date = d);
  }

  void _save() {
    setState(() => _tried = true);
    if (_noCtrl.text.trim().isEmpty) return;
    widget.po
      ..invoiceNo = _noCtrl.text.trim()
      ..invoiceDate = _date
      ..extraCost = parseAngka(_extraCtrl.text)
      ..discount = parseAngka(_discCtrl.text)
      ..stage = PoStage.invoiced;
    app.touch();
    Navigator.of(context).pop();
    toast(context, 'Faktur tersimpan · jatuh tempo ${tgl(_due)}');
  }

  @override
  Widget build(BuildContext context) {
    final po = widget.po;
    final noError = _tried && _noCtrl.text.trim().isEmpty;
    final term = po.vendor.termDays;
    return SoftPage(
      title: 'Lengkapi faktur',
      subtitle: '${po.code} · ${po.vendor.name}',
      leading: const BackBtn(),
      bottomBar: BottomBar(
        child: Row(
          children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal'))),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: FilledButton(onPressed: _save, child: const Text('Simpan faktur'))),
          ],
        ),
      ),
      children: [
        Entrance(
          index: 0,
          child: Panel(
            leaf: 56,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Monogram(po.vendor.initials, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(po.vendor.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          Text('Barang diterima ${po.receivedAt == null ? '-' : tgl(po.receivedAt!)}',
                              style: const TextStyle(fontSize: 12, color: GK.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const DashedLine(),
                const SizedBox(height: 6),
                for (final it in po.items) KV('${it.acceptedDus} dus · ${it.name}', rp(it.acceptedValue)),
                const SizedBox(height: 6),
                const DashedLine(),
                const SizedBox(height: 4),
                KV('Nilai barang', rp(po.receivedTotal), strong: true),
              ],
            ),
          ),
        ),
        const Entrance(index: 1, child: TitleView('Data dari faktur supplier')),
        Entrance(
          index: 2,
          child: Panel(
            child: Column(
              children: [
                TextField(
                  controller: _noCtrl,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Nomor faktur',
                    hintText: 'mis. INV-PJ/2610/118',
                    prefixIcon: const Icon(Icons.tag_rounded),
                    errorText: noError ? 'Nomor faktur wajib diisi' : null,
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _pickDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Tanggal faktur',
                      prefixIcon: Icon(Icons.event_rounded),
                      suffixIcon: Icon(Icons.expand_more_rounded),
                    ),
                    child: Text(tgl(_date), style: const TextStyle(fontSize: 16)),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _extraCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'Ongkir / biaya', prefixText: 'Rp '),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _discCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'Diskon', prefixText: 'Rp '),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Entrance(
          index: 3,
          child: Panel(
            gradient: const LinearGradient(colors: [GK.ink, Color(0xFF4A4741)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            glowColor: GK.ink,
            leaf: 68,
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total utang', style: TextStyle(color: Color(0xFFD3D1CC), fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(rp(_total), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      Row(children: [
                        const Icon(Icons.event_available_rounded, color: Color(0xFFF5C77E), size: 18),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text('Jatuh tempo ${tgl(_due)}',
                              style: const TextStyle(color: Color(0xFFF5C77E), fontWeight: FontWeight.w700, fontSize: 13)),
                        ),
                      ]),
                    ],
                  ),
                ),
                ArcRing(
                  value: 1,
                  size: 84,
                  stroke: 8,
                  color: const Color(0xFFF5C77E),
                  track: const Color(0x33FFFFFF),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('$term', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                    const Text('hari', style: TextStyle(color: Color(0xFFD3D1CC), fontSize: 11)),
                  ]),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: GK.muted),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Kalau harga per pcs di faktur beda dari PO, modal barang yang masih di gudang ikut dikoreksi otomatis.',
                style: TextStyle(fontSize: 13, color: GK.muted, height: 1.45),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
