import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/payment_methods.dart';
import '../format.dart';

class Interactive3DBankCardStack extends StatefulWidget {
  const Interactive3DBankCardStack({
    super.key,
    required this.totalSaldo,
    required this.rekeningAktif,
    required this.saldoPerRekening,
    this.rekeningUtama,
    this.onCatatKas,
    this.onActiveChanged,
  });

  final double totalSaldo;
  final List<PaymentMethod> rekeningAktif;
  final PaymentMethod? rekeningUtama;
  final Map<String, double> saldoPerRekening;
  final void Function(PaymentMethod? active)? onCatatKas;
  final ValueChanged<PaymentMethod?>? onActiveChanged;

  @override
  State<Interactive3DBankCardStack> createState() => _Interactive3DBankCardStackState();
}

class _Interactive3DBankCardStackState extends State<Interactive3DBankCardStack> {
  late List<PaymentMethod> _deck;

  @override
  void initState() {
    super.initState();
    _syncDeck();
  }

  @override
  void didUpdateWidget(covariant Interactive3DBankCardStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rekeningAktif.length != widget.rekeningAktif.length ||
        oldWidget.rekeningUtama?.id != widget.rekeningUtama?.id) {
      _syncDeck();
    }
  }

  void _syncDeck() {
    final list = [...widget.rekeningAktif];
    if (widget.rekeningUtama != null) {
      final idx = list.indexWhere((m) => m.id == widget.rekeningUtama!.id);
      if (idx > 0) {
        final utama = list.removeAt(idx);
        list.insert(0, utama);
      }
    }
    _deck = list;
  }

  void _promoteToFront(int deckIndex) {
    if (deckIndex <= 0 || deckIndex >= _deck.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      final picked = _deck.removeAt(deckIndex);
      _deck.insert(0, picked);
    });
    widget.onActiveChanged?.call(_deck.firstOrNull);
  }

  void _cycleNext() {
    if (_deck.length <= 1) return;
    HapticFeedback.selectionClick();
    setState(() {
      final front = _deck.removeAt(0);
      _deck.add(front);
    });
    widget.onActiveChanged?.call(_deck.firstOrNull);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _deck.take(3).toList();
    if (visible.isEmpty) {
      return _buildSingleCard(
        rek: null,
        depth: 0,
        topOffset: 0,
        scale: 1.0,
        totalSaldo: widget.totalSaldo,
        bankCount: 0,
      );
    }

    final topBase = (visible.length - 1) * 26.0;
    final stackHeight = topBase + 168.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: stackHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Render back-to-front so depth 0 is on top.
              for (var depth = visible.length - 1; depth >= 0; depth--)
                (() {
                  final topOffset = (visible.length - 1 - depth) * 26.0;
                  final scale = switch (depth) {
                    0 => 1.0,
                    1 => 0.95,
                    _ => 0.90,
                  };
                  final rek = visible[depth];
                  return AnimatedPositioned(
                    key: ValueKey(rek.id),
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutCubic,
                    top: topOffset,
                    left: 0,
                    right: 0,
                    child: AnimatedScale(
                      scale: scale,
                      alignment: Alignment.topCenter,
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      child: GestureDetector(
                        onTap: depth == 0 ? null : () => _promoteToFront(depth),
                        onVerticalDragEnd: depth == 0 && visible.length > 1
                            ? (details) {
                                if ((details.primaryVelocity ?? 0).abs() > 140) _cycleNext();
                              }
                            : null,
                        child: _buildSingleCard(
                          rek: rek,
                          depth: depth,
                          topOffset: topOffset,
                          scale: scale,
                          totalSaldo: widget.totalSaldo,
                          bankCount: widget.rekeningAktif.length,
                        ),
                      ),
                    ),
                  );
                })(),
            ],
          ),
        ),
        if (visible.length > 1) ...[
          const SizedBox(height: 6),
          const Text(
            'Ketuk kartu di belakang untuk ganti rekening aktif',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF52525B)),
          ),
        ],
      ],
    );
  }

  Widget _buildSingleCard({
    required PaymentMethod? rek,
    required int depth,
    required double topOffset,
    required double scale,
    required double totalSaldo,
    required int bankCount,
  }) {
    final theme = _bankTheme(rek);
    final saldo = rek == null ? totalSaldo : (widget.saldoPerRekening[rek.id] ?? 0.0);
    final last4 = _last4(rek);
    final title = rek?.nama ?? 'Kas & Rekening';
    final headerText = last4.isEmpty ? title : '$title • $last4';

    return Container(
      height: 164,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: theme.gradient),
        border: Border.all(color: Colors.white.withValues(alpha: depth == 0 ? 0.22 : 0.14)),
        boxShadow: depth == 0
            ? [BoxShadow(color: theme.shadow, blurRadius: 24, offset: const Offset(0, 12))]
            : const [BoxShadow(color: Color(0x180F172A), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -24,
            top: -28,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.accent.withValues(alpha: 0.16),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      theme.badge,
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.4),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      headerText,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (depth == 0)
                    Icon(Icons.memory_rounded, size: 20, color: Colors.white.withValues(alpha: 0.8))
                  else
                    Text(
                      rpRingkas(saldo),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                ],
              ),
              const Spacer(),
              const Text('Saldo Aktif Rekening', style: TextStyle(fontSize: 11, color: Color(0xFFDCEBFF))),
              const SizedBox(height: 2),
              Text(
                rp(saldo),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.4,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Total Likuid ${bankCount > 0 ? bankCount : 1} Bank: ${rpRingkas(totalSaldo)}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFDCEBFF)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (widget.onCatatKas != null && depth == 0)
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => widget.onCatatKas!(rek),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          child: Text(
                            '+ Catat Kas',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: theme.gradient.first),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _last4(PaymentMethod? rek) {
    final no = (rek?.nomorRekening ?? '').replaceAll(RegExp(r'\D'), '');
    if (no.length >= 4) return no.substring(no.length - 4);
    return no;
  }

  _BankVisualTheme _bankTheme(PaymentMethod? rek) {
    final s = '${rek?.nama ?? ''} ${rek?.kodeAkun ?? ''}'.toUpperCase();
    if (s.contains('BCA')) {
      return const _BankVisualTheme(
        badge: 'BCA',
        gradient: [Color(0xFF00529C), Color(0xFF003875)],
        accent: Colors.white,
        shadow: Color(0x4700529C),
      );
    }
    if (s.contains('MANDIRI')) {
      return const _BankVisualTheme(
        badge: 'MANDIRI',
        gradient: [Color(0xFF003D79), Color(0xFF00264D)],
        accent: Color(0xFFF59E0B),
        shadow: Color(0x47003D79),
      );
    }
    if (s.contains('BRI')) {
      return const _BankVisualTheme(
        badge: 'BRI',
        gradient: [Color(0xFF0284C7), Color(0xFF00529C)],
        accent: Color(0xFFF97316),
        shadow: Color(0x470284C7),
      );
    }
    return const _BankVisualTheme(
      badge: 'KAS',
      gradient: [Color(0xFF18181B), Color(0xFF27272A)],
      accent: Color(0xFF9B0B24),
      shadow: Color(0x3818181B),
    );
  }
}

class _BankVisualTheme {
  const _BankVisualTheme({
    required this.badge,
    required this.gradient,
    required this.accent,
    required this.shadow,
  });

  final String badge;
  final List<Color> gradient;
  final Color accent;
  final Color shadow;
}
