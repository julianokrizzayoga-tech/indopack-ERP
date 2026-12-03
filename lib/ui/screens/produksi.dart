// Produksi (artboard D-*): jadwal jam, tugas saya (operator), detail tugas + QC, sheet selesai/telat/urgent/atur jam/tugas manual, sisa sablon.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/helpers.dart' show ALASAN_REJECT_BAWAAN, ALASAN_TELAT_BAWAAN, daftarAlasan;
import '../../core/indopack_repository.dart';
import '../../core/jadwal_produksi.dart';
import '../app.dart';
import 'order_sheets.dart' show suratJalanSheet;
import '../bukti.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/stitch_exact_components.dart';
import 'galat_sinkron.dart';

const _poinQc = ['Warna sesuai pesanan', 'Posisi & ukuran logo sesuai desain', 'Cetakan tidak luntur / belang', 'Jumlah sesuai target'];

String _jam(double j) {
  final h = j.floor(), m = ((j - h) * 60).round();
  if (h == 0) return '$m m';
  return m == 0 ? '$h j' : '$h j $m m';
}

String? _customerTask(ProductionTaskEntity t) {
  final ref = gk.db.taskInvoiceRefs.where((r) => r.taskId == t.id).firstOrNull;
  final inv = ref == null ? null : gk.db.store.invoices[ref.invoiceId];
  return inv == null ? null : namaCustomer(inv.customerId);
}

InvoiceEntity? _invoiceTask(ProductionTaskEntity t) {
  final ref = gk.db.taskInvoiceRefs.where((r) => r.taskId == t.id).firstOrNull;
  return ref == null ? null : gk.db.store.invoices[ref.invoiceId];
}

(double, double) _rincianJam(ProductionTaskEntity t, JadwalAturan a, double total) {
  final screen = t.qtyJadi > 0 ? 0.0 : (t.logoBaru ? a.jamScreenBaru : a.jamScreenAda);
  return (screen, math.max(0, total - screen).toDouble());
}

bool _hariIni(int? ms) {
  if (ms == null) return false;
  final d = DateTime.fromMillisecondsSinceEpoch(ms), n = DateTime.now();
  return d.year == n.year && d.month == n.month && d.day == n.day;
}

// ───────────────────────── Jadwal (Admin & Owner) ─────────────────────────

class ProduksiScreen extends StatefulWidget {
  const ProduksiScreen({super.key});

  @override
  State<ProduksiScreen> createState() => _ProduksiScreenState();
}

class _ProduksiScreenState extends State<ProduksiScreen> {
  LocalDate _hari = LocalDate.now();

  void _menuProduksi(BuildContext context, HasilJadwal h) {
    showGkSheet<void>(
      context,
      title: 'Alat & Jadwal Produksi',
      builder: (ctx) => Column(
        children: [
          GkTile(
            leading: const IconBox(Icons.view_list_rounded, soft: Soft.sky),
            title: 'Papan status semua tugas',
            onTap: () {
              Navigator.pop(ctx);
              bukaRute(context, 'papan_produksi');
            },
          ),
          GkTile(
            leading: const IconBox(Icons.view_timeline_rounded, soft: Soft.amber),
            title: 'Jadwal per mesin (Gantt)',
            onTap: () {
              Navigator.pop(ctx);
              bukaRute(context, 'gantt_produksi');
            },
          ),
          GkTile(
            leading: const IconBox(Icons.content_copy_rounded, soft: Soft.ok),
            title: 'Salin jadwal untuk WhatsApp',
            onTap: () {
              Navigator.pop(ctx);
              _salin(context, h);
            },
          ),
          GkTile(
            leading: const IconBox(Icons.insights_rounded, soft: Soft.red),
            title: 'Laporan produksi',
            onTap: () {
              Navigator.pop(ctx);
              bukaRute(context, 'laporan_produksi');
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final repo = gk.repo;
        final a = repo.aturanJadwal(gk.db.store.companyProfile);
        final h = repo.susunJadwal(repo.getActiveProductionTasks(), gk.db.store.companyProfile);
        final hari = [for (var i = 0; i < 7; i++) LocalDate.now().plusDays(i)];
        final kap = h.kapasitas(_hari), beban = h.beban[_hari] ?? 0;
        final antri = h.tugas.where((t) => t.rencana.perHari.containsKey(_hari)).toList()
          ..sort((x, y) {
            DateTime m(JadwalTask t) => t.rencana.segmen.firstWhere((s) => s.tanggal == _hari).mulai;
            return m(x).compareTo(m(y));
          });
        final terancam = h.tugas.where((t) => t.rencana.telat).toList();
        final kendala = gk.db.store.productionTasks.values.where((t) => t.status == 'Terkendala').toList();
        final jamKerja = (gk.db.store.companyProfile?.jamKerjaHarian ?? '09:00-17:00').split(';').first.replaceAll('-', '–');
        final selesai = gk.db.store.productionTasks.values.where((t) => t.status == 'Selesai' && _hariIni(t.selesaiTimestamp)).toList();
        double lewat(LocalDate d) => d == LocalDate.now() ? JadwalProduksi.offsetDari(DateTime.now(), a) : 0.0;
        final sisa = math.max(0, kap - beban - lewat(_hari)).toDouble();
        final tglPilih = _hari.toDateTime();
        final mesinCount = gk.repo.mesinAktif().length;
        final pctBeban = kap <= 0 ? 0.0 : (beban / kap).clamp(0.0, 1.0);
        final berjalan = h.tugas.where((t) => t.task.status == 'Proses').firstOrNull;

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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Produksi Sablon',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.ink),
                            ),
                            Text(
                              '$mesinCount Mesin · $jamKerja · ${desimal(a.jamKerjaPerHari)} jam/hari',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: GK.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => mesinBerhentiSheet(context),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: GK.segBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: GK.line),
                          ),
                          child: Icon(Icons.build_outlined, size: 18, color: GK.ink),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => _menuProduksi(context, h),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: GK.segBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: GK.line),
                          ),
                          child: Icon(Icons.more_horiz_rounded, size: 18, color: GK.ink),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: GK.red,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: const StadiumBorder(),
                          textStyle: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () => tugasManualSheet(context),
                        child: const Text('+ Antrean WO'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                    children: [
                      SizedBox(
                        height: 78,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          itemCount: hari.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, i) {
                            final d = hari[i];
                            final k = h.kapasitas(d), b = h.beban[d] ?? 0;
                            final khusus = a.jamKhusus.containsKey(d);
                            final label = k <= 0 ? 'libur' : (khusus ? 'khusus ${desimal(k)} j' : 'sisa ${desimal(math.max(0, k - b - lewat(d)).toDouble())} j');
                            return _DayChip(
                              hari: hariPendek[d.weekday - 1],
                              label: label,
                              isi: k <= 0 ? 0 : b / k,
                              on: d == _hari,
                              off: k <= 0,
                              onTap: () => setState(() => _hari = d),
                            );
                          },
                        ),
                      ),
                      if (gk.local.box.get('mesin_berhenti') case final Map b) ...[
                        gap10,
                        GkCard(
                          child: Row(children: [
                            const IconBox(Icons.power_off_rounded, soft: Soft.red),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '${gk.repo.mesinAktif().where((m) => m.id == b['mesin']).firstOrNull?.nama ?? 'Mesin'} berhenti sejak ${_jamMenit(DateTime.fromMillisecondsSinceEpoch(b['mulai'] as int))} · ${b['alasan']}',
                                style: tB,
                              ),
                            ),
                            GkButton('Jalan lagi', kind: BtnKind.tonal, small: true, onTap: () async {
                              await gk.act(context, (r) => r.catatBerhenti(b['mesin'] as String, DateTime.fromMillisecondsSinceEpoch(b['mulai'] as int), DateTime.now(), b['alasan'] as String),
                                  done: 'Mesin jalan lagi · waktu berhenti tercatat');
                              await gk.local.box.delete('mesin_berhenti');
                              gk.ubahTampilan();
                            }),
                          ]),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                          ),
                          boxShadow: const [BoxShadow(color: Color(0x470F172A), blurRadius: 20, offset: Offset(0, 8))],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 9,
                                      height: 9,
                                      decoration: BoxDecoration(
                                        color: berjalan != null ? const Color(0xFF10B981) : (kap <= 0 ? GK.muted : const Color(0xFF60A5FA)),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      berjalan != null ? '${berjalan.mesin ?? 'Rotary'} · RUNNING' : '${hariPanjang[_hari.weekday - 1]}, ${tglPendek(tglPilih)}',
                                      style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(99)),
                                  child: Text(
                                    kap <= 0 ? 'Libur' : '${(pctBeban * 100).round()}% Beban',
                                    style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: const Color(0xFF34D399)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (berjalan != null) ...[
                                        Text(berjalan.task.nomorTask, style: const TextStyle(fontSize: 11, color: Color(0xBFFFFFFF))),
                                        const SizedBox(height: 2),
                                        Text(
                                          _customerTask(berjalan.task) ?? berjalan.task.namaBarang,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${angka(berjalan.task.qtyJadi)} / ${angka(berjalan.task.qtyTarget)} pcs · ${desimal(beban)} / ${desimal(kap)} jam',
                                          style: const TextStyle(fontSize: 11, color: Color(0xCCFFFFFF)),
                                        ),
                                      ] else ...[
                                        Text(
                                          kap <= 0 ? 'Hari Libur' : '${desimal(beban)} / ${desimal(kap)} jam',
                                          style: TextStyle(fontFamily: GK.font, fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          kap <= 0 ? 'Tidak ada jam kerja' : 'Sisa ${desimal(sisa)} jam · muat ±${angka(sisa * a.pcsPerJamCup)} cup',
                                          style: const TextStyle(fontSize: 11.5, color: Color(0xCCFFFFFF)),
                                        ),
                                      ],
                                      if (gk.lihatSemua) ...[
                                        const SizedBox(height: 10),
                                        InkWell(
                                          onTap: () => aturJamSheet(context, _hari),
                                          borderRadius: BorderRadius.circular(99),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                            decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(99)),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.more_time_rounded, color: GK.red, size: 16),
                                                const SizedBox(width: 5),
                                                Text('Atur jam', style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.red)),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                GkRing(
                                  value: pctBeban,
                                  size: 64,
                                  color: const Color(0xFF10B981),
                                  track: const Color(0x29FFFFFF),
                                  fill: const Color(0xFF0F172A),
                                  center: Text(
                                    kap <= 0 ? '—' : '${(pctBeban * 100).round()}%',
                                    style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (terancam.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: StitchTokens.stubRose,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: Icon(Icons.warning_amber_rounded, size: 19, color: StitchTokens.primary),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${terancam.length} tugas diperkirakan lewat deadline: ${terancam.map((t) => t.task.nomorTask).take(4).join(', ')}${terancam.length > 4 ? ', …' : ''}.',
                                      style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w800, color: StitchTokens.primaryDeep),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Pilihan: tambah lembur (Atur jam), geser tugas prioritas rendah, atau kabari customer perkiraan baru.',
                                      style: TextStyle(fontFamily: GK.font, fontSize: 11.5, color: GK.muted, height: 1.35),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (kendala.isNotEmpty) ...[
                        const SectionHeader('Terkendala (keluar dari jadwal)'),
                        GkList(children: [
                          for (final t in kendala)
                            GkTile(
                              leading: const IconBox(Icons.report_problem_outlined, soft: Soft.red),
                              title: '${t.namaBarang} · ${angka(t.qtyTarget)}',
                              sub: '${t.nomorTask} · ${t.alasanKendala ?? '-'}',
                              onTap: () => bukaRute(context, 'tugas:${t.id}'),
                              trailing: GkButton('Lanjutkan', kind: BtnKind.tonal, small: true, onTap: () => gk.act(context, (r) => r.lanjutkanTugas(t.id), done: '${t.nomorTask} kembali ke antrean')),
                            ),
                        ]),
                      ],
                      if (!gk.isOperator)
                        () {
                          final siap = gk.db.store.invoices.values.where(gk.repo.siapDikirim).toList()..sort((a, b) => a.tanggal.compareTo(b.tanggal));
                          if (siap.isEmpty) return const SizedBox.shrink();
                          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            SectionHeader('Selesai produksi · siap dikirim (${siap.length})', action: 'Surat jalan', onAction: () => bukaRute(context, 'surat_jalan')),
                            GkList(children: [
                              for (final inv in siap.take(5))
                                GkTile(
                                  leading: const IconBox(Icons.local_shipping_outlined, soft: Soft.ok),
                                  title: namaCustomer(inv.customerId),
                                  subWidget: DocNumber(inv.nomorInvoice),
                                  onTap: () => bukaRute(context, 'order:${inv.id}'),
                                  trailing: GkButton('Kirim', kind: BtnKind.tonal, small: true, onTap: () async {
                                    final d = await gk.repo.getInvoiceWithDetails(inv.id);
                                    if (d != null && context.mounted) await suratJalanSheet(context, d);
                                  }),
                                ),
                            ]),
                          ]);
                        }(),
                      ...() {
                        final saran = repo.saranGabung();
                        final gabung = gk.db.store.productionTasks.values.where((t) => t.ikutTugas != null && t.status.toLowerCase() != 'selesai').toList();
                        if (saran.isEmpty && gabung.isEmpty) return const <Widget>[];
                        return <Widget>[
                          const SectionHeader('Gabung screen (desain sama)'),
                          GkList(children: [
                            for (final s in saran)
                              GkTile(
                                leading: const IconBox(Icons.merge_rounded, soft: Soft.ok),
                                title: '${s.ikut.namaBarang} · ${_customerTask(s.ikut) ?? s.ikut.nomorTask}',
                                sub: 'Kerjakan setelah ${s.pemimpin.nomorTask} · hemat ${_jam(s.hematJam)} screen · tidak ada yang jadi telat${s.pasti ? '' : ' · cek desain dulu'}',
                                trailing: GkButton('Gabung', kind: BtnKind.tonal, small: true, onTap: () async {
                                  if (!s.pasti) {
                                    final ya = await confirmDialog(
                                      context,
                                      title: 'Apakah desain sama?',
                                      message: 'Desain ${s.ikut.nomorTask} belum tercatat. Gabung hanya bila logo & warnanya sama dengan ${s.pemimpin.nomorTask} (customer sama), supaya screen tidak dipasang ulang.',
                                      yes: 'Ya, sama',
                                      icon: Icons.merge_rounded,
                                    );
                                    if (!ya || !context.mounted) return;
                                  }
                                  await gk.act(context, (r) => r.gabungTugas(s.ikut.id, s.pemimpin.id), done: '${s.ikut.nomorTask} digabung setelah ${s.pemimpin.nomorTask}');
                                }),
                              ),
                            for (final t in gabung)
                              GkTile(
                                leading: const IconBox(Icons.link_rounded, soft: Soft.sky),
                                title: '${t.namaBarang} · ${_customerTask(t) ?? t.nomorTask}',
                                sub: 'Digabung setelah ${gk.db.store.productionTasks[t.ikutTugas]?.nomorTask ?? t.ikutTugas}',
                                trailing: GkButton('Pisahkan', kind: BtnKind.text, small: true, onTap: () => gk.act(context, (r) => r.gabungTugas(t.id, null), done: '${t.nomorTask} dipisahkan')),
                              ),
                          ]),
                        ];
                      }(),
                      SectionHeader(_hari == LocalDate.now() ? 'Antrian hari ini' : 'Antrian ${tglPendek(tglPilih)}', action: 'Tugas', onAction: () => tugasManualSheet(context)),
                      if (antri.isEmpty && (_hari != LocalDate.now() || selesai.isEmpty))
                        GkCard(child: Text('Tidak ada tugas di hari ini.', style: tMuted))
                      else
                        _Antrian(
                          selesai: _hari == LocalDate.now() ? selesai : const [],
                          tugas: antri,
                          aturan: a,
                          hari: _hari,
                          jadwal: h,
                        ),
                      LiveFuture<(int, String)>(
                        load: _ringkasSisa,
                        loading: const SizedBox.shrink(),
                        builder: (context, s) => s.$1 == 0
                            ? const SizedBox.shrink()
                            : Column(children: [
                                SectionHeader('Sisa sablon customer', action: 'Lihat', onAction: () => bukaRute(context, 'sisa_sablon')),
                                GkCard(
                                  onTap: () => bukaRute(context, 'sisa_sablon'),
                                  child: Row(children: [
                                    const IconBox(Icons.layers_rounded, soft: Soft.amber, size: 36, tint: true),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text('${angka(s.$1)} cup lebih siap dipakai', style: tB),
                                        Text(s.$2, style: tSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                                      ]),
                                    ),
                                    Icon(Icons.chevron_right_rounded, color: GK.hint),
                                  ]),
                                ),
                              ]),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      });

  static Future<(int, String)> _ringkasSisa() async {
    var total = 0;
    final per = <String>[];
    for (final c in gk.repo.getAllCustomers()) {
      final s = await gk.repo.sisaSablonCustomer(c.id);
      final n = s.fold(0, (a, x) => a + x.qty);
      if (n > 0) {
        total += n;
        per.add('${namaCustomer(c.id)} $n');
      }
    }
    return (total, per.join(' · '));
  }

  void _salin(BuildContext context, HasilJadwal h) {
    final b = StringBuffer('Jadwal produksi ${tglHari(DateTime.now())}\n');
    for (var i = 0; i < 7; i++) {
      final d = LocalDate.now().plusDays(i);
      final t = h.tugas.where((x) => x.rencana.perHari.containsKey(d)).toList();
      if (t.isEmpty) continue;
      b.writeln('\n${hariPanjang[d.weekday - 1]} ${tglPendek(d.toDateTime())}');
      for (final x in t) {
        b.writeln('- ${x.task.namaBarang} ${angka(x.task.qtyTarget)} · ${_customerTask(x.task) ?? x.task.nomorTask} · ${_jam(x.rencana.perHari[d]!)}');
      }
    }
    Clipboard.setData(ClipboardData(text: b.toString()));
    toast(context, 'Jadwal disalin. Tempel di WhatsApp.');
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.hari, required this.label, required this.isi, required this.on, required this.off, required this.onTap});
  final String hari, label;
  final double isi;
  final bool on, off;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = on ? GK.red : (off ? GK.segBg : GK.surface);
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        elevation: 0,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: 70,
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: on ? Tone.red.shadows : (off ? null : GK.soft)),
            child: Column(children: [
              Text(hari, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: on ? Colors.white : (off ? GK.muted : GK.ink))),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: on ? GK.onRed : GK.muted)),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: ProgressBar(isi, height: 4, color: on ? Colors.white : GK.red, track: on ? const Color(0x4DFFFFFF) : const Color(0x2EB61722)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Antrian extends StatelessWidget {
  const _Antrian({required this.selesai, required this.tugas, required this.aturan, required this.hari, required this.jadwal});
  final List<ProductionTaskEntity> selesai;
  final List<JadwalTask> tugas;
  final JadwalAturan aturan;
  final LocalDate hari;
  final HasilJadwal jadwal;

  @override
  Widget build(BuildContext context) {
    final items = <(Widget, int)>[
      for (final t in selesai) (_KartuSelesai(t), 2),
      for (var i = 0; i < tugas.length; i++) (_KartuTugas(tugas[i], aturan, hari, jadwal), tugas[i].task.status == 'Proses' ? 1 : 0),
    ];
    return Column(children: [
      for (var i = 0; i < items.length; i++)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 28,
              child: Column(children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: items[i].$2 == 2 ? GK.ok : GK.surface,
                    shape: BoxShape.circle,
                    border: Border.all(width: 2, color: items[i].$2 == 2 ? GK.ok : (items[i].$2 == 1 ? GK.red : GK.line)),
                  ),
                  child: items[i].$2 == 2
                      ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                      : items[i].$2 == 1
                          ? Icon(Icons.play_arrow_rounded, size: 14, color: GK.red)
                          : Text('${i + 1}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: GK.muted)),
                ),
                if (i < items.length - 1) Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 3), color: GK.line)),
              ]),
            ),
            const SizedBox(width: 10),
            Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 12), child: items[i].$1)),
          ]),
        ),
    ]);
  }
}

class _KartuSelesai extends StatelessWidget {
  const _KartuSelesai(this.t);
  final ProductionTaskEntity t;

  @override
  Widget build(BuildContext context) => GkCard(
        leaf: true,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        onTap: () => bukaRute(context, 'tugas:${t.id}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('${t.namaBarang} · ${angka(t.qtyTarget)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
            const Pill('Selesai', icon: Icons.check_circle_rounded),
          ]),
          Row(children: [Flexible(child: Text('${_customerTask(t) ?? 'Tugas manual'} · ', style: tSmall)), DocNumber(t.nomorTask)]),
          Text(
            [if ((t.operator ?? '').isNotEmpty) t.operator!, if (t.qtyReject > 0) 'reject ${t.qtyReject}', if (t.qtyLebih > 0) 'lebih ${t.qtyLebih}'].join(' · '),
            style: tSmall,
          ),
        ]),
      );
}

class _KartuTugas extends StatelessWidget {
  const _KartuTugas(this.j, this.a, this.hari, this.jadwal);
  final JadwalTask j;
  final JadwalAturan a;
  final LocalDate hari;
  final HasilJadwal jadwal;

  @override
  Widget build(BuildContext context) {
    final t = j.task;
    final proses = t.status == 'Proses';
    final (screen, cetak) = _rincianJam(t, a, j.jam);
    final hariIni = j.rencana.perHari[hari] ?? 0;
    final lanjut = j.rencana.perHari.length > 1 && j.rencana.perHari.keys.last != hari;
    final kendala = t.status == 'Terkendala';
    final label = gk.repo.labelUrgensi(j, a);
    final pillUrgensi = _pillUrgensi(label);
    final progress = t.qtyTarget <= 0 ? 0.0 : (t.qtyJadi / t.qtyTarget).clamp(0.0, 1.0);
    final topFrom = proses ? const Color(0xFFDBEAFE) : (kendala ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7));
    final topTo = proses ? const Color(0xFFEFF6FF) : (kendala ? const Color(0xFFFEF2F2) : const Color(0xFFFFFBEB));
    final dotColor = proses ? GK.sky : (kendala ? GK.red : GK.amberMid);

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
              onTap: () => bukaRute(context, 'tugas:${t.id}'),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [topFrom, topTo]),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _HalftonePainter(dotColor.withValues(alpha: 0.10))),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        if (proses)
                                          const Pill('Dikerjakan', soft: Soft.sky)
                                        else if (kendala)
                                          const Pill('Terkendala', soft: Soft.red)
                                        else if (pillUrgensi != null)
                                          pillUrgensi
                                        else if (lanjut)
                                          const Pill('Lanjut besok', soft: Soft.amber)
                                        else
                                          const Pill('Antrean', soft: Soft.amber),
                                        DocNumber(t.nomorTask),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text('${t.namaBarang} · ${angka(t.qtyTarget)}', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink)),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${_customerTask(t) ?? 'Tugas manual'} · ${jamPadaHari(j.rencana, hari)}${j.mesin == null ? '' : ' · ${j.mesin}'}',
                                      style: TextStyle(fontSize: 11.5, color: GK.muted),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), shape: BoxShape.circle),
                                child: GkRing(
                                  value: progress,
                                  size: 46,
                                  color: dotColor,
                                  track: const Color(0xFFCBD5E1),
                                  center: Text('${(progress * 100).round()}%', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: dotColor)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          StackedBar([((screen * 10).round(), GK.amberMid), ((cetak * 10).round(), GK.red)]),
                          const SizedBox(height: 6),
                          Wrap(spacing: 14, runSpacing: 4, children: [
                            _Lg(GK.amberMid, 'Screen ${t.logoBaru ? 'logo baru' : 'ada'} ${_jam(screen)}'),
                            _Lg(GK.red, 'Cetak ${angka(t.qtyTarget)} · ${_jam(cetak)}'),
                          ]),
                          if (lanjut || j.rencana.perHari.length > 1)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text('${_jam(j.jam)} total · ${_jam(hariIni)} di hari ini${j.rencana.selesai != null ? ' · selesai ${tglPendek(j.rencana.selesai!.toDateTime())}' : ''}', style: tSmall),
                            ),
                          if ((t.alasanTelat ?? '').isNotEmpty)
                            Padding(padding: const EdgeInsets.only(top: 8), child: GkBanner(icon: Icons.schedule_rounded, text: 'Telat: ${t.alasanTelat}')),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 12,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Column(children: [
                    Expanded(child: Container(color: topTo)),
                    Expanded(child: Container(color: GK.segBg)),
                  ]),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: CustomPaint(painter: _ProduksiDashedPainter(GK.line)),
                    ),
                  ),
                  Positioned(
                    left: -6,
                    child: Container(width: 12, height: 12, decoration: BoxDecoration(color: GK.ground, shape: BoxShape.circle, border: Border.all(color: GK.line))),
                  ),
                  Positioned(
                    right: -6,
                    child: Container(width: 12, height: 12, decoration: BoxDecoration(color: GK.ground, shape: BoxShape.circle, border: Border.all(color: GK.line))),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              color: GK.segBg,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Row(
                children: [
                  if (!proses && t.urgency != 'Urgent' && !gk.isOperator) ...[
                    InkWell(
                      onTap: () => urgentDialog(context, t),
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bolt_rounded, size: 15, color: GK.red),
                            const SizedBox(width: 3),
                            Text('Urgent', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.red)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (!proses && !gk.isOperator) ...[
                    InkWell(
                      onTap: () => pindahSlotSheet(context, j, jadwal),
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.view_timeline_outlined, size: 15, color: GK.red),
                            const SizedBox(width: 4),
                            Text('Slot', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.red)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  InkWell(
                    onTap: () => kendalaSheet(context, t),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: GK.surface, shape: BoxShape.circle, border: Border.all(color: GK.line)),
                      child: Icon(Icons.report_problem_outlined, size: 16, color: GK.ink),
                    ),
                  ),
                  const Spacer(),
                  if (proses) ...[
                    GkButton('Belum selesai', kind: BtnKind.outline, small: true, onTap: () => progresSheet(context, t)),
                    const SizedBox(width: 6),
                    GkButton('Telat?', kind: BtnKind.outline, small: true, onTap: () => alasanTelatSheet(context, t)),
                    const SizedBox(width: 6),
                    GkButton('Selesai', small: true, icon: Icons.done_all_rounded, onTap: () => selesaiSheet(context, t)),
                  ] else
                    FilledButton.icon(
                      onPressed: () => mulaiTugas(context, t),
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      label: const Text('Mulai'),
                      style: FilledButton.styleFrom(
                        backgroundColor: GK.red,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: const StadiumBorder(),
                        textStyle: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w800),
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

class _HalftonePainter extends CustomPainter {
  _HalftonePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (double y = 6; y < size.height; y += 14) {
      for (double x = 6; x < size.width; x += 14) {
        canvas.drawCircle(Offset(x, y), 1.5, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HalftonePainter oldDelegate) => oldDelegate.color != color;
}

class _ProduksiDashedPainter extends CustomPainter {
  _ProduksiDashedPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color..strokeWidth = 1;
    final y = size.height / 2;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, y), Offset((x + 4).clamp(0, size.width), y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _ProduksiDashedPainter oldDelegate) => oldDelegate.color != color;
}

class _Lg extends StatelessWidget {
  const _Lg(this.c, this.t);
  final Color c;
  final String t;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]);
}

// ───────────────────────── Tugas saya (Operator) ─────────────────────────

class TugasSayaScreen extends StatelessWidget {
  const TugasSayaScreen({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final repo = gk.repo;
        final a = repo.aturanJadwal(gk.db.store.companyProfile);
        final h = repo.susunJadwal(repo.getActiveProductionTasks(), gk.db.store.companyProfile);
        final jalan = h.tugas.where((t) => t.task.status == 'Proses').firstOrNull;
        final berikut = h.tugas.where((t) => t.task.status != 'Proses').take(6).toList();
        final selesai = gk.db.store.productionTasks.values.where((t) => t.status == 'Selesai' && _hariIni(t.selesaiTimestamp)).toList();
        final nama = gk.namaPanggil;
        final inisial = nama.trim().isEmpty ? 'OP' : nama.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();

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
                      const StitchLogoAvatar(size: 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Halo, $nama',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w700, color: GK.ink),
                            ),
                            Text(
                              '${gk.peranLabel} · ${tglPendek(DateTime.now())}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: GK.muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: GK.skySoft, borderRadius: BorderRadius.circular(99)),
                        child: Text(
                          jalan != null ? 'WO Aktif' : 'Siap Kerja',
                          style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.sky),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: GK.redSoft,
                          shape: BoxShape.circle,
                          border: Border.all(color: GK.red.withValues(alpha: 0.25)),
                        ),
                        child: Text(inisial, style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w800, color: GK.red)),
                      ),
                    ],
                  ),
                ),
                if (gk.syncState == SyncState.gagal) const StatusSinkron(),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
                    children: [
                      if (jalan == null)
                        GkCard(
                          leafL: true,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Belum ada tugas berjalan', style: tTitle),
                            const SizedBox(height: 4),
                            Text(berikut.isEmpty ? 'Antrian kosong.' : 'Mulai tugas berikutnya dari daftar di bawah.', style: tMuted),
                          ]),
                        )
                      else
                        _KartuJalan(jalan, a),
                      if (jalan != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: GK.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: GK.line),
                            boxShadow: const [BoxShadow(color: Color(0x0A18181B), blurRadius: 12, offset: Offset(0, 4))],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('Input Hasil Sablon & QC', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink)),
                                  const Pill('Shift Aktif', soft: Soft.ok),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: GK.line)),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Jam Mulai', style: TextStyle(fontSize: 10.5, color: GK.muted)),
                                          const SizedBox(height: 2),
                                          Text(
                                            jalan.task.mulaiTimestamp != null
                                                ? _hhmm(DateTime.fromMillisecondsSinceEpoch(jalan.task.mulaiTimestamp!))
                                                : '08:00',
                                            style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: GK.line)),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Estimasi Target', style: TextStyle(fontSize: 10.5, color: GK.muted)),
                                          const SizedBox(height: 2),
                                          Text(
                                            _jam(jalan.jam),
                                            style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              _StitchQcCounterRow(
                                title: 'Cup Lolos QC',
                                subtitle: 'Hasil cetak bersih siap kemas',
                                valueText: '${angka(jalan.task.qtyJadi)} pcs',
                                bg: StitchTokens.successContainer,
                                border: const Color(0xFFBBF7D0),
                                accent: StitchTokens.successDeep,
                                onTap: () => bukaRute(context, 'tugas:${jalan.task.id}'),
                              ),
                              const SizedBox(height: 8),
                              _StitchQcCounterRow(
                                title: 'Cup Afkir / Reject',
                                subtitle: 'Tinta bleber, miring, atau penyok',
                                valueText: '${angka(jalan.task.qtyReject)} pcs',
                                bg: StitchTokens.primaryContainer,
                                border: const Color(0xFFFECACA),
                                accent: StitchTokens.primary,
                                onTap: () => bukaRute(context, 'tugas:${jalan.task.id}'),
                              ),
                              const SizedBox(height: 8),
                              _StitchQcCounterRow(
                                title: 'Sisa Target Sablon',
                                subtitle: 'Belum disablon di meja mesin',
                                valueText: '${angka(math.max(0, jalan.task.qtyTarget - jalan.task.qtyJadi))} pcs',
                                bg: StitchTokens.infoContainer,
                                border: const Color(0xFFBFDBFE),
                                accent: StitchTokens.info,
                                onTap: () => bukaRute(context, 'tugas:${jalan.task.id}'),
                              ),
                              const SizedBox(height: 10),
                              GkCard(
                                onTap: () => bukaRute(context, 'tugas:${jalan.task.id}'),
                                child: Row(children: [
                                  IconBox(Icons.checklist_rounded, soft: Soft.sky, size: 34, tint: true),
                                  const SizedBox(width: 10),
                                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Checklist Pemeriksaan QC', style: tB), Text('Warna, posisi, cetakan, jumlah', style: tSmall)])),
                                  Icon(Icons.chevron_right_rounded, color: GK.hint),
                                ]),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: GK.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: GK.line),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('Downtime Mesin & Kendala', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink)),
                                  const Pill('Catat Kendala', soft: Soft.amber),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: GkButton('Isi alasan telat', kind: BtnKind.outline, icon: Icons.schedule_rounded, onTap: () => alasanTelatSheet(context, jalan.task)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: StitchTokens.successDeep,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 48),
                            shape: const StadiumBorder(),
                            textStyle: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                          onPressed: () => selesaiSheet(context, jalan.task),
                          child: const Text('Simpan Laporan QC & Shift'),
                        ),
                      ],
                      SectionHeader('Berikutnya', trailing: Text('urut dari admin', style: tSmall)),
                      if (berikut.isEmpty)
                        GkCard(child: Text('Tidak ada antrian.', style: tMuted))
                      else
                        GkList(children: [
                          for (var i = 0; i < berikut.length; i++)
                            GkTile(
                              leading: CircleAvatar(radius: 14, backgroundColor: GK.ground, child: Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: GK.ink))),
                              title: '${berikut[i].task.namaBarang} · ${angka(berikut[i].task.qtyTarget)}',
                              sub: '${_customerTask(berikut[i].task) ?? 'Manual'} · ${_jam(berikut[i].jam)}',
                              onTap: () => bukaRute(context, 'tugas:${berikut[i].task.id}'),
                              trailing: jalan == null ? GkButton('Mulai', kind: BtnKind.outline, small: true, onTap: () => mulaiTugas(context, berikut[i].task)) : null,
                            ),
                        ]),
                      if (selesai.isNotEmpty) ...[
                        const SectionHeader('Selesai hari ini'),
                        GkList(children: [
                          for (final t in selesai)
                            GkTile(
                              leading: const IconBox(Icons.check_rounded, soft: Soft.ok),
                              title: '${t.namaBarang} · ${angka(t.qtyTarget)}',
                              sub: [if (t.qtyReject > 0) 'reject ${t.qtyReject}', if (t.qtyLebih > 0) 'lebih ${t.qtyLebih}'].join(' · '),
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
      });
}

class _StitchQcCounterRow extends StatelessWidget {
  const _StitchQcCounterRow({
    required this.title,
    required this.subtitle,
    required this.valueText,
    required this.bg,
    required this.border,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String valueText;
  final Color bg;
  final Color border;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: accent)),
                  const SizedBox(height: 1),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: GK.muted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(valueText, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: accent)),
            const SizedBox(width: 8),
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              child: const Icon(Icons.edit_rounded, size: 14, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuJalan extends StatelessWidget {
  const _KartuJalan(this.j, this.a);
  final JadwalTask j;
  final JadwalAturan a;

  @override
  Widget build(BuildContext context) {
    final t = j.task;
    final mulai = t.mulaiTimestamp == null ? null : DateTime.fromMillisecondsSinceEpoch(t.mulaiTimestamp!);
    final jalan = mulai == null ? 0.0 : DateTime.now().difference(mulai).inMinutes / 60;
    final inv = _invoiceTask(t);
    final warna = inv == null
        ? ''
        : itemsOf(inv.id).where((x) => x.kodeBarang == t.kodeBarang).map((x) => [x.warnaSablon, x.warnaSablon2].whereType<String>().where((w) => w != '-').join(' + ')).firstOrNull ?? '';
    final pct = t.qtyTarget <= 0 ? (j.jam <= 0 ? 0.0 : (jalan / j.jam).clamp(0.0, 1.0)) : (t.qtyJadi / t.qtyTarget).clamp(0.0, 1.0);
    final sisaTarget = math.max(0, t.qtyTarget - t.qtyJadi);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(t.nomorTask, style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontFeatures: const [FontFeature.tabularFigures()], color: GK.muted)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: GK.skySoft, borderRadius: BorderRadius.circular(99)),
                child: Text('Sedang Cetak', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.sky)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.namaBarang,
                      style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.ink, height: 1.25),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_customerTask(t) ?? 'Tugas manual'} · Target ${angka(t.qtyTarget)} pcs',
                      style: TextStyle(fontSize: 12, color: GK.muted),
                    ),
                    if (warna.isNotEmpty || t.logoBaru) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (warna.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: GK.segBg,
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: GK.line),
                              ),
                              child: Text(warna, style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.ink)),
                            ),
                          if (t.logoBaru)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(color: GK.amberSoft, borderRadius: BorderRadius.circular(99)),
                              child: Text('Logo Baru', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: GK.amber)),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              GkRing(
                value: pct,
                size: 80,
                color: GK.ok,
                track: GK.grid,
                center: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${(pct * 100).round()}%', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: GK.ink)),
                    Text('Target', style: TextStyle(fontSize: 10, color: GK.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 1, color: GK.line),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Target WO', style: TextStyle(fontSize: 10.5, color: GK.muted)),
                    Text('${angka(t.qtyTarget)} pcs', style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Sudah Jadi', style: TextStyle(fontSize: 10.5, color: GK.muted)),
                    Text('${angka(t.qtyJadi)} pcs', style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.okDeep)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Sisa Target', style: TextStyle(fontSize: 10.5, color: GK.muted)),
                    Text('${angka(sisaTarget)} pcs', style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Detail tugas + QC ─────────────────────────

class TugasDetailScreen extends StatefulWidget {
  const TugasDetailScreen(this.taskId, {super.key});
  final String taskId;

  @override
  State<TugasDetailScreen> createState() => _TugasDetailScreenState();
}

class _TugasDetailScreenState extends State<TugasDetailScreen> {
  final _qc = <String>{};

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final t = gk.db.store.productionTasks[widget.taskId];
        if (t == null) {
          return const GkPage(title: 'Tugas', back: true, children: [EmptyState(icon: Icons.search_off_rounded, title: 'Tugas tidak ditemukan', message: 'Mungkin sudah dihapus.')]);
        }
        final repo = gk.repo;
        final a = repo.aturanJadwal(gk.db.store.companyProfile);
        final jam = repo.jamTask(t, a);
        final (screen, cetak) = _rincianJam(t, a, jam);
        final h = repo.susunJadwal(repo.getActiveProductionTasks(), gk.db.store.companyProfile).untuk(t.id);
        final inv = _invoiceTask(t);
        final item = inv == null ? null : itemsOf(inv.id).where((x) => x.kodeBarang == t.kodeBarang).firstOrNull;
        final tahap = switch (t.status) { 'Selesai' => 4, 'Proses' => 2, _ => 0 };
        final tarif = gk.db.store.suppliers.values.where((s) => s.tarifSablonPerPcs > 0).firstOrNull;
        final riwayat = gk.db.activityLogs.where((l) => l.referensiId == t.id || l.referensiId == t.nomorTask).toList()
          ..sort((x, y) => y.timestamp.compareTo(x.timestamp));
        final selesai = t.status == 'Selesai';
        return GkPage(
          title: t.nomorTask,
          docTitle: true,
          subtitle: _customerTask(t) ?? 'Tugas manual',
          back: true,
          actions: [
            if (!selesai && !gk.isOperator && (t.qtyTarget - t.qtyJadi) >= 1000)
              GkIconButton(icon: Icons.call_split_rounded, label: 'Pecah tugas', onTap: () => pecahTugasSheet(context, t)),
            if (!selesai && t.urgency != 'Urgent' && !gk.isOperator)
              GkIconButton(icon: Icons.bolt_rounded, label: 'Jadikan urgent', onTap: () => urgentDialog(context, t)),
          ],
          bottom: selesai
              ? null
              : StickyBar(children: [
                  Row(children: [
                    Expanded(
                      flex: 10,
                      child: GkButton(t.status == 'Proses' ? 'Telat' : 'Mulai',
                          kind: BtnKind.outline,
                          icon: t.status == 'Proses' ? Icons.schedule_rounded : Icons.play_arrow_rounded,
                          onTap: () => t.status == 'Proses' ? alasanTelatSheet(context, t) : mulaiTugas(context, t)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 14,
                      child: GkButton('Selesai',
                          icon: Icons.done_all_rounded,
                          onTap: _qc.length < _poinQc.length
                              ? () => toast(context, 'Centang QC sablon dulu (${_qc.length}/${_poinQc.length}).')
                              : () => selesaiSheet(context, t, hasilQc: 'QC lulus (${_poinQc.length}/${_poinQc.length})')),
                    ),
                  ]),
                ]),
          children: [
            GkCard(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
              child: StageTrack(labels: const ['Antri', 'Screening', 'Cetak', 'QC', 'Selesai'], done: tahap + (selesai ? 1 : 0)),
            ),
            gap14,
            GkCard(
              leaf: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${t.namaBarang} · ${angka(t.qtyTarget)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                if (inv != null)
                  InkWell(
                    onTap: () => bukaRute(context, 'order:${inv.id}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Text('dari ', style: tSmall),
                        DocNumber(inv.nomorInvoice),
                        if (t.deadlineTanggal.isNotEmpty)
                          Flexible(child: Text(' · deadline ${tglDari(normalTanggal(t.deadlineTanggal))}', style: tSmall, overflow: TextOverflow.ellipsis)),
                      ]),
                    ),
                  ),
                if (item != null) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    if ((item.printSablon ?? '').isNotEmpty) Pill(item.printSablon!, soft: Soft.gray),
                    for (final w in [item.warnaSablon, item.warnaSablon2].whereType<String>().where((w) => w.isNotEmpty && w != '-')) Pill(w, soft: Soft.gray),
                    if ((item.ukuranLogo ?? '').isNotEmpty) Pill('Logo ${item.ukuranLogo} cm', soft: Soft.gray),
                  ]),
                ],
                Padding(padding: EdgeInsets.symmetric(vertical: 10), child: gkDivider),
                SwitchRow(
                  title: t.logoBaru ? 'Logo baru · screening ${_jam(a.jamScreenBaru)}' : 'Screen sudah ada · ${_jam(a.jamScreenAda)}',
                  value: t.logoBaru,
                  onChanged: selesai || gk.isOperator ? null : (v) => gk.act(context, (r) => r.aturLogoBaru(t.id, v)),
                ),
                KV('Cetak ${angka(t.qtyTarget)}', _jam(cetak)),
                KV('Total', _jam(screen + cetak)),
                if (!selesai && !gk.isOperator && (t.qtyTarget - t.qtyJadi) >= 1000) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GkButton(
                      'Pecah tugas',
                      kind: BtnKind.outline,
                      small: true,
                      icon: Icons.call_split_rounded,
                      onTap: () => pecahTugasSheet(context, t),
                    ),
                  ),
                ],
                if (h?.rencana.mulai != null)
                  KV('Rencana', '${tglPendek(h!.rencana.mulai!.toDateTime())}${h.rencana.selesai != null ? ' – ${tglPendek(h.rencana.selesai!.toDateTime())}' : ''}'),
                if ((t.operator ?? '').isNotEmpty) KV('Operator', t.operator!),
                if (t.qtyPakaiSisa > 0) KV('Pakai sisa sablon', '${angka(t.qtyPakaiSisa)} pcs'),
              ]),
            ),
            if (!selesai) ...[
              SectionHeader('QC checklist sablon', trailing: Pill('${_qc.length}/${_poinQc.length}', soft: _qc.length == _poinQc.length ? Soft.ok : Soft.amber)),
              GkCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Column(children: [
                  for (final p in _poinQc) CheckRow(title: p, value: _qc.contains(p), onChanged: (v) => setState(() => v ? _qc.add(p) : _qc.remove(p))),
                ]),
              ),
              const SectionHeader('Otomatis saat selesai'),
              GkList(children: [
                if (tarif != null)
                  GkTile(
                    leading: const IconBox(Icons.handshake_rounded, soft: Soft.amber),
                    title: 'Hutang jasa sablon ke ${tarif.nama}',
                    sub: '${angka(t.qtyTarget)} × ${rp(tarif.tarifSablonPerPcs)} (+ reject & lebih) · masuk Hutang Piutang',
                  ),
                if (inv != null) const GkTile(leading: IconBox(Icons.local_shipping_rounded, soft: Soft.ok), title: 'Pesanan siap kirim', sub: 'Muncul di Surat jalan'),
                const GkTile(leading: IconBox(Icons.layers_rounded, soft: Soft.gray), title: 'Cup lebih → sisa sablon', sub: 'Disimpan untuk pesanan customer ini berikutnya'),
              ]),
            ] else ...[
              const SectionHeader('Hasil'),
              GkCard(
                child: Column(children: [
                  if (t.selesaiTimestamp != null) KV('Selesai', tglHari(DateTime.fromMillisecondsSinceEpoch(t.selesaiTimestamp!))),
                  if ((t.buktiFotoSelesai ?? '').isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: GkButton('Lihat foto hasil', kind: BtnKind.tonal, small: true, icon: Icons.photo_outlined,
                          onTap: () => lihatFotoBukti(context, t.buktiFotoSelesai!, judul: 'Hasil ${t.nomorTask}')),
                    ),
                  KV('Reject', '${t.qtyReject}${(t.alasanReject ?? '').isNotEmpty ? ' · ${t.alasanReject}' : ''}'),
                  KV('Cup lebih', '${t.qtyLebih}'),
                  if ((t.alasanTelat ?? '').isNotEmpty) KV('Alasan telat', t.alasanTelat!),
                ]),
              ),
              if (!gk.isOperator) ...[
                gap10,
                GkButton('Buka lagi (batal selesai)', kind: BtnKind.text, onTap: () async {
                  final ok = await confirmDialog(context,
                      title: 'Buka lagi tugas?', message: 'Status kembali ke Proses. Hutang jasa sablon & cup lebih dikoreksi otomatis.', yes: 'Buka lagi');
                  if (ok && context.mounted) await gk.act(context, (r) => r.updateProductionTaskStatus(t.id, 'Proses'), done: 'Tugas dibuka lagi');
                }),
              ],
            ],
            if (riwayat.isNotEmpty) ...[
              const SectionHeader('Riwayat tugas'),
              GkCard(
                child: VTimeline(items: [
                  for (var i = 0; i < riwayat.length && i < 8; i++) (riwayat[i].judul, '${tglDari(normalTanggal(riwayat[i].tanggal))} · ${riwayat[i].deskripsi}', i == 0 && !selesai ? 1 : 2),
                ]),
              ),
            ],
          ],
        );
      });
}

// ───────────────────────── Aksi & sheet ─────────────────────────

String _jamMenit(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Mulai catat mesin berhenti (OEE). Disimpan di HP sampai ditekan "Jalan lagi".
Future<void> mesinBerhentiSheet(BuildContext context) async {
  if (gk.local.box.get('mesin_berhenti') != null) return toast(context, 'Mesin sudah tercatat berhenti. Tekan "Jalan lagi" bila sudah jalan.');
  final mesin = gk.repo.mesinAktif();
  var pilih = mesin.firstOrNull?.id ?? '';
  var alasan = 'Screen bermasalah';
  const daftar = ['Screen bermasalah', 'Tinta habis', 'Cup/bahan habis', 'Mesin rusak', 'Listrik mati', 'Ganti warna/desain', 'Lainnya'];
  final ok = await showGkSheet<bool>(
    context,
    title: 'Mesin berhenti',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Dicatat sampai ditekan "Jalan lagi". Waktunya masuk laporan efektivitas mesin (OEE).', style: tSmall),
          if (mesin.length > 1) ...[
            gap10,
            Wrap(spacing: 6, runSpacing: 6, children: [for (final m in mesin) ChoiceTag(m.nama, selected: pilih == m.id, onTap: () => set(() => pilih = m.id))]),
          ],
          gap10,
          Wrap(spacing: 6, runSpacing: 6, children: [for (final a in daftar) ChoiceTag(a, selected: alasan == a, onTap: () => set(() => alasan = a))]),
          const SizedBox(height: 16),
          GkButton('Catat mesin berhenti', icon: Icons.power_off_rounded, wide: true, onTap: () => Navigator.pop(ctx, true)),
        ])),
  );
  if (ok != true) return;
  await gk.local.box.put('mesin_berhenti', {'mesin': pilih, 'mulai': DateTime.now().millisecondsSinceEpoch, 'alasan': alasan});
  gk.ubahTampilan();
}

Future<void> mulaiTugas(BuildContext context, ProductionTaskEntity t) async {
  // Nama operator dari menu Gaji (dasar borongan), lalu nama yang pernah dipakai; operator yang login = dirinya.
  final karyawan = gk.db.store.karyawans.values.where((k) => k.aktif && k.peran == 'Operator').map((k) => k.namaTugas).toList()..sort();
  final lama = {...karyawan, ...gk.db.store.productionTasks.values.map((x) => x.operator?.trim() ?? '').where((x) => x.isNotEmpty)}.toList();
  final saya = gk.repo.karyawanUntukEmail(gk.email)?.namaTugas;
  var nama = gk.isOperator ? (saya ?? gk.namaPanggil) : (lama.isNotEmpty ? lama.first : gk.namaPanggil);
  final mesin = gk.repo.mesinAktif();
  String? mesinDipilih = t.mesin ?? (mesin.length > 1 ? null : mesin.firstOrNull?.id);
  final ok = await showGkSheet<bool>(
    context,
    title: 'Mulai ${t.nomorTask}',
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final ctrl = TextEditingController(text: nama);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${t.namaBarang} · ${angka(t.qtyTarget)}', style: tB),
        const SizedBox(height: 12),
        if (lama.isNotEmpty)
          Wrap(spacing: 6, runSpacing: 6, children: [for (final o in lama) ChoiceTag(o, selected: nama == o, onTap: () => set(() => nama = o))]),
        const SizedBox(height: 10),
        GkField(label: 'Operator', controller: ctrl, onChanged: (v) => nama = v),
        if (mesin.length > 1) ...[
          const SizedBox(height: 12),
          Text('Mesin', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in mesin) ChoiceTag('${m.nama} · ${m.warna} warna', selected: mesinDipilih == m.id, onTap: () => set(() => mesinDipilih = m.id)),
          ]),
        ],
        const SizedBox(height: 16),
        GkButton('Mulai sekarang', icon: Icons.play_arrow_rounded, wide: true, onTap: mesin.length > 1 && mesinDipilih == null ? null : () => Navigator.pop(context, true)),
      ]);
    }),
  );
  if (ok == true && context.mounted) {
    await gk.act(context, (r) => r.startProductionTask(t.id, nama.trim().isEmpty ? gk.namaPanggil : nama.trim(), mesin: mesinDipilih), done: 'Tugas dimulai');
  }
}

Future<void> selesaiSheet(BuildContext context, ProductionTaskEntity t, {String? hasilQc}) {
  var reject = 0, lebih = 0;
  final alasan = <String>{};
  String? foto;
  final daftar = daftarAlasan(gk.db.store.companyProfile?.alasanReject, ALASAN_REJECT_BAWAAN);
  return showGkSheet<void>(
    context,
    title: 'Selesai · ${t.nomorTask}',
    trailing: Text('target ${angka(t.qtyTarget)}', style: tSmall),
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final pct = t.qtyTarget > 0 ? reject / t.qtyTarget : 0.0;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GkCard(
          child: Two(
            GkCounter(label: 'Reject', value: reject, step: 1, onChanged: (v) => set(() => reject = v), hot: reject > 0),
            GkCounter(label: 'Cup lebih', value: lebih, step: 10, onChanged: (v) => set(() => lebih = v)),
          ),
        ),
        if (reject > 0) ...[
          Padding(padding: EdgeInsets.fromLTRB(4, 14, 4, 6), child: Text('Alasan reject (wajib)', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600))),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final a in daftar) ChoiceTag(a, selected: alasan.contains(a), onTap: () => set(() => alasan.contains(a) ? alasan.remove(a) : alasan.add(a))),
          ]),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            KV('Untuk pesanan', angka(t.qtyTarget)),
            if (lebih > 0) KV('Sisa sablon customer', '+ ${angka(lebih)}'),
            if (reject > 0) KV('Reject ${persen(pct)}', '${angka(reject)} → scrap'),
          ]),
        ),
        const SizedBox(height: 14),
        // Validasi: foto hasil cetak wajib (seperti foto kurir di surat jalan).
        if (foto == null)
          GkButton('Foto hasil cetak (wajib)', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, wide: true, onTap: () async {
            final f = await ambilFotoBukti(context, judul: 'Foto hasil ${t.nomorTask}', entityType: 'production_task', entityId: t.id, fieldName: 'buktiFotoSelesai', repo: gk.repo);
            if (f != null) set(() => foto = f);
          })
        else
          Row(children: [
            Icon(Icons.check_circle_rounded, color: GK.ok),
            const SizedBox(width: 8),
            Expanded(child: Text('Foto hasil terlampir', style: tB)),
            GkButton('Lihat', kind: BtnKind.tonal, small: true, onTap: () => lihatFotoBukti(context, foto!, judul: 'Hasil ${t.nomorTask}')),
          ]),
        const SizedBox(height: 18),
        GkButton(
          foto == null ? 'Foto hasil dulu' : 'Simpan & selesai',
          icon: Icons.done_all_rounded,
          wide: true,
          onTap: (reject > 0 && alasan.isEmpty) || foto == null
              ? null
              : () async {
                  final ok = await gk.act(context, (r) async {
                    await r.updateProductionTaskStatus(
                      t.id,
                      'Selesai',
                      qtyReject: reject,
                      alasanReject: alasan.isEmpty ? null : alasan.join(', '),
                      qtyLebih: lebih,
                      hasilQc: hasilQc,
                      buktiFotoSelesai: foto,
                    );
                    return true;
                  }, done: 'Tugas selesai');
                  if (ok == true && context.mounted) Navigator.pop(context);
                },
        ),
      ]);
    }),
  );
}

Future<void> alasanTelatSheet(BuildContext context, ProductionTaskEntity t) {
  final daftar = daftarAlasan(gk.db.store.companyProfile?.alasanTelat, ALASAN_TELAT_BAWAAN);
  String? pilih = t.alasanTelat != null && daftar.contains(t.alasanTelat) ? t.alasanTelat : null;
  final lain = TextEditingController(text: pilih == null ? (t.alasanTelat ?? '') : '');
  var pakaiLain = pilih == null && (t.alasanTelat ?? '').isNotEmpty;
  return showGkSheet<void>(
    context,
    title: 'Kenapa telat?',
    builder: (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(children: [
              for (final a in daftar)
                CheckRow(title: a, radio: true, value: !pakaiLain && pilih == a, onChanged: (_) => set(() {
                      pilih = a;
                      pakaiLain = false;
                    })),
              CheckRow(title: 'Lainnya', radio: true, value: pakaiLain, onChanged: (_) => set(() => pakaiLain = true)),
            ]),
          ),
          if (pakaiLain) ...[gap10, GkField(label: 'Tulis alasan', controller: lain, white: true, lines: 2)],
          const SizedBox(height: 8),
          const Note('Daftar alasan diatur Owner di Pengaturan → Aturan produksi.', icon: Icons.edit_note_rounded),
          const SizedBox(height: 16),
          GkButton('Simpan alasan', wide: true, onTap: () async {
            final alasan = pakaiLain ? lain.text.trim() : pilih;
            if (alasan == null || alasan.isEmpty) return;
            final ok = await gk.act(context, (r) async {
              await r.saveProductionTask(t.copyWith(alasanTelat: alasan));
              return true;
            }, done: 'Alasan telat disimpan');
            if (ok == true && context.mounted) Navigator.pop(context);
          }),
        ])),
  );
}

Future<void> urgentDialog(BuildContext context, ProductionTaskEntity t) async {
  final terdampak = await gk.repo.dampakUrgent(t.id);
  final digeser = (await gk.repo.digeserUrgent(t.id)).length;
  if (!context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    barrierColor: const Color(0x7A2C2C2A),
    builder: (context) => Dialog(
      backgroundColor: GK.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const IconBox(Icons.bolt_rounded, soft: Soft.red, size: 52, radius: 16, iconSize: 28),
          const SizedBox(height: 14),
          Text('Jadikan ${t.nomorTask} urgent?', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            '${t.namaBarang} × ${angka(t.qtyTarget)} pindah ke urutan depan. '
            '${digeser == 0 ? 'Tidak ada tugas lain yang mundur' : '$digeser tugas lain mundur'} (slot yang dikunci tidak digeser). '
            '${terdampak.isEmpty ? 'Tidak ada pesanan yang jadi telat.' : '${terdampak.length} jadi lewat deadline:'}',
            style: TextStyle(color: GK.muted, height: 1.5),
          ),
          if (terdampak.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(color: GK.ground, borderRadius: BorderRadius.circular(16)),
              child: Column(children: [
                for (final x in terdampak)
                  GkTile(
                    leading: const IconBox(Icons.warning_rounded, soft: Soft.red, size: 36),
                    title: _customerTask(x) ?? x.namaBarang,
                    sub: '${x.namaBarang} · deadline ${tglDari(normalTanggal(x.deadlineTanggal))}',
                  ),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          Row(children: [
            Expanded(flex: 10, child: GkButton('Batal', kind: BtnKind.outline, onTap: () => Navigator.pop(context, false))),
            const SizedBox(width: 10),
            Expanded(flex: 13, child: GkButton('Ya, urgent', onTap: () => Navigator.pop(context, true))),
          ]),
        ]),
      ),
    ),
  );
  if (ok == true && context.mounted) {
    await gk.act(context, (r) => r.updateProductionTaskUrgency(t.id, 'Urgent'), done: '${t.nomorTask} jadi urgent');
  }
}

Future<void> aturJamSheet(BuildContext context, LocalDate awal) {
  var tgl = awal;
  final a = gk.repo.aturanJadwal(gk.db.store.companyProfile);
  var jam = a.jamKhusus[tgl] ?? JadwalProduksi.kapasitas(tgl, a);
  return showGkSheet<void>(
    context,
    title: 'Atur jam',
    trailing: const OwnerTag(),
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final standar = tgl.weekday >= 6 ? 0.0 : a.jamKerjaPerHari;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GkTile(
          title: 'Tanggal',
          sub: tglHari(tgl.toDateTime()),
          trailing: Icon(Icons.calendar_month_rounded, color: GK.muted),
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: tgl.toDateTime(), firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 120)));
            if (d != null) {
              set(() {
                tgl = LocalDate.fromDateTime(d);
                jam = a.jamKhusus[tgl] ?? JadwalProduksi.kapasitas(tgl, a);
              });
            }
          },
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          ChoiceTag('Normal (${desimal(standar)} j)', selected: jam == standar, onTap: () => set(() => jam = standar)),
          ChoiceTag('Libur', selected: jam == 0, onTap: () => set(() => jam = 0)),
          ChoiceTag('Lembur +2 j', selected: false, onTap: () => set(() => jam = (standar > 0 ? standar : 0) + 2)),
        ]),
        const SizedBox(height: 14),
        GkCounter(label: 'Jam kerja tanggal ini', value: (jam * 2).round(), step: 1, max: 48, format: (v) => '${desimal(v / 2)} jam', onChanged: (v) => set(() => jam = v / 2)),
        const SizedBox(height: 10),
        const Note('Jam standar (10 jam, Sen–Jum) diubah di Pengaturan → Aturan produksi. Jadwal disusun ulang otomatis.'),
        const SizedBox(height: 16),
        GkButton('Simpan & susun ulang jadwal', wide: true, onTap: () async {
          final ok = await gk.act(context, (r) async {
            await r.aturJamKerjaTanggal(tgl, jam == standar ? null : jam);
            return true;
          }, done: 'Jam ${tglPendek(tgl.toDateTime())} disimpan');
          if (ok == true && context.mounted) Navigator.pop(context);
        }),
      ]);
    }),
  );
}

Future<void> pecahTugasSheet(BuildContext context, ProductionTaskEntity t) {
  final sisa = t.qtyTarget - t.qtyJadi;
  var lot1 = (sisa / 2).round();
  if (lot1 % 500 != 0 && sisa >= 1000) lot1 = (lot1 ~/ 500) * 500;
  if (lot1 <= 0) lot1 = 1;
  var lot2 = sisa - lot1;

  return showGkSheet<void>(
    context,
    title: 'Pecah tugas ${t.nomorTask}',
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final valid = lot1 > 0 && lot2 > 0 && (lot1 + lot2 == sisa);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          'Bagi ${angka(sisa)} pcs ${t.namaBarang} menjadi 2 lot. '
          'Screening hanya dihitung di Lot 1, Lot 2 lanjut otomatis tanpa screen baru.',
          style: tMuted,
        ),
        gap14,
        GkCounter(
          label: 'Lot 1 (pcs)',
          value: lot1,
          step: 500,
          min: 1,
          max: sisa - 1,
          format: angka,
          onChanged: (v) => set(() {
            lot1 = v.clamp(1, sisa - 1);
            lot2 = sisa - lot1;
          }),
        ),
        gap10,
        GkCounter(
          label: 'Lot 2 (pcs)',
          value: lot2,
          step: 500,
          min: 1,
          max: sisa - 1,
          format: angka,
          onChanged: (v) => set(() {
            lot2 = v.clamp(1, sisa - 1);
            lot1 = sisa - lot2;
          }),
        ),
        gap14,
        GkCard(
          leaf: true,
          child: Row(children: [
            const IconBox(Icons.info_outline_rounded, soft: Soft.sky, size: 36, radius: 10),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Total: ${angka(lot1 + lot2)} / ${angka(sisa)} pcs', style: tB),
            ),
          ]),
        ),
        gap14,
        GkButton(
          'Pecah jadi 2 lot',
          icon: Icons.call_split_rounded,
          onTap: !valid
              ? null
              : () async {
                  Navigator.of(context).pop();
                  await gk.act(
                    context,
                    (r) => r.pecahTugasProduksi(t.id, [lot1, lot2]),
                    done: 'Tugas dipecah menjadi 2 lot',
                  );
                },
        ),
      ]);
    }),
  );
}

Future<void> tugasManualSheet(BuildContext context) {
  final produk = gk.repo.getAllProducts().where((p) => p.kategori.toUpperCase() != 'TUTUP').toList();
  ProductEntity? p = produk.isEmpty ? null : produk.first;
  final judul = TextEditingController();
  var qty = 50;
  var logoBaru = true, urgent = false;
  var sumber = 'STOK';
  String? invoiceId, customerId;
  // Pesanan yang masih berjalan (disetujui, belum dikirim) untuk tugas tambahan, mis. tutup yang dipesan belakangan.
  final pesanan = gk.db.store.invoices.values
      .where((i) => i.statusApproval == 'Disetujui' && i.tanggalKirim == null && i.statusPesanan.toLowerCase() != 'batal')
      .toList()
    ..sort((a, b) => b.tanggal.compareTo(a.tanggal));
  final customers = gk.repo.getAllCustomers()..sort((a, b) => a.namaCustomer.compareTo(b.namaCustomer));
  return showGkSheet<void>(
    context,
    title: 'Tugas manual',
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final a = gk.repo.aturanJadwal(gk.db.store.companyProfile);
      final contoh = ProductionTaskEntity(id: 'X', nomorTask: '', kodeBarang: p?.kodeBarang ?? '', namaBarang: p?.namaBarang ?? '', qtyTarget: qty, deadlineTanggal: '', logoBaru: logoBaru);
      final jam = gk.repo.jamTask(contoh, a);
      InputDecoration dekor(String label) => InputDecoration(labelText: label, filled: true, fillColor: GK.surface, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)));
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Sumber', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        FilterChips<String>(
          items: const [('STOK', 'Stok', null), ('PESANAN', 'Tambahan pesanan', null), ('STOK_CUSTOMER', 'Stok customer', null), ('SAMPEL', 'Sampel', null)],
          value: sumber,
          onChanged: (v) => set(() => sumber = v),
        ),
        const SizedBox(height: 6),
        Text(switch (sumber) {
          'PESANAN' => 'Ditautkan ke invoice yang sedang berjalan (mis. customer menambah tutup). Pesanan baru siap kirim setelah tugas ini selesai.',
          'STOK_CUSTOMER' => 'Cetak duluan untuk customer langganan. Hasilnya jadi sisa sablon customer itu dan dipakai saat ia pesan.',
          'SAMPEL' => 'Sampel / proofing logo. Tidak menambah stok.',
          _ => 'Cetak untuk stok gudang.',
        }, style: tSmall),
        gap10,
        if (sumber == 'PESANAN')
          DropdownButtonFormField<String>(
            initialValue: invoiceId,
            isExpanded: true,
            decoration: dekor('Invoice'),
            items: [for (final i in pesanan) DropdownMenuItem(value: i.id, child: Text('${i.nomorInvoice} · ${namaCustomer(i.customerId)}', overflow: TextOverflow.ellipsis))],
            onChanged: (v) => set(() => invoiceId = v),
          ),
        if (sumber == 'STOK_CUSTOMER')
          DropdownButtonFormField<String>(
            initialValue: customerId,
            isExpanded: true,
            decoration: dekor('Customer'),
            items: [for (final c in customers) DropdownMenuItem(value: c.id, child: Text(c.namaCustomer, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => set(() => customerId = v),
          ),
        if (sumber == 'PESANAN' || sumber == 'STOK_CUSTOMER') gap10,
        GkField(label: 'Catatan (mis. tutup dome tambahan)', controller: judul, white: true),
        gap10,
        DropdownButtonFormField<String>(
          initialValue: p?.kodeBarang,
          decoration: InputDecoration(labelText: 'Barang', filled: true, fillColor: GK.surface, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
          items: [for (final x in produk) DropdownMenuItem(value: x.kodeBarang, child: Text(x.namaBarang, overflow: TextOverflow.ellipsis))],
          onChanged: (k) => set(() => p = produk.firstWhere((x) => x.kodeBarang == k)),
        ),
        gap10,
        Two(
          GkCounter(label: 'Qty', value: qty, step: 50, min: 1, white: true, format: angka, onChanged: (v) => set(() => qty = v)),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Screen', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            SegmentedTabs<bool>(items: [(true, 'Baru ${_jam(a.jamScreenBaru)}'), (false, 'Ada ${_jam(a.jamScreenAda)}')], value: logoBaru, onChanged: (v) => set(() => logoBaru = v)),
          ]),
        ),
        gap14,
        GkCard(
          child: Row(children: [
            const IconBox(Icons.schedule_rounded, soft: Soft.sky, size: 36, tint: true),
            const SizedBox(width: 12),
            Expanded(child: Text('Estimasi ${_jam(jam)}', style: tB)),
          ]),
        ),
        CheckRow(title: 'Taruh paling depan (urgent)', value: urgent, onChanged: (v) => set(() => urgent = v)),
        const SizedBox(height: 12),
        GkButton('Tambah ke jadwal', icon: Icons.add_task_rounded, wide: true, onTap: p == null || (sumber == 'PESANAN' && invoiceId == null) || (sumber == 'STOK_CUSTOMER' && customerId == null)
            ? null
            : () async {
                final now = DateTime.now();
                String two(int v) => v.toString().padLeft(2, '0');
                final task = ProductionTaskEntity(
                  id: 'TASK-MANUAL-${now.millisecondsSinceEpoch}',
                  nomorTask: 'PRD-${two(now.year % 100)}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}-M',
                  kodeBarang: p!.kodeBarang,
                  namaBarang: p!.namaBarang,
                  qtyTarget: qty,
                  deadlineTanggal: (sumber == 'PESANAN' ? gk.db.store.invoices[invoiceId]?.deadlineTanggal : null) ?? isoTgl(now.add(const Duration(days: 3))),
                  urgency: urgent ? 'Urgent' : 'Sedang',
                  catatan: judul.text.trim().isEmpty ? 'Tugas manual' : judul.text.trim(),
                  logoBaru: logoBaru,
                  createdAt: now.millisecondsSinceEpoch,
                  sumber: sumber,
                  customerId: sumber == 'STOK_CUSTOMER' ? customerId : null,
                );
                final ok = await gk.act(context, (r) async {
                  await r.simpanTugasManual(task, invoiceId: sumber == 'PESANAN' ? invoiceId : null);
                  return true;
                }, done: 'Tugas ditambahkan');
                if (ok == true && context.mounted) Navigator.pop(context);
              }),
      ]);
    }),
  );
}

// ───────────────────────── Sisa sablon ─────────────────────────

class SisaSablonScreen extends StatelessWidget {
  const SisaSablonScreen({super.key});

  int _umurHariCustomer(String customerId, String kodeBarang) {
    var newest = 0;
    for (final ref in gk.db.taskInvoiceRefs) {
      final inv = gk.db.store.invoices[ref.invoiceId];
      if (inv == null || inv.customerId != customerId) continue;
      final t = gk.db.store.productionTasks[ref.taskId];
      if (t != null && t.kodeBarang == kodeBarang && t.status == 'Selesai') {
        final ts = t.selesaiTimestamp ?? t.createdAt;
        if (ts > newest) newest = ts;
      }
    }
    if (newest <= 0) return 4;
    return math.max(0, DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(newest)).inDays);
  }

  @override
  Widget build(BuildContext context) => LiveFuture<List<(CustomerEntity, List<SisaSablon>)>>(
        load: () async => [
          for (final c in gk.repo.getAllCustomers())
            if ((await gk.repo.sisaSablonCustomer(c.id)).isNotEmpty) (c, await gk.repo.sisaSablonCustomer(c.id)),
        ],
        builder: (context, list) {
          final total = list.fold(0, (a, x) => a + x.$2.fold(0, (b, s) => b + s.qty));
          final batchCount = list.fold(0, (a, x) => a + x.$2.length);
          var qty0to7 = 0;
          var qty8to30 = 0;
          var qtyOver30 = 0;
          for (final (c, sisa) in list) {
            for (final s in sisa) {
              final d = _umurHariCustomer(c.id, s.kodeBarang);
              if (d <= 7) {
                qty0to7 += s.qty;
              } else if (d <= 30) {
                qty8to30 += s.qty;
              } else {
                qtyOver30 += s.qty;
              }
            }
          }

          return Scaffold(
            backgroundColor: GK.ground,
            body: SafeArea(
              child: Column(
                children: [
                  StitchSubPageHeader(
                    title: 'Sisa Sablon & Remnant',
                    subtitle: 'Stok Cup Sisa Layak Pakai · ${angka(total)} pcs',
                    cta: StitchHeaderCtaPill(
                      label: '+ Catat Sisa',
                      onTap: () => bukaRute(context, 'barang_masuk'),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFFFEF9EB), Color(0xFFFEF3C7)],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Total Cup Sisa Layak Pakai',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: StitchTokens.warningInk),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: const Color(0xFFFDE68A)),
                                    ),
                                    child: Text(
                                      '$batchCount Batch Remnant',
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: StitchTokens.warningInk),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${angka(total)} pcs',
                                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: StitchTokens.warningInk),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: _RemnantBucketBox(label: '0–7 Hari', value: '${angka(qty0to7)} pcs'),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _RemnantBucketBox(label: '8–30 Hari', value: '${angka(qty8to30)} pcs'),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _RemnantBucketBox(label: '>30 Hari', value: '${angka(qtyOver30)} pcs', highlightCrimson: true),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        const GkBanner(
                          icon: Icons.lightbulb_outline_rounded,
                          soft: Soft.sky,
                          text: 'Ditawarkan saat customer yang sama pesan barang yang sama — jam produksi berkurang.',
                        ),
                        const SizedBox(height: 14),
                        if (list.isEmpty)
                          const EmptyState(
                            icon: Icons.layers_outlined,
                            title: 'Belum ada sisa sablon',
                            message: 'Cup lebih dari tugas yang selesai akan muncul di sini.',
                          )
                        else
                          for (final (c, sisa) in list) ...[
                            Builder(builder: (_) {
                              final cTotal = sisa.fold(0, (a, s) => a + s.qty);
                              final ageDays = _umurHariCustomer(c.id, sisa.first.kodeBarang);
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: GK.surface,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: GK.line),
                                  boxShadow: const [BoxShadow(color: Color(0x0A18181B), blurRadius: 10, offset: Offset(0, 3))],
                                ),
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
                                            color: StitchTokens.surfaceSubtle,
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(color: GK.line),
                                          ),
                                          child: const Icon(Icons.local_cafe_outlined, size: 20, color: StitchTokens.obsidian),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                namaCustomer(c.id),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontFamily: GK.font, fontSize: 14.5, fontWeight: FontWeight.w700, color: GK.ink),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                sisa.map((e) => '${e.namaBarang} (${angka(e.qty)})').join(' · '),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(fontSize: 11.5, color: GK.muted),
                                              ),
                                              const SizedBox(height: 6),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                children: [
                                                  Pill('${sisa.length} SKU', soft: Soft.sky),
                                                  Pill('Umur: $ageDays Hari', soft: ageDays > 7 ? Soft.amber : Soft.ok),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${angka(cTotal)} pcs',
                                          style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: GK.ink),
                                        ),
                                      ],
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                      child: Divider(height: 1, color: GK.line),
                                    ),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: FilledButton(
                                            style: FilledButton.styleFrom(
                                              backgroundColor: StitchTokens.successDeep,
                                              foregroundColor: Colors.white,
                                              minimumSize: const Size(0, 38),
                                              shape: const StadiumBorder(),
                                              textStyle: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700),
                                            ),
                                            onPressed: () => bukaRute(context, 'invoice_untuk:${c.id}'),
                                            child: const Text('Gunakan Ulang di WO', maxLines: 1, overflow: TextOverflow.ellipsis),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              backgroundColor: GK.surface,
                                              foregroundColor: GK.red,
                                              side: BorderSide(color: GK.red.withValues(alpha: 0.35)),
                                              minimumSize: const Size(0, 38),
                                              shape: const StadiumBorder(),
                                              textStyle: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700),
                                            ),
                                            onPressed: () => bukaRute(context, 'customer:${c.id}'),
                                            child: const Text('Detail Mitra', maxLines: 1, overflow: TextOverflow.ellipsis),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }),
                            const SizedBox(height: 12),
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
}

class _RemnantBucketBox extends StatelessWidget {
  const _RemnantBucketBox({required this.label, required this.value, this.highlightCrimson = false});
  final String label;
  final String value;
  final bool highlightCrimson;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(
        children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: GK.muted)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontFamily: GK.font,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: highlightCrimson ? StitchTokens.primary : GK.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}


// ───────────────────────── Slot, kendala, progres (Fase 2, owner 2026-10-28) ─────────────────────────

String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Jam dinding tugas pada satu hari, mis. "09:00–11:00, 13:00–14:30".
String jamPadaHari(JadwalRencana r, LocalDate hari) =>
    r.segmen.where((s) => s.tanggal == hari).map((s) => '${_hhmm(s.mulai)}–${_hhmm(s.selesai)}').join(', ');

Pill? _pillUrgensi(String label) => switch (label) {
      'Telat' => const Pill('Terancam telat', soft: Soft.red),
      'Urgent' => const Pill('Urgent', soft: Soft.red, icon: Icons.bolt_rounded),
      'Segera' => const Pill('Segera', soft: Soft.amber),
      _ => null,
    };

/// Papan slot satu tugas: pilih hari, lalu jam kosong. Slot yang dipilih dikunci (tidak digeser jadwal otomatis).
Future<void> pindahSlotSheet(BuildContext context, JadwalTask j, HasilJadwal h) {
  final a = h.aturan;
  final hariKerja = [for (var i = 0; i < 21; i++) LocalDate.now().plusDays(i)].where((d) => JadwalProduksi.kapasitas(d, a) > 0).take(7).toList();
  var pilih = hariKerja.isEmpty ? LocalDate.now() : hariKerja.first;
  return showGkSheet<void>(
    context,
    title: 'Pindah slot',
    trailing: DocNumber(j.task.nomorTask),
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final kap = JadwalProduksi.kapasitas(pilih, a);
      final lain = [for (final x in h.tugas.where((x) => x.task.id != j.task.id)) for (final s in x.rencana.segmen.where((s) => s.tanggal == pilih)) (x, s)];
      final sekarang = DateTime.now();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${j.task.namaBarang} · ${angka(j.task.qtyTarget)} · butuh ${_jam(j.jam)}', style: tB),
        const SizedBox(height: 4),
        Text('Slot paling awal = paling urgent. Slot yang dipilih dikunci dan tidak digeser jadwal otomatis.', style: tSmall),
        gap14,
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final d in hariKerja)
            ChoiceTag('${hariPendek[d.weekday - 1]} ${d.day}', kecil: true, selected: d == pilih, onTap: () => set(() => pilih = d)),
        ]),
        gap14,
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var o = 0; o < kap.floor(); o++)
            () {
              final mulai = JadwalProduksi.jamDinding(pilih, o.toDouble(), a);
              final akhir = JadwalProduksi.jamDinding(pilih, o + 1.0, a, akhir: true);
              final isi = lain.where((p) => p.$2.mulai.isBefore(akhir) && p.$2.selesai.isAfter(mulai)).map((p) => p.$1.task.namaBarang).toSet();
              final lewat = mulai.isBefore(sekarang);
              final kosong = isi.isEmpty && !lewat;
              return ChoiceTag(
                kosong ? _hhmm(mulai) : '${_hhmm(mulai)} · ${lewat ? 'lewat' : isi.join(', ')}',
                kecil: true,
                selected: j.rencana.dikunci && j.rencana.mulaiPada == mulai,
                enabled: kosong,
                onTap: kosong
                    ? () async {
                        final ok = await gk.act(context, (r) async { await r.kunciSlotTugas(j.task.id, mulai); return true; }, done: '${j.task.nomorTask} mulai ${_hhmm(mulai)}');
                        if (ok == true && context.mounted) Navigator.pop(context);
                      }
                    : null,
              );
            }(),
        ]),
        if (j.rencana.dikunci) ...[
          gap14,
          GkButton('Ikut antrean otomatis', kind: BtnKind.outline, icon: Icons.lock_open_rounded, wide: true, onTap: () async {
            final ok = await gk.act(context, (r) async { await r.kunciSlotTugas(j.task.id, null); return true; }, done: 'Kembali ke antrean otomatis');
            if (ok == true && context.mounted) Navigator.pop(context);
          }),
        ],
      ]);
    }),
  );
}

/// Kendala: tugas keluar dari jadwal (slot dikosongkan) sampai dilanjutkan.
Future<void> kendalaSheet(BuildContext context, ProductionTaskEntity t) {
  final daftar = daftarAlasan(gk.db.store.companyProfile?.alasanTelat, ALASAN_TELAT_BAWAAN);
  String? pilih;
  final lain = TextEditingController();
  return showGkSheet<void>(
    context,
    title: 'Ada kendala',
    trailing: DocNumber(t.nomorTask),
    builder: (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tugas keluar dari jadwal dan slotnya dipakai tugas lain. Tekan Lanjutkan setelah kendala beres.', style: tSmall),
          gap14,
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final d in daftar) ChoiceTag(d, selected: pilih == d, onTap: () => set(() => pilih = d)),
          ]),
          if (pilih == 'Lainnya') ...[gap10, GkField(label: 'Kendala', controller: lain, white: true)],
          const SizedBox(height: 16),
          GkButton('Simpan', wide: true, onTap: pilih == null
              ? null
              : () async {
                  final alasan = pilih == 'Lainnya' ? lain.text.trim() : pilih!;
                  final ok = await gk.act(context, (r) async { await r.tandaiKendala(t.id, alasan); return true; }, done: '${t.nomorTask} ditandai terkendala');
                  if (ok == true && context.mounted) Navigator.pop(context);
                }),
        ])),
  );
}

/// Belum selesai hari ini: isi jumlah yang sudah jadi, sisanya dijadwalkan ulang di slot berikutnya.
Future<void> progresSheet(BuildContext context, ProductionTaskEntity t) {
  final qty = TextEditingController(text: t.qtyJadi > 0 ? '${t.qtyJadi}' : '');
  return showGkSheet<void>(
    context,
    title: 'Belum selesai',
    trailing: DocNumber(t.nomorTask),
    builder: (context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Target ${angka(t.qtyTarget)} pcs. Isi yang sudah jadi; sisanya lanjut di slot kerja berikutnya dan tetap didahulukan.', style: tSmall),
      gap10,
      GkField(label: 'Sudah jadi (pcs)', controller: qty, keyboard: TextInputType.number, white: true, autofocus: true),
      const SizedBox(height: 16),
      GkButton('Simpan', wide: true, onTap: () async {
        final ok = await gk.act(context, (r) async { await r.catatProgresTugas(t.id, int.tryParse(qty.text.replaceAll('.', '').trim()) ?? -1); return true; }, done: 'Progres disimpan');
        if (ok == true && context.mounted) Navigator.pop(context);
      }),
    ]),
  );
}
