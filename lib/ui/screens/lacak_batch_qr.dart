// Lacak Batch QR Trace End-to-End (1:1 Stitch 54_Lacak_Batch_QR_Trace).
import 'package:flutter/material.dart';

import '../../core/entities.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets/bento_effects.dart';
import '../widgets/indopack_bento_kit.dart' show kIndoPackTabular;
import '../widgets/stitch_exact_components.dart' show StitchTokens;

class LacakBatchQrScreen extends StatefulWidget {
  const LacakBatchQrScreen({super.key, this.initialKode});
  final String? initialKode;

  @override
  State<LacakBatchQrScreen> createState() => _LacakBatchQrScreenState();
}

class _LacakBatchQrScreenState extends State<LacakBatchQrScreen> {
  String? _kodeDipilih;

  Future<void> _pilihBatchAtauSku(List<ProductEntity> products) async {
    if (products.isEmpty) return;
    final picked = await showGkSheet<String>(
      context,
      title: 'Pilih / Scan SKU Batch',
      builder: (ctx) => SizedBox(
        height: 340,
        child: ListView.separated(
          itemCount: products.length,
          separatorBuilder: (_, _) => const Divider(height: 1, color: StitchTokens.border),
          itemBuilder: (_, i) {
            final p = products[i];
            return ListTile(
              dense: true,
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: StitchTokens.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.qr_code_2_rounded, size: 20, color: StitchTokens.primary),
              ),
              title: Text(p.namaBarang, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              subtitle: Text('${p.kodeBarang} · Stok ${angka(p.stockQty)} pcs', style: const TextStyle(fontSize: 11, fontFeatures: kIndoPackTabular)),
              onTap: () => Navigator.pop(ctx, p.kodeBarang),
            );
          },
        ),
      ),
    );
    if (picked != null) setState(() => _kodeDipilih = picked);
  }

  @override
  Widget build(BuildContext context) {
    final products = gk.repo.getAllProducts();
    final kode = _kodeDipilih ?? widget.initialKode ?? (products.isNotEmpty ? products.first.kodeBarang : '');
    final product = products.where((p) => p.kodeBarang == kode).firstOrNull;
    final movements = gk.repo.getAllStockMovements()
        .where((m) => m.kodeBarang == kode)
        .toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final tasks = gk.db.store.productionTasks.values
        .where((t) => t.kodeBarang == kode)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    var masukTotal = 0;
    var keluarTotal = 0;
    for (final m in movements) {
      final t = m.tipe.toUpperCase();
      if (t == 'MASUK' || t == 'STOK_AWAL' || t == 'RETUR_MASUK') {
        masukTotal += m.qty.round();
      } else if (t == 'KELUAR' || t == 'RETUR_KELUAR') {
        keluarTotal += m.qty.round();
      }
    }
    final sisaGudang = product?.stockQty ?? 0;
    final latestIn = movements.where((m) => m.tipe.toUpperCase() == 'MASUK').firstOrNull;
    final latestOut = movements.where((m) => m.tipe.toUpperCase() == 'KELUAR').firstOrNull;
    final latestTask = tasks.firstOrNull;
    final lotCode = latestIn != null && latestIn.referensi.trim().isNotEmpty
        ? latestIn.referensi.trim()
        : (kode.isNotEmpty ? 'LOT-$kode' : 'LOT-INDOPACK');

    return Scaffold(
      backgroundColor: StitchTokens.canvas,
      body: SafeArea(
        child: Column(
          children: [
            // 1. Top App Bar (64px)
            Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(
                color: StitchTokens.surface,
                border: Border(bottom: BorderSide(color: StitchTokens.border)),
              ),
              child: Row(
                children: [
                  BentoTapScale(
                    onTap: () => Navigator.maybePop(context),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: StitchTokens.surfaceSubtle,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: StitchTokens.border),
                      ),
                      child: const Icon(Icons.arrow_back_rounded, size: 20, color: StitchTokens.obsidian),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Lacak Batch QR Trace',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                        ),
                        Text(
                          'Jejak Bahan, Produksi & Kirim',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  BentoTapScale(
                    onTap: () => _pilihBatchAtauSku(products),
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: StitchTokens.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.qr_code_scanner_rounded, size: 16, color: Colors.white),
                          SizedBox(width: 4),
                          Text('Scan QR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Body
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    children: [
                      // 2. Hero Batch Identity Card
                      Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [StitchTokens.primary, Color(0xFF680617)],
                          ),
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: const [BoxShadow(color: Color(0x389B0B24), blurRadius: 24, offset: Offset(0, 10))],
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              right: -14,
                              top: -14,
                              child: Opacity(
                                opacity: 0.14,
                                child: Container(
                                  width: 112,
                                  height: 112,
                                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(14),
                                        ),
                                        child: const Icon(Icons.qr_code_2_rounded, size: 24, color: StitchTokens.primary),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              lotCode,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w700,
                                                fontFeatures: kIndoPackTabular,
                                                color: Colors.white,
                                              ),
                                            ),
                                            Text(
                                              product?.namaBarang ?? 'Belum ada produk terpilih',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 11.5, color: Colors.white),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: StitchTokens.successContainer,
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.check_rounded, size: 13, color: StitchTokens.successDeep),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Terverifikasi',
                                              style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.successDeep),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Kode SKU: ${kode.isNotEmpty ? kode : '-'} · Total Mutasi: ${movements.length} transaksi',
                                    style: const TextStyle(fontSize: 12, fontFeatures: kIndoPackTabular, color: Colors.white),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(child: _BatchMetricBox(label: 'Masuk PO', value: '${angka(masukTotal)} pcs')),
                                      const SizedBox(width: 8),
                                      Expanded(child: _BatchMetricBox(label: 'Sisa Gudang', value: '${angka(sisaGudang)} pcs')),
                                      const SizedBox(width: 8),
                                      Expanded(child: _BatchMetricBox(label: 'Terkirim', value: '${angka(keluarTotal)} pcs')),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 3. 4-Stage End-to-End Traceability Timeline Card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: StitchTokens.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: StitchTokens.border),
                          boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 16, offset: Offset(0, 6))],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Jejak Audit End-to-End (4 Tahap)',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                            ),
                            const SizedBox(height: 14),
                            _TraceStageRow(
                              title: 'Tahap 1 · Penerimaan PO',
                              dateText: latestIn?.tanggal ?? '-',
                              detail: latestIn != null
                                  ? '${latestIn.referensi} · +${angka(latestIn.qty)} pcs masuk gudang'
                                  : 'Belum ada riwayat penerimaan PO untuk SKU ini.',
                              hasNext: true,
                              done: latestIn != null,
                            ),
                            _TraceStageRow(
                              title: 'Tahap 2 · Layer FIFO Gudang',
                              dateText: product != null ? 'Aktual' : '-',
                              detail: product != null
                                  ? 'Kartu Stok ${product.kodeBarang} · Sisa Bebas Jual ${angka(product.stockQty)} pcs'
                                  : 'Data kartu stok belum tersedia.',
                              hasNext: true,
                              done: product != null,
                            ),
                            _TraceStageRow(
                              title: 'Tahap 3 · Cetak Sablon Rotary',
                              dateText: latestTask?.deadlineTanggal ?? '-',
                              detail: latestTask != null
                                  ? '${latestTask.nomorTask} · ${latestTask.mesin ?? 'Mesin Rotary'} · Lolos ${angka(latestTask.qtyJadi)} / ${angka(latestTask.qtyTarget)} pcs'
                                  : 'Belum ada Work Order produksi sablon tercatat.',
                              hasNext: true,
                              done: latestTask != null,
                            ),
                            _TraceStageRow(
                              title: 'Tahap 4 · Surat Jalan & POD',
                              dateText: latestOut?.tanggal ?? '-',
                              detail: latestOut != null
                                  ? '${latestOut.referensi} · ${angka(latestOut.qty)} pcs keluar pengiriman'
                                  : 'Belum ada pengiriman Surat Jalan untuk batch ini.',
                              hasNext: false,
                              done: latestOut != null,
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: StitchTokens.surfaceSubtle,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: StitchTokens.border.withValues(alpha: 0.6)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Ringkasan Akuntabilitas & Dokumen Terkait',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.muted),
                                  ),
                                  const SizedBox(height: 4),
                                  Text.rich(
                                    TextSpan(
                                      style: TextStyle(fontFamily: GK.font, fontSize: 12, color: StitchTokens.obsidian),
                                      children: [
                                        const TextSpan(text: 'Status Jejak Batch: '),
                                        TextSpan(
                                          text: '${movements.length} Mutasi Terlacak',
                                          style: TextStyle(fontFamily: GK.font, fontWeight: FontWeight.w700, color: StitchTokens.successDeep),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      _PillOutlineBtn(label: 'Lihat PO', onTap: () => bukaRute(context, 'stock/restock')),
                                      const SizedBox(width: 8),
                                      _PillOutlineBtn(label: 'Lihat SJ', onTap: () => bukaRute(context, 'surat_jalan')),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 4. Sticky Bottom Dual Action Row
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: const BoxDecoration(
                color: StitchTokens.surface,
                border: Border(top: BorderSide(color: StitchTokens.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pilihBatchAtauSku(products),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        side: const BorderSide(color: StitchTokens.border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Ganti Batch / SKU', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: kode.isEmpty ? null : () => bukaRute(context, 'produk:$kode'),
                      style: FilledButton.styleFrom(
                        backgroundColor: StitchTokens.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Buka Kartu Stok', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700)),
                          const SizedBox(width: 4),
                          const Icon(Icons.open_in_new_rounded, size: 14),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BatchMetricBox extends StatelessWidget {
  const _BatchMetricBox({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.white)),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFeatures: kIndoPackTabular, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _TraceStageRow extends StatelessWidget {
  const _TraceStageRow({
    required this.title,
    required this.dateText,
    required this.detail,
    required this.hasNext,
    required this.done,
  });

  final String title;
  final String dateText;
  final String detail;
  final bool hasNext;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final dotColor = done ? StitchTokens.success : StitchTokens.muted;
    final haloColor = done ? const Color(0xFFD1FAE5) : StitchTokens.surfaceSubtle;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: haloColor, spreadRadius: 3)],
                  ),
                ),
                if (hasNext)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.only(top: 2),
                      color: dotColor.withValues(alpha: 0.35),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: hasNext ? 14 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                      ),
                      const SizedBox(width: 6),
                      Text(dateText, style: const TextStyle(fontSize: 11, fontFeatures: kIndoPackTabular, color: StitchTokens.muted)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(detail, style: const TextStyle(fontSize: 12, color: StitchTokens.obsidian, height: 1.35)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PillOutlineBtn extends StatelessWidget {
  const _PillOutlineBtn({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: StitchTokens.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: StitchTokens.border),
        ),
        alignment: Alignment.center,
        child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
      ),
    );
  }
}
