// Layar ekspor Excel: 8 modul laporan + preset periode, sama dengan ExportReportsScreen Kotlin.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/laporan_excel.dart';
import '../../core/ledger_repository.dart';
import '../../core/helpers.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../widgets.dart';
import '../widgets/indopack_bento_kit.dart';
import 'order_sheets.dart' show pilihTanggal;

const _mimeXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Bagikan file .xlsx lewat lembar share (pengganti FileProvider + ACTION_SEND Kotlin).
Future<void> bagikanXlsx(Uint8List bytes, String nama) =>
    SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: nama, mimeType: _mimeXlsx)], fileNameOverrides: [nama]));

/// Pilih periode ekspor (ExcelExportPeriodDialog / PeriodFilterDialog Kotlin). [basis] juga menanyakan harga Beli/Jual.
Future<({String dari, String sampai, String label, String basis})?> pilihPeriodeEkspor(BuildContext context, {bool basis = false}) {
  var preset = 'Bulan Ini', harga = 'BELI';
  return showGkSheet(
    context,
    title: 'Periode ekspor',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in const ['Tutup buku (tgl 5)', 'Bulan Ini', '7 Hari Terakhir', 'Bulan Lalu', 'Semua'])
            ChoiceTag(p, selected: preset == p, onTap: () => set(() => preset = p)),
        ]),
        if (basis) ...[
          gap14,
          const Text('Basis harga', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ChoiceTag('Harga beli', selected: harga == 'BELI', onTap: () => set(() => harga = 'BELI')),
            ChoiceTag('Harga jual', selected: harga == 'JUAL', onTap: () => set(() => harga = 'JUAL')),
          ]),
        ],
        gap14,
        GkButton('Ekspor', icon: Icons.ios_share_rounded, wide: true, onTap: () {
          final (dari, sampai) = periodePreset(preset);
          Navigator.pop(ctx, (dari: dari, sampai: sampai, label: preset, basis: harga));
        }),
      ]),
    ),
  );
}

class EksporScreen extends StatefulWidget {
  const EksporScreen({super.key});

  @override
  State<EksporScreen> createState() => _EksporScreenState();
}

class _EksporScreenState extends State<EksporScreen> {
  late String _dari;
  late String _sampai;
  bool _busy = false;
  String _preset = 'Tutup buku (tgl 5)';
  ModulLaporan _modul = ModulLaporan.pembukuanIndopack;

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
      await bagikanXlsx(bytes, filename);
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
            IndoPackHeroCutoutCard(
              title: 'Pusat Ekspor Excel',
              heroValue: '8 Laporan',
              subtitle: 'Periode ${tglDari(_dari)} – ${tglDari(_sampai)}',
              trendLabel: terkunci ? 'Periode Dikunci' : 'Siap Ekspor',
              metrics: [
                (label: 'Format', value: '.XLSX'),
                (label: 'Status', value: terkunci ? 'Dikunci' : 'Terbuka'),
                (label: 'Modul', value: '8'),
              ],
            ),
            gap14,
            const SectionHeader('Periode'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in const ['Tutup buku (tgl 5)', 'Bulan Ini', '7 Hari Terakhir', 'Bulan Lalu', 'Semua'])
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
                      color: GK.surface,
                      border: Border.all(color: GK.line),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Dari', style: TextStyle(fontSize: 11, color: GK.muted)),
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
                      color: GK.surface,
                      border: Border.all(color: GK.line),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Sampai', style: TextStyle(fontSize: 11, color: GK.muted)),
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
