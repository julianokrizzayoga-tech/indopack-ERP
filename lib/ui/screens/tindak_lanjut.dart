// Layar Tindak lanjut: antrean penagihan bertingkat dan tugas per peran (Odoo: Payment Follow-up + Activities).
import 'package:flutter/material.dart';

import '../../core/pesan_wa.dart';
import '../../core/tindak_lanjut.dart';
import '../app.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/stitch_exact_components.dart';
import '../../core/template_chat.dart';
import 'kontak.dart' show bukaWa;
import 'order_sheets.dart' show pilihTanggal;

enum _Tab { tagih, tugas }

String get _peranSaya => gk.isOwner ? peranOwner : (gk.isOperator ? peranOperator : peranAdmin);

class TindakLanjutScreen extends StatefulWidget {
  const TindakLanjutScreen({super.key});

  @override
  State<TindakLanjutScreen> createState() => _TindakLanjutScreenState();
}

class _TindakLanjutScreenState extends State<TindakLanjutScreen> {
  // Operator tidak mengurus tagihan.
  late _Tab _tab = gk.isOperator ? _Tab.tugas : _Tab.tagih;

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final antrean = gk.isOperator ? const <ItemTagih>[] : gk.repo.antreanTagih();
        final tugas = gk.repo.tugasTerbuka(_peranSaya);
        return GkPage(
          title: 'Tindak lanjut',
          subtitle: 'Tagihan dan tugas yang perlu dikerjakan',
          back: true,
          children: [
            // Stitch 59: Kartu Obsidian Tindak Lanjut & Tagihan
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF18181B),
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [BoxShadow(color: Color(0x1E000000), blurRadius: 16, offset: Offset(0, 6))],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          gk.isOperator ? '${tugas.length} Tugas Operasional' : '${antrean.length} Tagihan Jatuh Tempo',
                          style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.72)),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            gk.isOperator ? '${tugas.length} Tugas' : rp(antrean.fold(0.0, (a, x) => a + x.sisa)),
                            style: const TextStyle(fontFamily: GK.font, fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white, fontFeatures: [FontFeature.tabularFigures()]),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: antrean.any((x) => x.info.eskalasi) ? const Color(0xFF7F1D1D) : const Color(0xFF064E3B),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          antrean.any((x) => x.info.eskalasi) ? '${antrean.where((x) => x.info.eskalasi).length} Eskalasi' : 'Terkendali',
                          style: const TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFFA7F3D0)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('${tugas.length} Tugas Terbuka', style: TextStyle(fontFamily: GK.font, fontSize: 11, color: Colors.white.withValues(alpha: 0.7))),
                    ],
                  ),
                ],
              ),
            ),
            gap14,
            if (!gk.isOperator) ...[
              StitchSegmentedPill<_Tab>(
                items: [(_Tab.tagih, 'Penagihan · ${antrean.length}'), (_Tab.tugas, 'Tugas · ${tugas.length}')],
                value: _tab,
                onChanged: (t) => setState(() => _tab = t),
              ),
              gap14,
            ],
            if (_tab == _Tab.tagih) ..._daftarTagih(context, antrean) else ..._daftarTugas(context, tugas),
          ],
        );
      });

  List<Widget> _daftarTagih(BuildContext context, List<ItemTagih> antrean) {
    final rek = gk.rekening.utama;
    return [
      const StitchInfoBanner(text: 'Muncul otomatis: H-1 pengingat, H+3 lewat tempo, H+7 tagihan tegas, H+14 eskalasi ke Owner. Sudah lunas = hilang sendiri.'),
      const SizedBox(height: 10),
      if (antrean.isEmpty) const StitchInfoBanner(text: 'Tidak ada tagihan yang perlu diingatkan hari ini.'),
      for (final x in antrean) ...[
        Builder(builder: (context) {
          final nama = namaCustomer(x.invoice.customerId);
          final preview = PengingatTagihan.pesanTingkat(
            x.tingkat,
            nama,
            'pesanan ${x.invoice.nomorInvoice}',
            x.sisa,
            x.jatuhTempo,
            x.telatHari,
            isoTgl(DateTime.now()),
            rek == null || rek.nomorRekening.isEmpty ? null : RekeningWa(rek.nama, rek.nomorRekening, rek.atasNama),
            gk.repo.templateChatTersimpan,
          );
          final urgensiBg = x.tingkat >= 2 ? const Color(0xFFFEE2E2) : const Color(0xFFFEF3C7);
          final urgensiFg = x.tingkat >= 2 ? GK.redDeep : const Color(0xFF92400E);
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: GK.line),
              boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 12, offset: Offset(0, 3))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Monogram(nama, tone: x.tingkat >= 2 ? Tone.red : Tone.amber, small: true),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(nama, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text(
                            '${x.invoice.nomorInvoice} · ${rp(x.sisa)}',
                            style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w600, color: GK.muted),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: urgensiBg, borderRadius: BorderRadius.circular(999)),
                      child: Text(x.info.label, style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: urgensiFg)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFBBF7D0)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.chat_bubble_outline_rounded, size: 14, color: Color(0xFF15803D)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '"${preview.replaceAll('\n', ' ')}"',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: GK.font, fontSize: 11.5, fontStyle: FontStyle.italic, color: Color(0xFF065F46)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: StitchHeaderCtaPill(
                        label: 'Kirim WA Sekarang',
                        icon: Icons.send_rounded,
                        color: const Color(0xFF065F46),
                        onTap: () => _tagihSheet(context, x),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GkButton('Detail', kind: BtnKind.outline, small: true, onTap: () => _tagihSheet(context, x)),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    ];
  }

  List<Widget> _daftarTugas(BuildContext context, List<AktivitasEntity> tugas) => [
        GkButton('Tambah tugas', icon: Icons.add_rounded, kind: BtnKind.outline, wide: true, onTap: () => tugasSheet(context)),
        const SizedBox(height: 10),
        if (tugas.isEmpty) const StitchInfoBanner(text: 'Tidak ada tugas terbuka saat ini.'),
        if (tugas.isNotEmpty)
          StitchCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(children: [
              for (final (i, a) in tugas.indexed) ...[
                if (i > 0) Divider(height: 1, color: GK.line),
                _TileTugas(a),
              ],
            ]),
          ),
      ];
}

/// Kirim pengingat tingkat ini lewat WA (admin menekan kirim), lalu tercatat.
Future<void> _tagihSheet(BuildContext context, ItemTagih x) {
  final c = gk.db.store.customers[x.invoice.customerId];
  final rek = gk.rekening.utama;
  final teks = PengingatTagihan.pesanTingkat(
    x.tingkat,
    c?.namaCustomer ?? namaCustomer(x.invoice.customerId),
    'pesanan ${x.invoice.nomorInvoice}',
    x.sisa,
    x.jatuhTempo,
    x.telatHari,
    isoTgl(DateTime.now()),
    rek == null || rek.nomorRekening.isEmpty ? null : RekeningWa(rek.nama, rek.nomorRekening, rek.atasNama),
    gk.repo.templateChatTersimpan,
  );
  final bolehCatat = !x.info.eskalasi || gk.isOwner;
  Future<void> catat(BuildContext ctx, String? catatan) async {
    final ok = await gk.act(ctx, (r) async {
      await r.catatTagih(x, oleh: gk.email, owner: gk.isOwner, catatan: catatan);
      return true;
    }, done: 'Penagihan dicatat');
    if (ok == true && ctx.mounted) Navigator.pop(ctx);
  }

  return showGkSheet<void>(
    context,
    title: x.info.label,
    trailing: Text(x.invoice.nomorInvoice, style: tSmall),
    builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (x.info.eskalasi) ...[
        GkBanner(
            icon: Icons.priority_high_rounded,
            soft: Soft.red,
            text: gk.isOwner ? 'Sudah lewat ${x.telatHari} hari. Putuskan: hubungi langsung, atur cicilan, atau tahan pesanan baru.' : 'Sudah lewat ${x.telatHari} hari. Keputusan ada di Owner.'),
        gap10,
      ],
      GkCard(child: Text(teks, style: const TextStyle(fontSize: 13.5, height: 1.45))),
      const SizedBox(height: 16),
      if (bolehCatat) ...[
        GkButton('Kirim WA & catat', icon: Icons.chat_outlined, wide: true, onTap: () async {
          await bukaWa(ctx, c?.phone, teks);
          if (ctx.mounted) await catat(ctx, null);
        }),
        gap10,
        GkButton('Catat saja (sudah ditelepon)', kind: BtnKind.text, wide: true, onTap: () => catat(ctx, 'Ditangani tanpa WA')),
      ],
      GkButton('Buka pesanan', kind: BtnKind.text, wide: true, onTap: () {
        Navigator.pop(ctx);
        bukaRute(context, 'order:${x.invoice.id}');
      }),
    ]),
  );
}

/// Buat tugas baru, opsional menempel ke invoice/customer.
Future<void> tugasSheet(BuildContext context, {String? refTipe, String? refId, String? judulAwal}) {
  final judul = TextEditingController(text: judulAwal);
  final catatan = TextEditingController();
  var tenggat = isoTgl(DateTime.now().add(const Duration(days: 1)));
  var peran = gk.isOperator ? peranOperator : peranAdmin;
  return showGkSheet<void>(
    context,
    title: 'Tugas baru',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkField(label: 'Yang harus dikerjakan', controller: judul, white: true, autofocus: true),
          gap10,
          GkField(label: 'Catatan (opsional)', controller: catatan, white: true),
          gap10,
          GkTile(
            title: 'Tenggat',
            trailing: Text(tglDari(tenggat), style: tB),
            onTap: () async {
              final t = await pilihTanggal(ctx, tenggat);
              if (t != null) set(() => tenggat = t);
            },
          ),
          gap10,
          Text('Untuk', style: tSmall),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            for (final (kode, nama) in const [(peranAdmin, 'Admin'), (peranOwner, 'Owner'), (peranOperator, 'Operator')])
              ChoiceTag(nama, selected: peran == kode, onTap: () => set(() => peran = kode)),
          ]),
          const SizedBox(height: 16),
          GkButton('Simpan tugas', wide: true, onTap: () async {
            final now = DateTime.now().millisecondsSinceEpoch;
            final ok = await gk.act(ctx, (r) async {
              await r.simpanTugas(AktivitasEntity(
                id: 'TGS-$now',
                judul: judul.text.trim(),
                tenggat: tenggat,
                catatan: catatan.text.trim().isEmpty ? null : catatan.text.trim(),
                peran: peran,
                refTipe: refTipe,
                refId: refId,
                dibuatOleh: gk.email,
                createdAt: now,
              ));
              return true;
            }, done: 'Tugas disimpan');
            if (ok == true && ctx.mounted) Navigator.pop(ctx);
          }),
        ])),
  );
}

class _TileTugas extends StatelessWidget {
  const _TileTugas(this.a);
  final AktivitasEntity a;

  @override
  Widget build(BuildContext context) {
    final hari = isoTgl(DateTime.now());
    final lewat = a.tenggat.compareTo(hari) < 0, kini = a.tenggat == hari;
    return GkTile(
      leading: IconButton(
        tooltip: 'Tandai selesai',
        icon: Icon(Icons.radio_button_unchecked_rounded, color: GK.muted),
        onPressed: () => gk.act(context, (r) => r.selesaikanTugas(a.id, oleh: gk.email), done: 'Tugas selesai'),
      ),
      title: a.judul,
      sub: [tglDari(a.tenggat), if (gk.isOwner) a.peran.toLowerCase(), if ((a.catatan ?? '').isNotEmpty) a.catatan!].join(' · '),
      trailing: lewat ? const Pill('Lewat', soft: Soft.red) : (kini ? const Pill('Hari ini', soft: Soft.amber) : null),
      onTap: a.refTipe == refInvoice && a.refId != null ? () => bukaRute(context, 'order:${a.refId}') : null,
    );
  }
}

/// Bagian "Tindak lanjut" di detail pesanan/customer: tugas terbuka dan riwayat penagihan.
class TugasSection extends StatelessWidget {
  const TugasSection({super.key, required this.refTipe, required this.refId});
  final String refTipe, refId;

  @override
  Widget build(BuildContext context) {
    final l = gk.repo.aktivitasDari(refTipe, refId);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader('Tindak lanjut', action: 'Tugas', onAction: () => tugasSheet(context, refTipe: refTipe, refId: refId)),
      if (l.isEmpty) GkCard(child: Text('Belum ada tugas atau penagihan.', style: tMuted)),
      if (l.isNotEmpty)
        GkList(children: [
          for (final a in l)
            if (a.selesai)
              GkTile(
                leading: const IconBox(Icons.check_rounded, soft: Soft.ok),
                title: a.judul,
                sub: [tglDari(a.selesaiPada ?? a.tenggat), if ((a.catatan ?? '').isNotEmpty) a.catatan!].join(' · '),
              )
            else
              _TileTugas(a),
        ]),
    ]);
  }
}
