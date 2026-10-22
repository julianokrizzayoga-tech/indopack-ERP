// Layar ekspor Excel untuk akuntan (artboard G-Ekspor).
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/excel_service.dart';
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

  final Set<String> _sheets = {
    'jurnal',
    'buku_besar',
    'neraca_saldo',
    'laba_rugi_neraca',
  };

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _dari = isoTgl(DateTime(now.year, now.month, 1));
    _sampai = isoTgl(DateTime(now.year, now.month + 1, 0));
  }

  void _toggle(String key) {
    setState(() {
      if (_sheets.contains(key)) {
        _sheets.remove(key);
      } else {
        _sheets.add(key);
      }
    });
  }

  Future<void> _ekspor({required bool share}) async {
    if (_sheets.isEmpty) {
      toast(context, 'Pilih minimal satu laporan untuk diekspor.');
      return;
    }
    setState(() => _busy = true);
    try {
      final bytes = await ExcelService.exportAkuntanWorkbook(
        repo: gk.repo,
        dariIso: _dari,
        sampaiIso: _sampai,
        sheets: _sheets,
      );

      final filename = 'Laporan_Akuntan_Indopack_${_dari}_$_sampai.xlsx';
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
          subtitle: 'untuk akuntan',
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
            // Rentang tanggal Dari & Sampai
            Row(children: [
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final d = await pilihTanggal(context, _dari);
                    if (d != null) setState(() => _dari = d);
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
                    if (d != null) setState(() => _sampai = d);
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

            const SectionHeader('Isi file (1 sheet per laporan)'),
            GkCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(children: [
                _checkRow('Jurnal umum', _sheets.contains('jurnal'), () => _toggle('jurnal')),
                const Divider(height: 1),
                _checkRow('Buku besar', _sheets.contains('buku_besar'), () => _toggle('buku_besar')),
                const Divider(height: 1),
                _checkRow('Neraca saldo', _sheets.contains('neraca_saldo'), () => _toggle('neraca_saldo')),
                const Divider(height: 1),
                _checkRow('Laba rugi & neraca', _sheets.contains('laba_rugi_neraca'), () => _toggle('laba_rugi_neraca')),
                const Divider(height: 1),
                _checkRow('Buku kas per rekening', _sheets.contains('buku_kas'), () => _toggle('buku_kas')),
                const Divider(height: 1),
                _checkRow('Persediaan FIFO per batch', _sheets.contains('fifo'), () => _toggle('fifo')),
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

  Widget _checkRow(String title, bool checked, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: checked ? GK.red : Colors.transparent,
              border: Border.all(color: checked ? GK.red : GK.muted, width: 1.5),
              borderRadius: BorderRadius.circular(4),
            ),
            child: checked
                ? const Icon(Icons.check, size: 14, color: Colors.white)
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
        ]),
      ),
    );
  }
}
