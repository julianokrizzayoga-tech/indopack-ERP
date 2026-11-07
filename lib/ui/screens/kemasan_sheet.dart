// Kemasan (Odoo: Package Type + Packaging): ukuran & berat kosong dus dan pack, dipakai banyak SKU.
// Berat kirim = berat kemasan kosong + isi x berat per pcs SKU, jadi dus penuh, dus sisa, dan pack akurat.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/entities.dart';
import '../../core/kemas.dart';
import '../../core/xlsx.dart' show bacaBarisXlsx;
import '../../core/ongkir.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import 'ekspor.dart' show bagikanXlsx;

double _d(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;

Future<void> kelolaKemasanSheet(BuildContext context) => showGkSheet<void>(
      context,
      title: 'Kemasan',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final daftar = gk.repo.kemasan();
        final akurasi = gk.repo.akurasiKemasan();
        int pakai(Kemasan k) => gk.db.store.products.values.where((p) => p.kemasanId == k.id).length;
        String cek(Kemasan k) {
          final a = akurasi[k.id];
          if (a == null) return '';
          final s = a.selisihPersen;
          return ' · ${a.n} resi, selisih ${s >= 0 ? '+' : ''}${s.round()}%${s.abs() > 5 ? ' (cek ukuran/berat)' : ''}';
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Satu kemasan dipakai semua SKU yang dusnya sama (mis. semua warna Cup Ulir 16oz).', style: tSmall),
          gap10,
          if (daftar.isNotEmpty)
            GkList(children: [
              for (final k in daftar)
                GkTile(
                  leading: const IconBox(Icons.inventory_2_outlined, soft: Soft.sky),
                  title: k.nama,
                  sub: '${angka(k.isiDus)} pcs · ${desimal(k.p)}×${desimal(k.l)}×${desimal(k.t)} cm${k.isiPack > 0 ? ' · pack ${angka(k.isiPack)}' : ''}'
                      ' · ${k.penuh > 0 ? '${desimal(k.penuh)} kg ditimbang' : 'belum ditimbang'} · ${pakai(k)} SKU${cek(k)}',
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    await ubahKemasanSheet(ctx, k);
                    set(() {});
                  },
                ),
            ]),
          gap10,
          GkButton('Tambah kemasan', icon: Icons.add_rounded, kind: BtnKind.tonal, wide: true, onTap: () async {
            await ubahKemasanSheet(ctx, null);
            set(() {});
          }),
          gap10,
          Wrap(spacing: 8, runSpacing: 8, children: [
            GkButton('Unduh template Excel', icon: Icons.download_rounded, kind: BtnKind.text, small: true, onTap: () async {
              try {
                await bagikanXlsx(templateKemasan(gk.repo.getAllProducts(), gk.repo.kemasan()), 'Template_Kemasan_Indopack.xlsx');
              } catch (e) {
                if (ctx.mounted) toast(ctx, 'Gagal membuat template: $e');
              }
            }),
            GkButton('Impor Excel', icon: Icons.upload_file_rounded, kind: BtnKind.text, small: true, onTap: () async {
              await _impor(ctx);
              set(() {});
            }),
          ]),
        ]);
      }),
    );

Future<void> ubahKemasanSheet(BuildContext context, Kemasan? lama) async {
  String isi(double v) => v > 0 ? desimal(v) : '';
  final nama = TextEditingController(text: lama?.nama);
  final isiDus = TextEditingController(text: lama == null ? '' : '${lama.isiDus}');
  final p = TextEditingController(text: isi(lama?.p ?? 0)), l = TextEditingController(text: isi(lama?.l ?? 0)), t = TextEditingController(text: isi(lama?.t ?? 0));
  final kosong = TextEditingController(text: isi(lama?.kosong ?? 0));
  final isiPack = TextEditingController(text: (lama?.isiPack ?? 0) > 0 ? '${lama!.isiPack}' : '');
  final pp = TextEditingController(text: isi(lama?.pp ?? 0)), pl = TextEditingController(text: isi(lama?.pl ?? 0)), pt = TextEditingController(text: isi(lama?.pt ?? 0));
  final plastik = TextEditingController(text: (lama?.kosongPack ?? 0) > 0 ? '${(lama!.kosongPack * 1000).round()}' : '');
  final maks = TextEditingController(text: isi(lama?.maxKg ?? 0));
  // Bantu hitung berat dus kosong dari data seperti foto owner: dus penuh 4,9 kg, 2.000 pcs x 2 gr -> kosong 0,9 kg.
  final penuh = TextEditingController(text: isi(lama?.penuh ?? 0)), perPcs = TextEditingController();
  var bukaPack = (lama?.isiPack ?? 0) > 0;
  await showGkSheet<void>(
    context,
    title: lama == null ? 'Kemasan baru' : lama.nama,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final vol = _d(p) * _d(l) * _d(t);
      Widget kartu(String judul, List<Widget> isi) => GkCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(judul, style: tB), gap10, ...isi]),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        kartu('Identitas dus', [
          GkField(label: 'Nama kemasan', hint: 'Mis. Dus Cup Ulir 16oz', controller: nama),
          gap10,
          GkField(label: 'Isi per dus (pcs)', controller: isiDus, keyboard: TextInputType.number, onChanged: (_) => set(() {})),
        ]),
        gap10,
        kartu('Ukuran luar dus', [
          Text('Ukur dus yang sudah terisi dan dilakban, bulatkan ke atas per cm.', style: tSmall),
          gap10,
          Row(children: [
            Expanded(child: GkField(label: 'P (cm)', controller: p, keyboard: TextInputType.number, onChanged: (_) => set(() {}))),
            const SizedBox(width: 8),
            Expanded(child: GkField(label: 'L (cm)', controller: l, keyboard: TextInputType.number, onChanged: (_) => set(() {}))),
            const SizedBox(width: 8),
            Expanded(child: GkField(label: 'T (cm)', controller: t, keyboard: TextInputType.number, onChanged: (_) => set(() {}))),
          ]),
          if (vol > 0) ...[
            gap10,
            KV('Volume', '${(vol / 1e6).toStringAsFixed(3)} m³'),
            KV('Berat volume (÷6000)', '${desimal(vol / 6000)} kg'),
          ],
        ]),
        gap10,
        kartu('Berat', [
          GkField(label: 'Berat 1 dus penuh, ditimbang (kg)', controller: penuh, keyboard: TextInputType.number, onChanged: (_) => set(() {})),
          const SizedBox(height: 6),
          Text(
              _d(penuh) > 0 ? 'Label dan ongkir memakai angka timbangan ini.' : 'Tanpa timbangan, berat dihitung dari gramatur dan label ditandai perkiraan.',
              style: TextStyle(fontSize: 12, color: _d(penuh) > 0 ? GK.ok : GK.amberMid, fontWeight: FontWeight.w600)),
          gap10,
          Two(
            GkField(label: 'Dus kosong (kg)', controller: kosong, keyboard: TextInputType.number),
            GkField(label: 'Maks 1 dus (kg)', controller: maks, keyboard: TextInputType.number),
          ),
          gap10,
          Text('Tidak tahu berat dus kosong? Hitung dari berat penuh dan gramatur.', style: tSmall),
          gap10,
          Row(children: [
            Expanded(child: GkField(label: 'Gramatur (gr/pcs)', controller: perPcs, keyboard: TextInputType.number)),
            const SizedBox(width: 8),
            GkButton('Hitung', kind: BtnKind.outline, small: true, onTap: () {
              final k = _d(penuh) - _d(isiDus) * _d(perPcs) / 1000;
              if (k > 0) set(() => kosong.text = desimal(double.parse(k.toStringAsFixed(3))));
            }),
          ]),
        ]),
        gap10,
        GkCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            InkWell(
              onTap: () => set(() => bukaPack = !bukaPack),
              child: Row(children: [
                Expanded(child: Text('Pack di dalam dus (opsional)', style: tB)),
                Icon(bukaPack ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: GK.muted),
              ]),
            ),
            if (bukaPack) ...[
              gap10,
              Two(
                GkField(label: 'Isi per pack (pcs)', controller: isiPack, keyboard: TextInputType.number),
                GkField(label: 'Plastik pack (gr)', controller: plastik, keyboard: TextInputType.number),
              ),
              gap10,
              Row(children: [
                Expanded(child: GkField(label: 'P (cm)', controller: pp, keyboard: TextInputType.number)),
                const SizedBox(width: 8),
                Expanded(child: GkField(label: 'L (cm)', controller: pl, keyboard: TextInputType.number)),
                const SizedBox(width: 8),
                Expanded(child: GkField(label: 'T (cm)', controller: pt, keyboard: TextInputType.number)),
              ]),
            ],
          ]),
        ),
        const SizedBox(height: 16),
        GkButton('Simpan', icon: Icons.check_rounded, wide: true, onTap: () async {
          final n = _d(isiDus).round();
          if (nama.text.trim().isEmpty || n <= 0 || vol <= 0) {
            toast(ctx, 'Isi nama, isi per dus, dan ukuran dus');
            return;
          }
          if (_d(penuh) > 0 && _d(kosong) >= _d(penuh)) {
            toast(ctx, 'Berat dus kosong harus lebih kecil dari dus penuh');
            return;
          }
          final k = (
            id: lama?.id ?? 'KMS-${DateTime.now().millisecondsSinceEpoch}',
            nama: nama.text.trim(),
            isiDus: n,
            p: _d(p),
            l: _d(l),
            t: _d(t),
            kosong: _d(kosong),
            isiPack: _d(isiPack).round(),
            pp: _d(pp),
            pl: _d(pl),
            pt: _d(pt),
            kosongPack: _d(plastik) / 1000,
            maxKg: _d(maks),
            penuh: _d(penuh),
          );
          final l2 = [for (final x in gk.repo.kemasan()) x.id == k.id ? k : x];
          if (lama == null) l2.add(k);
          final ok = await gk.act(ctx, (r) async {
            await r.simpanKemasan(l2);
            return true;
          }, done: 'Kemasan disimpan');
          if (ok == true && ctx.mounted) Navigator.pop(ctx);
        }),
        if (lama != null) ...[
          gap10,
          GkButton('Pasang ke SKU…', icon: Icons.checklist_rounded, kind: BtnKind.outline, wide: true, onTap: () => _pasangSheet(ctx, lama)),
        ],
      ]);
    }),
  );
}

/// Pilih banyak SKU sekaligus (cari "16oz ulir" lalu pilih semua) dan pasang kemasan ini.
Future<void> _pasangSheet(BuildContext context, Kemasan k) {
  final cari = TextEditingController(), perPcs = TextEditingController();
  final pilih = <String>{for (final p in gk.db.store.products.values) if (p.kemasanId == k.id) p.kodeBarang};
  return showGkSheet<void>(
    context,
    title: 'Pasang ${k.nama}',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final q = cari.text.trim().toLowerCase();
      final hasil = gk.db.store.products.values
          .where((p) => q.isEmpty || '${p.namaBarang} ${p.kodeBarang} ${p.ukuran}'.toLowerCase().contains(q))
          .toList()
        ..sort((a, b) => a.namaBarang.compareTo(b.namaBarang));
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GkField(label: 'Cari SKU, mis. "ulir 16oz"', controller: cari, white: true, onChanged: (_) => set(() {})),
        gap10,
        Row(children: [
          Expanded(child: Text('${pilih.length} dipilih', style: tSmall)),
          TextButton(onPressed: () => set(() => pilih.addAll(hasil.map((p) => p.kodeBarang))), child: Text('Pilih ${hasil.length} hasil')),
          TextButton(onPressed: () => set(pilih.clear), child: const Text('Kosongkan')),
        ]),
        for (final p in hasil.take(60))
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: pilih.contains(p.kodeBarang),
            title: Text(p.namaBarang, overflow: TextOverflow.ellipsis),
            subtitle: Text([p.kodeBarang, if (p.beratPerPcs > 0) '${desimal(p.beratPerPcs)} gr/pcs'].join(' · ')),
            onChanged: (v) => set(() => v == true ? pilih.add(p.kodeBarang) : pilih.remove(p.kodeBarang)),
          ),
        if (hasil.length > 60) Text('Tampil 60 dari ${hasil.length}; persempit pencarian.', style: tSmall),
        gap10,
        GkField(label: 'Berat per pcs (gr) untuk semua yang dipilih (opsional)', controller: perPcs, keyboard: TextInputType.number, white: true),
        const SizedBox(height: 16),
        GkButton('Pasang ke ${pilih.length} SKU', wide: true, onTap: pilih.isEmpty
            ? null
            : () async {
                final g = _d(perPcs);
                final ok = await gk.act(ctx, (r) async {
                  await r.pasangKemasan(k.id, pilih.toList(), beratPerPcs: g > 0 ? g : null);
                  return true;
                }, done: 'Kemasan dipasang ke ${pilih.length} SKU');
                if (ok == true && ctx.mounted) Navigator.pop(ctx);
              }),
      ]);
    }),
  );
}

/// Ringkasan kemasan untuk form barang.
List<Widget> ringkasKemasan(Kemasan k, double gramPerPcs) {
  final g = gramPerPcs / 1000;
  final vol = k.p * k.l * k.t;
  return [
    KV('Dus', '${angka(k.isiDus)} pcs · ${desimal(k.p)}×${desimal(k.l)}×${desimal(k.t)} cm'),
    if (k.penuh > 0)
      KV('Berat dus penuh', '${desimal(k.penuh)} kg · ditimbang', color: GK.ok)
    else
      KV('Berat dus penuh', g > 0 ? '${desimal(double.parse((k.kosong + k.isiDus * g).toStringAsFixed(2)))} kg · perkiraan (belum ditimbang)' : 'isi berat per pcs',
          color: GK.amberMid),
    if (k.isiPack > 0)
      KV('Pack', '${angka(k.isiPack)} pcs · ${desimal(k.pp)}×${desimal(k.pl)}×${desimal(k.pt)} cm${g > 0 ? ' · ${((k.kosongPack + k.isiPack * g) * 1000).round()} gr' : ''}'),
    Text('Volume dus ${(vol / 1e6).toStringAsFixed(3)} m³ · berat volume ${desimal(double.parse((vol / 6000).toStringAsFixed(2)))} kg (÷6000)', style: tSmall),
  ];
}

/// Nama kemasan yang terpasang di barang (untuk detail barang).
String? namaKemasan(ProductEntity p) => (p.kemasanId ?? '').isEmpty ? null : gk.repo.kemasan().where((k) => k.id == p.kemasanId).firstOrNull?.nama;


/// Impor kemasan + berat per pcs semua SKU dari template Excel, dengan pratinjau sebelum disimpan.
Future<void> _impor(BuildContext context) async {
  try {
    final f = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx']);
    if (f.isEmpty || !context.mounted) return;
    final h = parseImporKemasan(bacaBarisXlsx(await f.first.xFile.readAsBytes()), gk.repo.kemasan(), gk.db.store.products.keys.toSet());
    if (!context.mounted) return;
    final ya = await confirmDialog(
      context,
      title: 'Impor kemasan?',
      message: '${h.kemasan.length} kemasan · ${h.sku.length} SKU diperbarui'
          '${h.galat.isEmpty ? '' : '\n\n${h.galat.length} baris dilewati:\n${h.galat.take(8).join('\n')}'}',
      yes: 'Impor',
      icon: Icons.upload_file_rounded,
    );
    if (!ya || !context.mounted) return;
    await gk.act(context, (r) async {
      await r.terapkanImporKemasan(h);
      return true;
    }, done: '${h.sku.length} SKU diperbarui');
  } catch (e) {
    if (context.mounted) toast(context, 'Gagal membaca Excel: $e');
  }
}
