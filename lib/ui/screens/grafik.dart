// Grafik dari kartu ringkasan dashboard: filter periode + pembanding periode sebelumnya (owner 2026-10-28).
import 'package:flutter/material.dart';

import '../../core/analitik.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';

class GrafikScreen extends StatefulWidget {
  const GrafikScreen(this.jenis, {super.key});
  final JenisGrafik jenis;

  @override
  State<GrafikScreen> createState() => _GrafikScreenState();
}

class _GrafikScreenState extends State<GrafikScreen> {
  PeriodeGrafik _p = PeriodeGrafik.hari30;

  static const _detail = {
    JenisGrafik.penjualan: ('invoices', 'Semua pesanan'),
    JenisGrafik.labaKotor: ('laba_rugi', 'Laba rugi'),
    JenisGrafik.arusKas: ('cashflow', 'Buku kas'),
    JenisGrafik.piutang: ('umur_piutang', 'Umur piutang'),
    JenisGrafik.nilaiStok: ('stock', 'Stok'),
    JenisGrafik.produksi: ('laporan_produksi', 'Laporan produksi'),
    JenisGrafik.modalTerjual: ('laba_pesanan', 'Laba per pesanan'),
    JenisGrafik.kasMasuk: ('cashflow', 'Buku kas'),
    JenisGrafik.pengeluaran: ('cashflow', 'Buku kas'),
    JenisGrafik.labaKas: ('cashflow', 'Buku kas'),
    JenisGrafik.saldoKas: ('rekening', 'Rekening'),
    JenisGrafik.hutang: ('hutang_piutang', 'Hutang Piutang'),
  };

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final j = widget.jenis;
        final s = hitungGrafik(gk.repo, j, _p);
        String nilai(double v) => j.rupiah ? rp(v) : '${angka(v.round())} pcs';
        final ch = s.perubahan;
        final (rute, namaDetail) = _detail[j]!;
        return GkPage(
          title: j.judul,
          subtitle: j.deretWaktu ? '${_p.label} terakhir' : 'Posisi saat ini',
          back: true,
          actions: [GkIconButton(icon: Icons.open_in_new_rounded, label: namaDetail, onTap: () => bukaRute(context, rute))],
          children: [
            if (j.deretWaktu) ...[
              FilterChips<PeriodeGrafik>(
                items: [for (final x in PeriodeGrafik.values) (x, x.label, null)],
                value: _p,
                onChanged: (x) => setState(() => _p = x),
              ),
              gap14,
            ],
            GkCard(
              leafL: true,
              tone: Tone.red,
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  j == JenisGrafik.arusKas ? 'Selisih masuk − keluar' : (j == JenisGrafik.saldoKas ? 'Saldo per hari ini' : (j.deretWaktu ? 'Total ${_p.label}' : 'Total')),
                  style: const TextStyle(color: GK.onRed, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(nilai(s.total), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.1)),
                ),
                if (ch != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${ch >= 0 ? '▲' : '▼'} ${persen(ch.abs())} vs ${_p.label} sebelumnya (${j.rupiah ? rpRingkas(s.totalSebelum!) : angka(s.totalSebelum!.round())})',
                    style: const TextStyle(color: GK.onRed, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ],
              ]),
            ),
            gap14,
            GkCard(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
              child: switch (j) {
                JenisGrafik.arusKas => ArusChart(masuk: s.nilai, keluar: s.nilai2!, labels: s.label, labelMasuk: 'Uang masuk', labelKeluar: 'Uang keluar'),
                _ when j.deretWaktu => LineChartCard(values: s.nilai, labels: s.label),
                _ => s.nilai.every((v) => v.abs() < 0.5) ? const Text('Belum ada data.', style: tMuted) : _Batang(s.label, s.nilai, nilai),
              },
            ),
            if (s.keterangan != null) ...[gap10, Note(s.keterangan!)],
            if (s.rincian.isNotEmpty) ...[
              const SectionHeader('Rincian'),
              GkCard(child: _Batang([for (final r in s.rincian) r.$1], [for (final r in s.rincian) r.$2], nilai)),
            ],
          ],
        );
      });
}

/// Batang mendatar berlabel (kategori, umur piutang, rincian teratas).
class _Batang extends StatelessWidget {
  const _Batang(this.label, this.nilai, this.format);
  final List<String> label;
  final List<double> nilai;
  final String Function(double) format;

  @override
  Widget build(BuildContext context) {
    final maks = nilai.fold(0.0, (a, v) => v.abs() > a ? v.abs() : a);
    return Column(children: [
      for (var i = 0; i < label.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label[i], style: tB, maxLines: 1, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
              Text(format(nilai[i]), style: TextStyle(fontWeight: FontWeight.w800, color: nilai[i] < 0 ? GK.red : GK.ink)),
            ]),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Container(
                height: 8,
                color: GK.line,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: maks <= 0 ? 0 : (nilai[i].abs() / maks).clamp(0.0, 1.0),
                  child: Container(color: nilai[i] < 0 ? GK.red : GK.sky),
                ),
              ),
            ),
          ]),
        ),
    ]);
  }
}
