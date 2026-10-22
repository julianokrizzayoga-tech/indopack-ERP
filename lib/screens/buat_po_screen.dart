part of '../main.dart';

class BuatPoScreen extends StatefulWidget {
  const BuatPoScreen({super.key, this.vendor});
  final Vendor? vendor;

  @override
  State<BuatPoScreen> createState() => _BuatPoScreenState();
}

class _BuatPoScreenState extends State<BuatPoScreen> {
  late Vendor _vendor = widget.vendor ?? app.vendors.first;
  late final String _code = app.nextPoCode();
  final _qty = <VendorPrice, int>{};
  late DateTime _eta = _defaultEta();
  bool _tempo = true;
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  DateTime _defaultEta() {
    final lead = _vendor.prices.isEmpty ? 3 : _vendor.prices.map((p) => p.leadDays).reduce((a, b) => a > b ? a : b);
    return DateTime.now().add(Duration(days: lead));
  }

  /// Isi awal: barang pertama sejumlah minimal order supaya layar tidak kosong.
  void _prefill() {
    _qty.clear();
    if (_vendor.prices.isNotEmpty) _qty[_vendor.prices.first] = _vendor.prices.first.minOrderDus * 2;
  }

  void _pickVendor(Vendor v) => setState(() {
        _vendor = v;
        _prefill();
        _eta = _defaultEta();
      });

  Iterable<MapEntry<VendorPrice, int>> get _chosen => _qty.entries.where((e) => e.value > 0);
  int get _dus => _chosen.fold(0, (s, e) => s + e.value);
  int get _total => _chosen.fold(0, (s, e) => s + e.value * 1000 * e.key.pricePcs);
  bool get _belowMin => _chosen.any((e) => e.value < e.key.minOrderDus);

  void _save({required bool send}) {
    if (_chosen.isEmpty) return toast(context, 'Isi jumlah minimal satu barang');
    if (_belowMin) return toast(context, 'Ada barang di bawah minimal order supplier');
    final po = PurchaseOrder(
      code: _code,
      vendor: _vendor,
      created: DateTime.now(),
      stage: send ? PoStage.sent : PoStage.draft,
      tempo: _tempo,
      items: [for (final e in _chosen) PoItem(name: e.key.name, orderedDus: e.value, pricePcs: e.key.pricePcs)],
    );
    app.pos.insert(0, po);
    app.touch();
    Navigator.of(context).pop();
    toast(context, send ? '$_code terkirim ke WhatsApp ${_vendor.name}' : '$_code disimpan sebagai draft');
  }

  @override
  Widget build(BuildContext context) {
    final prices = _vendor.prices;
    return SoftPage(
      title: 'PO baru',
      subtitle: _code,
      leading: const BackBtn(),
      bottomBar: BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total PO', style: TextStyle(fontSize: 12, color: GK.muted)),
                      Text(rp(_total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                Pill.sky('$_dus dus · ${_chosen.length} barang', icon: Icons.inventory_2_outlined),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: () => _save(send: false), child: const Text('Simpan draft'))),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: () => _save(send: true),
                    icon: const Icon(Icons.send_rounded, size: 20),
                    label: const Text('Kirim via WA'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      children: [
        const Entrance(index: 0, child: TitleView('Supplier')),
        Entrance(
          index: 1,
          child: SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: app.vendors.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, i) {
                final v = app.vendors[i];
                final on = v == _vendor;
                return SizedBox(
                  width: 168,
                  child: Panel(
                    leaf: 40,
                    selected: on,
                    onTap: () => _pickVendor(v),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Monogram(v.initials, size: 40),
                          const Spacer(),
                          Icon(on ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                              color: on ? GK.brand : GK.line),
                        ]),
                        const Spacer(),
                        Text(v.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text('Tempo ${v.termDays} hr · ${v.prices.length} barang', style: const TextStyle(fontSize: 12, color: GK.muted)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Entrance(index: 2, child: TitleView('Barang dari ${_vendor.name}', action: '${_chosen.length} dipilih')),
        if (prices.isEmpty)
          const Panel(
            child: Text('Supplier ini belum punya daftar harga. Tambahkan dulu di halaman supplier.',
                style: TextStyle(color: GK.muted)),
          ),
        for (var i = 0; i < prices.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Entrance(index: i + 3, child: _priceCard(prices[i])),
          ),
        const Entrance(index: 6, child: TitleView('Pengiriman & bayar')),
        Entrance(
          index: 7,
          child: Panel(
            leaf: 48,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 24),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _eta,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 90)),
                        helpText: 'Perkiraan barang tiba',
                      );
                      if (d != null) setState(() => _eta = d);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Perkiraan tiba',
                        prefixIcon: Icon(Icons.local_shipping_outlined),
                        suffixIcon: Icon(Icons.expand_more_rounded),
                      ),
                      child: Text(tgl(_eta), style: const TextStyle(fontSize: 16)),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                ChipToggle<bool>(
                  value: _tempo,
                  onChanged: (v) => setState(() => _tempo = v),
                  items: [(true, 'Tempo ${_vendor.termDays} hari'), (false, 'Tunai')],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _note,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Catatan untuk supplier (opsional)', hintText: 'mis. kirim pagi, dus jangan basah'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Entrance(
          index: 8,
          child: Panel(
            gradient: GK.greenGradient,
            glowColor: GK.success,
            leaf: 56,
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle),
                  child: const Icon(Icons.chat_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Saat dikirim, PO dibuka di WhatsApp supplier sebagai pesan siap kirim beserta daftar barang & totalnya.',
                    style: TextStyle(color: Colors.white, fontSize: 13, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _priceCard(VendorPrice p) {
    final q = _qty[p] ?? 0;
    final below = q > 0 && q < p.minOrderDus;
    return Panel(
      leaf: 44,
      selected: q > 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(p.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: rp(p.pricePcs), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: GK.brand)),
                  const TextSpan(text: ' /pcs', style: TextStyle(fontSize: 12, color: GK.muted)),
                ])),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Pill.sky('Min. ${p.minOrderDus} dus', icon: Icons.inventory_2_outlined),
            Pill.sky('Kirim ${p.leadDays} hari', icon: Icons.local_shipping_outlined),
            Pill.gray('Harga ${tglPendek(p.updated)}'),
          ]),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Counter(
                  label: 'Jumlah (dus)',
                  value: q,
                  max: 999,
                  onChanged: (v) => setState(() => _qty[p] = v),
                ),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${angka(q * 1000)} pcs', style: const TextStyle(fontSize: 12, color: GK.muted)),
                  Text(rp(q * 1000 * p.pricePcs), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ],
              ),
            ],
          ),
          if (below) ...[
            const SizedBox(height: 10),
            Row(children: [
              const Icon(Icons.warning_amber_rounded, size: 18, color: GK.amber),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Minimal order ${p.minOrderDus} dus untuk supplier ini.',
                    style: const TextStyle(fontSize: 12, color: GK.amber, fontWeight: FontWeight.w700)),
              ),
              TextButton(onPressed: () => setState(() => _qty[p] = p.minOrderDus), child: Text('Jadikan ${p.minOrderDus}')),
            ]),
          ],
        ],
      ),
    );
  }
}
