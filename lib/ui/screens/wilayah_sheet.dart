// Pilih wilayah: ketik nama kecamatan / kota / kode pos -> pilih satu -> alamat terisi kecamatan, kota, provinsi, kode pos.
// Satu kolom cari menggantikan dropdown provinsi -> kota -> kecamatan (hasil sudah lengkap berjenjang).
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/ongkir.dart';
import '../kit.dart';

Future<Wilayah?> pilihWilayah(BuildContext context) {
  final q = TextEditingController();
  List<Wilayah> hasil = const [];
  String? info = 'Ketik minimal 3 huruf, mis. "pasar kemis", "cilegon", atau "15560"';
  Timer? tunda;
  var muat = false;
  return showGkSheet<Wilayah>(
    context,
    title: 'Pilih kecamatan & kode pos',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      void ubah(VoidCallback f) {
        if (ctx.mounted) set(f);
      }

      // Tunggu ketikan berhenti dulu supaya tiap pencarian (Rp2) tidak terpanggil per huruf.
      void cari(String teks) {
        tunda?.cancel();
        if (teks.trim().length < 3) return;
        tunda = Timer(const Duration(milliseconds: 600), () async {
          ubah(() => muat = true);
          try {
            final token = await FirebaseAuth.instance.currentUser?.getIdToken();
            final r = await cariWilayah(teks.trim(), token: token);
            ubah(() {
              hasil = r;
              info = r.isEmpty ? 'Tidak ditemukan. Coba nama kecamatan atau kode pos.' : null;
            });
          } catch (e) {
            ubah(() => info = '$e'.replaceFirst('Exception: ', ''));
          } finally {
            ubah(() => muat = false);
          }
        });
      }

      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GkField(label: 'Kecamatan / kota / kode pos', controller: q, white: true, autofocus: true, onChanged: cari),
        gap10,
        if (muat) const LinearProgressIndicator(),
        if (info != null) Text(info!, style: tSmall),
        if (hasil.isNotEmpty)
          GkList(children: [
            for (final w in hasil)
              GkTile(
                leading: const IconBox(Icons.place_outlined, soft: Soft.sky),
                title: '${w.kecamatan}, ${w.kota}',
                sub: '${w.provinsi} · ${w.kodePos}',
                onTap: () => Navigator.pop(ctx, w),
              ),
          ]),
      ]);
    }),
  );
}

/// Tombol di bawah kolom alamat: pilih wilayah lalu tulis ke [alamat] (dan [kota] bila ada).
class TombolWilayah extends StatelessWidget {
  const TombolWilayah({super.key, required this.alamat, this.kota});
  final TextEditingController alamat;
  final TextEditingController? kota;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: alamat, builder: (context, _, _) => _tombol(context));

  Widget _tombol(BuildContext context) {
    final kp = kodePosDari(alamat.text);
    return Align(
      alignment: Alignment.centerLeft,
      child: GkButton(kp == null ? 'Pilih kecamatan & kode pos' : 'Ganti wilayah ($kp)', icon: Icons.place_outlined, kind: BtnKind.text, small: true,
          onTap: () async {
        final w = await pilihWilayah(context);
        if (w == null) return;
        alamat.text = gabungAlamat(alamat.text, w);
        if (kota != null) kota!.text = w.kota;
      }),
    );
  }
}
