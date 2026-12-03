// Penutupan sesi opname (ringkasan, alasan) dan kartu keputusan Owner untuk selisih besar.
import 'package:flutter/material.dart';

import '../../core/opname.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../widgets/stitch_exact_components.dart';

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
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 12, offset: Offset(0, 3))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stitch 03B: Blue Pastel Opname Card Header
          Container(
            color: const Color(0xFFEFF6FF),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                      child: const Text('Opname QR', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF1D4ED8))),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${p.alasan} · ${p.oleh}',
                        style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(tglDari(p.tanggal), style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted)),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Penyesuaian Stok · ${produk?.namaBarang ?? p.kodeBarang}', style: TextStyle(fontFamily: GK.font, fontSize: 14.5, fontWeight: FontWeight.w800, color: GK.ink)),
                if (b != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Sistem ${angka(produk!.stockQty)} pcs -> Fisik ${angka(b.fisik)} pcs (Selisih ${b.selisih > 0 ? '+' : '−'}${angka(b.selisih.abs())} pcs)',
                    style: TextStyle(fontFamily: GK.font, fontSize: 11.5, color: GK.muted),
                  ),
                ],
              ],
            ),
          ),
          Container(height: 1, color: GK.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Nilai Selisih', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, color: GK.muted)),
                      Text(
                        b == null ? '—' : '${b.selisih < 0 ? '−' : '+'}${rp(b.nilai)}',
                        style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: b != null && b.selisih < 0 ? const Color(0xFF1D4ED8) : const Color(0xFF047857), fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ],
                  ),
                ),
                GkButton('Tolak', kind: BtnKind.outline, small: true, onTap: () => gk.act(context, (r) => r.tolakOpname(p.id, oleh: gk.email), done: 'Ditolak, stok tidak berubah')),
                const SizedBox(width: 8),
                StitchHeaderCtaPill(
                  label: 'Setujui',
                  icon: Icons.check_rounded,
                  color: const Color(0xFF065F46),
                  onTap: () => gk.act(context, (r) => r.setujuiOpname(p.id, oleh: gk.email), done: 'Stok disesuaikan'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
