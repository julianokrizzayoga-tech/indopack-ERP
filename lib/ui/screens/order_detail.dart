// Detail order (Stitch 08_Detail_Invoice_dan_3Slot_Pembayaran).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/indopack_repository.dart';
import '../../core/jadwal_produksi.dart';
import '../../core/pdf_service.dart';
import '../../core/tindak_lanjut.dart';
import 'tindak_lanjut.dart' show TugasSection;
import '../app.dart';
import '../bukti.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import 'impor_indopack.dart' show BannerPembukaan;
import 'ongkir_sheet.dart';
import 'order_sheets.dart';
import '../../core/kemas.dart' show koliDariBarang;
import 'surat_jalan.dart' show sjDiterima, terimaSheet;

class _Detail {
  _Detail(this.d);
  final InvoiceWithDetails d;
  LabaPesanan? laba;
  List<ProductionTaskEntity> tugas = [];
  LocalDate? selesai;
  List<ActivityLogEntity> riwayat = [];
  double ongkir = 0;

  static Future<_Detail?> load(String id) async {
    final r = gk.repo;
    final d = await r.getInvoiceWithDetails(id);
    if (d == null) return null;
    final x = _Detail(d);
    if (gk.lihatSemua) x.laba = await r.labaPesanan(id);
    final ids = gk.db.taskInvoiceRefs.where((t) => t.invoiceId == id).map((t) => t.taskId).toSet();
    x.tugas = gk.db.store.productionTasks.values.where((t) => ids.contains(t.id)).toList();
    final aktif = x.tugas.where((t) => t.status.toLowerCase() != 'selesai').toList();
    if (aktif.isNotEmpty) {
      final h = r.susunJadwal(r.getActiveProductionTasks(), gk.db.store.companyProfile);
      for (final t in aktif) {
        final s = h.untuk(t.id)?.rencana.selesai;
        if (s != null && (x.selesai == null || s.compareTo(x.selesai!) > 0)) x.selesai = s;
      }
    }
    // Riwayat pesanan: invoice, surat jalan, dan tugas produksinya (siapa, kapan, nilai lama → baru).
    x.riwayat = gk.repo.riwayatDokumen([
      id,
      d.invoice.nomorInvoice,
      if (d.suratJalan != null) d.suratJalan!.id,
      for (final ref in gk.db.taskInvoiceRefs.where((r) => r.invoiceId == id)) ref.taskId,
    ]);
    x.ongkir = await r.totalOngkirPesanan(id);
    return x;
  }
}

class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen(this.invoiceId, {super.key});
  final String invoiceId;

  @override
  Widget build(BuildContext context) {
    return LiveFuture<_Detail?>(
      load: () => _Detail.load(invoiceId),
      builder: (context, x) {
        if (x == null) {
          return const GkPage(title: 'Pesanan', back: true, children: [
            EmptyState(icon: Icons.search_off_rounded, title: 'Pesanan tidak ditemukan', message: 'Mungkin sudah dihapus di HP lain.'),
          ]);
        }
        final inv = x.d.invoice;
        final t = tahapInvoice(inv);
        final cust = x.d.customer;
        final sisa = x.d.remainingBalance;
        final namaCust = namaCustomer(inv.customerId);
        final inisial = namaCust.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
        final jatuhTempoText = inv.dueDate != null
            ? tglPendek(DateTime.fromMillisecondsSinceEpoch(inv.dueDate!))
            : ((inv.deadlineTanggal ?? '').isNotEmpty ? tglDari(normalTanggal(inv.deadlineTanggal!)) : 'Belum diatur');

        return Scaffold(
          backgroundColor: GK.ground,
          bottomNavigationBar: t == Tahap.batal || t == Tahap.draft || t == Tahap.approval || gk.isOperator
              ? _BarKhusus(x)
              : SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    decoration: BoxDecoration(
                      color: GK.surface,
                      border: Border(top: BorderSide(color: GK.line)),
                      boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 20, offset: Offset(0, -6))],
                    ),
                    child: SizedBox(
                      height: 48,
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: GK.red,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          textStyle: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () {
                          if (gk.repo.siapDikirim(inv) && inv.tanggalKirim == null) {
                            suratJalanSheet(context, x.d);
                          } else if (sisa > 0.5) {
                            catatBayarSheet(context, x.d);
                          } else {
                            kirimWaSheet(context, x.d);
                          }
                        },
                        child: Text(
                          gk.repo.siapDikirim(inv) && inv.tanggalKirim == null
                              ? '+ Buat Surat Jalan'
                              : (sisa > 0.5 ? '+ Catat Pembayaran' : 'Kirim Invoice via WhatsApp'),
                        ),
                      ),
                    ),
                  ),
                ),
          body: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 768),
                child: Column(
                  children: [
                    Container(
                      constraints: const BoxConstraints(minHeight: 64),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: GK.surface,
                        border: Border(bottom: BorderSide(color: GK.line)),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Kembali',
                            onPressed: () => Navigator.maybePop(context),
                            style: IconButton.styleFrom(
                              backgroundColor: GK.segBg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(color: GK.line),
                              ),
                            ),
                            icon: Icon(Icons.arrow_back_rounded, size: 20, color: GK.ink),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        inv.nomorInvoice,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    GestureDetector(
                                      onTap: () {
                                        Clipboard.setData(ClipboardData(text: inv.nomorInvoice));
                                        toast(context, '${inv.nomorInvoice} disalin');
                                      },
                                      child: Icon(Icons.copy_rounded, size: 14, color: GK.muted),
                                    ),
                                  ],
                                ),
                                Text(
                                  'Terbit ${tglDari(normalTanggal(inv.tanggal))}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, color: GK.muted),
                                ),
                              ],
                            ),
                          ),
                          if (!gk.isOperator)
                            Semantics(
                              button: true,
                              label: 'Lihat jurnal',
                              excludeSemantics: true,
                              child: IconButton(
                                tooltip: 'Lihat jurnal',
                                onPressed: () => bukaRute(context, 'jurnal:${inv.nomorInvoice}'),
                                style: IconButton.styleFrom(
                                  backgroundColor: GK.segBg,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: GK.line)),
                                ),
                                icon: Icon(Icons.menu_book_outlined, size: 19, color: GK.ink),
                              ),
                            ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'PDF invoice',
                            onPressed: () => _opsiPdf(context, x.d, gk.repo),
                            style: IconButton.styleFrom(
                              backgroundColor: GK.segBg,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: GK.line)),
                            ),
                            icon: Icon(Icons.picture_as_pdf_outlined, size: 19, color: GK.ink),
                          ),
                          _Menu(x),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                        children: [
                          // Bento Card 1: Customer Header, Date Micro-Tiles, Financial Strip & 6-Step Tracker
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: GK.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: GK.line),
                              boxShadow: const [BoxShadow(color: Color(0x0D0F172A), offset: Offset(0, 6), blurRadius: 16)],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(color: GK.redSoft, shape: BoxShape.circle),
                                      alignment: Alignment.center,
                                      child: Text(
                                        inisial.isEmpty ? 'IP' : inisial,
                                        style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.red),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            namaCust,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            [inv.alamatKirim ?? cust?.alamat, cust?.phone].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 11, color: GK.muted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Pill(t.label, soft: t.soft),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(12)),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('Tanggal Invoice', style: TextStyle(fontSize: 11, color: GK.muted)),
                                            const SizedBox(height: 2),
                                            Text(tglDari(normalTanggal(inv.tanggal)), style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink)),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(12)),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('Jatuh Tempo', style: TextStyle(fontSize: 11, color: GK.muted)),
                                            const SizedBox(height: 2),
                                            Text(jatuhTempoText, style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.red)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    gradient: Tone.red.gradient,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Total Tagihan', style: TextStyle(fontSize: 11, color: GK.onRed)),
                                      const SizedBox(height: 2),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(rp(inv.totalAkhir), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                                      ),
                                      Container(height: 1, color: const Color(0x38FFFFFF), margin: const EdgeInsets.symmetric(vertical: 10)),
                                      Row(children: [
                                        Expanded(child: _Putih(rp(x.d.totalPaid), 'sudah dibayar')),
                                        Expanded(child: _Putih(rp(sisa), 'sisa tagihan')),
                                      ]),
                                    ],
                                  ),
                                ),
                                if (t != Tahap.batal) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                                    decoration: BoxDecoration(
                                      color: GK.segBg,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: GK.line),
                                    ),
                                    child: Column(
                                      children: [
                                        StageTrack(labels: tahapLabels, done: t.done),
                                        if (x.selesai != null || inv.deadlineTanggal != null) ...[
                                          const SizedBox(height: 10),
                                          GkBanner(
                                            icon: telatDeadline(x.selesai?.toDateTime(), inv.deadlineTanggal) ? Icons.warning_amber_rounded : Icons.event_rounded,
                                            soft: telatDeadline(x.selesai?.toDateTime(), inv.deadlineTanggal) ? Soft.red : Soft.sky,
                                            text: [
                                              if (telatDeadline(x.selesai?.toDateTime(), inv.deadlineTanggal)) 'Berisiko telat',
                                              if (x.selesai != null) 'Selesai produksi ${tglHari(x.selesai!.toDateTime())}',
                                              if ((inv.deadlineTanggal ?? '').isNotEmpty) 'deadline ${tglDari(normalTanggal(inv.deadlineTanggal!))}',
                                            ].join(' · '),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (t == Tahap.menungguDp) ...[
                            const SizedBox(height: 10),
                            const GkBanner(icon: Icons.hourglass_top_rounded, text: 'Produksi menunggu DP. Catat DP dengan bukti transfer untuk mulai.'),
                            const SizedBox(height: 8),
                            GkButton(gk.isOwner ? 'Izinkan produksi tanpa DP' : 'Minta ACC Owner: produksi tanpa DP',
                                icon: Icons.factory_outlined, kind: BtnKind.outline, small: true, wide: true, onTap: () async {
                              final ya = await confirmDialog(
                                context,
                                title: 'Produksi tanpa DP?',
                                message: gk.isOwner
                                    ? 'Pesanan langsung masuk produksi tanpa menunggu DP. Seluruh tagihan tetap jadi piutang customer.'
                                    : 'Pesanan dikirim ke Owner untuk disetujui. Setelah disetujui, produksi jalan tanpa menunggu DP.',
                                yes: gk.isOwner ? 'Izinkan' : 'Kirim ke Owner',
                                icon: Icons.factory_outlined,
                              );
                              if (ya && context.mounted) {
                                await gk.act(context, (r) => r.izinProduksiTanpaDp(inv.id, owner: gk.isOwner),
                                    done: gk.isOwner ? 'Produksi dimulai tanpa DP' : 'Menunggu ACC Owner');
                              }
                            }),
                          ],
                          if (inv.produksiTanpaDp && t == Tahap.diproses) ...[
                            const SizedBox(height: 10),
                            const GkBanner(icon: Icons.verified_rounded, soft: Soft.ok, text: 'Produksi tanpa DP (disetujui Owner). Tagihan ditagih setelah kirim.'),
                          ],
                          if (t == Tahap.batal) ...[
                            const SizedBox(height: 10),
                            const GkBanner(icon: Icons.cancel_rounded, soft: Soft.red, text: 'Pesanan ini sudah dibatalkan.'),
                          ],
            BannerPembukaan(inv.id),
            const SizedBox(height: 14),
            _BentoRincianItemCard(x, allowEdit: !gk.isOperator && x.d.invoice.tanggalKirim == null && t != Tahap.batal && t != Tahap.draft),
            if (!gk.isOperator && x.d.invoice.tanggalKirim == null && t != Tahap.batal && t != Tahap.draft) ...[
              if (gk.repo.kurangStokPolos(x.d.invoice) case final kurang when kurang.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: GkBanner(
                    icon: Icons.inventory_2_outlined,
                    soft: Soft.amber,
                    text: 'Menunggu stok: ${kurang.entries.map((e) => '${gk.db.store.products[e.key]?.namaBarang ?? e.key} kurang ${angka(e.value)} pcs').join(', ')}. Bisa dikirim setelah restock.',
                  ),
                ),
            ],
            if (!gk.isOperator) ...[
              const SizedBox(height: 14),
              _BentoLedger3Slot(x.d),
            ],
            const SizedBox(height: 14),
            _BentoPengiriman(x),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BentoRincianItemCard extends StatelessWidget {
  const _BentoRincianItemCard(this.x, {required this.allowEdit});
  final _Detail x;
  final bool allowEdit;

  @override
  Widget build(BuildContext context) {
    final inv = x.d.invoice;
    final items = x.d.items;
    final hargaTerlihat = !gk.isOperator;
    final bayar = inv.totalAkhir - x.d.remainingBalance;
    final warna = <String>[];
    for (final it in items) {
      for (final w in [it.warnaSablon, it.warnaSablon2]) {
        if (w == null) continue;
        for (final part in w.split(',')) {
          final s = part.trim();
          if (s.isNotEmpty && s != '-' && !warna.contains(s)) warna.add(s);
        }
      }
    }
    Color inkColor(String nama) {
      final s = nama.toLowerCase();
      if (s.contains('merah') || s.contains('red') || s.contains('crimson')) return GK.red;
      if (s.contains('biru') || s.contains('blue') || s.contains('navy')) return GK.sky;
      if (s.contains('hijau') || s.contains('green')) return GK.ok;
      if (s.contains('kuning') || s.contains('emas') || s.contains('gold') || s.contains('amber')) return GK.amberMid;
      return GK.ink;
    }

    final sablonSummary = items.any((i) => (i.printSablon ?? '').isNotEmpty && i.printSablon != 'Polos')
        ? items.firstWhere((i) => (i.printSablon ?? '').isNotEmpty && i.printSablon != 'Polos').printSablon!
        : 'Cup Polos';

    return Container(
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Rincian Paket Item',
                          style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w700, color: GK.ink),
                        ),
                      ),
                      if (warna.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: GK.segBg,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: GK.line),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final w in warna.take(3))
                                Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(right: 4),
                                  decoration: BoxDecoration(color: inkColor(w), shape: BoxShape.circle),
                                ),
                              Text('${warna.length} Warna', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.ink)),
                            ],
                          ),
                        ),
                      if (allowEdit) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(99),
                          onTap: () => tambahBarangSheet(context, inv),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(color: GK.amberSoft, borderRadius: BorderRadius.circular(99)),
                            child: Text('+ SKU', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.amber)),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Text(sablonSummary, style: TextStyle(fontSize: 11.5, color: GK.muted))),
                      if ((inv.deadlineTanggal ?? '').isNotEmpty)
                        Text(
                          'DL: ${tglDari(normalTanggal(inv.deadlineTanggal!))}',
                          style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.red),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, c) {
                      final halfW = (c.maxWidth - 8) / 2;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final it in items)
                            SizedBox(
                              width: items.length == 1 ? c.maxWidth : halfW,
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: GK.segBg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: GK.line),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      it.itemType == 'TUTUP' ? 'Tutup / Lid' : 'Body Cup',
                                      style: TextStyle(fontSize: 10.5, color: GK.muted),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      it.namaBarang,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink, height: 1.25),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      hargaTerlihat ? '${angka(it.qty)} pcs × ${rp(it.hargaSatuan)}' : '${angka(it.qty)} pcs',
                                      style: TextStyle(fontSize: 11, color: GK.muted),
                                    ),
                                    if (hargaTerlihat) ...[
                                      const SizedBox(height: 6),
                                      Text(rp(it.subtotal), style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.ink)),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  for (final t in x.tugas) ...[
                    const SizedBox(height: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => bukaRute(context, 'tugas:${t.id}'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: GK.skySoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: GK.sky.withValues(alpha: 0.25)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.precision_manufacturing_rounded, size: 17, color: GK.sky),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Tugas ${t.nomorTask} · ${t.status}${(t.operator ?? '').isNotEmpty ? ' · ${t.operator}' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink),
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, size: 18, color: GK.muted),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if ((inv.catatan ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: GK.segBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: GK.line),
                      ),
                      child: Text(
                        'Catatan: ${(inv.catatan ?? '').trim()}',
                        style: TextStyle(fontSize: 11.5, color: GK.muted, height: 1.35),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (hargaTerlihat) ...[
              SizedBox(
                height: 14,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Column(children: [
                      Expanded(child: Container(color: GK.surface)),
                      Expanded(child: Container(color: const Color(0xFFFDF2F4))),
                    ]),
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: CustomPaint(painter: _OrderDashedPainter(GK.line)),
                      ),
                    ),
                    Positioned(
                      left: -7,
                      child: Container(width: 14, height: 14, decoration: BoxDecoration(color: GK.ground, shape: BoxShape.circle, border: Border.all(color: GK.line))),
                    ),
                    Positioned(
                      right: -7,
                      child: Container(width: 14, height: 14, decoration: BoxDecoration(color: GK.ground, shape: BoxShape.circle, border: Border.all(color: GK.line))),
                    ),
                  ],
                ),
              ),
              Container(
                color: const Color(0xFFFDF2F4),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Grand Total', style: TextStyle(fontSize: 10.5, color: GK.muted)),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(rp(inv.totalAkhir), style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink)),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text('Terbayar', style: TextStyle(fontSize: 10.5, color: GK.muted)),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(rp(bayar), style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.okDeep)),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('Sisa Piutang', style: TextStyle(fontSize: 10.5, color: GK.red)),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(rp(x.d.remainingBalance), style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.red)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BentoLedger3Slot extends StatelessWidget {
  const _BentoLedger3Slot(this.d);
  final InvoiceWithDetails d;

  @override
  Widget build(BuildContext context) {
    final bayar = d.payments.where((p) => p.metode != 'Kredit Retur').toList();
    final total = d.invoice.totalAkhir;
    final terbayar = total - d.remainingBalance;
    final pct = total <= 0 ? 0 : (terbayar / total * 100).round().clamp(0, 100);
    final lunas = d.remainingBalance <= 0.5;
    final rekUtama = gk.rekening.utama;
    final slot1 = bayar.isNotEmpty ? bayar[0] : null;
    final slot2 = bayar.length > 1 ? bayar[1] : null;
    final slot3 = bayar.length > 2 ? bayar[2] : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Ledger Pembayaran (3 Slot)',
                  style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: GK.okSoft, borderRadius: BorderRadius.circular(99)),
                child: Text(
                  'Terbayar $pct% (Slot ${bayar.length}/3)',
                  style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: GK.okDeep),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Slot 3 Peek Card
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 6),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
            decoration: BoxDecoration(
              color: GK.grid,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Slot 3 · Pelunasan', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.muted)),
                Text(
                  slot3 == null ? 'Belum Terisi' : '${rp(slot3.jumlah)} · ${tglDari(normalTanggal(slot3.tanggal))}',
                  style: TextStyle(fontSize: 11, fontWeight: slot3 == null ? FontWeight.w500 : FontWeight.w700, color: slot3 == null ? GK.muted : GK.okDeep),
                ),
              ],
            ),
          ),
          // Slot 2 Peek Card (overlapping Slot 3)
          Transform.translate(
            offset: const Offset(0, -10),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 6),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
              decoration: BoxDecoration(
                color: const Color(0xFFFDF2F4),
                border: Border.all(color: GK.red.withValues(alpha: 0.15)),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Slot 2 · Termin', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.red)),
                  Text(
                    slot2 == null ? 'Belum Terisi' : '${rp(slot2.jumlah)} · ${tglDari(normalTanggal(slot2.tanggal))}',
                    style: TextStyle(fontSize: 11, fontWeight: slot2 == null ? FontWeight.w500 : FontWeight.w700, color: GK.red),
                  ),
                ],
              ),
            ),
          ),
          // Slot 1 Front Crimson Wallet Card (overlapping Slot 2)
          Transform.translate(
            offset: const Offset(0, -20),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [GK.red, GK.redDeep],
                ),
                boxShadow: const [BoxShadow(color: Color(0x389B0B24), blurRadius: 18, offset: Offset(0, 8))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(99)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('BANK', style: TextStyle(fontFamily: GK.font, fontSize: 10, fontWeight: FontWeight.w800, color: GK.sky)),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  slot1?.metode ?? rekUtama?.nama ?? 'Belum Ada Pembayaran',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.ink),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(99)),
                        child: Text('Slot 1 · DP', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              slot1 == null ? 'Belum Ada Pembayaran' : 'Nominal Terbayar (Slot 1)',
                              style: const TextStyle(fontSize: 11, color: Color(0xCCFFFFFF)),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              rp(slot1?.jumlah ?? 0),
                              style: TextStyle(fontFamily: GK.font, fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                            ),
                            if (slot1 != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Tgl: ${tglDari(normalTanggal(slot1.tanggal))}${tandaOleh(slot1.oleh)}',
                                style: const TextStyle(fontSize: 11, color: Color(0xD9FFFFFF)),
                              ),
                              if ((slot1.buktiPath ?? '').isNotEmpty) ...[
                                const SizedBox(height: 4),
                                GestureDetector(
                                  onTap: () => lihatFotoBukti(context, slot1.buktiPath!, judul: 'Bukti Slot 1'),
                                  child: const Text(
                                    'Lihat Bukti TF ↗',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white, decoration: TextDecoration.underline, decorationColor: Colors.white),
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                      if (!lunas)
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => catatBayarSheet(context, d),
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(color: GK.redSoft, borderRadius: BorderRadius.circular(12)),
                            alignment: Alignment.center,
                            child: Text('+ Catat Bayar', style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.red)),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => bukaRute(context, 'rekening'),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: GK.amberSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x4DD97706)),
              ),
              child: Row(
                children: [
                  Icon(Icons.account_balance_outlined, size: 17, color: GK.amber),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      rekUtama == null
                          ? 'Rekening Utama belum diatur · Ketuk untuk atur'
                          : 'Rekening Tujuan: ${rekUtama.nama} (${rekUtama.nomorRekening})',
                      style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.amber),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: GK.amber),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BentoPengiriman extends StatelessWidget {
  const _BentoPengiriman(this.x);
  final _Detail x;

  @override
  Widget build(BuildContext context) {
    final sj = x.d.suratJalan;
    final inv = x.d.invoice;
    final terkirim = inv.tanggalKirim != null;
    final kiriman = gk.repo.kirimanSebagian(inv.id);
    final totalQty = x.d.items.fold<int>(0, (a, i) => a + i.qty);
    final terkirimQty = kiriman.isNotEmpty
        ? kiriman.fold<int>(0, (a, s) => a + (s.rincian?.values.fold<int>(0, (p, q) => p + q) ?? 0))
        : (terkirim ? totalQty : 0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pengiriman & Surat Jalan',
                  style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w700, color: GK.ink),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: GK.okSoft, borderRadius: BorderRadius.circular(99)),
                child: Text(
                  '${angka(terkirimQty)} / ${angka(totalQty)} pcs',
                  style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.okDeep),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (kiriman.isNotEmpty)
            for (final k in kiriman) ...[
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => ekspedisiSheet(context, inv.id, sj: k),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: GK.segBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: GK.line),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: GK.red, borderRadius: BorderRadius.circular(10)),
                        child: Text(
                          (k.ekspedisi ?? k.namaKurir ?? 'SJ').split(' ').first.toUpperCase().substring(0, (k.ekspedisi ?? k.namaKurir ?? 'SJ').split(' ').first.length.clamp(1, 3)),
                          style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(k.nomorSuratJalan, style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink)),
                            Text('${k.tanggal} · ${angka(k.rincian?.values.fold<int>(0, (p, q) => p + q) ?? 0)} pcs', style: TextStyle(fontSize: 11, color: GK.muted)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: k.status == 'DITERIMA' ? GK.okSoft : GK.skySoft, borderRadius: BorderRadius.circular(99)),
                        child: Text(
                          k.status == 'DITERIMA' ? 'Selesai POD' : 'Dikirim',
                          style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: k.status == 'DITERIMA' ? GK.okDeep : GK.sky),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ]
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: GK.segBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: GK.line),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: terkirim ? GK.ok : GK.red, borderRadius: BorderRadius.circular(10)),
                    child: Icon(terkirim ? Icons.check_rounded : Icons.local_shipping_outlined, size: 18, color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sj == null
                              ? (gk.repo.siapDikirim(inv) ? 'Siap Dibuatkan Surat Jalan' : 'Belum Ada Surat Jalan')
                              : sj.nomorSuratJalan,
                          style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink),
                        ),
                        Text(
                          (sj?.namaKurir ?? '').isNotEmpty ? 'Kurir: ${sj!.namaKurir} · Ongkir ${rp(x.ongkir)}' : 'Ongkir pesanan: ${rp(x.ongkir)}',
                          style: TextStyle(fontSize: 11, color: GK.muted),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: terkirim ? GK.okSoft : GK.amberSoft, borderRadius: BorderRadius.circular(99)),
                    child: Text(
                      terkirim ? (sj != null && sjDiterima(sj) ? 'Selesai POD' : 'Dikirim') : 'Menunggu',
                      style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: terkirim ? GK.okDeep : GK.amber),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!terkirim && gk.repo.siapDikirim(inv))
                GkButton('Kirim', kind: BtnKind.outline, small: true, icon: Icons.two_wheeler_rounded, onTap: () => suratJalanSheet(context, x.d)),
              if (!gk.isOperator && inv.tanggalKirim == null && gk.repo.qtySiapKirim(inv).isNotEmpty)
                GkButton('Kirim sebagian', kind: BtnKind.outline, small: true, icon: Icons.local_shipping_outlined, onTap: () => kirimSebagianSheet(context, x.d)),
              if (terkirim && sj != null && !sjDiterima(sj))
                GkButton('Diterima', kind: BtnKind.tonal, small: true, icon: Icons.check_rounded, onTap: () => terimaSheet(context, sj)),
              if (terkirim)
                GkButton('Retur', kind: BtnKind.outline, small: true, icon: Icons.assignment_return_outlined, onTap: () => returSheet(context, x.d)),
              GkButton('Ongkir', kind: BtnKind.outline, small: true, icon: Icons.add_rounded, onTap: () => ongkirSheet(context, inv)),
            ],
          ),
        ],
      ),
    );
  }
}

class _OrderDashedPainter extends CustomPainter {
  _OrderDashedPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color..strokeWidth = 1;
    final y = size.height / 2;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, y), Offset((x + 4).clamp(0, size.width), y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _OrderDashedPainter oldDelegate) => oldDelegate.color != color;
}

class _Putih extends StatelessWidget {
  const _Putih(this.v, this.l);
  final String v, l;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Colors.white))),
        Text(l, style: TextStyle(color: GK.onRed, fontSize: 12)),
      ]);
}

class _Laba extends StatelessWidget {
  const _Laba(this.l);
  final LabaPesanan l;

  @override
  Widget build(BuildContext context) => GkCard(
        leaf: true,
        child: Column(children: [
          KV('Penjualan', rp(l.pendapatan)),
          KV('Modal barang (FIFO)', '− ${rp(l.hppBarang)}'),
          if (l.jasaSablon > 0) KV('Jasa sablon', '− ${rp(l.jasaSablon)}'),
          if (l.ongkirKirim > 0) KV('Ongkir', '− ${rp(l.ongkirKirim)}'),
          if (l.feeMarketing > 0) KV('Fee marketing (saat lunas)', '− ${rp(l.feeMarketing)}'),
          if (l.kerugian > 0) KV('Rugi (scrap/retur)', '− ${rp(l.kerugian)}'),
          Padding(padding: EdgeInsets.symmetric(vertical: 6), child: gkDivider),
          Row(children: [
            const Expanded(child: Text('Laba bersih pesanan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            Text(rp(l.laba), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 8),
          Row(children: [Expanded(child: Text('Margin', style: tSmall)), MarginBadge(l.marginPersen, label: true)]),
        ]),
      );
}

/// Bar bawah untuk draft / menunggu Owner / batal.
class _BarKhusus extends StatelessWidget {
  const _BarKhusus(this.x);
  final _Detail x;

  @override
  Widget build(BuildContext context) {
    final inv = x.d.invoice;
    final t = tahapInvoice(inv);
    if (gk.isOperator || t == Tahap.batal) return const SizedBox.shrink();
    if (t == Tahap.approval) {
      if (!gk.isOwner) {
        return const StickyBar(children: [GkBanner(icon: Icons.verified_user_rounded, soft: Soft.ink, text: 'Menunggu persetujuan Owner.')]);
      }
      return StickyBar(children: [
        Row(children: [
          Expanded(
            flex: 10,
            child: GkButton('Tolak', kind: BtnKind.outline, onTap: () async {
              final ok = await confirmDialog(context, title: 'Tolak pesanan?', message: 'Stok yang direservasi dilepas.', yes: 'Tolak', danger: true);
              if (ok && context.mounted) await gk.act(context, (r) => r.rejectInvoice(inv.id), done: 'Pesanan ditolak');
            }),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 13,
            child: GkButton('Setujui', icon: Icons.verified_rounded, onTap: () => gk.act(context, (r) => r.approveInvoice(inv.id), done: 'Pesanan disetujui')),
          ),
        ]),
      ]);
    }
    // Draft
    return StickyBar(children: [
      Row(children: [
        Expanded(
          flex: 10,
          child: GkButton('Hapus draft', kind: BtnKind.outline, onTap: () async {
            final ok = await confirmDialog(context, title: 'Hapus draft?', message: 'Draft ini dihapus dari semua HP.', yes: 'Hapus', danger: true);
            if (ok && context.mounted) {
              final hasil = await gk.act(context, (r) async {
                await r.deleteDraftInvoice(inv.id);
                return true;
              }, done: 'Draft dihapus');
              if (hasil == true && context.mounted) Navigator.pop(context);
            }
          }),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 13,
          child: GkButton('Konfirmasi', icon: Icons.check_rounded, onTap: () => gk.act(
                context,
                (r) async {
                  await r.pastikanStokInvoice(inv.id);
                  await r.confirmDraftInvoice(inv.id, dpDiterima: false);
                },
                done: 'Pesanan dikonfirmasi · stok direservasi',
              )),
        ),
      ]),
    ]);
  }
}

class _Menu extends StatelessWidget {
  const _Menu(this.x);
  final _Detail x;

  @override
  Widget build(BuildContext context) {
    final t = tahapInvoice(x.d.invoice);
    final inv = x.d.invoice;
    return PopupMenuButton<String>(
      tooltip: 'Menu lainnya',
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (v) async {
        if (v == 'jurnal') bukaRute(context, 'jurnal:${inv.nomorInvoice}');
        if (v == 'batal') batalDialog(context, x.d);
        if (v == 'wa') kirimWaSheet(context, x.d);
        if (v == 'ringkasan') {
          showGkSheet<void>(
            context,
            title: 'Muatan, Laba & Riwayat',
            builder: (_) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _KardusPesanan(x.d),
                if (!gk.isOperator && gk.lihatSemua && x.laba != null) ...[
                  const SectionHeader('Laba pesanan', trailing: OwnerTag()),
                  _Laba(x.laba!),
                ],
                if (!gk.isOperator) TugasSection(refTipe: refInvoice, refId: inv.id),
                if (x.riwayat.isNotEmpty) ...[
                  const SectionHeader('Riwayat'),
                  RiwayatList(x.riwayat.take(15).toList()),
                ],
              ],
            ),
          );
        }
        if (v == 'deadline') _ubahDeadline(context, inv);
        if (v == 'retur') returSheet(context, x.d);
        if (v == 'hapus_selesai') {
          final ok = await confirmDialog(
            context,
            title: 'Hapus invoice selesai?',
            message: 'Invoice ${inv.nomorInvoice} akan dihapus permanen dari arsip.',
            yes: 'Hapus',
            danger: true,
          );
          if (ok && context.mounted) {
            await gk.act(context, (r) => r.deleteCompletedInvoice(inv.id), done: 'Invoice dihapus');
            if (context.mounted) Navigator.pop(context);
          }
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'ringkasan', child: Text('Muatan, laba & riwayat')),
        if (!gk.isOperator) const PopupMenuItem(value: 'jurnal', child: Text('Lihat jurnal')),
        if (!gk.isOperator) const PopupMenuItem(value: 'wa', child: Text('Kirim via WhatsApp')),
        if (!gk.isOperator && t != Tahap.batal && t != Tahap.draft)
          const PopupMenuItem(value: 'deadline', child: Text('Ubah deadline')),
        if (!gk.isOperator && (t == Tahap.dikirim || t == Tahap.lunas))
          const PopupMenuItem(value: 'retur', child: Text('Retur barang')),
        if (!gk.isOperator && t != Tahap.batal && t != Tahap.draft && t != Tahap.lunas)
          PopupMenuItem(value: 'batal', child: Text('Batalkan pesanan', style: TextStyle(color: GK.redDeep))),
        if (!gk.isOperator && t == Tahap.batal && !gk.db.store.payments.values.any((p) => p.invoiceId == inv.id))
          PopupMenuItem(value: 'hapus_selesai', child: Text('Hapus dari arsip', style: TextStyle(color: GK.redDeep))),
      ],
    );
  }

  /// Tanggal awal pemilih tidak boleh sebelum firstDate (30 hari lalu), kalau tidak showDatePicker gagal.
  static DateTime _awal(DateTime? d, DateTime now) {
    final min = now.subtract(const Duration(days: 30));
    return d == null || d.isBefore(min) ? now : d;
  }

  static Future<void> _ubahDeadline(BuildContext context, InvoiceEntity inv) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _awal(parseTgl(normalTanggal(inv.deadlineTanggal ?? '')), now),
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && context.mounted) {
      // Format sama dengan Buat invoice & app Kotlin: dd/MM/yyyy.
      final dateStr = '${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}';
      await gk.act(context, (r) => r.updateInvoiceDeadline(inv.id, dateStr), done: 'Deadline diperbarui');
    }
  }

}

void _opsiPdf(BuildContext context, InvoiceWithDetails d, IndopackRepository r) {
  showGkSheet<void>(
    context,
    title: 'PDF ${d.invoice.nomorInvoice}',
    builder: (ctx) => GkList(children: [
      GkTile(
        leading: const IconBox(Icons.print_rounded, soft: Soft.amber),
        title: 'Cetak / Preview Invoice',
        sub: 'Buka dialog cetak atau simpan PDF',
        onTap: () {
          Navigator.pop(ctx);
          PdfService.printInvoicePdf(d, profile: r.getCompanyProfile(), template: InvoiceTemplate.load(localDb: gk.local, profile: r.getCompanyProfile(), utama: gk.rekening.utama));
        },
      ),
      GkTile(
        leading: const IconBox(Icons.share_rounded, soft: Soft.sky),
        title: 'Bagikan Invoice',
        sub: 'Kirim file PDF lewat WhatsApp, email, dll.',
        onTap: () {
          Navigator.pop(ctx);
          PdfService.shareInvoicePdf(d, profile: r.getCompanyProfile(), template: InvoiceTemplate.load(localDb: gk.local, profile: r.getCompanyProfile(), utama: gk.rekening.utama));
        },
      ),
      const Divider(),
      GkTile(
        leading: const IconBox(Icons.request_quote_outlined, soft: Soft.red),
        title: 'Cetak Penawaran (Quotation)',
        sub: 'Format resmi penawaran harga ke customer (1:1 Odoo)',
        onTap: () {
          Navigator.pop(ctx);
          final qData = QuotationData.fromInvoice(d);
          final qTpl = QuotationTemplate.load(localDb: gk.local, profile: r.getCompanyProfile(), utama: gk.rekening.utama);
          PdfService.printQuotationPdf(data: qData, template: qTpl);
        },
      ),
      GkTile(
        leading: const IconBox(Icons.share_rounded, soft: Soft.red),
        title: 'Bagikan Penawaran (Quotation)',
        sub: 'Kirim PDF Penawaran Harga resmi ke customer',
        onTap: () {
          Navigator.pop(ctx);
          final qData = QuotationData.fromInvoice(d);
          final qTpl = QuotationTemplate.load(localDb: gk.local, profile: r.getCompanyProfile(), utama: gk.rekening.utama);
          PdfService.shareQuotationPdf(data: qData, template: qTpl);
        },
      ),
      GkTile(
        leading: const IconBox(Icons.tune_rounded, soft: Soft.gray),
        title: 'Pengaturan Template Penawaran',
        sub: 'Ubah S&K, masa berlaku, dan rekening penawaran',
        onTap: () {
          Navigator.pop(ctx);
          _editTemplatePenawaranSheet(context, r);
        },
      ),
      if (r.db.store.suratJalans.values.any((s) => s.invoiceId == d.invoice.id)) ...[
        const Divider(),
        GkTile(
          leading: const IconBox(Icons.local_shipping_rounded, soft: Soft.ok),
          title: 'Cetak Surat Jalan',
          sub: 'Format resmi pengiriman barang',
          onTap: () {
            Navigator.pop(ctx);
            final sj = r.db.store.suratJalans.values.firstWhere((s) => s.invoiceId == d.invoice.id);
            PdfService.printSuratJalanPdf(
              suratJalan: sj,
              invoice: d.invoice,
              customer: d.customer,
              items: d.items,
              profile: r.getCompanyProfile(),
            );
          },
        ),
        GkTile(
          leading: const IconBox(Icons.share_rounded, soft: Soft.ok),
          title: 'Bagikan Surat Jalan',
          sub: 'Kirim PDF surat jalan ke kurir / customer',
          onTap: () {
            Navigator.pop(ctx);
            final sj = r.db.store.suratJalans.values.firstWhere((s) => s.invoiceId == d.invoice.id);
            PdfService.shareSuratJalanPdf(
              suratJalan: sj,
              invoice: d.invoice,
              customer: d.customer,
              items: d.items,
              profile: r.getCompanyProfile(),
            );
          },
        ),
      ],
    ]),
  );
}

void _editTemplatePenawaranSheet(BuildContext context, IndopackRepository r) {
  final current = QuotationTemplate.load(localDb: gk.local, profile: r.getCompanyProfile(), utama: gk.rekening.utama);
  final berlakuCtrl = TextEditingController(text: '${current.masaBerlakuHari}');
  final bankCtrl = TextEditingController(text: current.bankName);
  final rekCtrl = TextEditingController(text: current.accountNumber);
  final anCtrl = TextEditingController(text: current.accountHolder);
  final catatanRekCtrl = TextEditingController(text: current.catatanRekening);
  final ttdNamaCtrl = TextEditingController(text: current.namaPenandatangan);
  final ttdJabatanCtrl = TextEditingController(text: current.jabatanPenandatangan);
  final skList = List<String>.from(current.syaratKetentuan);

  showGkSheet<void>(
    context,
    title: 'Template Penawaran (Quotation)',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Pengaturan format resmi penawaran harga (Quotation) ke customer.', style: tSmall),
        gap10,
        Two(
          GkField(label: 'Masa berlaku (hari)', controller: berlakuCtrl, keyboard: TextInputType.number, white: true),
          GkField(label: 'Bank tujuan', controller: bankCtrl, white: true),
        ),
        gap10,
        Two(
          GkField(label: 'Nomor rekening', controller: rekCtrl, white: true),
          GkField(label: 'Atas nama rekening', controller: anCtrl, white: true),
        ),
        gap10,
        GkField(label: 'Catatan keamanan rekening', controller: catatanRekCtrl, lines: 2, white: true),
        gap10,
        Two(
          GkField(label: 'Nama penandatangan', controller: ttdNamaCtrl, white: true),
          GkField(label: 'Jabatan penandatangan', controller: ttdJabatanCtrl, white: true),
        ),
        const SectionHeader('Syarat & Ketentuan'),
        for (var i = 0; i < skList.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 20, child: Text('${i + 1}.', style: tB)),
                Expanded(
                  child: TextFormField(
                    initialValue: skList[i],
                    maxLines: null,
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                    onChanged: (v) => skList[i] = v,
                  ),
                ),
              ],
            ),
          ),
        gap10,
        GkButton('Simpan Template', wide: true, onTap: () async {
          final updated = QuotationTemplate(
            companyName: current.companyName,
            tagline: current.tagline,
            street: current.street,
            cityPostal: current.cityPostal,
            phone: current.phone,
            instagram: current.instagram,
            bankName: bankCtrl.text.trim(),
            accountNumber: rekCtrl.text.trim(),
            accountHolder: anCtrl.text.trim(),
            catatanRekening: catatanRekCtrl.text.trim(),
            masaBerlakuHari: int.tryParse(berlakuCtrl.text) ?? 14,
            syaratKetentuan: skList.where((s) => s.trim().isNotEmpty).toList(),
            namaPenandatangan: ttdNamaCtrl.text.trim(),
            jabatanPenandatangan: ttdJabatanCtrl.text.trim(),
            kotaTtd: current.kotaTtd,
          );
          await QuotationTemplate.save(gk.local, updated);
          if (ctx.mounted) Navigator.pop(ctx);
          if (context.mounted) toast(context, 'Template penawaran berhasil disimpan');
        }),
      ]);
    }),
  );
}

/// Perkiraan selesai produksi melewati deadline pesanan.
bool telatDeadline(DateTime? selesai, String? deadline) =>
    selesai != null && (deadline ?? '').isNotEmpty && isoTgl(selesai).compareTo(normalTanggal(deadline!)) > 0;

/// Tambah barang ke pesanan berjalan: polos/tutup diambil dari stok, sablon jadi tugas produksi baru.
Future<void> tambahBarangSheet(BuildContext context, InvoiceEntity inv) {
  final produk = gk.repo.getAllProducts().where((p) => !p.isArchived).toList()..sort((a, b) => a.namaBarang.compareTo(b.namaBarang));
  ProductEntity? p;
  var qty = 1000, harga = 0, sablon = false;
  final warna = TextEditingController();
  Future<void> pilih(ProductEntity x, void Function(void Function()) set) async {
    final khusus = await gk.repo.getCustomerPriceForProduct(inv.customerId, x.kodeBarang);
    set(() {
      p = x;
      sablon = x.kategori.toUpperCase() != 'TUTUP';
      qty = x.kategori.toUpperCase() == 'TUTUP' ? qty : (x.moq > 0 ? x.moq : qty);
      harga = ((khusus != null && khusus > 0) ? khusus : (x.hargaJual > 0 ? x.hargaJual : x.harga)).round();
    });
  }

  return showGkSheet<void>(
    context,
    title: 'Tambah barang',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final tutup = p != null && p!.kategori.toUpperCase() == 'TUTUP';
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Masuk ke ${inv.nomorInvoice}. Total, sisa tagihan, dan ACC margin dihitung ulang.', style: tSmall),
        gap10,
        DropdownButtonFormField<String>(
          initialValue: p?.kodeBarang,
          isExpanded: true,
          decoration: InputDecoration(labelText: 'Barang', filled: true, fillColor: GK.surface, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
          items: [for (final x in produk) DropdownMenuItem(value: x.kodeBarang, child: Text('${x.namaBarang} · stok ${angka(x.stockQty)}', overflow: TextOverflow.ellipsis))],
          onChanged: (k) => pilih(produk.firstWhere((x) => x.kodeBarang == k), set),
        ),
        gap10,
        if (!tutup)
          SegmentedTabs<bool>(items: const [(false, 'Polos (dari stok)'), (true, 'Disablon (produksi)')], value: sablon, onChanged: (v) => set(() => sablon = v)),
        if (sablon && !tutup) ...[gap10, GkField(label: 'Warna sablon', controller: warna, white: true)],
        gap10,
        Two(
          GkCounter(label: 'Qty', value: qty, step: 100, min: 1, white: true, format: angka, onChanged: (v) => set(() => qty = v)),
          GkCounter(label: 'Harga / pcs', value: harga, step: 10, min: 0, white: true, format: angka, onChanged: (v) => set(() => harga = v)),
        ),
        gap10,
        Text('Subtotal ${rp(qty * harga.toDouble())}', style: tB),
        const SizedBox(height: 16),
        GkButton('Tambah ke pesanan', icon: Icons.add_rounded, wide: true, onTap: p == null || harga <= 0
            ? null
            : () async {
                final x = p!;
                final ok = await gk.act(ctx, (r) async {
                  await r.pastikanStokCukup({x.kodeBarang: qty});
                  await r.tambahBarangPesanan(
                    inv.id,
                    InvoiceItemEntity(
                      id: '',
                      invoiceId: inv.id,
                      no: 0,
                      kodeBarang: x.kodeBarang,
                      namaBarang: x.namaBarang,
                      qty: qty,
                      hargaSatuan: harga.toDouble(),
                      subtotal: qty * harga.toDouble(),
                      printSablon: tutup || !sablon ? 'Polos' : 'Sablon 1 sisi',
                      warnaSablon: sablon && !tutup && warna.text.trim().isNotEmpty ? warna.text.trim() : null,
                      itemType: tutup ? 'TUTUP' : 'BODY',
                    ),
                  );
                  return true;
                }, done: 'Barang ditambahkan ke ${inv.nomorInvoice}');
                if (ok == true && ctx.mounted) Navigator.pop(ctx);
              }),
      ]);
    }),
  );
}

/// Kardus & ongkir pesanan: koli dari data kardus barang, berat tertagih = max(berat asli, volumetrik).
class _KardusPesanan extends StatefulWidget {
  const _KardusPesanan(this.d);
  final InvoiceWithDetails d;

  @override
  State<_KardusPesanan> createState() => _KardusPesananState();
}

class _KardusPesananState extends State<_KardusPesanan> {
  @override
  Widget build(BuildContext context) {
    final koli = gk.repo.kardusPesanan(widget.d.invoice.id);
    if (koli.isEmpty) return const SizedBox.shrink();
    String susunan(int dus, int pack) => [if (dus > 0) '$dus dus', if (pack > 0) '$pack pack'].join(' + ');
    final dus = koli.fold(0, (a, k) => a + k.koli), pack = koli.fold(0, (a, k) => a + k.pack);
    final berat = koli.fold(0.0, (a, k) => a + k.beratKg);
    final vol = koli.fold(0.0, (a, k) => a + k.volumeCm3) / 1e6;
    final kurang = koli.where((k) => !k.produk.dusLengkap).map((k) => k.produk.namaBarang).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader('Muatan', trailing: Text(susunan(dus, pack), style: tSmall)),
      GkCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final k in koli) KV(k.produk.namaBarang, '${angka(k.qty)} pcs · ${susunan(k.koli, k.pack)}'),
          const Divider(),
          KV('Berat', '${desimal(berat)} kg', strong: true),
          KV('Volume', '${vol.toStringAsFixed(3)} m³', strong: true),
          if (kurang.isNotEmpty) ...[
            gap10,
            GkBanner(icon: Icons.straighten_rounded, soft: Soft.amber, text: 'Ukuran/berat kardus belum diisi: ${kurang.join(', ')}. Isi di data barang supaya berat & volume akurat.'),
          ] else if (gk.repo.beratPerkiraan(widget.d.invoice.id) case final p when p.isNotEmpty) ...[
            gap10,
            GkBanner(
                icon: Icons.scale_outlined,
                soft: Soft.amber,
                text: 'Berat masih perkiraan (${p.map((x) => x.namaBarang).take(3).join(', ')}). Timbang 1 dus penuh dan isi di Kemasan supaya label sama dengan timbangan ekspedisi.'),
          ],
          gap10,
          Wrap(spacing: 8, runSpacing: 8, children: [
            GkButton('Cetak label dus', icon: Icons.label_outline_rounded, kind: BtnKind.outline, small: true, onTap: () async {
              await cetakLabelDus(
                  context,
                  invoice: widget.d.invoice,
                  customer: widget.d.customer,
                  koli: koliDariBarang(koli, ditimbang: gk.repo.kodeDitimbang()),
                  aturan: gk.repo.aturanUntukEkspedisi(null));
            }),
            GkButton('Ekspedisi (opsional)', icon: Icons.local_shipping_outlined, kind: BtnKind.text, small: true, onTap: () => ekspedisiSheet(context, widget.d.invoice.id)),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
    ]);
  }
}

