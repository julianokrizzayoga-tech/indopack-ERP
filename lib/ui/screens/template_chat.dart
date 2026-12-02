// Pengaturan template chat WhatsApp.
import 'package:flutter/material.dart';

import '../../core/template_chat.dart';
import '../app.dart';
import '../kit.dart';
import '../widgets.dart';
import '../widgets/indopack_bento_kit.dart';

class TemplateChatScreen extends StatelessWidget {
  const TemplateChatScreen({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final tersimpan = gk.repo.templateChatTersimpan;
        return GkPage(
          title: 'Template chat',
          subtitle: 'Teks WhatsApp ke customer dan supplier',
          back: true,
          children: [
            IndoPackHeroCutoutCard(
              title: 'Template WhatsApp & PDF',
              heroValue: '${daftarTemplateChat.length} Template',
              subtitle: '${tersimpan.length} sudah dikustomisasi · Teks pesan otomatis',
              trendLabel: tersimpan.isNotEmpty ? 'Custom Aktif' : 'Bawaan',
              metrics: [
                (label: 'Total', value: '${daftarTemplateChat.length}'),
                (label: 'Custom', value: '${tersimpan.length}'),
                (label: 'Bawaan', value: '${daftarTemplateChat.length - tersimpan.length}'),
              ],
            ),
            gap14,
            GkList(children: [
              for (final t in daftarTemplateChat)
                GkTile(
                  title: t.judul,
                  sub: tersimpan.containsKey(t.id) ? 'Sudah diubah' : 'Teks bawaan',
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _UbahTemplate(t))),
                ),
            ]),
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
        back: true,
        bottom: StickyBar(children: [GkButton('Simpan', icon: Icons.check_rounded, wide: true, busy: _busy, onTap: _simpan)]),
        children: [
          GkField(label: 'Isi chat', controller: _teks, lines: 10),
          gap10,
          const Note('Kosongkan lalu simpan untuk kembali ke teks bawaan.'),
          const SectionHeader('Kolom yang bisa dipakai'),
          GkCard(
            child: Column(children: [
              for (final e in widget.t.kolom.entries) KV('{${e.key}}', e.value),
            ]),
          ),
        ],
      );
}
