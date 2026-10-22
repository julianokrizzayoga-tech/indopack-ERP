part of '../main.dart';

enum Termin { dp50, dp30, tunai, tempo }

extension TerminX on Termin {
  String get label => switch (this) {
        Termin.dp50 => 'DP 50%',
        Termin.dp30 => 'DP 30%',
        Termin.tunai => 'Lunas di depan',
        Termin.tempo => 'Tempo',
      };
}

class BuatInvoiceScreen extends StatefulWidget {
  const BuatInvoiceScreen({super.key});

  @override
  State<BuatInvoiceScreen> createState() => _BuatInvoiceScreenState();
}

class _BuatInvoiceScreenState extends State<BuatInvoiceScreen> {
  // Default ke langkah 1 (Barang) agar langsung menampilkan tampilan BuatInvoice.dc.html,
  // namun pengguna bebas klik langkah Customer (0), Barang (1), atau Bayar (2).
  int _step = 1;
  Customer? _customer = app.customers.first;
  String _customerQuery = '';

  late final _lines = <InvoiceLine>[
    InvoiceLine(
      item: app.stock[0],
      qty: 5000,
      price: 1300,
      useLid: true,
      lid: app.lids[0],
      lidPrice: 150,
      lidQty: 5000,
      isNewLogo: false,
      initialSablon: const ['Merah', 'Hitam'],
    ),
  ];

  Termin _termin = Termin.dp50;
  final _dpCtrl = TextEditingController();
  bool _dpEdited = false;
  DateTime _deadline = DateTime(2026, 10, 26);
  bool _dpPaid = false;
  bool _transfer = true;
  bool _proofAttached = false;
  final _discCtrl = TextEditingController(text: '0');
  final _noteCtrl = TextEditingController();
  final _notes = <String, bool>{
    'DP dulu baru produksi': true,
    'Pengerjaan 3–4 hari': true,
    'Pelunasan saat terima': true,
  };

  @override
  void initState() {
    super.initState();
    _syncDp();
  }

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

  double get _totalScreenHours => _lines.fold(0.0, (s, l) => s + l.screenHours);
  double get _totalPrintHours => _lines.fold(0.0, (s, l) => s + l.printHours);
  double get _totalProdHours => _totalScreenHours + _totalPrintHours;

  int get _dp {
    if (_dpEdited) return parseAngka(_dpCtrl.text);
    return switch (_termin) {
      Termin.dp50 => (_total * 0.5).round(),
      Termin.dp30 => (_total * 0.3).round(),
      Termin.tunai => _total,
      Termin.tempo => 0,
    };
  }

  void _syncDp() {
    if (!_dpEdited) {
      final d = switch (_termin) {
        Termin.dp50 => (_total * 0.5).round(),
        Termin.dp30 => (_total * 0.3).round(),
        Termin.tunai => _total,
        Termin.tempo => 0,
      };
      _dpCtrl.text = angka(d);
    }
  }

  Future<void> _addItem() async {
    final item = await showPilihBarang(context);
    if (item == null) return;
    setState(() {
      _lines.add(InvoiceLine(
        item: item,
        qty: item.available < 1000 ? item.available : 1000,
        price: item.price,
        useLid: item.lidFits,
        lid: item.lidFits ? app.lids.first : null,
        lidPrice: item.lidFits ? app.lids.first.price : 0,
        lidQty: item.available < 1000 ? item.available : 1000,
        isNewLogo: _customer?.isNewLogo ?? false,
        initialSablon: _customer?.defaultColors ?? const ['Hitam'],
      ));
      _syncDp();
    });
  }

  void _saveDraft() {
    final code = app.nextInvoiceCode();
    app.invoices.insert(
      0,
      SalesInvoice(
        code: code,
        customerName: _customer?.business ?? 'Customer',
        initials: _customer?.initials ?? 'CS',
        stage: InvoiceStage.draft,
        total: _total,
        paidAmount: 0,
        qtyPcs: _lines.fold(0, (s, l) => s + l.qty),
        colorCount: _lines.isEmpty ? 1 : _lines.first.sablon.length.clamp(1, 4),
        deadlineLabel: 'Deadline ${tglPendek(_deadline)}',
        profit: _total - _cost,
        marginPct: _margin,
      ),
    );
    app.touch();
    Navigator.of(context).pop();
    toast(context, 'Draft $code disimpan');
  }

  Future<void> _confirmInvoice() async {
    if (_customer == null) return toast(context, 'Pilih customer dulu');
    if (_lines.isEmpty) return toast(context, 'Tambahkan minimal satu barang');
    if (_lines.any((l) => l.overStock)) return toast(context, 'Ada jumlah yang melebihi stok tersedia');
    if (_dpPaid && _transfer && !_proofAttached) {
      toast(context, 'Transfer wajib lampirkan foto bukti');
      return;
    }

    final needsOwner = _margin < 0.10 || _lines.any((l) => l.qty < 1000);
    final code = app.nextInvoiceCode();
    final paidNow = _dpPaid ? _dp : 0;

    app.invoices.insert(
      0,
      SalesInvoice(
        code: code,
        customerName: _customer!.business,
        initials: _customer!.initials,
        stage: paidNow >= _total
            ? InvoiceStage.paid
            : (paidNow > 0 ? InvoiceStage.processing : InvoiceStage.waitingDp),
        total: _total,
        paidAmount: paidNow,
        qtyPcs: _lines.fold(0, (s, l) => s + l.qty),
        colorCount: _lines.first.sablon.length.clamp(1, 4),
        deadlineLabel: 'Deadline ${tglPendek(_deadline)}',
        profit: _total - _cost,
        marginPct: _margin,
        needsOwnerApproval: needsOwner,
        approvalReason: _margin < 0.10 ? 'Margin di bawah 10% (${persen(_margin)})' : 'Order di bawah MOQ 1.000 pcs',
      ),
    );

    for (final l in _lines) {
      app.productionTasks.add(
        ProductionTaskItem(
          code: 'PRD-${120 + app.productionTasks.length}',
          productLabel: '${l.item.name} · ${angka(l.qty)}',
          customerName: _customer!.business,
          qty: l.qty,
          status: paidNow > 0 ? ProdTaskStatus.inProgress : ProdTaskStatus.waitingDp,
          screenHours: l.screenHours,
          printHours: l.printHours,
          isNewLogo: l.isNewLogo,
        ),
      );
    }

    app.touch();

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: GK.greenGradient),
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 36),
        ),
        title: Text(needsOwner ? 'Menunggu Persetujuan Owner' : 'Invoice dikonfirmasi'),
        content: Text(
          '$code untuk ${_customer!.business} senilai ${rp(_total)} tercatat.\nStok telah direservasi dan tugas sablon masuk jadwal produksi.',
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
    return SoftPage(
      title: 'Buat invoice',
      subtitle: 'Draft · belum ada nomor',
      leading: const BackBtn(),
      bottomBar: _bottomBar(),
      children: [
        _StepPills(current: _step, onTap: (i) => setState(() => _step = i)),
        const SizedBox(height: 4),
        KeyedSubtree(
          key: ValueKey(_step),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: content),
        ),
      ],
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
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saveDraft,
                    child: const Text('Simpan draft'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _step == 0 ? () => setState(() => _step = 1) : _confirmInvoice,
                    icon: const Icon(Icons.check_rounded, size: 20),
                    label: Text(_step == 0 ? 'Lanjut ke barang' : 'Konfirmasi'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  // ───────────── Langkah 0: Pilih Customer ─────────────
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
              focusedBorder:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(38), borderSide: const BorderSide(color: GK.brand, width: 2)),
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
              onTap: () => setState(() {
                _customer = list[i];
                _step = 1;
              }),
              child: Row(
                children: [
                  Monogram(list[i].initials, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(list[i].business, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        Text('${list[i].name} · cabang ${list[i].branch}', style: const TextStyle(fontSize: 13, color: GK.muted)),
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          list[i].termDays == 0 ? const Pill.gray('Tunai') : Pill.sky('Tempo ${list[i].termDays} hari'),
                          if (list[i].leftoverCups > 0)
                            Pill.amber('Sisa sablon ${list[i].leftoverCups} pcs'),
                        ]),
                      ],
                    ),
                  ),
                  Icon(
                    _customer == list[i] ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    color: _customer == list[i] ? GK.brand : GK.line,
                    size: 26,
                  ),
                ],
              ),
            ),
          ),
        ),
      OutlinedButton.icon(
        onPressed: () => showCustomerBaruDialog(context),
        icon: const Icon(Icons.person_add_alt_rounded),
        label: const Text('Customer baru'),
      ),
    ];
  }

  // ───────────── Langkah 1: Barang, Sablon, Jadwal & Pembayaran (BuatInvoice.dc.html) ─────────────
  List<Widget> _itemsStep() {
    final c = _customer ?? app.customers.first;
    final remaining = (_total - _dp) < 0 ? 0 : _total - _dp;

    return [
      TitleView('Customer', action: 'Ganti', onAction: () => setState(() => _step = 0)),
      Panel(
        onTap: () => setState(() => _step = 0),
        child: Row(
          children: [
            Monogram(c.initials, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.business, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  Text('${c.name} · cabang ${c.branch}', style: const TextStyle(fontSize: 12, color: GK.muted)),
                ],
              ),
            ),
            Pill.gray(c.termDays == 0 ? 'Tunai' : 'Tempo ${c.termDays} hari'),
          ],
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(4, 10, 4, 0),
        child: Row(
          children: [
            Icon(Icons.history_rounded, size: 18, color: GK.muted),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Diisi dari pesanan terakhir: harga, warna sablon, termin DP.',
                style: TextStyle(fontSize: 13, color: GK.muted),
              ),
            ),
          ],
        ),
      ),

      TitleView('Barang & sablon', action: 'Pilih dari stok', onAction: _addItem),
      for (var i = 0; i < _lines.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _LineCard(
            key: ObjectKey(_lines[i]),
            line: _lines[i],
            customer: c,
            onChanged: () => setState(_syncDp),
            onRemove: () => setState(() {
              _lines.removeAt(i);
              _syncDp();
            }),
          ),
        ),
      if (_lines.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: OutlinedButton.icon(
            onPressed: _addItem,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Tambah barang dari stok'),
          ),
        ),

      const TitleView('Jadwal produksi'),
      Panel(
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: GK.successSoft, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.event_available_rounded, color: GK.success),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Muat · selesai Sab 24 Okt', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  Text(
                    '${_totalProdHours.round()} jam (screen ${_totalScreenHours.round()} jam + cetak ${_totalPrintHours.round()} jam) · sisa Jumat 3,5 jam',
                    style: const TextStyle(fontSize: 12, color: GK.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),

      TitleView('Pembayaran', action: 'Detail', onAction: () => setState(() => _step = 2)),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in Termin.values)
                  _MChip(
                    label: t.label,
                    selected: _termin == t,
                    onTap: () => setState(() {
                      _termin = t;
                      _dpEdited = false;
                      _syncDp();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            KV('DP sebelum produksi', rp(_dp)),
            KV('Pelunasan saat barang diterima', rp(remaining)),
            KV('Deadline', 'Sen, ${tgl(_deadline)}'),
            const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: SoftDivider()),
            const Text('Catatan di invoice', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in _notes.entries)
                  _MChip(
                    label: e.key,
                    selected: e.value,
                    onTap: () => setState(() => _notes[e.key] = !e.value),
                  ),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  // ───────────── Langkah 2: Detail Pembayaran, Bukti Transfer & Diskon ─────────────
  List<Widget> _payStep() {
    final remaining = (_total - _dp) < 0 ? 0 : _total - _dp;
    return [
      const Entrance(index: 0, child: TitleView('Termin pembayaran')),
      Entrance(
        index: 1,
        child: ChipToggle<Termin>(
          value: _termin,
          onChanged: (t) => setState(() {
            _termin = t;
            _dpEdited = false;
            _syncDp();
          }),
          items: [for (final t in Termin.values) (t, t.label)],
        ),
      ),
      const SizedBox(height: 14),
      Entrance(
        index: 2,
        child: Panel(
          leaf: 48,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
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
                          firstDate: DateTime.now().subtract(const Duration(days: 7)),
                          lastDate: DateTime.now().add(const Duration(days: 120)),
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
              const SizedBox(height: 10),
              const SoftDivider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('DP sudah diterima sekarang', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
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
      const Entrance(index: 3, child: TitleView('Jadwal pembayaran (maks. 3x)')),
      Entrance(
        index: 4,
        child: Panel(
          child: Column(
            children: [
              _PayRow(n: 1, label: 'DP', amount: _dp, done: _dpPaid),
              const _PayRow(n: 2, label: 'Pembayaran 2', amount: null),
              _PayRow(n: 3, label: 'Pelunasan (wajib lunas)', amount: remaining, last: true),
            ],
          ),
        ),
      ),
      const Entrance(index: 5, child: TitleView('Ringkasan & Diskon')),
      Entrance(
        index: 6,
        child: Panel(
          leaf: 56,
          child: Column(
            children: [
              KV('Subtotal', rp(_subtotal)),
              const SizedBox(height: 6),
              TextField(
                controller: _discCtrl,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(_syncDp),
                decoration: const InputDecoration(labelText: 'Diskon', prefixText: 'Rp ', isDense: true),
              ),
              const SizedBox(height: 6),
              KV('Modal barang (FIFO)', rp(_cost)),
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

// ═════════════════════════ Komponen invoice ═════════════════════════

class _MChip extends StatelessWidget {
  const _MChip({required this.label, required this.selected, required this.onTap, this.icon});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? GK.brandSoft : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: selected ? GK.brandSoft : const Color(0xFF807D77)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded, size: 16, color: GK.brandDeep),
                const SizedBox(width: 4),
              ] else if (icon != null) ...[
                Icon(icon, size: 16, color: GK.ink),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? GK.brandDeep : GK.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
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

/// Tier margin sesuai aturan bisnis: <10% perlu approval, 10-15% tipis, 15-25% normal, >25% bagus.
class _MarginPill extends StatelessWidget {
  const _MarginPill(this.margin, {this.onRibbon = false});
  final double margin;
  final bool onRibbon;

  @override
  Widget build(BuildContext context) {
    final p = persen(margin);
    if (margin >= 0.25) {
      return Pill('Margin $p · bagus', bg: onRibbon ? Colors.white : GK.successSoft);
    }
    if (margin >= 0.15) {
      return Pill(onRibbon ? 'Margin $p · normal' : 'Margin $p', bg: onRibbon ? Colors.white : GK.successSoft);
    }
    if (margin >= 0.10) {
      return Pill.amber('Margin $p · tipis', icon: Icons.trending_flat_rounded);
    }
    return Pill.coral('Margin $p · perlu ACC', icon: Icons.warning_amber_rounded);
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
  const _LineCard({
    super.key,
    required this.line,
    required this.customer,
    required this.onChanged,
    required this.onRemove,
  });
  final InvoiceLine line;
  final Customer customer;
  final VoidCallback onChanged, onRemove;

  @override
  State<_LineCard> createState() => _LineCardState();
}

class _LineCardState extends State<_LineCard> {
  static const _sablonColors = ['Merah', 'Hitam', 'Putih'];
  static const _step = 500;

  late final _price = TextEditingController(text: angka(widget.line.price));
  late final _lidQty = TextEditingController(text: angka(widget.line.lidQty));
  late final _lidPrice = TextEditingController(text: angka(widget.line.lidPrice));

  InvoiceLine get l => widget.line;

  @override
  void dispose() {
    _price.dispose();
    _lidQty.dispose();
    _lidPrice.dispose();
    super.dispose();
  }

  void _setQty(int v) {
    final next = v < 0 ? 0 : v;
    l.qty = next;
    l.lidQty = next;
    _lidQty.text = angka(next);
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
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header baris
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          CodeTag(item.code),
                        ],
                      ),
                    ),
                    Pill('Tersedia ${angka(item.available)}'),
                    if (widget.onRemove != _noop)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Hapus baris',
                        onPressed: widget.onRemove,
                        icon: const Icon(Icons.close_rounded, size: 18, color: GK.muted),
                      ),
                  ],
                ),
                const SizedBox(height: 14),

                // Jumlah (pcs) + Harga / pcs
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Counter(
                        label: 'Jumlah (pcs)',
                        value: l.qty,
                        max: 99999,
                        step: _step,
                        onChanged: _setQty,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _price,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        onChanged: (v) {
                          l.price = parseAngka(v);
                          widget.onChanged();
                        },
                        decoration: const InputDecoration(
                          labelText: 'Harga / pcs',
                          prefixText: 'Rp ',
                        ),
                      ),
                    ),
                  ],
                ),

                // Pakai tutup (Tutup jadi baris sendiri, qty & harga sendiri)
                if (item.lidFits) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 6, 8, 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: GK.line, width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Pakai tutup', style: TextStyle(fontWeight: FontWeight.w700)),
                                  Text('Tutup jadi baris sendiri', style: TextStyle(fontSize: 12, color: GK.muted)),
                                ],
                              ),
                            ),
                            Switch(
                              value: l.useLid,
                              activeThumbColor: Colors.white,
                              activeTrackColor: GK.brand,
                              onChanged: (v) {
                                l.useLid = v;
                                widget.onChanged();
                              },
                            ),
                          ],
                        ),
                        if (l.useLid) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final lid in app.lids.where((x) => x.stock > 0))
                                _MChip(
                                  label: '${lid.name} ${lid.color}',
                                  selected: l.lid?.code == lid.code,
                                  onTap: () {
                                    l
                                      ..lid = lid
                                      ..lidPrice = lid.price;
                                    _lidPrice.text = angka(lid.price);
                                    widget.onChanged();
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _lidQty,
                                    keyboardType: TextInputType.number,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                    onChanged: (v) {
                                      l.lidQty = parseAngka(v);
                                      widget.onChanged();
                                    },
                                    decoration: const InputDecoration(labelText: 'Qty tutup'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextField(
                                    controller: _lidPrice,
                                    keyboardType: TextInputType.number,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                    onChanged: (v) {
                                      l.lidPrice = parseAngka(v);
                                      widget.onChanged();
                                    },
                                    decoration: const InputDecoration(labelText: 'Harga / pcs', prefixText: 'Rp '),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                // Warna sablon
                const SizedBox(height: 14),
                const Text('Warna sablon', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in _sablonColors)
                      _MChip(
                        label: c,
                        selected: l.sablon.contains(c),
                        onTap: () {
                          l.sablon.contains(c) ? l.sablon.remove(c) : l.sablon.add(c);
                          widget.onChanged();
                        },
                      ),
                    _MChip(
                      label: 'Warna lain',
                      selected: l.sablon.contains('Emas'),
                      icon: Icons.add_rounded,
                      onTap: () {
                        l.sablon.contains('Emas') ? l.sablon.remove('Emas') : l.sablon.add('Emas');
                        widget.onChanged();
                      },
                    ),
                  ],
                ),

                // Status logo & area cetak
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.image_outlined, color: GK.success, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          style: const TextStyle(fontSize: 13),
                          children: [
                            TextSpan(text: '${widget.customer.logoFile} · '),
                            const TextSpan(text: 'muat area cetak', style: TextStyle(fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(99),
                      onTap: () {
                        l.isNewLogo = !l.isNewLogo;
                        widget.onChanged();
                      },
                      child: l.isNewLogo ? const Pill.amber('Logo baru (2j)') : const Pill.gray('Logo lama'),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Pita merah bawah (Ribbon)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: const BoxDecoration(
              gradient: GK.redGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(10)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.hasLid ? 'Subtotal baris (body + tutup)' : 'Subtotal baris (body)',
                        style: const TextStyle(color: GK.onBrand, fontSize: 12),
                      ),
                      Text(
                        rp(l.total),
                        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                _MarginPill(l.margin, onRibbon: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void _noop() {}
