// Gantt produksi (Odoo: planning by work center): garis waktu per mesin untuk beberapa hari kerja ke depan.
// Hanya menampilkan hasil penjadwal; pindah jadwal lewat detail tugas (kunci slot / urgent), supaya satu aturan.
import 'package:flutter/material.dart';

import '../../core/jadwal_produksi.dart';
import '../../core/jadwal_tentatif.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/indopack_bento_kit.dart';

class GanttProduksiScreen extends StatelessWidget {
  const GanttProduksiScreen({super.key});

  static const _pxJam = 64.0, _tinggiLajur = 72.0, _lebarLabel = 84.0;

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final repo = gk.repo, profil = gk.db.store.companyProfile;
        final h = repo.susunJadwal([...repo.getActiveProductionTasks(), ...repo.tugasTentatif()], profil);
        final a = h.aturan;
        final mesin = repo.mesinAktif(profil);
        final lajur = mesin.length > 1 ? [for (final m in mesin) m.nama] : <String?>[null];
        final hari = <LocalDate>[];
        for (var i = 0; hari.length < 6 && i < 21; i++) {
          final d = LocalDate.now().plusDays(i);
          if (JadwalProduksi.kapasitas(d, a) > 0) hari.add(d);
        }
        final span = a.jamKerjaPerHari + a.istirahatLama;
        final lebarHari = span * _pxJam;
        Color warna(String label, bool proses, bool tentatif) => tentatif
            ? const Color(0xFF94A3B8).withValues(alpha: 0.55)
            : proses
                ? GK.sky
                : switch (label) {
                    'Telat' => GK.red,
                    'Urgent' => GK.amberMid,
                    _ => GK.ok,
                  };
        return GkPage(
          title: 'Jadwal per mesin',
          subtitle: '${hari.length} hari kerja · ketuk tugas untuk kunci slot atau urgent',
          back: true,
          children: [
            IndoPackHeroCutoutCard(
              title: 'Kapasitas Mesin & Lead Time',
              heroValue: '${lajur.length} Mesin',
              subtitle: '${hari.length} hari kerja · ${h.tugas.length} tugas terjadwal',
              trendLabel: h.tugas.any((t) => t.rencana.telat) ? 'Ada Telat' : 'On Schedule',
              metrics: [
                (label: 'Mesin', value: '${lajur.length}'),
                (label: 'Terjadwal', value: '${h.tugas.length}'),
                (label: 'Telat', value: '${h.tugas.where((t) => t.rencana.telat).length}'),
              ],
            ),
            gap14,
            Wrap(spacing: 12, runSpacing: 6, children: [
              for (final (l, c) in [
                ('Dikerjakan', GK.sky),
                ('Telat', GK.red),
                ('Urgent', GK.amberMid),
                ('Sesuai jadwal', GK.ok),
                ('Tentatif (belum DP)', const Color(0xFF94A3B8)),
              ])
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 4),
                  Text(l, style: tSmall),
                ]),
            ]),
            gap10,
            GkCard(
              padding: const EdgeInsets.all(10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const SizedBox(width: _lebarLabel),
                    for (final d in hari)
                      SizedBox(
                        width: lebarHari,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 6),
                          child: Text('${hariPanjang[d.weekday - 1]}, ${tglPendek(d.toDateTime())}', style: tB),
                        ),
                      ),
                  ]),
                  Row(children: [
                    const SizedBox(width: _lebarLabel),
                    for (final _ in hari)
                      SizedBox(
                        width: lebarHari,
                        height: 18,
                        child: Stack(children: [
                          for (var j = 0; j < span.ceil(); j++)
                            Positioned(
                              left: j * _pxJam + 2,
                              child: Text((a.jamMulai + j).floor().toString().padLeft(2, '0'), style: TextStyle(fontSize: 10, color: GK.hint)),
                            ),
                        ]),
                      ),
                  ]),
                  for (final nama in lajur)
                    Row(children: [
                      SizedBox(width: _lebarLabel, child: Text(nama ?? 'Mesin', style: tSmall, maxLines: 2)),
                      for (final d in hari)
                        Container(
                          width: lebarHari,
                          height: _tinggiLajur,
                          decoration: BoxDecoration(border: Border(left: BorderSide(color: GK.line), bottom: BorderSide(color: GK.line))),
                          child: Stack(clipBehavior: Clip.hardEdge, children: [
                            for (final j in h.tugas.where((x) => x.mesin == nama))
                              for (final s in j.rencana.segmen.where((s) => s.tanggal == d))
                                Positioned(
                                  left: ((s.mulai.hour + s.mulai.minute / 60) - a.jamMulai) * _pxJam + 1,
                                  width: (s.selesai.difference(s.mulai).inMinutes / 60 * _pxJam - 2).clamp(6, lebarHari),
                                  top: 6,
                                  bottom: 6,
                                  child: Builder(builder: (context) {
                                    final isTentatif = j.task.tentatif ||
                                        j.task.status == 'TENTATIF' ||
                                        j.task.id.startsWith('TENTATIF-');
                                    return Tooltip(
                                      message: '${isTentatif ? '[Tentatif - Belum DP] ' : ''}${j.task.nomorTask} · ${j.task.namaBarang} × ${angka(j.task.qtyTarget)}',
                                      child: Material(
                                        color: warna(repo.labelUrgensi(j, a), j.task.status.toLowerCase() == 'proses', isTentatif),
                                        borderRadius: BorderRadius.circular(8),
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: () {
                                            if (isTentatif) {
                                              final invId = RegExp(r'^TENTATIF-([^-]+)').firstMatch(j.task.id)?.group(1);
                                              if (invId != null) bukaRute(context, 'invoice:$invId');
                                            } else {
                                              bukaRute(context, 'tugas:${j.task.id}');
                                            }
                                          },
                                          // Potongan pendek (akhir jam kerja) terlalu sempit untuk teks; detail ada di tooltip dan saat diketuk.
                                          child: s.selesai.difference(s.mulai).inMinutes / 60 * _pxJam < 76 ? null : Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                            child: Text(
                                              '${j.task.namaBarang}\n${angka(j.task.qtyTarget)}${isTentatif ? ' (Tentatif)' : (j.rencana.dikunci ? ' · kunci' : '')}',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, height: 1.2),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                          ]),
                        ),
                    ]),
                ]),
              ),
            ),
            gap10,
            Note('Jam kerja mulai ${desimal(a.jamMulai)}.00 · ${desimal(a.jamKerjaPerHari)} jam/hari. Geser ke kanan untuk hari berikutnya.'),
          ],
        );
      });
}
