// Layar Tampilan Error & Konflik Sinkron (artboard I-Error).
import 'package:flutter/material.dart';

import '../kit.dart';

class ErrorScreen extends StatelessWidget {
  const ErrorScreen({
    super.key,
    this.title = 'Terjadi kesalahan',
    this.message = 'Laporan belum bisa dimuat karena koneksi internet terputus.',
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return GkPage(
      title: title,
      back: true,
      under: const Wrap(
        spacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Pill('Offline', soft: Soft.red),
          Text('Data lokal tersedia', style: tSmall),
        ],
      ),
      children: [
        const SizedBox(height: 20),
        EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Laporan belum bisa dimuat',
          message: message,
          action: onRetry != null
              ? GkButton('Coba lagi', icon: Icons.refresh_rounded, small: true, onTap: onRetry)
              : null,
        ),
        gap14,

        const SectionHeader('Validasi & konflik sinkron'),
        GkCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GkField(
                label: 'Jumlah DP',
                initial: '9.000.000',
                prefix: 'Rp ',
                white: true,
                error: 'Melebihi total invoice Rp 7.250.000',
              ),
              const SizedBox(height: 12),
              const GkBanner(
                icon: Icons.sync_problem_rounded,
                soft: Soft.red,
                text: '1 perubahan ditolak server: invoice sudah diubah Owner. Ketuk untuk bandingkan.',
              ),
            ],
          ),
        ),
        gap14,

        // Status banner
        const GkBanner(
          icon: Icons.error_outline_rounded,
          soft: Soft.ink,
          text: 'Gagal mengirim WA. Nomor customer tidak valid atau belum terdaftar.',
        ),
      ],
    );
  }
}
