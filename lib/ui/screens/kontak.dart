// Kontak (artboard H-*): customer, prospek, supplier — daftar, detail, form.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/helpers.dart' show TAHAP_PROSPEK, galeriDesain;
import '../../core/indopack_repository.dart';
import '../../core/laporan_excel.dart';
import '../../core/pdf_service.dart';
import '../../core/tindak_lanjut.dart';
import 'tindak_lanjut.dart' show TugasSection;
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/stitch_exact_components.dart';
import 'wilayah_sheet.dart' show TombolWilayah;
import 'buat_invoice.dart' show Termin, TerminX, namaMarketing, terminDariNama;
import 'ekspor.dart' show bagikanXlsx;
import 'invoices.dart' show KartuInvoice;
import 'uang.dart' show nomorWa;

Future<void> bukaWa(BuildContext context, String? hp, [String teks = '']) async {
  final n = nomorWa(hp);
  if (n.isEmpty) return toast(context, 'Nomor WA belum diisi.');
  await launchUrl(Uri.parse('https://wa.me/$n${teks.isEmpty ? '' : '?text=${Uri.encodeComponent(teks)}'}'), mode: LaunchMode.externalApplication);
}

bool _aktif(InvoiceEntity i) => i.statusApproval == 'Disetujui' && i.statusPesanan.toLowerCase() != 'batal';

List<InvoiceEntity> _invoicesCustomer(String id) =>
    gk.db.store.invoices.values.where((i) => i.customerId == id).toList()..sort((a, b) => normalTanggal(b.tanggal).compareTo(normalTanggal(a.tanggal)));

double _piutang(String id) => _invoicesCustomer(id).where(_aktif).fold(0.0, (a, i) => a + i.remainingAmount.clamp(0, double.infinity));

/// Hari sejak pesanan terakhir (null = belum pernah pesan).
int? _hariSejak(String id) {
  final last = _invoicesCustomer(id).where(_aktif).firstOrNull;
  final d = parseTgl(normalTanggal(last?.tanggal ?? ''));
  return d == null ? null : DateTime.now().difference(d).inDays;
}

/// Jarak rata-rata antar pesanan dalam hari (butuh ≥ 2 pesanan).
int? _jedaRata(String id) {
  final t = _invoicesCustomer(id).where(_aktif).map((i) => parseTgl(normalTanggal(i.tanggal))).whereType<DateTime>().toList();
  if (t.length < 2) return null;
  return (t.first.difference(t.last).inDays / (t.length - 1)).round();
}

String _namaTampil(CustomerEntity c) => (c.namaBisnis ?? '').trim().isNotEmpty ? c.namaBisnis!.trim() : c.namaCustomer;

// ───────────────────────── Customer ─────────────────────────

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  String _q = '', _f = 'Semua';

  void _pilihFilter(int nPiutang) {
    final opsi = [
      ('Semua', 'Semua Mitra'),
      ('Punya piutang', 'Punya Piutang ($nPiutang)'),
      ('Waktunya repeat', 'Waktunya Repeat'),
      ('Tidak aktif', 'Tidak Aktif (>90 hari)'),
    ];
    showGkSheet<void>(
      context,
      title: 'Filter Data Customer',
      builder: (ctx) => Column(
        children: [
          for (final o in opsi)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: _f == o.$1 ? GK.redSoft : null,
              title: Text(
                o.$2,
                style: TextStyle(
                  fontFamily: GK.font,
                  fontSize: 13,
                  fontWeight: _f == o.$1 ? FontWeight.w700 : FontWeight.w500,
                  color: _f == o.$1 ? GK.red : GK.ink,
                ),
              ),
              trailing: _f == o.$1 ? Icon(Icons.check_rounded, size: 18, color: GK.red) : null,
              onTap: () {
                setState(() => _f = o.$1);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.db.store.customers.values.toList()..sort((a, b) => _namaTampil(a).toLowerCase().compareTo(_namaTampil(b).toLowerCase()));
        final piutang = {for (final c in semua) c.id: _piutang(c.id)};
        bool repeat(CustomerEntity c) {
          final h = _hariSejak(c.id), j = _jedaRata(c.id);
          return h != null && j != null && h >= j && h <= 90;
        }

        bool tidakAktif(CustomerEntity c) => (_hariSejak(c.id) ?? 999) > 90;
        final q = _q.toLowerCase();
        final list = semua.where((c) {
          if (q.isNotEmpty && !'${c.namaCustomer} ${c.namaBisnis ?? ''} ${c.phone ?? ''}'.toLowerCase().contains(q)) return false;
          return switch (_f) { 'Punya piutang' => piutang[c.id]! > 0, 'Waktunya repeat' => repeat(c), 'Tidak aktif' => tidakAktif(c), _ => true };
        }).toList();
        final nPiutang = semua.where((c) => piutang[c.id]! > 0).length;
        final nBebasDp = semua.where((c) => c.bolehTanpaDp).length;
        final nKontrak = semua.where((c) => gk.db.specialPrices.values.any((h) => h.customerId == c.id)).length;
        final nReguler = (semua.length - nKontrak - nBebasDp).clamp(0, semua.length);
        final totalPlafon = semua.fold<double>(0, (a, c) => a + c.batasKredit);
        final aktifCount = semua.where((c) => !tidakAktif(c)).length;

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
                            icon: Icon(Icons.arrow_back_rounded, size: 18, color: GK.ink),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Data Customer',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.ink),
                                ),
                                Text(
                                  '${semua.length} Mitra Terdaftar · B2B',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: GK.muted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Prospek',
                            onPressed: () => bukaRute(context, 'prospek'),
                            style: IconButton.styleFrom(
                              backgroundColor: GK.segBg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(color: GK.line),
                              ),
                            ),
                            icon: Icon(Icons.campaign_outlined, size: 18, color: GK.ink),
                          ),
                          const SizedBox(width: 6),
                          FilledButton(
                            onPressed: () => bukaRute(context, 'customer_baru'),
                            style: FilledButton.styleFrom(
                              backgroundColor: GK.red,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              minimumSize: const Size(0, 40),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: const Text('+ Customer', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                        children: [
                          _PartnerPortfolioCard(
                            totalMitra: semua.length,
                            aktifCount: aktifCount,
                            totalPlafon: totalPlafon,
                            nKontrak: nKontrak,
                            nBebasDp: nBebasDp,
                            nReguler: nReguler,
                          ),
                          const SizedBox(height: 12),
                          GkSearch(hint: 'Cari nama mitra, PIC, WA, atau kota...', onChanged: (v) => setState(() => _q = v)),
                          const SizedBox(height: 10),
                          Material(
                            color: GK.surface,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _pilihFilter(nPiutang),
                              child: Container(
                                height: 44,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: GK.line),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Filter Mitra: $_f',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: GK.ink),
                                      ),
                                    ),
                                    Icon(Icons.expand_more_rounded, size: 18, color: GK.muted),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (list.isEmpty)
                            const EmptyState(icon: Icons.groups_outlined, title: 'Tidak ada customer', message: 'Coba kata kunci atau filter lain.')
                          else
                            for (final c in list) ...[
                              _CustomerBentoCard(
                                customer: c,
                                piutang: piutang[c.id]!,
                                isRepeat: repeat(c),
                                hasContract: gk.db.specialPrices.values.any((h) => h.customerId == c.id),
                                invCount: _invoicesCustomer(c.id).where(_aktif).length,
                                totalBelanja: _invoicesCustomer(c.id).where(_aktif).fold<double>(0, (a, i) => a + i.totalAkhir),
                                onDetail: () => bukaRute(context, 'customer:${c.id}'),
                                onRepeat: () => bukaRute(context, 'invoice_untuk:${c.id}'),
                                onWa: () => bukaWa(context, c.phone),
                              ),
                              const SizedBox(height: 14),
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
      });
}

class _PartnerPortfolioCard extends StatelessWidget {
  const _PartnerPortfolioCard({
    required this.totalMitra,
    required this.aktifCount,
    required this.totalPlafon,
    required this.nKontrak,
    required this.nBebasDp,
    required this.nReguler,
  });

  final int totalMitra;
  final int aktifCount;
  final double totalPlafon;
  final int nKontrak;
  final int nBebasDp;
  final int nReguler;

  @override
  Widget build(BuildContext context) {
    final sum = (nKontrak + nBebasDp + nReguler).clamp(1, 999999);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0D0F172A), offset: Offset(0, 6), blurRadius: 16)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Portofolio Mitra Aktif', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: GK.muted)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: GK.okSoft, borderRadius: BorderRadius.circular(999)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.trending_up_rounded, size: 13, color: GK.okDeep),
                    const SizedBox(width: 4),
                    Text('$aktifCount Aktif', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.okDeep)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '$totalMitra Mitra',
            style: TextStyle(fontFamily: GK.font, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1.1, color: GK.ink),
          ),
          const SizedBox(height: 4),
          Text(
            totalPlafon > 0 ? 'Total Plafon Kredit Aktif: ${rpRingkas(totalPlafon)}' : 'Direktori mitra & kontrak harga khusus',
            style: TextStyle(fontSize: 12, color: GK.muted),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  if (nKontrak > 0) Expanded(flex: (nKontrak * 100 / sum).round().clamp(4, 100), child: Container(color: GK.red)),
                  if (nKontrak > 0 && (nBebasDp > 0 || nReguler > 0)) const SizedBox(width: 2),
                  if (nBebasDp > 0) Expanded(flex: (nBebasDp * 100 / sum).round().clamp(4, 100), child: Container(color: GK.okDeep)),
                  if (nBebasDp > 0 && nReguler > 0) const SizedBox(width: 2),
                  if (nReguler > 0) Expanded(flex: (nReguler * 100 / sum).round().clamp(4, 100), child: Container(color: GK.grid)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _LegendDot(color: GK.red, count: nKontrak, label: 'Kontrak'),
              _LegendDot(color: GK.okDeep, count: nBebasDp, label: 'Bebas DP'),
              _LegendDot(color: GK.grid, count: nReguler, label: 'Reguler'),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.count, required this.label});
  final Color color;
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text('$count ', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.ink)),
        Text(label, style: TextStyle(fontSize: 11, color: GK.muted)),
      ],
    );
  }
}

class _CustomerBentoCard extends StatelessWidget {
  const _CustomerBentoCard({
    required this.customer,
    required this.piutang,
    required this.isRepeat,
    required this.hasContract,
    required this.invCount,
    required this.totalBelanja,
    required this.onDetail,
    required this.onRepeat,
    required this.onWa,
  });

  final CustomerEntity customer;
  final double piutang;
  final bool isRepeat;
  final bool hasContract;
  final int invCount;
  final double totalBelanja;
  final VoidCallback onDetail;
  final VoidCallback onRepeat;
  final VoidCallback onWa;

  @override
  Widget build(BuildContext context) {
    final nama = _namaTampil(customer);
    final inisial = nama.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    final limit = customer.batasKredit;
    final pct = limit > 0 ? (piutang / limit).clamp(0.0, 1.0) : 0.0;

    return Material(
      color: GK.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onDetail,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GK.line),
            boxShadow: const [BoxShadow(color: Color(0x0D0F172A), offset: Offset(0, 6), blurRadius: 16)],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: GK.redSoft,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            inisial.isEmpty ? 'IP' : inisial,
                            style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.red),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                nama,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if ((customer.namaBisnis ?? '').trim().isNotEmpty) 'PIC: ${customer.namaCustomer}',
                                  '${customer.semuaAlamat().length} alamat',
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: GK.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: onWa,
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: GK.segBg,
                              shape: BoxShape.circle,
                              border: Border.all(color: GK.line),
                            ),
                            child: Icon(Icons.chat_outlined, size: 16, color: GK.okDeep),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: onDetail,
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: GK.segBg,
                              shape: BoxShape.circle,
                              border: Border.all(color: GK.line),
                            ),
                            child: Icon(Icons.location_on_outlined, size: 16, color: GK.red),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (hasContract) const Pill('Harga Kontrak', soft: Soft.amber),
                              if (customer.bolehTanpaDp) const Pill('Bebas DP', soft: Soft.ok),
                              if (isRepeat) const Pill('Waktunya Repeat', soft: Soft.sky),
                              if (!hasContract && !customer.bolehTanpaDp && !isRepeat) const Pill('Mitra Reguler', soft: Soft.gray),
                            ],
                          ),
                        ),
                        if (limit > 0) ...[
                          const SizedBox(width: 8),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 32,
                                height: 32,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    CircularProgressIndicator(
                                      value: pct,
                                      strokeWidth: 3.5,
                                      backgroundColor: GK.grid,
                                      color: pct > 0.85 ? GK.red : GK.ok,
                                    ),
                                    Text('${(pct * 100).round()}%', style: TextStyle(fontFamily: GK.font, fontSize: 9, fontWeight: FontWeight.w700, color: GK.ink)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(pct > 0.85 ? 'Plafon Ketat' : 'Plafon Aman', style: TextStyle(fontSize: 10, color: GK.muted)),
                                  Text(rpRingkas(limit), style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: pct > 0.85 ? GK.red : GK.okDeep)),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 12,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Column(
                      children: [
                        Expanded(child: Container(color: GK.surface)),
                        Expanded(child: Container(color: GK.segBg)),
                      ],
                    ),
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: CustomPaint(painter: _CustomerDashedPainter(GK.line)),
                      ),
                    ),
                    Positioned(
                      left: -6,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: GK.ground,
                          shape: BoxShape.circle,
                          border: Border.all(color: GK.line),
                        ),
                      ),
                    ),
                    Positioned(
                      right: -6,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: GK.ground,
                          shape: BoxShape.circle,
                          border: Border.all(color: GK.line),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                color: GK.segBg,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Total Belanja (${invCount}x):', style: TextStyle(fontSize: 11, color: GK.muted)),
                            Text(rp(totalBelanja), style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink)),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('Sisa Piutang:', style: TextStyle(fontSize: 11, color: GK.muted)),
                            Text(
                              rp(piutang),
                              style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: piutang > 0 ? GK.red : GK.okDeep),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: onDetail,
                            style: OutlinedButton.styleFrom(
                              backgroundColor: GK.surface,
                              foregroundColor: GK.ink,
                              side: BorderSide(color: GK.line),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              minimumSize: const Size(0, 40),
                            ),
                            child: const Text('Detail & Kontrak', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: onRepeat,
                            style: FilledButton.styleFrom(
                              backgroundColor: GK.red,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              minimumSize: const Size(0, 40),
                            ),
                            child: const Text('Repeat Order', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ],
                    ),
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

class _CustomerDashedPainter extends CustomPainter {
  const _CustomerDashedPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final y = size.height / 2;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, y), Offset((x + 4).clamp(0, size.width), y), paint);
    }
  }

  @override
  bool shouldRepaint(_CustomerDashedPainter old) => old.color != color;
}

class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen(this.id, {super.key});
  final String id;

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  String _tab = 'Ringkas';

  @override
  Widget build(BuildContext context) => LiveFuture<(KebiasaanCustomer, List<SisaSablon>)>(
        load: () async => (await gk.repo.kebiasaanCustomer(widget.id), await gk.repo.sisaSablonCustomer(widget.id)),
        builder: (context, data) {
          final (kb, sisa) = data;
          final c = gk.db.store.customers[widget.id];
          if (c == null) return const Segera('Customer tidak ditemukan');
          final inv = _invoicesCustomer(c.id);
          final invAktif = inv.where(_aktif).toList();
          final setahun = isoTgl(DateTime.now().subtract(const Duration(days: 365)));
          final omset = invAktif.where((i) => normalTanggal(i.tanggal).compareTo(setahun) >= 0).fold(0.0, (a, i) => a + i.totalAkhir);
          final piutang = _piutang(c.id);
          final jeda = _jedaRata(c.id), sejak = _hariSejak(c.id);
          final harga = gk.repo.daftarHargaKhususCustomer(c.id);
          final desain = galeriDesain(inv, [c], {for (final i in inv) i.id: gk.db.store.invoiceItems.values.where((x) => x.invoiceId == i.id).toList()});
          final dibuat = c.createdAt > 0 ? DateTime.fromMillisecondsSinceEpoch(c.createdAt) : null;
          final namaTampil = _namaTampil(c);
          final inisial = namaTampil.trim().isEmpty
              ? '?'
              : namaTampil.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
          final subInfo = [
            if (c.namaCustomer.isNotEmpty) 'PIC: ${c.namaCustomer}',
            if ((c.phone ?? '').isNotEmpty) c.phone!,
            if ((c.lokasi ?? '').isNotEmpty) c.lokasi!,
          ].join(' · ');

          return Scaffold(
            backgroundColor: GK.ground,
            bottomNavigationBar: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  color: GK.surface,
                  border: Border(top: BorderSide(color: GK.line)),
                ),
                child: SizedBox(
                  height: 48,
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: GK.red,
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                      textStyle: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800),
                    ),
                    onPressed: () => bukaRute(context, 'invoice_untuk:${c.id}'),
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('1-Klik Repeat Order (Auto Harga Kontrak)'),
                  ),
                ),
              ),
            ),
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    decoration: BoxDecoration(
                      color: GK.surface,
                      border: Border(bottom: BorderSide(color: GK.line)),
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: () => Navigator.maybePop(context),
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: GK.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: GK.line),
                            ),
                            child: Icon(Icons.arrow_back_rounded, size: 19, color: GK.ink),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Detail Mitra & Kontrak',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: GK.ink),
                              ),
                              Text(
                                dibuat == null ? 'Kode: ${c.id}' : 'Kode: ${c.id} · Sejak ${bulanPendek[dibuat.month - 1]} ${dibuat.year}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: GK.font, fontSize: 11, color: GK.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => bukaWa(context, c.phone),
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(color: GK.okSoft, shape: BoxShape.circle),
                            child: Icon(Icons.chat_outlined, size: 18, color: GK.okDeep),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () async {
                            final items = <String, List<InvoiceItemEntity>>{};
                            for (final x in gk.db.store.invoiceItems.values) {
                              items.putIfAbsent(x.invoiceId, () => []).add(x);
                            }
                            try {
                              await bagikanXlsx(
                                  LaporanExcel.riwayatPesanan(c, inv, items),
                                  'Riwayat_${c.namaCustomer.replaceAll(RegExp('[^A-Za-z0-9]+'), '_')}_${DateTime.now().millisecondsSinceEpoch}.xlsx');
                            } catch (e) {
                              if (context.mounted) toast(context, 'Gagal export: $e');
                            }
                          },
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: GK.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: GK.line),
                            ),
                            child: Icon(Icons.table_chart_outlined, size: 18, color: GK.ink),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => bukaRute(context, 'customer_edit:${c.id}'),
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: GK.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: GK.line),
                            ),
                            child: Icon(Icons.edit_outlined, size: 18, color: GK.ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [GK.red, GK.redDeep],
                            ),
                            boxShadow: const [BoxShadow(color: Color(0x389B0B24), blurRadius: 18, offset: Offset(0, 8))],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(10)),
                                    child: Text(inisial, style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w800, color: GK.red)),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          namaTampil,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
                                        ),
                                        if (subInfo.isNotEmpty)
                                          Text(
                                            subInfo,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 11, color: Color(0xD9FFFFFF)),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(99)),
                                    child: Text(
                                      c.bolehTanpaDp ? 'VIP Bebas DP' : 'Wajib DP',
                                      style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    'Sisa Piutang: ${rpRingkas(piutang)}',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xE6FFFFFF)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(child: _PassStatTile('Omset 12 Bln', rpRingkas(omset))),
                                  const SizedBox(width: 8),
                                  Expanded(child: _PassStatTile('Total Order', '${invAktif.length} Invoice')),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _PassStatTile(
                                      'Rata Order',
                                      invAktif.isEmpty ? '—' : rpRingkas(omset / invAktif.length),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: GK.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: GK.line),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Izinkan Produksi Tanpa DP (VIP)',
                                  style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink),
                                ),
                              ),
                              Switch.adaptive(
                                value: c.bolehTanpaDp,
                                activeTrackColor: GK.okDeep,
                                onChanged: (v) async {
                                  if (!gk.isOwner) {
                                    toast(context, 'Izin tanpa DP hanya bisa diubah Owner.');
                                    return;
                                  }
                                  await gk.act(context, (r) async {
                                    await r.saveCustomer(c.copyWith(bolehTanpaDp: v));
                                    return true;
                                  }, done: v ? 'VIP Tanpa DP diaktifkan' : 'VIP Tanpa DP dimatikan');
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        StitchSegmentedPill<String>(
                          items: const [('Ringkas', 'Ringkas'), ('Pesanan', 'Pesanan'), ('Harga', 'Harga khusus')],
                          value: _tab,
                          onChanged: (v) => setState(() => _tab = v),
                        ),
                        const SizedBox(height: 12),
                        if (_tab == 'Ringkas') ...[
                          _BentoCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Harga Kontrak Khusus (${harga.length} SKU)',
                                        style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink),
                                      ),
                                    ),
                                    InkWell(
                                      onTap: () => bukaRute(context, 'hpp_untuk:${c.id}'),
                                      borderRadius: BorderRadius.circular(99),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(color: GK.amberSoft, borderRadius: BorderRadius.circular(99)),
                                        child: Text('+ Atur SKU', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.amber)),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                if (harga.isEmpty)
                                  Text('Belum ada harga khusus. Tersimpan otomatis saat invoice disetujui.', style: tMuted)
                                else
                                  for (final h in harga.take(4)) ...[
                                    Builder(builder: (context) {
                                      final prod = gk.db.store.products[h.kodeBarang];
                                      final normal = prod?.hargaJual ?? 0;
                                      final hemat = normal > 0 && h.hargaKhusus < normal ? ((normal - h.hargaKhusus) / normal * 100) : 0.0;
                                      return Container(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(12)),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 36,
                                              height: 36,
                                              decoration: BoxDecoration(
                                                color: GK.surface,
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(color: GK.line),
                                              ),
                                              child: Icon(Icons.inventory_2_outlined, size: 18, color: GK.muted),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(prod?.namaBarang ?? h.kodeBarang, maxLines: 1, overflow: TextOverflow.ellipsis, style: tB),
                                                  Text(normal > 0 ? 'Normal: ${rp(normal)}' : h.kodeBarang, style: tSmall),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Column(
                                              crossAxisAlignment: CrossAxisAlignment.end,
                                              children: [
                                                Text('${rp(h.hargaKhusus)} / pcs', style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.okDeep)),
                                                if (hemat > 0)
                                                  Container(
                                                    margin: const EdgeInsets.only(top: 3),
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(color: GK.okSoft, borderRadius: BorderRadius.circular(99)),
                                                    child: Text('Hemat ${hemat.toStringAsFixed(1)}%', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: GK.okDeep)),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      );
                                    }),
                                  ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          if ((kb.printSablon ?? '').isNotEmpty || sisa.isNotEmpty) ...[
                            _BentoCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if ((kb.printSablon ?? '').isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: GK.redSoft, borderRadius: BorderRadius.circular(99)),
                                          child: Text('SABLON MITRA', style: TextStyle(fontFamily: GK.font, fontSize: 10, fontWeight: FontWeight.w700, color: GK.red)),
                                        ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          [if ((kb.printSablon ?? '').isNotEmpty) kb.printSablon!, if ((kb.warnaSablon ?? '').isNotEmpty) kb.warnaSablon!].join(' · '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: tB,
                                        ),
                                      ),
                                      if (sisa.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: GK.okSoft, borderRadius: BorderRadius.circular(99)),
                                          child: Text('${angka(sisa.fold<double>(0, (a, x) => a + x.qty))} pcs sisa', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: GK.okDeep)),
                                        ),
                                    ],
                                  ),
                                  if (sisa.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    for (final x in sisa)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(child: Text(x.namaBarang, style: tSmall)),
                                            Text('${angka(x.qty)} pcs', style: tB),
                                          ],
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          _BentoCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${c.semuaAlamat().length} Alamat Kirim Aktif',
                                        style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink),
                                      ),
                                    ),
                                    InkWell(
                                      onTap: () => _tambahAlamat(context, c),
                                      borderRadius: BorderRadius.circular(99),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(color: GK.skySoft, borderRadius: BorderRadius.circular(99)),
                                        child: Text('+ Alamat', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.sky)),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                if (c.semuaAlamat().isEmpty)
                                  Text('Belum ada alamat kirim.', style: tMuted)
                                else
                                  for (final (i, a) in c.semuaAlamat().indexed)
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(12)),
                                      child: Row(
                                        children: [
                                          Icon(Icons.location_on_outlined, size: 18, color: GK.sky),
                                          const SizedBox(width: 8),
                                          Expanded(child: Text(a, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: GK.ink))),
                                          if (i == 0)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(8), border: Border.all(color: GK.line)),
                                              child: Text('Utama', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: GK.muted)),
                                            ),
                                        ],
                                      ),
                                    ),
                              ],
                            ),
                          ),
                          if (inv.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            InkWell(
                              onTap: () => bukaRute(context, 'order:${inv.first.id}'),
                              borderRadius: BorderRadius.circular(18),
                              child: _BentoCard(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Transaksi Terakhir · ${tglDari(normalTanggal(inv.first.tanggal))}', style: tSmall),
                                          const SizedBox(height: 2),
                                          Text(inv.first.nomorInvoice, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink)),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(rp(inv.first.totalAkhir), style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.okDeep)),
                                        const SizedBox(height: 3),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: inv.first.remainingAmount <= 0 ? GK.okSoft : GK.amberSoft,
                                            borderRadius: BorderRadius.circular(99),
                                          ),
                                          child: Text(
                                            inv.first.remainingAmount <= 0 ? 'Lunas' : 'Sisa ${rpRingkas(inv.first.remainingAmount)}',
                                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: inv.first.remainingAmount <= 0 ? GK.okDeep : GK.amber),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          _BentoCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Kebiasaan & Profil',
                                        style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(color: GK.okSoft, borderRadius: BorderRadius.circular(999)),
                                      child: Text('Otomatis', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: GK.okDeep)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Divider(height: 1, color: GK.line),
                                const SizedBox(height: 4),
                                if (kb.barang.isNotEmpty) KV('Produk favorit', gk.db.store.products[kb.barang.first]?.namaBarang ?? kb.barang.first),
                                if (jeda != null) KV('Repeat', 'tiap ±$jeda hari'),
                                if (jeda != null && sejak != null) KV('Pesan lagi kira-kira', tgl(DateTime.now().add(Duration(days: (jeda - sejak).clamp(0, 365))))),
                                KV('PIC', c.namaCustomer),
                                if ((c.phone ?? '').isNotEmpty) KV('WhatsApp', c.phone!),
                                if ((c.lokasi ?? '').isNotEmpty) KV('Kota', c.lokasi!),
                                if ((c.jenisUsaha ?? '').isNotEmpty) KV('Jenis usaha', c.jenisUsaha!),
                                if (terminDariNama(c.terminDefault) case final t?) KV('Default pembayaran', t.label),
                                if ((c.marketing ?? '').isNotEmpty) KV('Marketing', c.marketing!),
                                if ((c.email ?? '').isNotEmpty) KV('Email', c.email!),
                                if ((c.npwp ?? '').isNotEmpty) KV('NPWP', c.npwp!),
                              ],
                            ),
                          ),
                          if (desain.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _BentoCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text('Desain / Logo Sablon', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                                      ),
                                      Pill('${desain.length} desain', soft: Soft.sky),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  for (final (idx, dz) in desain.indexed) ...[
                                    if (idx > 0) Divider(height: 12, color: GK.line),
                                    InkWell(
                                      onTap: () => bukaRute(context, 'order:${dz.invoiceId}'),
                                      borderRadius: BorderRadius.circular(10),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 4),
                                        child: Row(
                                          children: [
                                            const IconBox(Icons.image_outlined, soft: Soft.sky),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(dz.ringkasanBarang.isEmpty ? 'Logo' : dz.ringkasanBarang, style: tB),
                                                  const SizedBox(height: 2),
                                                  Row(children: [DocNumber(dz.nomorInvoice), Text(' · ${tglDari(normalTanggal(dz.tanggal))}', style: tSmall)]),
                                                ],
                                              ),
                                            ),
                                            Icon(Icons.chevron_right_rounded, size: 18, color: GK.muted),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                          OrangKontakSection(bacaOrangKontak(c.kontakLain), (l) => gk.repo.saveCustomer(c.copyWith(kontakLain: tulisOrangKontak(l)))),
                          TugasSection(refTipe: refCustomer, refId: c.id),
                          const StitchSectionHeader('Riwayat perubahan'),
                          RiwayatDokumen([c.id]),
                        ],
                        if (_tab == 'Pesanan') ...[
                          if (inv.isEmpty) const EmptyState(icon: Icons.receipt_long_outlined, title: 'Belum ada pesanan', message: 'Buat invoice pertama dari tombol di bawah.'),
                          for (final i in inv.take(50)) ...[KartuInvoice(i), gap10],
                        ],
                        if (_tab == 'Harga') ...[
                          GkButton('Atur HPP & harga customer ini', kind: BtnKind.outline, small: true, icon: Icons.calculate_outlined, wide: true, onTap: () => bukaRute(context, 'hpp_untuk:${c.id}')),
                          gap10,
                          if (harga.isEmpty) GkCard(child: Text('Belum ada harga khusus. Harga khusus tersimpan otomatis saat invoice disetujui.', style: tMuted)),
                          if (harga.isNotEmpty)
                            GkList(children: [
                              for (final h in harga)
                                GkTile(
                                  title: gk.db.store.products[h.kodeBarang]?.namaBarang ?? h.kodeBarang,
                                  subWidget: CodeTag(h.kodeBarang),
                                  trailing: Text(rp(h.hargaKhusus), style: tB),
                                ),
                            ]),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

  Future<void> _tambahAlamat(BuildContext context, CustomerEntity c) {
    final a = TextEditingController();
    return showGkSheet<void>(
      context,
      title: 'Tambah alamat kirim',
      builder: (context) => Column(children: [
        GkField(label: 'Alamat (cabang, jalan, kota)', controller: a, lines: 3, autofocus: true),
        TombolWilayah(alamat: a),
        const SizedBox(height: 16),
        GkButton('Simpan', wide: true, onTap: () async {
          if (a.text.trim().isEmpty) return;
          final ok = await gk.act(context, (r) async {
            await r.addCustomerAddress(c.id, a.text.trim());
            return true;
          }, done: 'Alamat ditambah');
          if (ok == true && context.mounted) Navigator.pop(context);
        }),
      ]),
    );
  }
}

class _PassStatTile extends StatelessWidget {
  const _PassStatTile(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(10)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Color(0xCCFFFFFF))),
            const SizedBox(height: 2),
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white)),
          ],
        ),
      );
}

class _BentoCard extends StatelessWidget {
  const _BentoCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: GK.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: GK.line),
          boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: child,
      );
}

class _Angka extends StatelessWidget {
  const _Angka(this.v, this.l);
  final String v, l;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        Text(l, style: const TextStyle(color: Color(0xFFD9D5CD), fontSize: 12)),
      ]);
}

class CustomerFormScreen extends StatefulWidget {
  const CustomerFormScreen({super.key, this.id, this.dariProspek});
  final String? id;
  final ProspekEntity? dariProspek;

  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  late final CustomerEntity? _lama = widget.id == null ? null : gk.db.store.customers[widget.id];
  late final _usaha = TextEditingController(text: _lama?.namaBisnis ?? widget.dariProspek?.nama);
  late final _pic = TextEditingController(text: _lama?.namaCustomer);
  late final _wa = TextEditingController(text: _lama?.phone ?? widget.dariProspek?.wa);
  late final _kota = TextEditingController(text: _lama?.lokasi ?? widget.dariProspek?.lokasi);
  late final _alamat = TextEditingController(text: _lama?.alamat);
  late final _email = TextEditingController(text: _lama?.email);
  late final _npwp = TextEditingController(text: _lama?.npwp);
  final _cabang = TextEditingController();
  late bool _tanpaDp = _lama?.bolehTanpaDp ?? false;
  late String? _jenis = _lama?.jenisUsaha;
  late final _jenisLain = TextEditingController(text: _jenis != null && !jenisUsahaPilihan.contains(_jenis) ? _jenis : null);
  late Termin? _termin = terminDariNama(_lama?.terminDefault);
  late String? _marketing = _lama?.marketing;
  bool _busy = false;

  @override
  Widget build(BuildContext context) => GkPage(
        title: _lama == null ? 'Customer baru' : 'Ubah customer',
        subtitle: 'Wajib: nama & WA',
        back: true,
        // Bertumpuk dan selebar layar: bersebelahan, salah satu label selalu terpotong di HP.
        bottom: StickyBar(children: [
          if (_lama == null) GkButton('Simpan & buat invoice', wide: true, busy: _busy, onTap: () => _simpan(true)),
          GkButton('Simpan', kind: BtnKind.outline, wide: true, busy: _busy, onTap: () => _simpan(false)),
        ]),
        children: [
          // Pemilih kontak HP tidak ada di versi web.
          if (_lama == null && !kIsWeb) ...[
            gap10,
            GkList(children: [
              GkTile(
                leading: const IconBox(Icons.contacts_rounded, soft: Soft.sky),
                title: 'Ambil dari kontak HP',
                sub: 'Isi nama & nomor otomatis',
                trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: _dariKontak,
              ),
            ]),
          ],
          const SectionHeader('Usaha'),
          GkCard(
            child: Column(children: [
              GkField(label: 'Nama usaha *', controller: _usaha),
              gap10,
              Two(GkField(label: 'PIC', controller: _pic), GkField(label: 'WhatsApp *', controller: _wa, keyboard: TextInputType.phone)),
              gap10,
              GkField(label: 'Kota / area', controller: _kota),
              gap10,
              Two(GkField(label: 'Email', controller: _email, keyboard: TextInputType.emailAddress), GkField(label: 'NPWP (faktur pajak)', controller: _npwp)),
              const Note('Nomor WA wajib untuk kirim invoice & pengingat.'),
              gap10,
              const _Label('Jenis usaha'),
              SizedBox(width: double.infinity, child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final j in [...jenisUsahaPilihan, 'Lainnya'])
                  ChoiceTag(j, selected: j == 'Lainnya' ? (_jenis != null && !jenisUsahaPilihan.contains(_jenis)) : _jenis == j,
                      onTap: () => setState(() => _jenis = _jenis == j ? null : (j == 'Lainnya' ? _jenisLain.text : j))),
              ])),
              if (_jenis != null && !jenisUsahaPilihan.contains(_jenis)) ...[gap10, GkField(label: 'Jenis usaha lain', controller: _jenisLain)],
            ]),
          ),
          SectionHeader(_lama == null ? 'Cabang pertama' : 'Alamat kirim utama'),
          GkCard(
            child: Column(children: [
              if (_lama == null) ...[GkField(label: 'Nama cabang (opsional)', controller: _cabang, hint: 'mis. Pamulang'), gap10],
              GkField(label: 'Alamat kirim', controller: _alamat, lines: 3),
              TombolWilayah(alamat: _alamat, kota: _kota),
              if (_lama == null) const Note('Cabang lain bisa ditambah dari detail customer → Alamat.'),
            ]),
          ),
          const SectionHeader('Pembayaran'),
          GkCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const _Label('Default pembayaran (terisi otomatis di invoice)'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in Termin.values) ChoiceTag(t.label, selected: _termin == t, onTap: () => setState(() => _termin = _termin == t ? null : t)),
              ]),
              if (namaMarketing().isNotEmpty) ...[
                gap14,
                const _Label('Marketing (fee otomatis saat invoice lunas)'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final m in <String?>[null, ...namaMarketing()])
                    ChoiceTag(m ?? 'Tanpa marketing', selected: _marketing == m, onTap: () => setState(() => _marketing = m)),
                ]),
              ],
              gkDivider,
              SwitchRow(title: 'Boleh tanpa DP', sub: 'Pesanan langsung diproses tanpa menunggu DP', value: _tanpaDp, onChanged: (v) => setState(() => _tanpaDp = v), owner: true),
            ]),
          ),
        ],
      );

  /// Pemilih kontak bawaan HP (tanpa izin baca semua kontak).
  Future<void> _dariKontak() async {
    try {
      final k = await FlutterNativeContactPicker().selectPhoneNumber();
      if (k == null || !mounted) return;
      setState(() {
        if ((k.fullName ?? '').trim().isNotEmpty) {
          _pic.text = k.fullName!.trim();
          if (_usaha.text.trim().isEmpty) _usaha.text = k.fullName!.trim();
        }
        final no = k.selectedPhoneNumber ?? k.phoneNumbers?.firstOrNull;
        if (no != null) _wa.text = no;
      });
    } catch (e) {
      if (mounted) toast(context, 'Kontak tidak bisa dibuka: $e');
    }
  }

  Future<void> _simpan(bool lanjutInvoice) async {
    final usaha = _usaha.text.trim(), pic = _pic.text.trim();
    if (usaha.isEmpty && pic.isEmpty) return toast(context, 'Isi nama usaha.');
    if (_wa.text.trim().isEmpty) return toast(context, 'Isi nomor WA.');
    if (_tanpaDp != (_lama?.bolehTanpaDp ?? false) && !gk.isOwner) {
      return toast(context, 'Izin tanpa DP hanya bisa diubah Owner.');
    }
    setState(() => _busy = true);
    final c = CustomerEntity(
      id: _lama?.id ?? 'CUST-${DateTime.now().millisecondsSinceEpoch}',
      namaCustomer: pic.isEmpty ? usaha : pic,
      namaBisnis: usaha.isEmpty ? null : usaha,
      phone: _wa.text.trim(),
      // Alamat tetap satu teks (sama dengan Kotlin); nama cabang ditulis di depannya.
      alamat: _cabang.text.trim().isEmpty ? _alamat.text.trim() : '${_cabang.text.trim()} — ${_alamat.text.trim()}',
      lokasi: _kota.text.trim().isEmpty ? null : _kota.text.trim(),
      alamatLain: _lama?.alamatLain,
      bolehTanpaDp: _tanpaDp,
      batasKredit: _lama?.batasKredit ?? 0, // kolom lama, tidak dipakai lagi (batas kredit dihapus owner 2026-10-20)
      createdAt: _lama?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
      jenisUsaha: _jenis == null ? null : (jenisUsahaPilihan.contains(_jenis) ? _jenis : (_jenisLain.text.trim().isEmpty ? null : _jenisLain.text.trim())),
      terminDefault: _termin?.name,
      marketing: _marketing,
      email: _email.text.trim().isEmpty ? null : _email.text.trim(),
      npwp: _npwp.text.trim().isEmpty ? null : _npwp.text.trim(),
      kontakLain: _lama?.kontakLain,
    );
    final ok = await gk.act(context, (r) async {
      await r.saveCustomer(c);
      final p = widget.dariProspek;
      if (p != null) await r.simpanProspek(p.copyWith(tahap: 'Deal', customerId: c.id));
      return true;
    }, done: 'Customer disimpan');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok != true) return;
    if (lanjutInvoice) {
      Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => halamanRuteId['invoice_untuk']!(c.id)));
    } else {
      Navigator.pop(context);
    }
  }
}

// ───────────────────────── Prospek ─────────────────────────

class ProspekScreen extends StatefulWidget {
  const ProspekScreen({super.key});

  @override
  State<ProspekScreen> createState() => _ProspekScreenState();
}

class _ProspekScreenState extends State<ProspekScreen> {
  late String _tahap = TAHAP_PROSPEK.firstWhere((t) => gk.db.store.prospeks.values.any((p) => p.tahap == t), orElse: () => 'Baru');
  bool _modePipeline = true;

  void _pilihTahap(List<ProspekEntity> semua) {
    showGkSheet<void>(
      context,
      title: 'Filter Tahap Prospek',
      builder: (ctx) => Column(
        children: [
          for (final t in TAHAP_PROSPEK)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: _tahap == t ? GK.redSoft : null,
              title: Text(
                '$t (${semua.where((p) => p.tahap == t).length})',
                style: TextStyle(
                  fontFamily: GK.font,
                  fontSize: 13,
                  fontWeight: _tahap == t ? FontWeight.w700 : FontWeight.w500,
                  color: _tahap == t ? GK.red : GK.ink,
                ),
              ),
              trailing: _tahap == t ? Icon(Icons.check_rounded, size: 18, color: GK.red) : null,
              onTap: () {
                setState(() {
                  _tahap = t;
                  _modePipeline = t != 'Deal' && t != 'Batal';
                });
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.db.store.prospeks.values.toList();
        final hari = isoTgl(DateTime.now());
        final aktif = semua.where((p) => p.tahap != 'Deal' && p.tahap != 'Batal').toList();
        final hariIni = aktif.where((p) => (p.followUp ?? '').isNotEmpty && normalTanggal(p.followUp!).compareTo(hari) <= 0).length;
        final list = semua.where((p) => p.tahap == _tahap).toList()..sort((a, b) => (a.followUp ?? '9').compareTo(b.followUp ?? '9'));
        final batas = DateTime.now().subtract(const Duration(days: 90)).millisecondsSinceEpoch;
        final baru90 = semua.where((p) => p.createdAt >= batas).toList();
        final jadi90 = baru90.where((p) => p.tahap == 'Deal').length;
        final winRate = baru90.isEmpty ? 0.0 : jadi90 / baru90.length;

        return Scaffold(
          backgroundColor: GK.ground,
          body: SafeArea(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  decoration: BoxDecoration(
                    color: GK.surface,
                    border: Border(bottom: BorderSide(color: GK.line)),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () => Navigator.maybePop(context),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: GK.segBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: GK.line),
                          ),
                          child: Icon(Icons.arrow_back_rounded, size: 20, color: GK.ink),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Penawaran & Prospek B2B',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w700, color: GK.ink),
                            ),
                            Text(
                              '${aktif.length} Prospek Aktif · ${semua.length} Total',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: GK.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: GK.red,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          textStyle: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () => _form(context, null),
                        child: const Text('+ Prospek'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(99)),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() {
                                  _modePipeline = true;
                                  if (_tahap == 'Deal' || _tahap == 'Batal') _tahap = 'Baru';
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: _modePipeline ? GK.red : Colors.transparent,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    'Pipeline Aktif',
                                    style: TextStyle(
                                      fontFamily: GK.font,
                                      fontSize: 12,
                                      fontWeight: _modePipeline ? FontWeight.w700 : FontWeight.w600,
                                      color: _modePipeline ? Colors.white : GK.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() {
                                  _modePipeline = false;
                                  if (_tahap != 'Deal' && _tahap != 'Batal') _tahap = 'Deal';
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: !_modePipeline ? GK.red : Colors.transparent,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    'Deal & Selesai',
                                    style: TextStyle(
                                      fontFamily: GK.font,
                                      fontSize: 12,
                                      fontWeight: !_modePipeline ? FontWeight.w700 : FontWeight.w600,
                                      color: !_modePipeline ? Colors.white : GK.muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: () => _pilihTahap(semua),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: GK.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: GK.line),
                            boxShadow: const [BoxShadow(color: Color(0x080F172A), blurRadius: 8, offset: Offset(0, 2))],
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Tahap: $_tahap (${list.length})',
                                  style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w600, color: GK.ink),
                                ),
                              ),
                              Icon(Icons.expand_more_rounded, size: 20, color: GK.muted),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: GK.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: GK.line),
                          boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(color: GK.okSoft, borderRadius: BorderRadius.circular(99)),
                                    child: Text('Konversi 90 Hari', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: GK.okDeep)),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '$jadi90 dari ${baru90.length} Prospek',
                                    style: TextStyle(fontFamily: GK.font, fontSize: 18, fontWeight: FontWeight.w800, color: GK.ink),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${aktif.length} Prospek Aktif · $hariIni Follow-Up Hari Ini',
                                    style: TextStyle(fontSize: 11.5, color: GK.muted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            GkRing(
                              value: winRate,
                              size: 64,
                              center: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('${(winRate * 100).round()}%', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w800, color: GK.okDeep)),
                                  Text('Win', style: TextStyle(fontSize: 9, color: GK.muted)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (hariIni > 0) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: GK.amberSoft,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0x33D97706)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.event_rounded, size: 16, color: GK.amber),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '$hariIni follow-up jatuh hari ini',
                                  style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.amber),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (list.isEmpty)
                        EmptyState(icon: Icons.campaign_outlined, title: 'Kosong', message: 'Tidak ada prospek di tahap $_tahap.'),
                      for (final p in list) ...[
                        _KartuProspek(p, onEdit: () => _form(context, p)),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      });

  Future<void> _form(BuildContext context, ProspekEntity? lama) {
    final nama = TextEditingController(text: lama?.nama), wa = TextEditingController(text: lama?.wa), lokasi = TextEditingController(text: lama?.lokasi);
    final minat = TextEditingController(text: lama?.produkMinat), catatan = TextEditingController(text: lama?.catatan);
    var sumber = lama?.sumber ?? 'WA';
    var follow = lama?.followUp;
    return showGkSheet<void>(
      context,
      title: lama == null ? 'Prospek baru' : 'Ubah prospek',
      builder: (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GkField(label: 'Nama usaha *', controller: nama, white: true, autofocus: lama == null),
            gap10,
            Two(GkField(label: 'WhatsApp', controller: wa, keyboard: TextInputType.phone, white: true), GkField(label: 'Lokasi', controller: lokasi, white: true)),
            gap10,
            GkField(label: 'Minat (produk, jumlah)', controller: minat, white: true),
            Padding(padding: EdgeInsets.fromLTRB(4, 14, 4, 6), child: Text('Sumber', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600))),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final s in const ['WA', 'Instagram', 'Referensi', 'Datang langsung', 'Lainnya']) ChoiceTag(s, selected: sumber == s, onTap: () => set(() => sumber = s))]),
            gap10,
            GkField(
              label: 'Follow-up',
              key: ValueKey(follow),
              initial: follow == null ? '' : tglDari(follow),
              readOnly: true,
              white: true,
              icon: Icons.event_outlined,
              onTap: () async {
                final d = await showDatePicker(context: context, firstDate: DateTime.now().subtract(const Duration(days: 30)), lastDate: DateTime.now().add(const Duration(days: 365)), initialDate: parseTgl(follow) ?? DateTime.now());
                if (d != null) set(() => follow = isoTgl(d));
              },
            ),
            gap10,
            GkField(label: 'Catatan', controller: catatan, white: true, lines: 2),
            const SizedBox(height: 16),
            Row(children: [
              if (lama != null) ...[
                Expanded(
                  flex: 10,
                  child: GkButton('Hapus', kind: BtnKind.text, onTap: () async {
                    if (!await confirmDialog(context, title: 'Hapus prospek?', message: lama.nama, yes: 'Hapus', danger: true)) return;
                    if (!context.mounted) return;
                    final ok = await gk.act(context, (r) async {
                      await r.hapusProspek(lama);
                      return true;
                    }, done: 'Dihapus');
                    if (ok == true && context.mounted) Navigator.pop(context);
                  }),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 14,
                child: GkButton('Simpan', onTap: () async {
                  if (nama.text.trim().isEmpty) return toast(context, 'Isi nama.');
                  String? isi(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
                  final now = DateTime.now().millisecondsSinceEpoch;
                  final p = (lama ?? ProspekEntity(id: 'PRS-$now', nama: '', createdAt: now)).copyWith(
                    nama: nama.text.trim(),
                    wa: isi(wa),
                    lokasi: isi(lokasi),
                    produkMinat: isi(minat),
                    catatan: isi(catatan),
                    sumber: sumber,
                    followUp: follow,
                  );
                  final ok = await gk.act(context, (r) async {
                    await r.simpanProspek(p);
                    return true;
                  }, done: 'Prospek disimpan');
                  if (ok == true && context.mounted) Navigator.pop(context);
                }),
              ),
            ]),
          ])),
    );
  }
}

class _KartuProspek extends StatelessWidget {
  const _KartuProspek(this.p, {required this.onEdit});
  final ProspekEntity p;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final i = TAHAP_PROSPEK.indexOf(p.tahap);
    final berikut = i >= 0 && i < TAHAP_PROSPEK.indexOf('Deal') - 1 ? TAHAP_PROSPEK[i + 1] : null;
    final hari = isoTgl(DateTime.now());
    final fu = (p.followUp ?? '').isEmpty ? null : normalTanggal(p.followUp!);
    final isDue = fu != null && fu.compareTo(hari) <= 0;
    final statusLabel = fu != null ? (fu == hari ? 'Follow-Up Hari Ini' : 'FU: ${tglDari(fu)}') : p.tahap;
    final statusBg = p.tahap == 'Deal'
        ? GK.okSoft
        : (isDue ? GK.amberSoft : GK.skySoft);
    final statusFg = p.tahap == 'Deal'
        ? GK.okDeep
        : (isDue ? GK.amber : GK.sky);
    final ringkasan = [
      if ((p.lokasi ?? '').isNotEmpty) p.lokasi!,
      if ((p.produkMinat ?? '').isNotEmpty) p.produkMinat!,
    ].join(' · ');

    return Container(
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: onEdit,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('${p.id} · ${p.sumber}', style: TextStyle(fontSize: 11, color: GK.muted)),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(99)),
                          child: Text(statusLabel, style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: statusFg)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(p.nama, style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink)),
                    if (ringkasan.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(ringkasan, style: TextStyle(fontSize: 12, color: GK.muted)),
                    ],
                    if ((p.catatan ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(p.catatan!, maxLines: 2, overflow: TextOverflow.ellipsis, style: tMuted),
                    ],
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 12,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Column(
                    children: [
                      Expanded(child: Container(color: GK.surface)),
                      Expanded(child: Container(color: GK.segBg)),
                    ],
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: CustomPaint(painter: _CustomerDashedPainter(GK.line)),
                    ),
                  ),
                  Positioned(
                    left: -6,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(color: GK.ground, shape: BoxShape.circle, border: Border.all(color: GK.line)),
                    ),
                  ),
                  Positioned(
                    right: -6,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(color: GK.ground, shape: BoxShape.circle, border: Border.all(color: GK.line)),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              color: GK.segBg,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: GK.surface,
                        foregroundColor: GK.ink,
                        side: BorderSide(color: GK.line),
                        minimumSize: const Size(0, 36),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        textStyle: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                      onPressed: () => bukaWa(context, p.wa),
                      icon: const Icon(Icons.chat_outlined, size: 15),
                      label: const Text('Kirim WA'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (p.tahap != 'Deal' && p.tahap != 'Batal')
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: GK.red,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          textStyle: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () {
                          if (berikut != null) {
                            gk.act(context, (r) async {
                              await r.simpanProspek(p.copyWith(tahap: berikut));
                              return true;
                            });
                          } else {
                            Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CustomerFormScreen(dariProspek: p)));
                          }
                        },
                        child: Text(berikut != null ? 'Ke $berikut →' : 'Jadi Customer →'),
                      ),
                    )
                  else if (p.customerId != null)
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: GK.surface,
                          foregroundColor: GK.red,
                          side: BorderSide(color: GK.line),
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          textStyle: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () => bukaRute(context, 'customer:${p.customerId}'),
                        child: const Text('Lihat Customer'),
                      ),
                    )
                  else
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: GK.surface,
                          foregroundColor: GK.ink,
                          side: BorderSide(color: GK.line),
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          textStyle: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                        onPressed: onEdit,
                        child: const Text('Edit Prospek'),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Supplier ─────────────────────────

String _jenisSupplier(SupplierEntity s) => s.isMarketing ? 'Marketing' : (s.tarifSablonPerPcs > 0 ? 'Jasa sablon' : 'Barang');

double _hutangSupplier(SupplierEntity s) =>
    gk.db.store.hutangPiutangs.values.where((h) => h.tipe == 'HUTANG' && h.status == 'Belum Lunas' && h.pihak == s.nama).fold(0.0, (a, h) => a + h.nominal);

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  String _q = '', _f = 'Semua';

  void _pilihKategori(BuildContext context) {
    showGkSheet<void>(
      context,
      title: 'Filter Kategori Supplier',
      builder: (ctx) => Column(
        children: [
          for (final j in const ['Semua', 'Barang', 'Jasa sablon', 'Marketing'])
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: _f == j ? GK.redSoft : null,
              title: Text(j, style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: _f == j ? FontWeight.w700 : FontWeight.w500, color: _f == j ? GK.red : GK.ink)),
              trailing: _f == j ? Icon(Icons.check_rounded, size: 18, color: GK.red) : null,
              onTap: () {
                setState(() => _f = j);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.db.store.suppliers.values.toList()..sort((a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()));
        final hutang = {for (final s in semua) s.id: _hutangSupplier(s)};
        final total = hutang.values.fold(0.0, (a, b) => a + b);
        final q = _q.toLowerCase();
        final list = semua.where((s) => (_f == 'Semua' || _jenisSupplier(s) == _f) && (q.isEmpty || '${s.nama} ${s.pic ?? ''} ${s.catatan ?? ''}'.toLowerCase().contains(q))).toList();
        final penawarans = gk.db.store.penawaranSuppliers.values.where((p) => p.harga > 0).toList()..sort((a, b) => a.harga.compareTo(b.harga));
        final poCounts = <String, int>{};
        for (final p in gk.db.store.purchaseOrders.values) {
          poCounts[p.supplierId] = (poCounts[p.supplierId] ?? 0) + 1;
        }

        return Scaffold(
          backgroundColor: GK.ground,
          body: SafeArea(
            child: Column(
              children: [
                StitchSubPageHeader(
                  title: 'Master Supplier',
                  subtitle: '${semua.length} Mitra · Hutang ${rpRingkas(total)}',
                  actions: [
                    StitchHeaderIconBtn(
                      icon: Icons.swap_horiz_rounded,
                      tooltip: 'Hutang Piutang',
                      onTap: () => bukaRute(context, 'hutang_piutang'),
                    ),
                  ],
                  cta: StitchHeaderCtaPill(
                    label: '+ Supplier',
                    onTap: () => bukaRute(context, 'supplier_baru'),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                    children: [
                      GkSearch(hint: 'Cari nama supplier, PIC, atau produk...', onChanged: (v) => setState(() => _q = v)),
                      const SizedBox(height: 10),
                      StitchFilterDropdownPill(
                        label: 'Kategori: $_f',
                        onTap: () => _pilihKategori(context),
                      ),
                      if (penawarans.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: StitchTokens.successContainer,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Komparasi Harga Penawaran Terbaru (${penawarans.first.kodeBarang})',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w800, color: StitchTokens.successDeep),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Pill('Harga Terbaik', soft: Soft.ok),
                                ],
                              ),
                              const SizedBox(height: 10),
                              for (var i = 0; i < penawarans.take(2).length; i++) ...[
                                if (i > 0) const SizedBox(height: 6),
                                Builder(builder: (_) {
                                  final pw = penawarans[i];
                                  final supObj = semua.where((x) => x.nama == pw.supplier).firstOrNull;
                                  final selisih = i == 0 && penawarans.length > 1 ? penawarans[1].harga - pw.harga : 0.0;
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: i == 0 ? StitchTokens.successDeep : GK.line,
                                        width: i == 0 ? 1.5 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(pw.supplier, style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.ink)),
                                              Text(
                                                '${supObj != null ? 'Tempo ${supObj.terminHari} Hari' : 'Penawaran aktif'} · Berlaku ${tglDari(normalTanggal(pw.berlakuSampai))}',
                                                style: TextStyle(fontSize: 10.5, color: GK.muted),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              '${rp(pw.harga)} / pcs',
                                              style: TextStyle(
                                                fontFamily: GK.font,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                color: i == 0 ? StitchTokens.successDeep : GK.ink,
                                              ),
                                            ),
                                            if (selisih > 0)
                                              Container(
                                                margin: const EdgeInsets.only(top: 3),
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(color: StitchTokens.successContainer, borderRadius: BorderRadius.circular(999)),
                                                child: Text('Hemat ${rp(selisih)}/pcs', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: StitchTokens.successDeep)),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            ],
                          ),
                        ),
                      ],
                      if (_f == 'Marketing' && list.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        GkCard(
                          leaf: true,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              const IconBox(Icons.picture_as_pdf_rounded, soft: Soft.red),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Surat Penunjukan Marketing', style: tB),
                                    Text('${list.length} personel marketing terdaftar · 1 halaman per orang', style: tSmall),
                                  ],
                                ),
                              ),
                              GkButton(
                                'Cetak Semua',
                                icon: Icons.print_rounded,
                                small: true,
                                kind: BtnKind.tonal,
                                onTap: () {
                                  final agents = list.map((m) => MarketingAgentData(
                                    id: m.id,
                                    nama: m.nama,
                                    alamat: m.alamat.isEmpty ? 'Padang, Sumatera Barat' : m.alamat,
                                    noHp: m.kontak ?? '-',
                                    wilayah: (m.catatan != null && m.catatan!.trim().isNotEmpty) ? m.catatan! : 'SUMATERA BARAT',
                                  )).toList();
                                  PdfService.printSuratMarketingPdf(
                                    daftarMarketing: agents,
                                    template: SuratMarketingTemplate.load(localDb: gk.local, profile: gk.db.store.companyProfile, utama: gk.rekening.utama),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (list.isEmpty)
                        const EmptyState(icon: Icons.store_outlined, title: 'Tidak ada supplier', message: 'Tambah supplier dari tombol + Supplier di kanan atas.')
                      else
                        for (final s in list) ...[
                          Container(
                            decoration: BoxDecoration(
                              color: GK.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: GK.line),
                              boxShadow: const [BoxShadow(color: Color(0x0A18181B), blurRadius: 10, offset: Offset(0, 3))],
                            ),
                            child: InkWell(
                              onTap: () => bukaRute(context, 'supplier:${s.id}'),
                              borderRadius: BorderRadius.circular(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Monogram(s.nama, tone: toneFor(s.nama), small: true),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(s.nama, style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: GK.ink)),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${s.alamat.isEmpty ? 'Indonesia' : s.alamat.split(',').first}${(s.pic ?? '').isNotEmpty ? ' · PIC: ${s.pic}' : ''}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontSize: 11.5, color: GK.muted),
                                              ),
                                              const SizedBox(height: 8),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                children: [
                                                  Pill(_jenisSupplier(s), soft: Soft.gray),
                                                  Pill(s.terminHari > 0 ? 'Tempo ${s.terminHari} Hr' : 'COD', soft: Soft.sky),
                                                  if (hutang[s.id]! > 0) Pill('Hutang ${rpRingkas(hutang[s.id]!)}', soft: Soft.red),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(Icons.chevron_right_rounded, color: GK.hint),
                                      ],
                                    ),
                                  ),
                                  Divider(height: 1, color: GK.line),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Total PO: ${poCounts[s.id] ?? poCounts[s.nama] ?? 0}×${s.tarifSablonPerPcs > 0 ? ' · ${rp(s.tarifSablonPerPcs)}/cup' : ''}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: GK.muted),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        StitchHeaderCtaPill(
                                          label: 'Buat PO Baru',
                                          icon: Icons.arrow_forward_rounded,
                                          onTap: () => bukaRute(context, 'po_untuk:${s.id}'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      });
}

class SupplierDetailScreen extends StatelessWidget {
  const SupplierDetailScreen(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => LiveFuture<VendorSummary?>(
      load: () async => gk.db.store.suppliers[id] == null ? null : gk.repo.getVendorSummary(gk.db.store.suppliers[id]!),
      builder: (context, ringkas) {
        final s = gk.db.store.suppliers[id];
        if (s == null) return const Segera('Supplier tidak ditemukan');
        final setahun = isoTgl(DateTime.now().subtract(const Duration(days: 365)));
        final po = gk.db.store.purchaseOrders.values.where((p) => p.supplierId == s.id || p.supplierId == s.nama).toList()
          ..sort((a, b) => normalTanggal(b.tanggalPesan).compareTo(normalTanggal(a.tanggalPesan)));
        final beli = po.where((p) => p.status != 'Batal' && normalTanggal(p.tanggalPesan).compareTo(setahun) >= 0).fold(0.0, (a, p) => a + p.totalHarga);
        final hutang = _hutangSupplier(s);
        return GkPage(
          title: s.nama,
          subtitle: _jenisSupplier(s),
          back: true,
          actions: [GkIconButton(icon: Icons.edit_outlined, label: 'Ubah', onTap: () => bukaRute(context, 'supplier_edit:${s.id}'))],
          children: [
            GkCard(
              leafL: true,
              tone: Tone.ink,
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Pembelian 12 bulan', style: TextStyle(color: Color(0xFFD9D5CD), fontWeight: FontWeight.w600)),
                Text(rp(beli), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                Container(height: 1, color: const Color(0x38FFFFFF), margin: const EdgeInsets.fromLTRB(0, 12, 0, 10)),
                Row(children: [Expanded(child: _Angka('${po.length}', 'PO')), Expanded(child: _Angka(rpRingkas(hutang), 'hutang'))]),
              ]),
            ),
            gap10,
            Row(children: [
              Expanded(child: GkButton('WA ${(s.pic ?? s.nama).split(' ').first}', kind: BtnKind.outline, icon: Icons.chat_outlined, onTap: () => bukaWa(context, s.kontak))),
              if (_jenisSupplier(s) == 'Barang') ...[
                const SizedBox(width: 10),
                Expanded(child: GkButton('PO baru', icon: Icons.add_rounded, onTap: () => bukaRute(context, 'po_untuk:${s.id}'))),
              ],
            ]),
            const SectionHeader('Kontak & legal'),
            GkList(children: [
              GkTile(leading: const IconBox(Icons.person_outline_rounded, soft: Soft.gray), title: s.pic ?? '—', sub: 'PIC · ${s.kontak ?? '-'}'),
              GkTile(leading: const IconBox(Icons.location_on_outlined, soft: Soft.gray), title: s.alamat.isEmpty ? '—' : s.alamat),
              if ((s.npwp ?? '').isNotEmpty) GkTile(leading: const IconBox(Icons.badge_outlined, soft: Soft.gray), title: 'NPWP', sub: s.npwp),
              if ((s.rekening ?? '').isNotEmpty) GkTile(leading: const IconBox(Icons.account_balance_outlined, soft: Soft.gray), title: s.rekening!),
              if ((s.email ?? '').isNotEmpty) GkTile(leading: const IconBox(Icons.mail_outline_rounded, soft: Soft.gray), title: s.email!),
            ]),
            OrangKontakSection(bacaOrangKontak(s.kontakLain), (l) => gk.repo.saveSupplier(s.copyWith(kontakLain: tulisOrangKontak(l)))),
            if (s.isMarketing) ...[
              const SectionHeader('Surat Penunjukan Marketing', trailing: OwnerTag()),
              GkCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Surat Tugas Resmi Marketing Wilayah', style: tB),
                    const SizedBox(height: 4),
                    Text(
                      'Format resmi penunjukan marketing (wilayah ${s.catatan?.trim().isNotEmpty == true ? s.catatan! : 'Sumatera Barat'}) '
                      'dengan 4 ruang lingkup tugas, 4 ketentuan pemesanan, dan rekening resmi pembayaran.',
                      style: tSmall,
                    ),
                    gap14,
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        GkButton(
                          'Cetak Surat Penunjukan',
                          icon: Icons.print_rounded,
                          small: true,
                          onTap: () {
                            final agent = MarketingAgentData(
                              id: s.id,
                              nama: s.nama,
                              alamat: s.alamat.isEmpty ? 'Padang, Sumatera Barat' : s.alamat,
                              noHp: s.kontak ?? '-',
                              wilayah: (s.catatan != null && s.catatan!.trim().isNotEmpty) ? s.catatan! : 'SUMATERA BARAT',
                            );
                            PdfService.printSuratMarketingPdf(
                              daftarMarketing: [agent],
                              template: SuratMarketingTemplate.load(localDb: gk.local, profile: gk.db.store.companyProfile, utama: gk.rekening.utama),
                            );
                          },
                        ),
                        GkButton(
                          'Bagikan PDF',
                          icon: Icons.share_rounded,
                          kind: BtnKind.outline,
                          small: true,
                          onTap: () {
                            final agent = MarketingAgentData(
                              id: s.id,
                              nama: s.nama,
                              alamat: s.alamat.isEmpty ? 'Padang, Sumatera Barat' : s.alamat,
                              noHp: s.kontak ?? '-',
                              wilayah: (s.catatan != null && s.catatan!.trim().isNotEmpty) ? s.catatan! : 'SUMATERA BARAT',
                            );
                            PdfService.shareSuratMarketingPdf(
                              daftarMarketing: [agent],
                              template: SuratMarketingTemplate.load(localDb: gk.local, profile: gk.db.store.companyProfile, utama: gk.rekening.utama),
                            );
                          },
                        ),
                        GkButton(
                          'Ubah Template',
                          icon: Icons.tune_rounded,
                          kind: BtnKind.text,
                          small: true,
                          onTap: () => _editTemplateMarketingSheet(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              gap10,
            ],
            const SectionHeader('Aturan beli'),
            GkCard(
              child: Column(children: [
                KV('Termin', s.terminHari > 0 ? 'Tempo ${s.terminHari} hari' : 'COD / tunai'),
                if (s.tarifSablonPerPcs > 0) KV('Tarif sablon', '${rp(s.tarifSablonPerPcs)} / cup'),
                if ((s.catatan ?? '').isNotEmpty) KV('Catatan', s.catatan!),
              ]),
            ),
            SectionHeader('Penawaran harga', action: 'Tambah', onAction: () => penawaranSheet(context, s.nama)),
            () {
              final hari = isoTgl(DateTime.now());
              final l = gk.db.store.penawaranSuppliers.values.where((p) => p.supplier.trim().toLowerCase() == s.nama.trim().toLowerCase()).toList()
                ..sort((a, b) => b.berlakuSampai.compareTo(a.berlakuSampai));
              if (l.isEmpty) return GkCard(child: Text('Belum ada penawaran. Catat harga yang dikirim supplier lewat WA supaya ikut dibandingkan.', style: tMuted));
              return GkList(children: [
                for (final p in l)
                  GkTile(
                    title: gk.db.store.products[p.kodeBarang]?.namaBarang ?? p.kodeBarang,
                    sub: '${p.diskonPersen > 0 ? 'diskon ${desimal(p.diskonPersen)}% · ' : ''}${p.minQty > 0 ? 'min ${angka(p.minQty)} pcs · ' : ''}${p.leadTimeHari > 0 ? 'sampai ${p.leadTimeHari} hari · ' : ''}s/d ${tglDari(p.berlakuSampai)}',
                    onTap: () => penawaranSheet(context, s.nama, lama: p),
                    trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(rp(p.hargaSetelahDiskon), style: tB),
                      if (p.diskonPersen > 0) Text('dari ${rp(p.harga)}', style: tSmall),
                      if (p.berlakuSampai.compareTo(hari) < 0) const Pill('Kedaluwarsa', soft: Soft.gray),
                    ]),
                  ),
              ]);
            }(),
            const SectionHeader('Kinerja'),
            () {
              final k = gk.repo.skorSupplier(s);
              if (k.poDiterima == 0) return GkCard(child: Text('Belum ada PO yang diterima dari supplier ini.', style: tMuted));
              return GkCard(
                child: Column(children: [
                  KV('PO diterima', '${k.poDiterima}'),
                  KV('Tepat waktu', k.tepatWaktuPersen == null ? '— (tanpa estimasi)' : '${k.tepatWaktuPersen!.round()}%'),
                  KV('Reject QC saat diterima', k.rejectPersen == null ? '—' : '${desimal(k.rejectPersen!)}%'),
                  KV('Lead time rata-rata', k.leadTimeHari == null ? '—' : '${desimal(k.leadTimeHari!)} hari'),
                ]),
              );
            }(),
            if ((ringkas?.hargaTerakhir ?? const []).isNotEmpty) ...[
              const SectionHeader('Barang & harga terakhir'),
              GkList(children: [
                for (final h in ringkas!.hargaTerakhir)
                  GkTile(
                    title: h.namaBarang,
                    subWidget: Row(children: [Flexible(child: CodeTag(h.kodeBarang)), Text(' · ${tglDari(normalTanggal(h.tanggal))}', style: tSmall)]),
                    trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(rp(h.hargaTerakhir), style: tB),
                      if (h.hargaSebelumnya != null && h.hargaSebelumnya != h.hargaTerakhir)
                        Text('${h.hargaTerakhir > h.hargaSebelumnya! ? '▲' : '▼'} dari ${rp(h.hargaSebelumnya!)}',
                            style: TextStyle(fontSize: 11, color: h.hargaTerakhir > h.hargaSebelumnya! ? GK.redDeep : GK.ok)),
                    ]),
                  ),
              ]),
            ],
            if (po.isNotEmpty) ...[
              const SectionHeader('Purchase order'),
              GkList(children: [
                for (final p in po.take(30))
                  GkTile(
                    title: p.nomorPO,
                    sub: '${tglDari(normalTanggal(p.tanggalPesan))} · ${p.status}',
                    trailing: Text(rpRingkas(p.totalHarga), style: tB),
                    onTap: () => bukaRute(context, 'po:${p.id}'),
                  ),
              ]),
            ],
          ],
        );
      },
    );
}

class SupplierFormScreen extends StatefulWidget {
  const SupplierFormScreen({super.key, this.id});
  final String? id;

  @override
  State<SupplierFormScreen> createState() => _SupplierFormScreenState();
}

class _SupplierFormScreenState extends State<SupplierFormScreen> {
  late final SupplierEntity? _lama = widget.id == null ? null : gk.db.store.suppliers[widget.id];
  late final _nama = TextEditingController(text: _lama?.nama);
  late final _pic = TextEditingController(text: _lama?.pic);
  late final _wa = TextEditingController(text: _lama?.kontak);
  late final _alamat = TextEditingController(text: _lama?.alamat);
  late final _email = TextEditingController(text: _lama?.email);
  late final _npwp = TextEditingController(text: _lama?.npwp);
  late final _rek = TextEditingController(text: _lama?.rekening);
  late final _catatan = TextEditingController(text: _lama?.catatan);
  late final _tarif = TextEditingController(text: (_lama?.tarifSablonPerPcs ?? 0) > 0 ? angka(_lama!.tarifSablonPerPcs) : '');
  late int _termin = _lama?.terminHari ?? 0;
  late String _jenis = _lama == null ? 'Barang' : _jenisSupplier(_lama);
  bool _busy = false;

  @override
  Widget build(BuildContext context) => GkPage(
        title: _lama == null ? 'Tambah supplier' : 'Ubah supplier',
        subtitle: 'Bisa dilengkapi nanti',
        back: true,
        bottom: StickyBar(children: [GkButton('Simpan supplier', wide: true, busy: _busy, onTap: _simpan)]),
        children: [
          const SectionHeader('Jenis'),
          SegmentedTabs<String>(items: const [('Barang', 'Barang'), ('Jasa sablon', 'Jasa sablon'), ('Marketing', 'Marketing')], value: _jenis, onChanged: (v) => setState(() => _jenis = v)),
          const SectionHeader('Identitas'),
          GkCard(
            child: Column(children: [
              GkField(label: 'Nama *', controller: _nama),
              gap10,
              Two(GkField(label: 'PIC', controller: _pic), GkField(label: 'WhatsApp', controller: _wa, keyboard: TextInputType.phone)),
              gap10,
              GkField(label: 'Alamat', controller: _alamat, lines: 2),
              TombolWilayah(alamat: _alamat),
              gap10,
              GkField(label: 'Email', controller: _email, keyboard: TextInputType.emailAddress),
              gap10,
              GkField(label: 'NPWP', controller: _npwp),
              gap10,
              GkField(label: 'Rekening (bank, nomor, a.n.)', controller: _rek),
            ]),
          ),
          const SectionHeader('Aturan'),
          GkCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_jenis == 'Barang') ...[
                Text('Termin', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, children: [for (final (v, l) in const [(0, 'COD'), (14, 'Tempo 14'), (30, 'Tempo 30'), (45, 'Tempo 45')]) ChoiceTag(l, selected: _termin == v, onTap: () => setState(() => _termin = v))]),
              ],
              if (_jenis == 'Jasa sablon') GkField(label: 'Tarif per cup', controller: _tarif, prefix: 'Rp ', keyboard: TextInputType.number, help: 'Dipakai untuk hutang jasa sablon saat tugas selesai'),
              if (_jenis == 'Marketing') const Note('Fee marketing dicatat sebagai hutang saat invoice lunas.'),
              gap10,
              GkField(label: 'Catatan (kategori, lead time, minimal order)', controller: _catatan, lines: 2),
            ]),
          ),
        ],
      );

  Future<void> _simpan() async {
    if (_nama.text.trim().isEmpty) return toast(context, 'Isi nama supplier.');
    if (_jenis == 'Jasa sablon' && parseAngka(_tarif.text) <= 0) return toast(context, 'Isi tarif per cup.');
    String? isi(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    setState(() => _busy = true);
    final s = SupplierEntity(
      id: _lama?.id ?? 'SUP-${DateTime.now().millisecondsSinceEpoch}',
      nama: _nama.text.trim(),
      kontak: isi(_wa),
      alamat: _alamat.text.trim(),
      pic: isi(_pic),
      npwp: isi(_npwp),
      rekening: isi(_rek),
      terminHari: _jenis == 'Barang' ? _termin : 0,
      catatan: isi(_catatan),
      tarifSablonPerPcs: _jenis == 'Jasa sablon' ? parseAngka(_tarif.text).toDouble() : 0,
      isMarketing: _jenis == 'Marketing',
      createdAt: _lama?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
      email: isi(_email),
      kontakLain: _lama?.kontakLain,
    );
    final ok = await gk.act(context, (r) async {
      await r.saveSupplier(s);
      return true;
    }, done: 'Supplier disimpan');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok == true) Navigator.pop(context);
  }
}

/// Pilihan jenis usaha customer (Industry di Odoo), untuk laporan omzet per jenis usaha.
const jenisUsahaPilihan = ['Kedai kopi', 'Resto & kafe', 'Minuman (boba, jus, teh)', 'Bakery & dessert', 'Katering', 'Reseller kemasan'];

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        // Selebar kartu supaya rata kiri dengan pilihan di bawahnya.
        width: double.infinity,
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
      );
}

/// Catat / ubah penawaran harga supplier (Odoo: vendor pricelist).
Future<void> penawaranSheet(BuildContext context, String supplier, {PenawaranSupplierEntity? lama}) {
  String? kode = lama?.kodeBarang;
  final cari = TextEditingController();
  final harga = TextEditingController(text: lama == null ? '' : angka(lama.harga));
  final diskon = TextEditingController(text: (lama?.diskonPersen ?? 0) > 0 ? desimal(lama!.diskonPersen) : '');
  final minQty = TextEditingController(text: lama == null || lama.minQty == 0 ? '' : angka(lama.minQty));
  final catatan = TextEditingController(text: lama?.catatan);
  final lead = TextEditingController(text: (lama?.leadTimeHari ?? 0) > 0 ? '${lama!.leadTimeHari}' : '');
  var sampai = lama == null ? DateTime.now().add(const Duration(days: 30)) : (DateTime.tryParse(lama.berlakuSampai) ?? DateTime.now());
  return showGkSheet<void>(
    context,
    title: lama == null ? 'Penawaran harga baru' : 'Ubah penawaran',
    trailing: Text(supplier, style: tSmall),
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final q = cari.text.trim().toLowerCase();
      final barang = gk.db.store.products.values
          .where((p) => !p.isArchived && (q.isEmpty || '${p.namaBarang} ${p.kodeBarang}'.toLowerCase().contains(q)))
          .take(8)
          .toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (kode == null) ...[
          GkField(label: 'Cari barang', controller: cari, white: true, autofocus: true, onChanged: (_) => set(() {})),
          gap10,
          GkList(children: [
            for (final p in barang) GkTile(title: p.namaBarang, sub: p.kodeBarang, onTap: () => set(() => kode = p.kodeBarang)),
          ]),
        ] else ...[
          GkTile(
            title: gk.db.store.products[kode]?.namaBarang ?? kode!,
            sub: kode,
            trailing: lama == null ? GkButton('Ganti', kind: BtnKind.text, small: true, onTap: () => set(() => kode = null)) : null,
          ),
          gap10,
          Two(
            GkField(label: 'Harga / pcs', controller: harga, white: true, prefix: 'Rp ', keyboard: TextInputType.number),
            GkField(label: 'Diskon %', controller: diskon, white: true, suffix: '%', keyboard: TextInputType.number),
          ),
          gap10,
          GkField(label: 'Minimal qty (opsional)', controller: minQty, white: true, keyboard: TextInputType.number),
          gap10,
          GkTile(
            title: 'Berlaku sampai',
            trailing: Text(tglHari(sampai), style: tB),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: sampai, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 730)));
              if (d != null) set(() => sampai = d);
            },
          ),
          gap10,
          GkField(label: 'Lead time: barang sampai berapa hari sejak PO (opsional)', controller: lead, white: true, keyboard: TextInputType.number, suffix: 'hari'),
          gap10,
          GkField(label: 'Catatan (opsional)', controller: catatan, white: true),
          const SizedBox(height: 16),
          GkButton('Simpan penawaran', wide: true, onTap: () async {
            final ok = await gk.act(context, (r) async {
              await r.simpanPenawaran(PenawaranSupplierEntity(
                id: lama?.id ?? 'PNW-${DateTime.now().millisecondsSinceEpoch}',
                supplier: supplier,
                kodeBarang: kode!,
                harga: parseAngka(harga.text).toDouble(),
                diskonPersen: double.tryParse(diskon.text.replaceAll(',', '.').trim()) ?? 0.0,
                minQty: parseAngka(minQty.text),
                berlakuSampai: isoTgl(sampai),
                catatan: catatan.text.trim().isEmpty ? null : catatan.text.trim(),
                tanggal: lama?.tanggal ?? isoTgl(DateTime.now()),
                leadTimeHari: parseAngka(lead.text),
              ));
              return true;
            }, done: 'Penawaran disimpan');
            if (ok == true && context.mounted) Navigator.pop(context);
          }),
          if (lama != null) ...[
            gap10,
            GkButton('Hapus penawaran', kind: BtnKind.text, icon: Icons.delete_outline_rounded, wide: true, onTap: () async {
              final ok = await gk.act(context, (r) async {
                await r.hapusPenawaran(lama.id);
                return true;
              }, done: 'Penawaran dihapus');
              if (ok == true && context.mounted) Navigator.pop(context);
            }),
          ],
        ],
      ]);
    }),
  );
}


/// Orang kontak tambahan (Odoo: Contacts & Addresses): owner, purchasing, keuangan, gudang; tiap orang bisa di-WA.
class OrangKontakSection extends StatelessWidget {
  const OrangKontakSection(this.daftar, this.simpan, {super.key});
  final List<OrangKontak> daftar;
  final Future<void> Function(List<OrangKontak>) simpan;

  static const _jabatan = ['Owner', 'Purchasing', 'Keuangan', 'Gudang', 'Barista / outlet'];

  Future<void> _ubah(BuildContext context, int? i) async {
    final lama = i == null ? null : daftar[i];
    final nama = TextEditingController(text: lama?.nama), wa = TextEditingController(text: lama?.wa), email = TextEditingController(text: lama?.email);
    final jabatan = TextEditingController(text: lama?.jabatan);
    await showGkSheet<void>(
      context,
      title: i == null ? 'Tambah orang kontak' : 'Ubah orang kontak',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GkField(label: 'Nama', controller: nama, white: true, autofocus: i == null),
            gap10,
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final j in _jabatan) ChoiceTag(j, selected: jabatan.text == j, onTap: () => set(() => jabatan.text = j)),
            ]),
            gap10,
            GkField(label: 'Jabatan', controller: jabatan, white: true, onChanged: (_) => set(() {})),
            gap10,
            Two(GkField(label: 'WhatsApp', controller: wa, keyboard: TextInputType.phone, white: true),
                GkField(label: 'Email', controller: email, keyboard: TextInputType.emailAddress, white: true)),
            const SizedBox(height: 16),
            GkButton('Simpan', wide: true, onTap: () async {
              if (nama.text.trim().isEmpty) return;
              final baru = (nama: nama.text.trim(), jabatan: jabatan.text.trim(), wa: wa.text.trim(), email: email.text.trim());
              final l = [...daftar];
              i == null ? l.add(baru) : l[i] = baru;
              final ok = await gk.act(ctx, (_) async {
                await simpan(l);
                return true;
              }, done: 'Orang kontak disimpan');
              if (ok == true && ctx.mounted) Navigator.pop(ctx);
            }),
            if (i != null)
              GkButton('Hapus', kind: BtnKind.text, wide: true, onTap: () async {
                final ok = await gk.act(ctx, (_) async {
                  await simpan([...daftar]..removeAt(i));
                  return true;
                }, done: 'Orang kontak dihapus');
                if (ok == true && ctx.mounted) Navigator.pop(ctx);
              }),
          ])),
    );
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader('Orang kontak', action: 'Tambah', onAction: () => _ubah(context, null)),
        if (daftar.isEmpty)
          GkCard(child: Text('Simpan owner, purchasing, keuangan, dll. supaya jelas harus menghubungi siapa.', style: tMuted))
        else
          GkList(children: [
            for (var i = 0; i < daftar.length; i++)
              GkTile(
                leading: const IconBox(Icons.person_outline_rounded, soft: Soft.gray),
                title: daftar[i].nama,
                sub: [daftar[i].jabatan, daftar[i].wa, daftar[i].email].where((x) => x.isNotEmpty).join(' · '),
                trailing: daftar[i].wa.isEmpty ? null : IconButton(icon: const Icon(Icons.chat_outlined), tooltip: 'WhatsApp', onPressed: () => bukaWa(context, daftar[i].wa)),
                onTap: () => _ubah(context, i),
              ),
          ]),
      ]);
}

void _editTemplateMarketingSheet(BuildContext context) {
  final current = SuratMarketingTemplate.load(localDb: gk.local, profile: gk.db.store.companyProfile, utama: gk.rekening.utama);
  final penandatanganCtrl = TextEditingController(text: current.namaPenandatangan);
  final jabatanCtrl = TextEditingController(text: current.jabatanPenandatangan);
  final alamatUsahaCtrl = TextEditingController(text: current.alamatUsaha);
  final bankCtrl = TextEditingController(text: current.bankName);
  final rekCtrl = TextEditingController(text: current.accountNumber);
  final anCtrl = TextEditingController(text: current.accountHolder);
  final kotaCtrl = TextEditingController(text: current.kotaSurat);

  showGkSheet<void>(
    context,
    title: 'Template Surat Marketing',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Pengaturan format resmi surat penunjukan marketing wilayah.', style: tSmall),
        gap10,
        Two(
          GkField(label: 'Nama penandatangan', controller: penandatanganCtrl, white: true),
          GkField(label: 'Jabatan penandatangan', controller: jabatanCtrl, white: true),
        ),
        gap10,
        GkField(label: 'Alamat usaha', controller: alamatUsahaCtrl, lines: 2, white: true),
        gap10,
        Two(
          GkField(label: 'Bank rekening resmi', controller: bankCtrl, white: true),
          GkField(label: 'Nomor rekening resmi', controller: rekCtrl, white: true),
        ),
        gap10,
        Two(
          GkField(label: 'Atas nama rekening', controller: anCtrl, white: true),
          GkField(label: 'Kota surat', controller: kotaCtrl, white: true),
        ),
        gap10,
        GkButton('Simpan Template', wide: true, onTap: () async {
          final updated = SuratMarketingTemplate(
            companyName: current.companyName,
            street: current.street,
            cityPostal: current.cityPostal,
            phone: current.phone,
            instagram: current.instagram,
            namaPenandatangan: penandatanganCtrl.text.trim(),
            jabatanPenandatangan: jabatanCtrl.text.trim(),
            alamatUsaha: alamatUsahaCtrl.text.trim(),
            bankName: bankCtrl.text.trim(),
            accountNumber: rekCtrl.text.trim(),
            accountHolder: anCtrl.text.trim(),
            ruangLingkup: current.ruangLingkup,
            ketentuan: current.ketentuan,
            kotaSurat: kotaCtrl.text.trim(),
          );
          await SuratMarketingTemplate.save(gk.local, updated);
          if (ctx.mounted) Navigator.pop(ctx);
          if (context.mounted) toast(context, 'Template surat marketing berhasil disimpan');
        }),
      ]);
    }),
  );
}
