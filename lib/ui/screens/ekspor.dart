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
import '../nav.dart';
import '../widgets.dart';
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
            // Stitch 20: Verifikasi Tutup Buku 2x2 Mint/Amber Checklist Card
            _StitchVerifikasiTutupBukuCard(
              dari: _dari,
              sampai: _sampai,
              preset: _preset,
              modulJudul: _modul.judul,
              terkunci: terkunci,
              tutupBukuLabel: tutupBuku == null ? 'Belum dikunci' : tglDari(normalTanggal(tutupBuku)),
              onBukaKunci: () => bukaRute(context, 'kunci_periode'),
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

class _StitchVerifikasiTutupBukuCard extends StatelessWidget {
  const _StitchVerifikasiTutupBukuCard({
    required this.dari,
    required this.sampai,
    required this.preset,
    required this.modulJudul,
    required this.terkunci,
    required this.tutupBukuLabel,
    required this.onBukaKunci,
  });

  final String dari;
  final String sampai;
  final String preset;
  final String modulJudul;
  final bool terkunci;
  final String tutupBukuLabel;
  final VoidCallback onBukaKunci;

  @override
  Widget build(BuildContext context) {
    Widget cell(String title, String val, {bool ok = true}) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: ok ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: ok ? const Color(0xFFBBF7D0) : const Color(0xFFFDE68A)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(title, style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  Icon(
                    ok ? Icons.check_circle_rounded : Icons.schedule_rounded,
                    size: 14,
                    color: ok ? const Color(0xFF15803D) : const Color(0xFFD97706),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                val,
                style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w800, color: ok ? const Color(0xFF065F46) : const Color(0xFF92400E)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Verifikasi Tutup Buku', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: GK.ink)),
                    Text('${tglDari(dari)} - ${tglDari(sampai)}', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: terkunci ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  terkunci ? 'Terkunci' : 'Terbuka',
                  style: TextStyle(
                    fontFamily: GK.font,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: terkunci ? const Color(0xFF065F46) : const Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              cell('Status Kunci', tutupBukuLabel, ok: terkunci),
              const SizedBox(width: 8),
              cell('Preset Periode', preset),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              cell('Modul Dipilih', modulJudul),
              const SizedBox(width: 8),
              cell('Format Ekspor', '${ModulLaporan.values.length} Modul .XLSX'),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: onBukaKunci,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: GK.red.withValues(alpha: 0.35)),
                color: const Color(0xFFFFF5F6),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.double_arrow_rounded, size: 15, color: GK.redDeep),
                  const SizedBox(width: 6),
                  Text('Kelola Kunci Periode', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.redDeep)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
