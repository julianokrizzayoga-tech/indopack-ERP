// Papan Produksi Mesin Rotary (1:1 Stitch 33_Papan_Produksi_Mesin_Rotary).
import 'package:flutter/material.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../app.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/indopack_bento_kit.dart' show kIndoPackTabular;
import '../widgets/stitch_exact_components.dart' show StitchTokens;

enum TahapTugas {
  stokKurang('Stok kurang', Soft.amber),
  antre('Antre', Soft.sky),
  dikerjakan('Dikerjakan', Soft.red),
  terkendala('Terkendala', Soft.red),
  siapKirim('Selesai produksi', Soft.ok),
  dikirimSebagian('Dikirim sebagian', Soft.amber),
  dikirim('Dikirim', Soft.ok),
  diterima('Diterima', Soft.ok),
  selesai('Selesai', Soft.gray);

  const TahapTugas(this.label, this.soft);
  final String label;
  final Soft soft;

  bool get aktif => index <= TahapTugas.terkendala.index;
}

InvoiceEntity? _invoice(ProductionTaskEntity t) {
  final ref = gk.db.taskInvoiceRefs.where((r) => r.taskId == t.id).firstOrNull;
  return ref == null ? null : gk.db.store.invoices[ref.invoiceId];
}

TahapTugas tahapTugas(ProductionTaskEntity t, [Map<String, int> kurang = const {}]) {
  final st = t.status.toLowerCase();
  if (t.status == 'Terkendala') return TahapTugas.terkendala;
  if (st == 'selesai') {
    final inv = _invoice(t);
    if (inv == null) return TahapTugas.selesai;
    if (inv.tanggalKirim == null && gk.repo.kirimanSebagian(inv.id).isNotEmpty) return TahapTugas.dikirimSebagian;
    return switch (tahapInvoice(inv)) {
      Tahap.lunas => TahapTugas.selesai,
      Tahap.dikirim => inv.deliveryReceivedDate != null ? TahapTugas.diterima : TahapTugas.dikirim,
      _ => TahapTugas.siapKirim,
    };
  }
  if (st == 'proses') return TahapTugas.dikerjakan;
  return kurang.containsKey(t.id) ? TahapTugas.stokKurang : TahapTugas.antre;
}

class PapanProduksiScreen extends StatefulWidget {
  const PapanProduksiScreen({super.key});

  @override
  State<PapanProduksiScreen> createState() => _PapanProduksiScreenState();
}

class _PapanProduksiScreenState extends State<PapanProduksiScreen> {
  bool _tabAktif = true;
  DateTime _bulan = DateTime(DateTime.now().year, DateTime.now().month);
  int? _tglPilih;
  String _mesin = 'Semua';
  String _q = '';

  void _geserBulan(int delta) {
    setState(() {
      _bulan = DateTime(_bulan.year, _bulan.month + delta);
      _tglPilih = null;
    });
  }

  Future<void> _pilihMesin(List<String> opsi) async {
    final chosen = await showGkSheet<String>(
      context,
      title: 'Filter Mesin Rotary',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final m in opsi)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: m == _mesin ? StitchTokens.primaryContainer : null,
              title: Text(
                m == 'Semua' ? 'Semua Rotary' : m,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: m == _mesin ? FontWeight.w700 : FontWeight.w500,
                  color: m == _mesin ? StitchTokens.primary : StitchTokens.obsidian,
                ),
              ),
              trailing: m == _mesin ? const Icon(Icons.check_rounded, size: 18, color: StitchTokens.primary) : null,
              onTap: () => Navigator.pop(ctx, m),
            ),
        ],
      ),
    );
    if (chosen != null) setState(() => _mesin = chosen);
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final repo = gk.repo, profil = gk.db.store.companyProfile;
        final jadwal = repo.susunJadwal(repo.getActiveProductionTasks(), profil);
        final urutan = {for (final (i, j) in jadwal.tugas.indexed) j.task.id: i};
        final kurang = repo.kekuranganStokTugas([for (final j in jadwal.tugas) j.task]);

        final semua = [
          for (final t in gk.db.store.productionTasks.values)
            if (!t.status.toLowerCase().contains('batal')) (t, tahapTugas(t, kurang)),
        ];

        final mesinSet = <String>{'Semua', 'Rotary 01', 'Rotary 02', 'Rotary 03'};
        for (final (t, _) in semua) {
          final m = (t.mesin ?? '').trim();
          if (m.isNotEmpty) mesinSet.add(m);
        }

        // Hitung dot indikator kalender per hari di bulan aktif.
        final dotHari = <int, (bool info, bool warn)>{};
        for (final (t, s) in semua) {
          if (!s.aktif) continue;
          final d = DateTime.tryParse(normalTanggal(t.deadlineTanggal));
          if (d != null && d.year == _bulan.year && d.month == _bulan.month) {
            final prev = dotHari[d.day] ?? (false, false);
            final isWarn = s == TahapTugas.stokKurang || s == TahapTugas.terkendala || (jadwal.untuk(t.id)?.rencana.telat ?? false);
            dotHari[d.day] = (prev.$1 || !isWarn, prev.$2 || isWarn);
          }
        }

        final aktifList = semua.where((x) => x.$2.aktif).toList();
        final selesaiList = semua.where((x) => !x.$2.aktif).toList();
        final q = _q.trim().toLowerCase();

        final isi = (_tabAktif ? aktifList : selesaiList).where((x) {
          final t = x.$1;
          if (_mesin != 'Semua' && (t.mesin ?? '').trim().toLowerCase() != _mesin.toLowerCase()) return false;
          if (_tglPilih != null) {
            final d = DateTime.tryParse(normalTanggal(t.deadlineTanggal));
            if (d == null || d.year != _bulan.year || d.month != _bulan.month || d.day != _tglPilih) return false;
          }
          if (q.isEmpty) return true;
          final inv = _invoice(t);
          return '${t.nomorTask} ${t.namaBarang} ${inv == null ? '' : '${inv.nomorInvoice} ${namaCustomer(inv.customerId)}'}'
              .toLowerCase()
              .contains(q);
        }).toList()
          ..sort((a, b) => a.$2.aktif
              ? (urutan[a.$1.id] ?? 9999).compareTo(urutan[b.$1.id] ?? 9999)
              : (b.$1.selesaiTimestamp ?? 0).compareTo(a.$1.selesaiTimestamp ?? 0));

        return Scaffold(
          backgroundColor: StitchTokens.canvas,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                // 1. Sticky Top App Bar (64px, #FFFFFF, border 1px #D5DCE4)
                Container(
                  constraints: const BoxConstraints(minHeight: 64),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: const BoxDecoration(
                    color: StitchTokens.surface,
                    border: Border(bottom: BorderSide(color: StitchTokens.border, width: 1)),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.maybePop(context),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: StitchTokens.surfaceSubtle,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: StitchTokens.border),
                          ),
                          child: const Icon(Icons.arrow_back_rounded, size: 20, color: StitchTokens.obsidian),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Produksi Sablon',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                            ),
                            Text(
                              'Jadwal & Kendali Mesin Rotary',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => bukaRute(context, 'gantt_produksi'),
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: StitchTokens.surfaceSubtle,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: StitchTokens.border),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.layers_outlined, size: 16, color: StitchTokens.obsidian),
                              SizedBox(width: 4),
                              Text('Gantt', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => aksiRute['tugas_manual']?.call(context),
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: StitchTokens.primary,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            '+ Jadwal',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Scrollable Body
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
                        children: [
                          // 2. Aktif vs Selesai Pill Switcher
                          Container(
                            height: 44,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE2E8F0),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => setState(() => _tabAktif = true),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: _tabAktif ? StitchTokens.primary : Colors.transparent,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        'Aktif (${aktifList.length} WO)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: kIndoPackTabular,
                                          color: _tabAktif ? Colors.white : StitchTokens.muted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => setState(() => _tabAktif = false),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: !_tabAktif ? StitchTokens.primary : Colors.transparent,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        'Selesai (${selesaiList.length} WO)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: kIndoPackTabular,
                                          color: !_tabAktif ? Colors.white : StitchTokens.muted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // 3. Monthly Interactive Calendar Card
                          _MonthlyCalendarCard(
                            bulan: _bulan,
                            selectedDay: _tglPilih,
                            dots: dotHari,
                            mesinLabel: _mesin == 'Semua' ? 'Mesin: Semua' : _mesin,
                            onPrevMonth: () => _geserBulan(-1),
                            onNextMonth: () => _geserBulan(1),
                            onPickMesin: () => _pilihMesin(mesinSet.toList()),
                            onSelectDay: (d) => setState(() => _tglPilih = _tglPilih == d ? null : d),
                          ),
                          const SizedBox(height: 12),

                          GkField(
                            label: 'Cari customer, barang, no. tugas/invoice',
                            onChanged: (v) => setState(() => _q = v),
                            white: true,
                            icon: Icons.search_rounded,
                          ),
                          const SizedBox(height: 12),

                          if (isi.isEmpty)
                            const EmptyState(
                              icon: Icons.precision_manufacturing_outlined,
                              title: 'Tidak ada Work Order',
                              message: 'Ubah filter mesin, tanggal kalender, atau kata kunci pencarian.',
                            )
                          else
                            for (final (t, s) in isi.take(100)) ...[
                              _TicketWorkOrderCard(
                                task: t,
                                tahap: s,
                                invoice: _invoice(t),
                                kurangStok: kurang[t.id],
                                onTap: () => bukaRute(context, 'tugas:${t.id}'),
                                onStart: s == TahapTugas.antre
                                    ? () => gk.act(
                                          context,
                                          (r) => r.startProductionTask(t.id, gk.namaPanggil, mesin: t.mesin),
                                          done: 'Produksi ${t.nomorTask} dimulai',
                                        )
                                    : null,
                              ),
                              const SizedBox(height: 12),
                            ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      });
}

// ───────────────────────── Monthly Calendar Card ─────────────────────────

class _MonthlyCalendarCard extends StatelessWidget {
  const _MonthlyCalendarCard({
    required this.bulan,
    required this.selectedDay,
    required this.dots,
    required this.mesinLabel,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onPickMesin,
    required this.onSelectDay,
  });

  final DateTime bulan;
  final int? selectedDay;
  final Map<int, (bool info, bool warn)> dots;
  final String mesinLabel;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onPickMesin;
  final ValueChanged<int> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateUtils.getDaysInMonth(bulan.year, bulan.month);
    final firstWeekday = DateTime(bulan.year, bulan.month, 1).weekday; // 1=Mon..7=Sun
    final leadingBlanks = firstWeekday - 1;
    final totalCells = leadingBlanks + daysInMonth;
    final rows = (totalCells / 7).ceil();
    final today = DateTime.now();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: StitchTokens.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: StitchTokens.border),
        boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  _NavSqBtn(icon: Icons.chevron_left_rounded, onTap: onPrevMonth),
                  const SizedBox(width: 8),
                  Text(
                    '${bulanPanjang[bulan.month - 1]} ${bulan.year}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                  ),
                  const SizedBox(width: 8),
                  _NavSqBtn(icon: Icons.chevron_right_rounded, onTap: onNextMonth),
                ],
              ),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onPickMesin,
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: StitchTokens.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: StitchTokens.border),
                  ),
                  child: Row(
                    children: [
                      Text(mesinLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.obsidian)),
                      const SizedBox(width: 2),
                      const Icon(Icons.expand_more_rounded, size: 16, color: StitchTokens.muted),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final h in const ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'])
                Expanded(
                  child: Center(
                    child: Text(h, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var r = 0; r < rows; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  for (var c = 0; c < 7; c++)
                    Expanded(
                      child: () {
                        final idx = r * 7 + c;
                        final day = idx - leadingBlanks + 1;
                        if (day < 1 || day > daysInMonth) return const SizedBox(height: 34);
                        final isSelected = selectedDay == day;
                        final isToday = selectedDay == null && today.year == bulan.year && today.month == bulan.month && today.day == day;
                        final active = isSelected || isToday;
                        final d = dots[day];
                        return GestureDetector(
                          onTap: () => onSelectDay(day),
                          behavior: HitTestBehavior.opaque,
                          child: SizedBox(
                            height: 34,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: active ? StitchTokens.primary : Colors.transparent,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    day.toString().padLeft(2, '0'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                                      fontFeatures: kIndoPackTabular,
                                      color: active
                                          ? Colors.white
                                          : (c == 6 ? StitchTokens.muted : StitchTokens.obsidian),
                                    ),
                                  ),
                                ),
                                if (d != null && (d.$1 || d.$2))
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (d.$1) Container(width: 4, height: 4, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: const BoxDecoration(color: StitchTokens.info, shape: BoxShape.circle)),
                                      if (d.$2) Container(width: 4, height: 4, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: const BoxDecoration(color: StitchTokens.warning, shape: BoxShape.circle)),
                                    ],
                                  )
                                else
                                  const SizedBox(height: 4),
                              ],
                            ),
                          ),
                        );
                      }(),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _NavSqBtn extends StatelessWidget {
  const _NavSqBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(color: StitchTokens.surfaceSubtle, borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, size: 16, color: StitchTokens.obsidian),
      ),
    );
  }
}

// ───────────────────────── Two-Tone Split Ticket Card ─────────────────────────

class _TicketWorkOrderCard extends StatelessWidget {
  const _TicketWorkOrderCard({
    required this.task,
    required this.tahap,
    required this.invoice,
    required this.kurangStok,
    required this.onTap,
    this.onStart,
  });

  final ProductionTaskEntity task;
  final TahapTugas tahap;
  final InvoiceEntity? invoice;
  final int? kurangStok;
  final VoidCallback onTap;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final isRunning = tahap == TahapTugas.dikerjakan;
    final isDone = !tahap.aktif;
    final topGrad = isDone
        ? const [Color(0xFFECFDF3), Color(0xFFD1FAE5)]
        : (isRunning
            ? const [Color(0xFFEFF6FF), Color(0xFFDBEAFE)]
            : const [Color(0xFFFFFBEB), Color(0xFFFEF3C7)]);
    final accentColor = isDone
        ? StitchTokens.success
        : (isRunning ? StitchTokens.info : StitchTokens.warning);
    final pct = task.qtyTarget > 0
        ? (task.qtyJadi / task.qtyTarget).clamp(0.0, 1.0)
        : (isDone ? 1.0 : 0.0);
    final pctInt = (pct * 100).round();
    final customerName = invoice != null ? namaCustomer(invoice!.customerId) : task.namaBarang;
    final mesinRaw = (task.mesin ?? '').trim();
    final mesinText = mesinRaw.isNotEmpty ? mesinRaw : 'Mesin Rotary';

    return Container(
      decoration: BoxDecoration(
        color: StitchTokens.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: StitchTokens.border),
        boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Gradient Zone + Halftone Circle Motif
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: topGrad),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -12,
                      top: -12,
                      child: Opacity(
                        opacity: 0.14,
                        child: Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(color: accentColor, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isRunning ? StitchTokens.info : (isDone ? StitchTokens.successDeep : StitchTokens.warningInk),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        mesinText,
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isRunning ? StitchTokens.successContainer : StitchTokens.surface,
                                        borderRadius: BorderRadius.circular(999),
                                        border: isRunning ? null : Border.all(color: accentColor.withValues(alpha: 0.3)),
                                      ),
                                      child: Text(
                                        isRunning ? '● Sedang Cetak' : tahap.label,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: isRunning ? StitchTokens.successDeep : (isDone ? StitchTokens.successDeep : StitchTokens.warningInk),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 46,
                                height: 46,
                                child: CustomPaint(
                                  painter: _TicketRingPainter(pct: pct, color: isRunning || isDone ? StitchTokens.success : accentColor, track: topGrad[1]),
                                  child: Center(
                                    child: Text(
                                      '$pctInt%',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: kIndoPackTabular,
                                        color: pctInt > 0 ? StitchTokens.obsidian : StitchTokens.muted,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            customerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${task.nomorTask} · ${task.namaBarang}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontFeatures: kIndoPackTabular, color: StitchTokens.muted),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(color: StitchTokens.primary, shape: BoxShape.circle, border: Border.all(color: Colors.white)),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  kurangStok != null
                                      ? 'Stok cup kurang ${angka(kurangStok!)} pcs · Target ${angka(task.qtyTarget)} pcs'
                                      : 'Lolos ${angka(task.qtyJadi)} / ${angka(task.qtyTarget)} pcs',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFeatures: kIndoPackTabular, color: StitchTokens.obsidian),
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

              // Perforated Divider with Side Cutout Notches
              SizedBox(
                height: 16,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Column(
                      children: [
                        Expanded(child: Container(color: topGrad[1])),
                        Expanded(child: Container(color: StitchTokens.surfaceSubtle)),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: CustomPaint(
                        size: const Size(double.infinity, 1),
                        painter: _DashedLinePainter(),
                      ),
                    ),
                    Positioned(
                      left: -8,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: StitchTokens.canvas,
                          shape: BoxShape.circle,
                          border: Border.all(color: StitchTokens.border),
                        ),
                      ),
                    ),
                    Positioned(
                      right: -8,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: StitchTokens.canvas,
                          shape: BoxShape.circle,
                          border: Border.all(color: StitchTokens.border),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Bottom Stub (#F3F5F8)
              Container(
                color: StitchTokens.surfaceSubtle,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: isRunning
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Operator: ${(task.operator ?? '').isNotEmpty ? task.operator! : 'Tim Sablon'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: onTap,
                            style: FilledButton.styleFrom(
                              backgroundColor: StitchTokens.successDeep,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 52),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: const Text('Input QC & Hasil ✓', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      )
                    : (onStart != null
                        ? Column(
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: onStart,
                                child: Container(
                                  height: 52,
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: StitchTokens.primaryContainer,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: StitchTokens.primary.withValues(alpha: 0.25)),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: const BoxDecoration(color: StitchTokens.primary, shape: BoxShape.circle),
                                        child: const Icon(Icons.double_arrow_rounded, size: 20, color: Colors.white),
                                      ),
                                      const Expanded(
                                        child: Text(
                                          'Geser untuk Mulai Cetak →',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.primary),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                height: 34,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.lock_outline_rounded, size: 15, color: StitchTokens.muted),
                                    SizedBox(width: 6),
                                    Text(
                                      'Input QC Terkunci (Mulai Cetak Dulu)',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Deadline ${task.deadlineTanggal}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFeatures: kIndoPackTabular, color: StitchTokens.muted),
                              ),
                              const Text(
                                'Lihat Detail →',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.primary),
                              ),
                            ],
                          )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TicketRingPainter extends CustomPainter {
  const _TicketRingPainter({required this.pct, required this.color, required this.track});
  final double pct;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    canvas.drawCircle(center, radius, Paint()..color = Colors.white);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5,
    );
    if (pct > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -1.5707963,
        6.2831853 * pct,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TicketRingPainter old) => old.pct != pct || old.color != color;
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = StitchTokens.borderDashed
      ..strokeWidth = 1;
    const dash = 5.0;
    const gap = 4.0;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset((x + dash).clamp(0, size.width), 0), p);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
