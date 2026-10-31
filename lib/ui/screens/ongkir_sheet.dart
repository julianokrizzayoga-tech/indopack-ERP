// Ekspedisi per surat jalan (Odoo: carrier di delivery order + vendor rating): bandingkan tarif Biteship dan tarif manual,
// urutkan menurut harga, kecepatan janji, dan ketepatan nyata dari riwayat sendiri; pilih -> simpan ekspedisi/ongkir/resi,
// catat bayar ongkir ke kas (biaya pesanan, akun 6100), lacak resi.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/entities.dart';
import '../../core/indopack_repository.dart' show KoliBarang;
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

int get _pembagi => (gk.local.box.get('pembagi_volume') as int?) ?? 6000;

/// Tanpa [sj]: bandingkan tarif seluruh pesanan. Dengan [sj]: tarif sesuai isi SJ, lalu pilih, simpan, bayar, lacak.
Future<void> ekspedisiSheet(BuildContext context, String invoiceId, {SuratJalanEntity? sj}) async {
  final inv = gk.db.store.invoices[invoiceId];
  if (inv == null) return;
  final customer = gk.db.store.customers[inv.customerId];
  await _tarifSheet(
    context,
    koli: gk.repo.kardusPesanan(invoiceId, qtyPerBaris: sj?.rincian, pembagi: _pembagi),
    judul: sj == null ? 'Bandingkan ongkir' : 'Ekspedisi ${sj.nomorSuratJalan}',
    tujuan: kodePosDari(inv.alamatTujuan(customer) ?? customer?.alamat) ?? '',
    sj: sj,
  );
}

/// Kalkulator tanpa pesanan: pilih barang + jumlah + kode pos tujuan, lalu bandingkan ekspedisi.
Future<void> bandingkanOngkirSheet(BuildContext context) async {
  final produk = gk.repo.getAllProducts().where((p) => p.dusLengkap).toList()..sort((a, b) => a.namaBarang.compareTo(b.namaBarang));
  if (produk.isEmpty) {
    toast(context, 'Isi ukuran & berat kardus di data barang dulu');
    return;
  }
  var p = produk.first;
  final qty = TextEditingController(text: '${p.uomDusToPcs}');
  final tujuan = TextEditingController();
  final lanjut = await showGkSheet<bool>(
    context,
    title: 'Bandingkan ongkir',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final q = parseAngka(qty.text);
      final k = q > 0 ? gk.repo.susunKoli(p, q, _pembagi) : null;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        DropdownButtonFormField<String>(
          initialValue: p.kodeBarang,
          isExpanded: true,
          decoration: InputDecoration(labelText: 'Barang', filled: true, fillColor: GK.surface, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
          items: [for (final x in produk) DropdownMenuItem(value: x.kodeBarang, child: Text(x.namaBarang, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => set(() => p = produk.firstWhere((x) => x.kodeBarang == v)),
        ),
        gap10,
        Row(children: [
          Expanded(child: GkField(label: 'Jumlah (pcs)', controller: qty, keyboard: TextInputType.number, white: true, onChanged: (_) => set(() {}))),
          const SizedBox(width: 8),
          Expanded(child: GkField(label: 'Kode pos tujuan', controller: tujuan, keyboard: TextInputType.number, white: true)),
        ]),
        if (k != null) ...[
          gap10,
          Text('${[if (k.koli > 0) '${k.koli} dus', if (k.pack > 0) '${k.pack} pack'].join(' + ')} · berat ditagih ${k.beratTertagih} kg', style: tSmall),
        ],
        const SizedBox(height: 16),
        GkButton('Lanjut bandingkan', wide: true, onTap: q <= 0 ? null : () => Navigator.pop(ctx, true)),
      ]);
    }),
  );
  if (lanjut != true || !context.mounted) return;
  await _tarifSheet(context, koli: [gk.repo.susunKoli(p, parseAngka(qty.text), _pembagi)], judul: 'Bandingkan ongkir', tujuan: tujuan.text.trim());
}

Future<void> _tarifSheet(BuildContext context, {required List<KoliBarang> koli, required String judul, String tujuan = '', SuratJalanEntity? sj}) async {
  final dus = koli.fold(0, (a, k) => a + k.koli), pack = koli.fold(0, (a, k) => a + k.pack);
  final ditagih = koli.fold(0, (a, k) => a + k.beratTertagih);
  final kinerja = gk.repo.kinerjaEkspedisi();

  final asal = TextEditingController(text: (gk.local.box.get('kode_pos_asal') as String?) ?? kodePosDari(gk.db.store.companyProfile?.alamat) ?? '');
  final ke = TextEditingController(text: tujuan);
  final ekspedisi = TextEditingController(text: sj?.ekspedisi ?? '');
  final layanan = TextEditingController(text: sj?.layananEkspedisi ?? '');
  final ongkir = TextEditingController(text: (sj?.ongkir ?? 0) > 0 ? angka(sj!.ongkir!.round()) : '');
  final resi = TextEditingController(text: sj?.noResi ?? '');
  var estimasiHari = sj?.estimasiHari;
  final manualNama = TextEditingController(), manualHarga = TextEditingController(), manualHari = TextEditingController();
  var bobot = BobotOngkir.values.firstWhere((b) => b.name == gk.local.box.get('bobot_ongkir'), orElse: () => BobotOngkir.seimbang);
  List<TarifKurir>? online;
  final manual = <TarifKurir>[];
  var formManual = false;
  StatusResi? lacak;
  String? galat;
  var muat = false;
  final rekening = gk.rekening.untuk('KELUAR').map((m) => m.nama).toList();

  String kinerjaTeks(KinerjaKurir k) =>
      '${k.kirim}x kirim · rata ${desimal(k.rataHari)} hari${k.tepatWaktu == null ? '' : ' · ${(k.tepatWaktu! * 100).round()}% tepat waktu'}';

  await showGkSheet<void>(
    context,
    title: judul,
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
        final a = asal.text.trim(), t = ke.text.trim();
        if (!RegExp(r'^\d{5}$').hasMatch(a) || !RegExp(r'^\d{5}$').hasMatch(t)) {
          ubah(() => galat = 'Isi kode pos asal dan tujuan (5 angka)');
          return;
        }
        await jalankan(() async {
          await gk.local.box.put('kode_pos_asal', a);
          final r = await cekTarifOnline(asal: a, tujuan: t, items: itemBiteship(koli), token: await _token());
          ubah(() => online = r);
        });
      }

      final pilihan = rangkingTarif([...?online, ...manual], kinerja, bobot);
      final kini = sj == null ? null : gk.db.store.suratJalans[sj.id] ?? sj;
      final kodeKurir = kodeKurirDari(ekspedisi.text);
      final belumBayar = kini != null && (kini.ongkir ?? 0) > 0 && kini.kasOngkirId == null;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${[if (dus > 0) '$dus dus', if (pack > 0) '$pack pack'].join(' + ')} · berat ditagih $ditagih kg', style: tB),
        gap10,
        Row(children: [
          Expanded(child: GkField(label: 'Kode pos asal', controller: asal, keyboard: TextInputType.number, white: true)),
          const SizedBox(width: 8),
          Expanded(child: GkField(label: 'Kode pos tujuan', controller: ke, keyboard: TextInputType.number, white: true)),
        ]),
        gap10,
        GkButton('Cek tarif ekspedisi', kind: BtnKind.tonal, wide: true, busy: muat, onTap: muat ? null : cekTarif),
        if (galat != null) ...[gap10, GkBanner(icon: Icons.error_outline_rounded, soft: Soft.red, text: galat!)],
        gap10,
        Text('Prioritas', style: tSmall),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final b in BobotOngkir.values)
            ChoiceTag(b.label, selected: bobot == b, onTap: () {
              gk.local.box.put('bobot_ongkir', b.name);
              ubah(() => bobot = b);
            }),
        ]),
        if (pilihan.isNotEmpty) ...[
          gap10,
          GkList(children: [
            for (final p in pilihan)
              GkTile(
                leading: IconBox(p.label.contains('Rekomendasi') ? Icons.star_rounded : Icons.local_shipping_outlined,
                    soft: p.label.contains('Rekomendasi') ? Soft.ok : Soft.sky),
                title: '${p.tarif.kurir} ${p.tarif.layanan}',
                sub: [
                  if (p.label.isNotEmpty) p.label.join(' · '),
                  if (p.tarif.estimasi.isNotEmpty) p.tarif.estimasi,
                  if (p.kinerja != null) kinerjaTeks(p.kinerja!) else 'belum ada riwayat',
                  if (sj != null) 'ketuk untuk pakai',
                ].join('\n'),
                trailing: Text(rp(p.tarif.harga), style: tB),
                onTap: sj == null
                    ? null
                    : () => ubah(() {
                          ekspedisi.text = p.tarif.kurir;
                          layanan.text = p.tarif.layanan;
                          ongkir.text = angka(p.tarif.harga.round());
                          estimasiHari = hariMaks(p.tarif.estimasi);
                        }),
              ),
          ]),
        ] else if (online != null) ...[
          gap10,
          Text('Tidak ada ekspedisi online untuk rute ini. Tambahkan tarif manual.', style: tSmall),
        ],
        gap10,
        if (!formManual)
          GkButton('Tambah tarif manual (J&T Cargo loket, kurir sendiri, dll.)', icon: Icons.add_rounded, kind: BtnKind.text, small: true, onTap: () => ubah(() => formManual = true))
        else ...[
          GkField(label: 'Ekspedisi & layanan', controller: manualNama, white: true),
          gap10,
          Row(children: [
            Expanded(child: GkField(label: 'Harga', controller: manualHarga, prefix: 'Rp ', keyboard: TextInputType.number, white: true)),
            const SizedBox(width: 8),
            Expanded(child: GkField(label: 'Estimasi (hari)', controller: manualHari, keyboard: TextInputType.number, white: true)),
          ]),
          gap10,
          GkButton('Masukkan ke perbandingan', kind: BtnKind.outline, wide: true, onTap: () {
            final nama = manualNama.text.trim(), harga = parseAngka(manualHarga.text);
            if (nama.isEmpty || harga <= 0) {
              ubah(() => galat = 'Isi nama ekspedisi dan harga');
              return;
            }
            final hari = parseAngka(manualHari.text);
            ubah(() {
              manual.add((kurir: nama, kode: kodeKurirDari(nama) ?? '', layanan: 'Manual', harga: harga.toDouble(), estimasi: hari > 0 ? '$hari hari' : ''));
              manualNama.clear();
              manualHarga.clear();
              manualHari.clear();
              formManual = false;
              galat = null;
            });
          }),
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
            await gk.act(
                ctx,
                (r) => r.simpanEkspedisiSj(sj.id,
                    ekspedisi: ekspedisi.text, layanan: layanan.text, ongkir: parseAngka(ongkir.text).toDouble(), resi: resi.text, estimasiHari: estimasiHari),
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
