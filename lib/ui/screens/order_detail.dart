// Detail order (artboard C-OrderDetail).
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/indopack_repository.dart';
import '../../core/jadwal_produksi.dart';
import '../../core/ongkir.dart';
import '../../core/pdf_service.dart';
import '../app.dart';
import '../bukti.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import 'order_sheets.dart';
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
        return GkPage(
          title: inv.nomorInvoice,
          docTitle: true,
          subtitle: 'Dibuat ${tglDari(normalTanggal(inv.tanggal))}',
          back: true,
          actions: [
            GkIconButton(icon: Icons.picture_as_pdf_outlined, label: 'PDF invoice', onTap: () => _opsiPdf(context, x.d, gk.repo)),
            _Menu(x),
          ],
          bottom: t == Tahap.batal || t == Tahap.draft || t == Tahap.approval || gk.isOperator
              ? _BarKhusus(x)
              : StickyBar(children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(sisa > 0.5 ? 'Sisa tagihan' : 'Status', style: tSmall),
                        Text(sisa > 0.5 ? rp(sisa) : 'Lunas', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                    if (inv.dueDate != null && sisa > 0.5)
                      Pill('Jatuh tempo ${tglPendek(DateTime.fromMillisecondsSinceEpoch(inv.dueDate!))}', soft: Soft.amber),
                  ]),
                  Row(children: [
                    Expanded(
                      flex: 10,
                      child: GkButton('Kirim WA', kind: BtnKind.outline, icon: Icons.chat_outlined, onTap: () => kirimWaSheet(context, x.d)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 13,
                      child: GkButton('Catat bayar', icon: Icons.request_quote_rounded, onTap: sisa > 0.5 ? () => catatBayarSheet(context, x.d) : null),
                    ),
                  ]),
                ]),
          children: [
            // Kartu utama
            GkCard(
              leafL: true,
              tone: Tone.red,
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(namaCustomer(inv.customerId), style: TextStyle(color: GK.onRed, fontWeight: FontWeight.w600)),
                      Text(
                        [inv.alamatKirim ?? cust?.alamat, cust?.phone].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · '),
                        style: TextStyle(color: GK.onRed, fontSize: 12),
                      ),
                    ]),
                  ),
                  Pill(t.label, soft: Soft.white),
                ]),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(rp(inv.totalAkhir), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
                ),
                Container(height: 1, color: const Color(0x38FFFFFF), margin: const EdgeInsets.fromLTRB(0, 14, 0, 12)),
                Row(children: [
                  Expanded(child: _Putih(rp(x.d.totalPaid), 'sudah dibayar')),
                  Expanded(child: _Putih(rp(sisa), 'sisa tagihan')),
                ]),
              ]),
            ),
            gap14,
            if (t != Tahap.batal)
              GkCard(
                padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
                child: Column(children: [
                  StageTrack(labels: tahapLabels, done: t.done),
                  if (x.selesai != null || inv.deadlineTanggal != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
                      child: GkBanner(
                        // Perkiraan selesai lewat deadline: tampil sebagai peringatan, bukan info.
                        icon: telatDeadline(x.selesai?.toDateTime(), inv.deadlineTanggal) ? Icons.warning_amber_rounded : Icons.event_rounded,
                        soft: telatDeadline(x.selesai?.toDateTime(), inv.deadlineTanggal) ? Soft.red : Soft.sky,
                        text: [
                          if (telatDeadline(x.selesai?.toDateTime(), inv.deadlineTanggal)) 'Berisiko telat',
                          if (x.selesai != null) 'Selesai produksi ${tglHari(x.selesai!.toDateTime())}',
                          if ((inv.deadlineTanggal ?? '').isNotEmpty) 'deadline ${tglDari(normalTanggal(inv.deadlineTanggal!))}',
                        ].join(' · '),
                      ),
                    ),
                  if (t == Tahap.menungguDp)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
                      child: GkBanner(icon: Icons.hourglass_top_rounded, text: 'Produksi menunggu DP. Catat DP dengan bukti transfer untuk mulai.'),
                    ),
                ]),
              )
            else
              const GkBanner(icon: Icons.cancel_rounded, soft: Soft.red, text: 'Pesanan ini sudah dibatalkan.'),
            SectionHeader('Barang', trailing: Text('${x.d.items.length} baris', style: tSmall)),
            for (final it in x.d.items) ...[_Barang(it, x.tugas.where((t) => t.kodeBarang == it.kodeBarang).toList()), const SizedBox(height: 10)],
            if (!gk.isOperator && x.d.invoice.tanggalKirim == null && t != Tahap.batal && t != Tahap.draft) ...[
              if (gk.repo.kurangStokPolos(x.d.invoice) case final kurang when kurang.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GkBanner(
                    icon: Icons.inventory_2_outlined,
                    soft: Soft.amber,
                    text: 'Menunggu stok: ${kurang.entries.map((e) => '${gk.db.store.products[e.key]?.namaBarang ?? e.key} kurang ${angka(e.value)} pcs').join(', ')}. Bisa dikirim setelah restock.',
                  ),
                ),
              GkButton('Tambah barang', icon: Icons.add_rounded, kind: BtnKind.outline, wide: true, onTap: () => tambahBarangSheet(context, x.d.invoice)),
              const SizedBox(height: 10),
              if (gk.repo.qtySiapKirim(x.d.invoice).isNotEmpty) ...[
                GkButton('Kirim sebagian', icon: Icons.local_shipping_outlined, kind: BtnKind.outline, wide: true, onTap: () => kirimSebagianSheet(context, x.d)),
                const SizedBox(height: 10),
              ],
            ],
            if (gk.repo.kirimanSebagian(x.d.invoice.id) case final kiriman when kiriman.isNotEmpty) ...[
              SectionHeader('Kiriman', trailing: Text('${kiriman.length} surat jalan', style: tSmall)),
              GkList(children: [
                for (final sj in kiriman)
                  GkTile(
                    leading: const IconBox(Icons.local_shipping_outlined, soft: Soft.ok),
                    title: '${sj.nomorSuratJalan} · ${angka(sj.rincian!.values.fold(0, (a, b) => a + b))} pcs',
                    sub: '${sj.tanggal} · ${sj.namaKurir ?? '-'}${sj.status == 'DITERIMA' ? ' · diterima' : ''}',
                  ),
              ]),
              const SizedBox(height: 10),
              if (x.d.invoice.tanggalKirim == null && !gk.isOperator) ...[
                GkButton('Tutup pesanan (sisa tidak jadi)', icon: Icons.task_alt_rounded, kind: BtnKind.text, wide: true, onTap: () async {
                  final ya = await confirmDialog(
                    context,
                    title: 'Tutup sisa pesanan?',
                    message: 'Pesanan ditutup sebesar barang yang sudah dikirim. Total & tagihan disesuaikan, tugas yang belum dicetak dihapus, '
                        'cup yang sudah dicetak tapi tidak dikirim jadi sisa sablon customer, kelebihan bayar jadi kredit customer.',
                    yes: 'Tutup pesanan',
                    icon: Icons.task_alt_rounded,
                  );
                  if (ya && context.mounted) await gk.act(context, (r) => r.tutupSisaPesanan(x.d.invoice.id), done: 'Pesanan ditutup sebesar yang terkirim');
                }),
                const SizedBox(height: 10),
              ],
            ],
            _KardusPesanan(x.d),
            if (!gk.isOperator) ...[
              SectionHeader('Pembayaran', trailing: Text('maks 3', style: tSmall)),
              _Pembayaran(x.d),
              const SizedBox(height: 10),
              _Rekening(),
              const SectionHeader('Pengiriman'),
              _Pengiriman(x),
              if (gk.lihatSemua && x.laba != null) ...[
                const SectionHeader('Laba pesanan', trailing: OwnerTag()),
                _Laba(x.laba!),
              ],
            ],
            if (x.riwayat.isNotEmpty) ...[
              const SectionHeader('Riwayat'),
              RiwayatList(x.riwayat.take(15).toList()),
            ],
          ],
        );
      },
    );
  }
}

class _Putih extends StatelessWidget {
  const _Putih(this.v, this.l);
  final String v, l;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
        Text(l, style: TextStyle(color: GK.onRed, fontSize: 12)),
      ]);
}

class _Barang extends StatelessWidget {
  const _Barang(this.it, this.tugas);
  final InvoiceItemEntity it;
  final List<ProductionTaskEntity> tugas;

  @override
  Widget build(BuildContext context) {
    final warna = [it.warnaSablon, it.warnaSablon2].whereType<String>().expand((w) => w.split(',')).map((w) => w.trim()).where((w) => w.isNotEmpty && w != '-');
    final hargaTerlihat = !gk.isOperator;
    return GkCard(
      leaf: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(it.namaBarang, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text(
                hargaTerlihat ? '${angka(it.qty)} × ${rp(it.hargaSatuan)}${it.itemType == 'TUTUP' ? ' · tutup' : ''}' : '${angka(it.qty)} pcs',
                style: tMuted,
              ),
            ]),
          ),
          if (hargaTerlihat) Text(rp(it.subtotal), style: tB),
        ]),
        if (warna.isNotEmpty || (it.printSablon ?? '').isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if ((it.printSablon ?? '').isNotEmpty) Pill(it.printSablon!, soft: Soft.gray),
            for (final w in warna) Pill(w, soft: Soft.gray),
          ]),
        ],
        if (hargaTerlihat && (it.asalBatch ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Asal stok: ${it.asalBatch}', style: tSmall),
        ],
        for (final t in tugas)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Material(
              color: GK.ground,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => bukaRute(context, 'tugas:${t.id}'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(children: [
                    Icon(Icons.precision_manufacturing_rounded, color: GK.sky),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Text('Tugas ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          Flexible(child: DocNumber(t.nomorTask)),
                        ]),
                        Text(
                          '${t.status}${(t.operator ?? '').isNotEmpty ? ' · ${t.operator}' : ''}${t.logoBaru ? ' · logo baru' : ''}',
                          style: TextStyle(fontSize: 11, color: GK.muted),
                        ),
                      ]),
                    ),
                    Icon(Icons.chevron_right_rounded, color: GK.hint),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _Pembayaran extends StatelessWidget {
  const _Pembayaran(this.d);
  final InvoiceWithDetails d;

  @override
  Widget build(BuildContext context) {
    final bayar = d.payments.where((p) => p.metode != 'Kredit Retur').toList();
    const nama = ['DP', 'Pembayaran 2', 'Pelunasan'];
    final lunas = d.remainingBalance <= 0.5;
    return GkList(children: [
      for (var i = 0; i < 3; i++)
        if (i < bayar.length)
          GkTile(
            leading: const IconBox(Icons.check_rounded, soft: Soft.ok),
            title: nama[i],
            sub: '${tglDari(normalTanggal(bayar[i].tanggal))} · ${bayar[i].metode}',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if ((bayar[i].buktiPath ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => lihatFotoBukti(context, bayar[i].buktiPath!, judul: 'Bukti ${nama[i]}'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: GK.skySoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.photo_rounded, size: 14, color: GK.sky),
                            SizedBox(width: 4),
                            Text('Bukti', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: GK.sky)),
                          ],
                        ),
                      ),
                    ),
                  ),
                Text(rp(bayar[i].jumlah), style: tB),
              ],
            ),
            onTap: (bayar[i].buktiPath ?? '').isNotEmpty
                ? () => lihatFotoBukti(context, bayar[i].buktiPath!, judul: 'Bukti ${nama[i]}')
                : null,
          )
        else if (!lunas && i == bayar.length)
          GkTile(
            leading: const IconBox(Icons.schedule_rounded, soft: Soft.amber),
            title: nama[i],
            sub: i == 0 ? 'Sebelum produksi' : (i == 2 ? 'Saat barang diterima' : 'Opsional'),
            trailing: GkButton('Catat', kind: BtnKind.tonal, small: true, onTap: () => catatBayarSheet(context, d)),
          )
        else if (!lunas)
          GkTile(
            leading: const IconBox(Icons.more_horiz_rounded, soft: Soft.gray),
            title: nama[i],
            sub: i == 1 ? 'Opsional' : 'Belum',
            trailing: Text('—', style: tMuted),
          ),
      for (final p in d.payments.where((p) => p.metode == 'Kredit Retur'))
        GkTile(
          leading: const IconBox(Icons.savings_rounded, soft: Soft.sky),
          title: 'Kredit retur dipakai',
          sub: tglDari(normalTanggal(p.tanggal)),
          trailing: Text(rp(p.jumlah), style: tB),
        ),
    ]);
  }
}

class _Rekening extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final u = gk.rekening.utama;
    return GkCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        Icon(Icons.account_balance_rounded, color: GK.sky),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(u == null ? 'Rekening Utama belum diatur' : 'Rekening tujuan: ${u.nama} ${u.nomorRekening}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            Text(u == null ? 'Atur di Pengaturan → Rekening' : 'a.n. ${u.atasNama} · Utama (otomatis)', style: TextStyle(fontSize: 11, color: GK.muted)),
          ]),
        ),
        GkButton('Atur', kind: BtnKind.text, onTap: () => bukaRute(context, 'rekening')),
      ]),
    );
  }
}

class _Pengiriman extends StatelessWidget {
  const _Pengiriman(this.x);
  final _Detail x;

  @override
  Widget build(BuildContext context) {
    final sj = x.d.suratJalan;
    final inv = x.d.invoice;
    final terkirim = inv.tanggalKirim != null;
    final kurir = sj?.namaKurir;
    return GkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBox(terkirim ? Icons.check_rounded : Icons.local_shipping_rounded, soft: terkirim ? Soft.ok : Soft.red, size: 36, tint: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                sj == null
                    ? (gk.repo.siapDikirim(inv) ? 'Siap dikirim' : 'Belum ada surat jalan')
                    : (terkirim ? 'Dikirim ${tglDari(normalTanggal(inv.tanggalKirim!))}' : 'Surat jalan ${sj.nomorSuratJalan}'),
                style: tB,
              ),
              Text(
                (kurir ?? '').isNotEmpty ? 'Kurir: $kurir' : 'Stok keluar saat kurir diisi / diambil sendiri',
                style: tSmall,
              ),
            ]),
          ),
        ]),
        KV('Ongkir pesanan ini', rp(x.ongkir)),
        if (!terkirim && !gk.repo.siapDikirim(inv))
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Note('Surat jalan dibuat setelah produksi selesai.')),
        Row(children: [
          if (!terkirim && gk.repo.siapDikirim(inv))
            Expanded(
              child: GkButton('Kirim', kind: BtnKind.outline, small: true, icon: Icons.two_wheeler_rounded, onTap: () => suratJalanSheet(context, x.d)),
            ),
          if (!terkirim && gk.repo.siapDikirim(inv)) const SizedBox(width: 10),
          if (terkirim && sj != null && !sjDiterima(sj)) ...[
            Expanded(
              child: GkButton('Diterima', kind: BtnKind.tonal, small: true, icon: Icons.check_rounded, onTap: () => terimaSheet(context, sj)),
            ),
            const SizedBox(width: 10),
          ],
          if (terkirim)
            Expanded(
              child: GkButton('Retur', kind: BtnKind.outline, small: true, icon: Icons.assignment_return_outlined, onTap: () => returSheet(context, x.d)),
            ),
          if (terkirim) const SizedBox(width: 10),
          Expanded(
            child: GkButton('Ongkir', kind: BtnKind.outline, small: true, icon: Icons.add_rounded, onTap: () => ongkirSheet(context, inv)),
          ),
        ]),
      ]),
    );
  }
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
                (r) => r.confirmDraftInvoice(inv.id, dpDiterima: false),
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
        if (v == 'batal') batalDialog(context, x.d);
        if (v == 'wa') kirimWaSheet(context, x.d);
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
        if (!gk.isOperator) const PopupMenuItem(value: 'wa', child: Text('Kirim via WhatsApp')),
        if (!gk.isOperator && t != Tahap.batal && t != Tahap.draft)
          const PopupMenuItem(value: 'deadline', child: Text('Ubah deadline')),
        if (!gk.isOperator && (t == Tahap.dikirim || t == Tahap.lunas))
          const PopupMenuItem(value: 'retur', child: Text('Retur barang')),
        if (!gk.isOperator && t != Tahap.batal && t != Tahap.draft && t != Tahap.lunas)
          PopupMenuItem(value: 'batal', child: Text('Batalkan pesanan', style: TextStyle(color: GK.redDeep))),
        if (!gk.isOperator && (t == Tahap.lunas || t == Tahap.batal))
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
  // Pembagi volumetrik ekspedisi (umum 6000; sebagian cargo 4000). Disimpan di HP.
  int get _pembagi => (gk.local.box.get('pembagi_volume') as int?) ?? 6000;
  double get _tarif => (gk.local.box.get('tarif_ongkir_kg') as num?)?.toDouble() ?? 0;

  @override
  Widget build(BuildContext context) {
    final koli = gk.repo.kardusPesanan(widget.d.invoice.id, pembagi: _pembagi);
    if (koli.isEmpty) return const SizedBox.shrink();
    String susunan(int dus, int pack) => [if (dus > 0) '$dus dus', if (pack > 0) '$pack pack'].join(' + ');
    final dus = koli.fold(0, (a, k) => a + k.koli), pack = koli.fold(0, (a, k) => a + k.pack);
    final berat = koli.fold(0.0, (a, k) => a + k.beratKg);
    final vol = koli.fold(0.0, (a, k) => a + k.volumeCm3);
    final tertagih = koli.fold(0, (a, k) => a + k.beratTertagih);
    final kurang = koli.where((k) => !k.produk.dusLengkap).map((k) => k.produk.namaBarang).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader('Kardus & ongkir', trailing: Text(susunan(dus, pack), style: tSmall)),
      GkCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final k in koli) KV(k.produk.namaBarang, '${angka(k.qty)} pcs · ${susunan(k.koli, k.pack)}'),
          const Divider(),
          KV('Berat asli', '${desimal(berat)} kg'),
          KV('Volume', '${(vol / 1e6).toStringAsFixed(3)} m³'),
          KV('Berat volumetrik (÷$_pembagi)', '${desimal(vol / _pembagi)} kg'),
          KV('Berat ditagih (per dus, dibulatkan)', '$tertagih kg', strong: true),
          if (_tarif > 0) KV('Estimasi ongkir', rp(tertagih * _tarif)),
          if (kurang.isNotEmpty) ...[
            gap10,
            GkBanner(icon: Icons.straighten_rounded, soft: Soft.amber, text: 'Ukuran/berat kardus belum diisi: ${kurang.join(', ')}. Isi di data barang supaya berat & volume akurat.'),
          ],
          gap10,
          Wrap(spacing: 8, runSpacing: 8, children: [
            GkButton('Cetak label dus', icon: Icons.label_outline_rounded, kind: BtnKind.outline, small: true, onTap: () async {
              final bytes = await PdfService.labelDusPdf(invoice: widget.d.invoice, customer: widget.d.customer, koli: koli, profile: gk.db.store.companyProfile);
              await Printing.layoutPdf(onLayout: (_) => bytes);
            }),
            GkButton('Cek ongkir online', icon: Icons.local_shipping_outlined, kind: BtnKind.tonal, small: true, onTap: () => _cekOnline(koli)),
            GkButton('Atur hitungan ongkir', icon: Icons.tune_rounded, kind: BtnKind.text, small: true, onTap: _atur),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
    ]);
  }

  /// Tarif kurir (J&T Cargo dan lainnya) lewat Biteship; kode pos asal diingat di HP.
  Future<void> _cekOnline(List<KoliBarang> koli) async {
    final asal = TextEditingController(text: (gk.local.box.get('kode_pos_asal') as String?) ?? kodePosDari(gk.db.store.companyProfile?.alamat) ?? '');
    final tujuan = TextEditingController(text: kodePosDari(widget.d.invoice.alamatTujuan(widget.d.customer) ?? widget.d.customer?.alamat) ?? '');
    List<TarifKurir>? hasil;
    String? galat;
    var muat = false;
    await showGkSheet<void>(
      context,
      title: 'Cek ongkir online',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        void ubah(VoidCallback f) {
          if (ctx.mounted) set(f);
        }

        Future<void> cek() async {
          final a = asal.text.trim(), t = tujuan.text.trim();
          if (!RegExp(r'^\d{5}$').hasMatch(a) || !RegExp(r'^\d{5}$').hasMatch(t)) {
            ubah(() => galat = 'Isi kode pos asal dan tujuan (5 angka)');
            return;
          }
          ubah(() {
            muat = true;
            galat = null;
          });
          try {
            await gk.local.box.put('kode_pos_asal', a);
            final token = await FirebaseAuth.instance.currentUser?.getIdToken();
            final r = await cekTarifOnline(asal: a, tujuan: t, items: itemBiteship(koli), token: token);
            ubah(() => hasil = r);
          } catch (e) {
            ubah(() => galat = '$e'.replaceFirst('Exception: ', ''));
          } finally {
            ubah(() => muat = false);
          }
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: GkField(label: 'Kode pos asal', controller: asal, keyboard: TextInputType.number, white: true)),
            const SizedBox(width: 8),
            Expanded(child: GkField(label: 'Kode pos tujuan', controller: tujuan, keyboard: TextInputType.number, white: true)),
          ]),
          gap10,
          GkButton('Cek tarif', wide: true, busy: muat, onTap: muat ? null : cek),
          if (galat != null) ...[gap10, GkBanner(icon: Icons.error_outline_rounded, soft: Soft.red, text: galat!)],
          if (hasil != null) ...[
            gap10,
            if (hasil!.isEmpty) Text('Tidak ada kurir yang melayani rute ini.', style: tSmall),
            for (final t in hasil!)
              KV('${t.kurir} ${t.layanan}${t.estimasi.isEmpty ? '' : ' · ${t.estimasi}'}', rp(t.harga), color: t.kode == 'jntcargo' ? GK.ok : null, strong: t.kode == 'jntcargo'),
          ],
        ]);
      }),
    );
  }

  Future<void> _atur() async {
    var pembagi = _pembagi;
    final tarif = TextEditingController(text: _tarif > 0 ? angka(_tarif.round()) : '');
    final ok = await showGkSheet<bool>(
      context,
      title: 'Hitungan ongkir',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Pembagi volumetrik ekspedisi (lihat ketentuan ekspedisimu)', style: tSmall),
            const SizedBox(height: 6),
            Wrap(spacing: 6, children: [for (final p in [4000, 5000, 6000]) ChoiceTag('÷$p', selected: pembagi == p, onTap: () => set(() => pembagi = p))]),
            gap10,
            GkField(label: 'Tarif per kg ke tujuan ini (opsional)', controller: tarif, prefix: 'Rp ', keyboard: TextInputType.number, white: true),
            const SizedBox(height: 16),
            GkButton('Simpan', wide: true, onTap: () => Navigator.pop(ctx, true)),
          ])),
    );
    if (ok != true) return;
    await gk.local.box.put('pembagi_volume', pembagi);
    await gk.local.box.put('tarif_ongkir_kg', parseAngka(tarif.text));
    if (mounted) setState(() {});
  }
}

