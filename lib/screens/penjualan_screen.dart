part of '../main.dart';

class PenjualanScreen extends StatefulWidget {
  const PenjualanScreen({super.key});

  @override
  State<PenjualanScreen> createState() => _PenjualanScreenState();
}

class _PenjualanScreenState extends State<PenjualanScreen> {
  String _filter = 'Semua';

  static const _recent = [
    ('INV/IPL/10/26/0012', 'Toko Kopi Jowkowee', 5550000, 'Draft'),
    ('INV/IPL/10/26/0011', 'Kedai Teh Senja', 2400000, 'Lunas'),
    ('INV/IPL/10/26/0010', 'Toko Kopi Jowkowee', 5150000, 'Menunggu pelunasan'),
    ('INV/IPL/10/26/0009', 'Bakmi Rumahan', 960000, 'Lunas'),
  ];

  @override
  Widget build(BuildContext context) {
    final shown = _recent.where((r) => _filter == 'Semua' || r.$4 == _filter).toList();
    final unpaid = _recent.where((r) => r.$4 == 'Menunggu pelunasan').fold(0, (s, r) => s + r.$3);
    final paid = _recent.where((r) => r.$4 == 'Lunas').fold(0, (s, r) => s + r.$3);

    void openNew() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuatInvoiceScreen()));

    return SoftPage(
      title: 'Invoice',
      subtitle: 'Penjualan ke customer',
      bottomInset: 130,
      children: [
        Entrance(
          index: 0,
          child: Panel(
            gradient: GK.redGradient,
            leaf: 68,
            padding: const EdgeInsets.all(18),
            onTap: openNew,
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Buat invoice baru', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                      SizedBox(height: 6),
                      Text('Customer → barang & sablon → bayar', style: TextStyle(color: GK.onBrand, fontSize: 13)),
                    ],
                  ),
                ),
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Color(0x40000000), offset: Offset(4, 6), blurRadius: 10)],
                  ),
                  child: const Icon(Icons.add_rounded, color: GK.brand, size: 28),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Entrance(
          index: 1,
          child: Row(children: [
            Expanded(
              child: Panel(child: AccentStat(label: 'Lunas bulan ini', value: rpRingkas(paid), color: GK.success)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Panel(child: AccentStat(label: 'Belum lunas', value: rpRingkas(unpaid), color: GK.amberMid)),
            ),
          ]),
        ),
        const Entrance(index: 2, child: TitleView('Invoice terakhir')),
        Entrance(
          index: 3,
          child: ChipToggle<String>(
            value: _filter,
            onChanged: (v) => setState(() => _filter = v),
            items: const [('Semua', 'Semua'), ('Draft', 'Draft'), ('Menunggu pelunasan', 'Belum lunas'), ('Lunas', 'Lunas')],
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < shown.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Entrance(
              index: i + 4,
              child: Panel(
                leaf: 40,
                onTap: shown[i].$4 == 'Draft' ? openNew : null,
                child: Row(
                  children: [
                    Monogram(shown[i].$2.split(' ').take(2).map((w) => w[0]).join(), size: 44,
                        gradient: const LinearGradient(colors: [GK.sky, Color(0xFF2F6BB8)])),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(shown[i].$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          Text(shown[i].$1, style: mono(size: 12, color: GK.muted, weight: FontWeight.w500)),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(rp(shown[i].$3), style: const TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          switch (shown[i].$4) {
                            'Lunas' => const Pill('Lunas', icon: Icons.check_rounded),
                            'Draft' => const Pill.gray('Draft'),
                            _ => const Pill.amber('Belum lunas'),
                          },
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
