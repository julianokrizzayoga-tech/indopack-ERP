// Pengaturan template chat WhatsApp.
import 'package:flutter/material.dart';

import '../../core/template_chat.dart';
import '../app.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/stitch_exact_components.dart';

class TemplateChatScreen extends StatelessWidget {
  const TemplateChatScreen({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final tersimpan = gk.repo.templateChatTersimpan;
        final contoh = daftarTemplateChat.first;
        return GkPage(
          title: 'Template WA & Kop PDF',
          subtitle: 'Otomasi Pesan & Identitas Dokumen Resmi',
          back: true,
          children: [
            // Stitch 83: 2-tab switch Template WhatsApp | Kop & Stempel PDF
            StitchSegmentedPill<int>(
              value: 0,
              items: const [
                (0, 'Template WhatsApp'),
                (1, 'Kop & Stempel PDF'),
              ],
              onChanged: (v) {
                if (v == 1) bukaRute(context, 'profil_usaha');
              },
            ),
            const SizedBox(height: 12),
            // Stitch 83: Variabel Otomatis preview card
            GkCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Variabel Otomatis (${daftarTemplateChat.length} Template)', style: const TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(999)),
                        child: Text('${tersimpan.length} Custom', style: const TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final v in const ['{nama}', '{nomor}', '{sisa}', '{jatuh_tempo}', '{rekening}'])
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFFBFDBFE))),
                          child: Text(v, style: const TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF1E40AF))),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFF0FDF4), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFBBF7D0))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Contoh: ${contoh.judul}', style: const TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                        const SizedBox(height: 3),
                        Text(
                          tersimpan[contoh.id] ?? contoh.bawaan,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: GK.font, fontSize: 11.5, color: Color(0xFF065F46)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            StitchCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(children: [
                for (final (i, t) in daftarTemplateChat.indexed) ...[
                  if (i > 0) Divider(height: 1, color: GK.line),
                  GkTile(
                    title: t.judul,
                    sub: tersimpan.containsKey(t.id) ? 'Sudah diubah · custom' : 'Teks bawaan',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (tersimpan.containsKey(t.id))
                          const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Pill('Custom', soft: Soft.ok),
                          ),
                        Icon(Icons.chevron_right_rounded, color: GK.muted),
                      ],
                    ),
                    onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _UbahTemplate(t))),
                  ),
                ],
              ]),
            ),
          ],
        );
      });
}

class _UbahTemplate extends StatefulWidget {
  const _UbahTemplate(this.t);
  final TemplateChat t;

  @override
  State<_UbahTemplate> createState() => _UbahTemplateState();
}

class _UbahTemplateState extends State<_UbahTemplate> {
  late final _teks = TextEditingController(text: gk.repo.templateChatTersimpan[widget.t.id] ?? widget.t.bawaan);
  bool _busy = false;

  @override
  void dispose() {
    _teks.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    setState(() => _busy = true);
    final ok = await gk.act(context, (r) async {
      await r.simpanTemplateChat(widget.t.id, _teks.text);
      return true;
    }, done: 'Template disimpan');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok == true) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => GkPage(
        title: widget.t.judul,
        subtitle: 'Editor Template WhatsApp',
        back: true,
        bottom: StitchBottomCta(label: 'Simpan Perubahan Template', icon: Icons.check_rounded, busy: _busy, onTap: _simpan),
        children: [
          StitchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GkField(label: 'Isi Pesan Template', controller: _teks, lines: 8),
                const SizedBox(height: 10),
                const StitchInfoBanner(text: 'Kosongkan lalu simpan untuk kembali ke teks bawaan.'),
              ],
            ),
          ),
          const StitchSectionHeader('Variabel yang bisa dipakai'),
          StitchCard(
            child: Column(children: [
              for (final e in widget.t.kolom.entries) KV('{${e.key}}', e.value),
            ]),
          ),
        ],
      );
}
