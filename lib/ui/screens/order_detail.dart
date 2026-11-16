// Detail order (artboard C-OrderDetail).
import 'package:flutter/material.dart';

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
        return GkPage(
          title: inv.nomorInvoice,
          docTitle: true,
          subtitle: 'Dibuat ${tglDari(normalTanggal(inv.tanggal))}',
          back: true,
          actions: [
            if (!gk.isOperator)
              GkIconButton(icon: Icons.menu_book_outlined, label: 'Lihat jurnal', onTap: () => bukaRute(context, 'jurnal:${inv.nomorInvoice}')),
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
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                      child: Column(children: [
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
                      ]),
                    ),
                  if (inv.produksiTanpaDp && t == Tahap.diproses)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
                      child: GkBanner(icon: Icons.verified_rounded, soft: Soft.ok, text: 'Produksi tanpa DP (disetujui Owner). Tagihan ditagih setelah kirim.'),
                    ),
                ]),
              )
            else
              const GkBanner(icon: Icons.cancel_rounded, soft: Soft.red, text: 'Pesanan ini sudah dibatalkan.'),
            BannerPembukaan(inv.id),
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
                    sub: '${sj.tanggal} · ${sj.ekspedisi ?? sj.namaKurir ?? '-'}${(sj.noResi ?? '').isEmpty ? '' : ' · resi ${sj.noResi}'}${sj.status == 'DITERIMA' ? ' · diterima' : ''}${tandaOleh(sj.oleh)}',
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => ekspedisiSheet(context, x.d.invoice.id, sj: sj),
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
            if (!gk.isOperator) TugasSection(refTipe: refInvoice, refId: inv.id),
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
            sub: '${tglDari(normalTanggal(bayar[i].tanggal))} · ${bayar[i].metode}${tandaOleh(bayar[i].oleh)}',
            // Nominal di atas bukti: sejajar menjepit tanggal dan metode di layar kecil.
            trailing: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(rp(bayar[i].jumlah), style: tB),
                if ((bayar[i].buktiPath ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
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

