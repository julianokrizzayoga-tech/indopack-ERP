// Aturan otomatis mutasi bank (Odoo: Reconciliation Models): kelola aturan dan catat semua mutasi yang cocok.
import 'package:flutter/material.dart';

import '../../core/aturan_mutasi.dart';
import '../../core/entities.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import 'uang.dart' show pilihKategoriKas;

/// Daftar aturan: tambah, ubah, hapus.
Future<void> aturanMutasiSheet(BuildContext context) => showGkSheet<void>(
      context,
      title: 'Aturan otomatis mutasi',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final daftar = gk.repo.aturanMutasi;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Keterangan bank yang berisi kata kunci langsung mendapat kategori, dan bisa dicatat sekaligus.', style: tSmall),
          gap10,
          if (daftar.isEmpty) GkCard(child: Text('Belum ada aturan. Contoh: PLN → Listrik.', style: tMuted)),
          if (daftar.isNotEmpty)
            for (final a in daftar) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: GK.line),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    await ubahAturanSheet(ctx, lama: a);
                    set(() {});
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: a.masuk ? const Color(0xFFD1FAE5) : const Color(0xFFDBEAFE),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'Mengandung "${a.kata}"',
                                style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w800, color: a.masuk ? const Color(0xFF065F46) : const Color(0xFF1E40AF)),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(Icons.arrow_forward_rounded, size: 14, color: GK.muted),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(a.kategori, style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w800, color: GK.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                            Icon(Icons.chevron_right_rounded, size: 18, color: GK.hint),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${a.masuk ? 'Uang masuk' : 'Uang keluar'}${a.keterangan.isEmpty ? '' : ' · ${a.keterangan}'}',
                          style: tSmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          gap10,
          GkButton('Tambah aturan', icon: Icons.add_rounded, kind: BtnKind.outline, wide: true, onTap: () async {
            await ubahAturanSheet(ctx);
            set(() {});
          }),
        ]);
      }),
    );

/// Form satu aturan. Nilai awal dipakai saat membuat aturan dari baris mutasi.
Future<void> ubahAturanSheet(BuildContext context, {AturanMutasi? lama, String? kataAwal, bool masukAwal = false, String? kategoriAwal}) {
  final kata = TextEditingController(text: lama?.kata ?? kataAwal);
  final ket = TextEditingController(text: lama?.keterangan);
  var masuk = lama?.masuk ?? masukAwal;
  var kategori = lama?.kategori ?? kategoriAwal;

  Future<void> simpan(BuildContext ctx, List<AturanMutasi> daftar) async {
    final ok = await gk.act(ctx, (r) async {
      await r.simpanAturanMutasi(daftar);
      return true;
    }, done: 'Aturan disimpan');
    if (ok == true && ctx.mounted) Navigator.pop(ctx);
  }

  List<AturanMutasi> tanpaLama() => [
        for (final a in gk.repo.aturanMutasi)
          if (lama == null || a.kata != lama.kata || a.masuk != lama.masuk) a
      ];

  return showGkSheet<void>(
    context,
    title: lama == null ? 'Aturan baru' : 'Ubah aturan',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkField(label: 'Kata kunci di keterangan bank, mis. PLN', controller: kata, white: true),
          gap10,
          Wrap(spacing: 6, children: [
            ChoiceTag('Uang keluar', selected: !masuk, onTap: () => set(() => masuk = false)),
            ChoiceTag('Uang masuk', selected: masuk, onTap: () => set(() => masuk = true)),
          ]),
          gap10,
          ChoiceTag(kategori ?? 'Pilih kategori', selected: kategori != null, icon: Icons.sell_outlined, onTap: () async {
            final k = await pilihKategoriKas(ctx, masuk, kategori);
            if (k != null) set(() => kategori = k);
          }),
          gap10,
          GkField(label: 'Keterangan di kas (opsional, kosong = dari bank)', controller: ket, white: true),
          const SizedBox(height: 16),
          GkButton('Simpan aturan', wide: true, onTap: () {
            if (kategori == null) return toast(ctx, 'Pilih kategori dulu.');
            simpan(ctx, [...tanpaLama(), AturanMutasi(kata: kata.text.trim(), masuk: masuk, kategori: kategori!, keterangan: ket.text.trim())]);
          }),
          if (lama != null) GkButton('Hapus aturan', kind: BtnKind.text, icon: Icons.delete_outline_rounded, wide: true, onTap: () => simpan(ctx, tanpaLama())),
        ])),
  );
}

/// Kartu di atas daftar mutasi: berapa yang cocok aturan, per kategori, dan tombol catat semua.
class KartuAturanSiap extends StatelessWidget {
  const KartuAturanSiap({super.key, required this.belum, this.rekening});
  final List<BankMutationEntity> belum;
  final String? rekening;

  @override
  Widget build(BuildContext context) {
    final siap = gk.repo.mutasiSiapAturan(belum);
    if (siap.isEmpty) return const SizedBox.shrink();
    final total = siap.fold(0.0, (a, x) => a + x.mutasi.nominal);
    final perKategori = <String, int>{};
    for (final x in siap) {
      perKategori[x.aturan.kategori] = (perKategori[x.aturan.kategori] ?? 0) + 1;
    }
    final rincian = perKategori.entries.map((e) => '${e.key} ${e.value}').join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GkCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${siap.length} mutasi cocok aturan · ${rp(total)}', style: tB),
          const SizedBox(height: 2),
          Text(rincian, style: tSmall),
          gap10,
          GkButton('Catat semua yang cocok', icon: Icons.done_all_rounded, wide: true, onTap: () async {
            final ya = await confirmDialog(context, title: 'Catat ${siap.length} mutasi ke buku kas?', message: rincian, yes: 'Catat', icon: Icons.done_all_rounded);
            if (ya && context.mounted) {
              await gk.act(context, (r) => r.catatMutasiSesuaiAturan(belum, rekeningBawaan: rekening), done: '${siap.length} transaksi dicatat ke buku kas');
            }
          }),
        ]),
      ),
    );
  }
}
