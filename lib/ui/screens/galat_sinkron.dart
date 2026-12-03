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
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: GK.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 4, color: g.permanen ? GK.redDeep : GK.amber),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${g.sumber}${g.jumlah > 1 ? ' · ${g.jumlah}x' : ''} · ${jam(g.waktu)}',
                                  style: tB,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: g.permanen ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  g.permanen ? 'Ditolak Server' : 'Menunggu Sinyal',
                                  style: TextStyle(fontFamily: GK.font, fontSize: 10, fontWeight: FontWeight.w800, color: g.permanen ? GK.redDeep : const Color(0xFF92400E)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: const Color(0xFFFFF5F6), borderRadius: BorderRadius.circular(8)),
                            child: Text(g.pesan, style: TextStyle(fontFamily: GK.font, fontSize: 11.5, color: GK.redDeep)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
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
