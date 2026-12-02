// Manajemen Screen & Rak Cetakan (1:1 Stitch 53_Manajemen_Screen_dan_Rak_Cetakan).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../kit.dart';
import '../widgets/bento_effects.dart';
import '../widgets/indopack_bento_kit.dart' show kIndoPackTabular;
import '../widgets/stitch_exact_components.dart' show StitchTokens;

enum KondisiScreen {
  semua('Semua'),
  siap('Siap Pakai'),
  afbruk('Perlu Afdruk Ulang'),
  cuci('Sedang Dicuci');

  const KondisiScreen(this.label);
  final String label;
}

class _ScreenCetakanItem {
  _ScreenCetakanItem({
    required this.kode,
    required this.rak,
    required this.customer,
    required this.spesifikasi,
    required this.statusLabel,
    required this.tarikan,
    required this.batasTarikan,
    required this.kondisi,
    required this.warnaTinta,
  });

  final String kode;
  String rak;
  final String customer;
  final String spesifikasi;
  String statusLabel;
  int tarikan;
  final int batasTarikan;
  KondisiScreen kondisi;
  final List<Color> warnaTinta;
}

class RakScreenCetakanScreen extends StatefulWidget {
  const RakScreenCetakanScreen({super.key});

  @override
  State<RakScreenCetakanScreen> createState() => _RakScreenCetakanScreenState();
}

class _RakScreenCetakanScreenState extends State<RakScreenCetakanScreen> {
  String _q = '';
  String? _rakPilih;
  KondisiScreen _kondisi = KondisiScreen.semua;

  final List<_ScreenCetakanItem> _items = [
    _ScreenCetakanItem(
      kode: 'SCR-KKJ-02',
      rak: 'B-04',
      customer: 'Kopi Kenangan Mitra JKT',
      spesifikasi: 'Cup 16oz · Crimson & Navy · 2 Warna',
      statusLabel: 'Di Rotary 01',
      tarikan: 18500,
      batasTarikan: 50000,
      kondisi: KondisiScreen.siap,
      warnaTinta: const [StitchTokens.primary, StitchTokens.bankMandiri],
    ),
    _ScreenCetakanItem(
      kode: 'SCR-TPN-01',
      rak: 'A-09',
      customer: 'Teh Poci Nusantara BDG',
      spesifikasi: 'Cup 14oz · Kuning Emas · 1 Warna',
      statusLabel: 'Afdruk Ulang',
      tarikan: 49200,
      batasTarikan: 50000,
      kondisi: KondisiScreen.afbruk,
      warnaTinta: const [StitchTokens.bankMandiriGold],
    ),
    _ScreenCetakanItem(
      kode: 'SCR-JCO-03',
      rak: 'B-01',
      customer: 'J.CO Donuts & Coffee',
      spesifikasi: 'Cup 16oz · Coklat & Oranye · 2 Warna',
      statusLabel: 'Siap Pakai',
      tarikan: 12400,
      batasTarikan: 50000,
      kondisi: KondisiScreen.siap,
      warnaTinta: const [StitchTokens.warningInk, StitchTokens.warning],
    ),
  ];

  Future<void> _pilihKondisi() async {
    final chosen = await showGkSheet<KondisiScreen>(
      context,
      title: 'Filter Kondisi Screen',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final k in KondisiScreen.values)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: k == _kondisi ? StitchTokens.primaryContainer : null,
              title: Text(
                k.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: k == _kondisi ? FontWeight.w700 : FontWeight.w500,
                  color: k == _kondisi ? StitchTokens.primary : StitchTokens.obsidian,
                ),
              ),
              trailing: k == _kondisi ? const Icon(Icons.check_rounded, size: 18, color: StitchTokens.primary) : null,
              onTap: () => Navigator.pop(ctx, k),
            ),
        ],
      ),
    );
    if (chosen != null) setState(() => _kondisi = chosen);
  }

  Future<void> _tambahScreen() async {
    final custCtrl = TextEditingController();
    final kodeCtrl = TextEditingController(text: 'SCR-NEW-${(_items.length + 1).toString().padLeft(2, '0')}');
    final rakCtrl = TextEditingController(text: 'B-05');
    final specCtrl = TextEditingController(text: 'Cup 16oz · 1 Warna');

    final ok = await showGkSheet<bool>(
      context,
      title: 'Tambah Screen Cetakan',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GkField(label: 'Nama Customer / Mitra', controller: custCtrl, white: true),
          const SizedBox(height: 10),
          GkField(label: 'Kode Screen', controller: kodeCtrl, white: true),
          const SizedBox(height: 10),
          GkField(label: 'Slot Rak (mis. B-05)', controller: rakCtrl, white: true),
          const SizedBox(height: 10),
          GkField(label: 'Spesifikasi Cup & Warna', controller: specCtrl, white: true),
          const SizedBox(height: 14),
          GkButton(
            'Simpan Screen',
            icon: Icons.layers_rounded,
            wide: true,
            onTap: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (ok == true && custCtrl.text.trim().isNotEmpty) {
      setState(() {
        _items.insert(
          0,
          _ScreenCetakanItem(
            kode: kodeCtrl.text.trim().isEmpty ? 'SCR-NEW' : kodeCtrl.text.trim(),
            rak: rakCtrl.text.trim().isEmpty ? 'B-05' : rakCtrl.text.trim().toUpperCase(),
            customer: custCtrl.text.trim(),
            spesifikasi: specCtrl.text.trim(),
            statusLabel: 'Siap Pakai',
            tarikan: 0,
            batasTarikan: 50000,
            kondisi: KondisiScreen.siap,
            warnaTinta: const [StitchTokens.primary],
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final filtered = _items.where((it) {
      if (_kondisi != KondisiScreen.semua && it.kondisi != _kondisi) return false;
      if (_rakPilih != null && it.rak.toUpperCase() != _rakPilih) return false;
      if (q.isEmpty) return true;
      return '${it.customer} ${it.kode} ${it.rak} ${it.spesifikasi}'.toLowerCase().contains(q);
    }).toList();

    final slots = const ['B-01', 'B-02', 'B-03', 'B-04', 'B-05', 'B-06', 'B-07', 'B-08', 'B-09', 'B-10'];

    return Scaffold(
      backgroundColor: StitchTokens.canvas,
      body: SafeArea(
        child: Column(
          children: [
            // 1. Top App Bar (64px)
            Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(
                color: StitchTokens.surface,
                border: Border(bottom: BorderSide(color: StitchTokens.border)),
              ),
              child: Row(
                children: [
                  BentoTapScale(
                    onTap: () => Navigator.maybePop(context),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: StitchTokens.surfaceSubtle,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: StitchTokens.border),
                      ),
                      child: const Icon(Icons.arrow_back_rounded, size: 20, color: StitchTokens.obsidian),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Screen & Rak Cetakan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                        ),
                        Text(
                          '${_items.length} Screen Pelanggan · Rak A & B',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFeatures: kIndoPackTabular, color: StitchTokens.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  BentoTapScale(
                    onTap: _tambahScreen,
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: StitchTokens.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        '+ Screen Baru',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Body
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      // 2. Interactive Screen Rack Mini-Map
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: StitchTokens.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: StitchTokens.border),
                          boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 16, offset: Offset(0, 6))],
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text('Peta Slot Rak Screen (Rak B)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                                Row(
                                  children: [
                                    _RackDotLegend(color: StitchTokens.primary, text: '${_items.where((i) => i.kondisi == KondisiScreen.siap).length}'),
                                    const SizedBox(width: 8),
                                    _RackDotLegend(color: StitchTokens.warning, text: '${_items.where((i) => i.kondisi == KondisiScreen.afbruk).length}'),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            GridView.count(
                              crossAxisCount: 5,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 6,
                              crossAxisSpacing: 6,
                              childAspectRatio: 1.9,
                              children: [
                                for (final slot in slots)
                                  () {
                                    final selected = _rakPilih == slot;
                                    final item = _items.where((x) => x.rak == slot).firstOrNull;
                                    final isWarn = item?.kondisi == KondisiScreen.afbruk || slot == 'B-03' || slot == 'B-09';
                                    final bg = selected
                                        ? StitchTokens.primary
                                        : (isWarn
                                            ? StitchTokens.warningContainer
                                            : (item != null ? StitchTokens.primaryContainer : StitchTokens.surfaceSubtle));
                                    final fg = selected
                                        ? Colors.white
                                        : (isWarn
                                            ? StitchTokens.warningInk
                                            : (item != null ? StitchTokens.primary : StitchTokens.muted));
                                    return GestureDetector(
                                      onTap: () => setState(() => _rakPilih = selected ? null : slot),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: bg,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          slot,
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, fontFeatures: kIndoPackTabular, color: fg),
                                        ),
                                      ),
                                    );
                                  }(),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 3. Search & Condition Filter (50% : 50%)
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              onChanged: (v) => setState(() => _q = v),
                              decoration: InputDecoration(
                                hintText: 'Cari customer, rak...',
                                hintStyle: const TextStyle(fontSize: 12, color: StitchTokens.muted),
                                prefixIcon: const Icon(Icons.search_rounded, size: 18, color: StitchTokens.muted),
                                filled: true,
                                fillColor: StitchTokens.surface,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: StitchTokens.border)),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: StitchTokens.border)),
                                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: StitchTokens.primary, width: 1.5)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: _pilihKondisi,
                              child: Container(
                                height: 46,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                  color: StitchTokens.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: StitchTokens.border),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Kondisi: ${_kondisi.label}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: StitchTokens.obsidian),
                                      ),
                                    ),
                                    const Icon(Icons.expand_more_rounded, size: 18, color: StitchTokens.muted),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (filtered.isEmpty)
                        BentoEmptyStateCard(
                          icon: Icons.layers_clear_outlined,
                          title: 'Screen cetakan tidak ditemukan',
                          message: 'Coba ubah filter rak atau kondisi screen di atas.',
                          actionLabel: 'Reset Filter',
                          onAction: () => setState(() {
                            _q = '';
                            _rakPilih = null;
                            _kondisi = KondisiScreen.semua;
                          }),
                        )
                      else
                        for (final it in filtered) ...[
                          _ScreenSplitTicketCard(
                            item: it,
                            onAction: () {
                              HapticFeedback.lightImpact();
                              setState(() {
                                if (it.kondisi == KondisiScreen.afbruk) {
                                  it.kondisi = KondisiScreen.siap;
                                  it.statusLabel = 'Siap Pakai';
                                  it.tarikan = 0;
                                } else {
                                  it.kondisi = KondisiScreen.cuci;
                                  it.statusLabel = 'Sedang Dicuci';
                                }
                              });
                            },
                          ),
                          const SizedBox(height: 12),
                        ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RackDotLegend extends StatelessWidget {
  const _RackDotLegend({required this.color, required this.text});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFeatures: kIndoPackTabular, color: StitchTokens.muted)),
      ],
    );
  }
}

class _ScreenSplitTicketCard extends StatelessWidget {
  const _ScreenSplitTicketCard({required this.item, required this.onAction});
  final _ScreenCetakanItem item;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final isWarn = item.kondisi == KondisiScreen.afbruk;
    final topGrad = isWarn
        ? const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)]
        : const [Color(0xFFEFF6FF), Color(0xFFDBEAFE)];
    final accent = isWarn ? StitchTokens.warning : StitchTokens.info;

    return Container(
      decoration: BoxDecoration(
        color: StitchTokens.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: StitchTokens.border),
        boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: topGrad),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -12,
                    top: -12,
                    child: Opacity(
                      opacity: 0.14,
                      child: Container(
                        width: 92,
                        height: 92,
                        decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: accent.withValues(alpha: 0.2)),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.local_cafe_rounded, size: 19, color: isWarn ? StitchTokens.warningInk : StitchTokens.info),
                              const SizedBox(height: 2),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (final c in item.warnaTinta)
                                    Container(
                                      width: 7,
                                      height: 7,
                                      margin: const EdgeInsets.symmetric(horizontal: 1),
                                      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: StitchTokens.obsidian, borderRadius: BorderRadius.circular(6)),
                                    child: Text('RAK ${item.rak}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, fontFeatures: kIndoPackTabular, color: Colors.white)),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(item.kode, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFeatures: kIndoPackTabular, color: StitchTokens.muted)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(item.customer, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                              Text(item.spesifikasi, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: StitchTokens.muted)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: accent.withValues(alpha: 0.25)),
                          ),
                          child: Text(
                            item.statusLabel,
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: isWarn ? StitchTokens.warningInk : StitchTokens.info),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 16,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Column(
                    children: [
                      Expanded(child: Container(color: topGrad[1])),
                      Expanded(child: Container(color: StitchTokens.surfaceSubtle)),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: CustomPaint(size: const Size(double.infinity, 1), painter: _ScreenDashedPainter()),
                  ),
                  Positioned(
                    left: -8,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(color: StitchTokens.canvas, shape: BoxShape.circle, border: Border.all(color: StitchTokens.border)),
                    ),
                  ),
                  Positioned(
                    right: -8,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(color: StitchTokens.canvas, shape: BoxShape.circle, border: Border.all(color: StitchTokens.border)),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              color: StitchTokens.surfaceSubtle,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${angka(item.tarikan)} / ${angka(item.batasTarikan)} Tarikan',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFeatures: kIndoPackTabular, color: StitchTokens.muted),
                  ),
                  if (isWarn)
                    FilledButton(
                      onPressed: onAction,
                      style: FilledButton.styleFrom(
                        backgroundColor: StitchTokens.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Catat Afdruk Ulang', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    )
                  else
                    OutlinedButton(
                      onPressed: onAction,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        side: const BorderSide(color: StitchTokens.border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Cuci / Pindah Rak', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScreenDashedPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = StitchTokens.borderDashed
      ..strokeWidth = 1;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset((x + 5).clamp(0, size.width), 0), p);
      x += 9;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
