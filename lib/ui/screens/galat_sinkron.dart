// Status sinkron yang bisa diketuk: menampilkan data yang gagal terkirim atau gagal dibaca dari cloud.
import 'package:flutter/material.dart';

import '../../core/catat_galat.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';

Future<void> bukaGalatSinkron(BuildContext context) => showGkSheet<void>(
      context,
      title: 'Gagal sinkron',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Data di HP ini mungkin belum sama dengan cloud. Kirim tangkapan layar ini ke pengelola app.', style: tMuted),
        gap14,
        for (final g in daftarGalat.value) ...[
          Text('${g.sumber}${g.permanen ? ' · ditolak permanen' : ''}${g.jumlah > 1 ? ' · ${g.jumlah}x' : ''} · ${jam(g.waktu)}', style: tB),
          const SizedBox(height: 2),
          Text(g.pesan, style: tSmall),
          gap10,
        ],
        const SizedBox(height: 6),
        if (antreanKirimUlang.value.isNotEmpty) ...[
          Text('${antreanKirimUlang.value.length} data belum terkirim. Data tetap aman di HP ini.', style: tB),
          gap10,
          GkButton('Kirim ulang', icon: Icons.sync_rounded, wide: true, onTap: () async {
            Navigator.pop(ctx);
            await gk.local.kirimUlang();
          }),
          if (gk.isOwner) ...[
            gap10,
            GkButton('Lepas antrean', kind: BtnKind.text, wide: true, onTap: () async {
              final ya = await confirmDialog(ctx,
                  title: 'Lepas antrean?',
                  message: 'Data yang belum terkirim tidak dikirim lagi, jadi HP ini bisa berbeda dengan cloud. Data di HP tidak dihapus.',
                  yes: 'Lepas');
              if (!ya || !ctx.mounted) return;
              antreanKirimUlang.value = const [];
              bersihkanGalat();
              Navigator.pop(ctx);
            }),
          ],
        ] else
          GkButton('Tandai sudah dilihat', kind: BtnKind.outline, wide: true, onTap: () {
            bersihkanGalat();
            Navigator.pop(ctx);
          }),
      ]),
    );

/// Lencana sinkron semua layar. Saat ada galat, ketuk untuk melihat rinciannya.
class StatusSinkron extends StatelessWidget {
  const StatusSinkron({super.key});

  @override
  Widget build(BuildContext context) {
    final badge = SyncBadge(gk.syncState, gk.syncText);
    if (gk.syncState != SyncState.gagal) return badge;
    return InkWell(
      onTap: () => bukaGalatSinkron(context),
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: badge),
    );
  }
}
