// Pemeliharaan & Kalibrasi Mesin (1:1 Stitch 42_Jadwal_Pemeliharaan_dan_Kalibrasi_Mesin).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets/bento_effects.dart';
import '../widgets/indopack_bento_kit.dart' show kIndoPackTabular;
import '../widgets/stitch_exact_components.dart' show StitchTokens;

class _JadwalServisItem {
  _JadwalServisItem({
    required this.mesin,
    required this.tanggalJam,
    required this.teknisi,
    required this.pekerjaan,
    required this.biaya,
    required this.selesai,
  });

  final String mesin;
  final String tanggalJam;
  final String teknisi;
  final String pekerjaan;
  final double biaya;
  bool selesai;
}

class PemeliharaanMesinScreen extends StatefulWidget {
  const PemeliharaanMesinScreen({super.key});

  @override
  State<PemeliharaanMesinScreen> createState() => _PemeliharaanMesinScreenState();
}

class _PemeliharaanMesinScreenState extends State<PemeliharaanMesinScreen> {
  final List<_JadwalServisItem> _items = [
    _JadwalServisItem(
      mesin: 'Mesin Rotary 02 (4 Warna)',
      tanggalJam: '${tglPendek(DateTime.now().add(const Duration(days: 1)))} (08:00–12:00)',
      teknisi: 'Pak Slamet',
      pekerjaan: 'Ganti Karet Rakel 92mm & Kalibrasi UV Dryer',
      biaya: 1250000,
      selesai: false,
    ),
    _JadwalServisItem(
      mesin: 'Mesin Rotary 01 (2 Warna)',
      tanggalJam: 'Selesai: ${tglPendek(DateTime.now().subtract(const Duration(days: 4)))}',
      teknisi: 'Pak Slamet',
      pekerjaan: 'Servis Kompresor Angin & Ganti Oli Vakum',
      biaya: 850000,
      selesai: true,
    ),
  ];

  Future<void> _tambahJadwal() async {
    final mesinCtrl = TextEditingController(text: 'Mesin Rotary 03');
    final kerjaCtrl = TextEditingController();
    final teknisiCtrl = TextEditingController(text: 'Pak Slamet');
    final biayaCtrl = TextEditingController();

    final ok = await showGkSheet<bool>(
      context,
      title: 'Tambah Jadwal Servis',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GkField(label: 'Nama Mesin', controller: mesinCtrl, white: true),
          const SizedBox(height: 10),
          GkField(label: 'Pekerjaan / Kalibrasi', controller: kerjaCtrl, hint: 'Mis. Ganti belt & kalibrasi register', white: true),
          const SizedBox(height: 10),
          GkField(label: 'Teknisi', controller: teknisiCtrl, white: true),
          const SizedBox(height: 10),
          GkField(label: 'Estimasi Biaya (Rp)', controller: biayaCtrl, prefix: 'Rp ', keyboard: TextInputType.number, white: true),
          const SizedBox(height: 14),
          GkButton(
            'Simpan Jadwal Servis',
            icon: Icons.build_rounded,
            wide: true,
            onTap: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (ok == true && kerjaCtrl.text.trim().isNotEmpty) {
      setState(() {
        _items.insert(
          0,
          _JadwalServisItem(
            mesin: mesinCtrl.text.trim().isEmpty ? 'Mesin Rotary' : mesinCtrl.text.trim(),
            tanggalJam: tglPendek(DateTime.now()),
            teknisi: teknisiCtrl.text.trim().isEmpty ? 'Tim Teknisi' : teknisiCtrl.text.trim(),
            pekerjaan: kerjaCtrl.text.trim(),
            biaya: parseAngka(biayaCtrl.text).toDouble(),
            selesai: false,
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final kasServis = gk.db.store.cashflowTransactions.values
        .where((c) =>
            c.tipe == 'KELUAR' &&
            (c.kategori.toLowerCase().contains('servis') ||
                c.kategori.toLowerCase().contains('mesin') ||
                c.kategori.toLowerCase().contains('kalibrasi') ||
                c.keterangan.toLowerCase().contains('servis') ||
                c.keterangan.toLowerCase().contains('kalibrasi')))
        .toList();
    final totalBiayaKas = kasServis.fold<double>(0, (a, c) => a + c.nominal);
    final totalBiaya = totalBiayaKas > 0 ? totalBiayaKas : _items.fold<double>(0, (a, i) => a + i.biaya);
    final terjadwalCount = _items.where((i) => !i.selesai).length;
    final primaCount = (4 - terjadwalCount).clamp(1, 4);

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
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pemeliharaan & Kalibrasi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                        ),
                        Text(
                          'Servis Rutin & Kunci Slot Mesin',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  BentoTapScale(
                    onTap: _tambahJadwal,
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: StitchTokens.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        '+ Jadwal Servis',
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
                      // 2. 3-Column Machine Health KPI Strip
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: StitchTokens.successContainer,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: StitchTokens.success.withValues(alpha: 0.2)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('$primaCount Mesin', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: kIndoPackTabular, color: StitchTokens.successDeep)),
                                  const SizedBox(height: 2),
                                  const Text('Prima & Aktif', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.successDeep)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: StitchTokens.warningContainer,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: StitchTokens.warning.withValues(alpha: 0.25)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('$terjadwalCount Mesin', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: kIndoPackTabular, color: StitchTokens.warningInk)),
                                  const SizedBox(height: 2),
                                  const Text('Jadwal Servis', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.warningInk)),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: StitchTokens.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: StitchTokens.border),
                                boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 12, offset: Offset(0, 4))],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(rpRingkas(totalBiaya), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: kIndoPackTabular, color: StitchTokens.obsidian)),
                                  const SizedBox(height: 2),
                                  const Text('Biaya Servis', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // 3. Two-Tone Split Bento Maintenance Cards
                      for (final item in _items) ...[
                        _MaintenanceSplitCard(
                          item: item,
                          onMarkDone: item.selesai
                              ? null
                              : () {
                                  HapticFeedback.mediumImpact();
                                  setState(() => item.selesai = true);
                                },
                          onOpenCashflow: () => bukaRute(context, 'cashflow'),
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

class _MaintenanceSplitCard extends StatelessWidget {
  const _MaintenanceSplitCard({
    required this.item,
    required this.onMarkDone,
    required this.onOpenCashflow,
  });

  final _JadwalServisItem item;
  final VoidCallback? onMarkDone;
  final VoidCallback onOpenCashflow;

  @override
  Widget build(BuildContext context) {
    final isDone = item.selesai;
    final topGrad = isDone
        ? const [Color(0xFFECFDF3), Color(0xFFD1FAE5)]
        : const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)];
    final accent = isDone ? StitchTokens.success : StitchTokens.warning;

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
                                border: Border.all(color: accent.withValues(alpha: 0.25)),
                              ),
                              child: Icon(
                                isDone ? Icons.verified_rounded : Icons.build_rounded,
                                size: 20,
                                color: isDone ? StitchTokens.successDeep : StitchTokens.warningInk,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.mesin, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                                  Text('${item.tanggalJam} · ${item.teknisi}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontFeatures: kIndoPackTabular, color: StitchTokens.muted)),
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
                                isDone ? 'Selesai Servis' : 'Terkunci Servis',
                                style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: isDone ? StitchTokens.successDeep : StitchTokens.warningInk),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(item.pekerjaan, style: const TextStyle(fontSize: 12, color: StitchTokens.obsidian)),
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
                    child: CustomPaint(size: const Size(double.infinity, 1), painter: _MaintDashedPainter()),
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!isDone)
                          const Text('Biaya Suku Cadang', style: TextStyle(fontSize: 11, color: StitchTokens.muted)),
                        Text(
                          isDone ? 'Biaya: ${rp(item.biaya)} · Tercatat di Cashflow' : rp(item.biaya),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: isDone ? 11.5 : 14,
                            fontWeight: isDone ? FontWeight.w600 : FontWeight.w700,
                            fontFeatures: kIndoPackTabular,
                            color: isDone ? StitchTokens.muted : StitchTokens.obsidian,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (!isDone && onMarkDone != null)
                    FilledButton(
                      onPressed: onMarkDone,
                      style: FilledButton.styleFrom(
                        backgroundColor: StitchTokens.successDeep,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Tandai Selesai', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700)),
                          const SizedBox(width: 4),
                          const Icon(Icons.check_rounded, size: 14),
                        ],
                      ),
                    )
                  else
                    OutlinedButton(
                      onPressed: onOpenCashflow,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        side: const BorderSide(color: StitchTokens.border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Lihat Nota ↗', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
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

class _MaintDashedPainter extends CustomPainter {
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
