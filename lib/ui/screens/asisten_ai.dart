// Asisten Administrasi AI (1:1 Stitch 21_Asisten_Administrasi_AI, terhubung data riil ERP).
import 'package:flutter/material.dart';

import '../app.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart' show GK;
import '../nav.dart';
import '../widgets/bento_effects.dart';
import '../widgets/stitch_exact_components.dart' show StitchLogoAvatar, StitchTokens;

class _ChatItem {
  const _ChatItem({
    required this.isUser,
    required this.title,
    required this.bullets,
    this.actionLabel,
    this.actionRoute,
  });

  final bool isUser;
  final String title;
  final List<(String label, String value)> bullets;
  final String? actionLabel;
  final String? actionRoute;
}

class AsistenAiScreen extends StatefulWidget {
  const AsistenAiScreen({super.key});

  @override
  State<AsistenAiScreen> createState() => _AsistenAiScreenState();
}

class _AsistenAiScreenState extends State<AsistenAiScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final List<_ChatItem> _messages = [];

  @override
  void initState() {
    super.initState();
    _messages.add(const _ChatItem(
      isUser: false,
      title: 'Siap Membantu Operasional ERP',
      bullets: [
        ('Status Data:', 'Terhubung langsung ke stok, kas, dan invoice lokal/VPS'),
        ('Contoh Perintah:', 'Ketik nama produk/customer atau pilih prompt cepat di bawah'),
      ],
    ));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _kirim(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    _ctrl.clear();
    final reply = _prosesQueryErp(q);
    setState(() {
      _messages.add(_ChatItem(isUser: true, title: q, bullets: const []));
      _messages.add(reply);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  _ChatItem _prosesQueryErp(String query) {
    final q = query.toLowerCase();
    final store = gk.db.store;

    if (q.contains('piutang') || q.contains('jatuh tempo') || q.contains('tagih')) {
      final belumLunas = store.invoices.values
          .where((i) => !i.statusPesanan.toLowerCase().contains('batal') && i.remainingAmount > 0.5)
          .toList();
      final totalPiutang = belumLunas.fold(0.0, (a, i) => a + i.remainingAmount);
      return _ChatItem(
        isUser: false,
        title: 'Ringkasan Piutang & Tagihan',
        bullets: [
          ('Invoice Belum Lunas:', '${belumLunas.length} dokumen aktif'),
          ('Total Sisa Piutang:', rp(totalPiutang)),
          (
            'Top Tagihan:',
            belumLunas.isEmpty
                ? 'Semua invoice sudah lunas'
                : '${namaCustomer(belumLunas.first.customerId)} (${rp(belumLunas.first.remainingAmount)})'
          ),
        ],
        actionLabel: 'Buka Piutang',
        actionRoute: 'umur_piutang',
      );
    }

    if (q.contains('kas') || q.contains('saldo') || q.contains('uang')) {
      final txs = store.cashflowTransactions.values
          .where((t) => !const {'Menunggu Persetujuan', 'Ditolak', 'PENDING', 'REJECTED'}.contains(t.statusApproval))
          .toList();
      var masuk = 0.0, keluar = 0.0;
      for (final t in txs) {
        if (t.tipe == 'MASUK') {
          masuk += t.nominal;
        } else {
          keluar += t.nominal;
        }
      }
      return _ChatItem(
        isUser: false,
        title: 'Ringkasan Arus Kas ERP',
        bullets: [
          ('Total Kas Masuk:', '+${rp(masuk)}'),
          ('Total Kas Keluar:', '−${rp(keluar)}'),
          ('Saldo Kas Bersih:', rp(masuk - keluar)),
        ],
        actionLabel: 'Buka Cashflow',
        actionRoute: 'cashflow',
      );
    }

    if (q.contains('stok') || q.contains('menipis') || q.contains('habis') || q.contains('cup')) {
      final all = gk.repo.getAllProducts();
      final menipis = all.where((p) => p.stockQty <= p.reorderPoint).toList()
        ..sort((a, b) => a.stockQty.compareTo(b.stockQty));
      final match = all.where((p) => q.contains(p.namaBarang.toLowerCase()) || q.contains(p.kodeBarang.toLowerCase())).firstOrNull;
      if (match != null) {
        return _ChatItem(
          isUser: false,
          title: 'Cek Stok ${match.namaBarang}',
          bullets: [
            ('Kode SKU:', match.kodeBarang),
            ('Stok Aktual:', '${angka(match.stockQty)} pcs (Batas aman ${angka(match.reorderPoint)} pcs)'),
            ('Harga Jual Standar:', '${rp(match.hargaJual)} / pcs'),
          ],
          actionLabel: 'Lihat Produk',
          actionRoute: 'produk:${match.kodeBarang}',
        );
      }
      return _ChatItem(
        isUser: false,
        title: 'Ringkasan Stok Kritis & Gudang',
        bullets: [
          ('Total Master SKU:', '${all.length} barang terdaftar'),
          ('Stok Menipis / Habis:', '${menipis.length} SKU perlu restock'),
          if (menipis.isNotEmpty) ('Prioritas Utama:', '${menipis.first.namaBarang} (sisa ${angka(menipis.first.stockQty)} pcs)'),
        ],
        actionLabel: 'Buka Gudang',
        actionRoute: 'stock',
      );
    }

    final cust = store.customers.values.where((c) => q.contains(c.namaCustomer.toLowerCase())).firstOrNull;
    if (cust != null) {
      return _ChatItem(
        isUser: false,
        title: 'Profil Mitra ${cust.namaCustomer}',
        bullets: [
          ('Jenis Usaha:', (cust.jenisUsaha ?? '').isNotEmpty ? cust.jenisUsaha! : 'Mitra F&B / Kuliner'),
          ('Batas Kredit:', cust.batasKredit > 0 ? rp(cust.batasKredit) : 'Tanpa limit khusus'),
          ('Status:', cust.bolehTanpaDp ? 'Bebas DP Aktif' : 'Wajib DP Standar'),
        ],
        actionLabel: 'Terbitkan Invoice',
        actionRoute: 'invoice_untuk:${cust.id}',
      );
    }

    return _ChatItem(
      isUser: false,
      title: 'Ringkasan Operasional Saat Ini',
      bullets: [
        ('Total Invoice Aktif:', '${store.invoices.length} dokumen'),
        ('Tugas Produksi:', '${store.productionTasks.length} Work Order'),
        ('Customer Terdaftar:', '${store.customers.length} mitra'),
      ],
      actionLabel: 'Buat Invoice Baru',
      actionRoute: 'invoice_baru',
    );
  }

  @override
  Widget build(BuildContext context) {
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
                  const StitchLogoAvatar(size: 36),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Asisten Administrasi AI',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                        ),
                        Text(
                          'Terhubung Data Riil ERP · Zona B',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 2. Structured Chat Stream
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView.separated(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    itemCount: _messages.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final m = _messages[i];
                      if (m.isUser) {
                        return Align(
                          alignment: Alignment.centerRight,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: StitchTokens.primary,
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: const [
                                  BoxShadow(color: Color(0x2E9B0B24), blurRadius: 12, offset: Offset(0, 4)),
                                ],
                              ),
                              child: Text(
                                m.title,
                                style: const TextStyle(fontSize: 12.5, color: Colors.white, height: 1.45),
                              ),
                            ),
                          ),
                        );
                      }

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: StitchTokens.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: StitchTokens.border),
                          boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: const BoxDecoration(
                                    color: StitchTokens.stubRose,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.auto_awesome_rounded, size: 18, color: StitchTokens.primary),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    m.title,
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            for (final b in m.bullets)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      margin: const EdgeInsets.only(top: 6, right: 8),
                                      decoration: const BoxDecoration(color: StitchTokens.primary, shape: BoxShape.circle),
                                    ),
                                    Expanded(
                                      child: Text.rich(
                                        TextSpan(
                                          style: TextStyle(fontFamily: GK.font, fontSize: 12.5, color: StitchTokens.obsidian, height: 1.35),
                                          children: [
                                            TextSpan(text: '${b.$1} ', style: TextStyle(fontFamily: GK.font, fontWeight: FontWeight.w700)),
                                            TextSpan(text: b.$2),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (m.actionLabel != null && m.actionRoute != null) ...[
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: StitchTokens.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'Tindakan Cepat ERP:',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: StitchTokens.obsidian),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton(
                                      onPressed: () => bukaRute(context, m.actionRoute!),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: StitchTokens.successDeep,
                                        foregroundColor: Colors.white,
                                        minimumSize: const Size(0, 40),
                                        padding: const EdgeInsets.symmetric(horizontal: 14),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(m.actionLabel!, style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700)),
                                          const SizedBox(width: 4),
                                          const Icon(Icons.arrow_forward_rounded, size: 14),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),

            // 3. Quick Prompt Pills & Sticky Bottom Chat Input
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: const BoxDecoration(
                color: StitchTokens.surface,
                border: Border(top: BorderSide(color: StitchTokens.border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 34,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final prompt in const ['Cek Piutang Jatuh Tempo', 'Ringkasan Kas Hari Ini', 'Stok Menipis'])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: BentoTapScale(
                              onTap: () => _kirim(prompt),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: StitchTokens.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: StitchTokens.border),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  prompt,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: StitchTokens.obsidian),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          onSubmitted: _kirim,
                          textInputAction: TextInputAction.send,
                          decoration: InputDecoration(
                            hintText: 'Tulis perintah atau pertanyaan operasional...',
                            hintStyle: const TextStyle(fontSize: 12, color: StitchTokens.muted),
                            filled: true,
                            fillColor: StitchTokens.surfaceSubtle,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: const BorderSide(color: StitchTokens.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: const BorderSide(color: StitchTokens.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: const BorderSide(color: StitchTokens.primary, width: 1.5),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      BentoTapScale(
                        onTap: () => _kirim(_ctrl.text),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(color: StitchTokens.primary, shape: BoxShape.circle),
                          child: const Icon(Icons.send_rounded, size: 20, color: Colors.white),
                        ),
                      ),
                    ],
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
