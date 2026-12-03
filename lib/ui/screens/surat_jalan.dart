// Surat jalan (artboard C-SuratJalanList) & notifikasi (B-Notifikasi).
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/helpers.dart' show Formatters;
import '../../core/indopack_repository.dart';
import '../../core/kemas.dart' show volumeKoli;
import '../../core/pdf_service.dart';
import '../app.dart';
import '../bukti.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/stitch_exact_components.dart';
import 'ongkir_sheet.dart';
import 'order_sheets.dart' show kirimSebagianSheet, suratJalanSheet;

/// Status surat jalan disimpan di `catatan` (sama dengan Kotlin): Kurir Belum Diisi -> Siap Muat -> DITERIMA.
bool sjDiterima(SuratJalanEntity s) => s.catatan == 'DITERIMA' || s.diterimaTanggal != null;
bool sjJalan(SuratJalanEntity s) => !sjDiterima(s) && (s.namaKurir ?? '').trim().isNotEmpty;

enum _TicketTint { rose, blue, mint }

({int dus, double aktualKg, double kubikasiM3, double volKg, int totalPcs}) _hitungMetrikMuatan(
  String invoiceId, {
  Map<String, int>? rincian,
}) {
  final items = gk.db.store.invoiceItems.values.where((it) => it.invoiceId == invoiceId).toList();
  var dus = 0;
  var aktualKg = 0.0;
  var kubikasiM3 = 0.0;
  var volKg = 0.0;
  var totalPcs = 0;

  for (final it in items) {
    final qty = rincian == null ? it.qty : (rincian[it.id] ?? rincian[it.kodeBarang] ?? it.qty);
    if (qty <= 0) continue;
    totalPcs += qty;
    final prod = gk.db.store.products[it.kodeBarang];
    if (prod != null) {
      final isi = prod.uomDusToPcs > 1 ? prod.uomDusToPcs : 0;
      final nDus = isi > 0 ? (qty / isi).ceil() : 1;
      dus += nDus;
      if (prod.dusBerat > 0) aktualKg += nDus * prod.dusBerat;
      final volCm3 = prod.volumeDusCm3;
      if (volCm3 > 0) {
        final totalCm3 = nDus * volCm3;
        kubikasiM3 += totalCm3 / 1000000.0;
        volKg += totalCm3 / 4000.0;
      }
    } else {
      dus += 1;
    }
  }
  // Pertahankan referensi helper volumeKoli dari kemas.dart untuk akurasi kemasan.
  final _ = volumeKoli;
  return (dus: dus, aktualKg: aktualKg, kubikasiM3: kubikasiM3, volKg: volKg, totalPcs: totalPcs);
}

String _tujuanSingkat(String customerId) {
  final cust = gk.db.store.customers[customerId];
  if (cust == null) return 'Tujuan Kirim';
  if ((cust.lokasi ?? '').trim().isNotEmpty) return cust.lokasi!.trim();
  if (cust.alamat.trim().isNotEmpty) {
    final parts = cust.alamat.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (parts.isNotEmpty) return parts.last;
  }
  return 'Tujuan Kirim';
}

String _asalPabrik() {
  final addr = gk.db.store.companyProfile?.alamat ?? '';
  if (addr.trim().isNotEmpty) {
    final parts = addr.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (parts.isNotEmpty) return parts.last;
  }
  return 'Pabrik Tangerang';
}

class _StitchTicketCard extends StatelessWidget {
  const _StitchTicketCard({
    required this.tint,
    required this.headerTop,
    required this.customerTitle,
    required this.statusLabel,
    required this.origin,
    required this.destination,
    required this.step,
    required this.icon,
    required this.metrics,
    required this.actions,
    this.codAmount,
    this.footerNote,
    this.footerPill,
    this.onTap,
  });

  final _TicketTint tint;
  final String headerTop;
  final String customerTitle;
  final String statusLabel;
  final String origin;
  final String destination;
  final int step; // 1..4
  final IconData icon;
  final ({int dus, double aktualKg, double kubikasiM3, double volKg, int totalPcs}) metrics;
  final List<Widget> actions;
  final double? codAmount;
  final String? footerNote;
  final Widget? footerPill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (gradA, gradB, waveCol, accent) = switch (tint) {
      _TicketTint.rose => (const Color(0xFFFDECEF), const Color(0xFFFCE2E7), const Color(0x169B0B24), StitchTokens.primary),
      _TicketTint.blue => (const Color(0xFFEAF3FF), const Color(0xFFDBEAFE), const Color(0x162563EB), StitchTokens.info),
      _TicketTint.mint => (const Color(0xFFE7FAEF), const Color(0xFFD1FAE5), const Color(0x16059669), StitchTokens.successDeep),
    };

    return Container(
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0D18181B), blurRadius: 14, offset: Offset(0, 5))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Bagian atas pastel + wave + rute 4-node progress
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [gradA, gradB],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -28,
                      top: -18,
                      child: IgnorePointer(
                        child: Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(color: waveCol, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 26,
                      top: 28,
                      child: IgnorePointer(
                        child: Container(
                          width: 66,
                          height: 66,
                          decoration: BoxDecoration(color: waveCol, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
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
                                  border: Border.all(color: accent.withValues(alpha: 0.2)),
                                ),
                                child: Icon(icon, size: 20, color: accent),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      headerTop,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: accent),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      customerTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontFamily: GK.font, fontSize: 14.5, fontWeight: FontWeight.w800, color: GK.ink),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: accent.withValues(alpha: 0.25)),
                                ),
                                child: Text(
                                  statusLabel,
                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: accent),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  origin,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.ink),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  destination,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: accent),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          _TicketStepDots(step: step, accent: accent),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Garis putus-putus + sobekan tiket kiri kanan
              SizedBox(
                height: 18,
                width: double.infinity,
                child: CustomPaint(painter: _TicketStubPerforationPainter()),
              ),
              // Bagian bawah putih: 4 metrik muatan + banner COD / footer + tombol aksi
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _TicketMetric(
                            label: 'Dus',
                            value: metrics.dus > 0 ? '${metrics.dus} Dus' : '${angka(metrics.totalPcs)} pcs',
                          ),
                        ),
                        Expanded(
                          child: _TicketMetric(
                            label: 'Aktual',
                            value: metrics.aktualKg > 0 ? '${metrics.aktualKg.round()} kg' : '${angka(metrics.totalPcs)} pcs',
                          ),
                        ),
                        Expanded(
                          child: _TicketMetric(
                            label: 'Kubikasi',
                            value: metrics.kubikasiM3 > 0 ? '${metrics.kubikasiM3.toStringAsFixed(2).replaceAll('.', ',')} m³' : '—',
                          ),
                        ),
                        Expanded(
                          child: _TicketMetric(
                            label: 'Volumetrik',
                            value: metrics.volKg > 0 ? '${metrics.volKg.round()} kg' : '—',
                            valueColor: accent,
                          ),
                        ),
                      ],
                    ),
                    if ((codAmount ?? 0) > 0) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: StitchTokens.warningContainer,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'COD Wajib Tagih',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: StitchTokens.warningInk),
                            ),
                            Text(
                              rp(codAmount!),
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: StitchTokens.warningInk),
                            ),
                          ],
                        ),
                      ),
                    ] else if ((footerNote ?? '').isNotEmpty || footerPill != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if ((footerNote ?? '').isNotEmpty)
                            Expanded(
                              child: Text(
                                footerNote!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: GK.muted),
                              ),
                            )
                          else
                            const Spacer(),
                          if (footerPill != null) ...[
                            const SizedBox(width: 8),
                            footerPill!,
                          ],
                        ],
                      ),
                    ],
                    if (actions.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 8, children: actions),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TicketMetric extends StatelessWidget {
  const _TicketMetric({required this.label, required this.value, this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: GK.muted)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w800, color: valueColor ?? GK.ink),
          ),
        ),
      ],
    );
  }
}

class _TicketStepDots extends StatelessWidget {
  const _TicketStepDots({required this.step, required this.accent});
  final int step;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 14,
      child: LayoutBuilder(
        builder: (context, c) {
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: 2.5,
                width: c.maxWidth - 10,
                color: accent.withValues(alpha: 0.22),
              ),
              if (step > 1)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    height: 2.5,
                    width: ((c.maxWidth - 10) * ((step - 1) / 3)).clamp(0, c.maxWidth - 10),
                    color: accent,
                  ),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 1; i <= 4; i++)
                    Container(
                      width: i == step ? 12 : 9,
                      height: i == step ? 12 : 9,
                      decoration: BoxDecoration(
                        color: i == step
                            ? Colors.white
                            : (i < step ? accent : const Color(0xFFE2E8F0)),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: i <= step ? accent : const Color(0xFFCBD5E1),
                          width: i == step ? 2.5 : 1.5,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TicketStubPerforationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    const r = 7.5;
    final notchPaint = Paint()..color = StitchTokens.canvas;
    final borderPaint = Paint()
      ..color = StitchTokens.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    canvas.drawCircle(Offset(0, cy), r, notchPaint);
    canvas.drawArc(Rect.fromCircle(center: Offset(0, cy), radius: r), -1.57, 3.14, false, borderPaint);

    canvas.drawCircle(Offset(size.width, cy), r, notchPaint);
    canvas.drawArc(Rect.fromCircle(center: Offset(size.width, cy), radius: r), 1.57, 3.14, false, borderPaint);

    final dashPaint = Paint()
      ..color = StitchTokens.borderDashed
      ..strokeWidth = 1.1;
    var x = r + 5;
    while (x < size.width - r - 4) {
      canvas.drawLine(Offset(x, cy), Offset((x + 4).clamp(0, size.width - r - 4), cy), dashPaint);
      x += 8;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Kartu Surat Jalan aktif / diterima memakai desain ticket-stub pastel Stitch 14.
class _KartuSuratJalan extends StatelessWidget {
  const _KartuSuratJalan(this.s);
  final SuratJalanEntity s;

  @override
  Widget build(BuildContext context) {
    final diterima = sjDiterima(s);
    final jalan = sjJalan(s);
    final inv = gk.db.store.invoices[s.invoiceId];
    final ongkirBelumDicatat = (s.ongkir ?? 0) > 0 && (s.kasOngkirId ?? '').isEmpty;
    final tint = diterima ? _TicketTint.mint : (jalan ? _TicketTint.rose : _TicketTint.blue);
    final ekspedisi = (s.ekspedisi ?? s.namaKurir ?? 'Ekspedisi / Kurir').trim();
    final keterangan = [
      if (diterima) ...[
        if ((s.namaPenerima ?? '').isNotEmpty) 'Diterima ${s.namaPenerima}',
        if (s.diterimaTanggal != null) tglPendek(DateTime.fromMillisecondsSinceEpoch(s.diterimaTanggal!)),
      ] else ...[
        if ((s.noResi ?? '').isNotEmpty) 'Resi ${s.noResi}',
        if (tandaOleh(s.oleh).isNotEmpty) tandaOleh(s.oleh).substring(3),
      ],
    ].join(' · ');

    final codTagih = (!diterima && inv?.paymentTerms == 'DP_COD' && (inv?.remainingAmount ?? 0) > 0) ? inv!.remainingAmount : null;

    return _StitchTicketCard(
      tint: tint,
      headerTop: '$ekspedisi · ${s.nomorSuratJalan}',
      customerTitle: namaCustomer(inv?.customerId ?? ''),
      statusLabel: diterima ? 'Tiba Tujuan' : (jalan ? 'Dalam Jalan' : 'Siap Muat'),
      origin: _asalPabrik(),
      destination: _tujuanSingkat(inv?.customerId ?? ''),
      step: diterima ? 4 : (jalan ? 3 : 2),
      icon: diterima ? Icons.task_alt_rounded : Icons.local_shipping_outlined,
      metrics: _hitungMetrikMuatan(s.invoiceId, rincian: s.rincian),
      codAmount: codTagih,
      footerNote: keterangan.isNotEmpty ? keterangan : (ongkirBelumDicatat ? 'Ongkir belum dicatat ke kas' : null),
      footerPill: diterima
          ? const Pill('POD Lengkap', soft: Soft.ok, icon: Icons.check_rounded)
          : ((s.noResi ?? '').isNotEmpty ? const Pill('Resi Siap', soft: Soft.sky) : null),
      onTap: () => bukaRute(context, 'order:${s.invoiceId}'),
      actions: [
        GkButton(ongkirBelumDicatat ? 'Catat ongkir' : 'Ekspedisi', kind: BtnKind.outline, small: true, icon: Icons.local_shipping_outlined, onTap: () => ekspedisiSheet(context, s.invoiceId, sj: s)),
        GkButton('PDF', kind: BtnKind.outline, small: true, icon: Icons.picture_as_pdf_outlined, onTap: () => _cetakSj(context, s)),
        if (!diterima && (s.fotoKurir ?? '').isNotEmpty)
          GkButton('Foto kurir', kind: BtnKind.outline, small: true, icon: Icons.photo_camera_back_outlined, onTap: () => lihatFotoBukti(context, s.fotoKurir!, judul: 'Kurir ${s.nomorSuratJalan}')),
        if (diterima && (s.buktiFotoPath ?? '').isNotEmpty)
          GkButton('Foto TTD', kind: BtnKind.outline, small: true, icon: Icons.photo_rounded, onTap: () => lihatFotoBukti(context, s.buktiFotoPath!, judul: 'Foto TTD ${s.nomorSuratJalan}')),
        if (!diterima) GkButton('Diterima', kind: BtnKind.tonal, small: true, icon: Icons.check_rounded, onTap: () => terimaSheet(context, s)),
      ],
    );
  }
}

/// Pesanan yang sebagian barangnya sudah jadi: bisa dikirim dulu, alasan sisanya ditulis.
class _KartuSebagian extends StatelessWidget {
  const _KartuSebagian(this.inv);
  final InvoiceEntity inv;

  @override
  Widget build(BuildContext context) {
    final rincian = gk.repo.qtySiapKirim(inv);
    final pcs = rincian.values.fold(0, (a, b) => a + b);
    final kurang = gk.repo.kurangStokPolos(inv);
    final note = kurang.isNotEmpty
        ? 'Menunggu stok: ${kurang.entries.map((e) => '${gk.db.store.products[e.key]?.namaBarang ?? e.key} kurang ${angka(e.value)}').join(', ')}'
        : '${angka(pcs)} pcs siap kirim · Sisa diproduksi';
    return _StitchTicketCard(
      tint: _TicketTint.blue,
      headerTop: 'Siap Sebagian · ${inv.nomorInvoice}',
      customerTitle: namaCustomer(inv.customerId),
      statusLabel: 'Sebagian Siap',
      origin: _asalPabrik(),
      destination: _tujuanSingkat(inv.customerId),
      step: 1,
      icon: Icons.inventory_2_outlined,
      metrics: _hitungMetrikMuatan(inv.id, rincian: rincian),
      codAmount: (inv.paymentTerms == 'DP_COD' && inv.remainingAmount > 0) ? inv.remainingAmount : null,
      footerNote: note,
      onTap: () => bukaRute(context, 'order:${inv.id}'),
      actions: [
        GkButton('Kirim sebagian', kind: BtnKind.tonal, small: true, icon: Icons.two_wheeler_rounded, onTap: () async {
          final d = await gk.repo.getInvoiceWithDetails(inv.id);
          if (d != null && context.mounted) await kirimSebagianSheet(context, d);
        }),
      ],
    );
  }
}

class SuratJalanListScreen extends StatefulWidget {
  const SuratJalanListScreen({super.key});

  @override
  State<SuratJalanListScreen> createState() => _SuratJalanListScreenState();
}

enum _TabSjGroup { aktif, selesai }

enum _FilterSj { semua, siap, jalan }

class _SuratJalanListScreenState extends State<SuratJalanListScreen> {
  _TabSjGroup _tab = _TabSjGroup.aktif;
  _FilterSj _filter = _FilterSj.semua;

  String _labelFilter(_FilterSj f, int siapCount, int jalanCount) => switch (f) {
        _FilterSj.semua => 'Semua Status (${siapCount + jalanCount})',
        _FilterSj.siap => 'Siap Kirim ($siapCount)',
        _FilterSj.jalan => 'Dalam Jalan ($jalanCount)',
      };

  void _pilihFilter(BuildContext context, int siapCount, int jalanCount) {
    showGkSheet<void>(
      context,
      title: 'Filter Status Surat Jalan',
      builder: (ctx) => Column(
        children: [
          for (final f in _FilterSj.values)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: _filter == f ? GK.redSoft : null,
              title: Text(
                _labelFilter(f, siapCount, jalanCount),
                style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: _filter == f ? FontWeight.w700 : FontWeight.w500, color: _filter == f ? GK.red : GK.ink),
              ),
              trailing: _filter == f ? Icon(Icons.check_rounded, size: 18, color: GK.red) : null,
              onTap: () {
                setState(() => _filter = f);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  void _menuLogistik(BuildContext context) {
    showGkSheet<void>(
      context,
      title: 'Alat Logistik & Muatan',
      builder: (ctx) => GkList(children: [
        GkTile(
          leading: const IconBox(Icons.checklist_rounded, soft: Soft.sky),
          title: 'Rencana Muat Gabungan',
          sub: 'Kelompokkan beberapa surat jalan ke armada kurir',
          onTap: () {
            Navigator.pop(ctx);
            _rencanaMuat(context);
          },
        ),
        GkTile(
          leading: const IconBox(Icons.calculate_outlined, soft: Soft.ok),
          title: 'Hitung Muatan & Volumetrik',
          sub: 'Bandingkan estimasi berat aktual vs kubikasi cargo',
          onTap: () {
            Navigator.pop(ctx);
            bandingkanOngkirSheet(context);
          },
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.db.store.suratJalans.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        // Hanya pesanan yang produksinya selesai (atau polos/tutup) yang bisa dikirim.
        final siap = gk.db.store.invoices.values.where(gk.repo.siapDikirim).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final sebagian = gk.db.store.invoices.values.where(gk.repo.siapSebagian).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final jalan = semua.where(sjJalan).toList();
        final batas = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
        final selesai = semua.where((s) => sjDiterima(s) && (s.diterimaTanggal ?? s.createdAt) >= batas).toList();

        final siapTotal = siap.length + sebagian.length;
        final codCount = jalan.where((s) {
          final inv = gk.db.store.invoices[s.invoiceId];
          return inv?.paymentTerms == 'DP_COD' && (inv?.remainingAmount ?? 0) > 0;
        }).length;

        final showSiap = _tab == _TabSjGroup.aktif && (_filter == _FilterSj.semua || _filter == _FilterSj.siap);
        final showJalan = _tab == _TabSjGroup.aktif && (_filter == _FilterSj.semua || _filter == _FilterSj.jalan);
        final aktifKosong = (!showSiap || (siap.isEmpty && sebagian.isEmpty)) && (!showJalan || jalan.isEmpty);

        return Scaffold(
          backgroundColor: GK.ground,
          body: SafeArea(
            child: Column(
              children: [
                StitchSubPageHeader(
                  title: 'Surat Jalan & Logistik',
                  subtitle: '$siapTotal Siap · ${jalan.length} Dalam Jalan${codCount > 0 ? ' · $codCount COD' : ''}',
                  actions: [
                    StitchHeaderIconBtn(
                      icon: Icons.tune_rounded,
                      tooltip: 'Rencana Muat & Hitung Muatan',
                      onTap: () => _menuLogistik(context),
                    ),
                  ],
                  cta: StitchHeaderCtaPill(
                    label: '+ Surat Jalan',
                    onTap: () async {
                      final firstInv = siap.firstOrNull;
                      if (firstInv != null) {
                        final d = await gk.repo.getInvoiceWithDetails(firstInv.id);
                        if (d != null && context.mounted) {
                          await suratJalanSheet(context, d);
                          return;
                        }
                      }
                      if (context.mounted) await _rencanaMuat(context);
                    },
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                    children: [
                      StitchSegmentedPill<_TabSjGroup>(
                        items: const [
                          (_TabSjGroup.aktif, 'Aktif / Jalan'),
                          (_TabSjGroup.selesai, 'Selesai POD'),
                        ],
                        value: _tab,
                        onChanged: (v) => setState(() => _tab = v),
                      ),
                      const SizedBox(height: 10),
                      if (_tab == _TabSjGroup.aktif) ...[
                        StitchFilterDropdownPill(
                          label: 'Status SJ: ${_labelFilter(_filter, siapTotal, jalan.length)}',
                          onTap: () => _pilihFilter(context, siapTotal, jalan.length),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (_tab == _TabSjGroup.aktif && aktifKosong)
                        const EmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: 'Belum ada surat jalan aktif',
                          message: 'Pesanan yang siap dikirim dan surat jalan dalam perjalanan muncul di sini.',
                        ),
                      if (showSiap) ...[
                        for (final inv in siap) ...[
                          Builder(builder: (_) {
                            final perluProd = gk.db.store.invoiceItems.values.any((it) => it.invoiceId == inv.id && IndopackRepository.perluProduksi(it));
                            return _StitchTicketCard(
                              tint: _TicketTint.blue,
                              headerTop: '${perluProd ? 'Produksi Selesai' : 'Siap Stok'} · ${inv.nomorInvoice}',
                              customerTitle: namaCustomer(inv.customerId),
                              statusLabel: 'Siap Kirim',
                              origin: _asalPabrik(),
                              destination: _tujuanSingkat(inv.customerId),
                              step: 2,
                              icon: Icons.inventory_2_rounded,
                              metrics: _hitungMetrikMuatan(inv.id),
                              codAmount: (inv.paymentTerms == 'DP_COD' && inv.remainingAmount > 0) ? inv.remainingAmount : null,
                              footerNote: ringkasBarang(inv.id, angka),
                              onTap: () => bukaRute(context, 'order:${inv.id}'),
                              actions: [
                                GkButton('Kirim', kind: BtnKind.tonal, small: true, icon: Icons.two_wheeler_rounded, onTap: () async {
                                  final d = await gk.repo.getInvoiceWithDetails(inv.id);
                                  if (d != null && context.mounted) await suratJalanSheet(context, d);
                                }),
                                // Owner 2026-11-09: surat jalan bisa dicetak begitu produksi selesai. Draft tidak disimpan dan tidak
                                // memakai nomor; nomor resmi terbit saat diserahkan ke kurir (foto kurir wajib).
                                GkButton('Draft SJ', kind: BtnKind.outline, small: true, icon: Icons.picture_as_pdf_outlined, onTap: () => _cetakSj(
                                      context,
                                      SuratJalanEntity(
                                        id: 'DRAFT-${inv.id}',
                                        nomorSuratJalan: 'DRAFT',
                                        invoiceId: inv.id,
                                        tanggal: Formatters.getCurrentDateStr(),
                                        status: 'DRAFT',
                                        catatan: 'Draft, belum diserahkan ke kurir',
                                        rincian: gk.repo.qtySiapKirim(inv),
                                        createdAt: DateTime.now().millisecondsSinceEpoch,
                                      ),
                                    )),
                              ],
                            );
                          }),
                          const SizedBox(height: 12),
                        ],
                        for (final inv in sebagian) ...[_KartuSebagian(inv), const SizedBox(height: 12)],
                      ],
                      if (showJalan)
                        for (final s in jalan) ...[_KartuSuratJalan(s), const SizedBox(height: 12)],
                      if (_tab == _TabSjGroup.selesai && selesai.isEmpty)
                        const EmptyState(
                          icon: Icons.task_alt_rounded,
                          title: 'Belum ada yang diterima',
                          message: 'Pengiriman yang diterima dalam 30 hari terakhir muncul di sini.',
                        ),
                      if (_tab == _TabSjGroup.selesai)
                        for (final s in selesai) ...[_KartuSuratJalan(s), const SizedBox(height: 12)],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      });
}

/// Konfirmasi barang sampai: nama penerima + TTD digital + foto surat jalan bertanda tangan.
Future<void> terimaSheet(BuildContext context, SuratJalanEntity sj) {
  final penerima = TextEditingController(text: sj.namaPenerima);
  final inv = gk.db.store.invoices[sj.invoiceId];
  final cod = inv?.paymentTerms == 'DP_COD';
  var lunasCod = false;
  String? foto;
  final strokes = <List<Offset>>[];
  return showGkSheet<void>(
    context,
    title: 'Serah Terima POD & COD',
    trailing: DocNumber(sj.nomorSuratJalan),
    builder: (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: StitchTokens.surfaceSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: GK.line),
            ),
            child: Row(
              children: [
                const IconBox(Icons.local_shipping_outlined, soft: Soft.sky, size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(namaCustomer(inv?.customerId ?? ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: tB),
                      const SizedBox(height: 2),
                      Text(
                        '${(sj.ekspedisi ?? sj.namaKurir ?? 'Armada').trim()}${cod && (inv?.remainingAmount ?? 0) > 0 ? ' · COD ${rp(inv!.remainingAmount)}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tSmall,
                      ),
                    ],
                  ),
                ),
                const Pill('POD Aktif', soft: Soft.ok),
              ],
            ),
          ),
          gap10,
          GkField(label: 'Nama penerima', controller: penerima, white: true, autofocus: true),
          gap10,
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Tanda Tangan Digital Penerima', style: tSmall),
              if (strokes.isNotEmpty)
                InkWell(
                  onTap: () => set(() => strokes.clear()),
                  child: Text('Ulangi TTD', style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.red)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            height: 110,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: GK.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: GestureDetector(
              onPanStart: (d) => set(() => strokes.add([d.localPosition])),
              onPanUpdate: (d) => set(() {
                if (strokes.isEmpty) strokes.add([]);
                strokes.last.add(d.localPosition);
              }),
              child: CustomPaint(
                painter: _PodSignaturePainter(strokes),
                child: strokes.isEmpty
                    ? Center(
                        child: Text('Gores tanda tangan di area ini', style: TextStyle(fontSize: 11.5, color: GK.hint)),
                      )
                    : const SizedBox.expand(),
              ),
            ),
          ),
          gap10,
          Text('Bukti diterima (wajib): foto surat jalan bertanda tangan atau screenshot chat WA.', style: tSmall),
          const SizedBox(height: 6),
          if (foto == null)
            GkButton('Foto SJ / screenshot WA', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, wide: true, onTap: () async {
              final f = await ambilFotoBukti(context, judul: 'Bukti diterima', folder: 'surat_jalan');
              if (f != null) set(() => foto = f);
            })
          else
            Row(
              children: [
                Expanded(
                  child: GkButton('Lihat Foto TTD', kind: BtnKind.tonal, icon: Icons.zoom_in_rounded, onTap: () => lihatFotoBukti(context, foto!, judul: 'Foto Surat Jalan Bertanda Tangan')),
                ),
                const SizedBox(width: 8),
                GkButton('Ganti', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, onTap: () async {
                  final f = await ambilFotoBukti(context, judul: 'Foto surat jalan');
                  if (f != null) set(() => foto = f);
                }),
              ],
            ),
          if (cod && (inv?.remainingAmount ?? 0) > 0) ...[
            gap10,
            SwitchRow(title: 'COD sudah dibayar', sub: 'Sisa ${rp(inv!.remainingAmount)} lunas di tempat', value: lunasCod, onChanged: (v) => set(() => lunasCod = v)),
          ],
          const SizedBox(height: 16),
          GkButton('Simpan', wide: true, onTap: () async {
            if (penerima.text.trim().isEmpty) return toast(context, 'Isi nama penerima.');
            if (foto == null) return toast(context, 'Lampirkan foto surat jalan bertanda tangan atau screenshot chat WA.');
            final ok = await gk.act(context, (r) async {
              await r.confirmDeliveryReceipt(suratJalanId: sj.id, namaPenerima: penerima.text.trim(), buktiFotoPath: foto, isCodPaid: lunasCod);
              return true;
            }, done: 'Diterima');
            if (ok == true && context.mounted) Navigator.pop(context);
          }),
        ])),
  );
}

class _PodSignaturePainter extends CustomPainter {
  _PodSignaturePainter(this.strokes);
  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = StitchTokens.obsidian
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length < 2) continue;
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (var i = 1; i < s.length; i++) {
        path.lineTo(s[i].dx, s[i].dy);
      }
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _PodSignaturePainter old) => true;
}

// ───────────────────────── Notifikasi (Stitch 08b_pusat_notifikasi_realtime) ─────────────────────────

class NotifikasiScreen extends StatelessWidget {
  const NotifikasiScreen({super.key});

  @override
  Widget build(BuildContext context) => LiveFuture<List<Tindakan>>(
        load: () => gk.repo.perluTindakan(),
        builder: (context, list) {
          final hari = isoTgl(DateTime.now());
          final besok = isoTgl(DateTime.now().add(const Duration(days: 1)));
          final hutang = gk.db.store.hutangPiutangs.values
              .where((h) => h.tipe == 'HUTANG' && h.status == 'Belum Lunas' && (h.jatuhTempo ?? '').isNotEmpty && normalTanggal(h.jatuhTempo!).compareTo(besok) <= 0)
              .toList();
          final isi = list.where((t) => !(gk.isOperator && t.rute != 'production' && t.rute != 'tugas_saya')).toList();
          final total = isi.length + hutang.length;
          final jmlHariIni = isi.where((t) => t.waktu == 0).length;
          final jmlLain = isi.where((t) => t.waktu != 0).length;

          return Scaffold(
            backgroundColor: GK.ground,
            body: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 768),
                  child: Column(
                    children: [
                      Container(
                        constraints: const BoxConstraints(minHeight: 64),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: GK.surface,
                          border: Border(bottom: BorderSide(color: GK.line)),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Kembali',
                              onPressed: () => Navigator.maybePop(context),
                              style: IconButton.styleFrom(
                                backgroundColor: GK.segBg,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: GK.line),
                                ),
                              ),
                              icon: Icon(Icons.arrow_back_rounded, size: 20, color: GK.ink),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Pusat Notifikasi',
                                    style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.ink),
                                  ),
                                  Text(
                                    '$total perlu ditindak · Real-Time',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: GK.muted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                          children: [
                            Row(
                              children: [
                                Expanded(child: _NotifStatTile(count: hutang.length, label: 'Jatuh Tempo', soft: Soft.amber)),
                                const SizedBox(width: 8),
                                Expanded(child: _NotifStatTile(count: jmlHariIni, label: 'Hari Ini', soft: Soft.sky)),
                                const SizedBox(width: 8),
                                Expanded(child: _NotifStatTile(count: jmlLain, label: 'Terjadwal', soft: Soft.ok)),
                              ],
                            ),
                            const SizedBox(height: 16),
                            if (total == 0)
                              const EmptyState(
                                icon: Icons.notifications_none_rounded,
                                title: 'Semua beres',
                                message: 'Tidak ada yang perlu ditindak sekarang.',
                              ),
                            if (hutang.isNotEmpty && !gk.isOperator) ...[
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  'Jatuh tempo',
                                  style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.muted),
                                ),
                              ),
                              for (final h in hutang) ...[
                                _NotifBentoCard(
                                  soft: Soft.red,
                                  badgeLabel: 'Hutang Supplier',
                                  icon: Icons.event_busy_rounded,
                                  title: normalTanggal(h.jatuhTempo!).compareTo(hari) < 0
                                      ? 'Hutang lewat tempo'
                                      : 'Hutang jatuh tempo ${normalTanggal(h.jatuhTempo!) == hari ? 'hari ini' : 'besok'}',
                                  sub: '${h.pihak} · ${rp(h.nominal)}',
                                  onTap: () => bukaRute(context, 'hutang_piutang'),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                            for (final w in [0, 1, 2])
                              if (isi.any((t) => t.waktu == w)) ...[
                                Padding(
                                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                                  child: Text(
                                    Tindakan.namaWaktu[w],
                                    style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.muted),
                                  ),
                                ),
                                for (final t in isi.where((t) => t.waktu == w)) ...[
                                  _NotifBentoCard(
                                    soft: t.rute == 'approvals' ? Soft.amber : Soft.sky,
                                    badgeLabel: t.rute == 'approvals' ? 'Approval Owner' : 'Tindakan',
                                    count: t.jumlah,
                                    icon: Icons.notifications_active_outlined,
                                    title: t.judul,
                                    sub: t.keterangan,
                                    onTap: () => bukaRute(context, t.rute),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                              ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
}

class _NotifStatTile extends StatelessWidget {
  const _NotifStatTile({required this.count, required this.label, required this.soft});
  final int count;
  final String label;
  final Soft soft;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: soft.bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count',
            style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: soft.fg),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: soft.fg),
          ),
        ],
      ),
    );
  }
}

class _NotifBentoCard extends StatelessWidget {
  const _NotifBentoCard({
    required this.soft,
    required this.badgeLabel,
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
    this.count = 0,
  });

  final Soft soft;
  final String badgeLabel;
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: GK.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: GK.line),
            boxShadow: const [BoxShadow(color: Color(0x0A0F172A), offset: Offset(0, 4), blurRadius: 12)],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: soft.bg,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(10)),
                          child: Icon(icon, size: 18, color: soft.fg),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: soft.fg),
                          ),
                        ),
                        const Spacer(),
                        if (count > 0) CountBadge(count),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: TextStyle(fontSize: 12, color: GK.muted),
                    ),
                  ],
                ),
              ),
              Container(
                color: GK.segBg,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Ketuk untuk tindak lanjuti', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: GK.muted)),
                    Icon(Icons.arrow_forward_rounded, size: 16, color: GK.red),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _cetakSj(BuildContext context, SuratJalanEntity s) {
  final inv = gk.db.store.invoices[s.invoiceId];
  if (inv == null) return;
  final cust = gk.db.store.customers[inv.customerId];
  final items = gk.db.store.invoiceItems.values.where((it) => it.invoiceId == inv.id).toList();
  showGkSheet<void>(
    context,
    title: 'Surat Jalan ${s.nomorSuratJalan}',
    builder: (ctx) => GkList(children: [
      GkTile(
        leading: const IconBox(Icons.print_rounded, soft: Soft.amber),
        title: 'Cetak / Preview Surat Jalan',
        onTap: () {
          Navigator.pop(ctx);
          PdfService.printSuratJalanPdf(
            suratJalan: s,
            invoice: inv,
            customer: cust,
            items: items,
            profile: gk.repo.getCompanyProfile(),
          );
        },
      ),
      GkTile(
        leading: const IconBox(Icons.share_rounded, soft: Soft.sky),
        title: 'Bagikan PDF Surat Jalan',
        onTap: () {
          Navigator.pop(ctx);
          PdfService.shareSuratJalanPdf(
            suratJalan: s,
            invoice: inv,
            customer: cust,
            items: items,
            profile: gk.repo.getCompanyProfile(),
          );
        },
      ),
    ]),
  );
}


/// Rencana muat harian (Odoo: batch transfer): pilih surat jalan yang searah / dijemput ekspedisi bersamaan,
/// lihat total koli, berat, dan volume, lalu bagikan daftar muat ke ekspedisi.
Future<void> _rencanaMuat(BuildContext context) {
  final calon = gk.db.store.suratJalans.values.where((s) => !sjDiterima(s)).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  if (calon.isEmpty) {
    toast(context, 'Belum ada surat jalan yang belum diterima');
    return Future.value();
  }
  final pilih = <String>{for (final s in calon) if (sjJalan(s) && !IndopackRepository.diambilSendiri(s)) s.id};
  return showGkSheet<void>(
    context,
    title: 'Rencana muat',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final dipilih = calon.where((s) => pilih.contains(s.id)).toList();
      final koli = {for (final s in dipilih) s.id: gk.repo.koliSj(s)};
      final semua = koli.values.expand((k) => k).toList();
      final kg = semua.fold(0.0, (a, k) => a + k.kg), m3 = semua.fold(0.0, (a, k) => a + volumeKoli(k)) / 1e6;
      String teks() {
        final b = StringBuffer('DAFTAR MUAT ${tglPendek(DateTime.now())}\n');
        for (final s in dipilih) {
          final inv = gk.db.store.invoices[s.invoiceId];
          final c = inv == null ? null : gk.db.store.customers[inv.customerId];
          final k = koli[s.id]!;
          b.writeln('\n${s.nomorSuratJalan} · ${c?.namaCustomer ?? '-'}${(c?.phone ?? '').isEmpty ? '' : ' (${c!.phone})'}');
          b.writeln((inv?.alamatTujuan(c) ?? c?.alamat ?? '-').replaceAll('\n', ', '));
          b.writeln('${k.length} koli · ${desimal(double.parse(k.fold(0.0, (a, x) => a + x.kg).toStringAsFixed(1)))} kg');
        }
        b.writeln('\nTOTAL ${semua.length} koli · ${desimal(double.parse(kg.toStringAsFixed(1)))} kg · ${m3.toStringAsFixed(2).replaceAll('.', ',')} m³');
        return b.toString();
      }

      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Centang surat jalan yang diangkut bersama (antar sendiri atau dijemput ekspedisi).', style: tSmall),
        gap10,
        GkList(children: [
          for (final s in calon)
            () {
              final inv = gk.db.store.invoices[s.invoiceId];
              final k = gk.repo.koliSj(s);
              return GkTile(
                leading: Checkbox(value: pilih.contains(s.id), onChanged: (v) => set(() => v == true ? pilih.add(s.id) : pilih.remove(s.id))),
                title: '${s.nomorSuratJalan} · ${namaCustomer(inv?.customerId ?? '')}',
                sub: '${k.length} koli · ${desimal(double.parse(k.fold(0.0, (a, x) => a + x.kg).toStringAsFixed(1)))} kg${(s.ekspedisi ?? '').isEmpty ? '' : ' · ${s.ekspedisi}'}',
              );
            }(),
        ]),
        if (dipilih.isNotEmpty) ...[
          gap10,
          KV('Total', '${dipilih.length} surat jalan · ${semua.length} koli', strong: true),
          KV('Berat', '${desimal(double.parse(kg.toStringAsFixed(1)))} kg'),
          KV('Volume', '${m3.toStringAsFixed(3)} m³'),
          const SizedBox(height: 12),
          GkButton('Bagikan daftar muat', icon: Icons.share_rounded, wide: true, onTap: () => SharePlus.instance.share(ShareParams(text: teks()))),
        ],
      ]);
    }),
  );
}
