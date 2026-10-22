// Layar Onboarding 3-langkah (artboard I-Onboarding).
import 'package:flutter/material.dart';

import '../kit.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0;

  static const _slides = [
    (
      icon: Icons.add_circle_rounded,
      tone: Tone.red,
      title: 'Satu tombol + untuk kerja harian',
      desc: 'Invoice, catat bayar, terima barang, dan PO selalu dua ketukan dari mana saja.',
    ),
    (
      icon: Icons.schedule_rounded,
      tone: Tone.amber,
      title: 'Jadwal produksi dalam jam',
      desc: '10 jam per hari kerja. Lihat sisa jam dan kapan pesanan bisa selesai sebelum menjanjikan ke customer.',
    ),
    (
      icon: Icons.verified_user_rounded,
      tone: Tone.ink,
      title: 'Owner menyetujui yang berisiko',
      desc: 'Margin di bawah 10%, di bawah MOQ, produksi tanpa DP, dan diskon besar menunggu persetujuan Owner.',
    ),
  ];

  void _selesai() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = _slides[_step];
    final isLast = _step == _slides.length - 1;

    return Scaffold(
      backgroundColor: GK.ground,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            children: [
              // Header bar: progress & Lewati
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_step + 1} / ${_slides.length}',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: GK.muted),
                  ),
                  GkButton(
                    'Lewati',
                    kind: BtnKind.text,
                    onTap: _selesai,
                  ),
                ],
              ),
              const Spacer(flex: 1),

              // Visual Leaf Box
              Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: s.tone == Tone.red
                        ? const [Color(0xFFB61722), Color(0xFF8E101A)]
                        : s.tone == Tone.amber
                            ? const [Color(0xFFE5A93C), Color(0xFFC7891E)]
                            : const [Color(0xFF2C3228), Color(0xFF1E221B)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(28),
                    topRight: Radius.circular(100),
                    bottomLeft: Radius.circular(100),
                    bottomRight: Radius.circular(28),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(s.icon, size: 100, color: Colors.white),
                ),
              ),
              const SizedBox(height: 36),

              // Title & Desc
              Text(
                s.title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.25),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  s.desc,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, color: GK.muted, height: 1.5),
                ),
              ),
              const SizedBox(height: 28),

              // Dots indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _slides.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _step ? 24 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _step ? GK.red : const Color(0xFFD9D5CD),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              const Spacer(flex: 2),

              // Bottom Button
              GkButton(
                isLast ? 'Mulai pakai' : 'Lanjut',
                icon: isLast ? Icons.check_rounded : Icons.arrow_forward_rounded,
                wide: true,
                onTap: isLast ? _selesai : () => setState(() => _step++),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
