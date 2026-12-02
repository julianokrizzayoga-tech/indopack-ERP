// Lightweight 60fps micro-interactions & visual effects for PT IndoPack Lestari (Cool Platinum Mist #E8ECF2).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'indopack_bento_kit.dart' show kIndoPackTabular;
import 'stitch_exact_components.dart' show StitchTokens;

/// 1. Tactile Spring Press & Haptic Wrapper (1.0 -> 0.97, 110ms, lightImpact).
class BentoTapScale extends StatefulWidget {
  const BentoTapScale({
    super.key,
    required this.child,
    this.onTap,
    this.enableHaptic = true,
    this.pressedScale = 0.97,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool enableHaptic;
  final double pressedScale;

  @override
  State<BentoTapScale> createState() => _BentoTapScaleState();
}

class _BentoTapScaleState extends State<BentoTapScale> {
  bool _down = false;

  void _setDown(bool v) {
    if (_down == v || widget.onTap == null) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setDown(true),
      onTapCancel: () => _setDown(false),
      onTapUp: (_) => _setDown(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.enableHaptic) HapticFeedback.lightImpact();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// 2a. Smooth Tabular Rupiah Counter (450ms, easeOutQuart).
class AnimatedRupiahCounter extends StatelessWidget {
  const AnimatedRupiahCounter({
    super.key,
    required this.value,
    required this.formatter,
    this.style,
    this.prefix = '',
    this.maxLines = 1,
  });

  final double value;
  final String Function(double) formatter;
  final TextStyle? style;
  final String prefix;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutQuart,
      builder: (context, animated, _) {
        return Text(
          '$prefix${formatter(animated)}',
          maxLines: maxLines,
          overflow: TextOverflow.visible,
          style: (style ?? const TextStyle()).copyWith(fontFeatures: kIndoPackTabular),
        );
      },
    );
  }
}

/// 2b. Smooth Tabular Quantity Counter (450ms, easeOutQuart).
class AnimatedQtyCounter extends StatelessWidget {
  const AnimatedQtyCounter({
    super.key,
    required this.value,
    required this.formatter,
    this.style,
    this.suffix = '',
  });

  final int value;
  final String Function(int) formatter;
  final TextStyle? style;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value.toDouble()),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutQuart,
      builder: (context, animated, _) {
        return Text(
          '${formatter(animated.round())}$suffix',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: (style ?? const TextStyle()).copyWith(fontFeatures: kIndoPackTabular),
        );
      },
    );
  }
}

/// 3. Bento-Shaped Skeleton Shimmer (#DCE2EA <-> #F3F5F8).
class BentoShimmerPlaceholder extends StatefulWidget {
  const BentoShimmerPlaceholder({
    super.key,
    this.height = 96,
    this.borderRadius = 22,
    this.margin,
  });

  final double height;
  final double borderRadius;
  final EdgeInsetsGeometry? margin;

  @override
  State<BentoShimmerPlaceholder> createState() => _BentoShimmerPlaceholderState();
}

class _BentoShimmerPlaceholderState extends State<BentoShimmerPlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final color = Color.lerp(
          const Color(0xFFDCE2EA),
          const Color(0xFFF3F5F8),
          Curves.easeInOut.transform(_ctrl.value),
        )!;
        return Container(
          height: widget.height,
          margin: widget.margin,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(color: StitchTokens.border.withValues(alpha: 0.6)),
          ),
        );
      },
    );
  }
}

/// 4. Breathing Live Beacon (1.6s loop) for active machine/sync status dot.
class BreathingBeaconDot extends StatefulWidget {
  const BreathingBeaconDot({
    super.key,
    this.color = StitchTokens.successLight,
    this.size = 10,
    this.active = true,
  });

  final Color color;
  final double size;
  final bool active;

  @override
  State<BreathingBeaconDot> createState() => _BreathingBeaconDotState();
}

class _BreathingBeaconDotState extends State<BreathingBeaconDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    if (widget.active) _ctrl.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant BreathingBeaconDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.active && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      );
    }
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_ctrl.value);
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.25 + 0.45 * t),
                blurRadius: 4 + 6 * t,
                spreadRadius: 1 + 2 * t,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 5. Success Checkmark Morph + Medium Haptic on confirmation completion.
class BentoSuccessCheckBadge extends StatefulWidget {
  const BentoSuccessCheckBadge({
    super.key,
    this.label = 'Terkonfirmasi',
    this.triggerHaptic = true,
  });

  final String label;
  final bool triggerHaptic;

  @override
  State<BentoSuccessCheckBadge> createState() => _BentoSuccessCheckBadgeState();
}

class _BentoSuccessCheckBadgeState extends State<BentoSuccessCheckBadge> {
  @override
  void initState() {
    super.initState();
    if (widget.triggerHaptic) HapticFeedback.mediumImpact();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.6, end: 1.0),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: StitchTokens.successContainer,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: StitchTokens.success.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: const BoxDecoration(color: StitchTokens.success, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, size: 15, color: Colors.white),
            ),
            const SizedBox(width: 8),
            Text(
              widget.label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: StitchTokens.successDeep,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 6. Real-Time VPS Sync Pill (Online vs Offline · N Antrean).
class VpsSyncStatusPill extends StatelessWidget {
  const VpsSyncStatusPill({
    super.key,
    required this.online,
    this.pendingCount = 0,
    this.onTap,
  });

  final bool online;
  final int pendingCount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isSynced = online && pendingCount == 0;
    final bg = isSynced ? StitchTokens.successContainer : StitchTokens.warningContainer;
    final fg = isSynced ? StitchTokens.successDeep : const Color(0xFFB45309);
    final dotColor = isSynced ? StitchTokens.success : StitchTokens.warning;
    final label = isSynced
        ? 'Online'
        : (!online
            ? (pendingCount > 0 ? 'Offline · $pendingCount Antrean' : 'Offline')
            : '$pendingCount Antrean');

    return BentoTapScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: dotColor.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BreathingBeaconDot(color: dotColor, size: 7, active: isSynced),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFeatures: kIndoPackTabular,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 7. Reusable Bento Empty State Card (#FFFFFF, rounded 22px).
class BentoEmptyStateCard extends StatelessWidget {
  const BentoEmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: StitchTokens.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: StitchTokens.border),
        boxShadow: const [
          BoxShadow(color: Color(0x0A18181B), blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: StitchTokens.surfaceSubtle,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 26, color: StitchTokens.muted),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: StitchTokens.obsidian,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: StitchTokens.muted,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                onAction!();
              },
              style: FilledButton.styleFrom(
                backgroundColor: StitchTokens.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: const StadiumBorder(),
              ),
              child: Text(
                actionLabel!,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
