part of '../main.dart';

class PenjualanScreen extends StatefulWidget {
  const PenjualanScreen({super.key});

  @override
  State<PenjualanScreen> createState() => _PenjualanScreenState();
}

class _PenjualanScreenState extends State<PenjualanScreen> {
  InvoiceStage? _filter;
  String _q = '';

  void _showCatatBayarDialog(BuildContext context, SalesInvoice inv, {required bool isDp}) {
    final defaultAmt = isDp ? (inv.total ~/ 2) : inv.remaining;
    final ctrl = TextEditingController(text: angka(defaultAmt));
    var transfer = true;
    var proof = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(isDp ? 'Catat DP · ${inv.customerName}' : 'Catat pembayaran · ${inv.customerName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(inv.code, style: mono(size: 12, color: GK.brandDeep)),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: isDp ? 'Nominal DP' : 'Nominal bayar (maks. 3x)',
                  prefixText: 'Rp ',
                ),
              ),
              const SizedBox(height: 12),
              ChipToggle<bool>(
                value: transfer,
                onChanged: (v) => setDialog(() => transfer = v),
                items: const [(true, 'Transfer'), (false, 'Tunai')],
              ),
              if (transfer) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => setDialog(() => proof = !proof),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    foregroundColor: proof ? GK.success : GK.brand,
                    side: BorderSide(color: proof ? GK.success : GK.brand, width: 1.4),
                  ),
                  icon: Icon(proof ? Icons.check_circle_rounded : Icons.photo_camera_outlined, size: 18),
                  label: Text(proof ? 'Bukti transfer terlampir' : 'Foto bukti transfer (wajib)'),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
            FilledButton(
              onPressed: () {
                if (transfer && !proof) {
                  toast(context, 'Transfer wajib lampirkan foto bukti');
                  return;
                }
                final amt = parseAngka(ctrl.text);
                if (amt <= 0) return;
                inv.paidAmount += amt;
                if (inv.paidAmount >= inv.total) {
                  inv.stage = InvoiceStage.paid;
                } else if (inv.stage == InvoiceStage.waitingDp) {
                  inv.stage = InvoiceStage.processing;
                }
                app.addCashEntry(
                  CashEntry(
                    title: '${isDp ? 'DP' : 'Pelunasan'} ${inv.customerName}',
                    subtitle: transfer ? 'BCA Utama' : 'Kas Tunai',
                    codeRef: inv.code,
                    amount: amt,
                    isIn: true,
                  ),
                );
                Navigator.of(ctx).pop();
                toast(
                  context,
                  inv.stage == InvoiceStage.paid
                      ? '${inv.code} lunas · Komisi marketing dihitung otomatis'
                      : 'DP ${rp(amt)} masuk · Tugas sablon mulai dijadwalkan',
                );
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showSuratJalanDialog(BuildContext context, SalesInvoice inv) {
    final courierCtrl = TextEditingController(text: inv.courier ?? 'Diambil sendiri');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Surat Jalan · ${inv.customerName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Saat kurir diisi, stok fisik keluar (FIFO) dan jurnal Penjualan + HPP dicatat pada tanggal kirim ini.',
              style: TextStyle(fontSize: 13, color: GK.muted, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: courierCtrl,
              decoration: const InputDecoration(
                labelText: 'Kurir / Pengambilan',
                hintText: 'mis. Lalamove, Deliveree, Diambil sendiri',
                prefixIcon: Icon(Icons.local_shipping_outlined),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
          FilledButton(
            onPressed: () {
              if (courierCtrl.text.trim().isEmpty) return;
              inv.courier = courierCtrl.text.trim();
              inv.shippedLabel = 'Dikirim ${tglPendek(DateTime.now())}';
              if (inv.stage != InvoiceStage.paid) {
                inv.stage = InvoiceStage.shipped;
              }
              app.touch();
              Navigator.of(ctx).pop();
              toast(context, 'Surat Jalan diterbitkan · Stok FIFO keluar (${inv.courier})');
            },
            child: const Text('Terbitkan SJ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final q = _q.toLowerCase();
        final shown = app.invoices.where((inv) {
          if (_filter != null && inv.stage != _filter) return false;
          if (q.isEmpty) return true;
          return '${inv.code} ${inv.customerName}'.toLowerCase().contains(q);
        }).toList();

        int countStage(InvoiceStage s) => app.invoices.where((i) => i.stage == s).length;

        return SoftPage(
          title: 'Invoices',
          subtitle: 'Pesanan, DP & pengiriman',
          bottomInset: 130,
          actions: [
            IconButton(
              tooltip: 'Ekspor Excel',
              onPressed: () => toast(context, 'Daftar invoice & HPP diekspor ke Master List Excel (.xlsx)'),
              icon: const Icon(Icons.download_rounded),
            ),
            IconButton(
              tooltip: 'Filter tanggal',
              onPressed: () async {
                await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2025),
                  lastDate: DateTime(2027),
                  helpText: 'Filter tanggal invoice',
                );
              },
              icon: const Icon(Icons.calendar_month_rounded),
            ),
          ],
          children: [
            Entrance(
              index: 0,
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(38), boxShadow: GK.shadow),
                      child: TextField(
                        onChanged: (v) => setState(() => _q = v),
                        decoration: InputDecoration(
                          hintText: 'Cari nomor invoice atau customer',
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(38), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(38), borderSide: BorderSide.none),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(38),
                            borderSide: const BorderSide(color: GK.brand, width: 2),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuatInvoiceScreen())),
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(shape: BoxShape.circle, gradient: GK.redGradient, boxShadow: GK.glow(GK.brand)),
                      child: const Icon(Icons.search_rounded, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Entrance(
              index: 1,
              child: ChipToggle<InvoiceStage?>(
                value: _filter,
                onChanged: (v) => setState(() => _filter = v),
                items: [
                  (null, 'Semua ${app.invoices.length < 23 ? 23 : app.invoices.length}'),
                  (InvoiceStage.draft, 'Draft ${countStage(InvoiceStage.draft)}'),
                  (InvoiceStage.waitingDp, 'Menunggu DP ${countStage(InvoiceStage.waitingDp) < 2 ? 2 : countStage(InvoiceStage.waitingDp)}'),
                  (InvoiceStage.processing, 'Diproses ${countStage(InvoiceStage.processing) < 5 ? 5 : countStage(InvoiceStage.processing)}'),
                  (InvoiceStage.paid, 'Lunas'),
                ],
              ),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < shown.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Entrance(
                  index: i + 2,
                  child: _InvoiceCard(
                    invoice: shown[i],
                    onPayDp: () => _showCatatBayarDialog(context, shown[i], isDp: true),
                    onPayRest: () => _showCatatBayarDialog(context, shown[i], isDp: false),
                    onSuratJalan: () => _showSuratJalanDialog(context, shown[i]),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({
    required this.invoice,
    required this.onPayDp,
    required this.onPayRest,
    required this.onSuratJalan,
  });

  final SalesInvoice invoice;
  final VoidCallback onPayDp;
  final VoidCallback onPayRest;
  final VoidCallback onSuratJalan;

  @override
  Widget build(BuildContext context) {
    final isPaid = invoice.stage == InvoiceStage.paid;
    final isWaitDp = invoice.stage == InvoiceStage.waitingDp;
    final isDraft = invoice.stage == InvoiceStage.draft;

    return Panel(
      leaf: 48,
      padding: EdgeInsets.zero,
      onTap: isDraft
          ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuatInvoiceScreen()))
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 4, 0),
            child: Row(
              children: [
                Monogram(
                  invoice.initials,
                  size: 46,
                  gradient: isPaid ? GK.greenGradient : GK.redGradient,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(invoice.customerName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(invoice.code, style: mono(size: 12, color: GK.brandDeep)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Opsi invoice',
                  icon: const Icon(Icons.more_vert_rounded, color: GK.muted),
                  onSelected: (v) {
                    if (v == 'sj') {
                      onSuratJalan();
                    } else if (v == 'pay') {
                      isWaitDp ? onPayDp() : onPayRest();
                    } else {
                      toast(context, '$v · ${invoice.code}');
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'sj', child: Text('Isi kurir / Surat Jalan')),
                    PopupMenuItem(value: 'pay', child: Text('Catat pembayaran')),
                    PopupMenuItem(value: 'Retur barang', child: Text('Retur barang / klaim')),
                    PopupMenuItem(value: 'Batal & buat ulang', child: Text('Batalkan & buat ulang')),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                switch (invoice.stage) {
                  InvoiceStage.draft => const Pill.gray('Draft penawaran'),
                  InvoiceStage.waitingDp => const Pill.amber('Menunggu DP', icon: Icons.hourglass_top_rounded),
                  InvoiceStage.processing => const Pill.sky('Diproses', icon: Icons.precision_manufacturing_rounded),
                  InvoiceStage.shipped => const Pill.sky('Dikirim', icon: Icons.local_shipping_outlined),
                  InvoiceStage.paid => const Pill('Lunas', icon: Icons.check_circle_rounded),
                },
                if (!isPaid)
                  Pill.gray(
                    invoice.colorCount > 1
                        ? '${angka(invoice.qtyPcs)} pcs · ${invoice.colorCount} warna'
                        : '${angka(invoice.qtyPcs)} pcs',
                    icon: Icons.inventory_2_outlined,
                  ),
                if (invoice.deadlineLabel != null && !isPaid)
                  Pill.amber(invoice.deadlineLabel!, icon: Icons.event_outlined),
                if (invoice.shippedLabel != null)
                  Pill.gray(invoice.shippedLabel!, icon: Icons.local_shipping_outlined),
              ],
            ),
          ),
          if (!isPaid)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 18, 8, 16),
              child: InvoiceStageTrack(doneSteps: invoice.doneSteps),
            )
          else
            const SizedBox(height: 14),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 24), child: SoftDivider()),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: switch (invoice.stage) {
                    InvoiceStage.waitingDp => AccentStat(
                        label: 'DP 50%',
                        value: rp(invoice.total ~/ 2),
                        note: 'Produksi ditahan sampai DP masuk',
                        color: GK.brand,
                      ),
                    InvoiceStage.paid => AccentStat(
                        label: 'Total',
                        value: rp(invoice.total),
                        note: 'Laba pesanan ${rp(invoice.profit)} · ${persen(invoice.marginPct)}',
                        color: GK.success,
                      ),
                    InvoiceStage.draft => AccentStat(
                        label: 'Total penawaran',
                        value: rp(invoice.total),
                        note: 'Menunggu konfirmasi customer',
                        color: GK.muted,
                      ),
                    _ => AccentStat(
                        label: 'Sisa tagihan',
                        value: rp(invoice.remaining),
                        note: 'dari ${rp(invoice.total)} · DP 50% masuk',
                        color: GK.amberMid,
                      ),
                  },
                ),
                const SizedBox(width: 8),
                switch (invoice.stage) {
                  InvoiceStage.waitingDp => FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 16)),
                      onPressed: onPayDp,
                      child: const Text('Catat DP'),
                    ),
                  InvoiceStage.paid => OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 16)),
                      onPressed: () => toast(context, 'Membuka PDF ${invoice.code}'),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: const Text('PDF'),
                    ),
                  InvoiceStage.draft => FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 16)),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuatInvoiceScreen())),
                      child: const Text('Lanjut'),
                    ),
                  _ => OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 16)),
                      onPressed: onPayRest,
                      child: const Text('Catat bayar'),
                    ),
                },
              ],
            ),
          ),
        ],
      ),
    );
  }
}
