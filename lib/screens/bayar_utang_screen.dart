part of '../main.dart';

class BayarUtangScreen extends StatefulWidget {
  const BayarUtangScreen({super.key, required this.po});
  final PurchaseOrder po;

  @override
  State<BayarUtangScreen> createState() => _BayarUtangScreenState();
}

class _BayarUtangScreenState extends State<BayarUtangScreen> {
  late final _amount = TextEditingController(text: angka(widget.po.payable));
  bool _transfer = true;
  String _from = 'Rekening usaha';
  DateTime _date = DateTime.now();
  bool _proof = false;
  bool _tried = false;

  static const _accounts = ['Rekening usaha', 'Kas toko', 'Rekening pribadi'];

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int get _value => parseAngka(_amount.text);

  void _setPct(double f) => setState(() => _amount.text = angka((widget.po.payable * f).round()));

  void _save() {
    setState(() => _tried = true);
    final po = widget.po;
    if (_value <= 0 || _value > po.payable) return;
    if (_transfer && !_proof) return toast(context, 'Transfer wajib lampirkan foto bukti');
    po.paidSoFar += _value;
    po.paidVia = _transfer ? 'Transfer · $_from' : 'Tunai';
    if (po.payable <= 0) po.paidAt = _date;
    app.touch();
    Navigator.of(context).pop();
    toast(context, po.paid ? 'Utang ${po.vendor.name} lunas' : 'Dibayar ${rp(_value)} · sisa ${rp(po.payable)}');
  }

  @override
  Widget build(BuildContext context) {
    final po = widget.po;
    final due = po.dueDate!;
    final days = due.difference(DateTime.now()).inDays;
    final term = po.vendor.termDays;
    final overdue = days < 0;
    final after = po.payable - _value;
    final err = !_tried
        ? null
        : (_value <= 0 ? 'Isi jumlah yang dibayar' : (_value > po.payable ? 'Melebihi sisa utang ${rp(po.payable)}' : null));

    return SoftPage(
      title: 'Bayar utang',
      subtitle: '${po.invoiceNo} · ${po.vendor.name}',
      leading: const BackBtn(),
      bottomBar: BottomBar(
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(after <= 0 ? 'Setelah ini' : 'Sisa setelah bayar', style: const TextStyle(fontSize: 12, color: GK.muted)),
                  Text(after <= 0 ? 'Lunas' : rp(after),
                      style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: after <= 0 ? GK.success : GK.ink)),
                ],
              ),
            ),
            FilledButton(onPressed: _save, child: const Text('Catat pembayaran')),
          ],
        ),
      ),
      children: [
        Entrance(
          index: 0,
          child: Panel(
            gradient: overdue ? GK.redGradient : GK.amberGradient,
            glowColor: overdue ? GK.brand : GK.amberMid,
            leaf: 68,
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Sisa utang', style: TextStyle(color: Colors.white, fontSize: 13)),
                      Text(rp(po.payable), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text('dari tagihan ${rp(po.billed)}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                      const SizedBox(height: 12),
                      Row(children: [
                        const Icon(Icons.event_rounded, color: Colors.white, size: 18),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            overdue ? 'Lewat ${-days} hari dari ${tglPendek(due)}' : 'Jatuh tempo ${tgl(due)}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
                ArcRing(
                  value: overdue ? 1 : (days / term).clamp(0.0, 1.0).toDouble(),
                  size: 90,
                  stroke: 8,
                  color: Colors.white,
                  track: const Color(0x40FFFFFF),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(overdue ? '${-days}' : '$days',
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    Text(overdue ? 'hari telat' : 'hari lagi', style: const TextStyle(color: Colors.white, fontSize: 11)),
                  ]),
                ),
              ],
            ),
          ),
        ),
        const Entrance(index: 1, child: TitleView('Jumlah dibayar')),
        Entrance(
          index: 2,
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _amount,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  decoration: InputDecoration(labelText: 'Nominal', prefixText: 'Rp ', errorText: err),
                ),
                const SizedBox(height: 12),
                ChipToggle<int>(
                  value: _value == po.payable ? 100 : (_value == (po.payable / 2).round() ? 50 : -1),
                  onChanged: (v) => _setPct(v / 100),
                  items: const [(100, 'Lunas'), (50, 'Setengah')],
                ),
              ],
            ),
          ),
        ),
        const Entrance(index: 3, child: TitleView('Cara bayar')),
        Entrance(
          index: 4,
          child: Panel(
            leaf: 48,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ChipToggle<bool>(
                  value: _transfer,
                  onChanged: (v) => setState(() => _transfer = v),
                  items: const [(true, 'Transfer'), (false, 'Tunai')],
                ),
                const SizedBox(height: 14),
                if (_transfer) ...[
                  const Text('Dari', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final a in _accounts)
                      ChoiceChip(
                        label: Text(a),
                        selected: _from == a,
                        selectedColor: GK.brandSoft,
                        onSelected: (_) => setState(() => _from = a),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: GK.ground, borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        const Icon(Icons.account_balance_rounded, color: GK.brand),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Ke rekening supplier', style: TextStyle(fontSize: 12, color: GK.muted)),
                              Text(po.vendor.bank, style: const TextStyle(fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Salin nomor rekening',
                          onPressed: () => toast(context, 'Nomor rekening disalin'),
                          icon: const Icon(Icons.copy_rounded, color: GK.brand),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2024),
                      lastDate: DateTime.now(),
                      helpText: 'Tanggal bayar',
                    );
                    if (d != null) setState(() => _date = d);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Tanggal bayar', prefixIcon: Icon(Icons.event_rounded)),
                    child: Text(tgl(_date), style: const TextStyle(fontSize: 16)),
                  ),
                ),
                if (_transfer) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _proof = !_proof),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _proof ? GK.success : GK.brand,
                      side: BorderSide(color: _proof ? GK.success : GK.brand, width: 1.4),
                    ),
                    icon: Icon(_proof ? Icons.check_circle_rounded : Icons.photo_camera_outlined),
                    label: Text(_proof ? 'Bukti transfer terlampir' : 'Foto bukti transfer (wajib)'),
                  ),
                ],
              ],
            ),
          ),
        ),
        const Entrance(index: 5, child: TitleView('Rincian tagihan')),
        Entrance(
          index: 6,
          child: Panel(
            child: Column(children: [
              for (final it in po.items) KV('${it.acceptedDus} dus · ${it.name}', rp(it.acceptedValue)),
              if (po.extraCost > 0) KV('Ongkir / biaya', rp(po.extraCost)),
              if (po.discount > 0) KV('Diskon', '-${rp(po.discount)}'),
              if (po.paidSoFar > 0) KV('Sudah dibayar', '-${rp(po.paidSoFar)}', valueColor: GK.success),
              const SoftDivider(),
              KV('Sisa', rp(po.payable), strong: true),
            ]),
          ),
        ),
      ],
    );
  }
}
