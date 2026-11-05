// Penutupan sesi opname (ringkasan, alasan) dan kartu keputusan Owner untuk selisih besar.
import 'package:flutter/material.dart';

import '../../core/opname.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';

/// Batas ACC sesuai peran: Owner tanpa batas, Admin Rp 100.000, Operator semua selisih.
double? get _batasAcc => gk.isOwner ? null : (gk.isOperator ? 0 : batasAccOpnameAdmin);

/// Ringkasan sebelum menutup sesi. Mengembalikan true bila sesi sudah ditutup.
Future<bool> tutupOpnameSheet(BuildContext context, List<BarisOpname> baris, {Future<void> Function()? sebelumTutup}) async {
  final selisih = baris.where((b) => b.selisih != 0).toList();
  final batas = _batasAcc;
  final keAcc = batas == null ? 0 : selisih.where((b) => b.nilai >= batas).length;
  final total = selisih.fold(0.0, (a, b) => a + b.nilai);
  final terdorong = baris.where((b) => b.adaMutasiSesudahHitung).length;
  // Operator menghitung buta: tidak melihat selisih dan tidak memilih alasan.
  var alasan = gk.isOperator ? 'Hitungan operator' : '';
  final hasil = await showGkSheet<bool>(
    context,
    title: 'Tutup sesi opname',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (gk.isOperator)
            Text('${baris.length} barang dihitung. Hasilnya diperiksa Owner sebelum stok berubah.', style: tMuted)
          else ...[
            KV('Barang dihitung', '${baris.length}'),
            KV('Barang selisih', '${selisih.length}'),
            KV('Nilai selisih', rp(total), strong: true),
            if (keAcc > 0) ...[
              gap10,
              GkBanner(icon: Icons.verified_user_outlined, soft: Soft.amber, text: '$keAcc barang bernilai ${rp(batasAccOpnameAdmin)} ke atas menunggu ACC Owner. Stoknya belum berubah.'),
            ],
            if (terdorong > 0) ...[
              gap10,
              Note('$terdorong barang keluar/masuk sesudah dihitung. Mutasinya sudah diperhitungkan.'),
            ],
            if (selisih.isNotEmpty) ...[
              gap14,
              Text('Alasan selisih', style: tB),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final a in alasanOpname) ChoiceTag(a, selected: alasan == a, onTap: () => set(() => alasan = a)),
              ]),
            ],
          ],
          const SizedBox(height: 16),
          GkButton('Tutup sesi', icon: Icons.fact_check_rounded, wide: true, onTap: () async {
            if (selisih.isNotEmpty && alasan.isEmpty) return toast(ctx, 'Pilih alasan selisih.');
            final h = await gk.act(ctx, (r) async {
              await sebelumTutup?.call();
              return r.tutupSesiOpname(baris, alasan: alasan, oleh: gk.email, batasAcc: batas);
            });
            if (h == null || !ctx.mounted) return;
            toast(ctx, gk.isOperator ? 'Hasil hitung dikirim ke Owner' : '${h.disesuaikan} barang disesuaikan${h.menunggu > 0 ? ', ${h.menunggu} menunggu ACC' : ''}');
            Navigator.pop(ctx, true);
          }),
        ])),
  );
  return hasil == true;
}

/// Kartu keputusan Owner. Selisih dihitung dari stok sekarang, jadi mutasi selama menunggu ikut terhitung.
class KartuAccOpname extends StatelessWidget {
  const KartuAccOpname(this.p, {super.key});
  final PermintaanOpname p;

  @override
  Widget build(BuildContext context) {
    final produk = gk.db.store.products[p.kodeBarang];
    final b = produk == null ? null : BarisOpname(produk: produk, hitungan: p.hitungan, sistemSaatHitung: p.sistemSaatHitung);
    return GkCard(
      leaf: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconBox(Icons.fact_check_rounded, soft: Soft.amber),
          const SizedBox(width: 10),
          Expanded(child: Text('Selisih opname · ${produk?.namaBarang ?? p.kodeBarang}', style: tB)),
          const SizedBox(width: 8),
          Text(tglDari(p.tanggal), style: tSmall),
        ]),
        gap10,
        if (b != null) ...[
          KV('Stok sistem', angka(produk!.stockQty)),
          KV('Stok fisik', angka(b.fisik)),
          KV('Selisih', '${b.selisih > 0 ? '+' : '−'}${angka(b.selisih.abs())} pcs · ${rp(b.nilai)}', strong: true),
        ],
        Text('${p.alasan} · diajukan ${p.oleh}', style: tSmall),
        gap10,
        Row(children: [
          Expanded(child: GkButton('Tolak', kind: BtnKind.outline, onTap: () => gk.act(context, (r) => r.tolakOpname(p.id, oleh: gk.email), done: 'Ditolak, stok tidak berubah'))),
          const SizedBox(width: 10),
          Expanded(child: GkButton('Setujui', icon: Icons.check_rounded, onTap: () => gk.act(context, (r) => r.setujuiOpname(p.id, oleh: gk.email), done: 'Stok disesuaikan'))),
        ]),
      ]),
    );
  }
}
