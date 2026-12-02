// Surat jalan (artboard C-SuratJalanList) & notifikasi (B-Notifikasi).
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/helpers.dart' show Formatters;
import '../../core/indopack_repository.dart';
import '../../core/pdf_service.dart';
import '../app.dart';
import '../bukti.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/indopack_bento_kit.dart';
import 'ongkir_sheet.dart';
import '../../core/kemas.dart' show volumeKoli;
import 'order_sheets.dart' show kirimSebagianSheet, suratJalanSheet;

/// Status surat jalan disimpan di `catatan` (sama dengan Kotlin): Kurir Belum Diisi → Siap Muat → DITERIMA.
bool sjDiterima(SuratJalanEntity s) => s.catatan == 'DITERIMA' || s.diterimaTanggal != null;
bool sjJalan(SuratJalanEntity s) => !sjDiterima(s) && (s.namaKurir ?? '').trim().isNotEmpty;

/// Satu surat jalan: data di atas, tombol di bawah. Dulu sejajar dalam satu baris, sehingga nama dan nomor
/// terjepit jadi satu huruf per baris di layar HP.
class _KartuSuratJalan extends StatelessWidget {
  const _KartuSuratJalan(this.s);
  final SuratJalanEntity s;

  @override
  Widget build(BuildContext context) {
    final diterima = sjDiterima(s);
    final ongkirBelumDicatat = (s.ongkir ?? 0) > 0 && (s.kasOngkirId ?? '').isEmpty;
    final keterangan = [
      if (diterima) ...[
        if ((s.namaPenerima ?? '').isNotEmpty) 'Diterima ${s.namaPenerima}',
        if (s.diterimaTanggal != null) tglPendek(DateTime.fromMillisecondsSinceEpoch(s.diterimaTanggal!)),
      ] else ...[
        s.ekspedisi ?? s.namaKurir ?? '-',
        if ((s.noResi ?? '').isNotEmpty) 'resi ${s.noResi}',
      ],
    ].join(' · ');
    return GkCard(
      leaf: true,
      onTap: () => bukaRute(context, 'order:${s.invoiceId}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBox(diterima ? Icons.check_rounded : Icons.two_wheeler_rounded, soft: diterima ? Soft.ok : Soft.sky),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(namaCustomer(gk.db.store.invoices[s.invoiceId]?.customerId ?? ''), style: tB, maxLines: 2, overflow: TextOverflow.ellipsis),
              DocNumber(s.nomorSuratJalan),
              if (keterangan.isNotEmpty) Text(keterangan, style: tSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              if (tandaOleh(s.oleh).isNotEmpty) Text(tandaOleh(s.oleh).substring(3), style: tSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
        gap10,
        Wrap(spacing: 8, runSpacing: 8, children: [
          GkButton(ongkirBelumDicatat ? 'Catat ongkir' : 'Ekspedisi', kind: BtnKind.outline, small: true, icon: Icons.local_shipping_outlined, onTap: () => ekspedisiSheet(context, s.invoiceId, sj: s)),
          GkButton('PDF', kind: BtnKind.outline, small: true, icon: Icons.picture_as_pdf_outlined, onTap: () => _cetakSj(context, s)),
          if (!diterima && (s.fotoKurir ?? '').isNotEmpty)
            GkButton('Foto kurir', kind: BtnKind.outline, small: true, icon: Icons.photo_camera_back_outlined, onTap: () => lihatFotoBukti(context, s.fotoKurir!, judul: 'Kurir ${s.nomorSuratJalan}')),
          if (diterima && (s.buktiFotoPath ?? '').isNotEmpty)
            GkButton('Foto TTD', kind: BtnKind.outline, small: true, icon: Icons.photo_rounded, onTap: () => lihatFotoBukti(context, s.buktiFotoPath!, judul: 'Foto TTD ${s.nomorSuratJalan}')),
          if (!diterima) GkButton('Diterima', kind: BtnKind.tonal, small: true, icon: Icons.check_rounded, onTap: () => terimaSheet(context, s)),
        ]),
      ]),
    );
  }
}

/// Pesanan yang sebagian barangnya sudah jadi: bisa dikirim dulu, alasan sisanya ditulis.
class _KartuSebagian extends StatelessWidget {
  const _KartuSebagian(this.inv);
  final InvoiceEntity inv;

  @override
  Widget build(BuildContext context) {
    final pcs = gk.repo.qtySiapKirim(inv).values.fold(0, (a, b) => a + b);
    final kurang = gk.repo.kurangStokPolos(inv);
    return GkCard(
      leaf: true,
      onTap: () => bukaRute(context, 'order:${inv.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: DocNumber(inv.nomorInvoice)), const Pill('Sebagian siap', soft: Soft.amber)]),
        const SizedBox(height: 4),
        Text(namaCustomer(inv.customerId), style: tB),
        Text('${angka(pcs)} pcs sudah jadi', style: tSmall),
        if (kurang.isNotEmpty)
          Text('Menunggu stok: ${kurang.entries.map((e) => '${gk.db.store.products[e.key]?.namaBarang ?? e.key} kurang ${angka(e.value)}').join(', ')}', style: tSmall)
        else
          Text('Sisanya masih diproduksi', style: tSmall),
        gap10,
        GkButton('Kirim sebagian', kind: BtnKind.tonal, small: true, icon: Icons.two_wheeler_rounded, onTap: () async {
          final d = await gk.repo.getInvoiceWithDetails(inv.id);
          if (d != null && context.mounted) await kirimSebagianSheet(context, d);
        }),
      ]),
    );
  }
}

class SuratJalanListScreen extends StatefulWidget {
  const SuratJalanListScreen({super.key});

  @override
  State<SuratJalanListScreen> createState() => _SuratJalanListScreenState();
}

enum _TabSj { siap, jalan, diterima }

class _SuratJalanListScreenState extends State<SuratJalanListScreen> {
  _TabSj _tab = _TabSj.siap;

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.db.store.suratJalans.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        // Hanya pesanan yang produksinya selesai (atau polos/tutup) yang bisa dikirim.
        final siap = gk.db.store.invoices.values.where(gk.repo.siapDikirim).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final sebagian = gk.db.store.invoices.values.where(gk.repo.siapSebagian).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final jalan = semua.where(sjJalan).toList();
        final batas = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
        final selesai = semua.where((s) => sjDiterima(s) && (s.diterimaTanggal ?? s.createdAt) >= batas).toList();
        return GkPage(
          title: 'Surat jalan',
          subtitle: '${siap.length + sebagian.length} siap kirim · ${jalan.length} jalan',
          back: true,
          actions: [
            GkIconButton(icon: Icons.checklist_rounded, label: 'Rencana muat (beberapa surat jalan)', onTap: () => _rencanaMuat(context)),
            GkIconButton(icon: Icons.local_shipping_outlined, label: 'Hitung muatan', onTap: () => bandingkanOngkirSheet(context)),
          ],
          children: [
            IndoPackHeroCutoutCard(
              title: 'Logistik & Pengiriman',
              heroValue: '${siap.length + sebagian.length} Siap',
              subtitle: '${jalan.length} armada dalam perjalanan · ${selesai.length} diterima (30 hari)',
              trendLabel: jalan.isNotEmpty ? '${jalan.length} Aktif' : 'Siap Muat',
              metrics: [
                (label: 'Siap Kirim', value: '${siap.length + sebagian.length}'),
                (label: 'Di Jalan', value: '${jalan.length}'),
                (label: 'Diterima', value: '${selesai.length}'),
              ],
            ),
            gap14,
            UnderlineTabs<_TabSj>(
              items: [
                (_TabSj.siap, 'Siap kirim (${siap.length + sebagian.length})'),
                (_TabSj.jalan, 'Jalan (${jalan.length})'),
                (_TabSj.diterima, 'Diterima (${selesai.length})'),
              ],
              value: _tab,
              onChanged: (v) => setState(() => _tab = v),
            ),
            gap14,
            if (_tab == _TabSj.siap && siap.isEmpty && sebagian.isEmpty)
              const EmptyState(icon: Icons.inventory_2_outlined, title: 'Belum ada yang siap kirim', message: 'Pesanan muncul di sini setelah produksinya selesai.'),
            if (_tab == _TabSj.siap) for (final inv in siap) ...[
              GkCard(
                leaf: true,
                onTap: () => bukaRute(context, 'order:${inv.id}'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: DocNumber(inv.nomorInvoice)),
                    Pill(gk.db.store.invoiceItems.values.any((it) => it.invoiceId == inv.id && IndopackRepository.perluProduksi(it)) ? 'Produksi selesai' : 'Ambil dari stok', soft: Soft.ok),
                  ]),
                  const SizedBox(height: 4),
                  Text(namaCustomer(inv.customerId), style: tB),
                  Text(ringkasBarang(inv.id, angka), style: tSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                  gap10,
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    GkButton('Kirim', kind: BtnKind.tonal, small: true, icon: Icons.two_wheeler_rounded, onTap: () async {
                      final d = await gk.repo.getInvoiceWithDetails(inv.id);
                      if (d != null && context.mounted) await suratJalanSheet(context, d);
                    }),
                    // Owner 2026-11-09: surat jalan bisa dicetak begitu produksi selesai. Draft tidak disimpan dan tidak
                    // memakai nomor; nomor resmi terbit saat diserahkan ke kurir (foto kurir wajib).
                    GkButton('Draft SJ', kind: BtnKind.outline, small: true, icon: Icons.picture_as_pdf_outlined, onTap: () => _cetakSj(
                          context,
                          SuratJalanEntity(
                            id: 'DRAFT-${inv.id}',
                            nomorSuratJalan: 'DRAFT',
                            invoiceId: inv.id,
                            tanggal: Formatters.getCurrentDateStr(),
                            status: 'DRAFT',
                            catatan: 'Draft, belum diserahkan ke kurir',
                            rincian: gk.repo.qtySiapKirim(inv),
                            createdAt: DateTime.now().millisecondsSinceEpoch,
                          ),
                        )),
                  ]),
                ]),
              ),
              gap10,
            ],
            if (_tab == _TabSj.siap)
              for (final inv in sebagian) ...[_KartuSebagian(inv), gap10],
            if (_tab == _TabSj.jalan && jalan.isEmpty)
              const EmptyState(icon: Icons.local_shipping_outlined, title: 'Tidak ada pengiriman berjalan', message: 'Surat jalan yang sudah dibuat dan belum diterima muncul di sini.'),
            if (_tab == _TabSj.jalan)
              for (final s in jalan) ...[_KartuSuratJalan(s), gap10],
            if (_tab == _TabSj.diterima && selesai.isEmpty)
              const EmptyState(icon: Icons.task_alt_rounded, title: 'Belum ada yang diterima', message: 'Pengiriman yang diterima dalam 30 hari terakhir muncul di sini.'),
            if (_tab == _TabSj.diterima)
              for (final s in selesai) ...[_KartuSuratJalan(s), gap10],
          ],
        );
      });
}

/// Konfirmasi barang sampai: nama penerima + foto surat jalan bertanda tangan.
Future<void> terimaSheet(BuildContext context, SuratJalanEntity sj) {
  final penerima = TextEditingController(text: sj.namaPenerima);
  final inv = gk.db.store.invoices[sj.invoiceId];
  final cod = inv?.paymentTerms == 'DP_COD';
  var lunasCod = false;
  String? foto;
  return showGkSheet<void>(
    context,
    title: 'Barang diterima',
    trailing: DocNumber(sj.nomorSuratJalan),
    builder: (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkField(label: 'Nama penerima', controller: penerima, white: true, autofocus: true),
          gap10,
          Text('Bukti diterima (wajib): foto surat jalan bertanda tangan atau screenshot chat WA.', style: tSmall),
          const SizedBox(height: 6),
          if (foto == null)
            GkButton('Foto SJ / screenshot WA', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, wide: true, onTap: () async {
              final f = await ambilFotoBukti(context, judul: 'Bukti diterima', folder: 'surat_jalan');
              if (f != null) set(() => foto = f);
            })
          else
            Row(
              children: [
                Expanded(
                  child: GkButton('Lihat Foto TTD', kind: BtnKind.tonal, icon: Icons.zoom_in_rounded, onTap: () => lihatFotoBukti(context, foto!, judul: 'Foto Surat Jalan Bertanda Tangan')),
                ),
                const SizedBox(width: 8),
                GkButton('Ganti', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, onTap: () async {
                  final f = await ambilFotoBukti(context, judul: 'Foto surat jalan');
                  if (f != null) set(() => foto = f);
                }),
              ],
            ),
          if (cod && (inv?.remainingAmount ?? 0) > 0) ...[
            gap10,
            SwitchRow(title: 'COD sudah dibayar', sub: 'Sisa ${rp(inv!.remainingAmount)} lunas di tempat', value: lunasCod, onChanged: (v) => set(() => lunasCod = v)),
          ],
          const SizedBox(height: 16),
          GkButton('Simpan', wide: true, onTap: () async {
            if (penerima.text.trim().isEmpty) return toast(context, 'Isi nama penerima.');
            if (foto == null) return toast(context, 'Lampirkan foto surat jalan bertanda tangan atau screenshot chat WA.');
            final ok = await gk.act(context, (r) async {
              await r.confirmDeliveryReceipt(suratJalanId: sj.id, namaPenerima: penerima.text.trim(), buktiFotoPath: foto, isCodPaid: lunasCod);
              return true;
            }, done: 'Diterima');
            if (ok == true && context.mounted) Navigator.pop(context);
          }),
        ])),
  );
}

// ───────────────────────── Notifikasi (Stitch 08b_pusat_notifikasi_realtime) ─────────────────────────

class NotifikasiScreen extends StatelessWidget {
  const NotifikasiScreen({super.key});

  @override
  Widget build(BuildContext context) => LiveFuture<List<Tindakan>>(
        load: () => gk.repo.perluTindakan(),
        builder: (context, list) {
          final hari = isoTgl(DateTime.now());
          final besok = isoTgl(DateTime.now().add(const Duration(days: 1)));
          final hutang = gk.db.store.hutangPiutangs.values
              .where((h) => h.tipe == 'HUTANG' && h.status == 'Belum Lunas' && (h.jatuhTempo ?? '').isNotEmpty && normalTanggal(h.jatuhTempo!).compareTo(besok) <= 0)
              .toList();
          final isi = list.where((t) => !(gk.isOperator && t.rute != 'production' && t.rute != 'tugas_saya')).toList();
          final total = isi.length + hutang.length;
          final jmlHariIni = isi.where((t) => t.waktu == 0).length;
          final jmlLain = isi.where((t) => t.waktu != 0).length;

          return Scaffold(
            backgroundColor: GK.ground,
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
                                  Text(
                                    'Pusat Notifikasi',
                                    style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.ink),
                                  ),
                                  Text(
                                    '$total perlu ditindak · Real-Time',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: GK.muted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                          children: [
                            Row(
                              children: [
                                Expanded(child: _NotifStatTile(count: hutang.length, label: 'Jatuh Tempo', soft: Soft.amber)),
                                const SizedBox(width: 8),
                                Expanded(child: _NotifStatTile(count: jmlHariIni, label: 'Hari Ini', soft: Soft.sky)),
                                const SizedBox(width: 8),
                                Expanded(child: _NotifStatTile(count: jmlLain, label: 'Terjadwal', soft: Soft.ok)),
                              ],
                            ),
                            const SizedBox(height: 16),
                            if (total == 0)
                              const EmptyState(
                                icon: Icons.notifications_none_rounded,
                                title: 'Semua beres',
                                message: 'Tidak ada yang perlu ditindak sekarang.',
                              ),
                            if (hutang.isNotEmpty && !gk.isOperator) ...[
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  'Jatuh tempo',
                                  style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.muted),
                                ),
                              ),
                              for (final h in hutang) ...[
                                _NotifBentoCard(
                                  soft: Soft.red,
                                  badgeLabel: 'Hutang Supplier',
                                  icon: Icons.event_busy_rounded,
                                  title: normalTanggal(h.jatuhTempo!).compareTo(hari) < 0
                                      ? 'Hutang lewat tempo'
                                      : 'Hutang jatuh tempo ${normalTanggal(h.jatuhTempo!) == hari ? 'hari ini' : 'besok'}',
                                  sub: '${h.pihak} · ${rp(h.nominal)}',
                                  onTap: () => bukaRute(context, 'hutang_piutang'),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                            for (final w in [0, 1, 2])
                              if (isi.any((t) => t.waktu == w)) ...[
                                Padding(
                                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                                  child: Text(
                                    Tindakan.namaWaktu[w],
                                    style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.muted),
                                  ),
                                ),
                                for (final t in isi.where((t) => t.waktu == w)) ...[
                                  _NotifBentoCard(
                                    soft: t.rute == 'approvals' ? Soft.amber : Soft.sky,
                                    badgeLabel: t.rute == 'approvals' ? 'Approval Owner' : 'Tindakan',
                                    count: t.jumlah,
                                    icon: Icons.notifications_active_outlined,
                                    title: t.judul,
                                    sub: t.keterangan,
                                    onTap: () => bukaRute(context, t.rute),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                              ],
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

class _NotifStatTile extends StatelessWidget {
  const _NotifStatTile({required this.count, required this.label, required this.soft});
  final int count;
  final String label;
  final Soft soft;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: soft.bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count',
            style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: soft.fg),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: soft.fg),
          ),
        ],
      ),
    );
  }
}

class _NotifBentoCard extends StatelessWidget {
  const _NotifBentoCard({
    required this.soft,
    required this.badgeLabel,
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
    this.count = 0,
  });

  final Soft soft;
  final String badgeLabel;
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: GK.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: GK.line),
            boxShadow: const [BoxShadow(color: Color(0x0A0F172A), offset: Offset(0, 4), blurRadius: 12)],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: soft.bg,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(10)),
                          child: Icon(icon, size: 18, color: soft.fg),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: soft.fg),
                          ),
                        ),
                        const Spacer(),
                        if (count > 0) CountBadge(count),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: TextStyle(fontSize: 12, color: GK.muted),
                    ),
                  ],
                ),
              ),
              Container(
                color: GK.segBg,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Ketuk untuk tindak lanjuti', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: GK.muted)),
                    Icon(Icons.arrow_forward_rounded, size: 16, color: GK.red),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _cetakSj(BuildContext context, SuratJalanEntity s) {
  final inv = gk.db.store.invoices[s.invoiceId];
  if (inv == null) return;
  final cust = gk.db.store.customers[inv.customerId];
  final items = gk.db.store.invoiceItems.values.where((it) => it.invoiceId == inv.id).toList();
  showGkSheet<void>(
    context,
    title: 'Surat Jalan ${s.nomorSuratJalan}',
    builder: (ctx) => GkList(children: [
      GkTile(
        leading: const IconBox(Icons.print_rounded, soft: Soft.amber),
        title: 'Cetak / Preview Surat Jalan',
        onTap: () {
          Navigator.pop(ctx);
          PdfService.printSuratJalanPdf(
            suratJalan: s,
            invoice: inv,
            customer: cust,
            items: items,
            profile: gk.repo.getCompanyProfile(),
          );
        },
      ),
      GkTile(
        leading: const IconBox(Icons.share_rounded, soft: Soft.sky),
        title: 'Bagikan PDF Surat Jalan',
        onTap: () {
          Navigator.pop(ctx);
          PdfService.shareSuratJalanPdf(
            suratJalan: s,
            invoice: inv,
            customer: cust,
            items: items,
            profile: gk.repo.getCompanyProfile(),
          );
        },
      ),
    ]),
  );
}


/// Rencana muat harian (Odoo: batch transfer): pilih surat jalan yang searah / dijemput ekspedisi bersamaan,
/// lihat total koli, berat, dan volume, lalu bagikan daftar muat ke ekspedisi.
Future<void> _rencanaMuat(BuildContext context) {
  final calon = gk.db.store.suratJalans.values.where((s) => !sjDiterima(s)).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  if (calon.isEmpty) {
    toast(context, 'Belum ada surat jalan yang belum diterima');
    return Future.value();
  }
  final pilih = <String>{for (final s in calon) if (sjJalan(s) && !IndopackRepository.diambilSendiri(s)) s.id};
  return showGkSheet<void>(
    context,
    title: 'Rencana muat',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final dipilih = calon.where((s) => pilih.contains(s.id)).toList();
      final koli = {for (final s in dipilih) s.id: gk.repo.koliSj(s)};
      final semua = koli.values.expand((k) => k).toList();
      final kg = semua.fold(0.0, (a, k) => a + k.kg), m3 = semua.fold(0.0, (a, k) => a + volumeKoli(k)) / 1e6;
      String teks() {
        final b = StringBuffer('DAFTAR MUAT ${tglPendek(DateTime.now())}\n');
        for (final s in dipilih) {
          final inv = gk.db.store.invoices[s.invoiceId];
          final c = inv == null ? null : gk.db.store.customers[inv.customerId];
          final k = koli[s.id]!;
          b.writeln('\n${s.nomorSuratJalan} · ${c?.namaCustomer ?? '-'}${(c?.phone ?? '').isEmpty ? '' : ' (${c!.phone})'}');
          b.writeln((inv?.alamatTujuan(c) ?? c?.alamat ?? '-').replaceAll('\n', ', '));
          b.writeln('${k.length} koli · ${desimal(double.parse(k.fold(0.0, (a, x) => a + x.kg).toStringAsFixed(1)))} kg');
        }
        b.writeln('\nTOTAL ${semua.length} koli · ${desimal(double.parse(kg.toStringAsFixed(1)))} kg · ${m3.toStringAsFixed(2).replaceAll('.', ',')} m³');
        return b.toString();
      }

      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Centang surat jalan yang diangkut bersama (antar sendiri atau dijemput ekspedisi).', style: tSmall),
        gap10,
        GkList(children: [
          for (final s in calon)
            () {
              final inv = gk.db.store.invoices[s.invoiceId];
              final k = gk.repo.koliSj(s);
              return GkTile(
                leading: Checkbox(value: pilih.contains(s.id), onChanged: (v) => set(() => v == true ? pilih.add(s.id) : pilih.remove(s.id))),
                title: '${s.nomorSuratJalan} · ${namaCustomer(inv?.customerId ?? '')}',
                sub: '${k.length} koli · ${desimal(double.parse(k.fold(0.0, (a, x) => a + x.kg).toStringAsFixed(1)))} kg${(s.ekspedisi ?? '').isEmpty ? '' : ' · ${s.ekspedisi}'}',
              );
            }(),
        ]),
        if (dipilih.isNotEmpty) ...[
          gap10,
          KV('Total', '${dipilih.length} surat jalan · ${semua.length} koli', strong: true),
          KV('Berat', '${desimal(double.parse(kg.toStringAsFixed(1)))} kg'),
          KV('Volume', '${m3.toStringAsFixed(3)} m³'),
          const SizedBox(height: 12),
          GkButton('Bagikan daftar muat', icon: Icons.share_rounded, wide: true, onTap: () => SharePlus.instance.share(ShareParams(text: teks()))),
        ],
      ]);
    }),
  );
}
