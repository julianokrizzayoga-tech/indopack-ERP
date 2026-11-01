// Kemas surat jalan (Odoo: Put in Pack): usulan otomatis bisa diubah admin, mis. gabung beberapa dus jadi satu supaya hemat.
// Hasilnya dipakai label, rekap koli, cek tarif, dan order ekspedisi.
import 'package:flutter/material.dart';

import '../../core/entities.dart';
import '../../core/kemas.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import 'ongkir_sheet.dart' show KendaraanMuat;

double _d(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;

Future<void> kemasSheet(BuildContext context, SuratJalanEntity sj) async {
  final otomatis = koliDariBarang(gk.repo.kardusPesanan(sj.invoiceId, qtyPerBaris: sj.rincian), ditimbang: gk.repo.kodeDitimbang());
  var koli = [...gk.repo.koliSj(sj)];
  final aturan = gk.repo.aturanUntukEkspedisi(sj.ekspedisi);
  final pilih = <int>{};
  await showGkSheet<void>(
    context,
    title: 'Kemas ${sj.nomorSuratJalan}',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final tagih = tagihTotal(koli, aturan), tagihOto = tagihTotal(otomatis, aturan);
      final kg = koli.fold(0.0, (a, k) => a + k.kg), m3 = koli.fold(0.0, (a, k) => a + volumeKoli(k)) / 1e6;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Usulan otomatis: ${otomatis.length} koli · ditagih $tagihOto kg (÷${aturan.pembagi})', style: tSmall),
        gap10,
        KV('Hasil kemas', '${koli.length} koli · ${desimal(double.parse(kg.toStringAsFixed(2)))} kg · ditagih $tagih kg', strong: true,
            color: tagih < tagihOto ? GK.ok : null),
        if (tagih < tagihOto) Text('Hemat ${tagihOto - tagih} kg berat ditagih dibanding usulan', style: TextStyle(color: GK.ok, fontWeight: FontWeight.w700)),
        if (tagih > tagihOto) Text('Lebih berat ${tagih - tagihOto} kg dari usulan', style: TextStyle(color: GK.red)),
        gap10,
        KendaraanMuat(kg, m3),
        gap10,
        Text('Centang koli yang mau digabung, atau ketuk untuk ubah.', style: tSmall),
        GkList(children: [
          for (var i = 0; i < koli.length; i++)
            GkTile(
              leading: Checkbox(value: pilih.contains(i), onChanged: (v) => set(() => v == true ? pilih.add(i) : pilih.remove(i))),
              title: 'Koli ${i + 1} · ${koli[i].isi}',
              sub: '${ukuranKoli(koli[i])} · ${desimal(double.parse(koli[i].kg.toStringAsFixed(2)))} kg · ditagih ${tagihKoli(koli[i], aturan)} kg',
              onTap: () async {
                final r = await _ubahKoli(ctx, koli[i]);
                if (r == null) return;
                set(() {
                  r.hapus ? koli.removeAt(i) : koli[i] = r.koli!;
                  pilih.clear();
                });
              },
            ),
        ]),
        gap10,
        Wrap(spacing: 8, runSpacing: 8, children: [
          GkButton('Gabung ${pilih.length} koli jadi 1 dus', icon: Icons.merge_rounded, kind: BtnKind.tonal, small: true,
              onTap: pilih.length < 2
                  ? null
                  : () async {
                      final dipilih = [for (final i in (pilih.toList()..sort())) koli[i]];
                      final g = await _gabung(ctx, dipilih, aturan);
                      if (g == null) return;
                      set(() {
                        final awal = pilih.reduce((a, b) => a < b ? a : b);
                        final sisa = [for (var i = 0; i < koli.length; i++) if (!pilih.contains(i)) koli[i]];
                        sisa.insert(awal.clamp(0, sisa.length), g);
                        koli = sisa;
                        pilih.clear();
                      });
                    }),
          GkButton('Tambah koli', icon: Icons.add_rounded, kind: BtnKind.text, small: true, onTap: () async {
            final r = await _ubahKoli(ctx, null);
            if (r?.koli != null) set(() => koli.add(r!.koli!));
          }),
          GkButton('Kembalikan usulan', icon: Icons.restart_alt_rounded, kind: BtnKind.text, small: true, onTap: () => set(() {
                koli = [...otomatis];
                pilih.clear();
              })),
        ]),
        const SizedBox(height: 16),
        GkButton('Simpan kemas', wide: true, onTap: () async {
          final sama = tulisKoli(koli) == tulisKoli(otomatis);
          final ok = await gk.act(ctx, (r) async {
            await r.simpanKemasSj(sj.id, sama ? null : koli);
            return true;
          }, done: sama ? 'Memakai usulan otomatis' : 'Kemas disimpan · ${koli.length} koli');
          if (ok == true && ctx.mounted) Navigator.pop(ctx);
        }),
      ]);
    }),
  );
}

/// Pilih dus untuk gabungan: kemasan yang ada, dus terbesar yang dipilih, atau ukuran manual.
Future<KoliKirim?> _gabung(BuildContext context, List<KoliKirim> dipilih, AturanEkspedisi aturan) {
  final terbesar = dipilih.reduce((a, b) => volumeKoli(b) > volumeKoli(a) ? b : a);
  // (label, P, L, T, berat kosong, berat maks; 0 = tanpa batas)
  final opsi = <(String, double, double, double, double, double)>[
    ('Dus terbesar yang dipilih (${ukuranKoli(terbesar)})', terbesar.p, terbesar.l, terbesar.t, terbesar.kosong, 0),
    for (final k in gk.repo.kemasan())
      ('${k.nama} (${k.p.round()}x${k.l.round()}x${k.t.round()}${k.maxKg > 0 ? ', maks ${desimal(k.maxKg)} kg' : ''})', k.p, k.l, k.t, k.kosong, k.maxKg),
  ];
  var i = 0;
  final p = TextEditingController(), l = TextEditingController(), t = TextEditingController(), kosong = TextEditingController(), maks = TextEditingController();
  return showGkSheet<KoliKirim>(
    context,
    title: 'Gabung ${dipilih.length} koli',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final manual = i == opsi.length;
      final (_, op, ol, ot, ok, om) = manual ? ('', _d(p), _d(l), _d(t), _d(kosong), _d(maks)) : opsi[i];
      final hasil = op * ol * ot > 0 ? gabungKoli(dipilih, p: op, l: ol, t: ot, kosongBaru: ok) : null;
      // Odoo: package type max weight. Dus kelebihan beban bisa jebol: gabung ditolak.
      final kelebihan = hasil != null && om > 0 && hasil.kg > om;
      final sebelum = tagihTotal(dipilih, aturan);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Pastikan isinya memang muat di dus yang dipilih.', style: tSmall),
        gap10,
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (var j = 0; j < opsi.length; j++) ChoiceTag(opsi[j].$1, selected: i == j, onTap: () => set(() => i = j)),
          ChoiceTag('Ukuran lain', selected: manual, onTap: () => set(() => i = opsi.length)),
        ]),
        if (manual) ...[
          gap10,
          Row(children: [
            Expanded(child: GkField(label: 'P (cm)', controller: p, keyboard: TextInputType.number, white: true, onChanged: (_) => set(() {}))),
            const SizedBox(width: 6),
            Expanded(child: GkField(label: 'L (cm)', controller: l, keyboard: TextInputType.number, white: true, onChanged: (_) => set(() {}))),
            const SizedBox(width: 6),
            Expanded(child: GkField(label: 'T (cm)', controller: t, keyboard: TextInputType.number, white: true, onChanged: (_) => set(() {}))),
          ]),
          gap10,
          GkField(label: 'Berat dus kosong (kg)', controller: kosong, keyboard: TextInputType.number, white: true, onChanged: (_) => set(() {})),
          gap10,
          GkField(label: 'Berat maksimal dus (kg, opsional)', controller: maks, keyboard: TextInputType.number, white: true, onChanged: (_) => set(() {})),
        ],
        if (hasil != null) ...[
          gap10,
          KV('Sebelum', '${dipilih.length} koli · ditagih $sebelum kg'),
          KV('Sesudah', '1 koli · ${desimal(double.parse(hasil.kg.toStringAsFixed(2)))} kg · ditagih ${tagihKoli(hasil, aturan)} kg', strong: true,
              color: tagihKoli(hasil, aturan) < sebelum ? GK.ok : null),
        ],
        if (kelebihan) ...[
          gap10,
          GkBanner(icon: Icons.warning_amber_rounded, soft: Soft.red, text: 'Melebihi berat maksimal dus ${desimal(om)} kg. Pilih dus lain atau pisahkan.'),
        ],
        const SizedBox(height: 16),
        GkButton('Gabung', wide: true, onTap: hasil == null || kelebihan ? null : () => Navigator.pop(ctx, hasil)),
      ]);
    }),
  );
}

/// Ubah / tambah satu koli; hasil hapus = koli dibuang.
Future<({KoliKirim? koli, bool hapus})?> _ubahKoli(BuildContext context, KoliKirim? lama) {
  String isi(double v) => v > 0 ? desimal(double.parse(v.toStringAsFixed(2))) : '';
  final nama = TextEditingController(text: lama?.isi);
  final p = TextEditingController(text: isi(lama?.p ?? 0)), l = TextEditingController(text: isi(lama?.l ?? 0)), t = TextEditingController(text: isi(lama?.t ?? 0));
  final kg = TextEditingController(text: isi(lama?.kg ?? 0));
  return showGkSheet<({KoliKirim? koli, bool hapus})>(
    context,
    title: lama == null ? 'Tambah koli' : 'Ubah koli',
    builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      GkField(label: 'Isi', controller: nama, white: true),
      gap10,
      Row(children: [
        Expanded(child: GkField(label: 'P (cm)', controller: p, keyboard: TextInputType.number, white: true)),
        const SizedBox(width: 6),
        Expanded(child: GkField(label: 'L (cm)', controller: l, keyboard: TextInputType.number, white: true)),
        const SizedBox(width: 6),
        Expanded(child: GkField(label: 'T (cm)', controller: t, keyboard: TextInputType.number, white: true)),
      ]),
      gap10,
      GkField(label: 'Berat (kg), isi kalau sudah ditimbang', controller: kg, keyboard: TextInputType.number, white: true),
      const SizedBox(height: 16),
      GkButton('Simpan', wide: true, onTap: () {
        if (nama.text.trim().isEmpty || _d(p) * _d(l) * _d(t) <= 0 || _d(kg) <= 0) {
          toast(ctx, 'Isi isi koli, ukuran, dan berat');
          return;
        }
        Navigator.pop(ctx, (
          koli: (
            isi: nama.text.trim(),
            p: _d(p),
            l: _d(l),
            t: _d(t),
            kg: _d(kg),
            kosong: lama?.kosong ?? 0.0,
            nilai: lama?.nilai ?? 0.0,
            // Berat diketik sendiri (baru atau diubah) = hasil timbang; tidak diubah = ikut status lama.
            timbang: lama == null || _d(kg) != lama.kg || lama.timbang,
          ),
          hapus: false,
        ));
      }),
      if (lama != null) GkButton('Hapus koli', kind: BtnKind.text, wide: true, onTap: () => Navigator.pop(ctx, (koli: null, hapus: true))),
    ]),
  );
}

/// Aturan pembagi volume & pembulatan per ekspedisi (isi setelah konfirmasi ke ekspedisi).
Future<void> aturanEkspedisiSheet(BuildContext context) async {
  final ada = gk.repo.aturanEkspedisi();
  final baris = [
    for (final a in ada.isEmpty ? [aturanBawaan] : ada)
      (TextEditingController(text: a.kata), TextEditingController(text: '${a.pembagi}'), TextEditingController(text: desimal(a.toleransi))),
  ];
  await showGkSheet<void>(
    context,
    title: 'Aturan berat ekspedisi',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Berat volume = P x L x T ÷ pembagi. Desimal di atas toleransi dibulatkan naik. '
              'Kolom ekspedisi kosong = aturan bawaan. Contoh: "j&t cargo" 4000 0,3.', style: tSmall),
          gap10,
          for (var i = 0; i < baris.length; i++) ...[
            Row(children: [
              Expanded(flex: 3, child: GkField(label: 'Ekspedisi (kata kunci)', controller: baris[i].$1, white: true)),
              const SizedBox(width: 6),
              Expanded(flex: 2, child: GkField(label: 'Pembagi', controller: baris[i].$2, keyboard: TextInputType.number, white: true)),
              const SizedBox(width: 6),
              Expanded(flex: 2, child: GkField(label: 'Toleransi kg', controller: baris[i].$3, keyboard: TextInputType.number, white: true)),
              IconButton(icon: const Icon(Icons.close_rounded), tooltip: 'Hapus', onPressed: () => set(() => baris.removeAt(i))),
            ]),
            gap10,
          ],
          GkButton('Tambah aturan', icon: Icons.add_rounded, kind: BtnKind.text, small: true,
              onTap: () => set(() => baris.add((TextEditingController(), TextEditingController(text: '6000'), TextEditingController(text: '0,3'))))),
          const SizedBox(height: 12),
          GkButton('Simpan', wide: true, onTap: () async {
            final l = <AturanEkspedisi>[
              for (final (k, p, t) in baris)
                if (_d(p) > 0) (kata: k.text.trim(), pembagi: _d(p).round(), toleransi: _d(t).clamp(0.0, 0.99)),
            ];
            final ok = await gk.act(ctx, (r) async {
              await r.simpanAturanEkspedisi(l);
              return true;
            }, done: 'Aturan disimpan');
            if (ok == true && ctx.mounted) Navigator.pop(ctx);
          }),
        ])),
  );
}


/// Aturan ongkir per provinsi: provinsi yang dicentang gratis; selain itu otomatis "dibayar penerima saat tiba".
Future<void> aturanOngkirSheet(BuildContext context) async {
  final gratis = {...gk.repo.provinsiGratis()};
  await showGkSheet<void>(
    context,
    title: 'Aturan ongkir',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Centang provinsi tujuan yang ongkirnya gratis. Surat jalan ke provinsi lain otomatis "ongkir dibayar penerima saat tiba". '
              'Provinsi dibaca dari pilihan kecamatan di alamat customer.', style: tSmall),
          gap10,
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in provinsiIndonesia)
              ChoiceTag(p, selected: gratis.any((g) => provinsiSama(g, p)), onTap: () => set(() {
                    final ada = gratis.where((g) => provinsiSama(g, p)).toList();
                    ada.isEmpty ? gratis.add(p) : gratis.removeAll(ada);
                  })),
          ]),
          gap10,
          GkButton('Pulau Jawa saja', kind: BtnKind.text, small: true, onTap: () => set(() {
                gratis
                  ..clear()
                  ..addAll(provinsiGratisBawaan);
              })),
          const SizedBox(height: 12),
          GkButton('Simpan (${gratis.length} provinsi gratis)', wide: true, onTap: () async {
            final ok = await gk.act(ctx, (r) async {
              await r.simpanProvinsiGratis(gratis.toList());
              return true;
            }, done: 'Aturan ongkir disimpan');
            if (ok == true && ctx.mounted) Navigator.pop(ctx);
          }),
        ])),
  );
}
