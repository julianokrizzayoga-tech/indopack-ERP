part of '../main.dart';

class TerimaBarangScreen extends StatefulWidget {
  const TerimaBarangScreen({super.key, required this.po});
  final PurchaseOrder po;

  @override
  State<TerimaBarangScreen> createState() => _TerimaBarangScreenState();
}

class _TerimaBarangScreenState extends State<TerimaBarangScreen> {
  late final List<int> _rec = widget.po.items.map((i) => i.received).toList();
  late final List<int> _rej = widget.po.items.map((i) => i.reject).toList();
  late bool _tempo = widget.po.tempo;

  int _acceptedDus(int i) => (_rec[i] - _rej[i]).clamp(0, 1 << 20).toInt();
  int get _acceptedAll => List.generate(_rec.length, _acceptedDus).fold(0, (a, b) => a + b);

  int get _total {
    var t = 0;
    for (var i = 0; i < widget.po.items.length; i++) {
      final it = widget.po.items[i];
      t += _acceptedDus(i) * it.pcsPerDus * it.pricePcs;
    }
    return t;
  }

  void _fillAsOrdered() => setState(() {
        for (var i = 0; i < _rec.length; i++) {
          _rec[i] = widget.po.items[i].orderedDus;
          _rej[i] = 0;
        }
      });

  void _confirm() {
    final po = widget.po;
    for (var i = 0; i < po.items.length; i++) {
      po.items[i]
        ..received = _rec[i]
        ..reject = _rej[i];
    }
    po
      ..stage = PoStage.received
      ..receivedAt = DateTime.now()
      ..tempo = _tempo;
    app.touch();
    Navigator.of(context).pop();
    toast(context, 'Stok bertambah · utang ${rp(_total)} dicatat');
  }

  @override
  Widget build(BuildContext context) {
    final po = widget.po;
    final ordered = po.totalDus;
    final accepted = _acceptedAll;
    final ratio = ordered == 0 ? 0.0 : accepted / ordered;
    final missing = ordered - accepted;

    return SoftPage(
      title: 'Terima barang',
      subtitle: '${po.code} · ${po.vendor.name}',
      leading: const BackBtn(),
      bottomBar: BottomBar(
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_tempo ? 'Utang baru' : 'Bayar tunai', style: const TextStyle(fontSize: 12, color: GK.muted)),
                  Text(rp(_total), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: GK.brand)),
                ],
              ),
            ),
            FilledButton(onPressed: _total > 0 ? _confirm : null, child: const Text('Konfirmasi masuk')),
          ],
        ),
      ),
      children: [
        Entrance(
          index: 0,
          child: Panel(
            gradient: GK.redGradient,
            leaf: 68,
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Lolos QC', style: TextStyle(color: GK.onBrand, fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text('$accepted / $ordered dus',
                          style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(missing <= 0 ? 'Lengkap sesuai PO' : 'Kurang $missing dus dari PO',
                          style: const TextStyle(color: GK.onBrand, fontSize: 13)),
                      const SizedBox(height: 14),
                      Material(
                        color: Colors.white,
                        shape: const StadiumBorder(),
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: _fillAsOrdered,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.done_all_rounded, size: 18, color: GK.brand),
                              SizedBox(width: 6),
                              Text('Isi sesuai PO', style: TextStyle(color: GK.brand, fontWeight: FontWeight.w800)),
                            ]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ArcRing(
                  value: ratio,
                  size: 104,
                  color: Colors.white,
                  track: const Color(0x40FFFFFF),
                  child: Text('${(ratio * 100).round()}%',
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
        const Entrance(index: 1, child: TitleView('Barang di PO')),
        for (var i = 0; i < po.items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Entrance(
              index: i + 2,
              child: _ItemCard(
                item: po.items[i],
                received: _rec[i],
                reject: _rej[i],
                accepted: _acceptedDus(i),
                onReceived: (v) => setState(() {
                  _rec[i] = v;
                  if (_rej[i] > v) _rej[i] = v;
                }),
                onReject: (v) => setState(() => _rej[i] = v),
              ),
            ),
          ),
        const TitleView('Cara bayar ke supplier'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ChipToggle<bool>(
                value: _tempo,
                onChanged: (v) => setState(() => _tempo = v),
                items: [(true, 'Tempo ${po.vendor.termDays} hari'), (false, 'Tunai')],
              ),
              const SizedBox(height: 12),
              Text(
                _tempo
                    ? 'Utang masuk daftar "Menunggu faktur". Lengkapi nomor faktur saat faktur supplier datang.'
                    : 'Pembayaran dicatat lunas hari ini dari kas.',
                style: const TextStyle(fontSize: 13, color: GK.muted, height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.received,
    required this.reject,
    required this.accepted,
    required this.onReceived,
    required this.onReject,
  });

  final PoItem item;
  final int received, reject, accepted;
  final ValueChanged<int> onReceived, onReject;

  @override
  Widget build(BuildContext context) {
    final ratio = item.orderedDus == 0 ? 0.0 : (accepted / item.orderedDus).clamp(0.0, 1.0).toDouble();
    final short = accepted < item.orderedDus;
    final color = short ? GK.amberMid : GK.success;
    return Panel(
      leaf: 44,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 24),
            child: Text(item.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 4),
          Text('Dipesan ${item.orderedDus} dus · ${angka(item.pcsPerDus)} pcs/dus',
              style: const TextStyle(fontSize: 12, color: GK.muted)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Counter(label: 'Diterima (dus)', value: received, max: item.orderedDus * 2, onChanged: onReceived)),
              const SizedBox(width: 12),
              Expanded(child: Counter(label: 'Reject QC (dus)', value: reject, max: received, danger: true, onChanged: onReject)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: ratio, minHeight: 6, backgroundColor: color.withValues(alpha: 0.18), color: color),
                ),
              ),
              const SizedBox(width: 10),
              Text(short ? 'Kurang ${item.orderedDus - accepted}' : 'Lengkap',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: short ? GK.amber : GK.success)),
            ],
          ),
          const SizedBox(height: 10),
          const SoftDivider(),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text('Masuk stok', style: TextStyle(fontSize: 13, color: GK.muted)),
              const Spacer(),
              Text('${angka(accepted * item.pcsPerDus)} pcs × ${rp(item.pricePcs)}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            ],
          ),
        ],
      ),
    );
  }
}
