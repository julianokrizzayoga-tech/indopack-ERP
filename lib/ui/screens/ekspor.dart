// Layar ekspor Excel: 8 modul laporan + preset periode, sama dengan ExportReportsScreen Kotlin.
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/laporan_excel.dart';
import '../../core/helpers.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../widgets.dart';
import 'order_sheets.dart' show pilihTanggal;

class EksporScreen extends StatefulWidget {
  const EksporScreen({super.key});

  @override
  State<EksporScreen> createState() => _EksporScreenState();
}

class _EksporScreenState extends State<EksporScreen> {
  late String _dari;
  late String _sampai;
  bool _busy = false;
  String _preset = 'Bulan Ini';
  ModulLaporan _modul = ModulLaporan.bukuKas;

  @override
  void initState() {
    super.initState();
    final (d, t) = periodePreset(_preset);
    _dari = d;
    _sampai = t;
  }

  void _pakaiPreset(String p) => setState(() {
        _preset = p;
        final (d, t) = periodePreset(p);
        _dari = d;
        _sampai = t;
      });

  Future<void> _ekspor({required bool share}) async {
    setState(() => _busy = true);
    try {
      final bytes = await LaporanExcel.buat(gk.repo, _modul, _dari, _sampai);
      final filename = '${_modul.awalanFile}_${_dari}_$_sampai.xlsx';
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: filename, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')], fileNameOverrides: [filename]));
      if (mounted) toast(context, 'Berkas Excel berhasil dibuat.');
    } catch (e) {
      if (mounted) toast(context, 'Gagal membuat Excel: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LiveFuture<String?>(
      load: () => gk.repo.tanggalTutupBuku(),
      builder: (context, tutupBuku) {
        final terkunci = tutupBuku != null && _sampai.compareTo(tutupBuku) <= 0;

        return GkPage(
          title: 'Ekspor Excel',
          subtitle: 'laporan sesuai template',
          back: true,
          bottom: StickyBar(children: [
            Row(children: [
              Expanded(
                flex: 10,
                child: GkButton(
                  'Bagikan',
                  kind: BtnKind.outline,
                  icon: Icons.share_rounded,
                  onTap: _busy ? null : () => _ekspor(share: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 13,
                child: GkButton(
                  'Unduh .xlsx',
                  icon: Icons.download_rounded,
                  onTap: _busy ? null : () => _ekspor(share: false),
                ),
              ),
            ]),
          ]),
          children: [
            const SectionHeader('Periode'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in const ['Bulan Ini', '7 Hari Terakhir', 'Bulan Lalu', 'Semua'])
                ChoiceTag(p, selected: _preset == p, onTap: () => _pakaiPreset(p)),
            ]),
            gap14,
            // Rentang tanggal Dari & Sampai (custom)
            Row(children: [
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final d = await pilihTanggal(context, _dari);
                    if (d == null) return;
                    setState(() {
                      _dari = d;
                      _preset = 'Custom';
                    });
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: GK.line),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Dari', style: TextStyle(fontSize: 11, color: GK.muted)),
                      const SizedBox(height: 2),
                      Text(Formatters.formatDateIndo(_dari), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final d = await pilihTanggal(context, _sampai);
                    if (d == null) return;
                    setState(() {
                      _sampai = d;
                      _preset = 'Custom';
                    });
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: GK.line),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Sampai', style: TextStyle(fontSize: 11, color: GK.muted)),
                      const SizedBox(height: 2),
                      Text(Formatters.formatDateIndo(_sampai), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
              ),
            ]),
            gap14,

            const SectionHeader('Jenis laporan'),
            GkCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(children: [
                for (final m in ModulLaporan.values) ...[
                  if (m.index > 0) const Divider(height: 1),
                  CheckRow(title: m.judul, value: _modul == m, radio: true, onChanged: (_) => setState(() => _modul = m)),
                ],
              ]),
            ),
            gap14,

            if (terkunci)
              GkBanner(
                icon: Icons.lock_rounded,
                soft: Soft.ok,
                text: 'Periode sudah dikunci sampai ${tglDari(normalTanggal(tutupBuku))}',
              )
            else
              const GkBanner(
                icon: Icons.lock_open_rounded,
                soft: Soft.amber,
                text: 'Periode belum dikunci · angka masih bisa berubah',
              ),
          ],
        );
      },
    );
  }
}
