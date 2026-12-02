// Reusable Modern Bento & Soft-Pill primitives aligned with StitchTokens.
import 'package:flutter/material.dart';

import 'stitch_exact_components.dart' show StitchTokens;

/// Shared tabular-figures helper so Rp amounts, quantities, and DD-MM-YYYY align cleanly.
const List<FontFeature> kIndoPackTabular = [FontFeature.tabularFigures()];

/// Standard white Bento card with 1px hairline border and soft diffused shadow.
class IndoPackBentoCard extends StatelessWidget {
  const IndoPackBentoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 22,
    this.backgroundColor = StitchTokens.surface,
    this.borderColor = StitchTokens.border,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color backgroundColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A18181B),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Primary Crimson Hero Card with subtle cutout accent and 3-column metrics.
class IndoPackHeroCutoutCard extends StatelessWidget {
  const IndoPackHeroCutoutCard({
    super.key,
    required this.title,
    required this.heroValue,
    required this.subtitle,
    required this.trendLabel,
    required this.metrics,
  });

  final String title;
  final String heroValue;
  final String subtitle;
  final String trendLabel;
  final List<({String label, String value})> metrics;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [StitchTokens.primary, StitchTokens.primaryDeep],
          ),
          boxShadow: [
            BoxShadow(
              color: Color(0x389B0B24),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              right: -12,
              bottom: -12,
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: StitchTokens.canvas.withValues(alpha: 0.15),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          trendLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: kIndoPackTabular,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    heroValue,
                    maxLines: 1,
                    overflow: TextOverflow.visible,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      fontFeatures: kIndoPackTabular,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      fontFeatures: kIndoPackTabular,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.only(top: 12),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                      ),
                    ),
                    child: Row(
                      children: metrics
                          .map(
                            (m) => Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white.withValues(alpha: 0.8),
                                    ),
                                  ),
                                  Text(
                                    m.value,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: kIndoPackTabular,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                    ),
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

/// Soft Amber action alert banner with right-aligned primary pill CTA.
class IndoPackActionAlertStrip extends StatelessWidget {
  const IndoPackActionAlertStrip({
    super.key,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: StitchTokens.warningContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: StitchTokens.warning.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_rounded,
            size: 20,
            color: StitchTokens.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: StitchTokens.warningInk,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(
              backgroundColor: StitchTokens.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: const StadiumBorder(),
            ),
            child: Text(
              actionLabel,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Semantic pill badge (Lunas, Menunggu ACC, Produksi, Afkir).
class IndoPackStatusBadge extends StatelessWidget {
  const IndoPackStatusBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  factory IndoPackStatusBadge.success(String label) => IndoPackStatusBadge(
        label: label,
        backgroundColor: StitchTokens.successContainer,
        foregroundColor: StitchTokens.successDeep,
      );

  factory IndoPackStatusBadge.warning(String label) => IndoPackStatusBadge(
        label: label,
        backgroundColor: StitchTokens.warningContainer,
        foregroundColor: StitchTokens.warningInk,
      );

  factory IndoPackStatusBadge.danger(String label) => IndoPackStatusBadge(
        label: label,
        backgroundColor: StitchTokens.primaryContainer,
        foregroundColor: StitchTokens.primary,
      );

  factory IndoPackStatusBadge.info(String label) => IndoPackStatusBadge(
        label: label,
        backgroundColor: StitchTokens.infoContainer,
        foregroundColor: StitchTokens.info,
      );

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          fontFeatures: kIndoPackTabular,
          color: foregroundColor,
        ),
      ),
    );
  }
}
