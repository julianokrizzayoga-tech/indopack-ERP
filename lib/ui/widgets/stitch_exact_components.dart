// Konversi 1:1 komponen HTML/Tailwind Stitch 03_Beranda_Command_Center ke Flutter.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/entities.dart';
import '../../core/payment_methods.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart' show GK, NavItem;
import '../nav.dart';
import 'bento_effects.dart';

/// Token warna persis Tailwind config Stitch IndoPack Mobile ERP UI.
abstract final class StitchTokens {
  static const canvas = Color(0xFFE8ECF2);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSubtle = Color(0xFFF3F5F8);
  static const border = Color(0xFFD5DCE4);
  static const borderDashed = Color(0xFFCBD5E1);
  static const obsidian = Color(0xFF18181B);
  static const navIsland = Color(0xFF141518);
  static const muted = Color(0xFF52525B);
  static const primary = Color(0xFF9B0B24);
  static const primaryDeep = Color(0xFF6B0718);
  static const primaryContainer = Color(0xFFFEF2F2);
  static const stubRose = Color(0xFFFDF2F4);
  static const success = Color(0xFF0D8A4E);
  static const successContainer = Color(0xFFECFDF3);
  static const successDeep = Color(0xFF065F46);
  static const successLight = Color(0xFF6EE7B7);
  static const warning = Color(0xFFD97706);
  static const warningContainer = Color(0xFFFEF3C7);
  static const warningInk = Color(0xFF92400E);
  static const info = Color(0xFF2563EB);
  static const infoContainer = Color(0xFFEFF6FF);
  static const bankBca = Color(0xFF0060AF);
  static const bankMandiri = Color(0xFF003D79);
  static const bankMandiriGold = Color(0xFFFFB81C);
  static const bankBri = Color(0xFF00529C);
}

// ───────────────────────── Logo Resmi Full-Bleed ─────────────────────────

class StitchLogoAvatar extends StatelessWidget {
  const StitchLogoAvatar({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: StitchTokens.surface,
        shape: BoxShape.circle,
        border: Border.all(color: StitchTokens.border, width: 1),
      ),
      child: ClipOval(
        child: Transform.scale(
          scale: 1.18,
          child: Image.asset(
            'assets/images/logo_indopack.png',
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              color: StitchTokens.primary,
              alignment: Alignment.center,
              child: const Text(
                'IP',
                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── 1. Top Header (64px) ─────────────────────────

class StitchTopAppBar extends StatelessWidget {
  const StitchTopAppBar({
    super.key,
    required this.greetingTitle,
    required this.subtitle,
    required this.notifCount,
    this.avatarInitials,
    this.onAvatarTap,
    this.syncOnline,
    this.syncPending = 0,
    this.onSyncTap,
  });

  final String greetingTitle;
  final String subtitle;
  final int notifCount;
  final String? avatarInitials;
  final VoidCallback? onAvatarTap;
  final bool? syncOnline;
  final int syncPending;
  final VoidCallback? onSyncTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(children: [
            const StitchLogoAvatar(size: 40),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  greetingTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: StitchTokens.obsidian, height: 1.25),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: notifCount > 0 ? 'Notifikasi, $notifCount' : 'Notifikasi',
              excludeSemantics: true,
              child: Material(
                color: StitchTokens.surface,
                shape: const CircleBorder(side: BorderSide(color: StitchTokens.border)),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => bukaRute(context, 'notifikasi'),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Stack(alignment: Alignment.center, children: [
                      const Icon(Icons.notifications_none_rounded, size: 20, color: StitchTokens.obsidian),
                      if (notifCount > 0)
                        Positioned(
                          top: 8,
                          right: 9,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: StitchTokens.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: StitchTokens.surface, width: 1.5),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
            if (avatarInitials != null && avatarInitials!.trim().isNotEmpty) ...[
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Profil staf',
                excludeSemantics: true,
                child: Material(
                  color: StitchTokens.obsidian,
                  shape: const CircleBorder(side: BorderSide(color: StitchTokens.border)),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onAvatarTap ?? () => pindahTab?.call(3),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Center(
                        child: Text(
                          avatarInitials!.trim().toUpperCase(),
                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ]),
        ),
        if (syncOnline == false || syncPending > 0) ...[
          const SizedBox(height: 6),
          VpsSyncStatusPill(
            online: syncOnline ?? true,
            pendingCount: syncPending,
            onTap: onSyncTap,
          ),
        ],
      ],
    );
  }
}

// ───────────────────────── Dynamic Island Bottom Nav (#141518, radius 33) ─────────────────────────

class FloatingDynamicIslandNav extends StatelessWidget {
  const FloatingDynamicIslandNav({
    super.key,
    required this.items,
    required this.index,
    required this.onTap,
    this.onAdd,
  });

  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final hasCenterAdd = onAdd != null && items.length >= 4;
    final slotCount = hasCenterAdd ? items.length + 1 : items.length;
    final activeSlot = hasCenterAdd ? (index >= 2 ? index + 1 : index) : index;

    Widget buildSlot(int slot) {
      if (hasCenterAdd && slot == 2) {
        return Expanded(
          child: Semantics(
            button: true,
            label: 'Buat baru',
            child: Tooltip(
              message: 'Buat baru',
              child: BentoTapScale(
                onTap: onAdd,
                child: Center(
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                    ),
                    child: const Icon(Icons.add_rounded, size: 22, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      final itemIndex = hasCenterAdd && slot > 2 ? slot - 1 : slot;
      final it = items[itemIndex];
      final on = itemIndex == index;

      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          label: it.badge > 0 ? '${it.label}, ${it.badge}' : it.label,
          excludeSemantics: true,
          child: Tooltip(
            message: it.label,
            child: BentoTapScale(
              onTap: () => onTap(itemIndex),
              child: SizedBox(
                height: 60,
                child: Center(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: on ? 0.0 : 1.0,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(it.icon, size: 22, color: const Color(0xFFCBD5E1)),
                        if (it.badge > 0)
                          Positioned(
                            top: -5,
                            right: -9,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5),
                              constraints: const BoxConstraints(minWidth: 16),
                              decoration: BoxDecoration(color: StitchTokens.primary, borderRadius: BorderRadius.circular(99)),
                              child: Text(
                                it.badge > 99 ? '99+' : '${it.badge}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, height: 1.4),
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
        ),
      );
    }

    final activeItem = items[index.clamp(0, items.length - 1)];

    return Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, bottom + 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          const hPad = 10.0;
          final innerW = (w - hPad * 2).clamp(1.0, double.infinity);
          final slotW = slotCount > 0 ? innerW / slotCount : innerW;
          const r = 22.0;
          const notchHalfW = 26.0;
          final rawCenterX = hPad + slotW * (activeSlot + 0.5);
          final targetCenterX = rawCenterX.clamp(r + notchHalfW + 2, w - r - notchHalfW - 2);

          return TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: targetCenterX, end: targetCenterX),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            builder: (context, notchCenterX, _) {
              final clampedX = notchCenterX.clamp(r + notchHalfW + 2, w - r - notchHalfW - 2);
              return SizedBox(
                height: 60,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _LiquidNotchCapsulePainter(centerX: clampedX),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: hPad),
                      child: Row(children: [for (var s = 0; s < slotCount; s++) buildSlot(s)]),
                    ),
                    Positioned(
                      left: clampedX - 24,
                      top: -14,
                      child: IgnorePointer(
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: StitchTokens.primary,
                            shape: BoxShape.circle,
                            boxShadow: const [
                              BoxShadow(color: Color(0x619B0B24), blurRadius: 16, offset: Offset(0, 6)),
                            ],
                          ),
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Icon(activeItem.iconOn, size: 22, color: Colors.white),
                              if (activeItem.badge > 0)
                                Positioned(
                                  top: -3,
                                  right: -3,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5),
                                    constraints: const BoxConstraints(minWidth: 16),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(color: StitchTokens.primary, width: 1.2),
                                    ),
                                    child: Text(
                                      activeItem.badge > 99 ? '99+' : '${activeItem.badge}',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(color: StitchTokens.primary, fontSize: 9.5, fontWeight: FontWeight.w800, height: 1.35),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _LiquidNotchCapsulePainter extends CustomPainter {
  const _LiquidNotchCapsulePainter({required this.centerX});
  final double centerX;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const r = 22.0;
    const notchHalfW = 26.0;
    const notchDepth = 23.0;
    final cx = centerX.clamp(r + notchHalfW + 2, w - r - notchHalfW - 2);

    final path = Path()
      ..moveTo(r, 0)
      ..lineTo(cx - notchHalfW, 0)
      ..cubicTo(
        cx - notchHalfW * 0.58,
        0,
        cx - notchHalfW * 0.45,
        notchDepth,
        cx,
        notchDepth,
      )
      ..cubicTo(
        cx + notchHalfW * 0.45,
        notchDepth,
        cx + notchHalfW * 0.58,
        0,
        cx + notchHalfW,
        0,
      )
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: const Radius.circular(r))
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: const Radius.circular(r))
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))
      ..lineTo(0, r)
      ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
      ..close();

    canvas.drawShadow(path, const Color(0x3D0F172A), 14, false);
    canvas.drawPath(path, Paint()..color = const Color(0xFF141518));
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _LiquidNotchCapsulePainter oldDelegate) => oldDelegate.centerX != centerX;
}

// ───────────────────────── 1b. Live Factory & Delivery Activity Pill ─────────────────────────

class LiveFactoryActivityPill extends StatelessWidget {
  const LiveFactoryActivityPill({
    super.key,
    required this.label,
    required this.progress,
    required this.active,
    this.onTap,
  });

  final String label;
  final double progress;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pct = (progress.clamp(0.0, 1.0) * 100).round();
    final dotColor = active ? StitchTokens.successLight : const Color(0xFFF59E0B);
    return BentoTapScale(
      onTap: onTap,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [BoxShadow(color: Color(0x380F172A), offset: Offset(0, 8), blurRadius: 20)],
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            BreathingBeaconDot(color: dotColor, size: 10, active: active),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 28,
                height: 28,
                child: CustomPaint(
                  painter: _RadialRingPainter(
                    progress: progress.clamp(0.0, 1.0),
                    activeColor: active ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
                  ),
                  child: Center(
                    child: Text('$pct%', style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ]),
          ),
        ),
    );
  }
}

class _RadialRingPainter extends CustomPainter {
  _RadialRingPainter({required this.progress, required this.activeColor});
  final double progress;
  final Color activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = (math.min(size.width, size.height) - 3) / 2;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8,
    );
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -math.pi / 2,
        progress * 2 * math.pi,
        false,
        Paint()
          ..color = activeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadialRingPainter old) =>
      old.progress != progress || old.activeColor != activeColor;
}

// ───────────────────────── 4. Pemasukan (#ECFDF3) & Pengeluaran (#FEF2F2) + Sparklines ─────────────────────────

class BentoSparklineCard extends StatelessWidget {
  const BentoSparklineCard({
    super.key,
    required this.isIncome,
    required this.valueText,
    required this.series,
    this.title,
    this.onTap,
  });

  final bool isIncome;
  final String valueText;
  final List<double> series;
  final String? title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = isIncome ? StitchTokens.successContainer : StitchTokens.primaryContainer;
    final border = isIncome ? StitchTokens.success.withValues(alpha: 0.25) : StitchTokens.primary.withValues(alpha: 0.2);
    final accent = isIncome ? StitchTokens.success : StitchTokens.primary;
    final textCol = isIncome ? StitchTokens.successDeep : StitchTokens.primary;

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.08), offset: const Offset(0, 6), blurRadius: 16)],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Expanded(
                  child: Text(
                    title ?? (isIncome ? 'Pemasukan' : 'Pengeluaran'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textCol),
                  ),
                ),
                Container(
                  width: 28,
                  height: 28,
                  decoration: const BoxDecoration(color: StitchTokens.surface, shape: BoxShape.circle),
                  child: Icon(
                    isIncome ? Icons.south_west_rounded : Icons.north_east_rounded,
                    size: 16,
                    color: textCol,
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(valueText, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: textCol)),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 26,
                width: double.infinity,
                child: CustomPaint(painter: _SparklinePainter(points: series, color: accent)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.points, required this.color});
  final List<double> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final data = points.length >= 2 ? points : const [0.0, 0.25, 0.18, 0.42, 0.35, 0.65, 0.55];
    final maxV = data.fold(0.0, math.max);
    final minV = data.fold(data.first, math.min);
    final span = math.max(1e-6, maxV - minV);
    final norm = [for (final v in data) maxV == 0 ? 0.15 : 0.15 + ((v - minV) / span) * 0.78];

    final path = Path();
    final coords = <Offset>[];
    final step = size.width / (norm.length - 1);
    for (var i = 0; i < norm.length; i++) {
      coords.add(Offset(i * step, size.height * (1 - norm[i])));
    }
    path.moveTo(coords.first.dx, coords.first.dy);
    for (var i = 0; i < coords.length - 1; i++) {
      final p0 = coords[i];
      final p1 = coords[i + 1];
      final mx = (p0.dx + p1.dx) / 2;
      path.cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter old) => old.points != points || old.color != color;
}

// ───────────────────────── 6b. Ringkasan Pergerakan Barang (Hari Ini | 30 Hari) ─────────────────────────

class StockMovementSummaryCard extends StatefulWidget {
  const StockMovementSummaryCard({
    super.key,
    required this.masukHariIni,
    required this.keluarHariIni,
    required this.masuk30Hari,
    required this.keluar30Hari,
    required this.batchMasukCount,
    required this.sjKeluarCount,
  });

  final int masukHariIni;
  final int keluarHariIni;
  final int masuk30Hari;
  final int keluar30Hari;
  final int batchMasukCount;
  final int sjKeluarCount;

  @override
  State<StockMovementSummaryCard> createState() => _StockMovementSummaryCardState();
}

class _StockMovementSummaryCardState extends State<StockMovementSummaryCard> {
  bool _thirtyDays = false;

  @override
  Widget build(BuildContext context) {
    final masuk = _thirtyDays ? widget.masuk30Hari : widget.masukHariIni;
    final keluar = _thirtyDays ? widget.keluar30Hari : widget.keluarHariIni;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: StitchTokens.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: StitchTokens.border),
        boxShadow: const [BoxShadow(color: Color(0x0A18181B), offset: Offset(0, 6), blurRadius: 16)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(
            child: Text(
              'Ringkasan Pergerakan Barang',
              maxLines: 2,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, height: 1.25, color: StitchTokens.obsidian),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: StitchTokens.surfaceSubtle, borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _TabPill(label: 'Hari Ini', selected: !_thirtyDays, onTap: () => setState(() => _thirtyDays = false)),
              _TabPill(label: '30 Hari', selected: _thirtyDays, onTap: () => setState(() => _thirtyDays = true)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => bukaRute(context, 'stock'),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: StitchTokens.successContainer, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Barang Masuk', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.successDeep)),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(color: StitchTokens.surface, shape: BoxShape.circle),
                      child: const Icon(Icons.north_east_rounded, size: 15, color: StitchTokens.successDeep),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text('+${angka(masuk)} pcs', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: StitchTokens.successDeep)),
                  const SizedBox(height: 2),
                  Text('${widget.batchMasukCount} Mutasi Masuk', style: TextStyle(fontSize: 11, color: StitchTokens.successDeep.withValues(alpha: 0.85))),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => bukaRute(context, 'stock'),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: StitchTokens.stubRose, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Barang Keluar', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.primary)),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(color: StitchTokens.surface, shape: BoxShape.circle),
                      child: const Icon(Icons.south_east_rounded, size: 15, color: StitchTokens.primary),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text('-${angka(keluar)} pcs', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: StitchTokens.primary)),
                  const SizedBox(height: 2),
                  Text('${widget.sjKeluarCount} Surat Jalan', style: TextStyle(fontSize: 11, color: StitchTokens.primary.withValues(alpha: 0.85))),
                ]),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? StitchTokens.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : StitchTokens.muted,
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── 7. Stacked 3D Bank Wallet Deck + 3-Button Action Dock ─────────────────────────

class StackedBankWalletDeck extends StatefulWidget {
  const StackedBankWalletDeck({
    super.key,
    required this.totalSaldo,
    required this.rekeningAktif,
    required this.rekeningUtama,
    required this.saldoPerRekening,
    this.growthPct,
  });

  final double totalSaldo;
  final List<PaymentMethod> rekeningAktif;
  final PaymentMethod? rekeningUtama;
  final Map<String, double> saldoPerRekening;
  final double? growthPct;

  @override
  State<StackedBankWalletDeck> createState() => _StackedBankWalletDeckState();
}

class _StackedBankWalletDeckState extends State<StackedBankWalletDeck> {
  int _frontSlot = 2; // 0 = BRI (back), 1 = Mandiri (mid), 2 = BCA/Utama (front)

  String _kodeBank(PaymentMethod? m, String fallback) {
    if (m == null) return fallback;
    final n = m.nama.toUpperCase();
    if (n.contains('BCA')) return 'BCA';
    if (n.contains('MANDIRI')) return 'Mandiri';
    if (n.contains('BRI')) return 'BRI';
    if (n.contains('BNI')) return 'BNI';
    if (m.tunai) return 'TUNAI';
    final kata = m.nama.trim().split(RegExp(r'\s+')).first;
    return kata.substring(0, math.min(6, kata.length)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final lain = [
      for (final m in widget.rekeningAktif)
        if (widget.rekeningUtama == null || m.id != widget.rekeningUtama!.id) m,
    ];
    final slot0 = lain.length >= 2 ? lain[1] : null; // BRI back
    final slot1 = lain.isNotEmpty ? lain[0] : null; // Mandiri mid
    final slot2 = widget.rekeningUtama; // BCA/Utama front

    final slots = [
      (
        slot0,
        slot0?.nama ?? 'BRI Bisnis',
        _kodeBank(slot0, 'BRI'),
        slot0 != null ? (widget.saldoPerRekening[slot0.id] ?? 0.0) : 0.0,
        const [Color(0xFF0284C7), Color(0xFF00529C)],
        const Color(0xFFF97316),
      ),
      (
        slot1,
        slot1?.nama ?? 'Mandiri Ops',
        _kodeBank(slot1, 'Mandiri'),
        slot1 != null ? (widget.saldoPerRekening[slot1.id] ?? 0.0) : 0.0,
        const [Color(0xFF003D79), Color(0xFF00264D)],
        const Color(0xFFF59E0B),
      ),
      (
        slot2,
        slot2?.nama ?? 'BCA Utama',
        _kodeBank(slot2, 'BCA'),
        slot2 != null ? (widget.saldoPerRekening[slot2.id] ?? widget.totalSaldo) : widget.totalSaldo,
        const [Color(0xFF00529C), Color(0xFF003875)],
        const Color(0xFF38BDF8),
      ),
    ];

    final order = [
      for (var i = 0; i < 3; i++)
        if (i != _frontSlot) i,
      _frontSlot,
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Dompet Multi-Bank', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
              Text('Ketuk kartu untuk lihat detail saldo', style: TextStyle(fontSize: 12, color: StitchTokens.muted)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: StitchTokens.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: StitchTokens.border),
            ),
            child: Text(
              '${widget.rekeningAktif.isEmpty ? 1 : widget.rekeningAktif.length} Rekening Aktif',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 215,
        child: Stack(children: [
          for (var pos = 0; pos < 3; pos++)
            _buildDeckCard(
              context,
              slotIndex: order[pos],
              topOffset: pos * 28.0,
              isFront: pos == 2,
              rek: slots[order[pos]].$1,
              title: slots[order[pos]].$2,
              badge: slots[order[pos]].$3,
              balance: slots[order[pos]].$4,
              gradient: slots[order[pos]].$5,
              waveColor: slots[order[pos]].$6,
            ),
        ]),
      ),
      const SizedBox(height: 10),
      // Floating 3-Button Quick Action Dock
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: StitchTokens.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: StitchTokens.border),
          boxShadow: const [BoxShadow(color: Color(0x0F18181B), offset: Offset(0, 6), blurRadius: 16)],
        ),
        child: Row(children: [
          Expanded(
            child: _DockActionBtn(
              icon: Icons.add_rounded,
              label: 'Catat Kas',
              primary: true,
              onTap: () => bukaRute(context, 'catat_kas'),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _DockActionBtn(
              icon: Icons.swap_horiz_rounded,
              label: 'Transfer Bank',
              iconColor: StitchTokens.info,
              onTap: () => bukaRute(context, 'transfer'),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _DockActionBtn(
              icon: Icons.fact_check_outlined,
              label: 'Rekonsiliasi',
              iconColor: StitchTokens.successDeep,
              onTap: () => bukaRute(context, 'rekonsiliasi'),
            ),
          ),
        ]),
      ),
    ]);
  }

  Widget _buildDeckCard(
    BuildContext context, {
    required int slotIndex,
    required double topOffset,
    required bool isFront,
    required PaymentMethod? rek,
    required String title,
    required String badge,
    required double balance,
    required List<Color> gradient,
    required Color waveColor,
  }) {
    final rekNum = rek?.nomorRekening.trim() ?? '';
    final tail = rekNum.length >= 4 ? rekNum.substring(rekNum.length - 4) : (rek?.jenis ?? '8821');

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      top: topOffset,
      left: 0,
      right: 0,
      height: 158,
      child: GestureDetector(
        onTap: () => setState(() => _frontSlot = slotIndex),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: gradient),
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [BoxShadow(color: Color(0x4000264D), offset: Offset(0, -4), blurRadius: 14)],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            Positioned.fill(
              child: CustomPaint(painter: _BankCardWavePainter(waveColor: waveColor, showCircle: isFront)),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, isFront ? 14 : 10, 16, 14),
              child: isFront
                  ? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Row(children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: StitchTokens.surface, borderRadius: BorderRadius.circular(8)),
                          child: Text(badge, style: TextStyle(color: gradient.first, fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const _EmvChipIcon(),
                      ]),
                      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Total Saldo Likuid Gabungan', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11)),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(rp(balance), style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                            ),
                          ]),
                        ),
                        if (widget.growthPct != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
                            child: Text(
                              '${widget.growthPct! >= 0 ? '↗ +' : '↘ −'}${persen(widget.growthPct!.abs())}',
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                            ),
                          ),
                      ]),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text('•••• •••• $tail', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11, fontWeight: FontWeight.w600)),
                        GestureDetector(
                          onTap: () => bukaRute(context, 'catat_kas'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(color: StitchTokens.surface, borderRadius: BorderRadius.circular(12)),
                            child: Text('+ Catat Kas', style: TextStyle(color: gradient.first, fontSize: 11, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ]),
                    ])
                  : Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Row(children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: StitchTokens.surface, borderRadius: BorderRadius.circular(6)),
                          child: Text(badge, style: TextStyle(color: gradient.first, fontSize: 10, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 6),
                        Text('$title · $tail', style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: 11, fontWeight: FontWeight.w600)),
                      ]),
                      Text(rpRingkas(balance), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                    ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _DockActionBtn extends StatelessWidget {
  const _DockActionBtn({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: primary ? StitchTokens.primary : StitchTokens.surfaceSubtle,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          height: 40,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 15, color: primary ? Colors.white : (iconColor ?? StitchTokens.obsidian)),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: primary ? Colors.white : StitchTokens.obsidian,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _BankCardWavePainter extends CustomPainter {
  const _BankCardWavePainter({required this.waveColor, required this.showCircle});
  final Color waveColor;
  final bool showCircle;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = waveColor.withValues(alpha: 0.2);
    if (showCircle) {
      canvas.drawCircle(Offset(size.width * 0.86, size.height * 0.14), 56, p);
    }
    final path = Path()
      ..moveTo(0, size.height * 0.72)
      ..quadraticBezierTo(size.width * 0.3, size.height * 0.42, size.width * 0.6, size.height * 0.68)
      ..quadraticBezierTo(size.width * 0.85, size.height * 0.86, size.width, size.height * 0.52)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _BankCardWavePainter old) => old.waveColor != waveColor || old.showCircle != showCircle;
}

class _EmvChipIcon extends StatelessWidget {
  const _EmvChipIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 22,
      decoration: BoxDecoration(
        color: const Color(0xFFFDE68A),
        borderRadius: BorderRadius.circular(5),
      ),
      child: CustomPaint(painter: _ChipGridPainter()),
    );
  }
}

class _ChipGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFB45309)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(size.width * 0.33, 0), Offset(size.width * 0.33, size.height), p);
    canvas.drawLine(Offset(size.width * 0.66, 0), Offset(size.width * 0.66, size.height), p);
    canvas.drawLine(Offset(0, size.height * 0.35), Offset(size.width * 0.33, size.height * 0.35), p);
    canvas.drawLine(Offset(size.width * 0.66, size.height * 0.35), Offset(size.width, size.height * 0.35), p);
    canvas.drawLine(Offset(0, size.height * 0.68), Offset(size.width * 0.33, size.height * 0.68), p);
    canvas.drawLine(Offset(size.width * 0.66, size.height * 0.68), Offset(size.width, size.height * 0.68), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ───────────────────────── 8. Elongated 6-Month Chart (210dp + Y-Axis + Floating Tooltip + Donut) ─────────────────────────

class TallCashflowBarChartCard extends StatelessWidget {
  const TallCashflowBarChartCard({
    super.key,
    required this.labels,
    required this.masuk,
    required this.keluar,
    required this.kategoriKeluar,
    required this.totalKeluar,
    required this.periodLabel,
  });

  final List<String> labels;
  final List<double> masuk;
  final List<double> keluar;
  final List<(String nama, double nominal, int persen)> kategoriKeluar;
  final double totalKeluar;
  final String periodLabel;

  static const _donutColors = [
    StitchTokens.primary,
    StitchTokens.obsidian,
    StitchTokens.success,
    StitchTokens.warning,
  ];

  @override
  Widget build(BuildContext context) {
    final maxBar = math.max(1.0, [...masuk, ...keluar].fold(0.0, math.max));
    var peakIdx = labels.isEmpty ? 0 : labels.length - 1;
    double peakVal = -1;
    for (var i = 0; i < labels.length; i++) {
      final v = math.max(masuk[i], keluar[i]);
      if (v > peakVal) {
        peakVal = v;
        peakIdx = i;
      }
    }
    final peakLabel = labels.isEmpty ? '-' : labels[peakIdx];
    final peakIn = labels.isEmpty ? 0.0 : masuk[peakIdx];
    final peakOut = labels.isEmpty ? 0.0 : keluar[peakIdx];

    return Container(
      decoration: BoxDecoration(
        color: StitchTokens.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: StitchTokens.border),
        boxShadow: const [BoxShadow(color: Color(0x0A18181B), offset: Offset(0, 6), blurRadius: 16)],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => bukaRute(context, 'grafik:arusKas'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Arus Kas & Biaya', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                    Text(
                      '6 bulan terakhir · $periodLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: StitchTokens.muted),
                    ),
                  ]),
                ),
                const Row(mainAxisSize: MainAxisSize.min, children: [
                  _DotLegend(StitchTokens.success, 'Masuk'),
                  SizedBox(width: 10),
                  _DotLegend(StitchTokens.primary, 'Keluar'),
                ]),
              ]),
              const SizedBox(height: 14),
              // 210dp Plot Area with Y-Axis Labels + Dashed Grid + Floating Tooltip Callout
              SizedBox(
                height: 210,
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 24, right: 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(rpRingkas(maxBar), style: const TextStyle(fontSize: 10, color: StitchTokens.muted)),
                        Text(rpRingkas(maxBar * 0.66), style: const TextStyle(fontSize: 10, color: StitchTokens.muted)),
                        Text(rpRingkas(maxBar * 0.33), style: const TextStyle(fontSize: 10, color: StitchTokens.muted)),
                        const Text('Rp 0', style: TextStyle(fontSize: 10, color: StitchTokens.muted)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Stack(children: [
                      Positioned.fill(
                        bottom: 24,
                        child: CustomPaint(painter: _DashedGridPainter(color: StitchTokens.borderDashed)),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: StitchTokens.obsidian,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: const [BoxShadow(color: Color(0x3318181B), offset: Offset(0, 6), blurRadius: 12)],
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(peakLabel, style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 10, fontWeight: FontWeight.w600)),
                            Text('+${rpRingkas(peakIn)}', style: const TextStyle(color: StitchTokens.successLight, fontSize: 10.5, fontWeight: FontWeight.w700)),
                            Text('-${rpRingkas(peakOut)}', style: const TextStyle(color: StitchTokens.primaryContainer, fontSize: 10.5, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                      Positioned.fill(
                        top: 34,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < labels.length; i++)
                              Expanded(
                                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Container(
                                        width: 10,
                                        height: math.max(6.0, (masuk[i] / maxBar) * 142),
                                        decoration: BoxDecoration(
                                          color: i == peakIdx ? StitchTokens.success : StitchTokens.success.withValues(alpha: 0.75),
                                          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Container(
                                        width: 10,
                                        height: math.max(6.0, (keluar[i] / maxBar) * 142),
                                        decoration: BoxDecoration(
                                          color: i == peakIdx ? StitchTokens.primary : StitchTokens.primary.withValues(alpha: 0.75),
                                          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    labels[i],
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: i == peakIdx ? FontWeight.w700 : FontWeight.w500,
                                      color: i == peakIdx ? StitchTokens.primary : StitchTokens.muted,
                                    ),
                                  ),
                                ]),
                              ),
                          ],
                        ),
                      ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: StitchTokens.border),
              const SizedBox(height: 14),
              Row(children: [
                SizedBox(
                  width: 92,
                  height: 92,
                  child: CustomPaint(
                    painter: _DonutPainter(
                      [
                        for (var i = 0; i < kategoriKeluar.length; i++)
                          (kategoriKeluar[i].$2, _donutColors[i % _donutColors.length]),
                      ],
                      trackColor: StitchTokens.surfaceSubtle,
                    ),
                    child: Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('Keluar', style: TextStyle(fontSize: 10, color: StitchTokens.muted)),
                        Text(ringkas(totalKeluar), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: StitchTokens.obsidian)),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: kategoriKeluar.isEmpty
                      ? const Text('Belum ada pengeluaran tercatat di periode ini.', style: TextStyle(fontSize: 12, color: StitchTokens.muted))
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < kategoriKeluar.length; i++) ...[
                              if (i > 0) const SizedBox(height: 6),
                              Row(children: [
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(color: _donutColors[i % _donutColors.length], shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    kategoriKeluar[i].$1,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, color: StitchTokens.obsidian),
                                  ),
                                ),
                                Text('${kategoriKeluar[i].$3}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: StitchTokens.obsidian)),
                              ]),
                            ],
                          ],
                        ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _DotLegend extends StatelessWidget {
  const _DotLegend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: StitchTokens.muted)),
      ]);
}

class _DashedGridPainter extends CustomPainter {
  _DashedGridPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (final frac in [0.0, 0.33, 0.66, 1.0]) {
      final y = size.height * frac;
      double x = 0;
      while (x < size.width) {
        canvas.drawLine(Offset(x, y), Offset(math.min(size.width, x + 5), y), paint);
        x += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedGridPainter old) => old.color != color;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.segments, {required this.trackColor});
  final List<(double value, Color color)> segments;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const stroke = 11.0;
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    final total = segments.fold(0.0, (a, e) => a + e.$1);
    if (total <= 0) return;

    var start = -math.pi / 2;
    for (final (value, color) in segments) {
      final sweep = (value / total) * 2 * math.pi;
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => old.segments != segments || old.trackColor != trackColor;
}

// ───────────────────────── 9. Grouped Timeline Ledger (Riwayat Transaksi Terkini) ─────────────────────────

class GroupedTransactionLedgerCard extends StatelessWidget {
  const GroupedTransactionLedgerCard({super.key, required this.transactions});
  final List<CashflowTransactionEntity> transactions;

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<CashflowTransactionEntity>>{};
    for (final t in transactions) {
      groups.putIfAbsent(t.tanggal, () => []).add(t);
    }

    return Container(
      decoration: BoxDecoration(
        color: StitchTokens.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: StitchTokens.border),
        boxShadow: const [BoxShadow(color: Color(0x0A18181B), offset: Offset(0, 6), blurRadius: 16)],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(children: [
            const Expanded(
              child: Text('Riwayat Transaksi Terkini', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
            ),
            InkWell(
              onTap: () => bukaRute(context, 'cashflow'),
              child: const Text('Lihat Semua →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: StitchTokens.primary)),
            ),
          ]),
        ),
        const Divider(height: 1, color: StitchTokens.border),
        if (transactions.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Belum ada transaksi arus kas.', style: TextStyle(fontSize: 12, color: StitchTokens.muted)),
          )
        else
          for (final entry in groups.entries) ...[
            _DateGroupSubheader(tanggal: entry.key, rows: entry.value),
            for (var i = 0; i < entry.value.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: StitchTokens.border),
              _GroupedTxRow(entry.value[i]),
            ],
          ],
      ]),
    );
  }
}

class _DateGroupSubheader extends StatelessWidget {
  const _DateGroupSubheader({required this.tanggal, required this.rows});
  final String tanggal;
  final List<CashflowTransactionEntity> rows;

  @override
  Widget build(BuildContext context) {
    final net = rows.fold(0.0, (a, t) => a + (t.tipe == 'MASUK' ? t.nominal : -t.nominal));
    final todayIso = isoTgl(DateTime.now());
    final yestIso = isoTgl(DateTime.now().subtract(const Duration(days: 1)));
    final suffix = tanggal == todayIso ? ' · Hari Ini' : (tanggal == yestIso ? ' · Kemarin' : '');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      decoration: const BoxDecoration(
        color: StitchTokens.surfaceSubtle,
        border: Border.symmetric(horizontal: BorderSide(color: StitchTokens.border)),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text('${tglDari(tanggal)}$suffix', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
        Text(
          '${net >= 0 ? '+' : '−'}${rp(net.abs())}',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: net >= 0 ? StitchTokens.successDeep : StitchTokens.primary),
        ),
      ]),
    );
  }
}

class _GroupedTxRow extends StatelessWidget {
  const _GroupedTxRow(this.t);
  final CashflowTransactionEntity t;

  @override
  Widget build(BuildContext context) {
    final masuk = t.tipe == 'MASUK';
    final judul = t.keterangan.trim().isNotEmpty ? t.keterangan.trim() : t.kategori;
    final tanda = masuk ? '+' : '−';
    final bg = masuk ? StitchTokens.successContainer : StitchTokens.primaryContainer;
    final fg = masuk ? StitchTokens.successDeep : StitchTokens.primary;

    return InkWell(
      onTap: () => bukaRute(context, 'cashflow'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: bg.withValues(alpha: 0.65), spreadRadius: 3)],
            ),
            child: Icon(masuk ? Icons.south_west_rounded : Icons.north_east_rounded, size: 18, color: fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(judul, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: StitchTokens.obsidian)),
              const SizedBox(height: 2),
              Text(t.metodePembayaran, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: StitchTokens.muted)),
            ]),
          ),
          const SizedBox(width: 8),
          Text('$tanda${rp(t.nominal)}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
        ]),
      ),
    );
  }
}

// ───────────────────────── 11. Riwayat Mutasi Barang Terbaru (IN / OUT Badges) ─────────────────────────

class RecentStockMutationCard extends StatelessWidget {
  const RecentStockMutationCard({super.key, required this.mutasi});
  final List<StockMovementEntity> mutasi;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(children: [
          const Expanded(
            child: Text(
              'Riwayat Mutasi Barang Terbaru',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
            ),
          ),
          InkWell(
            onTap: () => bukaRute(context, 'stock'),
            child: const Text('Lihat Semua ↗', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: StitchTokens.primary)),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: StitchTokens.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: StitchTokens.border),
          boxShadow: const [BoxShadow(color: Color(0x0A18181B), offset: Offset(0, 6), blurRadius: 16)],
        ),
        child: mutasi.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Belum ada mutasi barang tercatat.', style: TextStyle(fontSize: 12, color: StitchTokens.muted)),
              )
            : Column(children: [
                for (var i = 0; i < mutasi.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: StitchTokens.border),
                  _StockMutationRow(mutasi[i]),
                ],
              ]),
      ),
    ]);
  }
}

class _StockMutationRow extends StatelessWidget {
  const _StockMutationRow(this.m);
  final StockMovementEntity m;

  @override
  Widget build(BuildContext context) {
    final tipeUp = m.tipe.toUpperCase();
    final isMasuk = tipeUp == 'MASUK' || tipeUp == 'STOK_AWAL' || tipeUp == 'MASUK_PO';
    final produk = gk.db.store.products[m.kodeBarang];
    final nama = produk?.namaBarang.isNotEmpty == true ? produk!.namaBarang : m.kodeBarang;
    final tanda = isMasuk ? '+' : '−';

    return InkWell(
      onTap: () => bukaRute(context, 'produk:${m.kodeBarang}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isMasuk ? StitchTokens.successContainer : StitchTokens.stubRose,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              isMasuk ? 'IN' : 'OUT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: isMasuk ? StitchTokens.successDeep : StitchTokens.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nama, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: StitchTokens.obsidian)),
              const SizedBox(height: 2),
              Text('${m.referensi} · ${tglDari(m.tanggal)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: StitchTokens.muted)),
            ]),
          ),
          const SizedBox(width: 8),
          Text(
            '$tanda${angka(m.qty)} pcs',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: isMasuk ? StitchTokens.successDeep : StitchTokens.primary),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── Primitif Halaman Sub-Layar Stitch ─────────────────────────

class StitchHeaderIconBtn extends StatelessWidget {
  const StitchHeaderIconBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: active ? StitchTokens.primaryContainer : StitchTokens.surfaceSubtle,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: active ? StitchTokens.primary.withValues(alpha: 0.4) : StitchTokens.border),
          ),
          child: Icon(icon, size: 17, color: active ? StitchTokens.primary : StitchTokens.obsidian),
        ),
      ),
    );
  }
}

class StitchHeaderCtaPill extends StatelessWidget {
  const StitchHeaderCtaPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.color = StitchTokens.primary,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: Colors.white),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontFamily: GK.font,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StitchSubPageHeader extends StatelessWidget {
  const StitchSubPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.cta,
    this.back = true,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? cta;
  final bool back;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: const BoxDecoration(
        color: StitchTokens.surface,
        border: Border(bottom: BorderSide(color: StitchTokens.border)),
      ),
      child: Row(
        children: [
          if (back) ...[
            StitchHeaderIconBtn(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Kembali',
              onTap: () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w700, color: StitchTokens.obsidian, height: 1.2),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: GK.font, fontSize: 11, color: StitchTokens.muted),
                  ),
                ],
              ],
            ),
          ),
          for (final a in actions) ...[
            const SizedBox(width: 6),
            a,
          ],
          if (cta != null) ...[
            const SizedBox(width: 6),
            cta!,
          ],
        ],
      ),
    );
  }
}

class StitchSegmentedPill<T> extends StatelessWidget {
  const StitchSegmentedPill({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
  });

  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFDFE5EE),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: StitchTokens.border),
      ),
      child: Row(
        children: [
          for (final (v, label) in items)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
                  decoration: BoxDecoration(
                    color: v == value ? StitchTokens.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: v == value ? const [BoxShadow(color: Color(0x289B0B24), blurRadius: 8, offset: Offset(0, 2))] : null,
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: GK.font,
                      fontSize: 12.5,
                      fontWeight: v == value ? FontWeight.w700 : FontWeight.w600,
                      color: v == value ? Colors.white : StitchTokens.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class StitchFilterDropdownPill extends StatelessWidget {
  const StitchFilterDropdownPill({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: StitchTokens.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: StitchTokens.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w600, color: StitchTokens.obsidian),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: StitchTokens.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class StitchBottomSummaryDock extends StatelessWidget {
  const StitchBottomSummaryDock({
    super.key,
    required this.overline,
    required this.value,
    this.valueColor,
    required this.action,
    this.leading,
  });

  final String overline;
  final String value;
  final Color? valueColor;
  final Widget action;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: const BoxDecoration(
        color: StitchTokens.surface,
        border: Border(top: BorderSide(color: StitchTokens.border)),
        boxShadow: [BoxShadow(color: Color(0x1418181B), blurRadius: 16, offset: Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    overline.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: GK.font, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: StitchTokens.muted),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: TextStyle(fontFamily: GK.font, fontSize: 16.5, fontWeight: FontWeight.w800, color: valueColor ?? StitchTokens.obsidian),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            action,
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Pure Stitch Shared Primitives ─────────────────────────

/// Kartu putih Stitch (borderRadius 20, border hairline #D5DCE4, bayangan lembut).
class StitchCard extends StatelessWidget {
  const StitchCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 20,
    this.color,
    this.borderColor,
    this.onTap,
    this.header,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final deco = BoxDecoration(
      color: color ?? StitchTokens.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? StitchTokens.border, width: 1),
      boxShadow: const [BoxShadow(color: Color(0x0A18181B), blurRadius: 12, offset: Offset(0, 3))],
    );
    final body = header == null
        ? Padding(padding: padding, child: child)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header!,
              Padding(padding: padding, child: child),
            ],
          );
    return Container(
      decoration: deco,
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(radius), child: body),
      ),
    );
  }
}

/// Header bagian ala Stitch dengan judul tegas dan tautan kanan opsional.
class StitchSectionHeader extends StatelessWidget {
  const StitchSectionHeader(this.title, {super.key, this.actionLabel, this.onAction, this.trailing});
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: GK.font, fontSize: 14.5, fontWeight: FontWeight.w800, color: GK.ink),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          if (actionLabel != null && onAction != null)
            InkWell(
              onTap: onAction,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      actionLabel!,
                      style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: StitchTokens.primary),
                    ),
                    const SizedBox(width: 3),
                    const Icon(Icons.arrow_forward_rounded, size: 14, color: StitchTokens.primary),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Banner informasi lembut bergaya Stitch (tanpa teks abu polos di luar kartu).
class StitchInfoBanner extends StatelessWidget {
  const StitchInfoBanner({
    super.key,
    required this.text,
    this.icon = Icons.info_outline_rounded,
    this.bgColor,
    this.borderColor,
    this.textColor,
    this.trailing,
    this.onTap,
  });

  final String text;
  final IconData icon;
  final Color? bgColor;
  final Color? borderColor;
  final Color? textColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = bgColor ?? (GK.gelap ? StitchTokens.infoContainer.withValues(alpha: 0.14) : const Color(0xFFF8FAFC));
    final bd = borderColor ?? (GK.gelap ? GK.line : const Color(0xFFE2E8F0));
    final fg = textColor ?? (GK.gelap ? GK.muted : const Color(0xFF475569));
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: bd)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 17, color: textColor ?? StitchTokens.info)),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w600, height: 1.4, color: fg),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Opsi pilihan pill Stitch tanpa lingkaran radio Material.
class StitchPillChoice extends StatelessWidget {
  const StitchPillChoice({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
    this.subtitle,
    this.badge,
    this.icon,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final String? subtitle;
  final String? badge;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Material(
        color: selected ? StitchTokens.primary : GK.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(color: selected ? StitchTokens.primary : GK.line),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: selected ? Colors.white : GK.muted),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: GK.font,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : GK.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: selected ? StitchTokens.stubRose : GK.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: selected ? StitchTokens.primary : GK.line, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: selected ? StitchTokens.primary.withValues(alpha: 0.12) : GK.segBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 17, color: selected ? StitchTokens.primary : GK.muted),
                ),
                const SizedBox(width: 11),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: GK.font,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? StitchTokens.primaryDeep : GK.ink,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(subtitle!, style: TextStyle(fontFamily: GK.font, fontSize: 11.5, color: GK.muted)),
                      ),
                  ],
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 8),
                Text(
                  badge!,
                  style: TextStyle(
                    fontFamily: GK.font,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? StitchTokens.primaryDeep : GK.muted,
                  ),
                ),
              ],
              if (selected) ...[
                const SizedBox(width: 8),
                const Icon(Icons.check_circle_rounded, size: 18, color: StitchTokens.primary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Dock CTA bawah penuh gaya Stitch (putih, batas atas hairline, tombol pill merah/hijau).
class StitchBottomCta extends StatelessWidget {
  const StitchBottomCta({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.color,
    this.secondaryLabel,
    this.secondaryOnTap,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color? color;
  final String? secondaryLabel;
  final VoidCallback? secondaryOnTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final bg = color ?? StitchTokens.primary;
    final enabled = onTap != null && !busy;
    final primaryBtn = FilledButton.icon(
      onPressed: enabled ? onTap : null,
      icon: busy
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          : (icon != null ? Icon(icon, size: 18) : const SizedBox.shrink()),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: const StadiumBorder(),
        textStyle: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800),
      ),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: GK.surface,
        border: Border(top: BorderSide(color: GK.line)),
        boxShadow: const [BoxShadow(color: Color(0x0D18181B), blurRadius: 12, offset: Offset(0, -3))],
      ),
      child: secondaryLabel == null
          ? SizedBox(width: double.infinity, child: primaryBtn)
          : Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: secondaryOnTap,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: GK.ink,
                      side: BorderSide(color: GK.line),
                      minimumSize: const Size(0, 48),
                      shape: const StadiumBorder(),
                      textStyle: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    child: Text(secondaryLabel!, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: primaryBtn),
              ],
            ),
    );
  }
}

/// Pembungkus field/dropdown dengan label bersih di atas kotak (gaya Stitch, tanpa floating border cut).
class StitchFieldBox extends StatelessWidget {
  const StitchFieldBox({super.key, required this.label, required this.child, this.trailing});
  final String label;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.muted),
              ),
            ),
            if (trailing != null) ?trailing,
          ],
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

/// Kartu tiket berlubang sisi ala Stitch (header pastel dengan gelombang/ikon + garis putus + body putih).
class StitchTicketCard extends StatelessWidget {
  const StitchTicketCard({
    super.key,
    required this.header,
    required this.body,
    this.headerTint = StitchTokens.infoContainer,
    this.onTap,
  });

  final Widget header;
  final Widget body;
  final Color headerTint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return StitchCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            color: headerTint,
            child: header,
          ),
          _StitchPerforatedLine(),
          Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 14), child: body),
        ],
      ),
    );
  }
}

class _StitchPerforatedLine extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 16,
      child: Stack(
        alignment: Alignment.center,
        children: [
          LayoutBuilder(
            builder: (_, c) {
              const dashW = 5.0;
              const gapW = 4.0;
              final count = (c.maxWidth / (dashW + gapW)).floor();
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < count; i++)
                    Container(
                      width: dashW,
                      height: 1.2,
                      margin: EdgeInsets.only(right: i == count - 1 ? 0 : gapW),
                      color: StitchTokens.borderDashed,
                    ),
                ],
              );
            },
          ),
          Positioned(
            left: -8,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(color: GK.ground, shape: BoxShape.circle),
            ),
          ),
          Positioned(
            right: -8,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(color: GK.ground, shape: BoxShape.circle),
            ),
          ),
        ],
      ),
    );
  }
}
