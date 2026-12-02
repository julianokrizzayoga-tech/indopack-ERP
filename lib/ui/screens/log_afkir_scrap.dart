// Log Limbah Afkir & Scrap (1:1 Stitch 43B_Log_Limbah_Afkir_dan_Scrap).
import 'package:flutter/material.dart';

import '../app.dart';
import '../format.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/bento_effects.dart';
import '../widgets/indopack_bento_kit.dart' show kIndoPackTabular;
import '../widgets/stitch_exact_components.dart' show StitchTokens;

class LogAfkirScrapScreen extends StatelessWidget {
  const LogAfkirScrapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Live(builder: (context) {
      final tasksReject = gk.db.store.productionTasks.values
          .where((t) => t.qtyReject > 0)
          .toList()
        ..sort((a, b) => (b.selesaiTimestamp ?? b.createdAt).compareTo(a.selesaiTimestamp ?? a.createdAt));

      final scrapMovements = gk.repo.getAllStockMovements()
          .where((m) => m.tipe.toUpperCase() == 'REJECT' || m.tipe.toUpperCase() == 'SCRAP')
          .toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

      final kasAfval = gk.db.store.cashflowTransactions.values
          .where((c) =>
              c.tipe == 'MASUK' &&
              (c.kategori.toLowerCase().contains('afval') ||
                  c.kategori.toLowerCase().contains('scrap') ||
                  c.keterangan.toLowerCase().contains('afval') ||
                  c.keterangan.toLowerCase().contains('scrap')))
          .toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

      final totalRejectPcs = tasksReject.fold<int>(0, (a, t) => a + t.qtyReject);
      final totalPoScrapPcs = scrapMovements.fold<int>(0, (a, m) => a + m.qty.round());
      final totalPcs = totalRejectPcs + totalPoScrapPcs;
      // Estimasi ~11.4 gram per cup PET/PP rata-rata untuk berat scrap kg.
      final totalKg = (totalPcs * 0.0114);
      final pctSablon = totalPcs > 0 ? (totalRejectPcs / totalPcs) : 0.68;
      final pctPo = totalPcs > 0 ? (totalPoScrapPcs / totalPcs) : 0.32;
      final potensiRp = totalKg * 8000;

      return Scaffold(
        backgroundColor: StitchTokens.canvas,
        body: SafeArea(
          child: Column(
            children: [
              // 1. Sticky Top App Bar (64px)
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
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Log Limbah Afkir & Scrap',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                          ),
                          Text(
                            'Rekap Cup Reject QC & Afval Plastik',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    BentoTapScale(
                      onTap: () => aksiRute['catat_kas']?.call(context),
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: StitchTokens.primary,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          '+ Catat Scrap',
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
                        // 2. Hero Scrap Summary & Radial Donut Breakdown Card
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: StitchTokens.surface,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: StitchTokens.border),
                            boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 16, offset: Offset(0, 6))],
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 104,
                                height: 104,
                                child: CustomPaint(
                                  painter: _ScrapDonutPainter(pctSablon: pctSablon, pctPo: pctPo),
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${totalKg.round()} kg',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: kIndoPackTabular,
                                            color: StitchTokens.obsidian,
                                          ),
                                        ),
                                        const Text(
                                          'Scrap',
                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Row(
                                          children: [
                                            CircleAvatar(radius: 5, backgroundColor: StitchTokens.primary),
                                            SizedBox(width: 6),
                                            Text('Reject Sablon', style: TextStyle(fontSize: 12, color: StitchTokens.obsidian)),
                                          ],
                                        ),
                                        Text(
                                          '${(pctSablon * 100).round()}%',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFeatures: kIndoPackTabular),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Row(
                                          children: [
                                            CircleAvatar(radius: 5, backgroundColor: StitchTokens.warning),
                                            SizedBox(width: 6),
                                            Text('Rusak Terima PO', style: TextStyle(fontSize: 12, color: StitchTokens.obsidian)),
                                          ],
                                        ),
                                        Text(
                                          '${(pctPo * 100).round()}%',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFeatures: kIndoPackTabular),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: StitchTokens.successContainer,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text('Potensi Jual Afval', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.successDeep)),
                                          Text(
                                            rp(potensiRp),
                                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, fontFeatures: kIndoPackTabular, color: StitchTokens.successDeep),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        if (tasksReject.isEmpty && kasAfval.isEmpty)
                          BentoEmptyStateCard(
                            icon: Icons.recycling_outlined,
                            title: 'Belum ada limbah afkir atau penjualan scrap',
                            message: 'Reject QC dari produksi sablon dan penjualan afval plastik akan otomatis tampil di sini.',
                            actionLabel: '+ Catat Penjualan Afval',
                            onAction: () => aksiRute['catat_kas']?.call(context),
                          )
                        else ...[
                          for (final t in tasksReject.take(25)) ...[
                            _SplitScrapTicketCard(
                              isSale: false,
                              title: 'Afkir ${t.nomorTask}',
                              subtitle: '${t.deadlineTanggal} · ${angka(t.qtyReject)} pcs (${(t.qtyReject * 0.0114).toStringAsFixed(1)} kg)',
                              badgeLabel: 'Siap Jual Pengepul',
                              description: '${t.namaBarang} · Alasan: ${(t.alasanReject ?? '').isNotEmpty ? t.alasanReject! : 'Reject QC Sablon'}',
                              footerLeftLabel: 'Estimasi Afval',
                              footerLeftValue: rp(t.qtyReject * 0.0114 * 8000),
                              primaryActionLabel: 'Jual ke Pengepul',
                              onPrimaryAction: () => aksiRute['catat_kas']?.call(context),
                              onSecondaryAction: () => bukaRute(context, 'tugas:${t.id}'),
                            ),
                            const SizedBox(height: 12),
                          ],
                          for (final c in kasAfval.take(15)) ...[
                            _SplitScrapTicketCard(
                              isSale: true,
                              title: 'Penjualan Afval · ${c.kategori}',
                              subtitle: '${c.tanggal} · ${c.sumberDana ?? 'Kas'}',
                              badgeLabel: 'Masuk Kas ✓',
                              description: c.keterangan.isNotEmpty ? c.keterangan : 'Penjualan limbah afval plastik',
                              footerLeftLabel: null,
                              footerLeftValue: '+${rp(c.nominal)}',
                              primaryActionLabel: null,
                              onPrimaryAction: null,
                              onSecondaryAction: () => bukaRute(context, 'cashflow'),
                            ),
                            const SizedBox(height: 12),
                          ],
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
    });
  }
}

class _ScrapDonutPainter extends CustomPainter {
  const _ScrapDonutPainter({required this.pctSablon, required this.pctPo});
  final double pctSablon;
  final double pctPo;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 10;
    const stroke = 15.0;
    const tau = 6.2831853;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = StitchTokens.surfaceSubtle
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    var start = -1.5707963;
    if (pctSablon > 0) {
      final sweep = tau * pctSablon.clamp(0.0, 1.0);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        Paint()
          ..color = StitchTokens.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
      start += sweep;
    }
    if (pctPo > 0) {
      final sweep = tau * pctPo.clamp(0.0, 1.0);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        Paint()
          ..color = StitchTokens.warning
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ScrapDonutPainter old) =>
      old.pctSablon != pctSablon || old.pctPo != pctPo;
}

class _SplitScrapTicketCard extends StatelessWidget {
  const _SplitScrapTicketCard({
    required this.isSale,
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.description,
    required this.footerLeftLabel,
    required this.footerLeftValue,
    required this.primaryActionLabel,
    required this.onPrimaryAction,
    required this.onSecondaryAction,
  });

  final bool isSale;
  final String title;
  final String subtitle;
  final String badgeLabel;
  final String description;
  final String? footerLeftLabel;
  final String footerLeftValue;
  final String? primaryActionLabel;
  final VoidCallback? onPrimaryAction;
  final VoidCallback onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final topGrad = isSale
        ? const [Color(0xFFECFDF3), Color(0xFFD1FAE5)]
        : const [Color(0xFFFEF2F2), Color(0xFFFEE2E2)];
    final accent = isSale ? StitchTokens.success : StitchTokens.primary;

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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: accent.withValues(alpha: 0.2)),
                              ),
                              child: Icon(
                                isSale ? Icons.payments_rounded : Icons.recycling_rounded,
                                size: 20,
                                color: isSale ? StitchTokens.successDeep : StitchTokens.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontFeatures: kIndoPackTabular, color: StitchTokens.muted)),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: accent.withValues(alpha: 0.2)),
                              ),
                              child: Text(
                                badgeLabel,
                                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: isSale ? StitchTokens.successDeep : StitchTokens.primary),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(description, style: const TextStyle(fontSize: 12, color: StitchTokens.obsidian)),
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
                    child: CustomPaint(size: const Size(double.infinity, 1), painter: _ScrapDashedPainter()),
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (footerLeftLabel != null)
                        Text(footerLeftLabel!, style: const TextStyle(fontSize: 11, color: StitchTokens.muted)),
                      Text(
                        footerLeftValue,
                        style: TextStyle(
                          fontSize: isSale ? 16 : 14,
                          fontWeight: FontWeight.w700,
                          fontFeatures: kIndoPackTabular,
                          color: isSale ? StitchTokens.successDeep : StitchTokens.obsidian,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      if (primaryActionLabel != null && onPrimaryAction != null) ...[
                        FilledButton(
                          onPressed: onPrimaryAction,
                          style: FilledButton.styleFrom(
                            backgroundColor: StitchTokens.successDeep,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(primaryActionLabel!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 6),
                      ],
                      OutlinedButton(
                        onPressed: onSecondaryAction,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          side: const BorderSide(color: StitchTokens.border),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(isSale ? 'Detail Kas ↗' : 'Detail WO', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                      ),
                    ],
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

class _ScrapDashedPainter extends CustomPainter {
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
