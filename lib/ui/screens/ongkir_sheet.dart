// Ekspedisi per surat jalan (Odoo: carrier di delivery order): cek tarif Biteship sesuai isi kiriman,
// pilih kurir -> simpan ekspedisi/ongkir/resi, catat bayar ongkir ke kas (akun 6100), lacak resi.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/entities.dart';
import '../../core/ongkir.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import 'surat_jalan.dart' show terimaSheet;

Future<String?> _token() async {
  try {
    return await FirebaseAuth.instance.currentUser?.getIdToken();
  } catch (_) {
    return null;
  }
}

/// Tanpa [sj]: hanya lihat tarif seluruh pesanan. Dengan [sj]: tarif sesuai isi SJ, lalu simpan, bayar, lacak.
Future<void> ekspedisiSheet(BuildContext context, String invoiceId, {SuratJalanEntity? sj}) async {
  final inv = gk.db.store.invoices[invoiceId];
  if (inv == null) return;
  final customer = gk.db.store.customers[inv.customerId];
  final pembagi = (gk.local.box.get('pembagi_volume') as int?) ?? 6000;
  final koli = gk.repo.kardusPesanan(invoiceId, qtyPerBaris: sj?.rincian, pembagi: pembagi);
  final dus = koli.fold(0, (a, k) => a + k.koli), pack = koli.fold(0, (a, k) => a + k.pack);
  final ditagih = koli.fold(0, (a, k) => a + k.beratTertagih);

  final asal = TextEditingController(text: (gk.local.box.get('kode_pos_asal') as String?) ?? kodePosDari(gk.db.store.companyProfile?.alamat) ?? '');
  final tujuan = TextEditingController(text: kodePosDari(inv.alamatTujuan(customer) ?? customer?.alamat) ?? '');
  final ekspedisi = TextEditingController(text: sj?.ekspedisi ?? '');
  final layanan = TextEditingController(text: sj?.layananEkspedisi ?? '');
  final ongkir = TextEditingController(text: (sj?.ongkir ?? 0) > 0 ? angka(sj!.ongkir!.round()) : '');
  final resi = TextEditingController(text: sj?.noResi ?? '');
  List<TarifKurir>? tarif;
  StatusResi? lacak;
  String? galat;
  var muat = false;
  final rekening = gk.rekening.untuk('KELUAR').map((m) => m.nama).toList();

  await showGkSheet<void>(
    context,
    title: sj == null ? 'Cek ongkir online' : 'Ekspedisi ${sj.nomorSuratJalan}',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      void ubah(VoidCallback f) {
        if (ctx.mounted) set(f);
      }

      Future<void> jalankan(Future<void> Function() kerja) async {
        ubah(() {
          muat = true;
          galat = null;
        });
        try {
          await kerja();
        } catch (e) {
          ubah(() => galat = '$e'.replaceFirst('Exception: ', ''));
        } finally {
          ubah(() => muat = false);
        }
      }

      Future<void> cekTarif() async {
        final a = asal.text.trim(), t = tujuan.text.trim();
        if (!RegExp(r'^\d{5}$').hasMatch(a) || !RegExp(r'^\d{5}$').hasMatch(t)) {
          ubah(() => galat = 'Isi kode pos asal dan tujuan (5 angka)');
          return;
        }
        await jalankan(() async {
          await gk.local.box.put('kode_pos_asal', a);
          final r = await cekTarifOnline(asal: a, tujuan: t, items: itemBiteship(koli), token: await _token());
          ubah(() => tarif = r);
        });
      }

      final kini = sj == null ? null : gk.db.store.suratJalans[sj.id] ?? sj;
      final kodeKurir = kodeKurirDari(ekspedisi.text);
      final belumBayar = kini != null && (kini.ongkir ?? 0) > 0 && kini.kasOngkirId == null;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${[if (dus > 0) '$dus dus', if (pack > 0) '$pack pack'].join(' + ')} · berat ditagih $ditagih kg', style: tB),
        gap10,
        Row(children: [
          Expanded(child: GkField(label: 'Kode pos asal', controller: asal, keyboard: TextInputType.number, white: true)),
          const SizedBox(width: 8),
          Expanded(child: GkField(label: 'Kode pos tujuan', controller: tujuan, keyboard: TextInputType.number, white: true)),
        ]),
        gap10,
        GkButton('Cek tarif', kind: BtnKind.tonal, wide: true, busy: muat, onTap: muat ? null : cekTarif),
        if (galat != null) ...[gap10, GkBanner(icon: Icons.error_outline_rounded, soft: Soft.red, text: galat!)],
        if (tarif != null) ...[
          gap10,
          if (tarif!.isEmpty) Text('Tidak ada kurir yang melayani rute ini.', style: tSmall),
          if (tarif!.isNotEmpty)
            GkList(children: [
              for (final t in tarif!)
                GkTile(
                  leading: IconBox(Icons.local_shipping_outlined, soft: t.kode == 'jntcargo' ? Soft.ok : Soft.sky),
                  title: '${t.kurir} ${t.layanan}',
                  sub: [if (t.estimasi.isNotEmpty) t.estimasi, if (sj != null) 'ketuk untuk pakai'].join(' · '),
                  trailing: Text(rp(t.harga), style: tB),
                  onTap: sj == null
                      ? null
                      : () => ubah(() {
                            ekspedisi.text = t.kurir;
                            layanan.text = t.layanan;
                            ongkir.text = angka(t.harga.round());
                          }),
                ),
            ]),
        ],
        if (sj != null) ...[
          const Divider(height: 28),
          GkField(label: 'Ekspedisi', controller: ekspedisi, white: true, onChanged: (_) => ubah(() {})),
          gap10,
          Row(children: [
            Expanded(child: GkField(label: 'Layanan', controller: layanan, white: true)),
            const SizedBox(width: 8),
            Expanded(child: GkField(label: 'Ongkir', controller: ongkir, prefix: 'Rp ', keyboard: TextInputType.number, white: true)),
          ]),
          gap10,
          GkField(label: 'No. resi', controller: resi, white: true, onChanged: (_) => ubah(() {})),
          gap10,
          GkButton('Simpan', wide: true, onTap: () async {
            if (ekspedisi.text.trim().isEmpty) {
              ubah(() => galat = 'Isi nama ekspedisi');
              return;
            }
            await gk.act(ctx, (r) => r.simpanEkspedisiSj(sj.id, ekspedisi: ekspedisi.text, layanan: layanan.text, ongkir: parseAngka(ongkir.text).toDouble(), resi: resi.text),
                done: 'Ekspedisi disimpan');
            ubah(() {});
          }),
          if (belumBayar) ...[
            gap10,
            GkBanner(icon: Icons.payments_outlined, soft: Soft.amber, text: 'Ongkir ${rp(kini.ongkir!)} belum dicatat. Bayar dari rekening mana?'),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final r in rekening)
                ChoiceTag(r, selected: false, onTap: () async {
                  await gk.act(ctx, (x) => x.bayarOngkirSj(sj.id, r), done: 'Ongkir dicatat ke kas ($r)');
                  ubah(() {});
                }),
              ChoiceTag('Ditanggung customer', selected: false, onTap: () async {
                await gk.act(ctx, (x) => x.bayarOngkirSj(sj.id, null), done: 'Ongkir ditanggung customer');
                ubah(() {});
              }),
            ]),
          ],
          if (kini?.kasOngkirId != null) ...[
            gap10,
            Text(kini!.kasOngkirId == 'CUSTOMER' ? 'Ongkir ditanggung customer' : 'Ongkir sudah dicatat di kas', style: tSmall),
          ],
          if (resi.text.trim().isNotEmpty) ...[
            gap10,
            GkButton(kodeKurir == null ? 'Lacak resi (ekspedisi tidak dikenali)' : 'Lacak resi', icon: Icons.travel_explore_rounded, kind: BtnKind.outline, wide: true, busy: muat,
                onTap: muat || kodeKurir == null
                    ? null
                    : () => jalankan(() async {
                          final r = await lacakResi(resi: resi.text.trim(), kodeKurir: kodeKurir, token: await _token());
                          ubah(() => lacak = r);
                        })),
          ],
          if (lacak != null) ...[
            gap10,
            KV('Status', lacak!.status.isEmpty ? '-' : lacak!.status, strong: true, color: lacak!.terkirim ? GK.ok : null),
            for (final h in lacak!.riwayat.take(6)) KV(h.waktu, h.catatan),
            if (lacak!.terkirim && kini?.status != 'DITERIMA') ...[
              gap10,
              GkButton('Tandai diterima', icon: Icons.check_rounded, wide: true, onTap: () {
                Navigator.pop(ctx);
                terimaSheet(context, kini!);
              }),
            ],
          ],
        ],
      ]);
    }),
  );
}
