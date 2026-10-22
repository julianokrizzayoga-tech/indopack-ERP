part of '../main.dart';

enum Termin { tunai, dp, tempo7, tempo14 }

extension TerminX on Termin {
  String get label => switch (this) {
        Termin.tunai => 'Tunai',
        Termin.dp => 'DP 50%',
        Termin.tempo7 => 'Tempo 7 hari',
        Termin.tempo14 => 'Tempo 14 hari',
      };
}

class BuatInvoiceScreen extends StatefulWidget {
  const BuatInvoiceScreen({super.key});

  @override
  State<BuatInvoiceScreen> createState() => _BuatInvoiceScreenState();
}

class _BuatInvoiceScreenState extends State<BuatInvoiceScreen> {
  static const invNo = 'INV/IPL/10/26/0012';

  int _step = 1; // Langsung di langkah 2 Barang seperti preview GudangKu Pine Ledger.html, bisa klik ke 1 Customer atau 3 Bayar
  Customer? _customer = app.customers.first;
  String _customerQuery = '';

  final _lines = <InvoiceLine>[
    InvoiceLine(
      item: app.stock[0],
      qty: 3000,
      price: 1300,
      useLid: true,
      lid: app.lids[0],
      lidPrice: 150,
      lidQty: 3000,
      isNewLogo: false,
    )..sablon.add('Hitam'),
    InvoiceLine(item: app.stock[4], qty: 1000, price: 1200),
  ];

  Termin _termin = Termin.dp;
  final _dpCtrl = TextEditingController(text: '2.775.000');
  bool _dpEdited = false;
  DateTime _deadline = DateTime(2026, 10, 25);
  bool _dpPaid = true;
  bool _transfer = true;
  bool _proofAttached = true;
  final _discCtrl = TextEditingController(text: '0');
  final _noteCtrl = TextEditingController();
  final _notes = <String, bool>{
    'Pengerjaan dimulai setelah DP dikonfirmasi.': true,
    'Pengerjaan selesai dalam 3–4 hari kerja.': true,
    'Sisa tagihan dibayar setelah barang diterima.': true,
  };

  @override
  void dispose() {
    _dpCtrl.dispose();
    _discCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  int get _subtotal => _lines.fold(0, (s, l) => s + l.total);
  int get _cost => _lines.fold(0, (s, l) => s + l.cost);
  int get _discount => parseAngka(_discCtrl.text);
  int get _total => (_subtotal - _discount) < 0 ? 0 : _subtotal - _discount;
  double get _margin => _total == 0 ? 0 : (_total - _cost) / _total;
  int get _dp => _termin == Termin.dp ? parseAngka(_dpCtrl.text) : 0;
  double get _totalHours => _lines.fold(0.0, (s, l) => s + l.totalHours);

  void _syncDp() {
    if (!_dpEdited) _dpCtrl.text = angka((_total / 2).round());
  }

  Future<void> _addItem() async {
    final item = await showPilihBarang(context);
    if (item == null) return;
    setState(() {
      _lines.add(
        InvoiceLine(
          item: item,
          qty: item.available < 1000 ? item.available : 1000,
          price: item.price,
          lid: item.lidFits ? app.lids.first : null,
          lidPrice: item.lidFits ? app.lids.first.price : 0,
          lidQty: item.available < 1000 ? item.available : 1000,
        ),
      );
      _syncDp();
    });
  }

  void _next() {
    if (_step == 0 && _customer == null) return toast(context, 'Pilih customer dulu');
    if (_step == 1) {
      if (_lines.isEmpty) return toast(context, 'Tambahkan minimal satu barang');
      if (_lines.any((l) => l.overStock)) return toast(context, 'Ada jumlah yang melebihi stok');
      _syncDp();
    }
    if (_step < 2) {
      setState(() => _step++);
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    if (_termin == Termin.dp && _dpPaid && _transfer && !_proofAttached) {
      toast(context, 'Transfer wajib lampirkan foto bukti');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: GK.greenGradient),
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 36),
        ),
        title: const Text('Invoice tersimpan'),
        content: Text(
          '$invNo untuk ${_customer!.business} senilai ${rp(_total)} siap dicetak.',
          textAlign: TextAlign.center,
        ),
        actions: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Selesai'))],
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final content = switch (_step) {
      0 => _customerStep(),
      1 => _itemsStep(),
      _ => _payStep(),
    };
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: SoftPage(
        title: 'Invoice baru',
        subtitle: invNo,
        leading: const BackBtn(),
        actions: [TextButton(onPressed: () => toast(context, 'Draft $invNo disimpan'), child: const Text('Draft'))],
        bottomBar: _bottomBar(),
        children: [
          _StepPills(current: _step, onTap: (i) => setState(() => _step = i)),
          const SizedBox(height: 4),
          KeyedSubtree(
            key: ValueKey(_step),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: content),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar() => BottomBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total invoice', style: TextStyle(fontSize: 12, color: GK.muted)),
                      Text(rp(_total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                    ],
                  ),
                ),
                _MarginPill(_margin),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (_step > 0) ...[
                  Expanded(child: OutlinedButton(onPressed: () => setState(() => _step--), child: const Text('Kembali'))),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _next,
                    child: Text(switch (_step) {
                      0 => 'Lanjut ke barang',
                      1 => 'Lanjut ke pembayaran',
                      _ => 'Konfirmasi & cetak',
                    }),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  // ───────────── Langkah 1: Customer ─────────────
  List<Widget> _customerStep() {
    final q = _customerQuery.toLowerCase();
    final list = app.customers
        .where((c) => q.isEmpty || '${c.name} ${c.business} ${c.branch}'.toLowerCase().contains(q))
        .toList();
    return [
      const SizedBox(height: 14),
      Entrance(
        index: 0,
        child: Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(38), boxShadow: GK.shadow),
          child: TextField(
            onChanged: (v) => setState(() => _customerQuery = v),
            decoration: InputDecoration(
              hintText: 'Cari nama, usaha, atau cabang',
              fillColor: Colors.white,
              prefixIcon: const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.search_rounded)),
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
      const Entrance(index: 1, child: TitleView('Customer')),
      for (var i = 0; i < list.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Entrance(
            index: i + 2,
            child: Panel(
              leaf: 40,
              selected: _customer == list[i],
              onTap: () => setState(() => _customer = list[i]),
              child: Row(
                children: [
                  Monogram(
                    list[i].business.split(' ').take(2).map((w) => w[0]).join(),
                    size: 48,
                    gradient: GK.skyGradient,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(list[i].business, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        Text(list[i].name, style: const TextStyle(fontSize: 13)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            Pill.gray(list[i].branch, icon: Icons.place_outlined),
                            list[i].termDays == 0 ? const Pill.gray('Tunai') : Pill.sky('Tempo ${list[i].termDays} hari'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      _customer == list[i] ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      color: _customer == list[i] ? GK.brand : GK.line,
                      size: 26,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      OutlinedButton.icon(
        onPressed: () => toast(context, 'Tambah customer baru'),
        icon: const Icon(Icons.person_add_alt_rounded),
        label: const Text('Customer baru'),
      ),
    ];
  }

  // ───────────── Langkah 2: Barang & sablon ─────────────
  List<Widget> _itemsStep() {
    return [
      const SizedBox(height: 14),
      if (_customer != null)
        Entrance(
          index: 0,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
            child: Row(
              children: [
                const Icon(Icons.storefront_rounded, color: GK.brand),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_customer!.business} · ${_customer!.branch}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Riwayat: Sablon ${_customer!.defaultColors.join(', ')} · ${_customer!.logoFile}',
                        style: const TextStyle(fontSize: 11, color: GK.muted),
                      ),
                    ],
                  ),
                ),
                TextButton(onPressed: () => setState(() => _step = 0), child: const Text('Ganti')),
              ],
            ),
          ),
        ),
      Entrance(index: 1, child: TitleView('Barang · ${_lines.length}')),
      for (var i = 0; i < _lines.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Entrance(
            index: i + 2,
            child: _LineCard(
              key: ObjectKey(_lines[i]),
              line: _lines[i],
              onChanged: () => setState(_syncDp),
              onRemove: () => setState(() {
                _lines.removeAt(i);
                _syncDp();
              }),
            ),
          ),
        ),
      if (_lines.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('Belum ada barang. Tambah dari stok gudang.',
              textAlign: TextAlign.center, style: TextStyle(color: GK.muted)),
        ),
      OutlinedButton.icon(
        onPressed: _addItem,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah barang dari stok'),
      ),
    ];
  }

  // ───────────── Langkah 3: Bayar & catatan ─────────────
  List<Widget> _payStep() {
    final remaining = _total - _dp;
    return [
      const Entrance(index: 0, child: TitleView('Termin pembayaran')),
      Entrance(
        index: 1,
        child: ChipToggle<Termin>(
          value: _termin,
          onChanged: (t) => setState(() {
            _termin = t;
            _syncDp();
          }),
          items: [for (final t in Termin.values) (t, t.label)],
        ),
      ),
      if (_termin == Termin.dp) ...[
        const SizedBox(height: 14),
        Entrance(
          index: 2,
          child: Panel(
            leaf: 48,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 24),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _dpCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() => _dpEdited = true),
                          decoration: const InputDecoration(labelText: 'DP disepakati', prefixText: 'Rp '),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: _deadline,
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                              helpText: 'Deadline kirim',
                            );
                            if (d != null) setState(() => _deadline = d);
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(labelText: 'Deadline kirim'),
                            child: Text(tglPendek(_deadline), style: const TextStyle(fontSize: 16)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const Text('DP 50% dan deadline +4 hari terisi otomatis, bisa diubah.',
                    style: TextStyle(fontSize: 12, color: GK.muted)),
                const SizedBox(height: 10),
                const SoftDivider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('DP sudah diterima', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  value: _dpPaid,
                  onChanged: (v) => setState(() => _dpPaid = v),
                ),
                if (_dpPaid) ...[
                  ChipToggle<bool>(
                    value: _transfer,
                    onChanged: (v) => setState(() => _transfer = v),
                    items: const [(true, 'Transfer'), (false, 'Tunai')],
                  ),
                  if (_transfer) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _proofAttached = !_proofAttached),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _proofAttached ? GK.success : GK.brand,
                        side: BorderSide(color: _proofAttached ? GK.success : GK.brand, width: 1.4),
                      ),
                      icon: Icon(_proofAttached ? Icons.check_circle_rounded : Icons.photo_camera_outlined),
                      label: Text(_proofAttached ? 'Bukti transfer terlampir' : 'Foto bukti transfer (wajib)'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
      const Entrance(index: 3, child: TitleView('Jadwal pembayaran')),
      Entrance(
        index: 4,
        child: Panel(
          child: Column(
            children: _termin == Termin.dp
                ? [
                    _PayRow(n: 1, label: 'DP', amount: _dp, done: _dpPaid),
                    const _PayRow(n: 2, label: 'Cicilan', amount: null),
                    _PayRow(n: 3, label: 'Pelunasan', amount: remaining < 0 ? 0 : remaining, last: true),
                  ]
                : [
                    _PayRow(
                      n: 1,
                      label: _termin == Termin.tunai ? 'Lunas saat ambil' : 'Pelunasan · ${_termin.label.toLowerCase()}',
                      amount: _total,
                      last: true,
                    ),
                  ],
          ),
        ),
      ),
      if (_totalHours > 0) ...[
        const Entrance(index: 5, child: TitleView('Jadwal produksi')),
        Entrance(
          index: 5,
          child: Panel(
            leaf: 40,
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: GK.skySoft, borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.precision_manufacturing_rounded, color: GK.sky),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Estimasi ${_totalHours.toStringAsFixed(1)} jam kerja',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text('Bisa selesai ${tglPendek(_deadline)} · masuk antrian Iqbal',
                          style: const TextStyle(fontSize: 12, color: GK.muted)),
                    ],
                  ),
                ),
                const Pill.sky('Tepat waktu', icon: Icons.check_circle_outline_rounded),
              ],
            ),
          ),
        ),
      ],
      const Entrance(index: 6, child: TitleView('Catatan di invoice')),
      Entrance(
        index: 6,
        child: Panel(
          padding: const EdgeInsets.fromLTRB(6, 6, 14, 14),
          child: Column(
            children: [
              for (final e in _notes.entries)
                CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  value: e.value,
                  onChanged: (v) => setState(() => _notes[e.key] = v ?? false),
                  title: Text(e.key, style: const TextStyle(fontSize: 14)),
                ),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: TextField(
                  controller: _noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Catatan khusus (opsional)'),
                ),
              ),
            ],
          ),
        ),
      ),
      const Entrance(index: 7, child: TitleView('Ringkasan')),
      Entrance(
        index: 8,
        child: Panel(
          leaf: 56,
          child: Column(
            children: [
              Padding(padding: const EdgeInsets.only(right: 28), child: KV('Subtotal', rp(_subtotal))),
              const SizedBox(height: 6),
              TextField(
                controller: _discCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(_syncDp),
                decoration: const InputDecoration(labelText: 'Diskon', prefixText: 'Rp ', isDense: true),
              ),
              const SizedBox(height: 6),
              KV('Modal barang', rp(_cost)),
              const SoftDivider(),
              KV('Total invoice', rp(_total), strong: true),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: () => toast(context, 'Penawaran dikirim ke WhatsApp ${_customer?.business ?? ''}'),
        icon: const Icon(Icons.chat_outlined),
        label: const Text('Kirim penawaran via WA'),
      ),
    ];
  }
}

/// Tiga kapsul langkah: selesai = merah muda + centang, aktif = merah penuh.
class _StepPills extends StatelessWidget {
  const _StepPills({required this.current, required this.onTap});
  final int current;
  final ValueChanged<int> onTap;

  static const _labels = ['Customer', 'Barang', 'Bayar'];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(3, (i) {
        final done = i < current;
        final active = i == current;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i == 2 ? 0 : 8),
            child: Semantics(
              button: true,
              label: 'Langkah ${i + 1} ${_labels[i]}${done ? ', selesai' : ''}',
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 46,
                decoration: BoxDecoration(
                  color: active ? GK.brand : (done ? GK.brandSoft : Colors.white),
                  borderRadius: BorderRadius.circular(23),
                  boxShadow: active ? GK.glow(GK.brand) : GK.shadow,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(23),
                    onTap: () => onTap(i),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (done)
                          const Icon(Icons.check_circle_rounded, size: 18, color: GK.brand)
                        else
                          Text('${i + 1}',
                              style: TextStyle(fontWeight: FontWeight.w800, color: active ? Colors.white : GK.muted)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _labels[i],
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: active ? Colors.white : (done ? GK.brandDeep : GK.muted),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _MarginPill extends StatelessWidget {
  const _MarginPill(this.margin);
  final double margin;

  @override
  Widget build(BuildContext context) {
    if (margin >= 0.15) return Pill('Margin ${persen(margin)}', icon: Icons.trending_up_rounded);
    if (margin >= 0.08) return Pill.amber('Margin ${persen(margin)} · tipis', icon: Icons.trending_flat_rounded);
    return Pill.coral('Margin ${persen(margin)} · rendah', icon: Icons.trending_down_rounded);
  }
}

class _PayRow extends StatelessWidget {
  const _PayRow({required this.n, required this.label, required this.amount, this.done = false, this.last = false});
  final int n;
  final String label;
  final int? amount;
  final bool done, last;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 32,
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: done ? GK.greenGradient : null,
                    color: done ? null : GK.ground,
                  ),
                  child: done
                      ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
                      : Text('$n', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: GK.muted)),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 3,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(color: GK.ground, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 4, bottom: last ? 0 : 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        Text(
                          done ? 'Diterima hari ini' : (amount == null ? 'Opsional' : 'Belum dibayar'),
                          style: TextStyle(fontSize: 12, color: done ? GK.success : GK.muted, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  Text(amount == null ? '—' : rp(amount!), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LineCard extends StatefulWidget {
  const _LineCard({super.key, required this.line, required this.onChanged, required this.onRemove});
  final InvoiceLine line;
  final VoidCallback onChanged, onRemove;

  @override
  State<_LineCard> createState() => _LineCardState();
}

class _LineCardState extends State<_LineCard> {
  static const _sablonColors = ['Hitam', 'Putih', 'Merah', 'Emas'];
  static const _step = 500;

  late final _qty = TextEditingController(text: angka(widget.line.qty));
  late final _price = TextEditingController(text: angka(widget.line.price));
  late final _lidPrice = TextEditingController(text: angka(widget.line.lidPrice));
  late final _lidQty = TextEditingController(text: angka(widget.line.lidQty));

  InvoiceLine get l => widget.line;

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    _lidPrice.dispose();
    _lidQty.dispose();
    super.dispose();
  }

  void _setQty(int v) {
    l.qty = v < 0 ? 0 : v;
    _qty.text = angka(l.qty);
    if (l.useLid) {
      l.lidQty = l.qty;
      _lidQty.text = angka(l.lidQty);
    }
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final item = l.item;
    return Panel(
      leaf: 48,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CodeTag(item.code),
                      const SizedBox(height: 8),
                      Text(item.name.toUpperCase(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          Pill.gray(item.material),
                          Pill.gray(item.color),
                          Pill.gray(item.size),
                          Pill('Stok ${angka(item.stock)}', icon: Icons.inventory_2_outlined),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Hapus barang',
                  onPressed: widget.onRemove,
                  icon: const Icon(Icons.delete_outline_rounded, color: GK.brand),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: TextField(
                    controller: _qty,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    onChanged: (v) {
                      l.qty = parseAngka(v);
                      widget.onChanged();
                    },
                    decoration: InputDecoration(
                      labelText: 'Jumlah pcs',
                      errorText: l.qty > item.stock ? 'Maks. ${angka(item.stock)}' : null,
                      contentPadding: const EdgeInsets.symmetric(vertical: 16),
                      prefixIcon: IconButton(
                        tooltip: 'Kurangi $_step',
                        icon: const Icon(Icons.remove_rounded, color: GK.brand),
                        onPressed: () => _setQty(l.qty - _step),
                      ),
                      suffixIcon: IconButton(
                        tooltip: 'Tambah $_step',
                        icon: const Icon(Icons.add_rounded, color: GK.brand),
                        onPressed: () => _setQty(l.qty + _step),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: TextField(
                    controller: _price,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    onChanged: (v) {
                      l.price = parseAngka(v);
                      widget.onChanged();
                    },
                    decoration: const InputDecoration(labelText: 'Harga body', prefixText: 'Rp '),
                  ),
                ),
              ],
            ),
          ),
          if (item.lidFits)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 4, 8, 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: GK.line, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.layers_rounded, color: GK.brand, size: 20),
                        const SizedBox(width: 8),
                        const Expanded(child: Text('Pakai tutup', style: TextStyle(fontWeight: FontWeight.w700))),
                        Switch(
                          value: l.useLid,
                          onChanged: (v) {
                            l.useLid = v;
                            if (v && l.lidQty == 0) {
                              l.lidQty = l.qty;
                              _lidQty.text = angka(l.lidQty);
                            }
                            widget.onChanged();
                          },
                        ),
                      ],
                    ),
                    if (l.useLid) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final lid in app.lids)
                            ChoiceChip(
                              label: Text('${lid.name} ${lid.color}${lid.stock == 0 ? ' · habis' : ''}'),
                              selected: l.lid == lid,
                              selectedColor: GK.brandSoft,
                              onSelected: lid.stock == 0
                                  ? null
                                  : (_) {
                                      l
                                        ..lid = lid
                                        ..lidPrice = lid.price;
                                      _lidPrice.text = angka(lid.price);
                                      widget.onChanged();
                                    },
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _lidPrice,
                                keyboardType: TextInputType.number,
                                onChanged: (v) {
                                  l.lidPrice = parseAngka(v);
                                  widget.onChanged();
                                },
                                decoration: InputDecoration(
                                  labelText: 'Harga tutup',
                                  prefixText: 'Rp ',
                                  helperText: l.lid == null ? null : 'Stok tutup ${angka(l.lid!.stock)}',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _lidQty,
                                keyboardType: TextInputType.number,
                                onChanged: (v) {
                                  l.lidQty = parseAngka(v);
                                  widget.onChanged();
                                },
                                decoration: const InputDecoration(
                                  labelText: 'Qty tutup (pcs)',
                                  helperText: 'Bisa beda dari cup',
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Text('Sablon', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in _sablonColors)
                  FilterChip(
                    label: Text(c),
                    selected: l.sablon.contains(c),
                    selectedColor: GK.brandSoft,
                    checkmarkColor: GK.brand,
                    onSelected: (on) {
                      on ? l.sablon.add(c) : l.sablon.remove(c);
                      widget.onChanged();
                    },
                  ),
              ],
            ),
          ),
          if (l.sablon.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Logo lama (+0,3 jam)'),
                    selected: !l.isNewLogo,
                    selectedColor: GK.skySoft,
                    onSelected: (_) {
                      l.isNewLogo = false;
                      widget.onChanged();
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Logo baru (+1,5 jam)'),
                    selected: l.isNewLogo,
                    selectedColor: GK.amberSoft,
                    onSelected: (_) {
                      l.isNewLogo = true;
                      widget.onChanged();
                    },
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          // Ringkasan baris: pita merah di dasar kartu
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: const BoxDecoration(gradient: GK.redGradient),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.hasLid
                            ? 'Body ${rp(l.price)} + tutup ${rp(l.lidPrice)}'
                            : '${angka(l.qty)} pcs × Body ${rp(l.price)}',
                        style: const TextStyle(fontSize: 12, color: GK.onBrand),
                      ),
                      Text(
                        '${rp(l.unitPrice)} /pcs',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      l.sablon.isEmpty ? 'Polos' : 'Sablon ${l.sablon.join(', ')}',
                      style: const TextStyle(fontSize: 12, color: GK.onBrand),
                    ),
                    Text(
                      rp(l.total),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
